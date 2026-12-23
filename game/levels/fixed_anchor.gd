extends Node3D

const Push := preload("res://allomancy/push.gd")
const BlockTrial := preload("res://levels/block_trial.gd")
const GroupTrial := preload("res://levels/group_trial.gd")
const DURATION := 4.0
const COIN_MASS := 0.005
const REFERENCE_PEAK := 2.0
const PEAK_TOLERANCE := 0.04
const DEFAULT_LIMIT := 8.0
const MIN_LIMIT := 0.1
const MAX_LIMIT := 100.0
const MIN_FORCE_CAP := 100.0
const MAX_FORCE_CAP := 2500.0
const PLAY_MIN_LIMIT := 2.0
const PLAY_MIN_FORCE_CAP := 800.0
const PLAY_MAX_FORCE_CAP := 1800.0
const COIN_FLOOR_HEIGHT := 0.025
const COIN_AIR_HEIGHT := 0.65
const CONTACT_RECOVERY_S := 0.05
const SETTLE_S := 0.15

enum Setup { ANCHOR, AIR, FLOOR, WALL, BLOCK, TWO, PILE, STRESS }
const SETUP_NAMES := ["Fixed anchor", "Loose coin · airborne", "Loose coin · on floor",
	"Loose coin · against wall", "50 kg metal block", "Two coins", "Five-coin pile", "20 loose objects"]
const SETUP_KEYS := ["anchor", "air", "floor", "wall", "block", "two", "pile", "stress"]

@onready var player: RigidBody3D = $Player
@onready var anchor: StaticBody3D = $Coin
@onready var loose_coin: RigidBody3D = $LooseCoin
@onready var floor_body: StaticBody3D = $Floor
@onready var floor_shape: CollisionShape3D = $Floor/FloorShape
@onready var group_floor: StaticBody3D = $GroupFloor
@onready var group_floor_shape: CollisionShape3D = $GroupFloor/FloorShape
@onready var wall: StaticBody3D = $Wall
@onready var wall_shape: CollisionShape3D = $Wall/WallShape
@onready var block: RigidBody3D = $Block
@onready var block_shape: CollisionShape3D = $Block/BlockShape
@onready var camera: Camera3D = $Camera
@onready var anchor_shape: CollisionShape3D = $Coin/CoinShape
@onready var loose_shape: CollisionShape3D = $LooseCoin/CoinShape
@onready var graph = %Graph
@onready var readout: Label = %Readout
@onready var coin_readout: Label = %CoinReadout
@onready var setup_input: OptionButton = %Setup
@onready var loose_limit_label: Label = %LooseLimitLabel
@onready var result: Label = %Result
@onready var mode_label: Label = %Mode
@onready var limit_toggle: CheckButton = %Limiter
@onready var limit_input: SpinBox = %SpeedLimit
@onready var force_controls: HBoxContainer = %ForceControls
@onready var force_cap_input: SpinBox = %ForceCap
@onready var restart_button: Button = %Restart
@onready var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

