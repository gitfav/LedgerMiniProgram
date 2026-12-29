extends Control
## Daily amount bar chart drawn with CanvasItem primitives.
## values: Array[float] indexed by day-1; labels drawn sparsely below the baseline.

const UIKit = preload("res://scripts/ui_kit.gd")

var _values: Array = []
var _labels: Array = []
var _bar_color: Color = Color("#2E6B5E")
var _track_color: Color = Color("#EEE9DE")
var _text_color: Color = Color("#8D877B")
var _highlight_index: int = -1
var _highlight_color: Color = Color("#E8835C")
var _max_text: String = ""


func _ready() -> void:
	custom_minimum_size = Vector2(0, 150)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_data(values: Array, labels: Array, bar_color: Color, track_color: Color, text_color: Color, highlight_index: int, highlight_color: Color, max_text: String) -> void:
	_values = values
	_labels = labels
	_bar_color = bar_color
	_track_color = track_color
	_text_color = text_color
	_highlight_index = highlight_index
	_highlight_color = highlight_color
	_max_text = max_text
	queue_redraw()


func _draw() -> void:
	var n: int = _values.size()
	if n <= 0 or size.x <= 10.0:
		return
	var left: float = 4.0
	var right: float = 4.0
	var top: float = 22.0
	var bottom: float = 22.0
	var plot_h: float = size.y - top - bottom
	if plot_h <= 4.0:
		return
	var max_v: float = 0.0
	for v in _values:
		max_v = max(max_v, float(v))
	# baseline
	draw_line(Vector2(left, size.y - bottom), Vector2(size.x - right, size.y - bottom), _track_color, 1.0)
	if _max_text != "" and max_v > 0.0:
		draw_string(UIKit.regular_font(), Vector2(left, 15.0), _max_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, _text_color)
	if max_v <= 0.0:
		draw_string(UIKit.regular_font(), Vector2(left, size.y - bottom - 12.0), "暂无数据", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, _text_color)
		return
	var slot: float = (size.x - left - right) / float(n)
	var bar_w: float = clamp(slot * 0.58, 3.0, 11.0)
	for i in range(n):
		var value: float = float(_values[i])
		if value <= 0.0:
			continue
		var h: float = max(3.0, plot_h * value / max_v)
		var x: float = left + slot * float(i) + (slot - bar_w) * 0.5
		var color: Color = _highlight_color if i == _highlight_index else _bar_color
		draw_rect(Rect2(x, size.y - bottom - h, bar_w, h), color, true)
	# Draw only non-empty labels (sparse for months, every bar for weeks / years)
	for i in range(n):
		var lab: String = str(_labels[i]) if i < _labels.size() else ""
		if lab == "":
			continue
		draw_string(UIKit.regular_font(), Vector2(left + slot * (float(i) + 0.5) - 22.0, size.y - 5.0), lab, HORIZONTAL_ALIGNMENT_CENTER, 44.0, 10, _text_color)
