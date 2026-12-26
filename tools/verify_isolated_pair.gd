extends SceneTree

const MOMENTUM_TOL := 0.00002 # kg m/s
const ANGULAR_TOL := 0.00002 # kg m^2/s
const ENERGY_TOL := 0.00005 # J

func _initialize() -> void:
	call_deferred("_verify")

func _body(mass: float, position: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = mass
	body.position = position
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.collision_layer = 0
	body.collision_mask = 0
	body.can_sleep = false
	body.lock_rotation = false
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.25
	shape.shape = sphere
	body.add_child(shape)
	root.add_child(body)
	return body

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

func _point_velocity(body: RigidBody3D, offset: Vector3) -> Vector3:
	return body.linear_velocity + body.angular_velocity.cross(offset)

func _verify() -> void:
	var a := _body(70.0, Vector3.ZERO) # Allomancer
	var b := _body(0.005, Vector3(2.0, 0.45, 0.0)) # target under a horizontal raised-origin link
	await physics_frame
	await physics_frame
	var pa := Vector3.LEFT * 0.2
	var pb := -pa
	# Production geometry: player recoil is central; the target receives the
	# opposite horizontal impulse at its COM. The target sits 0.45 m above the
	# player's COM, matching the raised sandbox origin. Thus ΔL = r × Jn ≠ 0.
	var ra := Vector3.ZERO
	var rb := Vector3.ZERO
	var p0 := _momentum(a) + _momentum(b)
	var l0 := _angular_momentum(a) + _angular_momentum(b)
	var k0 := _kinetic_energy(a) + _kinetic_energy(b)
	var va0 := _point_velocity(a, ra)
	var vb0 := _point_velocity(b, rb)
	a.apply_impulse(pa, ra)
	b.apply_impulse(pb, rb)
	await physics_frame
	var va1 := _point_velocity(a, ra)
	var vb1 := _point_velocity(b, rb)
	var work := pa.dot((va0 + va1) * 0.5) + pb.dot((vb0 + vb1) * 0.5)
	var p1 := _momentum(a) + _momentum(b)
	var l1 := _angular_momentum(a) + _angular_momentum(b)
	var k1 := _kinetic_energy(a) + _kinetic_energy(b)
	var energy_residual := (k1 - k0) - work
	var direction := pa.normalized() # production link direction, from target toward player
	var h := Vector3.UP * 0.45
	var expected_angular := -pa.length() * h.cross(direction)
	var angular_match := ((l1 - l0) - expected_angular).length()
	var passes := (p1 - p0).length() <= MOMENTUM_TOL \
		and angular_match <= ANGULAR_TOL and (l1 - l0).length() > ANGULAR_TOL \
		and absf(energy_residual) <= ENERGY_TOL
	print("ISOLATED_PAIR " + JSON.stringify({"pass": passes,
		"linear_momentum_residual_kg_m_s": (p1 - p0).length(),
		"angular_momentum_change_kg_m2_s": (l1 - l0),
		"expected_angular_change_kg_m2_s": expected_angular,
		"angular_geometry_residual_kg_m2_s": angular_match,
		"impulse_magnitude_ns": pa.length(), "raised_origin_m": h,
		"link_direction": direction, "horizontal_link": true,
		"kinetic_energy_change_j": k1 - k0, "impulse_work_j": work,
		"energy_residual_j": energy_residual,
		"external_gravity_or_contact": false}))
	quit(0 if passes else 1)