var _steps := 0
var _tick := 0
var _peak := 0.0
var _low := 0.0
var _initial_force := 0.0
var _initial_applied := 0.0
var _peak_upward_speed := 0.0
var _run_limit := 0.0
var _run_cap := 0.0
var _block_trial := BlockTrial.new()
var _block_burn_ticks := 0
var _manual := false
var _manual_waiting := false
var _manual_released := false
var _manual_input := 0
var _manual_joypad := -1
var _block_missed_floor := false
var _block_burnout: Dictionary
var _block_peak_speeds := Vector2.ZERO
var _group_trial := GroupTrial.new()
var _group_cycle := 0
var _group_cycles := 1
var _contact := false
var _done := false
var _restart := false
var _benchmark := false
var _csv_path := ""
var _csv: FileAccess
var _setup := Setup.ANCHOR
var _settle_ticks := 0
var _first_support_time := -1.0
var _axis := Vector3.UP
var _support_body: StaticBody3D
var _support_plane := 0.0
var _coin_clearance := COIN_FLOOR_HEIGHT
var _initial_coin_position := 0.0
var _floor_reference := 0.0
var _floor_full_force := false
var _wall_impulse := 0.0
var _wall_settled_speed := 0.0
var _wall_impact_force := 0.0
var _wall_recovered_force := 0.0
var _coin_low := INF
var _peak_coin_speed := 0.0
var _peak_air_relative_speed := 0.0
var _initial_player_velocity := 0.0
var _initial_coin_velocity := 0.0
var _first_step_pair_residual := 0.0
var _recovery_force := Vector3.ZERO
var _last_force := Vector3.ZERO


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_benchmark = "--benchmark" in args
	limit_input.min_value = MIN_LIMIT if _benchmark else PLAY_MIN_LIMIT
	limit_input.max_value = MAX_LIMIT if _benchmark else DEFAULT_LIMIT
	limit_input.step = 0.1
	limit_input.value = DEFAULT_LIMIT
	force_cap_input.min_value = MIN_FORCE_CAP if _benchmark else PLAY_MIN_FORCE_CAP
	force_cap_input.max_value = MAX_FORCE_CAP if _benchmark else PLAY_MAX_FORCE_CAP
	force_cap_input.value = Push.DEFAULT_FORCE_CAP
	for name_text in SETUP_NAMES:
		setup_input.add_item(name_text)
	for arg in args:
		if arg == "--benchmark":
			continue
		elif arg.begins_with("--hz="):
			var value := arg.trim_prefix("--hz=")
			if not value.is_valid_int() or int(value) < 1 or int(value) > 1000:
				_fail("Expected --hz=1..1000")
				return
			Engine.physics_ticks_per_second = int(value)
		elif arg.begins_with("--speed-limit="):
			var value := arg.trim_prefix("--speed-limit=")
			if not value.is_valid_float() or not is_finite(float(value)) \
					or float(value) < MIN_LIMIT or float(value) > MAX_LIMIT:
				_fail("Expected --speed-limit=0.1..100 m/s")
				return
			limit_input.min_value = minf(limit_input.min_value, float(value))
			limit_input.max_value = maxf(limit_input.max_value, float(value))
			limit_input.value = float(value)
			limit_toggle.button_pressed = true
		elif arg.begins_with("--force-cap="):
			var value := arg.trim_prefix("--force-cap=")
			if not value.is_valid_float() or not is_finite(float(value)) \
					or float(value) < MIN_FORCE_CAP or float(value) > MAX_FORCE_CAP:
				_fail("Expected --force-cap=100..2500 N")
				return
			force_cap_input.min_value = minf(force_cap_input.min_value, float(value))
			force_cap_input.max_value = maxf(force_cap_input.max_value, float(value))
			force_cap_input.value = float(value)
			limit_toggle.button_pressed = true
		elif arg.begins_with("--setup="):
			var selection := SETUP_KEYS.find(arg.trim_prefix("--setup="))
			if selection < 0:
				_fail("Expected --setup=" + ", ".join(SETUP_KEYS))
				return
			setup_input.select(selection)
		elif arg.begins_with("--cycles="):
			var value := arg.trim_prefix("--cycles=")
			if not value.is_valid_int() or int(value) < 1 or int(value) > 150:
				_fail("Expected --cycles=1..150")
				return
			_group_cycles = int(value)
		elif arg.begins_with("--csv="):
			_csv_path = arg.trim_prefix("--csv=")
		else:
			_fail("Unknown benchmark option: " + arg)
			return
	if _group_cycles > 1 and (not _benchmark or setup_input.selected != Setup.STRESS or not _csv_path.is_empty()):
		_fail("Repeated cycles require --benchmark --setup=stress without --csv")
		return
	restart_button.pressed.connect(_request_restart)
	restart_button.tooltip_text = "Automatic replay. Manual Push: hold Space, left mouse, or A. Reset: R or B."
	Input.joy_connection_changed.connect(_joy_connection_changed)
	limit_toggle.toggled.connect(func(_enabled: bool): _update_controls())
	setup_input.item_selected.connect(func(_index: int): _update_controls())
	_begin()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and not _benchmark:
		if event.button_index == JOY_BUTTON_A:
			if event.pressed and (_done or _manual_waiting):
				_start_manual(0, event.device)
			elif not event.pressed and event.device == _manual_joypad:
				_release_manual()
			get_viewport().set_input_as_handled()
		elif event.button_index == JOY_BUTTON_B and event.pressed:
			_reset_manual()
			get_viewport().set_input_as_handled()
		return
	if not _manual or _manual_input == 0:
		return
	if (event is InputEventKey and event.physical_keycode == _manual_input and not event.pressed) \
			or (event is InputEventMouseButton and -event.button_index == _manual_input and not event.pressed):
		_release_manual()
		get_viewport().set_input_as_handled()


