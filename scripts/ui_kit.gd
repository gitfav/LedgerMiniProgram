extends RefCounted
## Shared visual language for XiaoZhangBen. Builds a Theme and small styled widgets at runtime
## so the whole UI can switch between light and dark palettes instantly.

const FONT_IDS := ["system", "sans", "serif", "wengkai"]
const TouchLineEdit = preload("res://scripts/widgets/touch_line_edit.gd")
const FONT_LABELS := {"system": "系统默认", "sans": "思源黑体", "serif": "思源宋体", "wengkai": "霞鹜文楷"}
const FONT_PATHS := {
	"sans": "res://assets/fonts/NotoSansSC-Regular.res",
	"serif": "res://assets/fonts/NotoSerifSC-Regular.res",
	"wengkai": "res://assets/fonts/LXGWWenKai-Regular.res",
}

static var _font_id: String = "system"
static var _regular_font: Font
static var _bold_font: FontVariation
static var _system_font: SystemFont


static func set_font_family(id: String) -> void:
	if id != "system" and not FONT_PATHS.has(id):
		id = "system"
	if _font_id == id and _regular_font != null:
		return
	_font_id = id
	_regular_font = null
	_bold_font = null


static func get_font_id() -> String:
	return _font_id


static func regular_font() -> Font:
	if _regular_font != null:
		return _regular_font
	if _font_id == "system" or not FONT_PATHS.has(_font_id):
		if _system_font == null:
			_system_font = SystemFont.new()
			_system_font.font_names = PackedStringArray(["sans-serif"])
			_system_font.allow_system_fallback = true
			_system_font.font_weight = 400
			_system_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_regular_font = _system_font
	else:
		_regular_font = load(str(FONT_PATHS[_font_id]))
		if _regular_font == null:
			_font_id = "system"
			return regular_font()
	return _regular_font


static func bold_font() -> Font:
	if _bold_font == null:
		_bold_font = FontVariation.new()
		_bold_font.base_font = regular_font()
		_bold_font.variation_embolden = 0.6
	return _bold_font


static func palette(dark: bool) -> Dictionary:
	if dark:
		return {
			"dark": true,
			"bg": Color("#141817"),
			"surface": Color("#1E2623"),
			"surface_alt": Color("#29332F"),
			"surface_high": Color("#33403B"),
			"text": Color("#ECEFEA"),
			"muted": Color("#97A49D"),
			"primary": Color("#68C2A6"),
			"on_primary": Color("#0E1F1A"),
			"expense": Color("#F0836A"),
			"income": Color("#5DC79E"),
			"border": Color("#34423C"),
			"scrim": Color(0, 0, 0, 0.62),
			"shadow": Color(0, 0, 0, 0.35),
		}
	return {
		"dark": false,
		"bg": Color("#F4F1E9"),
		"surface": Color("#FFFFFF"),
		"surface_alt": Color("#EEE9DE"),
		"surface_high": Color("#E5DED0"),
		"text": Color("#2C2A26"),
		"muted": Color("#8D877B"),
		"primary": Color("#2E6B5E"),
		"on_primary": Color("#FFFFFF"),
		"expense": Color("#D9644A"),
		"income": Color("#2E8B6E"),
		"border": Color("#E5DED2"),
		"scrim": Color(0.12, 0.11, 0.09, 0.48),
		"shadow": Color(0.2, 0.18, 0.14, 0.18),
	}


static func hex_color(value: String, fallback: Color = Color("#9B958A")) -> Color:
	if value != "" and Color.html_is_valid(value):
		return Color(value)
	return fallback


