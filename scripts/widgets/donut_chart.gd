extends Control
## Simple ring chart drawn with CanvasItem.draw_arc. Items: [{ "color": Color, "total": int }]

var _items: Array = []
var _track_color: Color = Color("#E5DED2")
var _thickness: float = 24.0


func _ready() -> void:
	custom_minimum_size = Vector2(0, 190)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_chart(items: Array, track_color: Color) -> void:
	_items = items
	_track_color = track_color
	queue_redraw()


func _draw() -> void:
	var side: float = min(size.x, size.y)
	if side <= 10.0:
		return
	var center := Vector2(size.x * 0.5, size.y * 0.5)
	var radius: float = side * 0.5 - _thickness * 0.5 - 6.0
	var mid_radius: float = radius
	draw_arc(center, mid_radius, 0.0, TAU, 96, _track_color, _thickness, true)
	var total := 0.0
	for it in _items:
		total += float(it.get("total", 0))
	if total <= 0.0:
		return
	var start := -PI / 2.0
	var gap: float = 0.018
	for it in _items:
		var value := float(it.get("total", 0))
		if value <= 0.0:
			continue
		var sweep: float = TAU * value / total
		if sweep <= gap * 2.0:
			# Too small for a visible gap; draw without gaps.
			draw_arc(center, mid_radius, start, start + sweep, max(4, int(sweep * 30.0)), it.get("color", Color.GRAY), _thickness, true)
		else:
			draw_arc(center, mid_radius, start + gap * 0.5, start + sweep - gap * 0.5, max(8, int(sweep * 40.0)), it.get("color", Color.GRAY), _thickness, true)
		start += sweep