func _release_manual() -> void:
	_manual_input = 0
	_manual_joypad = -1
	_manual_released = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and (_manual_input != 0 or _manual_joypad >= 0):
		_release_manual()


func _joy_connection_changed(device: int, connected: bool) -> void:
	if not connected and device == _manual_joypad:
		_release_manual()


func _reset_manual() -> void:
	_manual = true
	_manual_waiting = true
	_release_manual()
	_restart = true


func _start_manual(button: int, joypad := -1) -> void:
	if setup_input.selected == Setup.BLOCK:
		if not _manual_waiting or not _done or _restart or _setup != Setup.BLOCK:
			return
		limit_input.apply()
		force_cap_input.apply()
		_run_limit = limit_input.value
		_run_cap = force_cap_input.value
		_manual_waiting = false
		_manual_released = false
		_done = false
		player.freeze = false
		_update_controls()
	else:
		_request_restart()
	_manual = true
	_manual_input = button
	_manual_joypad = joypad
	get_viewport().gui_release_focus()


func _unhandled_input(event: InputEvent) -> void:
	if _benchmark:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		_reset_manual()
	elif _done or _manual_waiting:
		var button := 0
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
			button = KEY_SPACE
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			button = -MOUSE_BUTTON_LEFT
		if button == 0:
			return
		_start_manual(button)
	else:
		return
	get_viewport().set_input_as_handled()


func _request_restart() -> void:
	_manual = false
	_manual_waiting = false
	_manual_input = 0
	_manual_joypad = -1
	if limit_input.editable:
		limit_input.apply()
	if force_cap_input.editable:
		force_cap_input.apply()
	_restart = true


func _update_controls() -> void:
	var loose_selected := setup_input.selected != Setup.ANCHOR
	var limited := loose_selected or limit_toggle.button_pressed
	setup_input.disabled = not _done
	restart_button.disabled = not _done
	limit_toggle.visible = not loose_selected
	limit_toggle.disabled = not _done
	loose_limit_label.visible = loose_selected
	limit_input.editable = _done and limited
	force_controls.visible = limited
	force_cap_input.editable = _done and limited


func _fail(message: String) -> void:
	_done = true
	set_physics_process(false)
	push_error(message)
	get_tree().quit(2)


