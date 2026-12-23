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
const COIN_FLOOR_HEIGHT := 0.025
const COIN_AIR_HEIGHT := 0.65
const FADE_START := 0.75
const CONTACT_RECOVERY_S := 0.05
const SETTLE_S := 0.15

enum Setup { ANCHOR, AIR, FLOOR }
const SETUP_NAMES := ["Fixed anchor", "Loose coin · airborne", "Loose coin · on floor"]
const SETUP_KEYS := ["anchor", "air", "floor"]

@onready var player: RigidBody3D = $Player
@onready var anchor: StaticBody3D = $Coin
@onready var loose_coin: RigidBody3D = $LooseCoin
@onready var floor_body: StaticBody3D = $Floor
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
var _setup := Setup.ANCHOR
var _settle_ticks := 0
var _first_floor_time := -1.0
var _coin_low := INF
var _peak_coin_speed := 0.0
var _peak_air_relative_speed := 0.0
var _initial_player_velocity := 0.0
var _initial_coin_velocity := 0.0
var _first_step_pair_residual := 0.0
var _recovery_force := Vector3.ZERO
var _last_force := Vector3.ZERO


func _ready() -> void:
	$Camera.look_at(Vector3(1.45, 1.0, 0.0), Vector3.UP)
	limit_input.min_value = MIN_LIMIT
	limit_input.max_value = MAX_LIMIT
	limit_input.step = 0.1
	limit_input.value = DEFAULT_LIMIT
	for name_text in SETUP_NAMES:
		setup_input.add_item(name_text)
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
		elif arg.begins_with("--setup="):
			var selection := SETUP_KEYS.find(arg.trim_prefix("--setup="))
			if selection < 0:
				_fail("Expected --setup=anchor, air, or floor")
				return
			setup_input.select(selection)
		elif arg.begins_with("--csv="):
			_csv_path = arg.trim_prefix("--csv=")
		else:
			_fail("Unknown benchmark option: " + arg)
			return
	restart_button.pressed.connect(_request_restart)
	limit_toggle.toggled.connect(func(_enabled: bool): _update_controls())
	setup_input.item_selected.connect(func(_index: int): _update_controls())
	_begin()


func _request_restart() -> void:
	if limit_input.editable:
		limit_input.apply()
	_restart = true


func _update_controls() -> void:
	var loose_selected := setup_input.selected != Setup.ANCHOR
	setup_input.disabled = not _done
	restart_button.disabled = not _done
	limit_toggle.visible = not loose_selected
	limit_toggle.disabled = not _done
	loose_limit_label.visible = loose_selected
	limit_input.editable = _done and (loose_selected or limit_toggle.button_pressed)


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
	_setup = setup_input.selected as Setup
	var has_loose := _setup != Setup.ANCHOR
	_run_limit = limit_input.value if has_loose or limit_toggle.button_pressed else 0.0
	_settle_ticks = ceili(SETTLE_S * Engine.physics_ticks_per_second) if _setup == Setup.FLOOR else 0
	_first_floor_time = -1.0
	_coin_low = INF
	_peak_coin_speed = 0.0
	_peak_air_relative_speed = 0.0
	_first_step_pair_residual = 0.0
	_recovery_force = Vector3.ZERO
	_last_force = Vector3.ZERO
	_contact = false
	_done = false
	_restart = false
	player.freeze = _settle_ticks > 0
	player.position = Vector3.UP
	player.linear_velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	anchor.visible = not has_loose
	anchor_shape.disabled = has_loose
	loose_coin.visible = has_loose
	loose_shape.disabled = not has_loose
	loose_coin.freeze = not has_loose
	var coin_y := COIN_AIR_HEIGHT if _setup == Setup.AIR else COIN_FLOOR_HEIGHT
	loose_coin.position = Vector3(0.0, coin_y, 0.0)
	loose_coin.linear_velocity = Vector3.ZERO
	loose_coin.reset_physics_interpolation()
	graph.reset_trace(_steps, DURATION)
	coin_readout.visible = has_loose
	coin_readout.text = "Coin height —   Speed —"
	var mode := "uncapped Push" if _run_limit == 0.0 else "Push limit %.1f m/s" % _run_limit
	mode_label.text = "%s · %d Hz · %s" % [SETUP_NAMES[_setup], Engine.physics_ticks_per_second, mode]
	result.text = "Settling coin…" if _settle_ticks > 0 else \
		("Reference apex: 2.00 m" if _run_limit == 0.0 else "Limit applies to Push, not gravity.")
	_update_controls()
	if not _csv_path.is_empty():
		_csv = FileAccess.open(_csv_path, FileAccess.WRITE)
		if _csv == null:
			_fail("Cannot open CSV: " + _csv_path)
			return
		_csv.store_csv_line(PackedStringArray(["time_s", "height_m", "vertical_speed_m_s", "force_on_player_y_n",
			"coin_height_m", "coin_vertical_speed_m_s", "coin_on_floor"]))


func _coin_touches_floor() -> bool:
	return loose_coin.position.y <= COIN_FLOOR_HEIGHT + 0.02 and loose_coin.get_contact_count() > 0 \
		and floor_body in loose_coin.get_colliding_bodies()


