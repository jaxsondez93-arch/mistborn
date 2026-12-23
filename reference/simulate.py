"""Vertical Steelpush/Ironpull dynamics and embarrassingly parallel sweeps."""

import argparse
from bisect import bisect_right
from concurrent.futures import ProcessPoolExecutor
from contextlib import nullcontext
import csv
from dataclasses import dataclass, field
from itertools import product
from math import ceil, copysign, inf, isfinite, log1p, sqrt
from pathlib import Path
import sys
from typing import NamedTuple

DELTA = 0.25
EPSILON = 0.05
G = 9.81
FORCE_STEP_FRACTION = 0.04
REST_SPEED = 0.001
FORCE_BREAKS = (-EPSILON, 0.0, EPSILON)


def force(d, strength):
    """Force on the target, with signed separation d and strength σC."""
    r = abs(d)
    return strength * (d / max(r, EPSILON)) / (r + DELTA)**2


def potential(d, strength):
    """Pair potential, zero at infinite separation."""
    r = abs(d)
    if r >= EPSILON:
        return strength / (r + DELTA)
    x = (EPSILON - r) / (r + DELTA)
    return strength * (1 / (EPSILON + DELTA) + (
        log1p(x) - DELTA * x / (EPSILON + DELTA)
    ) / EPSILON)


@dataclass
class Body:
    y: float
    v: float
    mass: float
    floor: float | None = None
    bolted: bool = False
    mode: str = field(init=False, default='free')

    @property
    def kinetic(self):
        return 0.5 * self.mass * self.v**2


class Motion(NamedTuple):
    """Cubic position in normalized substep time, with velocity as its derivative."""

    y: float
    b: float
    c: float
    d: float

    def position(self, t):
        return self.y + t * (self.b + t * (self.c + t * self.d))

    def slope(self, t):
        return self.b + t * (2 * self.c + t * 3 * self.d)

    def crossing(self, level, direction):
        """First crossing in the requested direction; a tangential touch is not one."""
        offset = direction * (level - self.y)
        b, c, d = -direction * self.b, -direction * self.c, -direction * self.d
        end = offset + b + c + d
        # A cubic lies in the convex hull of its four Bézier control points.
        hull = (offset, offset + b / 3, end - (b + 2 * c + 3 * d) / 3, end)
        if min(hull) > 0 or max(hull) < 0:
            return None
        # Split at extrema so a crossing can be bracketed even if the full
        # trial step ends on its starting side of the surface.
        if d:
            a = 3 * d
            disc = c * c - a * b
            q = -c - copysign(sqrt(disc), c) if disc > 0 else 0
            extrema = (q / a, b / q) if q else ()
        else:
            extrema = (-b / (2 * c),) if c else ()

        def margin(t):
            return offset + t * (b + t * (c + t * d))

        lo, before = 0.0, offset
        for hi in (*sorted(t for t in extrema if 0 < t < 1), 1.0):
            after = margin(hi)
            if before >= 0 and (after < 0 or after == 0 and b + hi * (2*c + 3*d*hi) < 0):
                if before == 0:
                    return lo
                if after == 0:
                    return hi
                for _ in range(45):
                    mid = (lo + hi) / 2
                    if margin(mid) > 0:
                        lo = mid
                    else:
                        hi = mid
                return hi
            lo, before = hi, after
        return None


class ReleaseWindow(NamedTuple):
    sign: int
    inner: float
    outer: float

    def contains(self, d):
        return self.inner < self.sign * d < self.outer


def release_window(strength, weight):
    """Signed separations for which the allomantic force can lift a supported body."""
    magnitude = abs(strength)
    if magnitude <= weight * (EPSILON + DELTA)**2:
        return None
    sign = 1 if strength > 0 else -1
    if not weight:
        return ReleaseWindow(sign, 0.0, inf)
    # The soft-core force rises on [0, epsilon] (epsilon < delta);
    # solve weight = |strength| * r / (epsilon * (r + delta)^2).
    q = EPSILON * weight / magnitude
    inner = 2 * q * DELTA**2 / (1 - 2 * q * DELTA + sqrt(1 - 4 * q * DELTA))
    return ReleaseWindow(sign, inner, sqrt(magnitude / weight) - DELTA)


