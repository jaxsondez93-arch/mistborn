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

const OPEN_FLOOR_WIDTH := 22.0
const CONTAINED_FLOOR_WIDTH := 40.0

enum Setup { ANCHOR, AIR, FLOOR, WALL, BLOCK, TWO, PILE, STRESS, STRESS_CONTAINED }
const SETUP_NAMES := ["Fixed anchor", "Loose coin · airborne", "Loose coin · on floor",
	"Loose coin · against wall", "50 kg metal block", "Two coins", "Five-coin pile", "20 loose objects",
	"20 loose objects · contained"]
const SETUP_KEYS := ["anchor", "air", "floor", "wall", "block", "two", "pile", "stress", "stress-contained"]

@onready var player: RigidBody3D = $Player
@onready var anchor: StaticBody3D = $Coin
@onready var loose_coin: RigidBody3D = $LooseCoin
@onready var floor_body: StaticBody3D = $Floor
@onready var floor_shape: CollisionShape3D = $Floor/FloorShape
@onready var group_floor: StaticBody3D = $GroupFloor
@onready var group_floor_shape: CollisionShape3D = $GroupFloor/FloorShape
@onready var group_floor_mesh: MeshInstance3D = $GroupFloor/FloorMesh
var _containment_walls: Array[StaticBody3D] = []
@onready var wall: StaticBody3D = $Wall
@onready var wall_shape: CollisionShape3D = $Wall/WallShape
@onready var block: RigidBody3D = $Block
@onready var block_shape: CollisionShape3D = $Block/BlockShape
@onready var camera: Camera3D = $Camera
const CameraSpring := preload("res://levels/camera_spring.gd")
var _camera_home: Vector3
var _camera_aim: Vector3
var _camera_subject_home: Vector3
var _camera_target: Vector3
var _camera_velocity := Vector3.ZERO
var _camera_rate := Vector3.ZERO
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
var _stress_diagnostic := false
var _stress_gravity_only := false
var _stress_window: Array[Dictionary] = []
var _stress_window_reported := false
var _stress_previous_j := Vector3.ZERO
var _stress_last_nonzero_j := Vector3.ZERO
var _stress_last_nonzero_time := -1.0
var _stress_allomantic_target_impulse_sum := Vector3.ZERO
var _stress_contact_impulse_sum := Vector3.ZERO
var _stress_previous_velocity := Vector3.ZERO
var _stress_previous_floor_only := false
var _stress_slide_bucket := -1
var _stress_diagnostic_target_index := 14
var _csv_path := ""
var _csv: FileAccess
var _sandbox_log: FileAccess
var _sandbox_round := 0
var _sandbox_previous_velocity: Dictionary = {}
var _sandbox_previous_sample_s := 0.0
const ROUTE_POINTS := [Vector3(-3.0, 0.0, -1.0), Vector3(-3.0, 0.0, -4.0), Vector3(0.0, 0.0, -5.0)]
var _route_step := 0
var _route_marker: Label3D
var _sandbox_previous_fps := -1
var _open_sandbox := false
var _sandbox_burn := 0
var _sandbox_effective_burn := 0
var _sandbox_drive := Vector3.ZERO
const SandboxAvatar := preload("res://levels/sandbox_avatar.gd")
const SandboxVitals := preload("res://levels/sandbox_vitals.gd")
const SandboxForce := preload("res://allomancy/sandbox_force.gd")
const SandboxReserves := preload("res://levels/sandbox_reserves.gd")
const SandboxHud := preload("res://levels/sandbox_hud.gd")
const SANDBOX_CONFIG := "res://levels/sandbox_defaults.tres"
var _sandbox_config: SandboxConfig
var _sandbox_reserves := SandboxReserves.new()
var _sandbox_hud := SandboxHud.new()
var _sandbox_flare := false
var _sandbox_push_target := -1
var _sandbox_pull_target := -1
var _sandbox_last_velocity := Vector3.ZERO
var _sandbox_contacts: Array = []
var _sandbox_props: Array[RigidBody3D] = []
var _sandbox_avatar: SandboxAvatar
var _sandbox_vitals := SandboxVitals.new()
var _sandbox_grounded := false
var _sandbox_last_down_speed := 0.0
var _sandbox_jump := false
var _sandbox_pad := -1
var _sandbox_help: AcceptDialog
var _tutorial_page := 0
var _tutorial_complete := false
var _sandbox_feedback: ConfirmationDialog
var _feedback_message: LineEdit
var _feedback_status: Label
var _sandbox_camera_yaw := 0.0
var _sandbox_camera_size := 7.0
const ATIUM_SCALE := 0.45
const ATIUM_DURATION_MS := 1100
const ATIUM_COOLDOWN_MS := 4000
var _atium_until_ms := 0
var _atium_ready_ms := 0
var _atium_previous_scale := 1.0
var _sandbox_time_s := 0.0
const SANDBOX_LOG_LIMIT := 64 * 1024 * 1024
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
	group_floor_shape.shape = group_floor_shape.shape.duplicate()
	group_floor_mesh.mesh = group_floor_mesh.mesh.duplicate()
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
		elif arg == "--open-sandbox":
			_open_sandbox = true
		elif arg == "--pull":
			_benchmark_pull = true
		elif arg == "--exclude-player-target-contact":
			_exclude_player_target_contact = true
		elif arg == "--stress-diagnostic":
			_stress_diagnostic = true
		elif arg == "--gravity-contacts-only":
			_stress_diagnostic = true
			_stress_gravity_only = true
		elif arg.begins_with("--stress-diagnostic-target="):
			var value := arg.trim_prefix("--stress-diagnostic-target=")
			if not value.is_valid_int() or int(value) < 1 or int(value) > 16:
				_fail("Expected --stress-diagnostic-target=1..16")
				return
			_stress_diagnostic_target_index = int(value) - 1
			_stress_diagnostic = true
		elif arg == "--single-group-target":
			_group_coin_override = 1
		elif arg.begins_with("--contained-coins="):
			var value := arg.trim_prefix("--contained-coins=")
			if not value.is_valid_int() or int(value) < 1 or int(value) > 16:
				_fail("Expected --contained-coins=1..16")
				return
			_group_coin_override = int(value)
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
		elif arg.begins_with("--sandbox-log="):
			var path := arg.trim_prefix("--sandbox-log=")
			if _benchmark or _sandbox_log != null or path.is_empty() or FileAccess.file_exists(path):
				_fail("Sandbox recording requires a fresh path and interactive mode.")
				return
			_sandbox_log = FileAccess.open(path, FileAccess.WRITE)
			if _sandbox_log == null:
				_fail("Cannot open sandbox log: " + path)
				return
			print("SANDBOX_LOG " + path)
		else:
			_fail("Unknown benchmark option: " + arg)
			return
	if _group_coin_override > 0 and (not _benchmark or setup_input.selected != Setup.STRESS_CONTAINED):
		_fail("A coin count override requires a contained stress benchmark")
		return
	if _exclude_player_target_contact and (not _benchmark or setup_input.selected < Setup.TWO):
		_fail("--exclude-player-target-contact requires a group benchmark")
		return
	if _stress_diagnostic and (not _benchmark or setup_input.selected != Setup.STRESS):
		_fail("Stress diagnostics require the 16-coin stress benchmark")
		return
	if _group_cycles > 1 and (not _benchmark or setup_input.selected < Setup.STRESS or not _csv_path.is_empty()):
		_fail("Repeated cycles require a stress benchmark without --csv")
		return
	if _open_sandbox:
		if _benchmark or not _csv_path.is_empty():
			_fail("Open sandbox cannot be combined with a benchmark or CSV.")
			return
		if setup_input.selected < Setup.TWO or setup_input.selected == Setup.STRESS_CONTAINED:
			setup_input.select(Setup.PILE)
		$Hud/Panel.hide()
		_sandbox_previous_fps = Engine.max_fps
		Engine.max_fps = mini(60, Engine.max_fps) if Engine.max_fps > 0 else 60
		_route_marker = Label3D.new()
		_route_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_route_marker.modulate = Color(1.0, 0.87, 0.45)
		_route_marker.font_size = 42
		add_child(_route_marker)
		_reload_sandbox_config()
		if _sandbox_config == null:
			_fail("Open sandbox requires a valid config.")
			return
		_sandbox_avatar = SandboxAvatar.new()
		player.add_child(_sandbox_avatar)
		$Player/PlayerMesh.hide()
		_sandbox_help = AcceptDialog.new()
		_sandbox_help.title = "Mistborn Sandbox · Controls"
		_sandbox_help.dialog_text = SandboxHud.guide_text()
		var hud_root := Control.new()
		$Hud.add_child(hud_root)
		_sandbox_hud.attach(hud_root)
		hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var reticle := Label.new()
		reticle.text = "+"
		reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud_root.add_child(reticle)
		reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.25
		capsule.height = 1.25
		$Player/PlayerShape.shape = capsule
		$Player/PlayerShape.position.y = 0.375
		var ramp := CollisionShape3D.new()
		var ramp_box := BoxShape3D.new()
		ramp_box.size = Vector3(1.7, 0.18, 3.0)
		ramp.shape = ramp_box
		ramp.position = Vector3(3.0, 0.50, -4.0)
		ramp.rotation.x = 0.32
		group_floor.add_child(ramp)
		var ramp_mesh := MeshInstance3D.new()
		var box_mesh := BoxMesh.new()
		box_mesh.size = ramp_box.size
		ramp_mesh.mesh = box_mesh
		ramp.add_child(ramp_mesh)
		_add_sandbox_props()
		add_child(_sandbox_help)
		_sandbox_help.window_input.connect(_sandbox_help_input)
		_sandbox_help.confirmed.connect(_advance_sandbox_tutorial)
		_setup_sandbox_feedback()
		_show_sandbox_tutorial.call_deferred()
	restart_button.pressed.connect(_request_restart)
	restart_button.tooltip_text = "Group trials: Space/A Push all; left mouse Push nearest; right mouse Pull nearest. Reset: R/B."
	Input.joy_connection_changed.connect(_joy_connection_changed)
	limit_toggle.toggled.connect(func(_enabled: bool): _update_controls())
	setup_input.item_selected.connect(func(_index: int): _update_controls())
	_begin()


