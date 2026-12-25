"""Run identical Mistborn scenes under three force hypotheses; print SI JSON."""
import argparse
import json
from math import exp, isfinite

from spatial_world import Bubble, Point, Vec, evolve_spatial


def compare(tick_hz, separation_m=2.0, *, controls=False, force_cap_n=None,
            power_cap_w=None, planet=None, atmosphere=(288.15, 101325, .028965, 1.4),
            bubble_factor=8.0, bubble_radius_m=.2, bubble_sound_transport=False,
            lamp_frequency_hz=None, optical_clock_shift=False, extra_bubbles=(), mass_changes=(),
            player_mass_exponent=0.0, allomantic_strength=1.0,
            range_limit=None, target_metal_mass=None, target_response=1.0,
            target_force_threshold_n=0.0, velocity_fade_m_s=None, on_sample=None,
            seconds=.35, burn=-1, burn_changes=None,
            separate_metal_reserves=(.001, .001, .001, .001), rayleigh_550_m_inv=0.0,
            anchored_target=False, release_anchor_s=None, reference_force_n=.02,
            iron_frame_velocity=(0.0, 0.0, 0.0), iron_gravity_exponent=1.0,
            drag_areas_m2=(0.0, 0.0), target_mass_kg=.005, acoustic_wall=None,
            floor_refractive_index=1.5, lamp_power_w=10.0, lamp_on_s=0.0,
            lamp_position=(1.0, 1.0, 0.0), receiver_position=(1.0, .1, 0.0),
            target_velocity=(0.0, 0.0, 0.0), optical_doppler=False, wind_m_s=(0.0, 0.0, 0.0),
            acoustic_attenuation_m_inv=0.0, target_compression=(2000, 4),
            target_hardening_n_m=500):
    wind = Vec(*wind_m_s)
    calibrated_sound = not (bubble_sound_transport or wind.dot(wind))
    if not all(map(isfinite, target_velocity)):
        raise ValueError('target velocity must be finite')
    if not all(isfinite(x) for position in (lamp_position, receiver_position) for x in position):
        raise ValueError('lamp and receiver coordinates must be finite')
    lamp, receiver = Vec(*lamp_position), Vec(*receiver_position)
    if acoustic_wall is not None and not calibrated_sound:
        raise ValueError('wall echo requires still air without bubble sound transport')
    if not all(isfinite(area) and area >= 0 for area in drag_areas_m2):
        raise ValueError('drag areas must be finite and nonnegative')
    if not (isfinite(reference_force_n) and reference_force_n >= 0):
        raise ValueError('reference force must be finite and nonnegative')
    if burn_changes is None:
        burn_changes = ((.04, 1),) if seconds >= .04 else ()
    if not isfinite(player_mass_exponent):
        raise ValueError('player mass exponent must be finite')
    still = Vec(0, 0, 0)
    player = Point(Vec(0, .25 + separation_m, 0), still, 70, drag_areas_m2[0])
    target = Point(Vec(0, .25, 0), Vec(*target_velocity), target_mass_kg, drag_areas_m2[1])
    metal_mass = target.mass if target_metal_mass is None else target_metal_mass
    laws = {
        'inverse_distance': lambda d: 2 / d,
        'inverse_square': lambda d: (2 / d)**2,
        'exponential': lambda d: exp((2 - d) / 7.59),
    }
    if controls:
        laws = {'no_burn': None, 'no_bubble': laws['inverse_square'], **laws}
    scene_bubbles = (Bubble(target.position, bubble_radius_m, bubble_factor),) + tuple(
        Bubble(Vec(x, y, z), radius, factor) for x, y, z, radius, factor in extra_bubbles
    )
    for name, falloff in laws.items():
        bubbles = () if name == 'no_bubble' else scene_bubbles
        def radial_force(distance_m, burn, player_mass_kg, strength, **_):
            # Calibrate at 2 m and initial mass for unit burn and strength.
            mass_scale = (player_mass_kg / player.mass)**player_mass_exponent
            return reference_force_n * abs(burn) * strength * falloff(distance_m) * mass_scale

        # Energy-calibrated pressure assumes unscaled propagation.
        peak_pressure = 0.0 if calibrated_sound else None
        peak_echo_pressure = 0.0
        for row in evolve_spatial(
            player, target, seconds=seconds, dt=1 / tick_hz,
            burn=0 if falloff is None else burn,
            burn_changes=() if falloff is None else burn_changes,
            radial_force_override=None if falloff is None else radial_force,
            allomantic_strength=allomantic_strength,
            range_limit=range_limit, metal_mass=metal_mass,
            target_response=target_response, target_force_threshold_n=target_force_threshold_n,
            force_cap_n=force_cap_n, power_cap_w=power_cap_w,
            velocity_fade_m_s=velocity_fade_m_s,
            separate_metal_reserves=separate_metal_reserves,
            planet=planet, atmosphere=atmosphere, wind=wind,
            mass_changes=mass_changes,
            iron_frame_velocity=Vec(*iron_frame_velocity),
            iron_gravity_exponent=iron_gravity_exponent,
            anchored_target=anchored_target, release_anchor_s=release_anchor_s,
            bubbles=bubbles, bubble_sound_transport=bubble_sound_transport,
            lamp=lamp, lamp_on_s=lamp_on_s, floor_refractive_index=floor_refractive_index,
            lamp_power_w=lamp_power_w,
            lamp_frequency_hz=lamp_frequency_hz, optical_clock_shift=optical_clock_shift,
            optical_doppler=optical_doppler, bubble_light_transport=not optical_doppler,
            rayleigh_550_m_inv=rayleigh_550_m_inv,
            receiver=receiver, impact_acoustic_fraction=.1 if calibrated_sound else None,
            acoustic_wall=acoustic_wall,
            acoustic_attenuation_m_inv=acoustic_attenuation_m_inv,
            target_radius_m=.015, target_compression=target_compression,
            target_hardening_n_m=target_hardening_n_m,
            target_thermal=(288.15, 288.15, 385, .0001, .01, .4),
            target_emitting_area_m2=.0002, thermal_probe_hz=3e13,
        ):
            if on_sample is not None:
                on_sample(name, row)
            if peak_pressure is not None:
                peak_pressure = max(peak_pressure, abs(row['first_impact_pressure_pa']))
            if acoustic_wall is not None:
                peak_echo_pressure = max(peak_echo_pressure, abs(row['first_impact_echo_pressure_pa']))
        yield {
            'law': name, 'tick_hz': tick_hz,
            'initial_separation_m': separation_m,
            'reference_force_at_2m_n': reference_force_n,
            'duration_s': seconds,
            'wind_m_s': wind_m_s,
            'drag_areas_m2': drag_areas_m2,
            'target_initial_velocity_m_s': target_velocity,
            'target_final_velocity_m_s': row['coin_velocity_m_s'],
            'initial_burn': 0 if falloff is None else burn,
            'steel_reserve_kg': row['steel_reserve_kg'],
            'iron_reserve_kg': row['iron_reserve_kg'],
            'burn_changes': () if falloff is None else burn_changes,
            'bubble_factor': bubble_factor if bubbles else None,
            'bubble_radius_m': bubble_radius_m if bubbles else None,
            'extra_bubbles': extra_bubbles if bubbles else (),
            'bubble_sound_transport': bubble_sound_transport and bool(bubbles),
            'planet': None if planet is None else {'gm_m3_s2': planet[0], 'radius_m': planet[1]},
            'force_cap_n': force_cap_n,
            'power_cap_w': power_cap_w,
            'velocity_fade_m_s': velocity_fade_m_s,
            'target_allomantic_impulse_ns': row['target_allomantic_impulse_ns'],
            'initially_anchored_target': anchored_target,
            'release_anchor_s': release_anchor_s,
            'anchor_impulse_ns': row['anchor_impulse_ns'],
            'allomantic_work_j': row['allomantic_work_j'],
            'mass_changes': mass_changes,
            'iron_frame_velocity_m_s': iron_frame_velocity,
            'iron_gravity_exponent': iron_gravity_exponent,
            'player_final_velocity_m_s': row['player_velocity_m_s'],
            'player_mass_exponent': player_mass_exponent,
            'allomantic_strength': allomantic_strength,
            'range_limit': range_limit,
            'target_metal_mass_kg': metal_mass,
            'target_mass_kg': target_mass_kg,
            'target_response': target_response,
            'target_force_threshold_n': target_force_threshold_n,
            'player_final_mass_kg': row['player_mass_kg'],
            'iron_kinetic_energy_change_j': row['mass_change_kinetic_j'],
            'iron_potential_energy_change_j': row['mass_change_potential_j'],
            'impact_s': row['first_impact_time_s'],
            'surface_atmosphere': dict(zip(('temperature_k', 'pressure_pa',
                                           'molar_mass_kg_mol', 'heat_capacity_ratio'), atmosphere)),
            'still_air_sound_speed_m_s': row['still_air_sound_speed_m_s'],
            'first_impact_sound_transit_s': row['first_impact_sound_transit_s'],
            'direct_light_transit_s': row['direct_light_transit_s'],
            'lamp_frequency_hz': lamp_frequency_hz,
            'lamp_power_w': lamp_power_w,
            'lamp_on_s': lamp_on_s,
            'lamp_position_m': lamp_position,
            'receiver_position_m': receiver_position,
            'rayleigh_550_m_inv': rayleigh_550_m_inv,
            'optical_clock_shift': optical_clock_shift,
            'target_light_frequency_hz': row['target_light_frequency_hz'],
            'optical_doppler': optical_doppler,
            'reflected_target_light_frequency_hz': row.get('reflected_target_light_frequency_hz'),
            'impact_loss_j': row['first_impact_normal_energy_loss_j'],
            'shortening_m': row['target_permanent_shortening_m'],
            'target_compression': target_compression,
            'target_hardening_n_m': target_hardening_n_m,
            'first_impact_peak_force_n': row['first_impact_peak_force_n'],
            'peak_sampled_pressure_pa': peak_pressure,
            'acoustic_wall': acoustic_wall,
            'acoustic_attenuation_m_inv': acoustic_attenuation_m_inv,
            'first_impact_echo_arrival_s': row['first_impact_echo_arrival_s'],
            'peak_sampled_echo_pressure_pa': None if acoustic_wall is None else peak_echo_pressure,
            'target_local_time_s': row['target_local_time_s'],
            'target_temperature_k': row['target_temperature_k'],
            'incident_irradiance_w_m2': row['irradiance_w_m2'],
            'floor_refractive_index': floor_refractive_index,
            'direct_irradiance_w_m2': row['direct_irradiance_w_m2'],
            'reflected_irradiance_w_m2': row['reflected_irradiance_w_m2'],
            'reflected_light_transit_s': row['reflected_light_transit_s'],
            'receiver_thermal_irradiance_w_m2_hz': row['receiver_thermal_spectral_irradiance_w_m2_hz'],
        }


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--tick-hz', type=int, default=8000)
    parser.add_argument('--separation-m', type=float, default=2.0,
                        help='initial distance in metres; the force calibration stays at 2 m')
    parser.add_argument('--controls', action='store_true',
                        help='include no-burn and inverse-square-without-bubble controls')
    parser.add_argument('--force-cap-n', type=float, help='maximum force per link in newtons')
    parser.add_argument('--power-cap-w', type=float, help='maximum net mechanical input in watts')
    parser.add_argument('--planet', nargs=2, type=float, metavar=('GM_M3_S2', 'RADIUS_M'),
                        help='use spherical gravity while keeping the same surface atmosphere')
    parser.add_argument('--atmosphere', nargs=4, type=float,
                        metavar=('K', 'PA', 'KG_MOL', 'GAMMA'),
                        default=(288.15, 101325, .028965, 1.4),
                        help='surface atmosphere: temperature, pressure, molar mass, heat capacity ratio')
    parser.add_argument('--bubble-factor', type=float, default=8.0,
                        help='local clock rate: greater than one speeds time, below one slows it')
    parser.add_argument('--bubble-radius-m', type=float, default=.2,
                        help='radius of the bubble centered at the initial target position')
    parser.add_argument('--bubble-sound-transport', action='store_true',
                        help='scale sound transit inside the bubble; omit calibrated pressure')
    parser.add_argument('--lamp-frequency-hz', type=float, default=5.45e14,
                        help='emitted light frequency in Hz')
    parser.add_argument('--optical-clock-shift', action='store_true',
                        help='use lamp/target clock-rate ratio instead of preserving color')
    parser.add_argument('--extra-bubble', nargs=5, type=float, action='append',
                        metavar=('X_M', 'Y_M', 'Z_M', 'RADIUS_M', 'FACTOR'),
                        help='add a fixed bubble in room coordinates; may be repeated')
    parser.add_argument('--change-mass', nargs=2, type=float, action='append',
                        metavar=('TIME_S', 'NEW_KG'),
                        help='schedule an Iron Feruchemy mass change; may be repeated')
    parser.add_argument('--player-mass-exponent', type=float, default=0.0,
                        help='scale force by (current mass / initial mass)^exponent')
    parser.add_argument('--strength', type=float, default=1.0,
                        help='intrinsic Allomantic strength relative to the reference user')
    parser.add_argument('--range-limit', nargs=2, type=float, metavar=('METRES_AT_5G', 'EXPONENT'),
                        help='hard cutoff scaled by responsive metal mass')
    parser.add_argument('--target-mass', type=float, default=.005,
                        help='total target mass in kg')
    parser.add_argument('--target-metal-mass', type=float,
                        help='responsive metal mass in kg; defaults to the total mass')
    parser.add_argument('--target-response', type=float, default=1.0,
                        help='fraction of Allomantic force coupled to the target, from 0 to 1')
    parser.add_argument('--target-force-threshold', type=float, default=0.0, metavar='NEWTONS',
                        help='subtract this resistance from the force before applying the link')
    parser.add_argument('--velocity-fade', type=float, metavar='M_S',
                        help='axial speed at which force in the direction of motion is halved')
    parser.add_argument('--trace', action='store_true',
                        help='emit JSON Lines with every simulation sample and final summaries')
    parser.add_argument('--seconds', type=float, default=.35, help='room-clock duration')
    parser.add_argument('--burn', type=float,
                        help='initial burn: positive Push, negative Pull, zero off')
    parser.add_argument('--change-burn', nargs=2, type=float, action='append',
                        metavar=('TIME_S', 'BURN'), help='replace the default burn schedule; repeatable')
    parser.add_argument('--separate-metal-reserves', nargs=4, type=float,
                        metavar=('STEEL_KG', 'STEEL_KG_S', 'IRON_KG', 'IRON_KG_S'),
                        default=(.001, .001, .001, .001),
                        help='initial reserves and burn rates at unit burn')
    parser.add_argument('--rayleigh-550', type=float, default=0.0, metavar='M_INV',
                        help='additional optical extinction at 550 nm, scaled by frequency to the fourth power')
    parser.add_argument('--anchored-target', action='store_true',
                        help='fix the target at its initial position with a rigid support')
    parser.add_argument('--release-anchor', type=float, metavar='TIME_S',
                        help='release the fixed target at this room-clock time')
    parser.add_argument('--reference-force-n', type=float, default=.02,
                        help='uncapped force at 2 m with unit burn, unit strength and initial mass')
    parser.add_argument('--iron-frame-velocity', nargs=3, type=float, default=(0.0, 0.0, 0.0),
                        metavar=('VX', 'VY', 'VZ'),
                        help='momentum-preserving Iron frame velocity in room coordinates (m/s)')
    parser.add_argument('--iron-gravity-exponent', type=float, default=1.0,
                        help='0 keeps gravitational mass fixed; 1 scales it with inertial mass')
    parser.add_argument('--drag-areas', nargs=2, type=float, default=(0.0, 0.0),
                        metavar=('PLAYER_CD_A_M2', 'TARGET_CD_A_M2'),
                        help='quadratic drag coefficients times projected areas in square metres')
    parser.add_argument('--acoustic-wall', nargs=2, type=float, metavar=('X_M', 'REFLECTION'),
                        help='add a plane wall with a pressure reflection coefficient')
    parser.add_argument('--floor-refractive-index', type=float, default=1.5,
                        help='dielectric refractive index used for floor reflections')
    parser.add_argument('--lamp-power', type=float, default=10.0,
                        help='isotropic emitted optical power in watts; zero turns the lamp off')
    parser.add_argument('--lamp-on', type=float, default=0.0,
                        help='room-clock time at which the lamp switches on')
    parser.add_argument('--lamp-position', nargs=3, type=float, default=(1.0, 1.0, 0.0),
                        metavar=('X_M', 'Y_M', 'Z_M'), help='lamp position in room coordinates')
    parser.add_argument('--receiver-position', nargs=3, type=float, default=(1.0, .1, 0.0),
                        metavar=('X_M', 'Y_M', 'Z_M'), help='sound and infrared receiver in room coordinates')
    parser.add_argument('--target-velocity', nargs=3, type=float, default=(0.0, 0.0, 0.0),
                        metavar=('VX', 'VY', 'VZ'), help='initial target velocity in room coordinates (m/s)')
    parser.add_argument('--optical-doppler', action='store_true',
                        help='apply target-motion Doppler shift instead of bubble optics')
    parser.add_argument('--wind', nargs=3, type=float, default=(0.0, 0.0, 0.0),
                        metavar=('VX', 'VY', 'VZ'),
                        help='uniform wind in m/s; changes drag and sound transit, omits calibrated pressure')
    parser.add_argument('--acoustic-attenuation', type=float, default=0.0, metavar='M_INV',
                        help='exponential pressure attenuation per metre of sound path')
    parser.add_argument('--target-compression', nargs=2, type=float, default=(2000, 4),
                        metavar=('STIFFNESS_N_M', 'YIELD_N'), help='normal impact material parameters')
    parser.add_argument('--target-hardening', type=float, default=500, metavar='N_M',
                        help='increase in yield force per metre of permanent compression')
    args = parser.parse_args()
    if args.tick_hz <= 0:
        parser.error('--tick-hz must be positive')
    if not (isfinite(args.separation_m) and args.separation_m > 0):
        parser.error('--separation-m must be positive and finite')
    def emit_sample(law, sample):
        print(json.dumps({'kind': 'sample', 'law': law, **sample}, allow_nan=False))

    try:
        rows = compare(args.tick_hz, args.separation_m, controls=args.controls,
                            force_cap_n=args.force_cap_n, power_cap_w=args.power_cap_w,
                            planet=args.planet, atmosphere=args.atmosphere,
                            bubble_factor=args.bubble_factor, bubble_radius_m=args.bubble_radius_m,
                            bubble_sound_transport=args.bubble_sound_transport,
                            lamp_frequency_hz=args.lamp_frequency_hz,
                            rayleigh_550_m_inv=args.rayleigh_550,
                            optical_clock_shift=args.optical_clock_shift,
                            extra_bubbles=args.extra_bubble or (),
                            mass_changes=args.change_mass or (),
                            player_mass_exponent=args.player_mass_exponent,
                            allomantic_strength=args.strength, range_limit=args.range_limit,
                            reference_force_n=args.reference_force_n,
                            iron_frame_velocity=args.iron_frame_velocity,
                            iron_gravity_exponent=args.iron_gravity_exponent,
                            drag_areas_m2=args.drag_areas,
                            acoustic_wall=args.acoustic_wall,
                            acoustic_attenuation_m_inv=args.acoustic_attenuation,
                            floor_refractive_index=args.floor_refractive_index,
                            lamp_power_w=args.lamp_power,
                            lamp_on_s=args.lamp_on,
                            lamp_position=args.lamp_position, receiver_position=args.receiver_position,
                            target_mass_kg=args.target_mass,
                            target_compression=args.target_compression,
                            target_hardening_n_m=args.target_hardening,
                            target_velocity=args.target_velocity,
                            wind_m_s=args.wind,
                            optical_doppler=args.optical_doppler,
                            target_metal_mass=args.target_metal_mass,
                            target_response=args.target_response,
                            target_force_threshold_n=args.target_force_threshold,
                            velocity_fade_m_s=args.velocity_fade,
                            on_sample=emit_sample if args.trace else None,
                            seconds=args.seconds, burn=-1 if args.burn is None else args.burn,
                            anchored_target=args.anchored_target, release_anchor_s=args.release_anchor,
                            separate_metal_reserves=args.separate_metal_reserves,
                            burn_changes=(args.change_burn if args.change_burn is not None else
                                          () if args.burn is not None else None))
        if args.trace:
            for row in rows:
                print(json.dumps({'kind': 'summary', **row}, allow_nan=False))
        else:
            print(json.dumps(list(rows), indent=2, allow_nan=False))
    except ValueError as exc:
        parser.error(str(exc))
