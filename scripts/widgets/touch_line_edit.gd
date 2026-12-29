extends LineEdit
## Touch-friendly LineEdit used by the whole app.
##
## Touch/mouse behaviour:
## - Pressing an unfocused field does NOT focus it and does NOT show the soft keyboard.
## - A transparent "TapShield" lets press/drag events bubble to the parent ScrollContainer, so a
##   swipe that starts on a text box scrolls the page (the LineEdit itself ignores the pointer).
## - On finger/mouse release the shield checks: still inside the box and barely moved? Then it
##   grabs focus and explicitly asks DisplayServer to show the virtual keyboard. Dragged away or
##   scrolled? Nothing happens - no stray keyboard.
## - While the field is focused and being edited, the shield is disabled so caret placement and
##   text selection work natively.
## - Keyboard visibility is controlled manually: `virtual_keyboard_enabled` / `show_on_focus` are
##   off, so Godot never pops the keyboard on focus by itself.

const TAP_SLOP := 24.0

var _shield: Control
var _tracking_touch: bool = false
var _tracking_mouse: bool = false
var _touch_index: int = -1
var _drag_distance: float = 0.0
var _kb_shown_at: int = -1
var _kb_seen_visible: bool = false
var _direct_edit: bool = false
var _tap_arm_pending: bool = false
# Test/observability hook: counts explicit keyboard show requests made by tap-release activation.
var keyboard_show_count: int = 0


func _ready() -> void:
	focus_mode = Control.FOCUS_CLICK
	virtual_keyboard_enabled = false
	virtual_keyboard_show_on_focus = false
	_shield = Control.new()
	_shield.name = "TapShield"
	_shield.focus_mode = Control.FOCUS_NONE
	_shield.mouse_filter = Control.MOUSE_FILTER_PASS
	_shield.set_meta("touch_edit_shield", true)
	add_child(_shield)
	_shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shield.gui_input.connect(_on_shield_gui_input)
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)
	_set_direct_edit(false)
	set_process(false)


func is_touch_line_edit() -> bool:
	return true


func _local_inside(pos: Vector2) -> bool:
	return pos.x >= 0.0 and pos.y >= 0.0 and pos.x <= size.x and pos.y <= size.y


func _on_shield_gui_input(event: InputEvent) -> void:
	# ScreenTouch / ScreenDrag and (on desktop) mouse events arrive here. We never accept_event(),
	# so touches keep bubbling to the enclosing ScrollContainer for drag-scrolling.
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
				_activate_from_tap()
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
				_activate_from_tap()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _tracking_mouse:
			_drag_distance += mm.relative.length()


func _activate_from_tap() -> void:
	if not is_visible_in_tree() or not editable:
		return
	if not has_focus():
		_tap_arm_pending = true
		grab_focus()
		_tap_arm_pending = false
	else:
		_set_direct_edit(true)
	# Put the caret at the end when entering edit mode from a tap; once focused, further taps
	# are handled natively by LineEdit and can place the caret / select text as usual.
	caret_column = text.length()
	_show_virtual_keyboard()


func _show_virtual_keyboard() -> void:
	_kb_shown_at = Time.get_ticks_msec()
	_kb_seen_visible = false
	keyboard_show_count += 1
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		var limit: int = max_length if max_length > 0 else -1
		DisplayServer.virtual_keyboard_show(text, Rect2(get_screen_position(), size), _display_keyboard_type(), limit, caret_column, caret_column)
	set_process(true)


func _display_keyboard_type() -> DisplayServer.VirtualKeyboardType:
	# LineEdit and DisplayServer expose parallel enums with identical values; convert explicitly so
	# the typed DisplayServer call is satisfied.
	match virtual_keyboard_type:
		LineEdit.KEYBOARD_TYPE_MULTILINE:
			return DisplayServer.KEYBOARD_TYPE_MULTILINE
		LineEdit.KEYBOARD_TYPE_NUMBER:
			return DisplayServer.KEYBOARD_TYPE_NUMBER
		LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL:
			return DisplayServer.KEYBOARD_TYPE_NUMBER_DECIMAL
		LineEdit.KEYBOARD_TYPE_PHONE:
			return DisplayServer.KEYBOARD_TYPE_PHONE
		LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS:
			return DisplayServer.KEYBOARD_TYPE_EMAIL_ADDRESS
		LineEdit.KEYBOARD_TYPE_PASSWORD:
			return DisplayServer.KEYBOARD_TYPE_PASSWORD
		LineEdit.KEYBOARD_TYPE_URL:
			return DisplayServer.KEYBOARD_TYPE_URL
		_:
			return DisplayServer.KEYBOARD_TYPE_DEFAULT


func _hide_virtual_keyboard() -> void:
	_kb_shown_at = -1
	_kb_seen_visible = false
	set_process(false)
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()


func _set_direct_edit(direct: bool) -> void:
	_direct_edit = direct
	_tracking_touch = false
	_tracking_mouse = false
	_touch_index = -1
	mouse_filter = Control.MOUSE_FILTER_STOP if direct else Control.MOUSE_FILTER_IGNORE
	if _shield != null:
		_shield.mouse_filter = Control.MOUSE_FILTER_IGNORE if direct else Control.MOUSE_FILTER_PASS


func _on_focus_entered() -> void:
	# Only a tap-release activation (or a field whose keyboard is already open) gets direct edit
	# mode immediately. Programmatic / keyboard focus keeps the tap shield armed, so the next
	# tap-release inside will explicitly request the soft keyboard.
	_set_direct_edit(_tap_arm_pending or _kb_shown_at >= 0)


func _on_focus_exited() -> void:
	_set_direct_edit(false)
	_hide_virtual_keyboard()


func _process(_delta: float) -> void:
	# The system back button can hide the soft keyboard while the LineEdit keeps focus. When that
	# happens, re-arm the tap shield so the next tap-release inside the field opens the keyboard
	# again (instead of requiring the user to tap some other field first).
	if not has_focus() or not _direct_edit:
		return
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return
	if _kb_shown_at < 0:
		return
	if DisplayServer.virtual_keyboard_get_height() > 0:
		_kb_seen_visible = true
	elif _kb_seen_visible and Time.get_ticks_msec() - _kb_shown_at > 200:
		_kb_shown_at = -1
		_kb_seen_visible = false
		_set_direct_edit(false)


func _exit_tree() -> void:
	# If the page/modal is rebuilt or closed while the field is focused, never leave the keyboard up.
	if _kb_shown_at >= 0 and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