func _input(event: InputEvent) -> void:
	if _open_sandbox:
		if event is InputEventJoypadMotion and absf(event.axis_value) > 0.25:
			_sandbox_pad = event.device
		if event is InputEventJoypadButton and event.pressed:
			_sandbox_pad = event.device
			if not _tutorial_complete and _sandbox_help.visible:
				_sandbox_help_input(event)
				return
			if event.button_index in [JOY_BUTTON_START, JOY_BUTTON_BACK]:
				_toggle_sandbox_help()
			elif not _sandbox_help.visible and not _sandbox_feedback.visible:
				match event.button_index:
					JOY_BUTTON_A, JOY_BUTTON_RIGHT_SHOULDER: _sandbox_jump = true
					JOY_BUTTON_B: _restart = true
					JOY_BUTTON_X: _sandbox_burn ^= 1
					JOY_BUTTON_Y: _sandbox_burn ^= 2
					JOY_BUTTON_LEFT_STICK: _sandbox_flare = not _sandbox_flare
					JOY_BUTTON_RIGHT_STICK:
						_sandbox_camera_yaw = 0.0
						camera.size = _sandbox_camera_size
					_: return
			get_viewport().set_input_as_handled()
		elif event is InputEventKey:
			_sandbox_keyboard_input(event)
		return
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
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _open_sandbox:
		_sandbox_burn = 0
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and (_manual_input != 0 or _manual_joypad >= 0):
		_release_manual()


func _joy_connection_changed(device: int, connected: bool) -> void:
	if not connected and device == _sandbox_pad:
		_sandbox_pad = -1
		_sandbox_burn = 0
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


func _sandbox_keyboard_input(event: InputEventKey) -> void:
	if not event.pressed or event.echo:
		return
	if _sandbox_feedback.visible or not _tutorial_complete:
		return
	if event.physical_keycode == KEY_F2:
		_open_sandbox_feedback()
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode in [KEY_H, KEY_F1]:
		_toggle_sandbox_help()
		get_viewport().set_input_as_handled()
		return
	if _sandbox_help.visible:
		return
	match event.physical_keycode:
		KEY_SPACE: _sandbox_burn ^= 1
		KEY_F: _sandbox_burn ^= 2
		KEY_C: _sandbox_flare = not _sandbox_flare
		KEY_V: _sandbox_reserves.refill(_sandbox_config)
		KEY_G: _start_atium()
		KEY_Q:
			_sandbox_camera_yaw = 0.0
			camera.size = _sandbox_camera_size
		KEY_F5: _reload_sandbox_config()
		KEY_E: _sandbox_jump = true
		KEY_R: _restart = true
		KEY_F6: _group_trial.laws.carrier_mix = 1.0 - _group_trial.laws.carrier_mix
		_: return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _benchmark or _open_sandbox:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		_reset_manual()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F6:
		_group_trial.laws.carrier_mix = 1.0 - _group_trial.laws.carrier_mix
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F7 \
			and setup_input.selected >= Setup.TWO:
		_group_trial.magnet_enabled = not _group_trial.magnet_enabled
		_request_restart()
	elif _done or _manual_waiting:
		var button := 0
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
			button = KEY_SPACE
		elif event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT or (
					event.button_index == MOUSE_BUTTON_RIGHT and setup_input.selected >= Setup.TWO):
				button = -event.button_index
		if button == 0:
			return
		_start_manual(button)
	else:
		return
	get_viewport().set_input_as_handled()


func _start_atium() -> void:
	var now := Time.get_ticks_msec()
	if now < _atium_ready_ms or _sandbox_vitals.hp <= 0.0:
		return
	_atium_until_ms = now + ATIUM_DURATION_MS
	_atium_ready_ms = now + ATIUM_COOLDOWN_MS
	_atium_previous_scale = Engine.time_scale
	Engine.time_scale = _atium_previous_scale * ATIUM_SCALE


func _stop_atium() -> void:
	if _atium_until_ms == 0:
		return
	Engine.time_scale = _atium_previous_scale
	_atium_until_ms = 0


func _exit_tree() -> void:
	_stop_atium()
	if _sandbox_previous_fps >= 0:
		Engine.max_fps = _sandbox_previous_fps