func _begin() -> void:
	_block_missed_floor = false
	_manual_released = _manual and _manual_input == 0 and _manual_joypad < 0
	_tick = 0
	_peak = -INF
	_low = INF
	_peak_upward_speed = 0.0
	_setup = setup_input.selected as Setup
	var block_run := _setup == Setup.BLOCK
	var group_run := _setup >= Setup.TWO
	var duration := BlockTrial.DURATION + 3.0 if block_run else (GroupTrial.DURATION if group_run else DURATION)
	var has_loose := _setup in [Setup.AIR, Setup.FLOOR, Setup.WALL]
	_steps = roundi(duration * Engine.physics_ticks_per_second)
	_run_limit = limit_input.value if _setup != Setup.ANCHOR or limit_toggle.button_pressed else 0.0
	_run_cap = force_cap_input.value if _run_limit > 0.0 else 0.0
	_settle_ticks = ceili(SETTLE_S * Engine.physics_ticks_per_second) if _setup == Setup.FLOOR or block_run else 0
	_first_support_time = -1.0
	_floor_reference = 0.0
	_floor_full_force = false
	_wall_impulse = 0.0
	_wall_settled_speed = 0.0
	_wall_impact_force = 0.0
	_wall_recovered_force = 0.0
	_coin_low = INF
	_peak_coin_speed = 0.0
	_peak_air_relative_speed = 0.0
	_first_step_pair_residual = 0.0
	_recovery_force = Vector3.ZERO
	_last_force = Vector3.ZERO
	_contact = false
	_done = false
	_restart = false
	var wall_run := _setup == Setup.WALL
	_axis = Vector3.LEFT if wall_run else Vector3.UP
	_support_body = wall if wall_run else floor_body
	_support_plane = -(wall.position.x - (wall_shape.shape as BoxShape3D).size.x * 0.5) if wall_run else 0.0
	_coin_clearance = (loose_shape.shape as CylinderShape3D).radius if wall_run else COIN_FLOOR_HEIGHT
	wall.visible = wall_run
	wall_shape.disabled = not wall_run
	anchor.visible = _setup == Setup.ANCHOR
	anchor_shape.disabled = not anchor.visible
	loose_coin.visible = has_loose
	loose_shape.disabled = not has_loose
	block.visible = block_run
	block_shape.disabled = not block_run
	var wide_floor := group_run or block_run
	floor_body.visible = not wide_floor
	floor_shape.disabled = wide_floor
	group_floor.visible = wide_floor
	group_floor_shape.disabled = not wide_floor
	_group_trial.deactivate()
	for body: RigidBody3D in [player, loose_coin, block]:
		body.freeze = true
	player.axis_lock_linear_x = not (wall_run or block_run or group_run)
	player.axis_lock_linear_y = wall_run or block_run
	player.axis_lock_linear_z = not group_run
	loose_coin.axis_lock_linear_x = not wall_run
	loose_coin.axis_lock_linear_y = wall_run
	player.position = Vector3(-1.95, 1.0, 0.0) if wall_run else Vector3.UP
	if block_run:
		player.position = BlockTrial.PLAYER_START
		block.position = BlockTrial.BLOCK_START
		_block_trial.reset()
		_block_peak_speeds = Vector2.ZERO
		_block_burn_ticks = roundi(BlockTrial.DURATION * Engine.physics_ticks_per_second)
	var coin_y := COIN_AIR_HEIGHT if _setup == Setup.AIR else COIN_FLOOR_HEIGHT
	loose_coin.position = Vector3(-1.15, 1.0, 0.0) if wall_run else Vector3(0.0, coin_y, 0.0)
	player.freeze = _settle_ticks > 0
	loose_coin.freeze = not has_loose
	block.freeze = not block_run
	for body: RigidBody3D in [player, loose_coin, block]:
		body.linear_velocity = Vector3.ZERO
		body.reset_physics_interpolation()
	if group_run:
		var count := GroupTrial.TWO_START.size() if _setup == Setup.TWO else GroupTrial.PILE_START.size()
		_group_trial.activate(self, loose_coin, block, 16 if _setup == Setup.STRESS else count, _setup == Setup.STRESS)
		_group_cycle = 0
		_group_trial.reset_cycle(player, _group_cycle)
	camera.position = Vector3(3.2, 3.3, 8.5) if block_run or group_run else Vector3(4.0, 3.1, 7.2)
	camera.size = 11.0 if block_run else (7.0 if group_run else 5.7)
	camera.look_at(Vector3(0.8, 0.7, 0.0) if block_run else Vector3(1.45, 1.0, 0.0), Vector3.UP)
	camera.reset_physics_interpolation()
	graph.reset_trace(_steps, duration, REFERENCE_PEAK if _setup == Setup.ANCHOR else NAN)
	coin_readout.visible = has_loose or block_run or group_run
	coin_readout.text = "Targets —" if group_run else ("Block travel —" if block_run else "Coin height —   Speed —")
	var mode := "uncapped Push" if _run_limit == 0.0 else "Push limit %.1f m/s" % _run_limit
	mode_label.text = "%s · %d Hz · %s" % [SETUP_NAMES[_setup], Engine.physics_ticks_per_second, mode]
	result.text = "Settling target…" if _settle_ticks > 0 else \
		("Reference apex: 2.00 m" if _run_limit == 0.0 else "Limit applies to Push, not gravity.")
	if _manual_waiting and block_run:
		result.text = "Settling block…"
	elif _manual_waiting:
		_complete_run()
		player.freeze = true
		block.freeze = true
		for target in _group_trial.bodies:
			target.freeze = true
		result.text = "Hold A, Space or left mouse · Reset: B or R"
	elif _manual:
		result.text = "Release to coast · R resets"
	elif group_run:
		result.text = "All targets Push together for 0.75 s."
	_update_controls()
	if not _manual_waiting and not _csv_path.is_empty():
		if _csv != null:
			_csv.close()
		_csv = FileAccess.open(_csv_path, FileAccess.WRITE)
		if _csv == null:
			_fail("Cannot open CSV: " + _csv_path)
			return
		if group_run:
			var columns := PackedStringArray(["time_s", "player_y_m", "targets_landed"])
			for i in range(_group_trial.bodies.size()):
				columns.append("target_%d_y_m" % (i + 1))
			_csv.store_csv_line(columns)
		elif block_run:
			_csv.store_csv_line(PackedStringArray(["time_s", "player_travel_m", "player_recoil_m_s",
				"block_travel_m", "block_speed_m_s", "block_height_m", "raw_force_n", "applied_force_n", "block_on_floor",
				"player_height_m", "player_vertical_speed_m_s"]))
		elif wall_run:
			_csv.store_csv_line(PackedStringArray(["time_s", "player_wall_distance_m", "recoil_speed_m_s",
				"recoil_force_n", "coin_wall_distance_m", "coin_speed_away_from_wall_m_s", "coin_on_wall"]))
		else:
			_csv.store_csv_line(PackedStringArray(["time_s", "height_m", "vertical_speed_m_s", "force_on_player_y_n",
				"coin_height_m", "coin_vertical_speed_m_s", "coin_on_floor"]))


