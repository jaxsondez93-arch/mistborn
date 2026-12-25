"""3D point-mass reference: Push/Pull, still-air drag, floor and sensor arrival times."""
import argparse
import json
from dataclasses import dataclass
from math import atan2, ceil, cos, exp, expm1, isfinite, pi, sin, sqrt

from feruchemy import step_strength
from power_budget import bounded_kick
from world import FALLOFF_NAMES, PUSH_LAW, allomantic_coupling, radial_force_law


@dataclass(frozen=True)
class Vec:
    x: float
    y: float
    z: float

    def __add__(self, v):
        return Vec(self.x + v.x, self.y + v.y, self.z + v.z)

    def __sub__(self, v):
        return Vec(self.x - v.x, self.y - v.y, self.z - v.z)

    def __mul__(self, k):
        return Vec(self.x * k, self.y * k, self.z * k)

    def dot(self, v):
        return self.x * v.x + self.y * v.y + self.z * v.z

    def norm(self):
        return sqrt(self.dot(self))

    def cross(self, v):
        return Vec(self.y * v.z - self.z * v.y, self.z * v.x - self.x * v.z,
                   self.x * v.y - self.y * v.x)


@dataclass(frozen=True)
class Bubble:
    center: Vec
    radius: float
    clock_rate: float

    def __post_init__(self):
        if not all(isfinite(x) for x in (self.center.x, self.center.y, self.center.z)):
            raise ValueError('bubble center must be finite')
        if not all(isfinite(x) and x > 0 for x in (self.radius, self.clock_rate)):
            raise ValueError('bubble radius and clock rate must be positive and finite')

    def ray_interval(self, source, direction, distance):
        offset = self.center - source
        middle = offset.dot(direction)
        normal = offset - direction * middle
        radial_gap = self.radius**2 - normal.dot(normal)
        if radial_gap > 0:
            half = sqrt(radial_gap)
            start, stop = max(0.0, middle - half), min(distance, middle + half)
            if start < stop:
                return start, stop
        return None

    def transit_time(self, source, receiver, outside_speed):
        return _signal_time(source, receiver, outside_speed, (self,))


def _clock_path_mean(source, receiver, bubbles, *, signal=False):
    path = receiver - source
    distance = path.norm()
    if not bubbles:
        return 1.0
    if distance == 0:
        rate = 1.0
        for bubble in bubbles:
            offset = source - bubble.center
            if offset.dot(offset) <= bubble.radius**2:
                rate *= bubble.clock_rate
        return 1 / rate if signal else rate
    direction = path * (1 / distance)
    events = []
    for i, bubble in enumerate(bubbles):
        interval = bubble.ray_interval(source, direction, distance)
        if interval is not None:
            start, stop = interval
            events.extend(((start, i, True), (stop, i, False)))
    travel = previous = 0.0
    active = set()
    for position, index, entering in sorted(events):
        length = position - previous
        if length:
            for i in sorted(active):
                if signal:
                    length /= bubbles[i].clock_rate
                else:
                    length *= bubbles[i].clock_rate
            travel += length
        previous = position
        if entering:
            active.add(index)
        else:
            active.remove(index)
    return (travel + (distance - previous)) / distance


def _direct_transmission(source, receiver, bubbles, *, optical=False):
    """Normal-incidence approximation at stationary, lossless interfaces."""
    path = receiver - source
    distance = path.norm()
    if not distance:
        return 1.0
    direction = path * (1 / distance)
    jumps = {}
    for bubble in bubbles:
        interval = bubble.ray_interval(source, direction, distance)
        if interval is None:
            continue
        start, stop = interval
        if start < stop:
            if start > 0:
                jumps[start] = jumps.get(start, 1.0) * bubble.clock_rate
            if stop < distance:
                jumps[stop] = jumps.get(stop, 1.0) / bubble.clock_rate
    gain = 1.0
    for ratio in jumps.values():
        pressure_gain = 2 * (ratio / (1 + ratio))
        gain *= pressure_gain * (2 / (1 + ratio)) if optical else pressure_gain
    return gain


def _signal_time(source, receiver, speed, bubbles):
    return ((receiver - source).norm() / speed
            * _clock_path_mean(source, receiver, bubbles, signal=True))


@dataclass(frozen=True)
class Point:
    position: Vec
    velocity: Vec
    mass: float
    drag_area: float = 0.0  # C_d times projected area, m²