func _reload_sandbox_config() -> void:
	var loaded := ResourceLoader.load(SANDBOX_CONFIG, "", ResourceLoader.CACHE_MODE_IGNORE) as SandboxConfig
	if loaded == null or loaded.max_range_m <= loaded.fade_range_m or loaded.softening_m <= 0.0 \
			or loaded.max_force_n <= 0.0 or loaded.max_reserve <= 0.0:
		push_warning("Sandbox config rejected: expected positive force, radius, reserve and ordered ranges.")
		return
	_sandbox_config = loaded
	_group_trial.sandbox_config = loaded
	_sandbox_vitals.safe_landing_m_s = loaded.safe_landing_m_s
	_sandbox_vitals.fatal_landing_m_s = loaded.fatal_landing_m_s
	_sandbox_vitals.recovery_per_s = loaded.stamina_recovery_per_s
	_sandbox_reserves.steel = minf(_sandbox_reserves.steel, loaded.max_reserve)
	_sandbox_reserves.iron = minf(_sandbox_reserves.iron, loaded.max_reserve)
	if _sandbox_log != null and _sandbox_round > 0:
		_record_sandbox({"kind": "config", "tick": _tick, "tuning": _sandbox_tuning()})


func _sandbox_tuning() -> Dictionary:
	var values := {}
	for property in _sandbox_config.get_property_list():
		if (int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
			values[property.name] = _sandbox_config.get(property.name)
	return values


func _setup_sandbox_feedback() -> void:
	_sandbox_feedback = ConfirmationDialog.new()
	_sandbox_feedback.title = "Report a playtest issue"
	_sandbox_feedback.ok_button_text = "Send report"
	_sandbox_feedback.dialog_hide_on_ok = false
	var fields := VBoxContainer.new()
	var instructions := Label.new()
	instructions.text = "What did you try, and what went wrong?\nReports are saved on this PC for review. Don't include personal info."
	fields.add_child(instructions)
	_feedback_message = LineEdit.new()
	_feedback_message.max_length = 500
	_feedback_message.placeholder_text = "Example: Pull stopped after I jumped near the tower."
	fields.add_child(_feedback_message)
	_feedback_status = Label.new()
	fields.add_child(_feedback_status)
	_sandbox_feedback.add_child(fields)
	add_child(_sandbox_feedback)
	_sandbox_feedback.confirmed.connect(_submit_sandbox_feedback)
	_feedback_message.text_submitted.connect(func(_text: String): _submit_sandbox_feedback())


func _open_sandbox_feedback() -> void:
	_sandbox_help.hide()
	_sandbox_burn = 0
	_sandbox_jump = false
	_feedback_status.text = ""
	_sandbox_feedback.popup_centered()
	_feedback_message.grab_focus()


func _submit_sandbox_feedback() -> void:
	var message := _feedback_message.text.strip_edges()
	if message.is_empty():
		_feedback_status.text = "Type a report before sending."
		return
	var path := "user://playtest-feedback.jsonl"
	var mode := FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE
	var log := FileAccess.open(path, mode)
	if log == null:
		_feedback_status.text = "Couldn't save. Your report is still here."
		return
	log.seek_end()
	var line := JSON.stringify({"utc": Time.get_datetime_string_from_system(true), "tick": _tick, "message": message})
	log.store_line(line)
	log.flush()
	if log.get_error() != OK:
		_feedback_status.text = "Couldn't save. Your report is still here."
		return
	print("MISTBORN_FEEDBACK ", line)
	_feedback_message.clear()
	_feedback_status.text = "Report saved. Cancel or Esc to return to the arena."


func _show_sandbox_tutorial() -> void:
	_sandbox_help.dialog_hide_on_ok = false
	_sandbox_help.dialog_close_on_escape = false
	if not _sandbox_help.close_requested.is_connected(_reopen_sandbox_tutorial):
		_sandbox_help.close_requested.connect(_reopen_sandbox_tutorial)
	_update_tutorial_page()
	_sandbox_help.popup_centered()
	_sandbox_help.get_ok_button().grab_focus()


func _reopen_sandbox_tutorial() -> void:
	_show_sandbox_tutorial.call_deferred()


func _update_tutorial_page() -> void:
	_sandbox_help.title = "Quick Start · %d/%d" % [_tutorial_page + 1, SandboxHud.TUTORIAL.size()]
	_sandbox_help.dialog_text = SandboxHud.TUTORIAL[_tutorial_page]
	_sandbox_help.ok_button_text = "Play" if _tutorial_page == SandboxHud.TUTORIAL.size() - 1 else "Next"
	_sandbox_help.reset_size()


func _advance_sandbox_tutorial() -> void:
	if _tutorial_complete:
		return
	_tutorial_page += 1
	if _tutorial_page < SandboxHud.TUTORIAL.size():
		_update_tutorial_page()
		return
	_tutorial_complete = true
	_sandbox_help.hide()
	_sandbox_help.title = "Mistborn Sandbox · Controls"
	_sandbox_help.dialog_text = SandboxHud.guide_text()
	_sandbox_help.ok_button_text = "OK"
	_sandbox_help.dialog_hide_on_ok = true
	_sandbox_help.dialog_close_on_escape = true
	_sandbox_help.close_requested.disconnect(_reopen_sandbox_tutorial)


func _sandbox_help_input(event: InputEvent) -> void:
	if not _tutorial_complete:
		if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
			_advance_sandbox_tutorial()
			_sandbox_help.set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode in [KEY_H, KEY_F1]:
		_sandbox_help.hide()
	elif event is InputEventJoypadButton and event.pressed \
			and event.button_index in [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_B]:
		_sandbox_help.hide()


func _toggle_sandbox_help() -> void:
	if _sandbox_help.visible:
		_sandbox_help.hide()
	else:
		_sandbox_burn = 0
		_sandbox_jump = false
		_sandbox_help.popup_centered()
	get_viewport().gui_release_focus()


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
	_sandbox_burn = 0
	_sandbox_effective_burn = 0
	_sandbox_drive = Vector3.ZERO
	if _open_sandbox:
		_stop_atium()
		_sandbox_time_s = 0.0
		_route_step = 0
		_update_route_marker()
		_sandbox_vitals.reset()
		_sandbox_reserves.reset(_sandbox_config)
		_sandbox_flare = false
		_sandbox_push_target = -1
		_sandbox_pull_target = -1
		_sandbox_last_velocity = Vector3.ZERO
		_sandbox_contacts.clear()
		for i in _sandbox_props.size():
			var prop := _sandbox_props[i]
			prop.freeze = true
			prop.rotation = Vector3.ZERO
			prop.position = Vector3(-1.2 + i * 1.2, 0.35, -4.25)
			prop.linear_velocity = Vector3.ZERO
			prop.angular_velocity = Vector3.ZERO
			prop.freeze = false
			prop.reset_physics_interpolation()
		_sandbox_grounded = false
		_sandbox_last_down_speed = 0.0
		_sandbox_jump = false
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
	if _sandbox_log != null:
		_sandbox_previous_velocity.clear()
		_sandbox_round += 1
		_record_sandbox({"kind": "round", "schema": 1, "setup": SETUP_KEYS[_setup],
			"hz": Engine.physics_ticks_per_second, "speed_limit_m_s": _run_limit,
			"force_cap_n": _run_cap, "gravity_m_s2": gravity,
			"physics_engine": ProjectSettings.get_setting("physics/3d/physics_engine"),
			"godot": Engine.get_version_info()["string"], "manual": _manual,
			"open_sandbox": _open_sandbox, "live_group_pgs": group_run and not _benchmark,
			"tuning": _sandbox_tuning() if _open_sandbox else {},
			"movement_model": "external control force; not part of Push law" if _open_sandbox else "none",
			"frame": "world", "phase": "before trial tick", "sample_class": "A",
			"precision": "engine state serialized as JSON", "uncertainty": "unknown"})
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
	_configure_containment(_setup == Setup.STRESS_CONTAINED)
	_group_trial.deactivate()
	if is_instance_valid(_group_lines):
		(_group_lines.mesh as ImmediateMesh).clear_surfaces()
	if is_instance_valid(_bubble_shell):
		_bubble_shell.hide()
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
		var count := 4 if _open_sandbox else (GroupTrial.TWO_START.size() if _setup == Setup.TWO else GroupTrial.PILE_START.size())
		var stress := _setup >= Setup.STRESS
		_group_trial.activate(self, loose_coin, block, _group_coin_override if _group_coin_override > 0 else (16 if stress and not _open_sandbox else count),
			stress and _group_coin_override == 0)
		if _exclude_player_target_contact:
			for body in _group_trial.bodies:
				player.add_collision_exception_with(body)
				body.add_collision_exception_with(player)
		_group_cycle = 0
		_group_trial.reset_cycle(player, _group_cycle, _group_coin_override > 0)
	camera.position = Vector3(3.2, 3.3, 8.5) if block_run or group_run else Vector3(4.0, 3.1, 7.2)
	camera.size = 11.0 if block_run else (7.0 if group_run else 5.7)
	if _open_sandbox:
		_sandbox_camera_yaw = 0.0
		_sandbox_camera_size = camera.size
	_camera_aim = Vector3(0.8, 0.7, 0.0) if block_run else Vector3(1.45, 1.0, 0.0)
	camera.look_at(_camera_aim, Vector3.UP)
	_camera_home = camera.global_position
	_camera_subject_home = player.global_position
	_camera_target = _camera_home
	_camera_velocity = Vector3.ZERO
	_camera_rate = Vector3.ZERO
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


func _update_camera(dt: float) -> void:
	var follow := player.global_position - _camera_subject_home
	if not _open_sandbox:
		follow = (follow * 0.35).limit_length(2.0)
	var target := _camera_home + follow
	if _open_sandbox:
		if get_window().has_focus() and not _sandbox_help.visible and not _sandbox_feedback.visible:
			var yaw_input := float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT))
			var zoom_input := float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP))
			if _sandbox_pad >= 0:
				yaw_input += Input.get_joy_axis(_sandbox_pad, JOY_AXIS_RIGHT_X)
				zoom_input += Input.get_joy_axis(_sandbox_pad, JOY_AXIS_RIGHT_Y)
			if absf(yaw_input) > 0.2:
				_sandbox_camera_yaw += yaw_input * dt * 2.0
			if absf(zoom_input) > 0.2:
				camera.size = clampf(camera.size + zoom_input * dt * 6.0, 3.0, 16.0)
		target = _camera_aim + (_camera_home - _camera_aim).rotated(Vector3.UP, _sandbox_camera_yaw) + follow
	var next := CameraSpring.advance(camera.global_position, _camera_velocity,
		_camera_target, target, 10.0, 1.0, dt)
	_camera_target = target
	_camera_velocity = next[1]
	var transform := camera.global_transform
	transform.origin = next[0]
	var rotation := transform.basis.get_rotation_quaternion()
	var aim := _camera_aim + follow
	var desired := Basis.looking_at(aim - transform.origin, Vector3.UP).get_rotation_quaternion()
	var rate := CameraSpring.angular_rate(rotation, desired, _camera_rate, 1.2, 5.0, dt)
	transform.basis = Basis(CameraSpring.rotate(rotation, (_camera_rate + rate) * 0.5, dt))
	_camera_rate = rate
	camera.global_transform = transform


