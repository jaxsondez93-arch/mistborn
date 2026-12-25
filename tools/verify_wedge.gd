extends SceneTree

const Room := preload("res://levels/fixed_anchor.tscn")
const Group := preload("res://levels/group_trial.gd")

func _initialize() -> void:
	call_deferred("_verify")

func _verify() -> void:
	var scene := Room.instantiate()
	scene.set_script(null)
	root.add_child(scene)
	var player := scene.get_node("Player") as RigidBody3D
	var trial := Group.new()
	trial.activate(scene, scene.get_node("LooseCoin"), scene.get_node("Block"), 1, false)
	var coin := trial.bodies[0]
	player.freeze = true
	player.collision_layer = 0
	player.collision_mask = 0
	coin.gravity_scale = 0.0
	coin.can_sleep = false
	coin.position = Vector3(0, 5, 0)
	coin.freeze = false
	Engine.physics_ticks_per_second = 120
	var walls: Array[StaticBody3D] = []
	var radius := (coin.get_node("CoinShape").shape as CylinderShape3D).radius
	for x in [-1.0, 1.0]:
		var wall := StaticBody3D.new()
		scene.add_child(wall)
		walls.append(wall)
		var face := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(.1, 1, 1)
		face.shape = box
		face.position = Vector3(x * (radius + .054), 5, 0)
		wall.add_child(face)
	var dt := 1.0 / Engine.physics_ticks_per_second
	var peak_x := 0.0
	var switches := 0
	var previous_contacts := 0
	for step in range(120):
		await physics_frame
		var contacts := 0
		for collider in coin.get_colliding_bodies():
			var index := walls.find(collider)
			if index >= 0:
				contacts |= 1 << index
		if contacts != previous_contacts:
			switches += 1
		previous_contacts = contacts
		peak_x = maxf(peak_x, absf(coin.position.x))
		player.position = Vector3(0.4 if ((step >> 2) % 2) == 0 else -0.4, 5, 0)
		trial.tick(player, walls[0], step, step * dt, 0, 8, 100, dt, true, true)
	var passed := switches >= 4 and peak_x <= .024
	print("Wedge Pull: contact-state switches=", switches, " peak travel m=", peak_x, " pass=", passed)
	quit(0 if passed else 1)
