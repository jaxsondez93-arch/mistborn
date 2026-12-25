extends RefCounted
## Room-clock observer and transfer ledger for one group physics tick.
## Contact impulses are solver estimates; kick work excludes simultaneous contact.

static func initial() -> Dictionary:
	return {"time_s": 0.0, "events": [], "boundary_events": [], "last_arrivals": []}

static func transmit(event: Dictionary, receiver: Vector3, laws: Dictionary) -> Dictionary:
	if laws.has("bubble"):
		return _moving_transmit(event, receiver, laws)
	var clock: float = laws.clock
	var cadence: float = lerpf(1.0, clock, laws.cadence_mix)
	var carrier: float = lerpf(1.0, clock, laws.carrier_mix)
	var distance: float = event.position.distance_to(receiver)
	var travel: float = distance / laws.sound_speed
	var duration: float = event.duration_s / cadence
	var energy: float = event.energy_j * laws.amplitude_gain * laws.amplitude_gain / cadence
	return {"arrival_s": event.epoch_s + event.local_offset_s / cadence + travel,
		"duration_s": duration, "frequency_hz": event.frequency_hz * carrier,
		"energy_j": energy, "boundary_work_j": energy - event.energy_j,
		"pressure_scale": sqrt(event.energy_j / event.duration_s) * laws.amplitude_gain / maxf(distance, 0.1)}


## Straight transmitted ray through one translating sphere, stationary endpoints.
## The sphere must be slower than the signal in both media.
static func _moving_transmit(event: Dictionary, receiver: Vector3, laws: Dictionary) -> Dictionary:
	var bubble: Dictionary = laws.bubble
	var speed: float = laws.sound_speed
	var offset: Vector3 = receiver - event.position
	var distance := offset.length()
	var axis := offset.normalized()
	var center: Vector3 = bubble.center
	var velocity: Vector3 = bubble.velocity
	var radius: float = bubble.radius
	var inside_speed: float = speed * laws.clock if laws.get("proper_speed", true) else speed
	assert(velocity.length() < minf(speed, inside_speed) and radius > 0.0 and laws.clock > 0.0)
	var start: Vector3 = event.position
	var relative: Vector3 = start - (center + velocity * event.epoch_s)
	var t := _emission_time(event.epoch_s, event.local_offset_s, relative, velocity, radius, laws.clock)
	relative = start - (center + velocity * t)
	var inside := relative.length_squared() < radius * radius
	if is_equal_approx(relative.length_squared(), radius * radius):
		inside = relative.dot(axis * speed - velocity) < 0.0
	var duration: float = event.duration_s
	var frequency: float = event.frequency_hz
	var gain := 1.0
	var energy: float = event.energy_j
	var entries: Array = []
	var remaining := distance
	for crossing in range(2):
		var incoming := inside_speed if inside else speed
		var ray := axis * incoming - velocity
		var a := ray.length_squared()
		var b := relative.dot(ray)
		var c := relative.length_squared() - radius * radius
		var discriminant := b * b - a * c
		if discriminant <= 0.0:
			break
		var travel := (-b + (1.0 if inside else -1.0) * sqrt(discriminant)) / a
		if travel <= 1e-8 or travel * incoming >= remaining:
			break
		t += travel
		relative += ray * travel
		remaining -= travel * incoming
		var outgoing := speed if inside else inside_speed
		var clock_ratio: float = laws.clock if inside else 1.0 / laws.clock
		var projected := velocity.dot(axis)
		var ratio := clock_ratio * (1.0 - projected / incoming) / (1.0 - projected / outgoing)
		var cadence := lerpf(1.0, ratio, laws.cadence_mix)
		duration /= cadence
		frequency *= lerpf(1.0, ratio, laws.carrier_mix)
		var amplitude: float = laws.amplitude_gain
		gain *= amplitude
		var after := energy * amplitude * amplitude / cadence
		entries.append({"time_s": t, "work_j": after - energy})
		energy = after
		inside = not inside
	t += remaining / (inside_speed if inside else speed)
	return {"arrival_s": t, "duration_s": duration, "frequency_hz": frequency, "energy_j": energy,
		"boundary_work_j": energy - event.energy_j, "crossings": entries, "receiver_rate": laws.clock if inside else 1.0,
		"pressure_scale": sqrt(event.energy_j / event.duration_s) * gain / maxf(distance, 0.1)}


