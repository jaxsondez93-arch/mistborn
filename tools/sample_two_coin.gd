extends SceneTree


class Sampler extends Node:
	const GroupTrial := preload("res://levels/group_trial.gd")
	var room: Node

	func _physics_process(dt: float) -> void:
		# Sample before the room updates its forces or freezes the final state.
		var step := int(room.get("_tick"))
		var group: RefCounted = room.get("_group_trial")
		var targets: Array[RigidBody3D] = group.get("bodies")
		if step < 0 or targets.size() != 2:
			printerr("Start the native sampler with --benchmark --setup=two.")
			get_tree().quit(2)
			return
		var forces: PackedVector3Array = group.get("_forces")
		var bodies := [room.get_node("Player") as RigidBody3D, targets[0], targets[1]]
		var incoming := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
		if step > 0 and float(step - 1) / Engine.physics_ticks_per_second < GroupTrial.BURN_S:
			incoming = [forces[0] + forces[1], -forces[0], -forces[1]]
		var observations := []
		for i in range(bodies.size()):
			var body: RigidBody3D = bodies[i]
			var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
			if state == null:
				printerr("Direct Jolt state unavailable")
				get_tree().quit(2)
				return
			var contacts := []
			for index in range(state.get_contact_count()):
				var other := state.get_contact_collider_object(index) as Node
				contacts.append({"other": str(other.name) if other != null else "unknown",
					"estimate": _vec(state.get_contact_impulse(index)),
					"normal": _vec(state.get_contact_local_normal(index)),
					"point": _vec(state.get_contact_local_position(index)),
					"other_point": _vec(state.get_contact_collider_position(index)),
					"shape": state.get_contact_local_shape(index),
					"other_shape": state.get_contact_collider_shape(index)})
			observations.append({"id": str(body.name), "mass": body.mass,
				"x": _vec(body.position), "v": _vec(state.linear_velocity), "omega": _vec(state.angular_velocity),
				"incoming_push": _vec(incoming[i]), "gravity_scale": body.gravity_scale, "contacts": contacts})
		print("COIN_LEDGER " + JSON.stringify({"step": step, "dt": dt, "bodies": observations,
			"gravity": ProjectSettings.get_setting("physics/3d/default_gravity")}))

	func _vec(value: Vector3) -> Array[float]:
		return [value.x, value.y, value.z]


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	var room := (load("res://levels/fixed_anchor.tscn") as PackedScene).instantiate()
	root.add_child(room)
	var sampler := Sampler.new()
	sampler.room = room
	sampler.process_physics_priority = -1
	root.add_child(sampler)
