extends RefCounted

const Push := preload("res://allomancy/push.gd")
const WorldStep := preload("res://allomancy/world_step.gd")
const TransferLedger := preload("res://allomancy/transfer_ledger.gd")
const RigidRows := preload("res://allomancy/rigid_rows.gd")
const ModalImpact := preload("res://allomancy/modal_impact.gd")
const SandboxForce := preload("res://allomancy/sandbox_force.gd")
var sandbox_config: Resource
var sandbox_flare := false
var sandbox_burn_fractions := Vector2.ONE
var sandbox_hover := false
var sandbox_recoil := Vector3.ZERO
var sandbox_links: Array[String] = []
var sandbox_resistance := PackedFloat32Array()
var sandbox_anchored := PackedByteArray()
var _modes: Array = []
var _ring_contact := PackedByteArray()
const PermanentMagnet := preload("res://allomancy/permanent_magnet.gd")
const MAGNET_POSITION := Vector3(0.52, 0.55, 0.13)
const MAGNET_RADIUS := 0.30
const MAGNET_MOMENT := Vector3(50, 0, 0)
const STEEL_POLARIZABILITY := 40000.0
var magnet_enabled := false
var live_pgs := false
var _warm_links := {}
var _previous_snapshot: Dictionary = {}
var _previous_transfers: Array = []
var world := WorldStep.initial()
var reading: Dictionary = {}
var laws := {"clock": 8.0, "cadence_mix": 1.0, "carrier_mix": 0.0,
	"amplitude_gain": 1.0, "sound_speed": 343.0}
var moving_bubble := {"center": Vector3(0, 0.40, 0), "velocity": Vector3(0.4, 0, 0), "radius": 0.65}
var receiver := Vector3.ZERO
const DURATION := 4.0
const BURN_S := 0.75
const TAIL_S := 0.4
const TWO_START := [Vector3(-0.22, 0.66, -0.05), Vector3(0.22, 0.55, 0.13)]
# Start beside the pile so this fixture tests loose-object contacts, not a
# falling 70 kg player crushing the 5 g targets.
const PILE_PLAYER_START := Vector3(0.0, 1.0, -0.8)
const PILE_START := [Vector3(-0.19, 0.025, 0.0), Vector3(0.19, 0.025, 0.0),
	Vector3(0.0, 0.025, 0.36), Vector3(-0.04, 0.077, 0.10), Vector3(0.02, 0.129, 0.12)]
const BLOCK_MASSES := [50.0, 20.0, 5.0, 2.0]

var bodies: Array[RigidBody3D] = []
var highest := 0.0
var landed := 0
var peak_speed := 0.0

var _coins: Array[RigidBody3D] = []
var _blocks: Array[RigidBody3D] = []
var _shapes: Array[CollisionShape3D] = []
var _sizes := PackedVector2Array()
var _touched := PackedByteArray()
var _forces := PackedVector3Array()
var _headroom := PackedFloat32Array()
var _target_inverse := PackedFloat32Array()
var _initial_velocities := PackedVector3Array()
var _first_target_impulses: Array[float] = []
var _player_velocity := Vector3.ZERO
var _first_coin_sum := Vector3.ZERO
var _first_player_impulse := Vector3.ZERO
var _first_force_error := 0.0
var _min_floor_gap := INF
var _worst_floor_sample: Dictionary = {}
var _min_floor_gap_over_floor := INF
var _worst_floor_sample_over_floor: Dictionary = {}
var _left_floor_events: Array[Dictionary] = []
var _departed_this_cycle := PackedByteArray()
var _active_cycle := 0
var _min_pair_gap := 0.0
var _max_tail_speed := 0.0
var _max_tail_speed_over_floor := 0.0
var _peak_free_along := 0.0
var _fewest_landed := 0
var _count_coins := 0
var _last_frame_usec := 0
var _frame_usec := PackedInt32Array()


func _grow(pool: Array[RigidBody3D], template: RigidBody3D, parent: Node, count: int, prefix: String) -> void:
	while pool.size() < count:
		var body := template.duplicate(0) as RigidBody3D
		body.name = prefix + str(pool.size() + 1)
		parent.add_child(body)
		body.axis_lock_linear_x = false
		body.axis_lock_linear_y = false
		body.axis_lock_linear_z = false
		pool.append(body)