func _distance_from_support(position: Vector3) -> float:
	return position.dot(_axis) - _support_plane


func _coin_touches_support() -> bool:
	return _distance_from_support(loose_coin.position) <= _coin_clearance + 0.02 \
		and loose_coin.get_contact_count() > 0 and _support_body in loose_coin.get_colliding_bodies()


func _bounded_push(raw: Vector3, coin_velocity: Vector3, on_support: bool, time: float, dt: float) -> Vector3:
	if _run_limit == 0.0 or raw.is_zero_approx():
		return raw
	var direction := raw.normalized()
	var along := (player.linear_velocity - coin_velocity).dot(direction)
	var magnitude := raw.length()
	var faded := minf(magnitude, _run_cap) * Push.fade(along, _run_limit)
	var supported := on_support and direction.dot(_axis) > 0.0 and coin_velocity.dot(_axis) < 0.01
	if supported and _first_support_time > 0.0 and _recovery_force.dot(direction) >= 0.0:
		var progress := clampf((time - _first_support_time) / CONTACT_RECOVERY_S, 0.0, 1.0)
		faded = lerpf(minf(faded, _recovery_force.length()), faded, smoothstep(0.0, 1.0, progress))
	# Only a real contact in the direction of the coin's force carries its load.
	# Still apply the opposite force to the rigid coin; never pin it for a Push.
	var coin_mobile := _setup != Setup.ANCHOR and not supported
	var inverse_sum := 1.0 / player.mass + (1.0 / loose_coin.mass if coin_mobile else 0.0)
	var gravity_drift := 0.0 if coin_mobile else -direction.y * gravity * dt
	var applied := minf(faded, Push.force_budget(along, _run_limit, gravity_drift, inverse_sum, dt))
	return raw if applied == magnitude else direction * applied


func _physics_process(dt: float) -> void:
	if _restart:
		_begin()
	if _done:
		return
	if _settle_ticks > 0:
		_settle_ticks -= 1
		if _settle_ticks > 0:
			return
		if _manual_waiting and _setup == Setup.BLOCK:
			_complete_run()
			result.text = "Ready · Hold A, Space or left mouse"
			return
		player.freeze = false
		result.text = "Release to coast · R resets" if _manual else "Limit applies to Push, not gravity."
	if _setup == Setup.BLOCK:
		_tick_block(dt)
		return
	if _setup >= Setup.TWO:
		_tick_group(dt)
		return
	var has_loose := _setup != Setup.ANCHOR
	var on_support := has_loose and _coin_touches_support()
	var y := _distance_from_support(player.position)
	var velocity := player.linear_velocity.dot(_axis)
	var time := float(_tick) / Engine.physics_ticks_per_second
	var target_position := loose_coin.position if has_loose else anchor.position
	var coin_distance := _distance_from_support(target_position)
	var coin_velocity := loose_coin.linear_velocity if has_loose else Vector3.ZERO
	var coin_speed := coin_velocity.dot(_axis)
	if on_support and _first_support_time < 0.0:
		_first_support_time = time
		_recovery_force = _last_force if _tick > 0 else Vector3.ZERO
	if has_loose:
		_coin_low = minf(_coin_low, coin_distance)
		_peak_coin_speed = maxf(_peak_coin_speed, coin_velocity.length())
		if _first_support_time < 0.0:
			_peak_air_relative_speed = maxf(_peak_air_relative_speed, velocity - coin_speed)
		if _tick == 1 and _setup != Setup.FLOOR and not on_support:
			var gravity_step := _axis.y * gravity * dt
			_first_step_pair_residual = player.mass * (velocity - _initial_player_velocity + gravity_step) \
				+ loose_coin.mass * (coin_speed - _initial_coin_velocity + gravity_step)
		if _setup == Setup.WALL and _first_support_time >= 0.0 \
				and time >= _first_support_time + CONTACT_RECOVERY_S:
			_wall_settled_speed = maxf(_wall_settled_speed, absf(coin_speed))
	_peak = maxf(_peak, y)
	_low = minf(_low, y)
	_peak_upward_speed = maxf(_peak_upward_speed, velocity)
	_contact = _contact or player.get_contact_count() != 0
	var d := target_position - player.position
	var raw := Push.on_player(d, COIN_MASS)
	var applied := Vector3.ZERO if _manual_released else _bounded_push(raw, coin_velocity, on_support, time, dt)
	var axial_force := applied.dot(_axis)
	if _tick == 0:
		_initial_force = raw.dot(_axis)
		_initial_applied = axial_force
		_initial_player_velocity = velocity
		_initial_coin_velocity = coin_speed
		_initial_coin_position = coin_distance
		if _setup == Setup.FLOOR:
			_set_floor_reference(coin_distance, d.length())
	if _setup == Setup.WALL and _first_support_time >= 0.0:
		var after_hit := time - _first_support_time
		if after_hit == 0.0:
			_wall_impact_force = axial_force
		elif after_hit <= CONTACT_RECOVERY_S + dt:
			_wall_recovered_force = maxf(_wall_recovered_force, axial_force)
	if not _benchmark:
		graph.append_height(y, coin_distance if has_loose else NAN)
		var wall_run := _setup == Setup.WALL
		readout.text = "%s %.3f m   Peak %.3f m" % ["Wall distance" if wall_run else "Player", y, _peak]
		if has_loose:
			var status := "On wall" if wall_run else "On floor"
			coin_readout.text = "Coin %.3f m · %.2f m/s peak · %s" % [
				coin_distance, _peak_coin_speed, status if on_support else "In air"]
	if _csv != null:
		_csv.store_csv_line(PackedStringArray([str(time), str(y), str(velocity),
			str(axial_force) if _tick < _steps else "", str(coin_distance), str(coin_speed), str(on_support)]))
	if _tick == _steps:
		_finish(velocity)
		return
	player.apply_central_force(applied)
	if has_loose:
		loose_coin.apply_central_force(-applied)
	if _setup == Setup.WALL:
		_wall_impulse += axial_force * dt
	_last_force = applied
	_tick += 1


