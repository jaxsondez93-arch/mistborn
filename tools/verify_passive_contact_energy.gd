extends SceneTree

const GRAVITY := 9.81
const ENERGY_TOL := 0.0001 # J

class Drop extends RigidBody3D:
	var samples: Array[Dictionary] = []
	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		var energy := 0.5 * mass * state.linear_velocity.length_squared() \
			+ mass * GRAVITY * state.transform.origin.y
		samples.append({"energy_j": energy, "contacts": state.get_contact_count()})

func _initialize() -> void:
	call_deferred("_verify")

func _verify() -> void:
	Engine.physics_ticks_per_second = 120
	await physics_frame
	await physics_frame
	var material := PhysicsMaterial.new()
	material.friction = 0.0
	material.bounce = 0.0
	var floor_body := StaticBody3D.new()
	floor_body.physics_material_override = material
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(10.0, 1.0, 10.0)
	floor_shape.shape = floor_box
	floor_body.position.y = -0.5
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	var body := Drop.new()
	body.mass = 1.0
	body.position.y = 2.0
	body.can_sleep = false
	body.contact_monitor = true
	body.max_contacts_reported = 4
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.physics_material_override = material
	var sphere_shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.25
	sphere_shape.shape = sphere
	body.add_child(sphere_shape)
	body.samples.append({"energy_j": GRAVITY * body.position.y, "contacts": 0})
	root.add_child(body)
	while body.samples.size() < 121:
		await physics_frame
	var max_gain := -INF
	var first_contact := -1
	for i in range(1, body.samples.size()):
		var current: Dictionary = body.samples[i]
		var previous: Dictionary = body.samples[i - 1]
		max_gain = maxf(max_gain, float(current.energy_j) - float(previous.energy_j))
		if first_contact < 0 and current.contacts > 0:
			first_contact = i
	var final_energy: float = body.samples.back().energy_j
	var passes: bool = first_contact >= 0 and max_gain <= ENERGY_TOL \
		and final_energy < float(body.samples[0].energy_j)
	print("PASSIVE_CONTACT_ENERGY " + JSON.stringify({"pass": passes,
		"physics_hz": Engine.physics_ticks_per_second, "first_contact_step": first_contact,
		"initial_mechanical_energy_j": body.samples[0].energy_j,
		"final_mechanical_energy_j": final_energy, "maximum_step_energy_gain_j": max_gain,
		"restitution": material.bounce, "friction": material.friction}))
	quit(0 if passes else 1)
