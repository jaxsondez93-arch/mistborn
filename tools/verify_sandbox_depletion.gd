extends SceneTree

const Room := preload("res://levels/fixed_anchor.tscn")
const WINDOW_S := 1.0 / 120.0
const FORCE_N := 100.0
const BURN_RATE := 8.0
const TIME_TOL_S := 1e-9
const RESERVE_TOL := 1e-9
const IMPULSE_TOL_NS := 1e-6


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not "--open-sandbox" in OS.get_cmdline_user_args():
		push_error("Use -- --open-sandbox --hz=120 (or --hz=240)")
		quit(2)
		return
	var room = Room.instantiate()
	root.add_child(room)
	room.set_physics_process(false)
	var hz := Engine.physics_ticks_per_second
	if hz != 120 and hz != 240:
		push_error("Depletion fixture requires 120 or 240 Hz")
		quit(2)
		return
	var config := room._sandbox_config.duplicate() as SandboxConfig
	# One softening length gives a quarter of the configured maximum force.
	config.max_force_n = 4.0 * FORCE_N
	config.burn_drain = BURN_RATE

	room._sandbox_config = config
	room._group_trial.sandbox_config = config
	room.gravity = 0.0
	var partial_ok := await _check_case(room, "five_ms", hz, 0.005)
	var exact_ok := await _check_case(room, "exactly_one_tick", hz, 1.0 / hz)
	room.queue_free()
	await process_frame
	quit(0 if partial_ok and exact_ok else 1)


func _check_case(room, label: String, hz: int, fuel_time_s: float) -> bool:
	await physics_frame
	room._begin()
	room._run_limit = INF
	var trial = room._group_trial
	var player: RigidBody3D = room.player
	var target: RigidBody3D = trial.bodies[0]
	for body: RigidBody3D in [player, target]:
		body.gravity_scale = 0.0
		body.collision_layer = 0
		body.collision_mask = 0
	for i in range(1, trial.bodies.size()):
		trial.bodies[i].freeze = true
		trial.bodies[i].position.y = 2.0 * room._sandbox_config.max_range_m
	var dt := 1.0 / hz
	room._sandbox_reserves.steel = fuel_time_s * BURN_RATE
	var authorized_total_s := 0.0
	var authored_total_ns := 0.0
	var samples: Array[Dictionary] = []
	var ok := true
	for step in range(roundi(WINDOW_S * hz)):
		await physics_frame
		# Prescribe the same geometry at each sample so the request stays at 100 N.
		player.global_position = Vector3.UP * 5.0
		var chest := player.global_position + Vector3.UP * 0.45
		var application := chest + Vector3.RIGHT * float(room._sandbox_config.softening_m)
		target.global_basis = Basis.IDENTITY
		target.global_position = application - trial.application_offset(0)
		room.camera.look_at_from_position(chest - Vector3.RIGHT * 2.0, chest)
		var before: float = room._sandbox_reserves.steel
		room._authorize_sandbox_burn(dt, 1)
		var after: float = room._sandbox_reserves.steel
		var authorized_s: float = trial.sandbox_burn_fractions.x * dt
		room._tick_group(dt)
		var entries: Array = trial.reading.energy_impulse_ledger.allomantic_impulses_ns
		var authored := Vector3.ZERO
		if not entries.is_empty():
			authored = entries[0].target_ns
		var remaining_s := maxf(0.0, fuel_time_s - step * dt)
		var expected_s := minf(dt, remaining_s)
		ok = absf(before - remaining_s * BURN_RATE) <= RESERVE_TOL \
			and absf(after - (remaining_s - expected_s) * BURN_RATE) <= RESERVE_TOL \
			and absf(authorized_s - expected_s) <= TIME_TOL_S \
			and entries.size() == int(expected_s > 0.0) \
			and authored.distance_to(Vector3.RIGHT * (FORCE_N * expected_s)) <= IMPULSE_TOL_NS \
			and (entries.is_empty() or entries[0].target == target.name) and ok
		authorized_total_s += authorized_s
		authored_total_ns += authored.x
		samples.append({"start_s": step * dt, "steel_before_units": before, "steel_after_units": after,
			"authorized_burn_s": authorized_s, "authored_target_x_ns": authored.x})
	print("SANDBOX_DEPLETION ", JSON.stringify({"pass": ok, "case": label, "hz": hz,
		"window_s": WINDOW_S, "request_n": FORCE_N, "reference_burn_s": fuel_time_s,
		"reference_impulse_ns": FORCE_N * fuel_time_s, "authorized_burn_s": authorized_total_s,
		"authored_target_x_ns": authored_total_ns, "samples": samples,
		"phase": "world +X impulse command, before Jolt integration"}))
	return ok
