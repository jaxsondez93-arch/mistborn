extends RefCounted

const BAR_WIDTH := 190.0
const BAR_HEIGHT := 12.0
const PAD := 12.0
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


func attach(parent: Control) -> void:
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	_root = PanelContainer.new()
	_root.name = "SandboxHUD"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_root.position = Vector2(PAD, PAD)
	_root.custom_minimum_size = Vector2(232.0, 0.0)
	_root.add_theme_stylebox_override("panel", _panel_style())
	parent.add_child(_root)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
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


func update(snapshot: Dictionary) -> void:
	if _root == null or not is_instance_valid(_root):
		return
	var reserve_max := maxf(float(snapshot.get("reserve_max", 0.0)), 0.0)
	_set_bar(_hp_bar, "HP", float(snapshot.get("hp", 0.0)), 100.0)
	_set_bar(_stamina_bar, "STAMINA", float(snapshot.get("stamina", 0.0)), 100.0)
	_set_bar(_steel_bar, "STEEL", float(snapshot.get("steel", 0.0)), reserve_max)
	_set_bar(_iron_bar, "IRON", float(snapshot.get("iron", 0.0)), reserve_max)
	_target.text = "Target: %s" % str(snapshot.get("target_label", "—"))
	_status.text = "%s · %s\n%.1f m/s · %.1f N · %.2f g (burn)" % [
		str(snapshot.get("burn_label", "Idle")),
		"Reserve limit: %.0f" % reserve_max,
		float(snapshot.get("velocity_m_s", 0.0)),
		float(snapshot.get("force_n", 0.0)),
		float(snapshot.get("g", 9.81)),
	]
	_recording.text = "● RECORDING" if bool(snapshot.get("recording", false)) else ""


static func guide_text() -> String:
	return "CONTROLS\n\n" + \
		"H or F1 — open this guide. Start / Back — guide on a controller.\n" + \
		"WASD, left stick, or D-pad — move. Shift / LB — sprint.\n" + \
		"E / A / RB — jump. Space / X — push; F / Y — pull. Push and pull toggle independently.\n" + \
		"RT — hover push; LT — hover pull. Triggers are momentary and may be held together.\n" + \
		"Arrows / right stick — orbit and zoom; Q / R3 — reset camera.\n" + \
		"R / B — reset the sandbox. C / left-stick click — flare. F5 — reload tuning.\n" + \
		"V — drink vial (keyboard). Combos: sprint + jump; jump + burn; both burns for hover near anchors.\n\n" + \
		"Bars show HP, movement stamina, and independent metal reserves. Flare: 1.75× force, 3× reserve use. The N and g readouts are commanded burn force and acceleration relative to configured gravity, not contact or injury measurements."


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
	label.custom_minimum_size.x = 62.0
	label.add_theme_color_override("font_color", TEXT_COLOR)
	row.add_child(label)
	row.add_child(bar)
	parent.add_child(row)
	return bar


func _set_bar(bar: ProgressBar, title: String, value: float, maximum: float) -> void:
	var safe_max := maxf(maximum, 0.0)
	bar.max_value = safe_max if safe_max > 0.0 else 1.0
	bar.value = clampf(value, 0.0, safe_max)
	var label := bar.get_parent().get_child(0) as Label
	label.text = "%s  %.0f/%.0f" % [title, clampf(value, 0.0, safe_max), safe_max]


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
