extends SceneTree

# Benign standalone reference: no project fixtures, contacts, or external forces.
const SPEED_TOL := 0.000001 # m/s, float32 velocity samples near 1–3 m/s
const MOMENTUM_TOL := 5.0 * SPEED_TOL # kg m/s, total mass = 5 kg
const ENERGY_TOL := 0.000016 # J, bound from m*v*dv at both endpoints


func _initialize() -> void:
	_check.call_deferred()


func _body(mass_kg: float, x: float, speed: float) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = mass_kg
	body.position.x = x
	body.gravity_scale = 0.0
	body.collision_layer = 0
	body.collision_mask = 0
	body.can_sleep = false
	body.lock_rotation = true
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	body.add_child(shape)
	root.add_child(body)
	body.linear_velocity = Vector3(speed, 0.0, 0.0)
	return body


func _check() -> void:
	var a := _body(2.0, -3.0, 1.0)
	var b := _body(3.0, 3.0, -0.5)
	await physics_frame
	var va := a.linear_velocity.x
	var vb := b.linear_velocity.x
	a.apply_central_impulse(Vector3(3.0, 0.0, 0.0))
	b.apply_central_impulse(Vector3(-3.0, 0.0, 0.0))
	await physics_frame
	var ua := a.linear_velocity.x
	var ub := b.linear_velocity.x
	var p0 := a.mass * va + b.mass * vb
	var p1 := a.mass * ua + b.mass * ub
	var dk := 0.5 * (a.mass * (ua * ua - va * va) + b.mass * (ub * ub - vb * vb))
	var passes := absf(va - 1.0) <= SPEED_TOL and absf(vb + 0.5) <= SPEED_TOL \
		and absf(ua - 2.5) <= SPEED_TOL and absf(ub + 1.5) <= SPEED_TOL \
		and absf(p0 - 0.5) <= MOMENTUM_TOL and absf(p1 - 0.5) <= MOMENTUM_TOL \
		and absf(p1 - p0) <= MOMENTUM_TOL and absf(dk - 8.25) <= ENERGY_TOL
	print("PUBLIC_IMPULSE " + JSON.stringify({"pass": passes, "sample_interval_s": 1.0 / Engine.physics_ticks_per_second,
		"A_initial_v_m_s": [va, vb], "A_final_v_m_s": [ua, ub], "C_p_initial_kg_m_s": p0,
		"C_p_final_kg_m_s": p1, "C_delta_K_j": dk, "D_external_impulse_ns": 0.0,
		"C_momentum_residual_ns": p1 - p0, "C_delta_K_error_j": dk - 8.25}))
	quit(0 if passes else 1)
