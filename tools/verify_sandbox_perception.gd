extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _tap(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	event = InputEventKey.new()
	event.physical_keycode = code
	Input.parse_input_event(event)

func _ticks(count: int) -> void:
	for i in range(count):
		await physics_frame

func _capture(path: String) -> bool:
	if path.is_empty():
		return true
	await RenderingServer.frame_post_draw
	return _require(root.get_texture().get_image().save_png(path) == OK,
			"Could not save the rendered sandbox frame: " + path)

func _require(ok: bool, text: String) -> bool:
	if not ok:
		push_error(text)
		quit(1)
	return ok

func _run() -> void:
	change_scene_to_file("res://levels/fixed_anchor.tscn")
	await scene_changed
	await process_frame
	var room = current_scene
	var help: AcceptDialog = room._sandbox_help
	# The initial modal consumes gameplay input until the last tutorial page.
	while help.visible and not room._tutorial_complete:
		var page: int = room._tutorial_page
		var next := InputEventJoypadButton.new()
		next.button_index = JOY_BUTTON_A
		next.pressed = true
		room._input(next)
		if not _require(room._tutorial_page == page + 1, "Controller A must advance the tutorial"):
			return
	await _ticks(10)
	var focus_deadline := Time.get_ticks_msec() + 1500
	while not root.has_focus() and Time.get_ticks_msec() < focus_deadline:
		await process_frame
	if not _require(root.has_focus() and room._tutorial_complete and not help.visible,
			"Expected a focused arena after finishing the tutorial"):
		return

	# Give the normal targeting and HUD paths a moving, unobstructed coin.
	var bodies: Array[RigidBody3D] = room._group_trial.bodies
	var body := bodies[0]
	var camera: Camera3D = room.camera
	for index in range(1, bodies.size()):
		bodies[index].global_position += Vector3.UP * (2.0 * room._sandbox_config.max_range_m)
	body.gravity_scale = 0.0
	body.collision_layer = 0
	body.collision_mask = 0
	body.global_position = room.player.global_position + Vector3.UP * 0.45 - camera.global_basis.z * 2.0
	body.reset_physics_interpolation()
	body.linear_velocity = camera.global_basis.x * 2.0
	await _ticks(4)
	var hud = room._sandbox_hud
	if not _require(room._sandbox_push_target == 0 and hud._focus_marker.is_visible_in_tree(),
			"Expected a visible lock on the moving coin; selected=%d projected=%s speed=%.2f" % [
				room._sandbox_push_target, camera.unproject_position(body.global_position), body.linear_velocity.length()]):
		return
	if not _require(not hud._forecast[0].visible and not hud._forecast[1].visible
			and is_equal_approx(Engine.time_scale, 1.0), "Atium must be opt-in"):
		return
	var wall_start := Time.get_ticks_msec()
	_tap(KEY_G)
	await _ticks(4)
	if not _require(is_equal_approx(Engine.time_scale, 0.45),
			"G must slow the sandbox; scale=%f, focus=%s" % [Engine.time_scale, root.has_focus()]):
		return
	if not _require(room._sandbox_push_target == 0 and hud._forecast[0].is_visible_in_tree()
			and hud._forecast[1].is_visible_in_tree(), "Expected both on-screen forecasts for the locked coin"):
		return
	var sim_start: float = room._sandbox_time_s
	await _ticks(4)
	if not _require(absf(room._sandbox_time_s - sim_start - 4.0 * 0.45 / Engine.physics_ticks_per_second) < 0.001,
			"Sandbox clock must accumulate shortened physics steps"):
		return
	var screenshot := OS.get_environment("MISTBORN_PERCEPTION_SCREENSHOT")
	if not await _capture(screenshot):
		return
	while room._atium_until_ms != 0 and Time.get_ticks_msec() < wall_start + 2000:
		await physics_frame
	await _ticks(3)
	if not _require(root.has_focus() and is_equal_approx(Engine.time_scale, 1.0)
			and not hud._forecast[0].visible and not hud._forecast[1].visible,
			"Atium must expire and restore time and hide both forecasts"):
		return
	if not screenshot.is_empty() and not await _capture(screenshot.get_basename() + "-expired.png"):
		return
	_tap(KEY_G)
	await _ticks(3)
	if not _require(is_equal_approx(Engine.time_scale, 1.0), "Cooldown must reject immediate reactivation"):
		return
	print("Perception: target marker, preview, scaled sim clock, expiry and cooldown PASS")
	quit()
