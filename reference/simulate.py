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
CONTACT_RECOVERY_S = 0.05
FADE_START = 0.75


@dataclass(frozen=True)
class ForceLaw:
    delta: float = DELTA
    epsilon: float = EPSILON

    def __post_init__(self):
        if not all(isfinite(x) and x > 0.0 for x in (self.delta, self.epsilon)):
            raise ValueError('delta and epsilon must be finite and positive')


REFERENCE_LAW = ForceLaw()


def force(d, strength, law=REFERENCE_LAW):
    """Uncapped force on the target, with signed separation d and strength σC."""
    r = abs(d)
    return strength * (d / max(r, law.epsilon)) / (r + law.delta)**2


def potential(d, strength, law=REFERENCE_LAW):
    """Uncapped pair potential, zero at infinite separation."""
    r = abs(d)
    delta, epsilon = law.delta, law.epsilon
    if r >= epsilon:
        return strength / (r + delta)
    x = (epsilon - r) / (r + delta)
    return strength * (1 / (epsilon + delta) + (
        log1p(x) - delta * x / (epsilon + delta)
    ) / epsilon)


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


def release_window(strength, weight, law):
    """Signed separations for which the uncapped force can lift a supported body."""
    magnitude = abs(strength)
    delta, epsilon = law.delta, law.epsilon
    peak = min(delta, epsilon)
    if magnitude * (peak / epsilon) <= weight * (peak + delta)**2:
        return None
    sign = 1 if strength > 0 else -1
    if not weight:
        return ReleaseWindow(sign, 0.0, inf)
    # The rising root is inside the soft core. For epsilon > delta the
    # force can also fall below the body's weight before leaving that core.
    q = epsilon * weight / magnitude
    root_term = 1 - 2 * q * delta + sqrt(max(0.0, 1 - 4 * q * delta))
    inner = 2 * q * delta**2 / root_term
    outer = root_term / (2 * q) if magnitude < weight * (epsilon + delta)**2 else sqrt(magnitude / weight) - delta
    return ReleaseWindow(sign, inner, outer)


def flight(player, target, inv_player, inv_target, gravity, strength, region, h, law):
    """RK4 advance within one force branch; return Hermite paths for event roots."""
    p = 0.0 if player.mode == 'stick' else inv_player
    t = 0.0 if target.mode == 'stick' else inv_target
    sign = -1 if region < 2 else 1
    soft = 0 < region < 3
    d = target.y - player.y
    v = target.v - player.v
    delta, epsilon = law.delta, law.epsilon

    def branch(s):
        # Extend the current branch across its endpoint for the trial step.
        # If it crosses a breakpoint, keep only the path up to the event.
        return strength * (s / epsilon if soft else sign) / (sign * s + delta)**2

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

    return (path(player, p, -1), path(target, t, 1)), drift_force, kick_force


def _fade(pair_force, relative_v, speed_limit):
    """Fade only motion the force would accelerate: separation for Push, closing for Pull."""
    along = relative_v if pair_force > 0 else -relative_v
    u = min(1.0, max(0.0, (along / speed_limit - FADE_START) / (1 - FADE_START)))
    return pair_force * (1 - u)**2 * (1 + 2 * u)


def _bound_force(faded, relative_v, p, t, gravity, h, speed_limit):
    if not faded or not (p or t):
        return faded
    sign = 1 if faded > 0 else -1
    along = sign * relative_v
    gravity_drift = sign * gravity * ((p != 0) - (t != 0)) * h
    available_speed = max(0.0, speed_limit - along - max(0.0, gravity_drift))
    return sign * min(abs(faded), available_speed / ((p + t) * h))


def limited_flight(player, target, inv_player, inv_target, gravity, raw_force, h, speed_limit,
                   recovery_force, recovery_progress):
    """Hold the bounded pair force until the first event or the end of this step."""
    p = 0.0 if player.mode == 'stick' else inv_player
    t = 0.0 if target.mode == 'stick' else inv_target
    relative_v = target.v - player.v
    faded = _fade(raw_force, relative_v, speed_limit)
    if recovery_progress < 1 and recovery_force * faded >= 0:
        # Restore only lost attenuation; a new fade may always reduce force.
        u = recovery_progress
        start = min(abs(recovery_force), abs(faded))
        faded = copysign(start + (abs(faded) - start) * u*u*(3 - 2*u), faded)
    applied = _bound_force(faded, relative_v, p, t, gravity, h, speed_limit)
    lifted = None
    # At most one body gets upward pair force. Test release with that body
    # mobile: taking it off its support also changes the impulse budget.
    if faded > 0 and target.mode == 'stick':
        mobile = _bound_force(faded, relative_v, p, inv_target, gravity, h, speed_limit)
        weight = target.mass * gravity
        if mobile > weight:
            t, applied, lifted = inv_target, mobile, 1
        else:
            applied = min(applied, weight)
    elif faded < 0 and player.mode == 'stick':
        mobile = _bound_force(faded, relative_v, inv_player, t, gravity, h, speed_limit)
        weight = player.mass * gravity
        if -mobile > weight:
            p, applied, lifted = inv_player, mobile, 0
        else:
            applied = max(applied, -weight)

    def path(body, inverse, direction):
        if not inverse:
            return Motion(body.y, 0.0, 0.0, 0.0)
        return Motion(body.y, body.v * h, 0.5 * (direction * applied * inverse - gravity) * h**2, 0.0)

    return (path(player, p, -1), path(target, t, 1)), applied, lifted