func _physics_process(dt: float) -> void:
	var view_dt := dt
	if _atium_until_ms != 0:
		view_dt /= ATIUM_SCALE
		if Time.get_ticks_msec() >= _atium_until_ms or not get_window().has_focus():
			_stop_atium()
	if _restart:
		_begin()
	if _done:
		return
	if not _benchmark:
		_update_camera(view_dt)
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
	if _open_sandbox:
		_apply_sandbox_drive(dt)
	if _sandbox_log != null and _tick % maxi(1, roundi(Engine.physics_ticks_per_second / 10.0)) == 0:
		_sample_sandbox(dt)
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


func _configure_containment(enabled: bool) -> void:
	var width := CONTAINED_FLOOR_WIDTH if enabled else OPEN_FLOOR_WIDTH
	var floor_size := Vector3(width, 0.3, width)
	(group_floor_shape.shape as BoxShape3D).size = floor_size
	(group_floor_mesh.mesh as BoxMesh).size = floor_size
	if enabled and _containment_walls.is_empty():
		var edge := width * 0.5 - 0.25
		for i in range(4):
			var along_x := i < 2
			var side := -1.0 if i % 2 == 0 else 1.0
			var size := Vector3(0.5, 3.0, width) if along_x else Vector3(width, 3.0, 0.5)
			var wall_body := StaticBody3D.new()
			wall_body.position = Vector3(edge * side, 1.5, 0) if along_x else Vector3(0, 1.5, edge * side)
			var collider := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = size
			collider.shape = box
			wall_body.add_child(collider)
			var mesh_node := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = size
			mesh_node.mesh = mesh
			wall_body.add_child(mesh_node)
			add_child(wall_body)
			_containment_walls.append(wall_body)
	for wall_body in _containment_walls:
		wall_body.visible = enabled
		(wall_body.get_child(0) as CollisionShape3D).disabled = not enabled


var _group_lines: MeshInstance3D
var _bubble_shell: MeshInstance3D
var _benchmark_pull := false
var _exclude_player_target_contact := false
var _group_coin_override := 0

func _draw_group_links() -> void:
	if not is_instance_valid(_group_lines):
		_group_lines = MeshInstance3D.new()
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		_group_lines.material_override = material
		_group_lines.mesh = ImmediateMesh.new()
		add_child(_group_lines)
	var mesh := _group_lines.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var drawing := false
	for i in range(_group_trial.bodies.size()):
		var target := _group_trial.bodies[i]
		var origin := player.position + (Vector3.UP * 0.45 if _open_sandbox else Vector3.ZERO)
		var active := _group_trial._forces[i] != Vector3.ZERO
		if active or (_open_sandbox and origin.distance_to(target.position) < _sandbox_config.max_range_m):
			if not drawing:
				mesh.surface_begin(Mesh.PRIMITIVE_LINES)
				drawing = true
			var muted := _open_sandbox and _group_trial.sandbox_resistance[i] >= 0.8
			var intensity := 1.0 if active else (0.45 if i == _sandbox_push_target or i == _sandbox_pull_target else 0.20)
			mesh.surface_set_color(Color(0.22, 0.68, 1.0) * (intensity * (0.4 if muted else 1.0)))
			mesh.surface_add_vertex(origin)
			mesh.surface_add_vertex(origin.lerp(target.position, 0.55) if muted else target.position)
	if drawing:
		mesh.surface_end()


