extends Control

const INK := Color(0.83, 0.88, 0.91)
const GRID := Color(0.26, 0.33, 0.39)
const TRACE := Color(0.34, 0.85, 0.91)
const COIN_TRACE := Color(0.94, 0.72, 0.36)
const TARGET := Color(0.80, 0.61, 0.33)

var _heights := PackedFloat32Array()
var _coin_heights := PackedFloat32Array()
var _sample_steps := 1
var _seconds := 4.0
var _ceiling := 2.2
var _reference := NAN


func reset_trace(steps: int, seconds: float, reference: float) -> void:
	_heights.clear()
	_coin_heights.clear()
	_sample_steps = steps
	_seconds = seconds
	_ceiling = 2.2
	_reference = reference
	queue_redraw()


func append_height(height: float, coin_height: float = NAN) -> void:
	_heights.append(height)
	if not is_nan(coin_height):
		_coin_heights.append(coin_height)
		height = maxf(height, coin_height)
	if height > _ceiling:
		_ceiling = height * 1.08
	queue_redraw()


func _draw() -> void:
	var plot := Rect2(Vector2(42, 14), size - Vector2(54, 40))
	if not plot.has_area():
		return
	var font := ThemeDB.fallback_font
	draw_rect(plot, Color(0.07, 0.10, 0.13))
	for height in range(int(_ceiling) + 1):
		var y := plot.end.y - plot.size.y * height / _ceiling
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), GRID, 1.0)
		draw_string(font, Vector2(3, y + 5), "%d m" % int(height), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	for tick in range(5):
		var x := lerpf(plot.position.x, plot.end.x, tick / 4.0)
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), GRID, 1.0)
		draw_string(font, Vector2(x - 6, plot.end.y + 18), "%s s" % str(_seconds * tick / 4.0),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	if not is_nan(_reference):
		var y := plot.end.y - plot.size.y * _reference / _ceiling
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), TARGET, 1.0)
	_draw_trace(plot, _heights, TRACE)
	_draw_trace(plot, _coin_heights, COIN_TRACE)


func _draw_trace(plot: Rect2, heights: PackedFloat32Array, trace_color: Color) -> void:
	if heights.size() < 2:
		return
	var points := PackedVector2Array()
	points.resize(heights.size())
	var dx := plot.size.x / _sample_steps
	var dy := plot.size.y / _ceiling
	for i in range(heights.size()):
		points[i] = Vector2(plot.position.x + i * dx, plot.end.y - heights[i] * dy)
	draw_polyline(points, trace_color, 2.0, true)
