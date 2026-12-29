extends OptionButton
## Touch-friendly OptionButton used by the whole app.
##
## The native OptionButton opens its popup as soon as the pointer goes down. On a scrolling form
## that makes a dropdown pop open merely because a swipe started on it. This subclass puts a
## transparent TapShield over the button:
## - touch/mouse DOWN only records the position; nothing opens;
## - drags bubble to the enclosing ScrollContainer (the OptionButton itself ignores the pointer),
##   so swiping from a dropdown scrolls the page instead of opening it;
## - on RELEASE, the popup opens only if the finger/mouse is still inside the button and has not
##   moved beyond TAP_SLOP. Releasing outside or after a drag does nothing.

const TAP_SLOP := 24.0

var _shield: Control
var _tracking_touch: bool = false
var _tracking_mouse: bool = false
var _touch_index: int = -1
var _drag_distance: float = 0.0
var popup_open_count: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield = Control.new()
	_shield.name = "TapShield"
	_shield.focus_mode = Control.FOCUS_NONE
	_shield.mouse_filter = Control.MOUSE_FILTER_PASS
	_shield.set_meta("touch_edit_shield", true)
	add_child(_shield)
	_shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shield.gui_input.connect(_on_shield_gui_input)


func is_touch_option_button() -> bool:
	return true


func _local_inside(pos: Vector2) -> bool:
	return pos.x >= 0.0 and pos.y >= 0.0 and pos.x <= size.x and pos.y <= size.y


func _on_shield_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			_tracking_touch = true
			_tracking_mouse = false
			_touch_index = st.index
			_drag_distance = 0.0
		elif _tracking_touch and st.index == _touch_index:
			_tracking_touch = false
			_touch_index = -1
			if _local_inside(st.position) and _drag_distance <= TAP_SLOP:
				_open_from_tap()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if _tracking_touch and sd.index == _touch_index:
			_drag_distance += sd.relative.length()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_tracking_mouse = true
			_tracking_touch = false
			_drag_distance = 0.0
		elif _tracking_mouse:
			_tracking_mouse = false
			if _local_inside(mb.position) and _drag_distance <= TAP_SLOP:
				_open_from_tap()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _tracking_mouse:
			_drag_distance += mm.relative.length()


func _open_from_tap() -> void:
	if disabled or not is_visible_in_tree():
		return
	popup_open_count += 1
	show_popup()
