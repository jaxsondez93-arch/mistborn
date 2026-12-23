"""Run the local Godot physics gates, one engine process at a time."""

import argparse
import csv
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
RATES = (120, 240)
FLOOR_APEX = 0.025 + 4120.2 / (70 * 9.81 * 1.975) - 1
BLOCK_DURATION = 0.75
DEFAULT_CAP = 1200
PREFIX = {'anchor': 'FIXED_ANCHOR', 'air': 'LOOSE_COIN', 'floor': 'LOOSE_COIN',
          'wall': 'WALL_COIN', 'block': 'HEAVY_BLOCK'}


class RegressionError(RuntimeError):
    pass


def require(condition, message):
    if not condition:
        raise RegressionError(message)


def near(actual, expected, tolerance, field):
    require(math.isclose(actual, expected, rel_tol=0.0, abs_tol=tolerance),
            f'{field}: got {actual:.9g}, expected {expected:.9g} ± {tolerance:g}')


def run_case(engine, directory, setup, hz, speed=None, *, duration=4, **options):
    label = f'{setup}-{hz}' + (f'-{speed:g}' if speed is not None else '')
    label += ''.join(f'-{key.replace("_", "-")}-{value}' for key, value in options.items())
    trace = directory / f'{label}.csv'
    require(not trace.exists(), f'refusing to overwrite {trace}')
    cmd = [engine, '--headless', '--fixed-fps', '240', '--path', str(ROOT / 'game'), '--',
           '--benchmark', f'--setup={setup}', f'--hz={hz}', f'--csv={trace}']
    if speed is not None:
        cmd.append(f'--speed-limit={speed}')
    cmd.extend(f'--{key.replace("_", "-")}={value}' for key, value in options.items())
    try:
        completed = subprocess.run(cmd, capture_output=True, text=True, cwd=ROOT, timeout=20)
        output = completed.stdout + completed.stderr
        require(completed.returncode == 0 and '\nERROR:' not in output and 'SCRIPT ERROR' not in output,
                f'engine exit {completed.returncode}:\n{output}')
        metrics = json.loads(next(line.split(' ', 1)[1] for line in output.splitlines()
                                  if line.startswith(PREFIX[setup] + ' ')))
        with trace.open(newline='') as stream:
            rows = list(csv.DictReader(stream))
        require(metrics['pass'] and metrics['hz'] == hz, f'wrong or failed preset: {metrics}')
        n = round(duration * hz) + 1
        require(len(rows) == n, f'expected {n} samples, got {len(rows)}')
        near(float(rows[0]['time_s']), 0, 1e-9, 'first sample time')
        near(float(rows[-1]['time_s']), duration, 1e-9, 'last sample time')
        return metrics, rows
    except (RegressionError, OSError, subprocess.SubprocessError, ValueError, KeyError, StopIteration) as exc:
        raise RegressionError(f'{label}: {exc}\nCommand: {" ".join(cmd)}') from exc


def anchor_check(result):
    require(result['physics_engine'] == 'Jolt Physics' and result['linear_damp_mode'] == 1,
            'anchor: expected Jolt and replacement damping')
    near(result['linear_damp'], 0, 1e-9, 'anchor damping')
    near(result['initial_applied_n'], 1030.05, 0.01, 'anchor force')
    near(result['peak_m'], 2, 0.04, 'anchor apex')
    require(not result['contact'], 'anchor player touched the floor')


def loose_check(setup, result, rows):
    require(not result['player_contact'], f'{setup}: player contact')
    require(rows[-1]['coin_on_floor'] == 'true' and result['minimum_coin_m'] > 0.005,
            f'{setup}: no final floor contact or coin penetrated the floor')
    if setup == 'air':
        near(result['peak_air_relative_m_s'], 8, 0.001, 'airborne cap')
        near(result['first_step_pair_residual_ns'], 0, 1e-6, 'airborne pair impulse residual')
        require(0.06 <= result['first_floor_s'] <= 0.12, f'air: bad contact time {result["first_floor_s"]}')
    else:
        near(result['first_floor_s'], 0, 1e-9, 'floor contact time')
        near(result['initial_coin_m'], 0.025, 0.001, 'supported coin center')
        near(result['floor_reference_m'], FLOOR_APEX, 0.001, 'floor reference apex')
        near(result['peak_m'], FLOOR_APEX, 0.002, 'floor measured apex')
        require(result['peak_coin_m_s'] < 0.001, f'floor: coin jitter {result["peak_coin_m_s"]}')