def evolve_spatial(player, coin, *, burn=0.0, seconds=0.5, dt=1/8000,
                   metal_mass=0.005, gravity=9.81, air_density=1.2,
                   lamp=Vec(2, 3, 1), receiver=Vec(1, 1, 2), sound_speed=343.0,
                   mass_change=None, lamp_on_s=None, floor_reflectance=0.0,
                   refractive_index=1.0, bubble=None, bubbles=(),
                   pressure_at_one_metre=0.01, pressure_width_s=0.002,
                   force_cap_n=None, power_cap_w=None, planet=None, restitution=0.0,
                   falloff='baseline', linear_range_m=6.0, allomantic_strength=1.0,
                   player_mass_exponent=0.0, metal_mass_exponent=1.0, atmosphere=None,
                   metal_reserve=None, target_response=1.0, wind=Vec(0, 0, 0),
                   velocity_fade_m_s=None, anchored_target=False, range_limit=None,
                   lamp_power_w=10.0, extinction_m_inv=0.2, mass_changes=(),
                   acoustic_attenuation_m_inv=0.0, exponential_scale_m=7.59, floor_friction=0.0,
                   iron_gravity_exponent=1.0, iron_frame_velocity=Vec(0, 0, 0), release_anchor_s=None,
                   pull_softening_m=0.0, bubble_signal_transport=True, strength_store=None,
                   strength_local_clock=False, bubble_light_transport=True,
                   bubble_sound_transport=True, fixed_anchors=(), opposing_anchors=(),
                   acoustic_impedance_boundaries=False, optical_impedance_boundaries=False,
                   impact_pulse_local_clock=False, lamp_frequency_hz=None,
                   optical_clock_shift=False, rayleigh_550_m_inv=0.0, optical_doppler=False,
                   impact_acoustic_fraction=None, acoustic_wall=None, burn_changes=(),
                   separate_metal_reserves=None, stratified_drag=False, radial_force_override=None,
                   strength_changes=(), acoustic_duct=None, impact_duct=None,
                   duct_amplitude_decay_s_inv=0.0, floor_reflection_phase_rad=None,
                   displaced_volumes_m3=(0.0, 0.0), target_thermal=None, floor_refractive_index=None,
                   strength_compounds=(), target_radius_m=0.0, target_spin=None,
                   target_force_threshold_n=0.0, linear_drag_kg_s=(0.0, 0.0),
                   target_compression=None, target_hardening_n_m=0.0, target_emitting_area_m2=0.0,
                   thermal_probe_hz=None, target_force_offset=None):
    """Yield a shared SI timeline in the room frame; y=0 is the floor.

    Fixed-step semi-implicit Euler, normal restitution at sample end.
    Impact arrivals are scheduled from that sampled contact, not exact crossing time.
    The atmosphere is an external drag reservoir, not a solved fluid.
    linear_drag_kg_s gives player and target linear drag coefficients in
    addition to quadratic drag. Both act relative to the medium velocity.
    Uniform subsonic wind advects sound and changes drag, not light.
    By default bubbles scale travel time along optical and acoustic rays;
    Either signal can opt out independently; bubble_signal_transport=False
    disables both transport effects without changing local clocks.
    Local clock readouts integrate bubble rates along each step's straight
    displacement; they do not rescale the mechanical equations or burn.
    atmosphere=(kelvin, pascals, kg/mol, heat capacity ratio) overrides
    air_density and sound_speed with a uniform ideal-gas model.
    metal_reserve=(initial kg, full-burn kg/s) uses world time and consumes
    metal at abs(burn) times the full-burn rate, even without a target.
    burn_changes contains (room seconds, signed burn) events that change the
    command at exact step boundaries. separate_metal_reserves optionally
    supplies (steel kg, steel kg/s, iron kg, iron kg/s) instead of a shared pool.
    Mass events preserve momentum relative to iron_frame_velocity in m/s.
    Gravitational mass scales as initial_mass * (inertial_mass / initial_mass)**iron_gravity_exponent.
    Their cumulative energy accounting uses the floor as the zero of potential.
    strength_store=(reserve, signed strength request, capacity) runs the
    prototype Feruchemical strength model in room time unless strength_local_clock
    is true. It does not change Allomantic strength. The reported multiplier
    averages the preceding step in the selected clock.
    strength_changes contains (room seconds, signed strength request) events.
    Events change the request, not the existing reserve or clock basis.
    strength_compounds contains (room seconds, source charge, gain) events.
    Each consumes a separately supplied one-shot charged metalmind; the
    output enters the active strength store up to capacity. Gain is a model
    input, not a canon constant. Charge units are baseline-strength seconds.
    radial_force_override receives keyword arguments distance_m, axial_speed_m_s,
    player_mass_kg, metal_mass_kg, burn, and strength (intrinsic Allomancy).
    It replaces the built-in falloff and mass/strength scaling, returning a
    nonnegative force in newtons before target response, caps and softening.
    Fixed links use the same target metal mass, with signed burn set by polarity.
    target_force_threshold_n subtracts a hypothesized resistance from the
    primary link's available force; it does not change the target's inertia.
    acoustic_duct=(length_m, initial_mode_pressures_pa) solves independent
    longitudinal modes in a closed 1D duct on 0 <= x <= length_m, from rest.
    Mode amplitudes start at mode 1. Receiver x samples the field in room time.
    The duct is independent of the separate impact ray model. A uniform
    amplitude decay rate in inverse room seconds models acoustic losses.
    impact_duct=(length_m, area_m2, mode_count) instead starts a quiet duct
    and projects the first impact's acoustic energy onto pressure modes.
    This replaces impact rays, using a truncated, instantaneous source.
    target_thermal=(initial K, ambient K, specific heat J/(kg K),
    effective absorbing area m², conductance W/K, impact heat fraction)
    evolves a uniform target temperature. Irradiance is held per step.
    target_emitting_area_m2 is emissivity times surface area for gray-body
    exchange with an ambient enclosure at the specified thermal temperature.
    thermal_probe_hz samples the gray-body spectrum and its instantaneous
    isotropic free-space irradiance at the receiver (no delay or extinction).
    target_radius_m puts the target center one radius above floor contact.
    Acoustics originate at the contact point, not the center. With target_spin
    (room-frame rad/s), a solid sphere exchanges spin and translation at floor
    contact. A target_force_offset selects a point relative to the sphere
    center in room axes (not a material point following the spin). The link
    remains straight and its torque shares the power cap. No aerodynamic torque.
    target_compression=(stiffness N/m, yield force N) replaces target
    restitution with a lumped elastoplastic normal impact. Optional hardening
    raises subsequent yield force per metre of accumulated plastic shortening.
    Permanent shortening reduces the contact height; contact duration is unresolved.
    floor_refractive_index enables unpolarized Fresnel reflection at a
    lossless dielectric floor; refractive_index is the incident medium.
    """
    if not isfinite(floor_friction) or floor_friction < 0:
        raise ValueError('floor friction must be finite and nonnegative')

    def tangential_impulse(velocity, effective_mass, normal_impulse):
        tangent = Vec(velocity.x, 0, velocity.z)
        speed = tangent.norm()
        return tangent * (-min(effective_mass, floor_friction * normal_impulse / speed) if speed else 0)

    if not isfinite(acoustic_attenuation_m_inv) or acoustic_attenuation_m_inv < 0:
        raise ValueError('acoustic pressure attenuation must be finite and nonnegative')
    if not all(isfinite(component) for component in (wind.x, wind.y, wind.z)):
        raise ValueError('wind velocity must be finite')
    player_linear_drag, target_linear_drag = linear_drag_kg_s
    if not all(isfinite(k) and k >= 0 for k in (player_linear_drag, target_linear_drag)):
        raise ValueError('linear drag coefficients must be finite and nonnegative')
    def drag_delta(relative, linear_dt, quadratic_dt):
        # Exact velocity update for du/dt = -a*u - b*|u|*u with fixed coefficients.
        linear_loss = -expm1(-linear_dt) if linear_dt else 0.0
        if linear_dt:
            quadratic_dt *= linear_loss / linear_dt
        return relative * (-(linear_loss + quadratic_dt) / (1 + quadratic_dt))
 
    if stratified_drag and atmosphere is None:
        raise ValueError('stratified drag requires an ideal-gas atmosphere at floor level')
    if atmosphere is not None:
        temperature, pressure, molar_mass, gamma = atmosphere
        if not (all(isfinite(x) and x > 0 for x in atmosphere) and gamma > 1):
            raise ValueError('ideal gas needs positive finite parameters and gamma greater than one')
        thermal_speed_squared = 8.314462618 * temperature / molar_mass
        air_density = pressure / thermal_speed_squared
        sound_speed = sqrt(gamma * thermal_speed_squared)

    if not all(isfinite(x) and x > 0 for x in (seconds, dt, player.mass, coin.mass, sound_speed, pressure_width_s)):
        raise ValueError('duration, step, masses and sound speed must be positive and finite')
    if not all(isfinite(x) and x >= 0 for x in (metal_mass, gravity, air_density, player.drag_area,
                                                coin.drag_area, pressure_at_one_metre)):
        raise ValueError('invalid metal mass, gravity or drag parameters')
    if not -1 <= burn <= 1 or metal_mass > coin.mass:
        raise ValueError('invalid burn or metal mass')
    if not 0 <= restitution <= 1:
        raise ValueError('restitution must be between zero and one')
    if not (isfinite(target_radius_m) and target_radius_m >= 0):
        raise ValueError('target radius must be finite and nonnegative')
    if target_force_offset is not None and (
            target_spin is None or not target_force_offset.norm() <= target_radius_m):
        raise ValueError('offset force needs target spin and a finite point within the target radius')
    if target_spin is not None:
        if not (target_radius_m > 0 and all(map(isfinite, (target_spin.x, target_spin.y, target_spin.z)))):
            raise ValueError('target spin requires a positive radius and finite angular velocity')
        target_inertia = .4 * coin.mass * target_radius_m**2
        if not (isfinite(target_inertia) and target_inertia > 0):
            raise ValueError('target moment of inertia must be finite and positive')
        spin_per_impulse = target_radius_m / target_inertia
    target_contact_height = target_radius_m
    compression_sample = {}
    if not (isfinite(target_hardening_n_m) and target_hardening_n_m >= 0
            and (target_compression is not None or not target_hardening_n_m)):
        raise ValueError('hardening requires target compression and a finite nonnegative slope')
    if target_compression is not None:
        stiffness, yield_force = target_compression
        if not (all(isfinite(x) and x > 0 for x in target_compression)
                and target_radius_m > 0 and target_spin is None):
            raise ValueError('target compression needs positive stiffness, yield force and radius, without spin')
        elastic_limit = .5 * yield_force * (yield_force / stiffness)
        compression_sample = {'target_permanent_shortening_m': 0.0, 'first_impact_peak_force_n': None}
    if player.position.y < 0 or coin.position.y < target_radius_m:
        raise ValueError('initial bodies must not intersect the floor')
    if (not isfinite(refractive_index) or refractive_index <= 0
            or not 0 <= floor_reflectance <= 1
            or not all(isfinite(x) and x >= 0 for x in (lamp_power_w, extinction_m_inv))
            or lamp_on_s is not None and not isfinite(lamp_on_s)):
        raise ValueError('invalid optical parameters')
    wind_speed = wind.norm()
    if wind_speed >= sound_speed:
        raise ValueError('wind must be subsonic for the acoustic travel model')

    light_speed = 299_792_458.0 / refractive_index
    image_lamp = Vec(lamp.x, -lamp.y, lamp.z)

    active_bubbles = (*bubbles, bubble) if bubble is not None else tuple(bubbles)
    anchor_links = tuple((a, 1) for a in fixed_anchors) + tuple((a, -1) for a in opposing_anchors)
    if any(not all(isfinite(c) for c in (a.x, a.y, a.z)) for a, _ in anchor_links):
        raise ValueError('fixed anchor positions must be finite')

    duct_modes = ()
    if not (isfinite(duct_amplitude_decay_s_inv) and duct_amplitude_decay_s_inv >= 0):
        raise ValueError('duct amplitude decay must be finite and nonnegative')
    if duct_amplitude_decay_s_inv and acoustic_duct is None and impact_duct is None:
        raise ValueError('duct amplitude decay requires an acoustic or impact duct')
    if impact_duct is not None:
        duct_length, duct_area, mode_count = impact_duct
        if (acoustic_duct is not None or acoustic_wall is not None or impact_acoustic_fraction is None
                or not (isfinite(duct_length) and duct_length > 0 and 0 <= receiver.x <= duct_length
                        and isfinite(duct_area) and duct_area > 0 and isinstance(mode_count, int)
                        and 2 <= mode_count <= 4096 and air_density > 0 and not wind_speed and not active_bubbles)):
            raise ValueError('impact duct needs an acoustic fraction, still air without bubbles, no other duct or wall, positive dimensions, an inside receiver, and 2–4096 modes')
    if acoustic_duct is not None:
        length, amplitudes = acoustic_duct
        if not (isfinite(length) and 0 < length and 0 <= receiver.x <= length
                and air_density > 0 and not wind_speed and not active_bubbles):
            raise ValueError('duct requires receiver inside its length and still uniform air without bubbles')
        if not amplitudes or not all(isfinite(a) for a in amplitudes):
            raise ValueError('duct requires finite initial pressure mode amplitudes')
        duct_modes = tuple(
            (k * sound_speed, amplitude * cos(k * receiver.x),
             amplitude * sin(k * receiver.x) / (air_density * sound_speed))
            for n, amplitude in enumerate(amplitudes, 1) if amplitude
            for k in (n * pi / length,))

    optical_bubbles = active_bubbles if bubble_signal_transport and bubble_light_transport else ()
    acoustic_bubbles = active_bubbles if bubble_signal_transport and bubble_sound_transport else ()

    def irradiance(path_length, time, delay):
        if not lamp_power_w or (lamp_on_s is not None and time < lamp_on_s + delay):
            return 0.0
        if path_length == 0:
            raise ValueError('point lamp cannot coincide with the coin')
        return lamp_power_w * exp(-optical_extinction * path_length) / (4 * pi * path_length**2)

    schedule = list(mass_changes)
    if mass_change is not None:
        schedule.append(mass_change)
    for event_time, new_mass in schedule:
        if not (isfinite(event_time) and 0 <= event_time <= seconds
                and isfinite(new_mass) and new_mass > 0):
            raise ValueError('mass change requires an in-run time and positive finite mass')
    schedule.sort(key=lambda event: event[0])
    if any(schedule[i - 1][0] == schedule[i][0] for i in range(1, len(schedule))):
        raise ValueError('mass changes must use distinct times')
    events = iter(schedule)
    event_time, new_mass = next(events, (float('inf'), None))

    if velocity_fade_m_s is not None and not (isfinite(velocity_fade_m_s) and velocity_fade_m_s > 0):
        raise ValueError('velocity fade scale must be positive and finite')

    for cap in (force_cap_n, power_cap_w):
        if cap is not None and (not isfinite(cap) or cap <= 0):
            raise ValueError('force and power caps must be positive and finite')

    if planet is not None:
        gm, radius = planet
        if not all(isfinite(x) and x > 0 for x in planet):
            raise ValueError('planet GM and radius must be positive and finite')
        center = Vec(0, -radius, 0)

        def field(position):
            radial = position - center
            r = radial.norm()
            return radial * (-((gm / r) / r) / r)

        def potential_per_kg(position):
            r = (position - center).norm()
            # Rationalize r - radius to retain the small height above the surface.
            delta = (position.dot(position) + 2 * radius * position.y) / (r + radius)
            return (gm / r) * (delta / radius)
    else:
        downward = Vec(0, -gravity, 0)

        def field(position):
            return downward

        def potential_per_kg(position):
            return gravity * position.y

    force = radial_force_law(falloff, linear_range_m, exponential_scale_m)
    cutoff = float('inf')
    if range_limit is not None:
        reference_range, range_exponent = range_limit
        if not (isfinite(reference_range) and reference_range > 0 and 0 <= range_exponent <= 1):
            raise ValueError('range needs positive finite metres and an exponent between zero and one')
        cutoff = reference_range * (metal_mass / .005)**range_exponent
    if not 0 <= target_response <= 1:
        raise ValueError('target response must be between zero and one')
    if not (isfinite(target_force_threshold_n) and target_force_threshold_n >= 0):
        raise ValueError('target force threshold must be finite and nonnegative')
    if not isfinite(allomantic_strength) or allomantic_strength < 0:
        raise ValueError('Allomantic strength must be finite and nonnegative')

    burn_schedule = sorted(burn_changes)
    if any(not (0 <= time <= seconds and -1 <= command <= 1)
           for time, command in burn_schedule):
        raise ValueError('burn changes need in-run times and commands in [-1, 1]')
    if any(a[0] == b[0] for a, b in zip(burn_schedule, burn_schedule[1:])):
        raise ValueError('only one burn change is allowed per time')
    burn_events = iter(burn_schedule)
    burn_event_time, next_burn = next(burn_events, (float('inf'), None))
    burn_start = 0.0

    def coupling(mass):
        return allomantic_coupling(mass, metal_mass, burn, allomantic_strength,
                                   player_mass_exponent, metal_mass_exponent)

    if metal_reserve is not None and separate_metal_reserves is not None:
        raise ValueError('choose shared or separate metal reserves')
    pools = None
    pool_index = int(burn < 0)
    if separate_metal_reserves is not None:
        steel, steel_rate, iron, iron_rate = separate_metal_reserves
        pools = [steel, iron]
        rates = (steel_rate, iron_rate)
        if not all(isfinite(x) and x >= 0 for x in pools) or not all(isfinite(x) and x > 0 for x in rates):
            raise ValueError('metal reserves need nonnegative mass and positive finite burn rates')
        reserve_kg, full_rate = pools[pool_index], rates[pool_index]
    elif metal_reserve is not None:
        reserve_kg, full_rate = metal_reserve
        if not (isfinite(reserve_kg) and reserve_kg >= 0 and isfinite(full_rate) and full_rate > 0):
            raise ValueError('metal reserve needs nonnegative mass and positive finite burn rate')
    finite_reserve = metal_reserve is not None or pools is not None
    burn_rate = abs(burn) * full_rate if finite_reserve else 0.0
    depletion_time = reserve_kg / burn_rate if burn_rate else float('inf')

    def remaining_metal(time):
        return max(0.0, reserve_kg - burn_rate * (time - burn_start)) if time < depletion_time else 0.0

    if not isfinite(pull_softening_m) or pull_softening_m < 0:
        raise ValueError('pull softening distance must be finite and nonnegative')
    def link_force(separation, relative_velocity, strength, polarity=1, threshold=0.0):
        distance = separation.norm()
        if not 0 < distance <= cutoff:
            return Vec(0, 0, 0)
        axis = separation * ((1 if strength > 0 else -1) / distance)
        axial_speed = relative_velocity.dot(axis)
        if radial_force_override is None:
            raw_force = force(distance, abs(strength), PUSH_LAW)
        else:
            raw_force = radial_force_override(
                distance_m=distance, axial_speed_m_s=axial_speed,
                player_mass_kg=player_mass, metal_mass_kg=metal_mass,
                burn=burn * polarity, strength=allomantic_strength)
            if not (isfinite(raw_force) and raw_force >= 0):
                raise ValueError('custom radial law must return finite nonnegative newtons')
        magnitude = target_response * raw_force
        if force_cap_n is not None:
            magnitude = min(magnitude, force_cap_n)
        if strength < 0 and distance < pull_softening_m:
            magnitude *= distance / pull_softening_m
        if velocity_fade_m_s is not None and axial_speed > 0:
            magnitude *= (2 / pi) * atan2(velocity_fade_m_s, axial_speed)
        return axis * max(0.0, magnitude - threshold)

    strength = coupling(player.mass)
    p, v = player.position, player.velocity
    q, w = coin.position, coin.velocity
    anchor_impulse = target_allomantic_impulse = Vec(0, 0, 0)
    if release_anchor_s is not None and not (
            anchored_target and isfinite(release_anchor_s) and 0 <= release_anchor_s <= seconds):
        raise ValueError('anchor release needs a fixed target and an in-run time')
    if anchored_target and w.norm():
        raise ValueError('an anchored target must start at rest')
    arrival = acoustic_delay = first_impact_time = first_impact_normal_impulse = first_impact_normal_loss = None
    impact_pressure_scale = impact_energy_loss = 0.0
    received_pressure_width_s = pressure_width_s
    echo_arrival = None
    echo_scale = 0.0
    if acoustic_wall is not None:
        wall_x, wall_reflection = acoustic_wall
        if not (isfinite(wall_x) and wall_x < receiver.x and -1 <= wall_reflection <= 1
                and not wind_speed and not acoustic_bubbles):
            raise ValueError('acoustic wall requires receiver on +x side, pressure reflection in [-1, 1], and still air without bubble sound transport')
        image_receiver = Vec(wall_x - (receiver.x - wall_x), receiver.y, receiver.z)

    def pulse(time_since_arrival, scale):
        u = time_since_arrival / received_pressure_width_s
        return scale * 4 * min(u, 2 - u) * (1 - u) if 0 < u < 2 else 0.0
    if not 0 <= iron_gravity_exponent <= 1:
        raise ValueError('Iron gravity exponent must be between zero and one')
    player_mass = player_gravity_mass = player.mass
    gravity_scale = 1.0
    initial_momentum = v * player_mass + w * coin.mass
    if not all(isfinite(x) for x in (iron_frame_velocity.x, iron_frame_velocity.y, iron_frame_velocity.z)):
        raise ValueError('Iron frame velocity must be finite')
    iron_impulse = Vec(0, 0, 0)
    drag_impulse = floor_impulse = gravity_impulse = Vec(0, 0, 0)
    mass_change_kinetic_j = mass_change_potential_j = allomantic_work_j = drag_work_j = 0.0
    floor_friction_loss_j = 0.0
    t = player_clock = target_clock = 0.0
    strength_sample = {}
    strength_schedule = sorted(strength_changes)
    compound_schedule = sorted(strength_compounds)
    if (strength_schedule or compound_schedule) and strength_store is None:
        raise ValueError('strength events require a strength store')
    if any(not (0 <= time <= seconds and isfinite(charge) and charge >= 0
                and isfinite(gain) and gain >= 1 and isfinite(charge * gain))
           for time, charge, gain in compound_schedule):
        raise ValueError('strength compounds need in-run times, finite nonnegative charge, and finite gain of at least one')
    compound_events = iter(compound_schedule)
    compound_time, compound_charge, compound_gain = next(compound_events, (float('inf'), 0, 1))
    if compound_schedule:
        strength_sample.update(compound_charge_consumed_s=0.0, compound_charge_retained_s=0.0,
                               compound_charge_spilled_s=0.0)
    if any(not (0 <= time <= seconds and isfinite(request) and request >= -1)
           for time, request in strength_schedule):
        raise ValueError('strength changes need in-run times and finite requests of at least -1')
    if any(a[0] == b[0] for a, b in zip(strength_schedule, strength_schedule[1:])):
        raise ValueError('only one strength change is allowed per time')
    strength_events = iter(strength_schedule)
    strength_event_time, next_strength_request = next(strength_events, (float('inf'), None))
    if strength_store is not None:
        strength_reserve, strength_request, strength_capacity = strength_store
        step_strength(strength_reserve, strength_request, dt, capacity=strength_capacity)
        strength_sample.update(strength_reserve_s=strength_reserve, mean_strength_multiplier=None)
    if lamp_frequency_hz is not None and not (isfinite(lamp_frequency_hz) and lamp_frequency_hz > 0):
        raise ValueError('lamp frequency must be positive and finite')
    if not (isfinite(rayleigh_550_m_inv) and rayleigh_550_m_inv >= 0):
        raise ValueError('Rayleigh extinction must be finite and nonnegative')
    if rayleigh_550_m_inv and lamp_frequency_hz is None:
        raise ValueError('Rayleigh extinction requires a monochromatic lamp frequency')
    # Use the nominal emitted vacuum wavelength for both paths. This
    # removes scattered light from the ray but does not solve in-scattering.
    optical_extinction = extinction_m_inv
    if rayleigh_550_m_inv:
        optical_extinction += rayleigh_550_m_inv * (lamp_frequency_hz / (299_792_458 / 550e-9))**4
    if not isfinite(optical_extinction):
        raise ValueError('optical extinction must be finite')
    # Stationary-clock approximation: phase cycles accrue at the lamp's
    # local rate and are counted on the target's clock. No motion Doppler.
    lamp_rate = (_clock_path_mean(lamp, lamp, active_bubbles)
                 if optical_clock_shift and lamp_frequency_hz is not None else 1.0)
    if optical_doppler and (lamp_frequency_hz is None or refractive_index != 1
                            or optical_bubbles or optical_clock_shift):
        raise ValueError('optical Doppler requires a lamp frequency and vacuum-speed rays without bubble optics')
    if impact_acoustic_fraction is not None and (
            not 0 <= impact_acoustic_fraction <= 1 or air_density <= 0 or wind_speed or acoustic_bubbles):
        raise ValueError('impact acoustic fraction requires [0, 1] and still, positive-density air without bubble sound transport')
    if floor_reflection_phase_rad is not None and (
            not isfinite(floor_reflection_phase_rad) or lamp_frequency_hz is None
            or optical_bubbles or optical_clock_shift or optical_doppler):
        raise ValueError('coherent floor reflection needs a finite phase and monochromatic light without bubble optics or Doppler')
    if floor_refractive_index is not None and (
            not isfinite(floor_refractive_index) or floor_refractive_index <= 0
            or floor_reflectance or floor_reflection_phase_rad is not None):
        raise ValueError('dielectric floor requires a positive finite index and no fixed reflectance or coherent phase')
    player_volume, target_volume = displaced_volumes_m3
    if not all(isfinite(volume) and volume >= 0 for volume in (player_volume, target_volume)):
        raise ValueError('displaced volumes must be finite and nonnegative')
    buoyant = bool(player_volume or target_volume)
    buoyancy_impulse = Vec(0, 0, 0)
    buoyancy_work = 0.0
    thermal_sample = {}
    if not (isfinite(target_emitting_area_m2) and target_emitting_area_m2 >= 0
            and (target_thermal is not None or not target_emitting_area_m2)):
        raise ValueError('thermal emission requires a thermal model and finite nonnegative emitting area')
    radiation_coefficient = 5.670374419e-8 * target_emitting_area_m2
    if thermal_probe_hz is not None and not (
            radiation_coefficient and isfinite(thermal_probe_hz) and thermal_probe_hz > 0):
        raise ValueError('thermal spectral probe requires emission and a positive finite frequency')
    probe_planck_k = (6.62607015e-34 / 1.380649e-23) * thermal_probe_hz if thermal_probe_hz is not None else 0.0
    if target_thermal is not None:
        target_k, ambient_k, specific_heat, absorbing_area, conductance, heat_fraction = target_thermal
        if not (all(map(isfinite, target_thermal)) and min(target_k, ambient_k, specific_heat) > 0
                and min(absorbing_area, conductance) >= 0 and 0 <= heat_fraction <= 1
                and heat_fraction + (impact_acoustic_fraction or 0.0) <= 1):
            raise ValueError('invalid target thermal inputs or combined acoustic/heat impact fractions above one')
        heat_capacity = coin.mass * specific_heat
    steps = ceil(seconds / dt)
    step = 0
    while True:
        if t == release_anchor_s:
            anchored_target = False
            release_anchor_s = None
        if t == event_time:
            before = 0.5 * player_mass * v.norm()**2
            iron_impulse = iron_impulse + iron_frame_velocity * (new_mass - player_mass)
            v = iron_frame_velocity + (v - iron_frame_velocity) * (player_mass / new_mass)
            new_gravity_mass = (new_mass if iron_gravity_exponent == 1 else
                                player.mass * (new_mass / player.mass)**iron_gravity_exponent)
            mass_change_potential_j += (new_gravity_mass - player_gravity_mass) * potential_per_kg(p)
            player_gravity_mass = new_gravity_mass
            gravity_scale = player_gravity_mass / new_mass
            player_mass = new_mass
            strength = coupling(player_mass)
            mass_change_kinetic_j += 0.5 * player_mass * v.norm()**2 - before
            event_time, new_mass = next(events, (float('inf'), None))
        if t == burn_event_time:
            if finite_reserve:
                reserve_kg = remaining_metal(t)
                if pools is not None:
                    pools[pool_index] = reserve_kg
                    pool_index = int(next_burn < 0)
                    reserve_kg, full_rate = pools[pool_index], rates[pool_index]
                burn_rate = abs(next_burn) * full_rate
                depletion_time = t + reserve_kg / burn_rate if burn_rate else float('inf')
            burn_start, burn = t, next_burn
            strength = coupling(player_mass)
            burn_event_time, next_burn = next(burn_events, (float('inf'), None))
        while t == compound_time:
            output = compound_charge * compound_gain
            retained = min(output, strength_capacity - strength_reserve)
            strength_reserve = min(strength_capacity, strength_reserve + retained)
            strength_sample['strength_reserve_s'] = strength_reserve
            strength_sample['compound_charge_consumed_s'] += compound_charge
            strength_sample['compound_charge_retained_s'] += retained
            strength_sample['compound_charge_spilled_s'] += output - retained
            compound_time, compound_charge, compound_gain = next(compound_events, (float('inf'), 0, 1))
        if t == strength_event_time:
            strength_request = next_strength_request
            strength_event_time, next_strength_request = next(strength_events, (float('inf'), None))
        direct_distance = (q - lamp).norm()
        direct_delay = 0.0 if lamp_on_s is None else _signal_time(lamp, q, light_speed, optical_bubbles)
        direct_light = irradiance(direct_distance, t, direct_delay)
        if optical_impedance_boundaries and optical_bubbles and direct_light:
            direct_light *= _direct_transmission(lamp, q, optical_bubbles, optical=True)
        reflected_light = 0.0
        reflected_transit = None
        if (floor_reflectance or floor_refractive_index is not None) and lamp.y > 0:
            reflected_distance = (q - image_lamp).norm()
            reflected_delay = 0.0
            if lamp_on_s is not None or (optical_impedance_boundaries and optical_bubbles):
                # The image locates the bounce; the actual ray stays above the floor.
                bounce = image_lamp + (q - image_lamp) * (lamp.y / (lamp.y + q.y))
            if lamp_on_s is not None:
                reflected_delay = (_signal_time(lamp, bounce, light_speed, optical_bubbles)
                                   + _signal_time(bounce, q, light_speed, optical_bubbles))
                reflected_transit = reflected_delay
            reflectance = floor_reflectance
            if floor_refractive_index is not None and floor_refractive_index != refractive_index:
                cos_i = (lamp.y + q.y) / reflected_distance
                sin_i = (q - Vec(lamp.x, q.y, lamp.z)).norm() / reflected_distance
                sin_t = (sin_i * refractive_index) / floor_refractive_index
                if sin_t >= 1:
                    reflectance = 1.0
                else:
                    cos_t = sqrt((1 - sin_t) * (1 + sin_t))
                    ni, nt = refractive_index, floor_refractive_index
                    rs = (ni * cos_i - nt * cos_t) / (ni * cos_i + nt * cos_t)
                    rp = (nt * cos_i - ni * cos_t) / (nt * cos_i + ni * cos_t)
                    reflectance = .5 * (rs * rs + rp * rp)
            if reflectance:
                reflected_light = reflectance * irradiance(reflected_distance, t, reflected_delay)
            if optical_impedance_boundaries and optical_bubbles and reflected_light:
                reflected_light *= (_direct_transmission(lamp, bounce, optical_bubbles, optical=True)
                                    * _direct_transmission(bounce, q, optical_bubbles, optical=True))
        total_light = direct_light + reflected_light
        if floor_reflection_phase_rad is not None and direct_light and reflected_light:
            # Scalar coherent rays, same polarization. Rationalize the path
            # difference and use the nonnegative form near a dark fringe.
            path_delta = 4 * lamp.y * q.y / (reflected_distance + direct_distance)
            phase = 2 * pi * (path_delta * (lamp_frequency_hz / light_speed)) + floor_reflection_phase_rad
            a, b = sqrt(direct_light), sqrt(reflected_light)
            total_light = (a - b)**2 + 4 * a * b * cos(.5 * phase)**2
        optical_frequency = None
        if lamp_frequency_hz is not None and (direct_light or reflected_light):
            target_rate = _clock_path_mean(q, q, active_bubbles) if optical_clock_shift else 1.0
            optical_frequency = lamp_frequency_hz * (lamp_rate / target_rate)
        doppler_sample = {}
        if optical_doppler:
            # Stationary lamp and mirror; the image ray supplies the final
            # photon direction. Transform its frequency into the coin frame.
            beta2 = w.dot(w) / light_speed**2
            if beta2 >= 1:
                raise ValueError('optical Doppler requires a subluminal target')
            frequency_scale = lamp_frequency_hz / sqrt(1 - beta2)
            optical_frequency = (frequency_scale * (1 - w.dot(q - lamp) / (direct_distance * light_speed))
                                 if direct_light else None)
            doppler_sample['reflected_target_light_frequency_hz'] = (
                frequency_scale * (1 - w.dot(q - image_lamp) / (reflected_distance * light_speed))
                if reflected_light else None)
        pressure = 0.0
        if arrival is not None and impact_pressure_scale:
            pressure = pulse(t - arrival, impact_pressure_scale)
        echo_pressure = pulse(t - echo_arrival, echo_scale) if echo_arrival is not None else 0.0
        duct_sample = {}
        if acoustic_duct is not None or impact_duct is not None:
            age = t if first_impact_time is None or impact_duct is None else t - first_impact_time
            decay = exp(-duct_amplitude_decay_s_inv * age) if duct_amplitude_decay_s_inv else 1.0
            duct_sample = {
                'duct_pressure_pa': decay * sum(p0 * cos(omega * age) for omega, p0, _ in duct_modes),
                'duct_air_velocity_m_s': decay * sum(u0 * sin(omega * age) for omega, _, u0 in duct_modes),
            }
        momentum = v * player_mass + w * coin.mass
        residual = (momentum - initial_momentum - gravity_impulse - drag_impulse
                    - floor_impulse - anchor_impulse - iron_impulse - buoyancy_impulse)
        remaining = remaining_metal(t) if finite_reserve else None
        rotational_energy = 0.0 if target_spin is None else .5 * target_inertia * target_spin.dot(target_spin)
        # Hydrostatic, isothermal ideal gas: rho/rho_floor = exp(-Phi/RT_specific).
        # A fixed background for drag only; acoustic rays remain unchanged.
        player_air_density = target_air_density = air_density
        if stratified_drag:
            player_air_density *= exp(-potential_per_kg(p) / thermal_speed_squared)
            target_air_density *= exp(-potential_per_kg(q) / thermal_speed_squared)
        if target_thermal is not None:
            thermal_sample['target_temperature_k'] = target_k
            if radiation_coefficient:
                emitted = radiation_coefficient * target_k**4
                thermal_sample['target_thermal_emission_w'] = emitted
                if thermal_probe_hz is not None:
                    # Planck distribution per Hz normalized by its integral.
                    x = probe_planck_k / target_k
                    spectral = (emitted * (15 / pi**4) * (x**4 * exp(-x) / -expm1(-x))
                                / thermal_probe_hz if 0 < x < 750 else 0.0)
                    separation = receiver - q
                    distance_squared = separation.dot(separation)
                    if distance_squared == 0:
                        raise ValueError('thermal point-source probe cannot coincide with target')
                    thermal_sample['target_thermal_spectral_power_w_hz'] = spectral
                    thermal_sample['receiver_thermal_spectral_irradiance_w_m2_hz'] = spectral / (4 * pi * distance_squared)
        yield {'time_s': t, 'player_position_m': [p.x, p.y, p.z], 'coin_position_m': [q.x, q.y, q.z],
               'player_local_time_s': player_clock, 'target_local_time_s': target_clock,
               'momentum_kg_m_s': [momentum.x, momentum.y, momentum.z],
               'player_velocity_m_s': [v.x, v.y, v.z], 'player_mass_kg': player_mass,
               'player_gravitational_mass_kg': player_gravity_mass,
               'mass_change_kinetic_j': mass_change_kinetic_j,
               'iron_room_frame_impulse_ns': [iron_impulse.x, iron_impulse.y, iron_impulse.z],
               'mass_change_potential_j': mass_change_potential_j,
               'gravity_impulse_ns': [gravity_impulse.x, gravity_impulse.y, gravity_impulse.z],
               'drag_impulse_ns': [drag_impulse.x, drag_impulse.y, drag_impulse.z],
               'floor_impulse_ns': [floor_impulse.x, floor_impulse.y, floor_impulse.z],
               'anchor_impulse_ns': [anchor_impulse.x, anchor_impulse.y, anchor_impulse.z],
               'target_allomantic_impulse_ns': [target_allomantic_impulse.x, target_allomantic_impulse.y,
                                                target_allomantic_impulse.z],
               'floor_normal_energy_loss_j': impact_energy_loss,
               'floor_friction_energy_loss_j': floor_friction_loss_j,
               'allomantic_work_j': allomantic_work_j,
               'drag_work_j': drag_work_j,
               'buoyancy_work_j': buoyancy_work,
               'buoyancy_impulse_ns': [buoyancy_impulse.x, buoyancy_impulse.y, buoyancy_impulse.z],
               'kinetic_energy_j': .5 * (player_mass * v.dot(v) + coin.mass * w.dot(w)) + rotational_energy,
               'target_rotational_energy_j': rotational_energy,
               'target_angular_velocity_rad_s': (None if target_spin is None else
                                                 [target_spin.x, target_spin.y, target_spin.z]),
               'gravity_potential_j': (player_gravity_mass * potential_per_kg(p)
                                       + coin.mass * potential_per_kg(q)),
               'momentum_accounting_residual_ns': [residual.x, residual.y, residual.z],
               'coin_velocity_m_s': [w.x, w.y, w.z],
               'irradiance_w_m2': total_light,
               'target_light_frequency_hz': optical_frequency,
               **doppler_sample,
               'direct_irradiance_w_m2': direct_light, 'reflected_irradiance_w_m2': reflected_light,
               'air_density_kg_m3': air_density,
               'player_drag_air_density_kg_m3': player_air_density,
               'target_drag_air_density_kg_m3': target_air_density,
               'still_air_sound_speed_m_s': sound_speed,
               'outside_bubble_light_speed_m_s': light_speed,
               'direct_light_transit_s': None if lamp_on_s is None else direct_delay,
               'reflected_light_transit_s': reflected_transit,
               'first_impact_arrival_s': arrival, 'impact_signal_arrived': arrival is not None and arrival <= t,
               'first_impact_time_s': first_impact_time,
               'first_impact_normal_impulse_ns': first_impact_normal_impulse,
               'first_impact_normal_energy_loss_j': first_impact_normal_loss,
               'first_impact_sound_transit_s': acoustic_delay,
               'first_impact_pulse_duration_s': (None if arrival is None or not impact_pressure_scale
                                                 else 2 * received_pressure_width_s),
               'first_impact_pressure_pa': pressure,
               'first_impact_echo_arrival_s': echo_arrival,
               'first_impact_echo_pressure_pa': echo_pressure,
               'first_impact_total_pressure_pa': pressure + echo_pressure,
               **duct_sample,
               **strength_sample,
               **thermal_sample,
               **compression_sample,
               'metal_reserve_kg': remaining if pools is None else None,
               'steel_reserve_kg': None if pools is None else pools[0] if pool_index else remaining,
               'iron_reserve_kg': None if pools is None else remaining if pool_index else pools[1]}
        if step == steps:
            return
        tick_end = seconds if step + 1 == steps else (step + 1) * dt
        next_t = tick_end
        if t < depletion_time < next_t:
            next_t = depletion_time
        if release_anchor_s is not None and release_anchor_s < next_t:
            next_t = release_anchor_s
        if event_time < next_t:
            next_t = event_time
        if burn_event_time < next_t:
            next_t = burn_event_time
        if strength_event_time < next_t:
            next_t = strength_event_time
        if compound_time < next_t:
            next_t = compound_time
        if next_t == tick_end:
            step += 1
        h = next_t - t
        if target_thermal is not None:
            absorbed_w = absorbing_area * total_light
            decay_step = conductance * h / heat_capacity
            if decay_step:
                relaxation = -expm1(-decay_step)
                target_k += relaxation * (ambient_k - target_k) + (relaxation / decay_step) * absorbed_w * h / heat_capacity
            else:
                target_k += absorbed_w * h / heat_capacity
            if radiation_coefficient and target_k != ambient_k:
                # Implicit radiation-only substep. The root lies between
                # the current temperature and the ambient temperature.
                lo, hi = sorted((target_k, ambient_k))
                rate = radiation_coefficient * h / heat_capacity
                while hi - lo > 1e-12 * hi:
                    mid = lo + (hi - lo) * .5
                    net = (mid - ambient_k) * (mid + ambient_k) * (mid**2 + ambient_k**2)
                    if mid - target_k + rate * net > 0:
                        hi = mid
                    else:
                        lo = mid
                target_k = lo + (hi - lo) * .5
        player_field, coin_g = field(p), field(q)
        player_g = player_field * gravity_scale
        gravity_impulse = gravity_impulse + (player_g * player_mass + coin_g * coin.mass) * h
        if buoyant:
            player_b = player_field * (-player_air_density * player_volume / player_mass)
            coin_b = coin_g * (-target_air_density * target_volume / coin.mass)
            buoyancy_impulse = buoyancy_impulse + (player_b * player_mass + coin_b * coin.mass) * h
            player_g, coin_g = player_g + player_b, coin_g + coin_b
            before_player, before_coin = v, w
        target_force = fixed_force = Vec(0, 0, 0)
        signed_drive = strength if radial_force_override is None else burn
        if signed_drive and t < depletion_time:
            if target_force_offset is None:
                target_force = link_force(q - p, w - v, signed_drive, threshold=target_force_threshold_n)
            else:
                point_velocity = w if anchored_target else w + target_spin.cross(target_force_offset)
                target_force = link_force(q + target_force_offset - p, point_velocity - v,
                                          signed_drive, threshold=target_force_threshold_n)
                target_torque = target_force_offset.cross(target_force)
            for anchor, polarity in anchor_links:
                fixed_force = fixed_force + link_force(anchor - p, v * -1, signed_drive * polarity, polarity)
            total_force = target_force + fixed_force
            # Net work on moving bodies: include recoil cross terms before scaling.
            linear = -total_force.dot(v + player_g * (.5 * h))
            quadratic = total_force.dot(total_force) / player_mass
            if not anchored_target:
                linear += target_force.dot(w + coin_g * (.5 * h))
                quadratic += target_force.dot(target_force) / coin.mass
                if target_force_offset is not None:
                    linear += target_torque.dot(target_spin)
                    quadratic += target_torque.dot(target_torque) / target_inertia
            quadratic *= .5 * h
            scale = (1.0 if power_cap_w is None or quadratic == 0 else
                     bounded_kick(1.0, linear, quadratic, power_cap_w))
            if target_force_offset is not None and not anchored_target:
                target_spin = target_spin + target_torque * (h * scale / target_inertia)
            target_force = target_force * scale
            fixed_force = fixed_force * scale
            target_allomantic_impulse = target_allomantic_impulse + target_force * h
            allomantic_work_j += h * scale * (linear + quadratic * scale)
        anchor_impulse = anchor_impulse - fixed_force * h
        v = v + ((target_force + fixed_force) * (-1/player_mass) + player_g) * h
        if anchored_target:
            anchor_impulse = anchor_impulse - (target_force + coin_g * coin.mass) * h
        else:
            w = w + (target_force * (1/coin.mass) + coin_g) * h
        if buoyant:
            buoyancy_work += .5 * h * (player_mass * player_b.dot(before_player + v)
                                      + coin.mass * coin_b.dot(before_coin + w))
        # Hold sampled density fixed for the drag substep.
        relative_v, relative_w = v - wind, w - wind
        a = h * player_air_density * player.drag_area * relative_v.norm() / (2 * player_mass)
        b = 0.0 if anchored_target else h * target_air_density * coin.drag_area * relative_w.norm() / (2 * coin.mass)
        player_drag = drag_delta(relative_v, h * player_linear_drag / player_mass, a)
        coin_drag = (Vec(0, 0, 0) if anchored_target else
                     drag_delta(relative_w, h * target_linear_drag / coin.mass, b))
        drag_impulse = drag_impulse + player_drag * player_mass + coin_drag * coin.mass
        # Room-frame work can be positive when wind accelerates a body.
        drag_work_j += (player_mass * player_drag.dot(v + player_drag * .5)
                        + coin.mass * coin_drag.dot(w + coin_drag * .5))
        v, w = v + player_drag, w + coin_drag
        old_p, old_q = p, q
        p = p + v*h
        q = q + w*h
        player_elapsed = h
        if active_bubbles:
            player_elapsed *= _clock_path_mean(old_p, p, active_bubbles)
            player_clock += player_elapsed
            target_clock += h * _clock_path_mean(old_q, q, active_bubbles)
        else:
            player_clock = target_clock = next_t
        if strength_store is not None:
            strength_reserve, multiplier = step_strength(
                strength_reserve, strength_request, player_elapsed if strength_local_clock else h,
                capacity=strength_capacity)
            strength_sample['strength_reserve_s'] = strength_reserve
            strength_sample['mean_strength_multiplier'] = multiplier
        if p.y <= 0 and v.y < 0:
            rebound = -restitution * v.y
            impulse = (rebound - v.y) * player_mass
            floor_impulse = floor_impulse + Vec(0, impulse, 0)
            if floor_friction:
                friction_impulse = tangential_impulse(v, player_mass, impulse)
                floor_impulse = floor_impulse + friction_impulse
                delta_v = friction_impulse * (1 / player_mass)
                floor_friction_loss_j -= friction_impulse.dot(v + delta_v * .5)
                v = v + delta_v
            impact_energy_loss += 0.5 * player_mass * (v.y**2 - rebound**2)
            p, v = Vec(p.x, 0, p.z), Vec(v.x, rebound, v.z)
        if q.y <= target_contact_height and w.y < 0:
            if target_compression is None:
                rebound = -restitution * w.y
                normal_loss = .5 * coin.mass * (w.y**2 - rebound**2)
            else:
                incoming_energy = .5 * coin.mass * w.y**2
                normal_loss = max(0.0, incoming_energy - elastic_limit)
                peak_load = min(yield_force, sqrt(2 * stiffness * incoming_energy)) if not normal_loss else yield_force
                shortening = normal_loss / yield_force
                if normal_loss and target_hardening_n_m:
                    # Loading work above first yield includes both elastic
                    # storage at the rising force and plastic work.
                    hardening = target_hardening_n_m
                    plastic_work = normal_loss / (1 + hardening / stiffness)
                    peak_load = sqrt(yield_force**2 + 2 * hardening * plastic_work)
                    shortening = 2 * plastic_work / (yield_force + peak_load)
                    normal_loss = plastic_work
                    yield_force = peak_load
                    elastic_limit = .5 * peak_load * (peak_load / stiffness)
                target_contact_height -= shortening
                if target_contact_height <= 0:
                    raise ValueError('target compression exhausted its contact height; model cannot resolve collapse')
                compression_sample['target_permanent_shortening_m'] += shortening
                if first_impact_time is None:
                    compression_sample['first_impact_peak_force_n'] = peak_load
                compression_sample['target_yield_force_n'] = yield_force
                rebound = sqrt(2 * elastic_limit / coin.mass) if normal_loss else -w.y
            impulse = (rebound - w.y) * coin.mass
            floor_impulse = floor_impulse + Vec(0, impulse, 0)
            if floor_friction:
                slip, effective_mass = w, coin.mass
                if target_spin is not None:
                    slip = w + Vec(target_spin.z, 0, -target_spin.x) * target_radius_m
                    effective_mass = coin.mass * (2 / 7)
                friction_impulse = tangential_impulse(slip, effective_mass, impulse)
                floor_impulse = floor_impulse + friction_impulse
                floor_friction_loss_j -= friction_impulse.dot(slip + friction_impulse * (.5 / effective_mass))
                w = w + friction_impulse * (1 / coin.mass)
                if target_spin is not None:
                    target_spin = target_spin + Vec(-friction_impulse.z, 0, friction_impulse.x) * spin_per_impulse
            if target_thermal is not None:
                target_k += heat_fraction * normal_loss / heat_capacity
            impact_energy_loss += normal_loss
            contact = Vec(q.x, 0, q.z)
            q = Vec(q.x, target_contact_height, q.z) if target_contact_height else contact
            w = Vec(w.x, rebound, w.z)
            if first_impact_time is None:
                first_impact_normal_impulse = impulse
                first_impact_normal_loss = normal_loss
                if impact_duct is not None:
                    if not 0 <= q.x <= duct_length:
                        raise ValueError('impact must be inside the acoustic duct')
                    energy = impact_acoustic_fraction * normal_loss
                    if energy:
                        ks = tuple(n * pi / duct_length for n in range(1, mode_count + 1))
                        weights = tuple(cos(k * q.x) for k in ks)
                        # Orthogonal pressure modes each carry V*A²/(4*rho*c²) joules.
                        scale = sqrt(4 * air_density * sound_speed**2 * energy
                                     / (duct_area * duct_length * sum(a*a for a in weights)))
                        duct_modes = tuple(
                            (k * sound_speed, scale * a * cos(k * receiver.x),
                             scale * a * sin(k * receiver.x) / (air_density * sound_speed))
                            for k, a in zip(ks, weights))
                    first_impact_time = next_t
                    t = next_t
                    continue
                distance = (receiver - contact).norm()
                if impact_pulse_local_clock and active_bubbles:
                    received_pressure_width_s /= _clock_path_mean(contact, contact, active_bubbles)
                if impact_acoustic_fraction is not None:
                    # Integrate p²/(rho*c) over an outgoing hemisphere and
                    # over the pulse: its dimensionless squared integral is 16/15.
                    source_scale = sqrt(impact_acoustic_fraction * normal_loss * air_density * sound_speed
                                        / (2 * pi * received_pressure_width_s * (16 / 15)))
                else:
                    source_scale = pressure_at_one_metre * impulse
                if source_scale:
                    if distance == 0:
                        raise ValueError('point acoustic estimate is undefined at the impact')
                    impact_pressure_scale = source_scale * exp(-acoustic_attenuation_m_inv * distance) / distance
                    if acoustic_wall is not None and wall_reflection:
                        if q.x <= wall_x:
                            raise ValueError('impact must be on the +x side of the acoustic wall')
                        reflected_distance = (image_receiver - contact).norm()
                        echo_arrival = next_t + reflected_distance / sound_speed
                        echo_scale = (wall_reflection * source_scale
                                      * exp(-acoustic_attenuation_m_inv * reflected_distance) / reflected_distance)
                ray_speed = sound_speed
                if distance and wind_speed:
                    along = wind.dot(receiver - contact) / distance
                    # Solve |ray_speed * direction - wind| = sound_speed.
                    discriminant = sqrt((sound_speed - wind_speed) * (sound_speed + wind_speed) + along**2)
                    ray_speed = (along + discriminant if along >= 0 else
                                 (sound_speed - wind_speed) * (sound_speed + wind_speed) / (discriminant - along))
                if acoustic_impedance_boundaries and impact_pressure_scale and acoustic_bubbles:
                    impact_pressure_scale *= _direct_transmission(contact, receiver, acoustic_bubbles)
                acoustic_delay = _signal_time(contact, receiver, ray_speed, acoustic_bubbles)
                first_impact_time = next_t
                arrival = first_impact_time + acoustic_delay
        t = next_t


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--mode', choices=('push', 'pull', 'off'), default='push')
    parser.add_argument('--falloff', choices=FALLOFF_NAMES, default='baseline')
    parser.add_argument('--strength', type=float, default=1.0, help='dimensionless Allomantic strength multiplier')
    parser.add_argument('--mass-exponents', type=float, nargs=2, default=(0.0, 1.0),
                        metavar=('USER', 'METAL'), help='normalized mass exponents for the magical force')
    parser.add_argument('--linear-range', type=float, default=6.0, help='linear cutoff in m')
    parser.add_argument('--force-cap', type=float, help='optional magical force cap in N')
    parser.add_argument('--power-cap', type=float, help='optional positive mean pair-power cap in W per kick')
    parser.add_argument('--restitution', type=float, default=0.0, help='floor normal rebound coefficient, 0 to 1')
    parser.add_argument('--initial-velocity', nargs=3, type=float, default=(0.0, 0.0, 0.0),
                        metavar=('VX', 'VY', 'VZ'))
    parser.add_argument('--player-mass', type=float, default=70.0)
    parser.add_argument('--player-position', nargs=3, type=float, default=(0, 1, 0), metavar=('X', 'Y', 'Z'))
    parser.add_argument('--target-position', nargs=3, type=float, default=(.3, .5, .1), metavar=('X', 'Y', 'Z'))
    parser.add_argument('--target-mass', type=float, default=.005, help='total target mass in kg')
    parser.add_argument('--target-metal-mass', type=float, help='responsive target mass in kg (default: total mass)')
    gravity = parser.add_mutually_exclusive_group()
    gravity.add_argument('--gravity', type=float, default=9.81)
    parser.add_argument('--thermal-probe-hz', type=float,
                        help='sample target gray-body emission at this frequency')
    parser.add_argument('--target-emitting-area', type=float, default=0.0, metavar='M2',
                        help='gray-body emissivity times surface area; requires target thermal model')
    parser.add_argument('--target-thermal', nargs=6, type=float,
                        metavar=('INITIAL_K', 'AMBIENT_K', 'J_KG_K', 'AREA_M2', 'W_K', 'IMPACT_FRACTION'),
                        help='target heating from light and impact, with linear heat exchange')
    parser.add_argument('--displaced-volumes', nargs=2, type=float, default=(0, 0),
                        metavar=('PLAYER_M3', 'TARGET_M3'), help='enable buoyancy with fixed displaced gas volumes')
    gravity.add_argument('--planet', nargs=2, type=float, metavar=('GM_M3_S2', 'RADIUS_M'),
                         help='spherical gravity centered one radius below the local floor origin')
    parser.add_argument('--change-mass', nargs=2, type=float, action='append', default=[],
                        metavar=('TIME_S', 'NEW_KG'), help='repeat to schedule Iron mass changes')
    parser.add_argument('--lamp-on', type=float, help='world time at which the lamp switches on')
    parser.add_argument('--floor-reflectance', type=float, default=0.0)
    parser.add_argument('--floor-refractive-index', type=float,
                        help='unpolarized Fresnel reflection from a dielectric instead of fixed reflectance')
    parser.add_argument('--floor-reflection-phase', type=float, metavar='RAD',
                        help='enable coherent monochromatic floor reflection with this phase shift')
    parser.add_argument('--refractive-index', type=float, default=1.0)
    parser.add_argument('--stratified-drag', action='store_true',
                        help='vary drag density with gravitational potential using --atmosphere at floor level')
    parser.add_argument('--atmosphere', nargs=4, type=float,
                        metavar=('K', 'PA', 'KG_PER_MOL', 'GAMMA'),
                        help='uniform ideal gas for drag density and sound speed')
    parser.add_argument('--bubble', nargs=5, type=float, action='append', default=[],
                        metavar=('X', 'Y', 'Z', 'RADIUS', 'RATE'),
                        help='repeat for overlapping signal and local-clock bubbles; rates multiply')
    parser.add_argument('--bubble-no-light-delay', action='store_true',
                        help='leave light travel times unchanged by bubbles')
    parser.add_argument('--bubble-no-sound-delay', action='store_true',
                        help='leave sound travel times unchanged by bubbles')
    parser.add_argument('--bubble-clocks-only', action='store_true',
                        help='apply bubbles to local clocks but not optical or acoustic travel times')
    parser.add_argument('--strength-store', nargs=3, type=float,
                        metavar=('RESERVE', 'FRACTION', 'CAPACITY'),
                        help='Feruchemical strength: reserve and capacity in baseline-strength seconds; negative fraction stores, positive taps')
    parser.add_argument('--strength-compound', nargs=3, type=float, action='append', default=[],
                        metavar=('TIME_S', 'SOURCE_CHARGE', 'GAIN'), help='burn a precharged strength metalmind into the active store')
    parser.add_argument('--strength-change', nargs=2, type=float, action='append', default=[],
                        metavar=('TIME_S', 'SIGNED_REQUEST'), help='schedule strength storage (negative) or tapping (positive)')
    parser.add_argument('--strength-local-clock', action='store_true',
                        help='store or tap Feruchemical strength according to the player bubble clock')
    parser.add_argument('--separate-metal-reserves', nargs=4, type=float,
                        metavar=('STEEL_KG', 'STEEL_KG_S', 'IRON_KG', 'IRON_KG_S'))
    parser.add_argument('--metal-reserve', nargs=2, type=float, metavar=('KG', 'FULL_BURN_KG_PER_S'),
                        help='finite metal reserve and assumed full-burn consumption rate')
    parser.add_argument('--seconds', type=float, default=0.5, help='scene duration in world seconds')
    parser.add_argument('--trace', action='store_true', help='stream one JSON object per timeline sample')
    parser.add_argument('--pull-softening', type=float, default=0.0, metavar='METRES',
                        help='fade close-range Pull to zero using a linear distance multiplier')
    parser.add_argument('--target-response', type=float, default=1.0,
                        help='magical force transmission from 0 (immune) to 1 (unshielded)')
    parser.add_argument('--wind', nargs=3, type=float, default=(0.0, 0.0, 0.0),
                        metavar=('VX', 'VY', 'VZ'), help='uniform subsonic room-frame wind in m/s')
    parser.add_argument('--velocity-fade', type=float, metavar='M_PER_S',
                        help='halve force at this force-aligned relative speed; not a speed cap')
    parser.add_argument('--linear-drag', nargs=2, type=float, default=(0, 0),
                        metavar=('PLAYER_KG_S', 'TARGET_KG_S'), help='add drag linear in velocity relative to air')
    parser.add_argument('--target-force-threshold', type=float, default=0.0, metavar='N',
                        help='primary target resistance subtracted from force before the shared power cap')
    parser.add_argument('--target-hardening', type=float, default=0.0, metavar='N_M',
                        help='increase target yield force per metre of permanent shortening')
    parser.add_argument('--target-compression', nargs=2, type=float, metavar=('STIFFNESS_N_M', 'YIELD_N'),
                        help='replace target restitution with one-dimensional elastic/plastic impact')
    parser.add_argument('--target-force-offset', nargs=3, type=float, metavar=('X_M', 'Y_M', 'Z_M'),
                        help='apply the link at a room-axis offset from target center; requires target spin')
    parser.add_argument('--target-spin', nargs=3, type=float, metavar=('WX', 'WY', 'WZ'),
                        help='solid-sphere angular velocity in rad/s; requires target radius')
    parser.add_argument('--target-radius', type=float, default=0.0, metavar='M',
                        help='target center height at floor contact, in metres')
    parser.add_argument('--target-velocity', nargs=3, type=float, default=(0, 0, 0),
                        metavar=('VX', 'VY', 'VZ'), help='initial target velocity in m/s')
    parser.add_argument('--anchor-target', action='store_true', help='hold the target fixed in the room frame')
    parser.add_argument('--fixed-anchor', nargs=3, type=float, action='append', default=[],
                        metavar=('X', 'Y', 'Z'), help='repeat for fixed links with the primary target coupling')
    parser.add_argument('--opposing-anchor', nargs=3, type=float, action='append', default=[],
                        metavar=('X', 'Y', 'Z'), help='repeat for fixed links using the opposite of --mode')
    parser.add_argument('--range-limit', nargs=2, type=float, metavar=('METRES_AT_5G', 'MASS_EXPONENT'),
                        help='hard cutoff sampled at step start, scaled by responsive metal mass')
    parser.add_argument('--lamp-power', type=float, default=10.0, help='isotropic optical power in W')
    parser.add_argument('--lamp-frequency-hz', type=float, help='local frequency of a monochromatic lamp')
    parser.add_argument('--optical-doppler', action='store_true',
                        help='resolve direct and reflected motion Doppler for vacuum-speed rays without bubble optics')
    parser.add_argument('--optical-clock-shift', action='store_true',
                        help='apply lamp-to-target clock ratio; default preserves local color')
    parser.add_argument('--extinction', type=float, default=0.2, help='uniform optical extinction in inverse metres')
    parser.add_argument('--rayleigh-550', type=float, default=0.0,
                        help='additional Rayleigh extinction at 550 nm, in inverse metres; requires lamp frequency')
    parser.add_argument('--burn-fraction', type=float, default=1.0, help='fraction of full metal burn, from 0 to 1')
    parser.add_argument('--burn-change', nargs=2, type=float, action='append', default=[],
                        metavar=('TIME_S', 'SIGNED_BURN'), help='replace burn at room time: positive push, negative pull, zero off')
    parser.add_argument('--tick-hz', type=float, default=8000.0, help='mechanics steps per world second')
    parser.add_argument('--lamp-position', nargs=3, type=float, default=(2, 3, 1), metavar=('X', 'Y', 'Z'))
    parser.add_argument('--receiver-position', nargs=3, type=float, default=(1, 1, 2), metavar=('X', 'Y', 'Z'))
    parser.add_argument('--optical-impedance-boundaries', action='store_true',
                        help='scale optical irradiance using equal-permeability, normal-incidence transmission')
    parser.add_argument('--acoustic-impedance-boundaries', action='store_true',
                        help='scale direct pressure at bubble edges using equal-density, normal-incidence transmission')
    parser.add_argument('--duct-amplitude-decay', type=float, default=0.0, metavar='PER_S',
                        help='exponential rate of duct pressure and air velocity amplitude decay')
    parser.add_argument('--impact-duct', nargs=3, metavar=('LENGTH_M', 'AREA_M2', 'MODES'),
                        help='route first impact acoustic energy into a closed duct instead of rays')
    parser.add_argument('--acoustic-duct', nargs='+', type=float, metavar='VALUE',
                        help='closed duct: length in m, then initial pressure amplitudes in Pa for modes 1, 2, ...')
    parser.add_argument('--acoustic-wall', nargs=2, type=float, metavar=('X_M', 'PRESSURE_REFLECTION'),
                        help='single acoustic mirror at x=X_M; does not obstruct body motion')
    parser.add_argument('--impact-acoustic-fraction', type=float,
                        help='radiate this fraction of normal impact loss as sound; overrides pressure gain')
    parser.add_argument('--impact-pressure-gain', type=float, default=.01,
                        help='pressure pulse gain at 1 m in Pa per N·s')
    parser.add_argument('--impact-pulse-local-clock', action='store_true',
                        help='measure the impact pulse width on the clock at the impact; receiver samples room time')
    parser.add_argument('--impact-pulse-half-width', type=float, default=.002,
                        help='half-duration of the modeled pressure pulse in seconds')
    parser.add_argument('--acoustic-attenuation', type=float, default=0.0,
                        help='uniform pressure-amplitude attenuation in inverse metres')
    parser.add_argument('--exponential-scale', type=float, default=7.59, help='exponential force decay length in metres')
    parser.add_argument('--floor-friction', type=float, default=0.0, help='Coulomb coefficient for floor contact impulses')
    parser.add_argument('--drag-areas', nargs=2, type=float, default=(0.0, .0001),
                        metavar=('PLAYER_CD_A', 'TARGET_CD_A'), help='drag coefficient times projected area in m²')
    parser.add_argument('--iron-gravity-exponent', type=float, default=1.0,
                        help='gravitational mass follows inertia at 1 and stays fixed at 0')
    parser.add_argument('--iron-frame-velocity', nargs=3, type=float, default=(0, 0, 0),
                        metavar=('VX', 'VY', 'VZ'), help='velocity of the Iron conservation frame in m/s')
    parser.add_argument('--release-anchor', type=float, help='world time at which a fixed target is released')
    args = parser.parse_args()
    if not 0 <= args.burn_fraction <= 1:
        parser.error('--burn-fraction must be between zero and one')
    if not isfinite(args.tick_hz) or args.tick_hz <= 0:
        parser.error('--tick-hz must be positive and finite')
    burn = {'push': 1, 'pull': -1, 'off': 0}[args.mode] * args.burn_fraction
    if not all(isfinite(v) for vector in (args.initial_velocity, args.target_velocity,
                                          args.player_position, args.target_position,
                                          args.lamp_position, args.receiver_position) for v in vector):
        parser.error('initial positions and velocity must be finite')
    peak_pressure = 0.0
    try:
        bubbles = tuple(Bubble(Vec(*spec[:3]), *spec[3:]) for spec in args.bubble)
        for sample in evolve_spatial(Point(Vec(*args.player_position), Vec(*args.initial_velocity), args.player_mass,
                                           args.drag_areas[0]),
                                     Point(Vec(*args.target_position), Vec(*args.target_velocity), args.target_mass,
                                           args.drag_areas[1]),
                                     burn=burn, gravity=args.gravity,
                                     metal_mass=(args.target_mass if args.target_metal_mass is None
                                                 else args.target_metal_mass),
                                     mass_changes=args.change_mass,
                                     lamp_on_s=args.lamp_on, floor_reflectance=args.floor_reflectance,
                                     lamp=Vec(*args.lamp_position), receiver=Vec(*args.receiver_position),
                                     refractive_index=args.refractive_index, bubbles=bubbles,
                                     bubble_signal_transport=not args.bubble_clocks_only,
                                     bubble_light_transport=not args.bubble_no_light_delay,
                                     bubble_sound_transport=not args.bubble_no_sound_delay,
                                     force_cap_n=args.force_cap, power_cap_w=args.power_cap,
                                     planet=args.planet, restitution=args.restitution,
                                     displaced_volumes_m3=args.displaced_volumes,
                                     target_thermal=args.target_thermal,
                                     target_emitting_area_m2=args.target_emitting_area,
                                     thermal_probe_hz=args.thermal_probe_hz,
                                     target_radius_m=args.target_radius,
                                     target_compression=args.target_compression,
                                     target_hardening_n_m=args.target_hardening,
                                     target_force_threshold_n=args.target_force_threshold,
                                     linear_drag_kg_s=args.linear_drag,
                                     target_spin=None if args.target_spin is None else Vec(*args.target_spin),
                                     target_force_offset=None if args.target_force_offset is None else Vec(*args.target_force_offset),
                                     floor_refractive_index=args.floor_refractive_index,
                                     falloff=args.falloff, linear_range_m=args.linear_range,
                                     pull_softening_m=args.pull_softening,
                                     allomantic_strength=args.strength, player_mass_exponent=args.mass_exponents[0],
                                     metal_mass_exponent=args.mass_exponents[1],
                                     atmosphere=args.atmosphere, metal_reserve=args.metal_reserve,
                                     stratified_drag=args.stratified_drag,
                                     separate_metal_reserves=args.separate_metal_reserves,
                                     strength_store=args.strength_store,
                                     strength_changes=args.strength_change,
                                     strength_compounds=args.strength_compound,
                                     strength_local_clock=args.strength_local_clock,
                                     seconds=args.seconds, dt=1 / args.tick_hz, target_response=args.target_response,
                                     burn_changes=args.burn_change,
                                     wind=Vec(*args.wind), velocity_fade_m_s=args.velocity_fade,
                                     anchored_target=args.anchor_target, range_limit=args.range_limit,
                                     lamp_power_w=args.lamp_power, extinction_m_inv=args.extinction,
                                     lamp_frequency_hz=args.lamp_frequency_hz,
                                     rayleigh_550_m_inv=args.rayleigh_550,
                                     optical_clock_shift=args.optical_clock_shift,
                                     optical_doppler=args.optical_doppler,
                                     acoustic_attenuation_m_inv=args.acoustic_attenuation,
                                     pressure_at_one_metre=args.impact_pressure_gain,
                                     impact_acoustic_fraction=args.impact_acoustic_fraction,
                                     acoustic_wall=args.acoustic_wall,
                                     duct_amplitude_decay_s_inv=args.duct_amplitude_decay,
                                     floor_reflection_phase_rad=args.floor_reflection_phase,
                                     impact_duct=(float(args.impact_duct[0]), float(args.impact_duct[1]), int(args.impact_duct[2]))
                                     if args.impact_duct is not None else None,
                                     acoustic_duct=(args.acoustic_duct[0], args.acoustic_duct[1:])
                                     if args.acoustic_duct is not None else None,
                                     pressure_width_s=args.impact_pulse_half_width,
                                     impact_pulse_local_clock=args.impact_pulse_local_clock,
                                     acoustic_impedance_boundaries=args.acoustic_impedance_boundaries,
                                     optical_impedance_boundaries=args.optical_impedance_boundaries,
                                     exponential_scale_m=args.exponential_scale,
                                     floor_friction=args.floor_friction,
                                     iron_gravity_exponent=args.iron_gravity_exponent,
                                     iron_frame_velocity=Vec(*args.iron_frame_velocity),
                                     release_anchor_s=args.release_anchor,
                                     fixed_anchors=(Vec(*a) for a in args.fixed_anchor),
                                     opposing_anchors=(Vec(*a) for a in args.opposing_anchor)):
            if args.trace:
                print(json.dumps(sample, allow_nan=False))
            else:
                peak_pressure = max(peak_pressure, abs(sample['first_impact_pressure_pa']))
    except ValueError as error:
        parser.error(str(error))
    if args.trace:
        return
    print(json.dumps({**sample, 'falloff': args.falloff,
                      'target_response': args.target_response,
                      'allomantic_strength': args.strength, 'mass_exponents_user_metal': args.mass_exponents,
                      'sampled_peak_first_impact_pressure_pa': peak_pressure},
                     indent=2, allow_nan=False))


if __name__ == '__main__':
    main()