func deactivate() -> void:
	for i in range(bodies.size()):
		bodies[i].freeze = true
		bodies[i].hide()
		_shapes[i].disabled = true
	bodies.clear()
	_shapes.clear()


func activate(parent: Node, coin: RigidBody3D, block: RigidBody3D, coin_count: int, with_blocks: bool) -> void:
	_count_coins = coin_count
	var block_count := 9 if sandbox_config != null else (BLOCK_MASSES.size() if with_blocks else 0)
	_grow(_coins, coin, parent, coin_count, "GroupCoin")
	_grow(_blocks, block, parent, block_count, "GroupBlock")
	_sizes.clear()
	for i in range(coin_count + block_count):
		var is_coin := i < coin_count
		var body := _coins[i] if is_coin else _blocks[i - coin_count]
		var shape := body.get_node("CoinShape" if is_coin else "BlockShape") as CollisionShape3D
		bodies.append(body)
		_shapes.append(shape)
		if is_coin:
			var cylinder := shape.shape as CylinderShape3D
			_sizes.append(Vector2(cylinder.radius, cylinder.height * 0.5))
		else:
			var half_size := (shape.shape as BoxShape3D).size * 0.5
			_sizes.append(Vector2(half_size.x, half_size.y))
			body.mass = BLOCK_MASSES[(i - coin_count) % BLOCK_MASSES.size()]
		shape.disabled = false
		body.show()
	_touched.resize(bodies.size())
	_forces.resize(bodies.size())
	_headroom.resize(bodies.size())
	_target_inverse.resize(bodies.size())
	_initial_velocities.resize(bodies.size())
	_first_target_impulses.clear()
	_fewest_landed = bodies.size()
	_min_floor_gap = INF
	_worst_floor_sample.clear()
	_min_floor_gap_over_floor = INF
	_worst_floor_sample_over_floor.clear()
	_left_floor_events.clear()
	_departed_this_cycle.resize(bodies.size())
	_departed_this_cycle.fill(0)
	_min_pair_gap = 0.0
	_max_tail_speed = 0.0
	_max_tail_speed_over_floor = 0.0
	_peak_free_along = 0.0
	peak_speed = 0.0
	_last_frame_usec = 0
	_frame_usec.clear()


func reset_cycle(player: RigidBody3D, cycle: int, stress_layout := false) -> void:
	_active_cycle = cycle
	_departed_this_cycle.resize(bodies.size())
	_departed_this_cycle.fill(0)
	player.freeze = true
	player.position = PILE_PLAYER_START if not stress_layout and _count_coins == PILE_START.size() else Vector3.UP
	player.freeze = false
	player.linear_velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	for i in range(bodies.size()):
		var body := bodies[i]
		var start: Vector3
		if not stress_layout and _count_coins == TWO_START.size():
			start = TWO_START[i]
		elif not stress_layout and _count_coins == PILE_START.size():
			start = PILE_START[i]
		elif i < _count_coins:
			start = Vector3((i % 4 - 1.5) * 0.46, 0.33 + (i % 3) * 0.08, ((i >> 2) - 1) * 0.46)
		else:
			start = Vector3((i - _count_coins - 1.5) * 0.87, _sizes[i].y, -1.14)
		if cycle % 2 != 0:
			start.x = -start.x
		body.freeze = true
		body.position = start
		body.freeze = false
		body.linear_velocity = Vector3.ZERO
		body.reset_physics_interpolation()
	_touched.fill(0)
	_ring_contact.resize(bodies.size())
	_ring_contact.fill(0)
	if sandbox_config != null:
		_arrange_sandbox()
	_modes.clear()
	for i in range(bodies.size()):
		var mass := bodies[i].mass
		_modes.append([
			{"axis": Vector3.UP, "modal_mass": mass, "frequency_hz": 440.0,
				"internal_rate": 4.0, "radiation_rate": 0.8, "energy_j": 0.0, "phase": 0.0},
			{"axis": Vector3(1, 1, 1).normalized(), "modal_mass": mass, "frequency_hz": 713.0,
				"internal_rate": 6.0, "radiation_rate": 1.2, "energy_j": 0.0, "phase": 0.0}])
	landed = 0
	world = WorldStep.initial()
	reading = {}
	_warm_links.clear()
	_previous_snapshot = {}
	_previous_transfers = []


