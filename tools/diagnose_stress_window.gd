extends SceneTree

const Room := preload("res://levels/fixed_anchor.tscn")
const Trial := preload("res://levels/group_trial.gd")
const Push := preload("res://allomancy/push.gd")
const DT := 1.0 / 120.0
const TARGET_INDEX := 14 # GroupCoin15

func _initialize() -> void:
	call_deferred("_run")

func _contacts(body: RigidBody3D) -> Array:
	var result: Array = []
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	if state == null:
		return result
	for i in range(state.get_contact_count()):
		var collider := state.get_contact_collider_object(i)
		result.append({"collider": str(collider.name) if collider != null else "<none>",
			"impulse_ns": state.get_contact_impulse(i),
			"position_m": state.get_contact_local_position(i),
			"normal": state.get_contact_local_normal(i)})
	return result

func _run() -> void:
	var gravity_only := "--gravity-only" in OS.get_cmdline_user_args()
	var room := Room.instantiate()
	room.set_script(null)
	root.add_child(room)
	var player := room.get_node("Player") as RigidBody3D
	var floor_body := room.get_node("GroupFloor") as StaticBody3D
	var floor_shape := room.get_node("GroupFloor/FloorShape") as CollisionShape3D
	floor_shape.disabled = false
	var trial := Trial.new()
	trial.activate(room, room.get_node("LooseCoin"), room.get_node("Block"), 16, true)
	trial.reset_cycle(player, 0, true)
	player.gravity_scale = 1.0
	for body in trial.bodies:
		body.gravity_scale = 1.0
		body.can_sleep = false
	var target := trial.bodies[TARGET_INDEX]
	var history: Array[Dictionary] = []
	var crossing_step := -1
	var tick := 0
	while tick < 360:
		var time := float(tick) * DT
		var burning := not gravity_only and time < Trial.BURN_S
		trial.tick(player, floor_body, tick, time, 9.81, 8.0, 1200.0, DT, burning)
		var target_force: Vector3 = trial._forces[TARGET_INDEX]
		var displacement := target.global_position - player.global_position
		var raw := Push.on_player(displacement, target.mass)
		var dir := raw.normalized() if raw.length_squared() > 0.0 else Vector3.ZERO
		var along := (player.linear_velocity - target.linear_velocity).dot(dir)
		var row_upper := minf(raw.length(), 1200.0) * Push.fade(along, 8.0) * DT if burning else 0.0
		await physics_frame
		var gap := target.position.y - 0.025
		var sample := {"step": tick + 1, "time_s": float(tick + 1) * DT,
			"position_m": target.global_position, "velocity_m_s": target.linear_velocity,
			"floor_gap_m": gap, "contacts": _contacts(target),
			"j_target_ns": target_force * DT,
			"j_magnitude_ns": target_force.length() * DT,
			"per_row_upper_before_shared_cap_ns": row_upper,
			"allomancy_burning": burning}
		history.append(sample)
		if gap < 0.0 and crossing_step < 0:
			crossing_step = tick + 1
			var start := maxi(0, history.size() - 21)
			for i in range(start, history.size()):
				print("STRESS_WINDOW " + JSON.stringify(history[i]))
			print("STRESS_CROSSING " + JSON.stringify({"mode": "gravity_contacts_only" if gravity_only else "benchmark_allomancy",
				"crossing_step": crossing_step, "floor_bounds_xz_m": [-11.0, 11.0],
				"target_xz_m": Vector2(target.global_position.x, target.global_position.z),
				"coin_radius_m": 0.16, "coin_thickness_m": 0.05,
				"dt_s": DT, "abs_vy_dt_m": absf(target.linear_velocity.y) * DT,
				"ccd": target.continuous_cd}))
			quit(0)
			return
		tick += 1
	print("STRESS_NO_CROSSING " + JSON.stringify({"mode": "gravity_contacts_only" if gravity_only else "benchmark_allomancy",
		"steps": tick, "target_position_m": target.global_position}))
	quit(0)