def wall_check(hz, result, rows):
    near(result['peak_free_relative_m_s'], 100, 0.002, 'wall approach speed')
    require(result['pinned'] and result['minimum_wall_distance_m'] >= 0.14,
            f'wall: coin tunneled or unpinned: {result}')
    require(result['max_settled_coin_m_s'] < 0.001, f'wall: settled coin jitter {result["max_settled_coin_m_s"]}')
    near(result['player_momentum_residual_ns'], 0, 0.001, 'wall recoil impulse')
    first = next((i for i, row in enumerate(rows) if row['coin_on_wall'] == 'true'), len(rows))
    require(0 < first < len(rows) and all(r['coin_on_wall'] == 'true' for r in rows[first:]),
            'wall: missing impact or interrupted pin')
    force = [float(r['recoil_force_n']) for r in rows[first:first + round(0.04 * hz)]]
    near(force[0], 0, 0.01, 'force at impact')
    require(len(force) > 2 and all(a < b for a, b in zip(force, force[1:]))
            and result['recovered_push_n'] > 400, 'wall: did not recover smoothly after impact')


def block_check(engine, directory, hz, speed=8, cap=None):
    options = {} if cap is None else {'force_cap': cap}
    result, rows = run_case(engine, directory, 'block', hz, speed, duration=BLOCK_DURATION, **options)
    expected_cap = DEFAULT_CAP if cap is None else cap
    label = f'block {hz} Hz, {expected_cap} N, {speed} m/s'
    near(result['block_mass_kg'], 50, 1e-6, f'{label}: mass')
    near(result['initial_applied_n'], expected_cap, 0.01, f'{label}: first force')
    require(result['initial_raw_n'] > 9e6, f'{label}: raw force not mass-proportional')
    actual_peak = max(float(r['applied_force_n']) for r in rows[:-1])
    require(actual_peak <= expected_cap + 0.01, f'{label}: contact force exceeded cap ({actual_peak:g} N)')
    require(result['floor_fraction'] >= 0.98, f'{label}: unstable floor contact')
    near(result['player_impulse_residual_ns'], 0, 0.002, f'{label}: player recoil impulse')
    require(result['player_travel_m'] > 0.5 and result['player_travel_m'] > result['block_travel_m'],
            f'{label}: block did not send the player farther away than it moved: {result}')
    print(f'PASS {label}: you {result["player_travel_m"]:.3f} m at {result["player_recoil_m_s"]:.3f} m/s, '
          f'block {result["block_travel_m"]:.3f} m at {result["block_speed_m_s"]:.3f} m/s', flush=True)
    return result


def check_room(engine, directory, block_sweep):
    wall = []
    blocks = []
    for hz in RATES:
        ref, _ = run_case(engine, directory, 'anchor', hz)
        limited, _ = run_case(engine, directory, 'anchor', hz, 8)
        anchor_check(ref)
        anchor_check(limited)
        near(limited['peak_m'], ref['peak_m'], 1e-6, '8 m/s anchor vs uncapped')
        print(f'PASS anchor {hz} Hz: {ref["peak_m"]:.6f} m (uncapped and 8 m/s)', flush=True)
        for setup in ('air', 'floor'):
            result, rows = run_case(engine, directory, setup, hz, 8)
            loose_check(setup, result, rows)
            print(f'PASS {setup} {hz} Hz: {result["peak_m"]:.6f} m apex', flush=True)
        result, rows = run_case(engine, directory, 'wall', hz, 100)
        wall_check(hz, result, rows)
        wall.append(result)
        print(f'PASS wall {hz} Hz: {result["recoil_m_s"]:.6f} m/s recoil', flush=True)
        blocks.append(block_check(engine, directory, hz))
    near(wall[0]['first_wall_s'], wall[1]['first_wall_s'], 1 / 120, 'wall contact agreement')
    near(wall[0]['recoil_m_s'], wall[1]['recoil_m_s'], 0.001, 'wall recoil agreement')
    near(blocks[0]['player_travel_m'], blocks[1]['player_travel_m'], 0.06, 'block travel agreement')
    near(blocks[0]['player_recoil_m_s'], blocks[1]['player_recoil_m_s'], 0.06, 'block recoil agreement')
    if block_sweep:
        for cap in (600, 1800):
            block_check(engine, directory, 120, 8, cap)
        for speed in (4, 12):
            block_check(engine, directory, 120, speed)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default=os.environ.get('GODOT') or shutil.which('godot') or
                        str(Path.home() / '.local/opt/godot-4.8/godot'))
    parser.add_argument('--csv-dir', type=Path, help='keep fresh CSV traces in this directory')
    parser.add_argument('--block-sweep', action='store_true', help='also compare the block caps and speed limits')
    args = parser.parse_args()
    try:
        if args.csv_dir is None:
            with TemporaryDirectory(prefix='mistborn-physics-') as directory:
                check_room(args.godot, Path(directory), args.block_sweep)
        else:
            directory = args.csv_dir.resolve()
            directory.mkdir(parents=True, exist_ok=True)
            check_room(args.godot, directory, args.block_sweep)
    except (RegressionError, OSError, KeyError, ValueError) as exc:
        print(f'PHYSICS REGRESSION FAILED: {exc}', file=sys.stderr)
        return 1
    print('All Godot room gates passed.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
