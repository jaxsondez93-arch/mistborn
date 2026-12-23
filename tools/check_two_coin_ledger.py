"""Read-only Jolt impulse and work ledger for the two-coin preset."""

import argparse
import json
import math
from pathlib import Path
import subprocess

from check_physics import ROOT, engine_default

FREE_END = 0.05  # Align on a physics boundary at both rates, before the first impact.
MOMENTUM_TOL = 1e-4  # N·s: original room gate, <0.13% of the two launch impulses.
WORK_TOL = 0.002  # J: two coins at about 10 m/s × the per-coin impulse tolerance.
POSITION_TOL = 0.02  # m: below a coin's half-thickness.
VELOCITY_TOL = 0.1  # m/s: 1.25% of the specified 8 m/s relative limit.
ZERO = (0.0, 0.0, 0.0)


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def scale(a, factor):
    return tuple(x * factor for x in a)


def dot(a, b):
    return math.fsum(x * y for x, y in zip(a, b))


def summed(vectors):
    vectors = list(vectors)
    return tuple(math.fsum(v[i] for v in vectors) for i in range(3))


def sample(godot, hz, path):
    command = [godot, '--headless', '--fixed-fps', '240', '--path', str(ROOT / 'game'), '--script',
               str(ROOT / 'tools/sample_two_coin.gd'), '--', '--benchmark', '--setup=two',
               f'--hz={hz}', '--speed-limit=8']
    run = subprocess.run(command, capture_output=True, text=True, cwd=ROOT, timeout=15)
    if run.returncode or 'ERROR:' in run.stderr:
        raise ValueError(f'{hz} Hz sampler failed: {run.stderr}')
    rows = [json.loads(line.removeprefix('COIN_LEDGER ')) for line in run.stdout.splitlines()
            if line.startswith('COIN_LEDGER ')]
    if [row['step'] for row in rows] != list(range(4 * hz + 1)):
        raise ValueError(f'{hz} Hz: wrong sampler phases or duration')
    with path.open('x') as stream:
        for row in rows:
            print(json.dumps(row), file=stream)
    return rows


def ledger(rows, ids):
    result = {'gravity': ZERO, 'push': ZERO, 'environment_contacts_estimate': ZERO,
              'ground_normal_estimate': ZERO, 'ground_friction_estimate': ZERO, 'other_contacts_estimate': ZERO,
              'push_work_displacement_j': 0.0, 'gravity_work_displacement_j': 0.0,
              'push_work_midpoint_j': 0.0, 'gravity_work_midpoint_j': 0.0,
              'contact_work_midpoint_estimate_j': 0.0}
    ids = set(ids)
    for start, end in zip(rows, rows[1:]):
        for a, b in zip(start['bodies'], end['bodies']):
            if a['id'] not in ids:
                continue
            dt = start['dt']
            gravity = (0.0, -start['gravity'] * a['gravity_scale'] * a['mass'], 0.0)
            jp = scale(b['incoming_push'], dt)
            jg = scale(gravity, dt)
            ground = summed(c['estimate'] for c in b['contacts'] if c['other'] == 'GroupFloor')
            world_other = summed(c['estimate'] for c in b['contacts']
                                 if c['other'] != 'GroupFloor' and c['other'] not in ids)
            j_world = add(ground, world_other)
            normal = (0, ground[1], 0)  # The static slab's world-space outward normal is +Y.
            result['ground_normal_estimate'] = add(result['ground_normal_estimate'], normal)
            result['ground_friction_estimate'] = add(result['ground_friction_estimate'], sub(ground, normal))
            result['other_contacts_estimate'] = add(result['other_contacts_estimate'], world_other)
            result['push'] = add(result['push'], jp)
            result['gravity'] = add(result['gravity'], jg)
            result['environment_contacts_estimate'] = add(result['environment_contacts_estimate'], j_world)
            dx = sub(b['x'], a['x'])
            avg_v = scale(add(b['v'], a['v']), 0.5)
            result['push_work_displacement_j'] += dot(b['incoming_push'], dx)
            result['gravity_work_displacement_j'] += dot(gravity, dx)
            result['push_work_midpoint_j'] += dot(jp, avg_v)
            result['gravity_work_midpoint_j'] += dot(jg, avg_v)
            result['contact_work_midpoint_estimate_j'] += dot(j_world, avg_v)
    endpoints = [[], []]
    for endpoint, row in zip(endpoints, (rows[0], rows[-1])):
        for body in row['bodies']:
            if body['id'] not in ids:
                continue
            endpoint.append({'id': body['id'], 'v': body['v'], 'p': scale(body['v'], body['mass']),
                             'k_j': body['mass'] * dot(body['v'], body['v']) / 2})
    result['initial'], result['final'] = endpoints
    result['p_initial'], result['p_final'] = (summed(b['p'] for b in e) for e in endpoints)
    result['delta_k_j'] = sum(b['k_j'] for b in endpoints[1]) - sum(b['k_j'] for b in endpoints[0])
    result['residual_excluding_world'] = sub(sub(sub(result['p_final'], result['p_initial']),
                                               result['push']), result['gravity'])
    result['residual_using_jolt_estimate'] = sub(result['residual_excluding_world'],
                                               result['environment_contacts_estimate'])
    return result