func _tick_group(dt: float) -> void:
	var hz := Engine.physics_ticks_per_second
	var time := float(_tick) / hz
	_group_trial.tick(player, group_floor, _tick, time, gravity, _run_limit, _run_cap, dt,
		not _manual_released if _manual else time < GroupTrial.BURN_S)
	var count := _group_trial.bodies.size()
	if not _benchmark:
		graph.append_height(player.position.y, _group_trial.highest)
		readout.text = "You %.2f m · Highest target %.2f m" % [player.position.y, _group_trial.highest]
		coin_readout.text = "%d/%d targets hit · %.2f m/s peak" % [_group_trial.landed, count, _group_trial.peak_speed]
	if _csv != null:
		var row := PackedStringArray([str(time), str(player.position.y), str(_group_trial.landed)])
		for target in _group_trial.bodies:
			row.append(str(target.position.y))
		_csv.store_csv_line(row)
	if _tick < _steps:
		_tick += 1
		return
	_group_trial.finish_cycle()
	_group_cycle += 1
	if _group_cycle < _group_cycles:
		_group_trial.reset_cycle(player, _group_cycle)
		_tick = 0
		return
	var data := _group_trial.report(_run_limit)
	for target in _group_trial.bodies:
		target.freeze = true
	_complete_run()
	result.text = "%s · %d/%d targets landed" % ["PASS" if data["pass"] else "CHECK", data["min_landed"], count]
	if _benchmark:
		data.merge({"setup": SETUP_KEYS[_setup], "hz": hz, "cycles": _group_cycle,
			"steps": _steps * _group_cycle, "simulated_s": GroupTrial.DURATION * _group_cycle})
		print("COIN_GROUP " + JSON.stringify(data))
		get_tree().quit(0 if data["pass"] else 1)


