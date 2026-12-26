extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)

func _pad(scene: Node, button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	scene._input(event)

func _ticks(count: int) -> void:
	for i in range(count):
		await physics_frame

func _run() -> void:
	change_scene_to_file("res://levels/fixed_anchor.tscn")
	await scene_changed
	await process_frame
	var scene = current_scene
	if not scene._sandbox_help.visible or scene._tutorial_complete or scene.get_node("Hud/Panel").visible:
		_fail("Startup must show the tutorial without the legacy HUD")
		return
	for page in range(5):
		if scene._tutorial_page != page:
			_fail("Tutorial must advance one page per press")
			return
		_pad(scene, JOY_BUTTON_A)
	if not scene._tutorial_complete or scene._sandbox_help.visible:
		_fail("Final tutorial page must return to the arena")
		return
	_tap(KEY_F2)
	await process_frame
	if not scene._sandbox_feedback.visible:
		_fail("F2 must open playtest feedback")
		return
	scene._feedback_message.text = "   "
	scene._feedback_message.text_submitted.emit("   ")
	if scene._feedback_status.text != "Type a report before sending.":
		_fail("Blank feedback should be rejected")
		return
	if OS.has_environment("MISTBORN_TEST_FEEDBACK"):
		scene._feedback_message.text = "Regression: metal moved the crate."
		scene._feedback_message.text_submitted.emit(scene._feedback_message.text)
		if not scene._feedback_message.text.is_empty():
			_fail("A successful report must clear the input")
			return
	scene._sandbox_feedback.hide()
	await _ticks(100)
	if not root.has_focus() or not scene._sandbox_grounded or scene._sandbox_avatar.get_child_count() == 0:
		_fail("Expected a focused graphical scene and a grounded humanoid")
		return
	var start: Vector3 = scene.player.global_position
	_key(KEY_W, true)
	_key(KEY_SHIFT, true)
	await _ticks(40)
	_key(KEY_SHIFT, false)
	_key(KEY_W, false)
	if scene.player.global_position.distance_to(start) < 0.1 or scene._sandbox_vitals.stamina >= 98.0:
		_fail("Grounded sprint must move the body and spend stamina")
		return
	var stamina: float = scene._sandbox_vitals.stamina
	_tap(KEY_E)
	await _ticks(6)
	if scene.player.linear_velocity.y < 2.0 or scene._sandbox_vitals.stamina > stamina - 9.0:
		_fail("Jump must launch the body and spend stamina")
		return
	_pad(scene, JOY_BUTTON_X)
	await _ticks(12)
	if scene._sandbox_effective_burn != 1:
		_fail("Controller X did not start Push")
		return
	_pad(scene, JOY_BUTTON_Y)
	await _ticks(12)
	if scene._sandbox_effective_burn != 3 or scene._sandbox_reserves.steel >= 100.0 \
			or scene._sandbox_reserves.iron >= 100.0:
		_fail("Independent controller toggles must enable both burns and spend both reserves")
		return
	_pad(scene, JOY_BUTTON_START)
	await process_frame
	if not scene._sandbox_help.visible or scene._sandbox_burn != 0:
		_fail("Controller Start must display help and turn burn off")
		return
	scene._sandbox_help.hide()
	await _ticks(12)
	scene.player.global_position.y = -13.0
	await _ticks(12)
	if scene._sandbox_vitals.hp != 0.0 or not scene.player.freeze:
		_fail("Falling out must down and freeze the character")
		return
	_pad(scene, JOY_BUTTON_B)
	await _ticks(18)
	if scene._sandbox_vitals.hp != 100.0 or scene._sandbox_vitals.stamina != 100.0 or scene.player.freeze:
		_fail("Controller B must respawn the character with full vitals")
		return
	for step in range(3):
		var marker: Vector3 = scene._route_marker.position
		scene.player.global_position = Vector3(marker.x, 1.0, marker.z)
		scene._sandbox_grounded = step != 1
		if step == 1:
			scene._sandbox_grounded = true
			scene._tick_sandbox_route()
			if scene._route_step != 1:
				_fail("Walking through the jump gate must not count")
				return
			scene._sandbox_grounded = false
		scene._tick_sandbox_route()
		if scene._route_step != step + 1:
			_fail("Course did not advance to the next objective")
			return
	scene.player.global_position = Vector3.UP
	var crate: RigidBody3D = scene._sandbox_props[0]
	var metal: RigidBody3D = scene._group_trial.bodies[scene._group_trial._count_coins + 1]
	crate.global_position = Vector3(-5.5, 0.35, -2.5)
	metal.global_position = Vector3(-6.6, 0.35, -2.5)
	await _ticks(3)
	crate.linear_velocity = Vector3.ZERO
	metal.linear_velocity = Vector3.RIGHT * 12.0
	await _ticks(18)
	if crate in scene._group_trial.bodies or crate.global_position.x <= -5.45:
		_fail("Moving metal must move a nonmetal crate through contact without making it an Allomantic target")
		return
	if scene._route_step != 4 or scene._route_marker.visible:
		_fail("A metal hit must finish the course")
		return
	print("Character: sprint, jump, controller burns/help, respawn, nonmetal contact and course PASS")
	quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