func _arrange_sandbox() -> void:
	sandbox_resistance.resize(bodies.size())
	sandbox_resistance.fill(0.0)
	sandbox_anchored.resize(bodies.size())
	sandbox_anchored.fill(0)
	for i in range(_count_coins):
		bodies[i].position = Vector3((i - 1.5) * 0.75, 0.35, -2.5)
	var layout := [
		Vector3(-2, 0.35, -3), Vector3(2, 0.35, -3), Vector3(0, 0.35, -5),
		Vector3(-2, 0.35, -6), Vector3(2, 0.35, -6),
		Vector3(0, 0.35, -7), Vector3(-3, 4.0, -7), Vector3(3, 4.0, -7),
		Vector3(0, 1.35, -9),
	]
	for j in range(layout.size()):
		var i := _count_coins + j
		var body := bodies[i]
		body.position = layout[j]
		body.mass = [4.0, 65.0, 70.0, 45.0, 45.0, 300.0, 300.0, 300.0, 500.0][j]
		body.freeze = j >= 5
		body.angular_velocity = Vector3.ZERO
		body.rotation = Vector3.ZERO
		sandbox_anchored[i] = int(body.freeze)
		sandbox_resistance[i] = 0.6 if j == 3 else (1.0 if j == 4 else 0.0)
		if j == 8 and _sizes[i].y < 1.0:
			var box := _shapes[i].shape.duplicate() as BoxShape3D
			box.size = Vector3(0.7, 2.7, 0.7)
			_shapes[i].shape = box
			_sizes[i] = Vector2(0.35, 1.35)
			for child in body.get_children():
				if child is MeshInstance3D and child.mesh is BoxMesh:
					child.mesh = child.mesh.duplicate()
					child.mesh.size = box.size
		body.reset_physics_interpolation()