def next_events(bodies, paths, windows, separation, region, strength, breaks):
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
            add(separation, breaks[region - 1], -1, 'branch', -1)
        if region < len(breaks):
            add(separation, breaks[region], 1, 'branch', 1)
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
    mean_force_on_target: float
    momentum: float
    impulse_gravity: float
    impulse_support: float
    impulse_impact: float
    momentum_residual: float
    max_abs_momentum_residual: float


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
               restitution=0.0, switch=None, rest_speed=REST_SPEED, on_event=None,
               law=REFERENCE_LAW, speed_limit=None, bounded_force=None):
    """Yield samples and events. bounded_force takes separation, strength, law, relative velocity."""
    limited = speed_limit is not None
    if not limited and bounded_force is not None:
        raise ValueError('an alternate force requires the held-force integrator and a speed limit')
    if limited and (not isfinite(speed_limit) or speed_limit <= 0.0):
        raise ValueError('speed limit must be finite and positive')
    breaks = (-law.epsilon, 0.0, law.epsilon)
    bodies = (player, target)
    names = ('player', 'target')
    for body in bodies:
        body.mode = ('bolt' if body.bolted else
                     'stick' if body.y == body.floor and body.v == 0 else 'free')
    initial_k = player.kinetic + target.kinetic
    initial_momentum = player.mass * player.v + target.mass * target.v
    initial_weighted_y = player.mass * player.y + target.mass * target.y
    total_weight = (player.mass + target.mass) * gravity
    inv_player, inv_target = (0.0 if b.bolted else 1 / b.mass for b in bodies)
    has_floor = player.floor is not None or target.floor is not None
    g_bound = gravity if has_floor or player.bolted != target.bolted else 0.0
    # Refine close-pass steps with dt too, using the reference time sqrt(delta / G).
    force_fraction = min(FORCE_STEP_FRACTION, dt * sqrt(G / law.delta))
    work_allo = work_impact = peak_residual = 0.0
    support_impulse = impact_impulse = peak_momentum_residual = 0.0
    recovery_until = recovery_force = 0.0
    segments = ((0.0, duration, strength),) if switch is None else (
        (0.0, switch[0], strength), (switch[0], duration, switch[1])
    )
    d = target.y - player.y
    for start, stop, strength in segments:
        count = ceil((stop - start) / dt)
        h = (stop - start) / count
        if limited:
            windows = (None, None)
        else:
            work_offset = work_allo + potential(d, strength, law)
            windows = tuple(release_window(sign * strength, gravity * b.mass, law)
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
                         0.0, 0.0, player.mode, target.mode, 0.0, initial_momentum, 0.0, 0.0, 0.0, 0.0, 0.0)
        region = bisect_right(breaks, d)
        strength_accel = 0.0 if limited else abs(strength) * (inv_player + inv_target)
        for step in range(1, count + 1):
            step_end = start + step * h if step < count else stop
            remaining = h
            interval_impulse = 0.0
            while remaining > 0:
                substep = remaining
                if strength_accel:
                    r = abs(d)
                    length = max(r, law.epsilon)
                    speed = abs(player.v) + abs(target.v) if has_floor else abs(target.v - player.v)
                    accel = strength_accel / (r + law.delta)**2 + g_bound
                    rate = max(speed / length, sqrt(accel / length))
                    substep = min(substep, force_fraction / rate)
                if limited:
                    progress = max(0.0, 1 - (recovery_until - (step_end - remaining)) / CONTACT_RECOVERY_S)
                    raw = (force(d, strength, law) if bounded_force is None else
                           bounded_force(d, strength, law, target.v - player.v))
                    paths, kick, lifted = limited_flight(player, target, inv_player, inv_target, gravity,
                                                        raw, substep, speed_limit,
                                                        recovery_force, progress)
                    drift = kick
                    if lifted is not None:
                        bodies[lifted].mode = 'liftoff'
                        if on_event is not None:
                            on_event(Event(step_end - remaining, 'liftoff', names[lifted], 'liftoff', d,
                                           player.v, target.v, player.v, target.v))
                else:
                    paths, drift, kick = flight(player, target, inv_player, inv_target, gravity,
                                                strength, region, substep, law)
                separation = Motion(*(b - a for a, b in zip(*paths)))
                fraction, events = next_events(bodies, paths, windows, separation, region, strength, breaks)
                elapsed = substep * fraction
                # Velocity of the Hermite force contribution at the accepted endpoint.
                pair_impulse = elapsed * (kick + 3 * (drift - kick) * (1 - fraction))
                interval_impulse += pair_impulse
                if player.bolted or player.mode == 'stick':
                    support_impulse += player.mass * gravity * elapsed + pair_impulse
                if target.bolted or target.mode == 'stick':
                    support_impulse += target.mass * gravity * elapsed - pair_impulse
                for body, path in zip(bodies, paths):
                    body.y = path.position(fraction)
                    body.v = path.slope(fraction) / substep
                for kind, index in events:
                    if kind == 'impact':
                        bodies[index].y = bodies[index].floor
                end_d = target.y - player.y
                if limited:
                    # Exact work for a held force along this accepted displacement.
                    work_allo += kick * (end_d - d)
                else:
                    work_allo = work_offset - potential(end_d, strength, law)
                d = end_d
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
                        incoming = body.v
                        outgoing = -restitution * incoming
                        if limited:
                            # If an inelastic impact stops the body, decide
                            # whether it lifts on the next accepted interval.
                            stopped_relative_v = -player.v if index else target.v
                            raw = (force(d, strength, law) if bounded_force is None else
                                   bounded_force(d, strength, law, stopped_relative_v))
                            at_rest = _fade(raw, stopped_relative_v, speed_limit)
                            supports = outgoing == 0 or (at_rest if index else -at_rest) <= body.mass * gravity
                        else:
                            supports = window is None or not window.contains(d)
                        if supports and (outgoing == 0 or restitution < 1 and outgoing <= rest_speed):
                            body.mode, body.v = 'stick', 0.0
                            if limited:
                                recovery_until = step_end - remaining + elapsed + CONTACT_RECOVERY_S
                                recovery_force = kick
                        elif outgoing == 0:
                            body.mode, body.v = 'liftoff', 0.0
                        else:
                            body.mode, body.v = 'rebound', outgoing
                        work_impact += body.kinetic - before
                        impact_impulse += body.mass * (body.v - incoming)
                remaining -= elapsed
                time = step_end - remaining
                if logging:
                    for kind, index in events:
                        if kind == 'branch':
                            level = breaks[min(pre_region, pre_region + index)]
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
                work_gravity = -gravity * (player.mass * player.y + target.mass * target.y
                                           - initial_weighted_y)
                residual = (player.kinetic + target.kinetic - initial_k
                            - work_allo - work_gravity - work_impact)
                peak_residual = max(peak_residual, abs(residual))
                momentum = player.mass * player.v + target.mass * target.v
                gravity_impulse = -total_weight * time
                momentum_residual = momentum - initial_momentum - (gravity_impulse + support_impulse + impact_impulse)
                peak_momentum_residual = max(peak_momentum_residual, abs(momentum_residual))
            yield Sample(step_end,
                         player.y, target.y, player.v, target.v, work_allo, work_gravity, work_impact,
                         residual, peak_residual, player.mode, target.mode, interval_impulse / h, momentum,
                         gravity_impulse, support_impulse, impact_impulse, momentum_residual, peak_momentum_residual)