static func box(bg: Color, radius: int = 14, border: Color = Color(0, 0, 0, 0), border_w: int = 0, pad_h: float = 14.0, pad_v: float = 10.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = border_w
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.anti_aliasing = true
	return sb


static func flat_box(bg: Color, pad_h: float = 0.0, pad_v: float = 0.0) -> StyleBoxEmpty:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func _arrow_icon(c: Color) -> ImageTexture:
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(4, 10):
		var half := y - 4
		for x in range(3 + half, 11 - half):
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


static func make_theme(p: Dictionary) -> Theme:
	var t := Theme.new()
	t.default_font = regular_font()
	t.default_font_size = 17
	t.set_color("font_color", "Label", p.text)
	t.set_font_size("font_size", "Label", 17)

	# Buttons (default secondary look)
	t.set_stylebox("normal", "Button", box(p.surface_alt, 14, p.border, 1, 14, 10))
	t.set_stylebox("hover", "Button", box(p.surface_high, 14, p.border, 1, 14, 10))
	t.set_stylebox("pressed", "Button", box(p.primary.darkened(0.08), 14, Color(0, 0, 0, 0), 0, 14, 10))
	t.set_stylebox("disabled", "Button", box(p.surface_alt, 14, Color(0, 0, 0, 0), 0, 14, 10))
	t.set_stylebox("focus", "Button", flat_box(Color(0, 0, 0, 0)))
	t.set_color("font_color", "Button", p.text)
	t.set_color("font_hover_color", "Button", p.text)
	t.set_color("font_pressed_color", "Button", p.on_primary)
	t.set_color("font_hover_pressed_color", "Button", p.on_primary)
	t.set_color("font_focus_color", "Button", p.text)
	t.set_color("font_disabled_color", "Button", Color(p.muted, 0.55))
	t.set_font_size("font_size", "Button", 17)

	# OptionButton inherits Button look for its main body
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		t.set_stylebox(state, "OptionButton", t.get_stylebox(state, "Button"))
	t.set_color("font_color", "OptionButton", p.text)
	t.set_color("font_hover_color", "OptionButton", p.text)
	t.set_color("font_pressed_color", "OptionButton", p.text)
	t.set_color("font_focus_color", "OptionButton", p.text)
	t.set_font_size("font_size", "OptionButton", 16)
	t.set_constant("arrow_margin", "OptionButton", 10)
	t.set_icon("arrow", "OptionButton", _arrow_icon(p.muted))

	# LineEdit
	t.set_stylebox("normal", "LineEdit", box(p.surface_alt, 12, p.border, 1, 12, 8))
	t.set_stylebox("focus", "LineEdit", box(p.surface, 12, p.primary, 2, 12, 8))
	t.set_stylebox("read_only", "LineEdit", box(p.surface_alt, 12, Color(0, 0, 0, 0), 0, 12, 8))
	t.set_color("font_color", "LineEdit", p.text)
	t.set_color("font_placeholder_color", "LineEdit", Color(p.muted, 0.72))
	t.set_color("font_uneditable_color", "LineEdit", p.muted)
	t.set_color("caret_color", "LineEdit", p.primary)
	t.set_color("selection_color", "LineEdit", Color(p.primary, 0.28))
	t.set_font_size("font_size", "LineEdit", 17)

	# PopupMenu for OptionButton lists
	t.set_stylebox("panel", "PopupMenu", box(p.surface, 12, p.border, 1, 8, 8))
	t.set_stylebox("hover", "PopupMenu", box(p.primary, 8, Color(0, 0, 0, 0), 0, 10, 6))
	t.set_color("font_color", "PopupMenu", p.text)
	t.set_color("font_hover_color", "PopupMenu", p.on_primary)
	t.set_color("font_disabled_color", "PopupMenu", p.muted)
	t.set_font_size("font_size", "PopupMenu", 17)
	t.set_constant("v_separation", "PopupMenu", 8)

	# PanelContainer defaults to card surface
	t.set_stylebox("panel", "PanelContainer", box(p.surface, 18, p.border, 1, 0, 0))
	return t


static func style_button(btn: Button, p: Dictionary, bg: Color, fg: Color, font_size: int = 17, radius: int = 14, bold: bool = false, border: Color = Color(0, 0, 0, 0), border_w: int = 0, pad_h: float = 14.0, pad_v: float = 10.0) -> Button:
	var hover_bg := bg.lightened(0.06) if p.dark else bg.darkened(0.04)
	var pressed_bg := bg.darkened(0.1) if not p.dark else bg.lightened(0.12)
	btn.add_theme_stylebox_override("normal", box(bg, radius, border, border_w, pad_h, pad_v))
	btn.add_theme_stylebox_override("hover", box(hover_bg, radius, border, border_w, pad_h, pad_v))
	btn.add_theme_stylebox_override("pressed", box(pressed_bg, radius, border, border_w, pad_h, pad_v))
	btn.add_theme_stylebox_override("disabled", box(Color(bg, 0.4), radius, border, border_w, pad_h, pad_v))
	btn.add_theme_stylebox_override("focus", flat_box(Color(0, 0, 0, 0)))
	for cname in ["font_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		btn.add_theme_color_override(cname, fg)
	btn.add_theme_color_override("font_pressed_color", fg)
	btn.add_theme_color_override("font_disabled_color", Color(fg, 0.5))
	btn.add_theme_font_size_override("font_size", font_size)
	if bold:
		btn.add_theme_font_override("font", bold_font())
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return btn


static func make_button(text: String, p: Dictionary, bg: Color, fg: Color, font_size: int = 17, radius: int = 14, bold: bool = false, min_height: float = 48.0, border: Color = Color(0, 0, 0, 0), border_w: int = 0) -> Button:
	var btn := Button.new()
	btn.text = text
	style_button(btn, p, bg, fg, font_size, radius, bold, border, border_w)
	btn.custom_minimum_size = Vector2(0, min_height)
	return btn


static func primary_button(text: String, p: Dictionary, font_size: int = 17, min_height: float = 50.0, bold: bool = true) -> Button:
	return make_button(text, p, p.primary, p.on_primary, font_size, 14, bold, min_height)


static func secondary_button(text: String, p: Dictionary, font_size: int = 16, min_height: float = 46.0) -> Button:
	return make_button(text, p, p.surface_alt, p.text, font_size, 12, false, min_height, p.border, 1)


static func danger_button(text: String, p: Dictionary, font_size: int = 16, min_height: float = 46.0, filled: bool = false) -> Button:
	if filled:
		return make_button(text, p, p.expense, Color("#FFFFFF"), font_size, 12, true, min_height)
	return make_button(text, p, p.surface_alt, p.expense, font_size, 12, false, min_height, Color(p.expense, 0.4), 1)


static func ghost_button(text: String, p: Dictionary, font_size: int = 15, fg: Color = Color(0, 0, 0, 0), min_height: float = 36.0) -> Button:
	var color: Color = fg if fg.a > 0.0 else p.primary
	var btn := Button.new()
	btn.text = text
	style_button(btn, p, Color(0, 0, 0, 0), color, font_size, 10, false, Color(0, 0, 0, 0), 0, 8, 6)
	btn.add_theme_stylebox_override("hover", box(Color(color, 0.10), 10, Color(0, 0, 0, 0), 0, 8, 6))
	btn.add_theme_stylebox_override("pressed", box(Color(color, 0.18), 10, Color(0, 0, 0, 0), 0, 8, 6))
	btn.custom_minimum_size = Vector2(0, min_height)
	return btn


static func make_label(text: String, p: Dictionary, size: int = 17, color: Color = Color(0, 0, 0, 0), bold: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color if color.a > 0.0 else p.text)
	if bold:
		lbl.add_theme_font_override("font", bold_font())
	return lbl


static func make_line_edit(p: Dictionary, placeholder: String = "", size: int = 17) -> LineEdit:
	var edit := TouchLineEdit.new()
	edit.placeholder_text = placeholder
	edit.add_theme_font_size_override("font_size", size)
	edit.custom_minimum_size = Vector2(0, 48)
	edit.clear_button_enabled = false
	return edit


static func apply_panel(panel: PanelContainer, p: Dictionary, bg: Color = Color(0, 0, 0, 0), radius: int = 18, border: Color = Color(0, 0, 0, 0), border_w: int = 1, pad_h: float = 16.0, pad_v: float = 16.0) -> PanelContainer:
	panel.add_theme_stylebox_override("panel", box(bg if bg.a > 0.0 else p.surface, radius, border if border.a > 0.0 else p.border, border_w, pad_h, pad_v))
	return panel


static func card(p: Dictionary, pad_h: float = 16.0, pad_v: float = 16.0) -> PanelContainer:
	var panel := PanelContainer.new()
	apply_panel(panel, p, p.surface, 18, p.border, 1, pad_h, pad_v)
	return panel


static func spacer(height: float = 8.0, expand: bool = false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	if expand:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func hspacer(expand: bool = true) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 0)
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func glyph_circle(glyph: String, color: Color, diameter: float = 38.0, font_size: int = 17) -> PanelContainer:
	var circle := PanelContainer.new()
	var sb := box(color, int(diameter / 2.0), Color(0, 0, 0, 0), 0, 0, 0)
	circle.add_theme_stylebox_override("panel", sb)
	circle.custom_minimum_size = Vector2(diameter, diameter)
	circle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := Label.new()
	lbl.text = glyph if glyph != "" else "?"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_font_override("font", bold_font())
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	circle.add_child(lbl)
	return circle


static func diverging_rule(p: Dictionary) -> ColorRect:
	var r := ColorRect.new()
	r.color = p.border
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Adds a non-interactive HBox inside a Button so it can act as a rich list row.
static func button_content(btn: Button, p: Dictionary, pad_h: float = 14.0, pad_v: float = 10.0) -> HBoxContainer:
	btn.clip_contents = false
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", int(pad_h))
	margin.add_theme_constant_override("margin_right", int(pad_h))
	margin.add_theme_constant_override("margin_top", int(pad_v))
	margin.add_theme_constant_override("margin_bottom", int(pad_v))
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	return row


## Makes a ScrollContainer respond to touch/mouse drags that start on top of its content.
## Non-interactive decorations ignore the pointer so gestures fall through to the ScrollContainer;
## buttons and text inputs use MOUSE_FILTER_PASS so clicks/typing still work while unhandled
## touch-drag events bubble up to the ScrollContainer.
static func make_scroll_drag_friendly(scroll: ScrollContainer, deadzone: int = 6) -> void:
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.scroll_deadzone = deadzone
	make_drag_friendly(scroll)


static func make_drag_friendly(root: Node) -> void:
	if root == null:
		return
	for node in root.find_children("*", "", true, false):
		if not (node is Control):
			continue
		var c: Control = node
		# TouchLineEdit manages its own pointer filters and has an internal tap shield; never
		# override those here or tap-release keyboard gating / drag scrolling would break.
		if c.has_method("is_touch_line_edit") or c.has_method("is_touch_option_button") or c.has_meta("touch_edit_shield"):
			continue
		if c is ScrollBar or c is ScrollContainer:
			continue
		if c is BaseButton or c is LineEdit or c is TextEdit:
			c.mouse_filter = Control.MOUSE_FILTER_PASS
		else:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