func tick(player: RigidBody3D, floor_body: StaticBody3D, step: int, time: float, gravity: float,
		limit: float, cap: float, dt: float, burning: bool, pulling := false,
		selected: RigidBody3D = null, opposite: RigidBody3D = null) -> void:
	var now := Time.get_ticks_usec()
	if _last_frame_usec != 0 and (not live_pgs or _frame_usec.size() < 18000):
		_frame_usec.append(now - _last_frame_usec)
	_last_frame_usec = now
	var sum_force := Vector3.ZERO
	var total_magnitude := 0.0
	var actions := {"impulses": [], "contacts": [], "vibrations": [],
		"receiver": receiver, "kick_work_j": 0.0, "vibration_energy_j": 0.0}
	var gravity_step := Vector3.UP * gravity * dt
	var floor_y := 0.0
	var floor_shape := floor_body.get_node("FloorShape") as CollisionShape3D
	if live_pgs:
		floor_y = floor_shape.global_position.y + (floor_shape.shape as BoxShape3D).size.y * 0.5
	highest = 0.0
	if step == 0:
		_player_velocity = player.linear_velocity
	elif step == 1 and _count_coins == TWO_START.size():
		_first_player_impulse = (player.linear_velocity - _player_velocity + gravity_step) * player.mass
		_first_coin_sum = Vector3.ZERO
		_first_force_error = 0.0
	for i in range(bodies.size()):
		var body := bodies[i]
		var pos := body.position
		var velocity := body.linear_velocity
		var gap := floor_plane_gap(_shapes[i], floor_y) if live_pgs else pos.y - _sizes[i].y
		var footprint_over_floor := footprint_overlaps_floor(_shapes[i], floor_shape)
		if footprint_over_floor:
			if gap < _min_floor_gap_over_floor:
				_min_floor_gap_over_floor = gap
				var contact_rows: Array = []
				var contact_state := PhysicsServer3D.body_get_direct_state(body.get_rid())
				if contact_state != null:
					for contact_index in range(contact_state.get_contact_count()):
						var collider := contact_state.get_contact_collider_object(contact_index)
						contact_rows.append({"collider": str(collider.name) if collider != null else "<none>",
							"impulse_ns": contact_state.get_contact_impulse(contact_index),
							"position_m": contact_state.get_contact_local_position(contact_index),
							"normal": contact_state.get_contact_local_normal(contact_index)})
				_worst_floor_sample_over_floor = {"target": String(body.name), "step": step,
					"time_s": time, "position_m": [pos.x, pos.y, pos.z],
					"velocity_m_s": [velocity.x, velocity.y, velocity.z],
					"floor_plane_gap_m": gap, "solver_floor_contact": floor_body in body.get_colliding_bodies(),
					"solver_player_contact": player in body.get_colliding_bodies(),
					"contacts": contact_rows}
			if time >= DURATION - TAIL_S:
				_max_tail_speed_over_floor = maxf(_max_tail_speed_over_floor, velocity.length())
		elif _departed_this_cycle[i] == 0:
			_departed_this_cycle[i] = 1
			var recorded := false
			for event in _left_floor_events:
				if event.target == String(body.name):
					recorded = true
					break
			if not recorded:
				_left_floor_events.append({"cycle": _active_cycle, "target": String(body.name),
					"time_s": time, "position_m": [pos.x, pos.y, pos.z],
					"velocity_m_s": [velocity.x, velocity.y, velocity.z], "speed_m_s": velocity.length()})
		var touching := body.get_contact_count() > 0
		var floor_contact := touching and floor_body in body.get_colliding_bodies()
		var on_floor := floor_contact and (live_pgs or gap <= 0.02)
		if touching and not _touched[i]:
			_touched[i] = 1
			landed += 1
		if live_pgs and touching and not _ring_contact[i]:
			var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
			if state != null:
				for contact in range(state.get_contact_count()):
					var impulse := state.get_contact_impulse(contact)
					actions.contacts.append({"body": body.name, "impulse_ns": impulse})
					if impulse.length_squared() > 0.0:
						# Heuristic source budget, not measured mechanical loss.
						var budget := 0.01 * impulse.length_squared() / (2.0 * body.mass)
						var heat := ModalImpact.excite(_modes[i], body.global_basis.inverse() * impulse, budget, 0.12)
						actions.vibration_energy_j += budget - heat
						actions["modal_heat_estimate_j"] = actions.get("modal_heat_estimate_j", 0.0) + heat
		if live_pgs:
			_ring_contact[i] = int(touching)
			var center: Vector3 = moving_bubble.center + moving_bubble.velocity * world.time_s
			var radius: float = moving_bubble.radius
			var local_dt := dt * float(laws.clock) if body.global_position.distance_squared_to(center) < radius * radius else dt
			var losses := ModalImpact.advance(_modes[i], body.global_position, world.time_s, local_dt, actions.vibrations)
			actions["modal_heat_estimate_j"] = actions.get("modal_heat_estimate_j", 0.0) + losses.x
			actions["modal_radiation_estimate_j"] = actions.get("modal_radiation_estimate_j", 0.0) + losses.y
		if gap < _min_floor_gap:
			_min_floor_gap = gap
			_worst_floor_sample = {"target": String(body.name), "step": step,
				"time_s": time, "position_m": [pos.x, pos.y, pos.z],
				"velocity_m_s": [velocity.x, velocity.y, velocity.z],
				"floor_plane_gap_m": gap, "solver_floor_contact": floor_contact,
				"solver_player_contact": player in body.get_colliding_bodies()}
		highest = maxf(highest, pos.y)
		var speed := velocity.length()
		peak_speed = maxf(peak_speed, speed)
		if time >= DURATION - TAIL_S:
			_max_tail_speed = maxf(_max_tail_speed, speed)
		if step == 0:
			_initial_velocities[i] = velocity
		elif step == 1 and _count_coins == TWO_START.size():
			var impulse := (velocity - _initial_velocities[i] + gravity_step) * body.mass
			_first_coin_sum += impulse
			_first_target_impulses.append(impulse.length())
			_first_force_error = maxf(_first_force_error, (impulse + _forces[i] * dt).length())
		if not burning or ((selected != null or opposite != null) and body != selected and body != opposite):
			_forces[i] = Vector3.ZERO
			continue
		if live_pgs:
			continue
		var raw := Push.on_player(pos - player.position, body.mass)
		if pulling != (body == opposite):
			raw = -raw
		var magnitude := raw.length()
		var dir := raw / magnitude if magnitude > 0.0 else Vector3.ZERO
		var along := (player.linear_velocity - velocity).dot(dir)
		if not _touched[i]:
			_peak_free_along = maxf(_peak_free_along, along)
		var supported := on_floor and dir.y > 0.0 and velocity.y < 0.01
		if body.freeze:
			_target_inverse[i] = 0.0
		else:
			_target_inverse[i] = (1.0 - dir.y * dir.y if supported else 1.0) / body.mass
		# A fixed target does not share the player's gravitational drift.
		var drift := maxf(0.0, -gravity_step.dot(dir)) if supported or body.freeze else 0.0
		var headroom := maxf(0.0, limit - along - drift)
		_headroom[i] = headroom
		var faded := minf(magnitude, cap) * Push.fade(along, limit)
		var inverse_pair := 1.0 / player.mass + _target_inverse[i]
		_forces[i] = dir * minf(faded, headroom / (inverse_pair * dt))
		sum_force += _forces[i]
		total_magnitude += _forces[i].length()
	if step % 4 == 0:
		_measure_overlap()
	if live_pgs:
		var audit := _audit_room(player, gravity, dt)
		_tick_pgs(player, floor_body, gravity_step, limit, cap, dt, burning, pulling, selected, opposite, actions)
		if magnet_enabled and bodies.size() > 1 and not bodies[1].freeze:
			_apply_magnet(bodies[1], dt, actions)
		laws.bubble = moving_bubble
		reading = WorldStep.step(world, actions, laws, dt)
		world = reading.next_world
		var ledger: Dictionary = reading.energy_impulse_ledger
		ledger.merge(audit)
		if actions.has("magnet_transfer"):
			ledger.mechanical_transfers.append(actions.magnet_transfer)
			ledger["magnet_transfer"] = actions.magnet_transfer
		_previous_transfers = ledger.mechanical_transfers.duplicate()
		return
	# Each active link gets the same scale, including the recoil from all links.
	var shared_accel := sum_force / player.mass
	# Budget total applied force, not just net recoil: opposing links still cost.
	var scale := minf(1.0, cap / total_magnitude) if total_magnitude > 0.0 else 1.0
	for i in range(bodies.size()):
		var magnitude := _forces[i].length()
		if magnitude > 0.0:
			var growth := shared_accel.dot(_forces[i] / magnitude) + magnitude * _target_inverse[i]
			if growth > 0.0:
				scale = minf(scale, _headroom[i] / (growth * dt))
	if burning:
		var recoil := sum_force * scale * dt
		player.apply_central_force(sum_force * scale)
		actions.kick_work_j = recoil.dot(player.linear_velocity) + recoil.length_squared() / (2.0 * player.mass)
		for i in range(bodies.size()):
			_forces[i] *= scale
			var kick := -_forces[i] * dt
			if kick == Vector3.ZERO:
				continue
			var body := bodies[i]
			body.apply_central_force(-_forces[i])
			actions.impulses.append({"target": body.name, "target_ns": kick, "player_ns": -kick})
			if not body.freeze:
				actions.kick_work_j += kick.dot(body.linear_velocity) + kick.length_squared() / (2.0 * body.mass)
	reading = WorldStep.step(world, actions, laws, dt)
	world = reading.next_world