static func _emission_time(epoch: float, local_offset: float, relative: Vector3,
		velocity: Vector3, radius: float, clock: float) -> float:
	var rate := clock if relative.length_squared() < radius * radius else 1.0
	var a := velocity.length_squared()
	if a == 0.0 or local_offset == 0.0:
		return epoch + local_offset / rate
	var b := -relative.dot(velocity)
	var c := relative.length_squared() - radius * radius
	var discriminant := b * b - a * c
	if discriminant <= 0.0:
		return epoch + local_offset / rate
	var root := sqrt(discriminant)
	var enter := (-b - root) / a
	var leave := (-b + root) / a
	if leave <= 0.0:
		return epoch + local_offset
	var before := maxf(enter, 0.0)
	if local_offset <= before:
		return epoch + local_offset
	local_offset -= before
	var inside_local := (leave - before) * clock
	if local_offset <= inside_local:
		return epoch + before + local_offset / clock
	return epoch + leave + local_offset - inside_local


## Relative signal, not calibrated pascals. Sample independently of the physics tick.
static func sample(pulse: Dictionary, outside_time_s: float) -> float:
	var age: float = (outside_time_s - pulse.arrival_s) * pulse.get("receiver_rate", 1.0)
	if age < 0.0 or age >= pulse.duration_s:
		return 0.0
	var exponent: float = pulse.get("envelope_exponent", 0.0)
	var normalization := sqrt(2.0 * exponent / (1.0 - exp(-2.0 * exponent))) if exponent > 1e-6 else 1.0
	return pulse.pressure_scale * normalization * exp(-exponent * age / pulse.duration_s) \
		* sin(pulse.get("phase", 0.0) + TAU * pulse.frequency_hz * age)

static func step(world: Dictionary, actions: Dictionary, laws: Dictionary, dt: float) -> Dictionary:
	var now: float = world.time_s + dt
	var queue: Array = []
	var arrivals: Array = []
	var boundary_work := 0.0
	var boundary_events: Array = []
	var pending: Array = world.boundary_events.duplicate()
	for pulse in world.events:
		if pulse.arrival_s <= now:
			arrivals.append(pulse)
			if not pulse.has("crossings"):
				boundary_work += pulse.boundary_work_j
		else:
			queue.append(pulse)
	for source in actions.vibrations:
		var pulse := transmit(source, actions.receiver, laws)
		if source.has("phase"):
			pulse.phase = source.phase
			pulse.envelope_exponent = source.envelope_exponent
		pending.append_array(pulse.get("crossings", []))
		if pulse.arrival_s <= now:
			arrivals.append(pulse)
			if not pulse.has("crossings"):
				boundary_work += pulse.boundary_work_j
		else:
			queue.append(pulse)
	for crossing in pending:
		if crossing.time_s <= now:
			boundary_work += crossing.work_j
		else:
			boundary_events.append(crossing)
	var transfers: Array = []
	for entry in actions.impulses:
		if entry.has("work_j"):
			transfers.append({"domain": "allomancy", "contract": "active", "source": "modeled fixed-pose kick",
				"work_j": entry.work_j, "impulse_ns": entry.target_ns + entry.player_ns,
				"angular_impulse_nms": entry.angular_impulse_nms})
	var ledger := {"allomantic_impulses_ns": actions.impulses,
		"allomantic_kick_work_j": actions.kick_work_j,
		"contact_impulse_estimates_ns": actions.contacts,
		"vibration_energy_estimate_j": actions.vibration_energy_j,
		"modal_heat_estimate_j": actions.get("modal_heat_estimate_j", 0.0),
		"modal_radiation_estimate_j": actions.get("modal_radiation_estimate_j", 0.0),
		"bubble_acoustic_work_j": boundary_work,
		"mechanical_transfers": transfers,
		"unclosed_channels": ["Jolt contact work", "friction and stabilization",
			"external supports", "acoustic reaction impulse"],
		"closure_verified": false}
	var latest: Array = world.last_arrivals if arrivals.is_empty() else arrivals
	return {"next_world": {"time_s": now, "events": queue, "boundary_events": boundary_events, "last_arrivals": latest},
		"observer_readings": {"arrivals": arrivals, "last_arrivals": latest},
		"energy_impulse_ledger": ledger}