def flight(player, target, inv_player, inv_target, gravity, strength, region, h):
    """RK4 advance within one force branch; return Hermite paths for event roots."""
    p = 0.0 if player.mode == 'stick' else inv_player
    t = 0.0 if target.mode == 'stick' else inv_target
    sign = -1 if region < 2 else 1
    soft = 0 < region < 3
    d = target.y - player.y
    v = target.v - player.v

    def branch(s):
        # Extend the current branch across its endpoint for the trial step.
        # If it crosses a breakpoint, keep only the path up to the event.
        return strength * (s / EPSILON if soft else sign) / (sign * s + DELTA)**2

    if strength and (p or t):
        relative_g = gravity * ((p != 0) - (t != 0))
        inverse_sum = p + t
        half = h / 2
        f1 = branch(d)
        f2 = branch(d + half * v)
        f3 = branch(d + half * (v + half * (inverse_sum * f1 + relative_g)))
        f4 = branch(d + h * (v + half * (inverse_sum * f2 + relative_g)))
        drift_force = (f1 + f2 + f3) / 3
        kick_force = (f1 + 2*f2 + 2*f3 + f4) / 6
    else:
        drift_force = kick_force = 0.0

    def path(body, inverse, direction):
        if not inverse:
            return Motion(body.y, 0.0, 0.0, 0.0)
        # Subtract off the starting tangent before forming the cubic;
        # this also keeps constant-acceleration flight exactly quadratic.
        curve = (direction * drift_force * inverse - gravity) * (0.5 * h*h)
        slope_change = (direction * kick_force * inverse - gravity) * (h*h)
        return Motion(body.y, body.v*h, 3*curve - slope_change, slope_change - 2*curve)

    return path(player, p, -1), path(target, t, 1)


def next_events(bodies, paths, windows, separation, region, strength):
    """Find the first flight event(s), including simultaneous floor hits."""
    events = []

    def add(path, level, direction, kind, index):
        fraction = path.crossing(level, direction)
        if fraction is not None:
            events.append((fraction, kind, index))

    for i, (body, path, window) in enumerate(zip(bodies, paths, windows)):
        if body.floor is None or body.bolted:
            continue
        if body.mode == 'stick':
            if window is not None:
                add(separation, window.sign * window.inner, window.sign, 'lift', i)
                if isfinite(window.outer):
                    add(separation, window.sign * window.outer, -window.sign, 'lift', i)
        else:
            add(path, body.floor, -1, 'impact', i)
    if strength:
        if region:
            add(separation, FORCE_BREAKS[region - 1], -1, 'branch', -1)
        if region < len(FORCE_BREAKS):
            add(separation, FORCE_BREAKS[region], 1, 'branch', 1)
    if not events:
        return 1.0, ()
    first = min(event[0] for event in events)
    return first, [(kind, index) for time, kind, index in events if abs(time - first) < 1e-12]


class Sample(NamedTuple):
    time: float
    player_y: float
    target_y: float
    player_v: float
    target_v: float
    work_allo: float
    work_gravity: float
    work_impact: float
    energy_residual: float
    max_abs_energy_residual: float
    player_mode: str
    target_mode: str


class Event(NamedTuple):
    time: float
    kind: str
    body: str
    detail: str | float
    separation: float
    player_v_before: float
    target_v_before: float
    player_v_after: float
    target_v_after: float