func _tick_block(dt: float) -> void:
	if _manual:
		var local_position := group_floor_shape.to_local(player.global_position)
		var half_size := (group_floor_shape.shape as BoxShape3D).size * 0.5
		if absf(local_position.x) > half_size.x or absf(local_position.z) > half_size.z:
			_block_missed_floor = true
			_release_manual()
			player.freeze = true
			block.freeze = true
			_complete_run()
			result.text = "Missed floor · Reset: B or R"
			return
	if _manual and player.axis_lock_linear_y:
		_block_burn_ticks = _tick if _manual_released else _tick + 1
		_steps = _block_burn_ticks + 3 * Engine.physics_ticks_per_second
	var running := _tick < _steps
	var burning := _tick < _block_burn_ticks
	_block_peak_speeds = _block_peak_speeds.max(Vector2(player.linear_velocity.length(), block.linear_velocity.length()))
	_block_trial.tick(player, block, group_floor, gravity, _run_limit, _run_cap, dt, burning)
	if _tick == _block_burn_ticks:
		_block_burnout = _block_trial.results(player, block, _run_cap)
		player.axis_lock_linear_y = false
		result.text = "Push off · Coasting" if not _manual else \
			"Coasting · Held %.2f s" % (_block_burn_ticks * dt)
	elif _manual and burning:
		result.text = "Pushing · Held %.2f s" % ((_tick + 1) * dt)
	if not _benchmark:
		graph.append_height(_block_trial.player_distance, _block_trial.block_distance)
		readout.text = "You %.2f m away · %.2f m/s" % [_block_trial.player_distance, -player.linear_velocity.x]
		coin_readout.text = "Block %.2f m · %.2f m/s · %s" % [
			_block_trial.block_distance, block.linear_velocity.x, "On floor" if _block_trial.on_floor else "Free"]
	if _csv != null:
		_csv.store_csv_line(PackedStringArray([str(float(_tick) / Engine.physics_ticks_per_second),
			str(_block_trial.player_distance), str(-player.linear_velocity.x), str(_block_trial.block_distance),
			str(block.linear_velocity.x), str(block.position.y), str(_block_trial.raw_force),
			str(_block_trial.applied_force), str(_block_trial.on_floor),
			str(player.position.y), str(player.linear_velocity.y)]))
	if running:
		_tick += 1
		return
	var data := _block_burnout
	var settled := player.linear_velocity.length() < 0.02 and block.linear_velocity.length() < 0.02 \
		and player.get_contact_count() > 0 and _block_trial.on_floor
	data.merge({"settled": settled, "final_player_travel_m": _block_trial.player_distance,
		"final_block_travel_m": _block_trial.block_distance, "peak_player_speed_m_s": _block_peak_speeds.x,
		"peak_block_speed_m_s": _block_peak_speeds.y})
	_complete_run()
	result.text = "%s · You %.2f m · Block %.2f m" % [
		"At rest" if settled else "Still coasting", _block_trial.player_distance, _block_trial.block_distance]
	if _manual:
		result.text += " · Held %.2f s · Reset: B or R" % (_block_burn_ticks * dt)
	if _benchmark:
		data.merge({"hz": Engine.physics_ticks_per_second, "steps": _tick, "speed_limit_m_s": _run_limit})
		print("HEAVY_BLOCK " + JSON.stringify(data))
		get_tree().quit(0 if data["pass"] else 1)


func _set_floor_reference(coin_height: float, separation: float) -> void:
	var strength_per_mass := Push.K * COIN_MASS / player.mass
	var delta := Push.DELTA
	_floor_reference = coin_height + strength_per_mass / (gravity * (separation + delta)) - delta
	var equilibrium := sqrt(strength_per_mass / gravity) - delta
	var peak_speed_sq := 2.0 * (gravity * (separation - equilibrium)
		+ strength_per_mass * (1.0 / (separation + delta) - 1.0 / (equilibrium + delta)))
	_floor_full_force = sqrt(maxf(0.0, peak_speed_sq)) <= Push.FADE_START * _run_limit and _run_cap >= _initial_force


func _complete_run() -> void:
	_done = true
	if _setup != Setup.BLOCK:
		player.freeze = true
		loose_coin.freeze = true
		block.freeze = true
	if _csv != null:
		_csv.close()
		_csv = null
	_update_controls()
	if not _benchmark:
		get_viewport().gui_release_focus()


