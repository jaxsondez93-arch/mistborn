extends Node3D

const DURATION := 4.0
const STRENGTH := 824040.0 * 0.005
const DELTA := 1.0
const EPSILON := 0.1
const REFERENCE_PEAK := 2.0
const PEAK_TOLERANCE := 0.04
const DEFAULT_LIMIT := 8.0
const MIN_LIMIT := 0.1
const MAX_LIMIT := 100.0

@onready var player: RigidBody3D = $Player
@onready var coin: StaticBody3D = $Coin
@onready var graph = %Graph
@onready var readout: Label = %Readout
@onready var result: Label = %Result
@onready var mode_label: Label = %Mode
@onready var limit_toggle: CheckButton = %Limiter
@onready var limit_input: SpinBox = %SpeedLimit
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
var _contact := false
var _done := false
var _restart := false
var _benchmark := false
var _csv_path := ""
var _csv: FileAccess


func _ready() -> void:
	$Camera.look_at(Vector3(1.45, 1.0, 0.0), Vector3.UP)
	limit_input.min_value = MIN_LIMIT
	limit_input.max_value = MAX_LIMIT
	limit_input.step = 0.1
	limit_input.value = DEFAULT_LIMIT
	for arg in OS.get_cmdline_user_args():
		if arg == "--benchmark":
			_benchmark = true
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
			limit_input.value = float(value)
			limit_toggle.button_pressed = true
		elif arg.begins_with("--csv="):
			_csv_path = arg.trim_prefix("--csv=")
		else:
			_fail("Unknown benchmark option: " + arg)
			return
	restart_button.pressed.connect(_request_restart)
	limit_toggle.toggled.connect(func(enabled: bool): limit_input.editable = enabled and _done)
	_begin()


func _request_restart() -> void:
	if limit_toggle.button_pressed:
		limit_input.apply()
	_restart = true


func _fail(message: String) -> void:
	_done = true
	set_physics_process(false)
	push_error(message)
	get_tree().quit(2)


func _begin() -> void:
	_tick = 0
	_steps = roundi(DURATION * Engine.physics_ticks_per_second)
	_peak = -INF
	_low = INF
	_peak_upward_speed = 0.0
	_run_limit = limit_input.value if limit_toggle.button_pressed else 0.0
	limit_toggle.disabled = true
	limit_input.editable = false
	restart_button.disabled = true
	_contact = false
	_done = false
	_restart = false
	player.freeze = false
	player.position = Vector3.UP
	player.linear_velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	graph.reset_trace(_steps, DURATION)
	var mode := "uncapped Push" if _run_limit == 0.0 else "Push limit %.1f m/s" % _run_limit
	mode_label.text = "Jolt · %d Hz · %s" % [Engine.physics_ticks_per_second, mode]
	result.text = "Reference apex: 2.00 m" if _run_limit == 0.0 else "Limit applies to Push, not gravity."
	if not _csv_path.is_empty():
		_csv = FileAccess.open(_csv_path, FileAccess.WRITE)
		if _csv == null:
			_fail("Cannot open CSV: " + _csv_path)
			return
		_csv.store_csv_line(PackedStringArray(["time_s", "height_m", "vertical_speed_m_s", "force_on_player_y_n"]))


func _bounded_push(raw: Vector3, dt: float) -> Vector3:
	if _run_limit == 0.0 or raw.is_zero_approx():
		return raw
	var direction := raw.normalized()
	var along := player.linear_velocity.dot(direction)
	var u := clampf(along / _run_limit, 0.0, 1.0)
	var fade := (1.0 - u) * (1.0 - u) * (1.0 + 2.0 * u)
	var gravity_drift := -direction.y * gravity * dt
	# The fixed coin has zero inverse mass. Bound the shared impulse using
	# only the player's mobile mass; never slow down external motion.
	var available_speed := maxf(0.0, _run_limit - along - maxf(0.0, gravity_drift))
	return direction * minf(raw.length() * fade, available_speed * player.mass / dt)


func _physics_process(dt: float) -> void:
	if _restart:
		_begin()
	if _done:
		return
	var y := player.position.y
	var time := float(_tick) / Engine.physics_ticks_per_second
	_peak = maxf(_peak, y)
	_low = minf(_low, y)
	_peak_upward_speed = maxf(_peak_upward_speed, player.linear_velocity.y)
	_contact = _contact or player.get_contact_count() != 0
	var d := coin.position - player.position
	var r := d.length()
	var raw := -STRENGTH * d / (maxf(r, EPSILON) * pow(r + DELTA, 2))
	var upward := _bounded_push(raw, dt)
	if _tick == 0:
		_initial_force = raw.y
		_initial_applied = upward.y
	if not _benchmark:
		graph.append_height(y)
		readout.text = "Height %.3f m   Peak %.3f m" % [y, _peak]
	if _csv != null:
		_csv.store_csv_line(PackedStringArray([str(time), str(y), str(player.linear_velocity.y),
			str(upward.y) if _tick < _steps else ""]))
	if _tick == _steps:
		_finish()
		return
	player.apply_central_force(upward)
	_tick += 1


func _finish() -> void:
	_done = true
	player.freeze = true
	if _csv != null:
		_csv.close()
		_csv = null
	limit_toggle.disabled = false
	limit_input.editable = limit_toggle.button_pressed
	restart_button.disabled = false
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
