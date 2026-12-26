extends SceneTree

const Room := preload("res://levels/fixed_anchor.tscn")
const Trial := preload("res://levels/group_trial.gd")
const Tuning := preload("res://levels/sandbox_defaults.tres")
const DT := 1.0 / 120.0
const MOMENTUM_TOL := 0.0001 # kg m/s
const ANGULAR_TOL := 0.0001 # kg m^2/s
const ENERGY_TOL := 0.0001 # J

func _initialize() -> void:
	call_deferred("_verify")

func _momentum(body: RigidBody3D) -> Vector3:
	return body.mass * body.linear_velocity

func _angular_momentum(body: RigidBody3D) -> Vector3:
	var inverse := body.get_inverse_inertia_tensor()
	var spin := Vector3.ZERO
	if inverse.determinant() != 0.0:
		spin = inverse.inverse() * body.angular_velocity
	return body.global_position.cross(_momentum(body)) + spin

func _kinetic_energy(body: RigidBody3D) -> float:
	var inverse := body.get_inverse_inertia_tensor()
	var spin := Vector3.ZERO
	if inverse.determinant() != 0.0:
		spin = inverse.inverse() * body.angular_velocity
	return 0.5 * body.mass * body.linear_velocity.length_squared() \
		+ 0.5 * spin.dot(body.angular_velocity)

func _verify() -> void:
	var room := Room.instantiate()
	room.set_script(null)
	root.add_child(room)
	var player := room.get_node("Player") as RigidBody3D
	var floor_body := room.get_node("GroupFloor") as StaticBody3D
	var trial := Trial.new()
	trial.activate(room, room.get_node("LooseCoin"), room.get_node("Block"), 2, false)
	trial.reset_cycle(player, 0)
	trial.sandbox_config = Tuning
	trial.sandbox_resistance = PackedFloat32Array([0.0, 0.0])
	trial.sandbox_anchored = PackedByteArray([0, 0])
	trial.live_pgs = true
	var target := trial.bodies[0]
	for body in [player, trial.bodies[0], trial.bodies[1]]:
		body.gravity_scale = 0.0
		body.collision_layer = 0
		body.collision_mask = 0
		body.axis_lock_linear_x = false
		body.axis_lock_linear_y = false
		body.axis_lock_linear_z = false
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
	player.global_position = Vector3.ZERO
	player.lock_rotation = true
	target.global_position = Vector3(2.0, 0.45, 0.0)
	await physics_frame
	await physics_frame
	var p0 := _momentum(player) + _momentum(target)
	var l0 := _angular_momentum(player) + _angular_momentum(target)
	var k0 := _kinetic_energy(player) + _kinetic_energy(target)
	trial.tick(player, floor_body, 0, 0.0, 0.0, 8.0, 0.0, DT, true, false, target)
	var ledger: Dictionary = trial.reading.energy_impulse_ledger
	var entries: Array = ledger.allomantic_impulses_ns
	if entries.size() != 1:
		push_error("Expected one production-path Allomantic impulse")
		quit(1)
		return
	await physics_frame
	var p1 := _momentum(player) + _momentum(target)
	var l1 := _angular_momentum(player) + _angular_momentum(target)
	var k1 := _kinetic_energy(player) + _kinetic_energy(target)
	var angular_predicted: Vector3 = entries[0].angular_impulse_nms
	var accounted_work := 0.0
	for entry in entries:
		accounted_work += float(entry.work_j)
	var momentum_residual := (p1 - p0).length()
	var angular_residual := ((l1 - l0) - angular_predicted).length()
	var energy_residual := (k1 - k0) - accounted_work
	var passes: bool = momentum_residual <= MOMENTUM_TOL and angular_residual <= ANGULAR_TOL \
		and absf(energy_residual) <= ENERGY_TOL and not entries[0].angular_impulse_nms.is_zero_approx()
	print("LIVE_PAIR_ACCOUNTING " + JSON.stringify({"pass": passes,
		"linear_momentum_residual_kg_m_s": momentum_residual,
		"angular_momentum_change_nms": (l1 - l0),
		"accounted_angular_impulse_nms": angular_predicted,
		"angular_accounting_residual_nms": angular_residual,
		"kinetic_energy_change_j": k1 - k0, "accounted_allomantic_work_j": accounted_work,
		"energy_residual_j": energy_residual, "player_rotation_locked": player.lock_rotation,
		"gravity_and_contacts_disabled": true}))
	quit(0 if passes else 1)