## Before each new kick, compare the actual engine state to the previous
## pre-kick sample. Missing engine transfers remain in the reported residual.
func _audit_room(player: RigidBody3D, gravity: float, dt: float) -> Dictionary:
	var state := {"energy_j": 0.0, "momentum_ns": Vector3.ZERO,
		"angular_momentum_nms": Vector3.ZERO, "mass_kg": 0.0, "mass_moment_kg_m": Vector3.ZERO}
	var rigid: Array[RigidBody3D] = [player]
	rigid.append_array(bodies)
	for body in rigid:
		if body.freeze:
			continue
		var p := body.mass * body.linear_velocity
		var center := body.global_position
		var spin := Vector3.ZERO
		var inverse := body.get_inverse_inertia_tensor()
		if not body.lock_rotation and inverse.determinant() != 0.0:
			spin = inverse.inverse() * body.angular_velocity
		state.energy_j += 0.5 * (p.dot(body.linear_velocity) + spin.dot(body.angular_velocity)) + body.mass * gravity * center.y
		state.momentum_ns += p
		state.angular_momentum_nms += center.cross(p) + spin
		state.mass_kg += body.mass
		state.mass_moment_kg_m += body.mass * center
	var ledger := {}
	if not _previous_snapshot.is_empty():
		var down := Vector3.DOWN * gravity * dt
		var moment: Vector3 = (_previous_snapshot.mass_moment_kg_m + state.mass_moment_kg_m) * 0.5
		_previous_transfers.append({"domain": "gravity", "contract": "conservative",
			"source": "uniform field; potential included in state", "work_j": 0.0,
			"impulse_ns": down * _previous_snapshot.mass_kg, "angular_impulse_nms": moment.cross(down)})
		ledger.observed_room_balance = TransferLedger.balance(_previous_snapshot, state, _previous_transfers)
		ledger.observed_interval_transfers = _previous_transfers
	_previous_snapshot = state
	return ledger