func _draw_bubble() -> void:
	var bubble: Dictionary = _group_trial.moving_bubble
	if not is_instance_valid(_bubble_shell):
		_bubble_shell = MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = bubble.radius
		sphere.height = 2.0 * bubble.radius
		_bubble_shell.mesh = sphere
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(0.15, 0.72, 1.0, 0.17)
		_bubble_shell.material_override = material
		_bubble_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_bubble_shell)
	_bubble_shell.global_position = bubble.center + bubble.velocity * _group_trial.world.time_s
	_bubble_shell.show()


func _add_sandbox_props() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.55, 0.30, 0.15)
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.50, 0.70, 0.50)
	var mesh := BoxMesh.new()
	mesh.size = shape.size
	mesh.material = material
	for i in range(3):
		var prop := RigidBody3D.new()
		if i == 0:
			prop.max_contacts_reported = 8
		prop.name = "WoodCrate%d" % (i + 1)
		prop.mass = 2.0 + 2.0 * i
		var collision := CollisionShape3D.new()
		collision.shape = shape
		prop.add_child(collision)
		var display := MeshInstance3D.new()
		display.mesh = mesh
		prop.add_child(display)
		add_child(prop)
		_sandbox_props.append(prop)


func _apply_sandbox_drive(dt: float) -> void:
	var contacts := player.get_colliding_bodies()
	var ground_normal := Vector3.ZERO
	var state := PhysicsServer3D.body_get_direct_state(player.get_rid())
	if state != null:
		for i in range(state.get_contact_count()):
			var other := state.get_contact_collider_object(i)
			var normal := state.get_contact_local_normal(i)
			if other == group_floor:
				if normal.y > 0.65 and player.linear_velocity.dot(normal) <= 0.15 and normal.y > ground_normal.y:
					ground_normal = normal
				continue
			if other in _sandbox_contacts:
				continue
			var other_velocity := state.get_contact_collider_velocity_at_position(i)
			_sandbox_vitals.land(maxf(0.0, -(_sandbox_last_velocity - other_velocity).dot(normal)))
	var grounded := ground_normal != Vector3.ZERO
	_sandbox_contacts = contacts
	_sandbox_last_velocity = player.linear_velocity
	if grounded and not _sandbox_grounded:
		_sandbox_vitals.land(_sandbox_last_down_speed)
	_sandbox_grounded = grounded
	_sandbox_last_down_speed = maxf(0.0, -player.linear_velocity.y)
	_sandbox_drive = Vector3.ZERO
	if player.global_position.y < -12.0:
		_sandbox_vitals.damage(SandboxVitals.MAX_HP)
	if _sandbox_vitals.hp <= 0.0:
		_sandbox_burn = 0
		_sandbox_effective_burn = 0
		_sandbox_jump = false
		player.freeze = true
		_sandbox_avatar.animate(dt, Vector3.ZERO, false)
		return
	var direction := Vector3.ZERO
	var used_stamina := false
	if get_window().has_focus() and not _sandbox_help.visible and not _sandbox_feedback.visible:
		var x := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		var z := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		var pad_sprint := false
		if _sandbox_pad >= 0:
			var stick := Vector2(Input.get_joy_axis(_sandbox_pad, JOY_AXIS_LEFT_X),
				-Input.get_joy_axis(_sandbox_pad, JOY_AXIS_LEFT_Y))
			if stick.length() > 0.2:
				x += stick.x
				z += stick.y
			x += float(Input.is_joy_button_pressed(_sandbox_pad, JOY_BUTTON_DPAD_RIGHT)) \
				- float(Input.is_joy_button_pressed(_sandbox_pad, JOY_BUTTON_DPAD_LEFT))
			z += float(Input.is_joy_button_pressed(_sandbox_pad, JOY_BUTTON_DPAD_UP)) \
				- float(Input.is_joy_button_pressed(_sandbox_pad, JOY_BUTTON_DPAD_DOWN))
			pad_sprint = Input.is_joy_button_pressed(_sandbox_pad, JOY_BUTTON_LEFT_SHOULDER)
		var right := camera.global_basis.x
		right.y = 0.0
		var forward := -camera.global_basis.z
		forward.y = 0.0
		direction = (right.normalized() * x + forward.normalized() * z).normalized()
		if grounded:
			var sprint := direction != Vector3.ZERO and (Input.is_physical_key_pressed(KEY_SHIFT) or pad_sprint) \
				and _sandbox_vitals.spend(_sandbox_config.sprint_cost_per_s, dt)
			used_stamina = sprint
			var tangent_velocity := player.linear_velocity.slide(ground_normal)
			var desired := direction.slide(ground_normal).normalized() \
				* (_sandbox_config.sprint_speed_m_s if sprint else _sandbox_config.walk_speed_m_s)
			_sandbox_drive = ((desired - tangent_velocity) / dt).limit_length(_sandbox_config.walk_accel_m_s2)
			if _sandbox_jump and _sandbox_vitals.spend(_sandbox_config.jump_cost, 1.0):
				player.apply_central_impulse(Vector3.UP * player.mass * _sandbox_config.jump_speed_m_s)
				used_stamina = true
		elif direction != Vector3.ZERO:
			_sandbox_drive = direction * _sandbox_config.air_accel_m_s2
	_sandbox_jump = false
	var gameplay_input := get_window().has_focus() and not _sandbox_help.visible and not _sandbox_feedback.visible
	var requested := _sandbox_burn if gameplay_input else 0
	if _sandbox_pad >= 0 and gameplay_input:
		if Input.get_joy_axis(_sandbox_pad, JOY_AXIS_TRIGGER_RIGHT) > 0.35:
			requested |= 1
		if Input.get_joy_axis(_sandbox_pad, JOY_AXIS_TRIGGER_LEFT) > 0.35:
			requested |= 2
	_authorize_sandbox_burn(dt, requested)
	if not used_stamina:
		_sandbox_vitals.recover(dt)
	if _sandbox_drive != Vector3.ZERO:
		player.apply_central_force(player.mass * _sandbox_drive)
	_sandbox_avatar.animate(dt, direction, grounded)


func _authorize_sandbox_burn(dt: float, requested: int) -> void:
	var wants_both := (requested & 3) == 3 and _sandbox_reserves.steel > 0.0 and _sandbox_reserves.iron > 0.0
	_sandbox_targets(wants_both)
	var push := (requested & 1) != 0 and _sandbox_target_can_act(_sandbox_push_target)
	var pull := (requested & 2) != 0 and _sandbox_target_can_act(_sandbox_pull_target)
	var funded := _sandbox_reserves.tick(dt, push, pull, _sandbox_flare, _sandbox_config)
	_group_trial.sandbox_burn_fractions = funded
	_sandbox_effective_burn = int(funded.x > 0.0) | (int(funded.y > 0.0) << 1)
	if _sandbox_reserves.steel <= 0.0:
		_sandbox_burn &= ~1
	if _sandbox_reserves.iron <= 0.0:
		_sandbox_burn &= ~2