def peak_link(rows):
    peak = {'speed_m_s': 0.0}
    touched = set()
    for before, now in zip(rows, rows[1:]):
        p0, p1 = before['bodies'][0], now['bodies'][0]
        for c0, c1 in zip(before['bodies'][1:], now['bodies'][1:]):
            if c1['contacts']:
                touched.add(c1['id'])
            if c1['id'] in touched:
                continue
            d0, d1 = sub(p0['x'], c0['x']), sub(p1['x'], c1['x'])
            n0, n1 = scale(d0, 1 / math.hypot(*d0)), scale(d1, 1 / math.hypot(*d1))
            rel_before, rel_after = sub(p0['v'], c0['v']), sub(p1['v'], c1['v'])
            along = dot(rel_after, n1)
            if along > peak['speed_m_s']:
                peak = {'speed_m_s': along, 'time_s': now['step'] * now['dt'], 'target': c1['id'],
                        'previous_along_m_s': dot(rel_before, n0),
                        'basis_rotation_m_s': dot(rel_after, sub(n1, n0)),
                        'own_delta_m_s': -before['dt'] * dot(c1['incoming_push'], n0) * (1 / c0['mass'] + 1 / p0['mass']),
                        'other_recoil_delta_m_s': before['dt'] * dot(add(p1['incoming_push'], c1['incoming_push']), n0)
                        / p0['mass']}
    return peak


def report(rows, hz):
    all_ids = [b['id'] for b in rows[0]['bodies']]
    coins = all_ids[1:]
    free = rows[:round(FREE_END * hz) + 1]
    if any(b['contacts'] or math.hypot(*b['omega']) > 1e-9 for row in free for b in row['bodies']):
        raise ValueError(f'{hz} Hz: declared free interval had a contact or significant spin')
    free_case = ledger(free, coins)
    combined = ledger(free, all_ids)
    for item in (free_case, combined):
        work = item['push_work_midpoint_j'] + item['gravity_work_midpoint_j']
        if math.hypot(*item['residual_excluding_world']) > MOMENTUM_TOL or abs(item['delta_k_j'] - work) > WORK_TOL:
            raise ValueError(f'{hz} Hz: airborne conservation failed: {item}')
    entry = round((1 / 15) * hz)
    impact_end = round(0.125 * hz)
    impact = ledger(rows[entry:impact_end + 1], coins)
    first_contacts = []
    for i, coin in enumerate(coins, 1):
        contact = next((row for row in rows if any(c['other'] == 'GroupFloor' for c in row['bodies'][i]['contacts'])), None)
        if contact is None:
            raise ValueError(f'{hz} Hz: {coin} never reported floor contact')
        hit = contact['step']
        points = contact['bodies'][i]['contacts']
        first_contacts.append({'coin': coin, 'bracket_s': [(hit - 1) / hz, hit / hz], 'step': hit,
                               'points': points, 'event_ledger': ledger(rows[hit - 1:hit + 1], [coin])})
    data = {'hz': hz, 'contact_free_s': FREE_END, 'coins_free': free_case,
            'player_and_coins_free_residual': combined['residual_excluding_world'],
            'first_floor_contacts': first_contacts, 'common_contact_window_s': [entry / hz, 0.125],
            'contact_window': impact, 'full_4s': ledger(rows, coins),
            'each_coin_full_4s': {coin: ledger(rows, [coin]) for coin in coins},
            'peak_coin_omega_rad_s': max(math.hypot(*body['omega']) for row in rows for body in row['bodies'][1:]),
            'contact_status': 'not independently closed: Jolt estimates contact impulses',
            'peak_air_link': peak_link(rows)}
    print(json.dumps(data), flush=True)
    return free[-1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default=engine_default())
    parser.add_argument('--out', type=Path, required=True, help='fresh directory for native telemetry')
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    endpoints = []
    for hz in (120, 240):
        endpoints.append(report(sample(args.godot, hz, args.out / f'two-ledger-{hz}.jsonl'), hz))
    a, b = endpoints
    differences = [(math.dist(x['x'], y['x']), math.dist(x['v'], y['v']))
                   for x, y in zip(a['bodies'], b['bodies'])]
    if any(dx > POSITION_TOL or dv > VELOCITY_TOL for dx, dv in differences):
        raise ValueError(f'{FREE_END} s: rate disagreement (m, m/s) {differences}')
    print(f'PASS airborne impulse and energy accounting; rate differences (m, m/s): {differences}. '
          'Contact estimates reported separately, not certified.')


if __name__ == '__main__':
    try:
        main()
    except (OSError, subprocess.SubprocessError, KeyError, ValueError, StopIteration) as exc:
        raise SystemExit(f'TWO-COIN LEDGER FAILED: {exc}') from exc
