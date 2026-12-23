extends RefCounted

const Push := preload("res://allomancy/push.gd")
const DURATION := 4.0
const BURN_S := 0.75
const TAIL_S := 0.4
const TWO_START := [Vector3(-0.22, 0.66, -0.05), Vector3(0.22, 0.55, 0.13)]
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
var _min_pair_gap := 0.0
var _max_tail_speed := 0.0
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
	var block_count := BLOCK_MASSES.size() if with_blocks else 0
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
			body.mass = BLOCK_MASSES[i - coin_count]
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
	_min_pair_gap = 0.0
	_max_tail_speed = 0.0
	_peak_free_along = 0.0
	peak_speed = 0.0
	_last_frame_usec = 0
	_frame_usec.clear()


func reset_cycle(player: RigidBody3D, cycle: int) -> void:
	player.freeze = true
	player.position = Vector3.UP
	player.freeze = false
	player.linear_velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	for i in range(bodies.size()):
		var body := bodies[i]
		var start: Vector3
		if _count_coins == TWO_START.size():
			start = TWO_START[i]
		elif _count_coins == PILE_START.size():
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
	landed = 0


func tick(player: RigidBody3D, floor_body: StaticBody3D, step: int, time: float, gravity: float,
		limit: float, cap: float, dt: float, burning: bool) -> void:
	var now := Time.get_ticks_usec()
	if _last_frame_usec != 0:
		_frame_usec.append(now - _last_frame_usec)
	_last_frame_usec = now
	var sum_force := Vector3.ZERO
	var gravity_step := Vector3.UP * gravity * dt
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
		var gap := pos.y - _sizes[i].y
		var touching := body.get_contact_count() > 0
		var on_floor := touching and gap <= 0.02 and floor_body in body.get_colliding_bodies()
		if touching and not _touched[i]:
			_touched[i] = 1
			landed += 1
		_min_floor_gap = minf(_min_floor_gap, gap)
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
		if not burning:
			continue
		var raw := Push.on_player(pos - player.position, body.mass)
		var magnitude := raw.length()
		var dir := raw / magnitude if magnitude > 0.0 else Vector3.ZERO
		var along := (player.linear_velocity - velocity).dot(dir)
		if not _touched[i]:
			_peak_free_along = maxf(_peak_free_along, along)
		var supported := on_floor and dir.y > 0.0 and velocity.y < 0.01
		_target_inverse[i] = (1.0 - dir.y * dir.y if supported else 1.0) / body.mass
		# A downward Push on a supported target leaves free fall only on the player.
		var drift := maxf(0.0, -gravity_step.dot(dir)) if supported else 0.0
		var headroom := maxf(0.0, limit - along - drift)
		_headroom[i] = headroom
		var faded := minf(magnitude, cap) * Push.fade(along, limit)
		var inverse_pair := 1.0 / player.mass + _target_inverse[i]
		_forces[i] = dir * minf(faded, headroom / (inverse_pair * dt))
		sum_force += _forces[i]
	if step % 4 == 0:
		_measure_overlap()
	if not burning:
		return
	# Each active link gets the same scale, including the recoil from all links.
	var shared_accel := sum_force / player.mass
	var scale := 1.0
	for i in range(bodies.size()):
		var magnitude := _forces[i].length()
		if magnitude > 0.0:
			var growth := shared_accel.dot(_forces[i] / magnitude) + magnitude * _target_inverse[i]
			if growth > 0.0:
				scale = minf(scale, _headroom[i] / (growth * dt))
	player.apply_central_force(sum_force * scale)
	for i in range(bodies.size()):
		_forces[i] *= scale
		bodies[i].apply_central_force(-_forces[i])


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
	var passes := _fewest_landed == bodies.size() and _min_floor_gap >= -0.02 \
		and _min_pair_gap >= -0.023 and _max_tail_speed < 0.12
	if _count_coins == TWO_START.size():
		passes = passes and _first_target_impulses.size() == 2 and _first_target_impulses.min() > 0.0 \
			and residual < 0.0001 and _first_force_error < 0.00001 and _peak_free_along <= limit + 0.06
	_frame_usec.sort()
	return {
		"pass": passes, "targets": bodies.size(), "min_landed": _fewest_landed,
		"peak_speed_m_s": peak_speed, "peak_free_along_m_s": _peak_free_along,
		"min_floor_gap_m": _min_floor_gap, "min_pair_gap_m": _min_pair_gap,
		"tail_speed_m_s": _max_tail_speed, "pair_residual_ns": residual,
		"first_target_impulses_ns": _first_target_impulses, "first_force_error_ns": _first_force_error,
		"first_coin_sum_ns": [_first_coin_sum.x, _first_coin_sum.y, _first_coin_sum.z],
		"first_player_impulse_ns": [_first_player_impulse.x, _first_player_impulse.y, _first_player_impulse.z],
		"tick_p95_ms": _frame_usec[floori(0.95 * (_frame_usec.size() - 1))] / 1000.0,
	}