def trajectory(player, target, *, strength, duration, dt, gravity=G,
               restitution=0.0, switch=None, rest_speed=REST_SPEED, on_event=None):
    """Yield samples and optionally report every accepted event to on_event."""
    bodies = (player, target)
    names = ('player', 'target')
    for body in bodies:
        body.mode = ('bolt' if body.bolted else
                     'stick' if body.y == body.floor and body.v == 0 else 'free')
    initial_k = player.kinetic + target.kinetic
    initial_weighted_y = player.mass * player.y + target.mass * target.y
    inv_player, inv_target = (0.0 if b.bolted else 1 / b.mass for b in bodies)
    has_floor = player.floor is not None or target.floor is not None
    g_bound = gravity if has_floor or player.bolted != target.bolted else 0.0
    # Refine close-pass steps with dt too, using the reference time sqrt(delta / G).
    force_fraction = min(FORCE_STEP_FRACTION, dt * sqrt(G / DELTA))
    work_allo = work_impact = peak_residual = 0.0
    segments = ((0.0, duration, strength),) if switch is None else (
        (0.0, switch[0], strength), (switch[0], duration, switch[1])
    )
    d = target.y - player.y
    for start, stop, strength in segments:
        count = ceil((stop - start) / dt)
        h = (stop - start) / count
        work_offset = work_allo + potential(d, strength)
        windows = tuple(release_window(sign * strength, gravity * b.mass)
                        if b.floor is not None and not b.bolted else None
                        for b, sign in zip(bodies, (-1, 1)))
        if start and on_event is not None:
            on_event(Event(start, 'strength-switch', 'pair', strength, d,
                           player.v, target.v, player.v, target.v))
        for body, name, window in zip(bodies, names, windows):
            if body.mode == 'stick' and window is not None and window.contains(d):
                body.mode = 'liftoff'
                if on_event is not None:
                    on_event(Event(start, 'liftoff', name, 'liftoff', d,
                                   player.v, target.v, player.v, target.v))
        if start == 0:
            yield Sample(0.0, player.y, target.y, player.v, target.v, 0.0, 0.0, 0.0,
                         0.0, 0.0, player.mode, target.mode)
        region = bisect_right(FORCE_BREAKS, d)
        strength_accel = abs(strength) * (inv_player + inv_target)
        for step in range(1, count + 1):
            step_end = start + step * h if step < count else stop
            remaining = h
            while remaining > 0:
                substep = remaining
                if strength_accel:
                    r = abs(d)
                    length = max(r, EPSILON)
                    speed = abs(player.v) + abs(target.v) if has_floor else abs(target.v - player.v)
                    accel = strength_accel / (r + DELTA)**2 + g_bound
                    rate = max(speed / length, sqrt(accel / length))
                    substep = min(substep, force_fraction / rate)
                paths = flight(player, target, inv_player, inv_target, gravity, strength, region, substep)
                separation = Motion(*(b - a for a, b in zip(*paths)))
                fraction, events = next_events(bodies, paths, windows, separation, region, strength)
                for body, path in zip(bodies, paths):
                    body.y = path.position(fraction)
                    body.v = path.slope(fraction) / substep
                for kind, index in events:
                    if kind == 'impact':
                        bodies[index].y = bodies[index].floor
                d = target.y - player.y
                logging = on_event is not None and events
                if logging:
                    pre_v = (player.v, target.v)
                    pre_region = region
                for kind, index in events:
                    if kind == 'branch':
                        region += index
                    elif kind == 'lift':
                        bodies[index].mode = 'liftoff'
                    else:
                        body, window = bodies[index], windows[index]
                        before = body.kinetic
                        outgoing = -restitution * body.v
                        supports = window is None or not window.contains(d)
                        if supports and (outgoing == 0 or restitution < 1 and outgoing <= rest_speed):
                            body.mode, body.v = 'stick', 0.0
                        elif outgoing == 0:
                            body.mode, body.v = 'liftoff', 0.0
                        else:
                            body.mode, body.v = 'rebound', outgoing
                        work_impact += body.kinetic - before
                remaining -= substep * fraction
                if logging:
                    time = step_end - remaining
                    for kind, index in events:
                        if kind == 'branch':
                            level = FORCE_BREAKS[min(pre_region, pre_region + index)]
                            pre_region += index
                            on_event(Event(time, 'force-branch', 'pair', level, d,
                                           *pre_v, player.v, target.v))
                        else:
                            mode = bodies[index].mode
                            name = names[index]
                            on_event(Event(time, 'liftoff' if kind == 'lift' else kind,
                                           name, mode, d, *pre_v, player.v, target.v))
                            if kind == 'impact' and mode == 'liftoff':
                                on_event(Event(time, 'liftoff', name, mode, d,
                                               *pre_v, player.v, target.v))
                work_allo = work_offset - potential(d, strength)
                work_gravity = -gravity * (player.mass * player.y + target.mass * target.y
                                           - initial_weighted_y)
                residual = (player.kinetic + target.kinetic - initial_k
                            - work_allo - work_gravity - work_impact)
                peak_residual = max(peak_residual, abs(residual))
            yield Sample(step_end,
                         player.y, target.y, player.v, target.v, work_allo,
                         work_gravity, work_impact, residual, peak_residual, player.mode, target.mode)


def setup(scenario, mass_ratio):
    # Positions are centers of mass; contact heights need not coincide.
    floor = 1.0 if scenario != 'free' else None
    return Body(1.0, 0.0, 1.0, floor), Body(
        0.0, 0.0, mass_ratio, floor=0.0 if scenario == 'floor' else None,
        bolted=scenario == 'bolt',
    )


def run(scenario, mass_ratio, ratio, **kwargs):
    player, target = setup(scenario, mass_ratio)
    # ratio = initial upward allomantic force on player / player weight.
    scale = G * (abs(player.y - target.y) + DELTA)**2
    switch = kwargs.pop('switch', None)
    if switch is not None:
        switch = switch[0], switch[1] * scale
    return trajectory(player, target, strength=ratio * scale, switch=switch, **kwargs)


CASES = tuple(product(
    ('floor', 'bolt', 'free'), (0.01, 0.1, 1.0, 10.0),
    (-2.0, -1.0, -0.5, 0.5, 0.9, 1.0, 1.1, 1.5, 2.0, 4.0),
    (0.0, 0.5, 1.0), (0.004, 0.002, 0.001),
))
CASE_FIELDS = ('scenario', 'mass_ratio', 'force_weight_ratio', 'restitution', 'dt')
METRIC_FIELDS = ('peak_player_y', 'final_player_y', 'final_player_v',
                 'work_allo', 'work_impact', 'max_abs_energy_residual',
                 'final_player_mode', 'final_target_mode')
SWEEP_FIELDS = ('case', *CASE_FIELDS, *METRIC_FIELDS)