func _apply_magnet(body: RigidBody3D, dt: float, actions: Dictionary) -> void:
	var force := PermanentMagnet.force(body.global_position - MAGNET_POSITION,
		MAGNET_MOMENT, STEEL_POLARIZABILITY, MAGNET_RADIUS)
	var impulse := force * dt
	actions["magnet_transfer"] = {"domain": "fixed permanent magnet", "contract": "conservative",
		"source": "prescribed impulse; isolated fixed-pose kick work estimate; field energy excluded",
		"work_j": impulse.dot(body.linear_velocity + impulse / (2.0 * body.mass)),
		"impulse_ns": impulse, "angular_impulse_nms": body.global_position.cross(impulse)}
	body.apply_central_impulse(impulse)

func application_offset(index: int) -> Vector3:
	return bodies[index].global_basis.x * minf(0.01, _sizes[index].x * 0.5)



## Floor normals predict coupling for the link limiter. Only actuator impulses
## are committed here: Jolt owns actual contacts, friction and pose correction.
func _tick_pgs(player: RigidBody3D, floor_body: StaticBody3D, gravity_step: Vector3,
		limit: float, cap: float, dt: float, burning: bool, pulling: bool,
		selected: RigidBody3D, opposite: RigidBody3D, actions: Dictionary) -> void:
	_forces.fill(Vector3.ZERO)
	sandbox_recoil = Vector3.ZERO
	sandbox_hover = false
	sandbox_links.clear()
	if not burning:
		_warm_links.clear()
		return
	var rigid: Array[RigidBody3D] = [player]
	rigid.append_array(bodies)
	var properties: Array = []
	var free: Array = []
	var rows: Array = []
	var links: Array = []
	var budget := 0.0
	for i in range(rigid.size()):
		var body := rigid[i]
		if i > 0 and body.lock_rotation:
			body.lock_rotation = false
		var fixed := body.freeze
		properties.append({"inverse_mass": 0.0 if fixed else 1.0 / body.mass,
			"inverse_inertia": Basis.from_scale(Vector3.ZERO) if fixed else body.get_inverse_inertia_tensor()})
		free.append({"linear": Vector3.ZERO if fixed else body.linear_velocity - gravity_step,
			"angular": Vector3.ZERO if fixed else body.angular_velocity})
		if not fixed and floor_body in body.get_colliding_bodies():
			var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
			if state != null:
				var center := state.transform.origin + state.center_of_mass
				for contact in range(state.get_contact_count()):
					if state.get_contact_collider_object(contact) != floor_body:
						continue
					# Jolt reports world points and inward-to-body normals despite the API names.
					var normal := state.get_contact_local_normal(contact).normalized()
					if normal.dot(Vector3.UP) <= 0.0:
						continue
					var arm := state.get_contact_local_position(contact) - center
					rows.append({"id": -1 - rows.size(), "terms": [RigidRows.term(i, arm, normal)],
						"lower": 0.0, "upper": INF, "target": 0.0})
	var origin := player.global_position
	if sandbox_config != null:
		origin.y += 0.45
	for i in range(bodies.size()):
		var body := bodies[i]
		if (selected != null or opposite != null) and body != selected and body != opposite:
			continue
		# Use a material point, not the target centre, for the live 6-DoF link.
		var offset := application_offset(i)
		var displacement := body.global_position + offset - origin
		var raw := Push.on_player(displacement, body.mass)
		var raw_strength := raw.length()
		if raw_strength <= 0.0:
			continue
		var direction := raw / raw_strength
		var strength := raw_strength if sandbox_config == null else SandboxForce.magnitude(
			displacement.length(), sandbox_resistance[i], sandbox_flare, sandbox_config)
		var is_pull := pulling != (body == opposite)
		if is_pull:
			direction = -direction
		var terms := [RigidRows.term(0, Vector3.ZERO, direction), RigidRows.term(i + 1, offset, -direction)]
		var force_cap := cap if sandbox_config == null else float(sandbox_config.max_force_n) \
			* (float(sandbox_config.flare_multiplier) if sandbox_flare else 1.0)
		var burn_dt := dt * (sandbox_burn_fractions.y if is_pull else sandbox_burn_fractions.x) \
			if sandbox_config != null else dt
		var upper := minf(strength, force_cap) * Push.fade(RigidRows.velocity(free, terms), limit) * burn_dt
		if upper <= 0.0:
			continue
		links.append({"id": 2 * i + int(is_pull), "terms": terms, "lower": 0.0, "upper": upper,
			"target": limit, "direction": direction, "offset": offset, "index": i})
		budget += upper
	if sandbox_config != null and opposite != null and links.size() == 2 \
			and sandbox_anchored[links[0].index] and sandbox_anchored[links[1].index]:
		var weights := SandboxForce.hover_weights(links[0].direction * (links[0].upper / dt),
			links[1].direction * (links[1].upper / dt),
			maxf(0.0, player.mass * gravity_step.y / dt - float(sandbox_config.hover_damping) * player.linear_velocity.y))
		if weights != Vector2.ONE:
			sandbox_hover = true
			links[0].upper *= weights.x
			links[1].upper *= weights.y
	# The old shared cap belongs to the benchmark/fixture, not sandbox tuning.
	var budget_scale := minf(1.0, cap * dt / budget) if sandbox_config == null and budget > 0.0 else 1.0
	for link in links:
		link.upper *= budget_scale
		rows.append(link)
	# Contact slots can reorder or disappear; only persistent actuator IDs are warm-started.
	var solve := RigidRows.solve(properties, free, rows, [], _warm_links, 16)
	_warm_links.clear()
	var recoil := Vector3.ZERO
	for link in links:
		var impulse: float = solve.impulses[link.id]
		_warm_links[link.id] = impulse
		if impulse == 0.0:
			continue
		var kick: Vector3 = -link.direction * impulse
		var body := bodies[link.index]
		recoil -= kick
		_forces[link.index] = -kick / dt
		if sandbox_config != null:
			sandbox_links.append(str(body.name))
		var angular: Vector3 = link.offset.cross(kick)
		var body_model: Dictionary = properties[link.index + 1]
		body_model.merge({"position": body.global_position,
			"velocity": Vector3.ZERO if body.freeze else body.linear_velocity,
			"spin": Vector3.ZERO if body.freeze else body.angular_velocity})
		var transfer := TransferLedger.kick(body_model, kick, angular)
		actions.impulses.append({"target": body.name, "target_ns": kick, "player_ns": -kick,
			"target_angular_impulse_about_center_nms": angular, "target_work_j": transfer.work_j,
			"target_world_angular_impulse_nms": transfer.angular_impulse_nms})
		body.apply_impulse(kick, link.offset)
	var player_model: Dictionary = properties[0]
	player_model.merge({"position": player.global_position, "velocity": player.linear_velocity,
		"spin": player.angular_velocity})
	var player_transfer := TransferLedger.kick(player_model, recoil, Vector3.ZERO)
	for entry in actions.impulses:
		entry.work_j = entry.target_work_j + entry.player_ns.dot(player_transfer.mid_linear)
		entry.angular_impulse_nms = entry.target_world_angular_impulse_nms + player.global_position.cross(entry.player_ns)
		actions.kick_work_j += entry.work_j
	player.apply_central_impulse(recoil)
	sandbox_recoil = recoil