func _sandbox_target_can_act(index: int) -> bool:
	if index < 0:
		return false
	var target: RigidBody3D = _group_trial.bodies[index]
	var link := target.global_position + _group_trial.application_offset(index) \
		- (player.global_position + Vector3.UP * 0.45)
	var distance := link.length()
	return distance > 0.001 and distance < _sandbox_config.max_range_m \
		and _group_trial.sandbox_resistance[index] < 1.0


func _sandbox_targets(wants_both: bool) -> void:
	var origin := player.global_position + Vector3.UP * 0.45
	var aim := -camera.global_basis.z
	var points := PackedVector3Array()
	for target in _group_trial.bodies:
		points.append(target.global_position)
	_sandbox_push_target = SandboxForce.target_index(origin, aim, points, _sandbox_push_target, _sandbox_config)
	_sandbox_pull_target = SandboxForce.target_index(origin, aim, points, _sandbox_pull_target,
		_sandbox_config, _sandbox_push_target if wants_both else -1)
	if wants_both:
		var low := points.duplicate()
		var high := points.duplicate()
		for i in points.size():
			var anchor_target := _group_trial.sandbox_anchored[i] != 0
			if not anchor_target or points[i].y >= origin.y:
				low[i] = origin
			if not anchor_target or points[i].y <= origin.y:
				high[i] = origin
		var push_anchor := SandboxForce.target_index(origin, aim, low, _sandbox_push_target, _sandbox_config)
		var pull_anchor := SandboxForce.target_index(origin, aim, high, _sandbox_pull_target, _sandbox_config)
		if push_anchor >= 0 and pull_anchor >= 0:
			_sandbox_push_target = push_anchor
			_sandbox_pull_target = pull_anchor


func _update_route_marker() -> void:
	if _route_step >= ROUTE_POINTS.size():
		if _route_step == ROUTE_POINTS.size():
			_route_marker.position = _sandbox_props[0].position + Vector3.UP
			_route_marker.text = "4 · Push metal into this crate"
		else:
			_route_marker.hide()
		return
	_route_marker.position = ROUTE_POINTS[_route_step] + Vector3.UP * 1.0
	_route_marker.text = ["1 · Run here", "2 · Jump here", "3 · Land here"][_route_step]
	_route_marker.show()


func _tick_sandbox_route() -> void:
	if _route_step > ROUTE_POINTS.size() or not _tutorial_complete or _sandbox_vitals.hp <= 0.0:
		return
	if _route_step == ROUTE_POINTS.size():
		var crate: RigidBody3D = _sandbox_props[0]
		_route_marker.position = crate.position + Vector3.UP
		var state := PhysicsServer3D.body_get_direct_state(crate.get_rid())
		if state == null or crate.linear_velocity.length_squared() < 0.25:
			return
		for i in state.get_contact_count():
			var collider := state.get_contact_collider_object(i) as RigidBody3D
			if collider != null and not collider.freeze and collider in _group_trial.bodies:
				_advance_sandbox_route()
				return
		return
	var position_ := player.global_position
	var target: Vector3 = ROUTE_POINTS[_route_step]
	if Vector2(position_.x - target.x, position_.z - target.z).length_squared() > 0.85 * 0.85:
		return
	if _route_step == 1:
		if _sandbox_grounded or position_.y < 0.65:
			return
	elif not _sandbox_grounded:
		return
	_advance_sandbox_route()


func _advance_sandbox_route() -> void:
	_route_step += 1
	_update_route_marker()
	if _sandbox_log != null:
		_record_sandbox({"kind": "route_checkpoint", "tick": _tick, "time_s": _sandbox_time_s,
			"checkpoint": _route_step, "position_m": _sandbox_vector(player.global_position),
			"velocity_m_s": _sandbox_vector(player.linear_velocity), "grounded_solver_estimate": _sandbox_grounded})


func _update_sandbox_hud(dt: float) -> void:
	var index := _sandbox_pull_target if _sandbox_effective_burn == 2 else _sandbox_push_target
	var label := "No metal in aim cone"
	if index >= 0:
		var target := _group_trial.bodies[index]
		var ratio := target.mass / player.mass
		var tier := "Anchored" if target.freeze else ("Light" if ratio < 0.75 else ("Heavy" if ratio > 1.25 else "Equal"))
		label = tier
		if _group_trial.sandbox_resistance[index] >= 0.8:
			label += " · Invested"
		if target.freeze:
			var elevation := target.global_position.y - (player.global_position.y + 0.45)
			if absf(elevation) > 0.15:
				label += " · Pull up" if elevation > 0.0 else " · Push up"
	var burn: String = ["Sight", "Push", "Pull", "Push + Pull"][_sandbox_effective_burn]
	if _route_step > ROUTE_POINTS.size():
		burn += " · Course complete"
	if _group_trial.sandbox_hover:
		burn += " · hover assist"
	if _sandbox_flare:
		burn += " · flare"
	var force := _group_trial.sandbox_recoil.length() / dt
	var locked: RigidBody3D = _group_trial.bodies[index] if index >= 0 else null
	var forecast: RigidBody3D
	if _atium_until_ms != 0:
		burn += " · Atium"
		forecast = locked if locked != null and locked.linear_velocity.length_squared() > 0.04 else player
		if forecast.linear_velocity.length_squared() <= 0.04:
			forecast = null
	_sandbox_hud.show_focus(camera, locked, forecast)
	_sandbox_hud.update({"hp": _sandbox_vitals.hp, "stamina": _sandbox_vitals.stamina,
		"steel": _sandbox_reserves.steel, "iron": _sandbox_reserves.iron,
		"reserve_max": _sandbox_config.max_reserve, "velocity_m_s": player.linear_velocity.length(),
		"force_n": force, "g": force / (player.mass * gravity), "target_label": label,
		"burn_label": burn, "recording": _sandbox_log != null})