func _finish(recoil_speed: float) -> void:
	_complete_run()
	if _setup == Setup.WALL:
		_finish_wall(recoil_speed)
		return
	if _setup != Setup.ANCHOR:
		_finish_loose()
		return
	var passes := not _contact and absf(_initial_force - 1030.05) < 0.01
	if _run_limit == 0.0:
		passes = passes and absf(_peak - REFERENCE_PEAK) <= PEAK_TOLERANCE
	else:
		passes = passes and _peak > 1.0 and _peak_upward_speed <= _run_limit + 0.0001
	var status := "PASS" if passes else "FAIL"
	result.text = "%s · %.4f m apex · %s" % [status, _peak, "no contact" if not _contact else "contact"]
	if _run_limit > 0.0:
		result.text = "%s · %.3f m apex · %.3f m/s up" % [status, _peak, _peak_upward_speed]
	if _benchmark:
		print("FIXED_ANCHOR " + JSON.stringify({
			"hz": Engine.physics_ticks_per_second, "steps": _tick, "peak_m": _peak, "minimum_m": _low,
			"initial_force_n": _initial_force, "initial_applied_n": _initial_applied,
			"contact": _contact, "pass": passes, "speed_limit_m_s": _run_limit,
			"peak_upward_m_s": _peak_upward_speed,
			"physics_engine": ProjectSettings.get_setting("physics/3d/physics_engine"),
			"linear_damp": player.linear_damp, "linear_damp_mode": player.linear_damp_mode,
		}))
		get_tree().quit(0 if passes else 1)


func _finish_loose() -> void:
	var passes := _first_support_time >= 0.0 and _coin_low >= COIN_FLOOR_HEIGHT - 0.02 and not _contact
	if _setup == Setup.AIR:
		passes = passes and _first_support_time > 0.0 and _initial_applied > 0.0 \
			and _peak_air_relative_speed > 0.0 and _peak_air_relative_speed <= _run_limit + 0.01 \
			and absf(_first_step_pair_residual) < 0.002
	else:
		passes = passes and _first_support_time == 0.0 and _initial_applied > 0.0 and _peak > 1.001 \
			and absf(_initial_coin_position - COIN_FLOOR_HEIGHT) < 0.001
		if _floor_full_force:
			passes = passes and absf(_peak - _floor_reference) < 0.002
	if _setup == Setup.FLOOR:
		result.text = "%s · %.3f m apex · %.3f m reference" % ["PASS" if passes else "CHECK", _peak, _floor_reference]
	else:
		result.text = "%s · %s · %.3f m player apex" % ["PASS" if passes else "CHECK",
			("floor contact at %.3f s" % _first_support_time) if _first_support_time >= 0.0 else "no floor contact", _peak]
	if _benchmark:
		print("LOOSE_COIN " + JSON.stringify({
			"setup": SETUP_KEYS[_setup], "hz": Engine.physics_ticks_per_second, "steps": _tick,
			"peak_m": _peak, "first_floor_s": _first_support_time, "minimum_coin_m": _coin_low,
			"initial_coin_m": _initial_coin_position, "floor_reference_m": _floor_reference,
			"peak_coin_m_s": _peak_coin_speed, "peak_air_relative_m_s": _peak_air_relative_speed,
			"initial_applied_n": _initial_applied, "first_step_pair_residual_ns": _first_step_pair_residual,
			"speed_limit_m_s": _run_limit, "player_contact": _contact, "pass": passes,
		}))
		get_tree().quit(0 if passes else 1)


func _finish_wall(recoil_speed: float) -> void:
	var momentum_error := player.mass * recoil_speed - _wall_impulse
	var pinned := _coin_touches_support()
	var passes := pinned and _first_support_time > 0.0 and _coin_low >= _coin_clearance - 0.02 \
		and _peak_air_relative_speed <= _run_limit + 0.02 and _wall_settled_speed < 0.02 \
		and _wall_recovered_force > _wall_impact_force + 10.0 and recoil_speed > 0.0 \
		and absf(momentum_error) < 0.002 and not _contact
	result.text = "%s · %s · recoil %.2f m/s" % ["PASS" if passes else "CHECK",
		("wall contact at %.3f s" % _first_support_time) if _first_support_time >= 0.0 else "no wall contact", recoil_speed]
	if _benchmark:
		print("WALL_COIN " + JSON.stringify({
			"hz": Engine.physics_ticks_per_second, "steps": _tick, "speed_limit_m_s": _run_limit,
			"first_wall_s": _first_support_time, "minimum_wall_distance_m": _coin_low, "pinned": pinned,
			"peak_coin_m_s": _peak_coin_speed, "peak_free_relative_m_s": _peak_air_relative_speed,
			"impact_push_n": _wall_impact_force, "recovered_push_n": _wall_recovered_force,
			"max_settled_coin_m_s": _wall_settled_speed, "recoil_m_s": recoil_speed,
			"pair_impulse_ns": _wall_impulse, "player_momentum_residual_ns": momentum_error,
			"first_step_pair_residual_ns": _first_step_pair_residual, "pass": passes,
		}))
		get_tree().quit(0 if passes else 1)