## Geometric separation from the infinite horizontal floor plane, not a contact test.
static func floor_plane_gap(collider: CollisionShape3D, floor_y: float) -> float:
	var transform := collider.global_transform
	var up := Vector3(transform.basis.x.y, transform.basis.y.y, transform.basis.z.y)
	var extent: float
	if collider.shape is CylinderShape3D:
		var cylinder := collider.shape as CylinderShape3D
		extent = absf(up.y) * cylinder.height * 0.5 + Vector2(up.x, up.z).length() * cylinder.radius
	else:
		extent = up.abs().dot((collider.shape as BoxShape3D).size * 0.5)
	return transform.origin.y - floor_y - extent


func _measure_overlap() -> void:
	for i in range(bodies.size()):
		for j in range(i + 1, bodies.size()):
			var d := (bodies[j].position - bodies[i].position).abs()
			var vertical := d.y - _sizes[i].y - _sizes[j].y
			if vertical >= 0.0:
				continue
			var horizontal: float
			if j < _count_coins:
				horizontal = Vector2(d.x, d.z).length() - _sizes[i].x - _sizes[j].x
			elif i < _count_coins:
				var box_delta := Vector2(d.x, d.z) - Vector2.ONE * _sizes[j].x
				horizontal = box_delta.max(Vector2.ZERO).length() \
					+ minf(0.0, maxf(box_delta.x, box_delta.y)) - _sizes[i].x
			else:
				horizontal = maxf(d.x, d.z) - _sizes[i].x - _sizes[j].x
			_min_pair_gap = minf(_min_pair_gap, maxf(horizontal, vertical))


