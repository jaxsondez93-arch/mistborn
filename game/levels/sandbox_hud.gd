extends RefCounted

const TUTORIAL := [
	"MOVE\nLeft stick or D-pad. Hold LB to sprint.\nKeyboard: WASD and Shift.\n\nA / Enter: next",
	"JUMP AND AIM\nA or RB jumps. Right stick moves the camera.\nKeyboard: E and arrow keys.\n\nA / Enter: next",
	"PUSH AND PULL\nX toggles Push. Y toggles Pull.\nKeyboard: Space and F. Blue lines point to metal.\n\nA / Enter: next",
	"LIFT OFF\nJump beside a floor anchor and hold RT to Push.\nLT Pulls. Try both near suitable anchors to hover.\n\nA / Enter: next",
	"START PLAYING\nFollow the gold markers: run, jump, land, then hit a crate with metal.\nB / R resets. Start / H opens the guide. F2 reports an issue.\n\nA / Enter: play",
]
const BAR_WIDTH := 64.0
const BAR_HEIGHT := 8.0
const PAD := 8.0
const PANEL_COLOR := Color(0.025, 0.035, 0.055, 0.82)
const TEXT_COLOR := Color(0.91, 0.94, 0.98, 1.0)
const MUTED_COLOR := Color(0.68, 0.74, 0.82, 1.0)

var _root: Control
var _hp_bar: ProgressBar
var _stamina_bar: ProgressBar
var _steel_bar: ProgressBar
var _iron_bar: ProgressBar
var _status: Label
var _target: Label
var _recording: Label
var _focus_marker: Label
var _forecast: Array[Label] = []


func attach(parent: Control) -> void:
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
		_focus_marker.queue_free()
		for marker in _forecast:
			marker.queue_free()
		_forecast.clear()
	_root = PanelContainer.new()
	_root.name = "SandboxHUD"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_root.position = Vector2(PAD, PAD)
	_root.custom_minimum_size = Vector2(126.0, 0.0)
	_root.add_theme_stylebox_override("panel", _panel_style())
	parent.add_child(_root)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	_root.add_child(column)
	_hp_bar = _make_bar(column, "HP")
	_stamina_bar = _make_bar(column, "STAMINA")
	_steel_bar = _make_bar(column, "STEEL")
	_iron_bar = _make_bar(column, "IRON")

	_target = Label.new()
	_target.add_theme_color_override("font_color", TEXT_COLOR)
	_target.text = "Target: —"
	column.add_child(_target)
	_status = Label.new()
	_status.add_theme_color_override("font_color", MUTED_COLOR)
	column.add_child(_status)
	_recording = Label.new()
	_recording.add_theme_color_override("font_color", Color(1.0, 0.38, 0.31))
	column.add_child(_recording)
	_focus_marker = _make_marker(parent, "◇", Color(1.0, 0.88, 0.53))
	for opacity in [0.8, 0.5]:
		_forecast.append(_make_marker(parent, "◇", Color(0.88, 0.77, 1.0, opacity)))


func update(snapshot: Dictionary) -> void:
	if _root == null or not is_instance_valid(_root):
		return
	var reserve_max := maxf(float(snapshot.get("reserve_max", 0.0)), 0.0)
	_set_bar(_hp_bar, "HP", float(snapshot.get("hp", 0.0)), 100.0)
	_set_bar(_stamina_bar, "STAMINA", float(snapshot.get("stamina", 0.0)), 100.0)
	_set_bar(_steel_bar, "STEEL", float(snapshot.get("steel", 0.0)), reserve_max)
	_set_bar(_iron_bar, "IRON", float(snapshot.get("iron", 0.0)), reserve_max)
	_target.text = "Target: %s" % str(snapshot.get("target_label", "—"))
	_status.text = str(snapshot.get("burn_label", "Idle"))
	_recording.text = "● RECORDING" if bool(snapshot.get("recording", false)) else ""
	_recording.visible = not _recording.text.is_empty()


func _make_marker(parent: Control, glyph: String, color: Color) -> Label:
	var label := Label.new()
	label.text = glyph
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.08))
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_font_size_override("font_size", 22)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.hide()
	parent.add_child(label)
	return label


func _project_marker(label: Label, camera: Camera3D, point: Vector3) -> void:
	if camera.is_position_behind(point):
		label.hide()
		return
	var screen := camera.unproject_position(point)
	var bounds := camera.get_viewport().get_visible_rect().grow(-12.0)
	label.visible = bounds.has_point(screen)
	if label.visible:
		label.position = screen - label.get_minimum_size() * 0.5


func show_focus(camera: Camera3D, target: RigidBody3D, forecast_body: RigidBody3D) -> void:
	if target == null:
		_focus_marker.hide()
	else:
		_project_marker(_focus_marker, camera, target.global_position)
	for index in _forecast.size():
		if forecast_body == null:
			_forecast[index].hide()
		else:
			var seconds := 0.16 * (index + 1)
			_project_marker(_forecast[index], camera,
				forecast_body.global_position + forecast_body.linear_velocity * seconds)


static func guide_text() -> String:
	return "QUICK START · Try each step in the arena\n\n" + \
		"1. MOVE — Left stick / D-pad / WASD. Hold LB / Shift to sprint.\n" + \
		"2. JUMP — A / RB / E. Try jumping while sprinting.\n" + \
		"3. AIM — Right stick / arrows move the camera. Aim at a loose coin.\n" + \
		"    Blue lines show metal; the gold diamond marks your main target.\n" + \
		"4. PUSH — Tap X / Space once to shove the coin, then again to stop.\n" + \
		"5. PULL — Tap Y / F once to draw metal in, then again to stop.\n" + \
		"6. LIFT — Aim down at a floor anchor. Jump, then hold RT to push off.\n" + \
		"    LT pulls while held. Try both triggers near suitable anchors to hover.\n" + \
		"7. RESET — B / R restarts the sandbox and respawns you.\n\n" + \
		"MORE BUTTONS\n" + \
		"Start / Back / H / F1: open or close this guide. R3 / Q: reset camera.\n" + \
		"F2: type and send a playtest report using the keyboard.\n" + \
		"L3 / C: toggle flare (more force, faster metal use). V: refill metal.\n" + \
		"G: briefly slow time; purple marks project motion. F5: reload tuning.\n\n" + \
		"Watch your HP, sprint stamina, and separate Steel and Iron bars."


func _make_bar(parent: VBoxContainer, label_text: String) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.show_percentage = false
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_theme_stylebox_override("background", _bar_style(Color(0.14, 0.17, 0.22, 1.0)))
	bar.add_theme_stylebox_override("fill", _bar_style(Color(0.28, 0.72, 0.92, 1.0)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.text = label_text
	label.add_theme_font_size_override("font_size", 12)
	label.custom_minimum_size.x = 52.0
	label.add_theme_color_override("font_color", TEXT_COLOR)
	row.add_child(label)
	row.add_child(bar)
	parent.add_child(row)
	return bar


func _set_bar(bar: ProgressBar, title: String, value: float, maximum: float) -> void:
	var safe_max := maxf(maximum, 0.0)
	bar.max_value = safe_max if safe_max > 0.0 else 1.0
	bar.value = clampf(value, 0.0, safe_max)
	bar.tooltip_text = "%s  %.0f/%.0f" % [title, bar.value, safe_max]


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.border_color = Color(0.34, 0.42, 0.52, 0.72)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = PAD
	style.content_margin_right = PAD
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(3)
	return style
