"""Vertical Scadrial room: mechanics, steady optics and linear acoustic arrivals.

Run from this directory: python3 -B world.py
"""
import argparse
import json
import sys
from dataclasses import asdict, dataclass
from math import copysign, exp, isfinite, pi, sqrt

from simulate import Body, ForceLaw, force, trajectory


PUSH_LAW = ForceLaw(1.0, 0.1)
STRENGTH_PER_KG = 824040.0
CALIBRATION_STRENGTH = STRENGTH_PER_KG * 0.005


def _inverse_distance(d, strength, law):
    r = abs(d)
    return strength * (d / max(r, law.epsilon)) / (4 * max(r, law.epsilon))


def _exponential(d, strength, law, scale_m=7.59):
    r = abs(d)
    return strength / 4 * exp((1 - r) / scale_m) * (d / max(r, law.epsilon))


def _inverse_square(d, strength, law):
    """Inverse square outside the soft core, matched at one metre."""
    r = max(abs(d), law.epsilon)
    return strength * (d / r) / (4 * r**2)


_FALLOFFS = {'baseline': force, 'inverse-distance': _inverse_distance,
             'inverse-square': _inverse_square, 'exponential': _exponential}


FALLOFF_NAMES = (*_FALLOFFS, 'linear')


def allomantic_coupling(player_mass, metal_mass, burn, strength, user_exponent, metal_exponent):
    """Signed coupling normalized at a 70 kg user and 5 g of responsive metal."""
    if not all(isfinite(x) and 0 <= x <= 1 for x in (user_exponent, metal_exponent)):
        raise ValueError('mass exponents must be finite and between zero and one')
    if not isfinite(player_mass) or player_mass <= 0:
        raise ValueError('player inertial mass must be positive and finite')
    if not (metal_mass and burn and strength):
        return 0.0
    if user_exponent == 0 and metal_exponent == 1:
        return STRENGTH_PER_KG * metal_mass * burn * strength
    return (CALIBRATION_STRENGTH * burn * strength
            * (player_mass / 70.0)**user_exponent * (metal_mass / 0.005)**metal_exponent)


def radial_force_law(falloff, linear_range_m=6.0, exponential_scale_m=7.59):
    """Select a signed radial force shared by the vertical and spatial solvers."""
    if falloff == 'exponential':
        if not isfinite(exponential_scale_m) or exponential_scale_m <= 0:
            raise ValueError('exponential length scale must be positive and finite')
        if exponential_scale_m != 7.59:
            def exponential(d, strength, law):
                return _exponential(d, strength, law, exponential_scale_m)

            return exponential
    if falloff != 'linear':
        if falloff not in _FALLOFFS:
            raise ValueError(f'unknown falloff: {falloff}')
        return _FALLOFFS[falloff]
    if not isfinite(linear_range_m) or linear_range_m <= 0:
        raise ValueError('linear range must be positive and finite')

    def linear(d, strength, law):
        r = abs(d)
        return (1200.0 * (strength / CALIBRATION_STRENGTH)
                * max(0.0, 1 - r / linear_range_m) * (d / max(r, law.epsilon)))

    return linear


def force_comparison(distance_m, speed_m_s=0.0, *, cap_n=1200.0, power_w=10000.0):
    """Instantaneous model predictions for the same 5 g coin at full burn."""
    if (not isfinite(distance_m) or distance_m <= 0 or not isfinite(speed_m_s)
            or not all(isfinite(x) and x > 0 for x in (cap_n, power_w))):
        raise ValueError('invalid distance, axial speed, force cap or power budget')
    baseline = force(distance_m, CALIBRATION_STRENGTH, PUSH_LAW)
    capped = min(baseline, cap_n)
    if speed_m_s > 0 and capped * speed_m_s > power_w:
        capped = power_w / speed_m_s
    return {
        'softened_inverse_square_n': baseline,
        'inverse_distance_n': _inverse_distance(distance_m, CALIBRATION_STRENGTH, PUSH_LAW),
        'exponential_n': _exponential(distance_m, CALIBRATION_STRENGTH, PUSH_LAW),
        'baseline_with_force_and_power_caps_n': capped,
    }