func finish_cycle() -> void:
	_fewest_landed = mini(landed, _fewest_landed)


func report(limit: float) -> Dictionary:
	var residual := (_first_player_impulse + _first_coin_sum).length()
	var passes := _fewest_landed == bodies.size() and _min_floor_gap_over_floor >= -0.02 \
		and _min_pair_gap >= -0.023 and _max_tail_speed_over_floor < 0.12
	if _count_coins == TWO_START.size():
		passes = passes and _first_target_impulses.size() == 2 and _first_target_impulses.min() > 0.0 \
			and residual < 0.0001 and _first_force_error < 0.00001 and _peak_free_along <= limit + 0.06
	_frame_usec.sort()
	return {
		"pass": passes, "targets": bodies.size(), "coins": _count_coins,
		"blocks": bodies.size() - _count_coins, "min_landed": _fewest_landed,
		"peak_speed_m_s": peak_speed, "peak_free_along_m_s": _peak_free_along,
		"min_floor_plane_gap_m" if live_pgs else "min_floor_gap_m": _min_floor_gap,
		"min_floor_gap_over_floor_m": _min_floor_gap_over_floor,
		"worst_floor_sample_over_floor": _worst_floor_sample_over_floor,
		"left_floor_count": _left_floor_events.size(), "left_floor_events": _left_floor_events,
		"min_pair_gap_m": _min_pair_gap,
		"worst_floor_sample": _worst_floor_sample,
		"tail_speed_m_s": _max_tail_speed, "tail_speed_over_floor_m_s": _max_tail_speed_over_floor,
		"pair_residual_ns": residual,
		"first_target_impulses_ns": _first_target_impulses, "first_force_error_ns": _first_force_error,
		"first_coin_sum_ns": [_first_coin_sum.x, _first_coin_sum.y, _first_coin_sum.z],
		"first_player_impulse_ns": [_first_player_impulse.x, _first_player_impulse.y, _first_player_impulse.z],
		"tick_p95_ms": _frame_usec[floori(0.95 * (_frame_usec.size() - 1))] / 1000.0,
	}


## AABB footprint test against the finite floor top. Upright coins use the
## exact circle-to-rectangle distance; boxes and tilted shapes use projected
## support extents, which conservatively retain edge overlaps.
static func footprint_overlaps_floor(collider: CollisionShape3D, floor_collider: CollisionShape3D) -> bool:
	if not floor_collider.shape is BoxShape3D:
		return true
	var floor_box := floor_collider.shape as BoxShape3D
	var floor_half := floor_box.size * 0.5
	var center := collider.global_position - floor_collider.global_position
	if collider.shape is CylinderShape3D:
		var cylinder := collider.shape as CylinderShape3D
		var basis := collider.global_basis
		if absf(basis.y.dot(Vector3.UP)) > 0.999:
			var dx := maxf(absf(center.x) - floor_half.x, 0.0)
			var dz := maxf(absf(center.z) - floor_half.z, 0.0)
			return dx * dx + dz * dz <= cylinder.radius * cylinder.radius
		var half_height := cylinder.height * 0.5
		var extent_x := cylinder.radius * sqrt(basis.x.x * basis.x.x + basis.z.x * basis.z.x) \
			+ half_height * absf(basis.y.x)
		var extent_z := cylinder.radius * sqrt(basis.x.z * basis.x.z + basis.z.z * basis.z.z) \
			+ half_height * absf(basis.y.z)
		return absf(center.x) <= floor_half.x + extent_x and absf(center.z) <= floor_half.z + extent_z
	if collider.shape is BoxShape3D:
		var half := (collider.shape as BoxShape3D).size * 0.5
		var basis := collider.global_basis
		var extent_x := absf(basis.x.x) * half.x + absf(basis.y.x) * half.y + absf(basis.z.x) * half.z
		var extent_z := absf(basis.x.z) * half.x + absf(basis.y.z) * half.y + absf(basis.z.z) * half.z
		return absf(center.x) <= floor_half.x + extent_x and absf(center.z) <= floor_half.z + extent_z
	return true