func _tick_group(dt: float) -> void:
	var hz := Engine.physics_ticks_per_second
	var time := _sandbox_time_s if _open_sandbox else float(_tick) / hz
	var selected: RigidBody3D
	var mouse_targeting := _manual_input == -MOUSE_BUTTON_LEFT or _manual_input == -MOUSE_BUTTON_RIGHT
	if mouse_targeting:
		var mouse := get_viewport().get_mouse_position()
		var nearest := INF
		for body in _group_trial.bodies:
			if camera.is_position_behind(body.global_position):
				continue
			var distance := camera.unproject_position(body.global_position).distance_squared_to(mouse)
			if distance < nearest:
				nearest = distance
				selected = body
	_group_trial.receiver = _camera_home
	_group_trial.live_pgs = not _benchmark
	var burning := (not _manual_released and (not mouse_targeting or selected != null)) if _manual else time < GroupTrial.BURN_S
	if _stress_gravity_only:
		burning = false
	var pulling := (_benchmark and _benchmark_pull) or _manual_input == -MOUSE_BUTTON_RIGHT
	var opposite: RigidBody3D
	if _open_sandbox:
		if (_sandbox_effective_burn & 1) != 0 and _sandbox_push_target >= 0:
			selected = _group_trial.bodies[_sandbox_push_target]
		if (_sandbox_effective_burn & 2) != 0 and _sandbox_pull_target >= 0:
			opposite = _group_trial.bodies[_sandbox_pull_target]
		pulling = selected == null and opposite != null
		if pulling:
			selected = opposite
			opposite = null
		burning = selected != null
		_group_trial.sandbox_flare = _sandbox_flare
	_group_trial.tick(player, group_floor, _tick, time, gravity, _run_limit, _run_cap, dt, burning, pulling, selected, opposite)
	if _stress_diagnostic:
		_record_stress_window(time, dt, burning)
	if _open_sandbox:
		_tick_sandbox_route()
		if _tick % maxi(1, ceili(hz / 60.0)) == 0:
			_draw_group_links()
			_update_sandbox_hud(dt)
		_tick += 1
		_sandbox_time_s += dt
		return
	var count := _group_trial.bodies.size()
	if not _benchmark:
		_draw_group_links()
		_draw_bubble()
		if not _open_sandbox:
			graph.append_height(player.position.y, _group_trial.highest)
		readout.text = "You %.2f m · Highest target %.2f m" % [player.position.y, _group_trial.highest]
		coin_readout.text = "%d/%d targets hit · %.2f m/s peak" % [_group_trial.landed, count, _group_trial.peak_speed]
		var observation: Dictionary = _group_trial.reading.observer_readings
		var ledger: Dictionary = _group_trial.reading.energy_impulse_ledger
		var pitch := "awaiting impact" if observation.last_arrivals.is_empty() else \
			"%.0f Hz received" % observation.last_arrivals.back().frequency_hz
		var rule := "preserve pitch" if _group_trial.laws.carrier_mix == 0.0 else "scale pitch ×8"
		coin_readout.text += "\n%s · F6: %s · %.6f J kick work" % [pitch, rule, ledger.allomantic_kick_work_j]
		coin_readout.text += "\nF7: Magnet %s" % ("ON · target 2 is steel" if _group_trial.magnet_enabled else "OFF")
		if ledger.has("observed_room_balance"):
			coin_readout.text += "\nUnclosed room energy: %.4f J" % ledger.observed_room_balance.energy_residual_j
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
		_group_trial.reset_cycle(player, _group_cycle, _group_coin_override > 0)
		_tick = 0
		return
	var data := _group_trial.report(_run_limit)
	for target in _group_trial.bodies:
		target.freeze = true
	_complete_run()
	result.text = "%s · %d/%d targets landed" % ["PASS" if data["pass"] else "CHECK", data["min_landed"], count]
	if _benchmark:
		data.merge({"setup": SETUP_KEYS[_setup], "hz": hz, "cycles": _group_cycle,
			"player_target_contact_excluded": _exclude_player_target_contact,
			"steps": _steps * _group_cycle, "simulated_s": GroupTrial.DURATION * _group_cycle})
		print("COIN_GROUP " + JSON.stringify(data))
		get_tree().quit(0 if data["pass"] else 1)


func _record_stress_window(time: float, dt: float, burning: bool) -> void:
	if _stress_window_reported or _stress_diagnostic_target_index >= _group_trial.bodies.size():
		return
	var body := _group_trial.bodies[_stress_diagnostic_target_index]
	var gap := body.global_position.y - 0.025 # flat coin bottom relative to floor top y=0
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	var contacts: Array = []
	if state != null:
		for i in range(state.get_contact_count()):
			var collider := state.get_contact_collider_object(i)
			contacts.append({"collider": str(collider.name) if collider != null else "<none>",
				"impulse_ns": state.get_contact_impulse(i),
				"position_m": state.get_contact_local_position(i),
				"normal": state.get_contact_local_normal(i)})
	var raw := Push.on_player(body.global_position - player.global_position, body.mass)
	var direction := raw.normalized() if raw.length_squared() > 0.0 else Vector3.ZERO
	var along := (player.linear_velocity - body.linear_velocity).dot(direction)
	var upper := minf(raw.length(), _run_cap) * Push.fade(along, _run_limit) * dt if burning else 0.0
	var actual: Vector3 = _group_trial._forces[_stress_diagnostic_target_index] * dt
	_stress_allomantic_target_impulse_sum -= actual
	if actual.length_squared() > 0.0:
		_stress_last_nonzero_j = actual
		_stress_last_nonzero_time = time
	var contact_impulse := Vector3.ZERO
	var contact_names: Array[String] = []
	for contact in contacts:
		contact_impulse += contact.impulse_ns
		contact_names.append(contact.collider)
	_stress_contact_impulse_sum += contact_impulse
	var floor_only := not contacts.is_empty()
	for contact_name in contact_names:
		floor_only = floor_only and contact_name == "GroupFloor"
	var horizontal_velocity := Vector2(body.linear_velocity.x, body.linear_velocity.z)
	if not _stress_gravity_only and absf(time - GroupTrial.BURN_S) <= dt * 0.25:
		print("STRESS_LAUNCH " + JSON.stringify({"step": _tick, "time_s": time,
			"position_m": body.global_position, "velocity_m_s": body.linear_velocity,
			"speed_m_s": body.linear_velocity.length(), "horizontal_speed_m_s": horizontal_velocity.length(),
			"mass_kg": body.mass, "linear_momentum_ns": body.mass * body.linear_velocity,
			"allomantic_target_impulse_sum_ns": _stress_allomantic_target_impulse_sum,
			"contact_impulse_sum_estimate_ns": _stress_contact_impulse_sum,
			"gravity_impulse_ns": Vector3.DOWN * body.mass * gravity * time,
			"momentum_accounting_residual_ns": body.mass * body.linear_velocity
				- _stress_allomantic_target_impulse_sum - _stress_contact_impulse_sum
				- Vector3.DOWN * body.mass * gravity * time,
			"floor_only_contact": floor_only, "contacts": contact_names,
			"last_push_j_ns": _stress_previous_j,
			"last_nonzero_push_j_ns": _stress_last_nonzero_j,
			"last_nonzero_push_time_s": _stress_last_nonzero_time,
			"last_push_time_s": time - dt, "ccd": body.continuous_cd}))
	if time >= GroupTrial.BURN_S and floor_only and not burning:
		var bucket := floori(time * 10.0)
		if bucket != _stress_slide_bucket:
			_stress_slide_bucket = bucket
			var decel_along := 0.0
			if _stress_previous_floor_only and _stress_previous_velocity.length_squared() > 0.0:
				var previous_horizontal := Vector2(_stress_previous_velocity.x, _stress_previous_velocity.z)
				if previous_horizontal.length_squared() > 0.0:
					var delta_horizontal := horizontal_velocity - previous_horizontal
					decel_along = -delta_horizontal.dot(previous_horizontal.normalized()) / dt
			var normal_impulse := absf(contact_impulse.y)
			var tangential_impulse := Vector2(contact_impulse.x, contact_impulse.z).length()
			print("STRESS_SLIDE " + JSON.stringify({"step": _tick, "time_s": time,
				"velocity_m_s": body.linear_velocity, "horizontal_speed_m_s": horizontal_velocity.length(),
				"measured_braking_m_s2": decel_along, "expected_mu_g_m_s2": 9.81,
				"contact_impulse_ns": contact_impulse,
				"normal_impulse_ns": normal_impulse, "tangential_impulse_ns": tangential_impulse,
				"impulse_mu_estimate": tangential_impulse / normal_impulse if normal_impulse > 0.0 else null,
				"contacts": contact_names}))
	var sample := {"step": _tick, "time_s": time, "position_m": body.global_position,
		"velocity_m_s": body.linear_velocity, "rotation_rad": body.global_rotation,
		"floor_gap_m": gap, "contacts": contacts, "j_target_ns": actual,
		"j_magnitude_ns": actual.length(), "per_row_upper_before_shared_budget_ns": upper,
		"allomancy_burning": burning}
	_stress_previous_j = actual
	_stress_previous_velocity = body.linear_velocity
	_stress_previous_floor_only = floor_only
	_stress_window.append(sample)
	if _stress_window.size() > 21:
		_stress_window.pop_front()
	# Ignore the small stable Jolt contact slop; capture the first substantial
	# overlap (10 mm), with the preceding 20 ticks retained in the ring buffer.
	if gap < -0.01:
		_stress_window_reported = true
		for entry in _stress_window:
			print("STRESS_WINDOW " + JSON.stringify(entry))
		print("STRESS_CROSSING " + JSON.stringify({"step": _tick, "time_s": time,
			"mode": "gravity_contacts_only" if _stress_gravity_only else "benchmark_allomancy",
			"floor_bounds_xz_m": [-11.0, 11.0],
			"target_xz_m": Vector2(body.global_position.x, body.global_position.z),
			"center_y_m": body.global_position.y, "floor_overlap_m": -gap,
			"coin_radius_m": 0.16, "coin_thickness_m": 0.05,
			"abs_vy_dt_m": absf(body.linear_velocity.y) * dt,
			"ccd": body.continuous_cd}))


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