def setup(scenario, mass_ratio):
    # Positions are centers of mass; contact heights need not coincide.
    floor = 1.0 if scenario != 'free' else None
    return Body(1.0, 0.0, 1.0, floor), Body(
        0.0, 0.0, mass_ratio, floor=0.0 if scenario == 'floor' else None,
        bolted=scenario == 'bolt',
    )


def run(scenario, mass_ratio, ratio, *, law=REFERENCE_LAW, **kwargs):
    player, target = setup(scenario, mass_ratio)
    # ratio is the initial upward *uncapped* force on the player / weight.
    scale = G / -force(target.y - player.y, 1.0, law)
    switch = kwargs.pop('switch', None)
    if switch is not None:
        switch = switch[0], switch[1] * scale
    return trajectory(player, target, strength=ratio * scale, switch=switch, law=law, **kwargs)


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
    single.add_argument('--ratio', type=float, default=1.5, help='signed initial uncapped force / weight')
    single.add_argument('--delta', type=float, default=DELTA, help='denominator offset (m)')
    single.add_argument('--epsilon', type=float, default=EPSILON, help='soft core radius (m)')
    single.add_argument('--speed-limit', type=float, help='opt into a bounded pair speed along the force (m/s)')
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
        try:
            law = ForceLaw(args.delta, args.epsilon)
        except ValueError as error:
            single.error(str(error))
        if args.speed_limit is not None and (not isfinite(args.speed_limit) or args.speed_limit <= 0):
            single.error('speed limit must be finite and positive')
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
                                 restitution=args.restitution, switch=args.switch, on_event=on_event,
                                 law=law, speed_limit=args.speed_limit))


if __name__ == '__main__':
    main()