def sweep_case(index):
    scenario, mass_ratio, ratio, restitution, dt = CASES[index]
    peak = 0.0
    for sample in run(scenario, mass_ratio, ratio, duration=3.0,
                      dt=dt, restitution=restitution):
        peak = max(peak, sample.player_y)
    return (index, *CASES[index], peak, sample.player_y, sample.player_v,
            sample.work_allo, sample.work_impact, sample.max_abs_energy_residual,
            sample.player_mode, sample.target_mode)


def sweep(shard, shards, workers, out):
    writer = csv.writer(out)
    writer.writerow(SWEEP_FIELDS)
    indices = range(shard, len(CASES), shards)
    if workers == 1:
        writer.writerows(map(sweep_case, indices))
    else:
        with ProcessPoolExecutor(max_workers=min(workers, len(indices))) as pool:
            writer.writerows(pool.map(sweep_case, indices, chunksize=8))


def merge(paths, out):
    rows = {}
    for path in paths:
        with path.open(newline='') as source:
            reader = csv.reader(source)
            if next(reader, None) != list(SWEEP_FIELDS):
                raise ValueError(f'{path}: unexpected sweep columns')
            for row in reader:
                if len(row) != len(SWEEP_FIELDS):
                    raise ValueError(f'{path}: malformed sweep row')
                case = int(row[0])
                if case in rows:
                    raise ValueError(f'{path}: duplicate case {case}')
                if not 0 <= case < len(CASES) or row[1:6] != list(map(str, CASES[case])):
                    raise ValueError(f'{path}: inconsistent parameters for case {case}')
                rows[case] = row
    if len(rows) != len(CASES):
        raise ValueError(f'missing {len(CASES) - len(rows)} sweep cases')
    writer = csv.writer(out)
    writer.writerow(SWEEP_FIELDS)
    writer.writerows(rows[case] for case in range(len(CASES)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest='command', required=True)
    single = commands.add_parser('run', help='write trajectory CSV')
    single.add_argument('--scenario', choices=('floor', 'bolt', 'free'), default='floor')
    single.add_argument('--mass-ratio', type=float, default=0.1)
    single.add_argument('--ratio', type=float, default=1.5, help='signed initial force / weight')
    single.add_argument('--dt', type=float, default=0.001)
    single.add_argument('--duration', type=float, default=3.0)
    single.add_argument('--restitution', type=float, default=0.0)
    single.add_argument('--rest-speed', type=float, default=REST_SPEED,
                        help='collapse a supported inelastic rebound at or below this speed (m/s)')
    single.add_argument('--switch', type=float, nargs=2, metavar=('TIME', 'RATIO'))
    single.add_argument('--events', type=Path, metavar='CSV',
                        help='write accepted event times and pre/post velocities to CSV')
    batch = commands.add_parser('sweep', help='write one sweep shard as CSV')
    batch.add_argument('--shard', type=int, default=0)
    batch.add_argument('--shards', type=int, default=1)
    batch.add_argument('--workers', type=int, default=1, help='local worker processes')
    combine = commands.add_parser('merge', help='validate and combine all sweep shards')
    combine.add_argument('paths', nargs='+', type=Path)
    args = parser.parse_args()
    if args.command == 'sweep':
        if not 0 <= args.shard < args.shards <= len(CASES):
            batch.error(f'require 0 <= shard < shards <= {len(CASES)}')
        if args.workers < 1:
            batch.error('workers must be positive')
        sweep(args.shard, args.shards, args.workers, sys.stdout)
    elif args.command == 'merge':
        try:
            merge(args.paths, sys.stdout)
        except (OSError, ValueError) as error:
            combine.error(str(error))
    else:
        if not all(map(isfinite, (args.mass_ratio, args.ratio, args.dt, args.duration,
                                  args.restitution, args.rest_speed, *(args.switch or ())))):
            single.error('numeric arguments must be finite')
        if min(args.mass_ratio, args.dt, args.duration, args.rest_speed) <= 0 or not 0 <= args.restitution <= 1:
            single.error('mass ratio, dt, duration and rest speed must be positive; restitution must be in [0, 1]')
        if args.switch is not None and not 0 < args.switch[0] < args.duration:
            single.error('switch time must be strictly inside the run')
        event_context = args.events.open('w', newline='') if args.events else nullcontext()
        with event_context as event_file:
            on_event = None
            if event_file is not None:
                event_writer = csv.writer(event_file)
                event_writer.writerow(Event._fields)
                on_event = event_writer.writerow
            writer = csv.writer(sys.stdout)
            writer.writerow(Sample._fields)
            writer.writerows(run(args.scenario, args.mass_ratio, args.ratio,
                                 duration=args.duration, dt=args.dt, rest_speed=args.rest_speed,
                                 restitution=args.restitution, switch=args.switch, on_event=on_event))


if __name__ == '__main__':
    main()