func _record_sandbox(row: Dictionary) -> void:
	row["round"] = _sandbox_round
	_sandbox_log.store_line(JSON.stringify(row))
	_sandbox_log.flush()
	if _sandbox_log.get_position() >= SANDBOX_LOG_LIMIT:
		_sandbox_log.close()
		_sandbox_log = null
		push_warning("Sandbox recording reached its size limit; play continues.")


func _sandbox_vector(value: Vector3) -> Array[float]:
	return [value.x, value.y, value.z]


func _sandbox_body(body: RigidBody3D) -> Dictionary:
	var rotation := body.global_basis.get_rotation_quaternion()
	return {"id": str(body.name), "mass_kg": body.mass,
		"position_m": _sandbox_vector(body.global_position),
		"orientation_xyzw": [rotation.x, rotation.y, rotation.z, rotation.w],
		"velocity_m_s": _sandbox_vector(body.linear_velocity),
		"angular_velocity_rad_s": _sandbox_vector(body.angular_velocity), "frozen": body.freeze}


func _sandbox_contact_sample(body: RigidBody3D) -> Dictionary:
	var id := body.get_instance_id()
	var velocity := body.linear_velocity
	var delta: Variant = null
	if _sandbox_previous_velocity.has(id):
		delta = _sandbox_vector(velocity - _sandbox_previous_velocity[id])
	_sandbox_previous_velocity[id] = velocity
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid()) if body.max_contacts_reported > 0 else null
	var contacts: Variant = null
	if state != null:
		contacts = []
		for i in state.get_contact_count():
			var other := state.get_contact_collider_object(i) as Node
			contacts.append({"collider": str(other.name) if other != null else null,
				"impulse_estimate_ns": _sandbox_vector(state.get_contact_impulse(i))})
	return {"id": str(body.name), "velocity_delta_m_s": delta,
		"contact_report_limit": body.max_contacts_reported, "reported_contacts": contacts}


func _sandbox_impulse_evidence() -> Dictionary:
	var samples := [_sandbox_contact_sample(player)]
	for body in _sandbox_props:
		samples.append(_sandbox_contact_sample(body))
	for body in _group_trial.bodies:
		samples.append(_sandbox_contact_sample(body))
	var commands: Array = []
	if _tick > 0:
		var ledger: Dictionary = _group_trial.reading.get("energy_impulse_ledger", {})
		for entry in ledger.get("allomantic_impulses_ns", []):
			commands.append({"target": str(entry.target), "target_ns": _sandbox_vector(entry.target_ns),
				"player_ns": _sandbox_vector(entry.player_ns)})
	var interval: Variant = _sandbox_time_s - _sandbox_previous_sample_s if _tick > 0 else null
	_sandbox_previous_sample_s = _sandbox_time_s
	return {"phase": "after player drive, before current Allomancy command",
		"velocity_delta_interval_s": interval, "previous_tick_commanded_pairs_world_ns": commands,
		"contact_impulse_frame": "as reported by solver; not independently validated",
		"contact_report_interval": "solver snapshot; not accumulated over velocity interval",
		"uncertainty": "unknown", "bodies": samples}


func _sample_sandbox(dt: float) -> void:
	var bodies := [_sandbox_body(player)]
	if _open_sandbox:
		for prop in _sandbox_props:
			var entry := _sandbox_body(prop)
			entry["allomantic_target"] = false
			bodies.append(entry)
	if _setup >= Setup.TWO:
		for body in _group_trial.bodies:
			bodies.append(_sandbox_body(body))
	elif _setup == Setup.BLOCK:
		bodies.append(_sandbox_body(block))
	elif _setup != Setup.ANCHOR:
		bodies.append(_sandbox_body(loose_coin))
	var row := {"kind": "state", "tick": _tick,
		"time_s": _sandbox_time_s if _open_sandbox else float(_tick) / Engine.physics_ticks_per_second,
		"step_dt_s": dt, "time_scale": dt * Engine.physics_ticks_per_second,
		"atium_active": _atium_until_ms != 0, "bodies": bodies,
		"manual_released": _manual_released, "manual_input_code": _manual_input,
		"manual_joypad_button": _manual_joypad, "carrier_mix": _group_trial.laws.carrier_mix,
		"burn": _sandbox_effective_burn, "drive_acceleration_m_s2": _sandbox_vector(_sandbox_drive),
		"grounded_solver_estimate": _sandbox_grounded,
		"gameplay_hp": _sandbox_vitals.hp, "gameplay_stamina": _sandbox_vitals.stamina,
		"steel_reserve": _sandbox_reserves.steel, "iron_reserve": _sandbox_reserves.iron,
		"flare": _sandbox_flare, "previous_tick_hover_assist": _tick > 0 and _group_trial.sandbox_hover,
		"previous_tick_target_ids": _group_trial.sandbox_links if _tick > 0 else [],
		"previous_tick_commanded_net_impulse_ns": _sandbox_vector(_group_trial.sandbox_recoil if _tick > 0 else Vector3.ZERO)}
	if _open_sandbox:
		row["impulse_evidence"] = _sandbox_impulse_evidence()
	_record_sandbox(row)


func _complete_run() -> void:
	_done = true
	if _sandbox_log != null:
		_record_sandbox({"kind": "complete", "tick": _tick,
			"time_s": float(_tick) / Engine.physics_ticks_per_second})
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
