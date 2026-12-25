extends SceneTree

class Drop extends RigidBody3D:
	var rows: Array = []
	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		var contacts: Array = []
		for i in range(state.get_contact_count()):
			var impulse := state.get_contact_impulse(i)
			var normal := state.get_contact_local_normal(i).normalized()
			var normal_impulse := impulse.dot(normal)
			contacts.append({"impulse_ns": xyz(impulse), "normal_projection_ns": normal_impulse,
				"tangential_projection_ns": xyz(impulse - normal * normal_impulse),
				"contact_slot": i, "body_shape_index": state.get_contact_local_shape(i),
				"collider_shape_index": state.get_contact_collider_shape(i),
				"collider": String(state.get_contact_collider_object(i).name),
				"body_point_raw_m": xyz(state.get_contact_local_position(i)),
				"normal_raw": xyz(state.get_contact_local_normal(i)),
				"body_point_velocity_m_s": xyz(state.get_contact_local_velocity_at_position(i)),
				"other_point_velocity_m_s": xyz(state.get_contact_collider_velocity_at_position(i))})
		var p := state.linear_velocity * mass
		var spin := state.inverse_inertia_tensor.inverse() * state.angular_velocity
		rows.append({"t_s": rows.size() * state.step, "position_m": xyz(state.transform.origin),
			"orientation_xyzw": quaternion_array(state.transform.basis.get_rotation_quaternion()),
			"velocity_m_s": xyz(state.linear_velocity), "spin_rad_s": xyz(state.angular_velocity),
			"energy_j": 0.5 * (p.dot(state.linear_velocity) + spin.dot(state.angular_velocity)) + mass * 9.81 * state.transform.origin.y,
			"translation_j": 0.5 * p.dot(state.linear_velocity),
			"rotation_j": 0.5 * spin.dot(state.angular_velocity),
			"momentum_ns": xyz(p), "angular_momentum_nms": xyz(state.transform.origin.cross(p) + spin),
			"contacts": contacts})

	static func xyz(v: Vector3) -> Array:
		return [v.x, v.y, v.z]

	static func quaternion_array(q: Quaternion) -> Array:
		return [q.x, q.y, q.z, q.w]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var hz := int(args[0])
	var slide := args.size() > 1 and args[1] == "slide"
	var braced := args.size() > 1 and args[1] == "braced"
	var height := 0.25 if slide or braced else (float(args[1]) if args.size() > 1 else 2.0)
	var push := Vector3.DOWN * 20.0 if braced else Vector3.ZERO
	var offset := Vector3.RIGHT * 0.05
	var torque := offset.cross(push)
	var initial_velocity := Vector3.RIGHT * 2.0 if slide else Vector3.ZERO
	Engine.physics_ticks_per_second = hz
	# Let the engine latch the requested rate before inserting the test bodies.
	await physics_frame
	await physics_frame
	var floor_body := StaticBody3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(10, 1, 10)
	floor_body.position.y = -0.5
	add_shape(floor_body, floor_shape)
	root.add_child(floor_body)
	var body := Drop.new()
	body.mass = 1.0
	body.position.y = height
	body.linear_velocity = initial_velocity
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.can_sleep = false
	body.max_contacts_reported = 8
	var material := PhysicsMaterial.new()
	material.friction = 0.5 if slide else 0.0
	material.bounce = 0.0
	floor_body.physics_material_override = material
	body.physics_material_override = material
	var sphere := SphereShape3D.new()
	sphere.radius = 0.25
	add_shape(body, sphere)
	# Jolt's first callback already contains one gravity tick. Preserve the
	# configured release state separately at t=0, before adding the body.
	body.rows.append({"t_s": 0.0, "position_m": Drop.xyz(body.position), "orientation_xyzw": [0, 0, 0, 1],
		"velocity_m_s": Drop.xyz(initial_velocity), "spin_rad_s": [0, 0, 0],
		"energy_j": 9.81 * body.position.y + 0.5 * initial_velocity.length_squared(),
		"translation_j": 0.5 * initial_velocity.length_squared(), "rotation_j": 0.0,
		"momentum_ns": Drop.xyz(initial_velocity), "angular_momentum_nms": Drop.xyz(body.position.cross(initial_velocity)), "contacts": []})
	root.add_child(body)
	if braced:
		# Prescribed external actuator, held in world coordinates relative to COM.
		body.add_constant_force(push, offset)
	while body.rows.size() <= hz:
		await physics_frame
	var first: Dictionary = body.rows[0]
	var last: Dictionary = body.rows[hz]
	var impulse := Vector3.ZERO
	var first_contact := -1.0
	var actuator_work := 0.0
	var dt := 1.0 / hz
	for i in range(1, hz + 1):
		var row: Dictionary = body.rows[i]
		var previous: Dictionary = body.rows[i - 1]
		var reported := Vector3.ZERO
		for contact in row.contacts:
			if first_contact < 0.0:
				first_contact = row.t_s
			var j: Array = contact.impulse_ns
			reported += Vector3(j[0], j[1], j[2])
		impulse += reported
		var required := vector(row.momentum_ns) - vector(previous.momentum_ns) - (Vector3.DOWN * 9.81 + push) * dt
		var step_work := push.dot(vector(row.position_m) - vector(previous.position_m)) \
			+ torque.dot(vector(row.spin_rad_s) + vector(previous.spin_rad_s)) * (0.5 * dt)
		actuator_work += step_work
		row["actuator_work_j"] = step_work
		row["energy_residual_j"] = row.energy_j - previous.energy_j - step_work
		row["sphere_floor_geometric_overlap_m"] = 0.25 - row.position_m[1]
		row["step"] = i
		row["sample_phase"] = "_integrate_forces callback; report application timing unknown"
		row["previous_momentum_ns"] = previous.momentum_ns
		row["contact_count"] = row.contacts.size()
		row["required_impulse_reconstruction_ns"] = Drop.xyz(required)
		row["reported_step_impulse_ns"] = Drop.xyz(reported)
		row["report_minus_required_ns"] = Drop.xyz(reported - required)
	var delta_p: Array = []
	var delta_l: Array = []
	for axis in range(3):
		delta_p.append(last.momentum_ns[axis] - first.momentum_ns[axis])
		delta_l.append(last.angular_momentum_nms[axis] - first.angular_momentum_nms[axis])
	print(JSON.stringify({"scenario": "braced" if braced else ("slide" if slide else "drop"), "hz": hz, "release_height_m": height,
		"first": first, "last": last, "first_contact_s": first_contact,
		"known_gravity_ns": [0, -9.81, 0], "known_work_j": actuator_work, "allomancy_work_j": actuator_work,
		"actuator_force_n": Drop.xyz(push), "actuator_offset_m": Drop.xyz(offset),
		"actuator_torque_nm": Drop.xyz(torque), "actuator_impulse_ns": Drop.xyz(push),
		"energy_residual_j": last.energy_j - first.energy_j - actuator_work, "delta_p_ns": delta_p, "delta_l_nms": delta_l,
		"momentum_residual_after_known_ns": Drop.xyz(vector(delta_p) - Vector3.DOWN * 9.81 - push),
		"solver_contact_impulse_ns": Drop.xyz(impulse), "trace": body.rows.slice(0, hz + 1)}))
	quit(0 if first_contact >= 0.0 and absf(first.position_m[1] - height) < 0.00001 else 1)

func vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func add_shape(body: CollisionObject3D, shape: Shape3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)