func _bounded_push(raw: Vector3, coin_velocity: Vector3, on_floor: bool, time: float, dt: float) -> Vector3:
	if _run_limit == 0.0 or raw.is_zero_approx():
		return raw
	var direction := raw.normalized()
	var along := (player.linear_velocity - coin_velocity).dot(direction)
	var magnitude := raw.length()
	var u := clampf((along / _run_limit - FADE_START) / (1.0 - FADE_START), 0.0, 1.0)
	var faded := magnitude * (1.0 - u) * (1.0 - u) * (1.0 + 2.0 * u)
	var floor_supported := on_floor and direction.y > 0.0 and coin_velocity.y < 0.01
	if floor_supported and _first_floor_time > 0.0 and _recovery_force.dot(direction) >= 0.0:
		var progress := clampf((time - _first_floor_time) / CONTACT_RECOVERY_S, 0.0, 1.0)
		faded = lerpf(minf(faded, _recovery_force.length()), faded, smoothstep(0.0, 1.0, progress))
	# The solver carries downward load when there is real floor contact.
	# Still apply the opposite force to the rigid coin; never pin it for a Push.
	var coin_mobile := _setup != Setup.ANCHOR and not floor_supported
	var inverse_sum := 1.0 / player.mass + (1.0 / loose_coin.mass if coin_mobile else 0.0)
	var gravity_drift := 0.0 if coin_mobile else -direction.y * gravity * dt
	var available_speed := maxf(0.0, _run_limit - along - maxf(0.0, gravity_drift))
	var applied := minf(faded, available_speed / (inverse_sum * dt))
	return raw if applied == magnitude else direction * applied


func _physics_process(dt: float) -> void:
	if _restart:
		_begin()
	if _done:
		return
	var has_loose := _setup != Setup.ANCHOR
	var on_floor := has_loose and _coin_touches_floor()
	if _settle_ticks > 0:
		_settle_ticks -= 1
		if _settle_ticks > 0:
			return
		player.freeze = false
		result.text = "Limit applies to Push, not gravity."
	var y := player.position.y
	var time := float(_tick) / Engine.physics_ticks_per_second
	var target_position := loose_coin.position if has_loose else anchor.position
	var coin_velocity := loose_coin.linear_velocity if has_loose else Vector3.ZERO
	if on_floor and _first_floor_time < 0.0:
		_first_floor_time = time
		_recovery_force = _last_force if _tick > 0 else Vector3.ZERO
	if has_loose:
		_coin_low = minf(_coin_low, target_position.y)
		_peak_coin_speed = maxf(_peak_coin_speed, coin_velocity.length())
		if _first_floor_time < 0.0:
			_peak_air_relative_speed = maxf(_peak_air_relative_speed, (player.linear_velocity - coin_velocity).y)
		if _tick == 1 and _setup == Setup.AIR and not on_floor:
			_first_step_pair_residual = player.mass * (player.linear_velocity.y - _initial_player_velocity + gravity * dt) \
				+ loose_coin.mass * (coin_velocity.y - _initial_coin_velocity + gravity * dt)
	_peak = maxf(_peak, y)
	_low = minf(_low, y)
	_peak_upward_speed = maxf(_peak_upward_speed, player.linear_velocity.y)
	_contact = _contact or player.get_contact_count() != 0
	var d := target_position - player.position
	var r := d.length()
	var raw := -STRENGTH * d / (maxf(r, EPSILON) * pow(r + DELTA, 2))
	var upward := _bounded_push(raw, coin_velocity, on_floor, time, dt)
	if _tick == 0:
		_initial_force = raw.y
		_initial_applied = upward.y
		_initial_player_velocity = player.linear_velocity.y
		_initial_coin_velocity = coin_velocity.y
	if not _benchmark:
		graph.append_height(y, target_position.y if has_loose else NAN)
		readout.text = "Player %.3f m   Peak %.3f m" % [y, _peak]
		if has_loose:
			coin_readout.text = "Coin %.3f m · %.2f m/s peak · %s" % [
				target_position.y, _peak_coin_speed, "On floor" if on_floor else "In air"]
	if _csv != null:
		_csv.store_csv_line(PackedStringArray([str(time), str(y), str(player.linear_velocity.y),
			str(upward.y) if _tick < _steps else "", str(target_position.y), str(coin_velocity.y), str(on_floor)]))
	if _tick == _steps:
		_finish()
		return
	player.apply_central_force(upward)
	if has_loose:
		loose_coin.apply_central_force(-upward)
	_last_force = upward
	_tick += 1


func _finish() -> void:
	_done = true
	player.freeze = true
	loose_coin.freeze = true
	if _csv != null:
		_csv.close()
		_csv = null
	_update_controls()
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
	var passes := _first_floor_time >= 0.0 and _coin_low >= COIN_FLOOR_HEIGHT - 0.02 and not _contact
	if _setup == Setup.AIR:
		passes = passes and _first_floor_time > 0.0 and _initial_applied > 0.0 \
			and _peak_air_relative_speed > 0.0 and _peak_air_relative_speed <= _run_limit + 0.01 \
			and absf(_first_step_pair_residual) < 0.002
	else:
		passes = passes and _first_floor_time == 0.0 and _initial_applied > 0.0 and _peak > 1.001
	result.text = "%s · %s · %.3f m player apex" % ["PASS" if passes else "CHECK",
		("floor contact at %.3f s" % _first_floor_time) if _first_floor_time >= 0.0 else "no floor contact", _peak]
	if _benchmark:
		print("LOOSE_COIN " + JSON.stringify({
			"setup": SETUP_KEYS[_setup], "hz": Engine.physics_ticks_per_second, "steps": _tick,
			"peak_m": _peak, "first_floor_s": _first_floor_time, "minimum_coin_m": _coin_low,
			"peak_coin_m_s": _peak_coin_speed, "peak_air_relative_m_s": _peak_air_relative_speed,
			"initial_applied_n": _initial_applied, "first_step_pair_residual_ns": _first_step_pair_residual,
			"speed_limit_m_s": _run_limit, "player_contact": _contact, "pass": passes,
		}))
		get_tree().quit(0 if passes else 1)
