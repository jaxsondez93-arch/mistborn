extends SceneTree

const Room := preload("res://levels/fixed_anchor.tscn")
const Trial := preload("res://levels/group_trial.gd")
const Tuning := preload("res://levels/sandbox_defaults.tres")
const DT := 1.0 / 120.0
const TORQUE_IMPULSE_TOL := 0.02 # N m s; contact impulse is Jolt's reported estimate

func _initialize() -> void:
	call_deferred("_verify")

func _angular_momentum_about(body: RigidBody3D, point: Vector3) -> Vector3:
	var inverse := body.get_inverse_inertia_tensor()
	var spin := Vector3.ZERO
	if inverse.determinant() != 0.0:
		spin = inverse.inverse() * body.angular_velocity
	return (body.global_position - point).cross(body.mass * body.linear_velocity) + spin

func _verify() -> void:
	var room := Room.instantiate()
	room.set_script(null)
	root.add_child(room)
	var player := room.get_node("Player") as RigidBody3D
	var floor_body := room.get_node("GroupFloor") as StaticBody3D
	var material := PhysicsMaterial.new()
	material.friction = 0.0
	material.bounce = 0.0
	player.physics_material_override = material
	floor_body.physics_material_override = material
	player.mass = 70.0
	player.lock_rotation = true
	player.axis_lock_linear_x = false
	player.axis_lock_linear_y = false
	player.axis_lock_linear_z = false
	player.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	player.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	player.linear_damp = 0.0
	player.angular_damp = 0.0
	player.gravity_scale = 1.0
	var trial := Trial.new()
	trial.activate(room, room.get_node("LooseCoin"), room.get_node("Block"), 2, false)
	trial.reset_cycle(player, 0)
	trial.sandbox_config = Tuning
	trial.sandbox_resistance = PackedFloat32Array([0.0, 0.0])
	trial.sandbox_anchored = PackedByteArray([1, 0])
	trial.live_pgs = true
	var target := trial.bodies[0]
	for body in trial.bodies:
		body.freeze = true
		body.collision_layer = 0
		body.collision_mask = 0
		body.gravity_scale = 0.0
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 1.0, 0.0)
	target.global_position = Vector3(2.0, 1.45, 0.0)
	await physics_frame
	for frame in range(60):
		await physics_frame
	var state := PhysicsServer3D.body_get_direct_state(player.get_rid())
	if state == null or state.get_contact_count() == 0:
		push_error("Standing torque check did not establish player-floor contact")
		quit(1)
		return
	var foot := state.get_contact_local_position(0)
	var before_position := player.global_position
	var l0 := _angular_momentum_about(player, foot)
	trial.tick(player, floor_body, 0, 0.0, 9.81, 8.0, 0.0, DT, true, false, target)
	var entries: Array = trial.reading.energy_impulse_ledger.allomantic_impulses_ns
	if entries.size() != 1:
		push_error("Standing torque check expected one Allomantic impulse")
		quit(1)
		return
	await physics_frame
	state = PhysicsServer3D.body_get_direct_state(player.get_rid())
	var contact_torque_impulse := Vector3.ZERO
	var contact_impulse := Vector3.ZERO
	if state != null:
		for i in range(state.get_contact_count()):
			var point := state.get_contact_local_position(i)
			var impulse := state.get_contact_impulse(i)
			contact_torque_impulse += (point - foot).cross(impulse)
			contact_impulse += impulse
	var gravity_impulse := Vector3.DOWN * player.mass * 9.81 * DT
	var middle_position := (before_position + player.global_position) * 0.5
	var gravity_torque_impulse := (middle_position - foot).cross(gravity_impulse)
	var player_impulse: Vector3 = entries[0].player_ns
	var allomantic_torque_impulse := (before_position - foot).cross(player_impulse)
	var expected_delta := gravity_torque_impulse + allomantic_torque_impulse + contact_torque_impulse
	var l1 := _angular_momentum_about(player, foot)
	var delta_l := l1 - l0
	var residual := delta_l - expected_delta
	var passes: bool = residual.length() <= TORQUE_IMPULSE_TOL
	print("STANDING_TORQUE " + JSON.stringify({"pass": passes,
		"contact_point_m": foot, "angular_momentum_change_nms": delta_l,
		"gravity_torque_impulse_nms": gravity_torque_impulse,
		"allomantic_torque_impulse_nms": allomantic_torque_impulse,
		"reported_contact_torque_impulse_nms": contact_torque_impulse,
		"reported_contact_impulse_ns": contact_impulse,
		"torque_impulse_residual_nms": residual,
		"contact_impulse_class": "Jolt estimate", "player_rotation_locked": player.lock_rotation}))
	quit(0 if passes else 1)