@dataclass(frozen=True)
class Room:
    gravity: float = 9.81                  # m/s², downward
    sound_speed: float = 343.0             # m/s, still homogeneous air
    slab_to_receiver: float = 1.0          # m, direct acoustic path
    pressure_at_one_metre: float = 0.01    # Pa peak per N·s of slab impulse
    pulse_width: float = 0.002             # s, assumed source timescale
    lamp_y: float = 3.0                    # m, lamp above the experiment
    lamp_power: float = 10.0               # W, isotropic while lit
    lamp_on_s: float | None = None         # None means lit before the simulation
    refractive_index: float = 1.0          # uniform, nondispersive optical medium
    mist_extinction: float = 0.2           # 1/m, extinction along either ray
    floor_reflectance: float = 0.0         # ideal specular plane at y=0
    echo_distance: float = 3.0             # m, complete reflected sound path
    echo_reflection: float = 0.0           # signed pressure reflection coefficient


def evolve_world(player, target, *, metal_mass, burn, strength, room=Room(),
                 duration=1.0, dt=1/120, speed_limit=None, falloff='baseline',
                 force_cap_n=None, power_cap_w=None, linear_range_m=6.0,
                 player_mass_exponent=0.0, metal_mass_exponent=1.0):
    """Yield shared-time world samples; signed burn selects Push (+) or Pull (-).

    Mutates bodies through the existing uninterrupted reference trajectory.
    Readouts are numerical irradiance and pressure, not rendered media.
    """
    values = (duration, dt, room.sound_speed, room.slab_to_receiver, room.pulse_width,
              room.refractive_index)
    if not all(isfinite(x) and x > 0 for x in values):
        raise ValueError('duration, step, acoustic speed, distance and width must be positive')
    nonnegative = (metal_mass, strength, room.gravity, room.lamp_power,
                   room.mist_extinction, room.pressure_at_one_metre)
    if (not all(isfinite(x) and x >= 0 for x in nonnegative)
            or not isfinite(burn) or abs(burn) > 1 or metal_mass > target.mass
            or not isfinite(room.lamp_y) or not 0 <= room.floor_reflectance <= 1
            or not -1 <= room.echo_reflection <= 1):
        raise ValueError('invalid material, burn or room parameters')

    if room.lamp_on_s is not None and not isfinite(room.lamp_on_s):
        raise ValueError('lamp switch-on time must be finite')
    optical_seconds_per_metre = room.refractive_index / 299_792_458.0

    if room.echo_reflection and (not isfinite(room.echo_distance)
                                 or room.echo_distance <= room.slab_to_receiver):
        raise ValueError('echo path must be finite and longer than the direct path')

    coupling = allomantic_coupling(player.mass, metal_mass, burn, strength,
                                   player_mass_exponent, metal_mass_exponent)

    selected_force = radial_force_law(falloff, linear_range_m)

    for cap in (force_cap_n, power_cap_w):
        if cap is not None and (not isfinite(cap) or cap <= 0):
            raise ValueError('force and power caps must be positive and finite')
    def capped_force(d, strength, law, relative_velocity):
        raw = selected_force(d, strength, law)
        magnitude = abs(raw)
        if force_cap_n is not None:
            magnitude = min(magnitude, force_cap_n)
        along = copysign(1.0, raw) * relative_velocity
        if power_cap_w is not None and along > 0 and magnitude * along > power_cap_w:
            magnitude = power_cap_w / along
        return copysign(magnitude, raw)

    override = None if selected_force is force and force_cap_n is None and power_cap_w is None else capped_force
    arrivals = []
    paths = [(room.slab_to_receiver / room.sound_speed,
              room.pressure_at_one_metre / room.slab_to_receiver)]
    if room.echo_reflection:
        paths.append((room.echo_distance / room.sound_speed,
                      room.echo_reflection * room.pressure_at_one_metre / room.echo_distance))
    cursors = [0] * len(paths)
    width = room.pulse_width

    def record_impact(event):
        if event.kind != 'impact' or event.body != 'target':
            return
        impulse = target.mass * (event.target_v_after - event.target_v_before)
        arrivals.append((event.time, impulse))

    def pressure_at(time):
        pressure = 0.0
        for path, (delay, gain) in enumerate(paths):
            cursor = cursors[path]
            while cursor < len(arrivals) and time >= arrivals[cursor][0] + delay + 2 * width:
                cursor += 1
            cursors[path] = cursor
            for index in range(cursor, len(arrivals)):
                emission, impulse = arrivals[index]
                u = (time - (emission + delay)) / width
                if u <= 0:
                    break
                envelope = u if u < 1 else 2 - u
                pressure += gain * impulse * envelope * (1 - u) * 4
        return pressure

    def irradiance_at(distance, time):
        if room.lamp_on_s is not None and time < room.lamp_on_s + distance * optical_seconds_per_metre:
            return 0.0
        if distance == 0:
            raise ValueError('point lamp model undefined at the source')
        return room.lamp_power * exp(-room.mist_extinction * distance) / (4 * pi * distance**2)
    for state in trajectory(player, target, strength=coupling,
                            duration=duration, dt=dt, gravity=room.gravity,
                            law=PUSH_LAW, speed_limit=speed_limit,
                            on_event=record_impact, bounded_force=override):
        irradiance = irradiance_at(abs(room.lamp_y - state.target_y), state.time)
        if room.floor_reflectance and room.lamp_y > 0 and state.target_y >= 0:
            irradiance += room.floor_reflectance * irradiance_at(room.lamp_y + state.target_y, state.time)
        yield {'mechanics': state, 'irradiance_w_m2': irradiance,
               'pressure_pa': pressure_at(state.time)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--mode', choices=('push', 'pull', 'off'), default='push')
    parser.add_argument('--falloff', choices=FALLOFF_NAMES, default='baseline')
    parser.add_argument('--linear-range', type=float, default=6.0, help='linear cutoff in m')
    parser.add_argument('--player-mass', type=float, default=70.0, help='user inertial mass in kg')
    parser.add_argument('--mass-exponents', type=float, nargs=2, default=(0.0, 1.0),
                        metavar=('USER', 'METAL'), help='normalized mass exponents for the magical force')
    parser.add_argument('--force-cap', type=float, help='optional force cap in N')
    parser.add_argument('--power-cap', type=float, help='optional positive-power cap in W, evaluated at substep start')
    gravity = parser.add_mutually_exclusive_group()
    gravity.add_argument('--gravity', type=float, help='downward acceleration in m/s²')
    gravity.add_argument('--planet', type=float, nargs=2, metavar=('GM_M3_S2', 'RADIUS_M'),
                         help='derive local surface gravity for a spherical, nonrotating planet')
    parser.add_argument('--mist', type=float, default=Room.mist_extinction, help='optical extinction in 1/m')
    acoustic = parser.add_mutually_exclusive_group()
    acoustic.add_argument('--sound-speed', type=float, help='sound speed in m/s')
    acoustic.add_argument('--gas', type=float, nargs=3, metavar=('TEMPERATURE_K', 'MOLAR_MASS_KG', 'GAMMA'),
                          help='derive sound speed for a uniform ideal gas')
    parser.add_argument('--receiver-distance', type=float, default=Room.slab_to_receiver, help='distance from slab in m')
    parser.add_argument('--floor-reflectance', type=float, default=0.0)
    parser.add_argument('--lamp-on', type=float, help='time the lamp switches on, in world seconds')
    parser.add_argument('--refractive-index', type=float, default=1.0)
    parser.add_argument('--echo-distance', type=float, default=Room.echo_distance)
    parser.add_argument('--echo-reflection', type=float, default=0.0)
    parser.add_argument('--hz', type=int, default=8000, help='reference sampling rate in Hz')
    parser.add_argument('--seconds', type=float, default=0.5, help='simulated duration')
    parser.add_argument('--trace', action='store_true',
                        help='emit JSON Lines with a record for every sample and a final summary')
    args = parser.parse_args()
    if args.hz <= 0:
        parser.error('--hz must be positive')
    local_gravity = Room.gravity if args.gravity is None else args.gravity
    if args.planet is not None:
        gm, radius = args.planet
        if not all(isfinite(x) and x > 0 for x in args.planet):
            parser.error('--planet requires positive finite GM and radius')
        local_gravity = (gm / radius) / radius

    sound_speed = Room.sound_speed if args.sound_speed is None else args.sound_speed
    if args.gas is not None:
        temperature, molar_mass, gamma = args.gas
        if not all(isfinite(x) and x > 0 for x in args.gas) or gamma <= 1:
            parser.error('--gas requires positive finite temperature, molar mass, and gamma > 1')
        sound_speed = sqrt(gamma * 8.31446261815324 * temperature / molar_mass)

    room = Room(gravity=local_gravity, mist_extinction=args.mist, sound_speed=sound_speed,
                slab_to_receiver=args.receiver_distance, floor_reflectance=args.floor_reflectance,
                echo_distance=args.echo_distance, echo_reflection=args.echo_reflection,
                lamp_on_s=args.lamp_on, refractive_index=args.refractive_index)
    burn = {'push': 1.0, 'pull': -1.0, 'off': 0.0}[args.mode]
    samples = evolve_world(Body(1.0, 0.0, args.player_mass), Body(0.5, 0.0, 0.005, floor=0.025),
                           metal_mass=0.005, burn=burn, strength=1.0, room=room,
                           duration=args.seconds, dt=1/args.hz, speed_limit=8.0, falloff=args.falloff,
                           force_cap_n=args.force_cap, power_cap_w=args.power_cap,
                           linear_range_m=args.linear_range, player_mass_exponent=args.mass_exponents[0],
                           metal_mass_exponent=args.mass_exponents[1])
    peak = 0.0
    first_pressure_s = None
    try:
        for sample in samples:
            pressure = abs(sample['pressure_pa'])
            if pressure > 0.0 and first_pressure_s is None:
                first_pressure_s = sample['mechanics'].time
            peak = max(peak, pressure)
            if args.trace:
                print(json.dumps({'kind': 'sample', **sample,
                                  'mechanics': sample['mechanics']._asdict()}, allow_nan=False))
    except ValueError as error:
        parser.error(str(error))
    summary = {'mode': args.mode, 'falloff': args.falloff,
                      'force_cap_n': args.force_cap, 'power_cap_w': args.power_cap,
                      'linear_range_m': args.linear_range if args.falloff == 'linear' else None,
                      'sample_rate_hz': args.hz, 'room': asdict(room),
                      'planet_gm_radius': args.planet, 'ideal_gas_parameters': args.gas,
                      'player_mass_kg': args.player_mass, 'mass_exponents_user_metal': args.mass_exponents,
                      'first_sampled_pressure_s': first_pressure_s,
                      'final_mechanics': sample['mechanics']._asdict(),
                      'final_irradiance_w_m2': sample['irradiance_w_m2'],
                      'sampled_peak_pressure_pa': peak,
                      'theoretical_stationary_force_by_distance_m': {
                          d: force_comparison(d) for d in (1, 2, 5, 10, 30)
                      }}
    if args.trace:
        json.dump({'kind': 'summary', **summary}, sys.stdout, allow_nan=False)
        print()
    else:
        print(json.dumps(summary, indent=2, allow_nan=False))


if __name__ == '__main__':
    main()
