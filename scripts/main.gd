extends Control
## XiaoZhangBen main UI. Single scene, screens are rebuilt from state after mutations.
## All persistence goes through App.db (BookkeepingDB); file export/import uses Godot's native
## DisplayServer.file_dialog_show (SAF on Android, native dialogs on desktop).

const UIKit = preload("res://scripts/ui_kit.gd")
const Money = preload("res://scripts/money.gd")
const DateUtil = preload("res://scripts/date_util.gd")
const DonutChart = preload("res://scripts/widgets/donut_chart.gd")
const DailyBars = preload("res://scripts/widgets/daily_bars.gd")
const TouchOptionButton = preload("res://scripts/widgets/touch_option_button.gd")

const NAV_ITEMS = [
	{"id": "home", "label": "记账"},
	{"id": "bills", "label": "账单"},
	{"id": "assets", "label": "资产"},
	{"id": "stats", "label": "统计"},
	{"id": "settings", "label": "设置"},
]
const COLOR_SWATCHES = [
	"#E8835C", "#D9534F", "#E0A458", "#D9A24E", "#5FA778",
	"#4E9F7A", "#46A89B", "#4FAFC4", "#5B8FD9", "#8E7CC3",
	"#D984A8", "#D96C8E", "#9B958A",
]
const APP_VERSION := "2.4.0"

var app: Node
var p: Dictionary = {}
var screen: String = "home"

# ---- quick entry state ----
var entry_mode: String = "expense"   # expense / income / transfer / advance
var entry_kind: String = "expense"
var entry_top_id: String = "exp_food"
var entry_category_id: String = "exp_food"
var entry_account_id: String = ""
var entry_from_account_id: String = ""
var entry_to_account_id: String = ""
var entry_party_text: String = ""
var entry_party_kind: String = "company"
var entry_date: String = ""
var entry_time: String = ""
var home_amount_text: String = ""
var home_note_text: String = ""
var _home_top_buttons: Dictionary = {}
var _home_sub_buttons: Dictionary = {}

# ---- bills state ----
var bills_month: String = ""
var bills_kind: String = ""
var bills_category: String = ""
var bills_keyword: String = ""
var bills_range_start: String = ""
var bills_range_end: String = ""
var bills_range_label: String = ""
var _bills_list_box: VBoxContainer

# ---- stats state ----
var stats_period: String = "month"  # week / month / year
var stats_anchor: String = ""
var stats_kind: String = "expense"

# ---- assets page state ----
var assets_show_settled: bool = false

# ---- categories page state ----
var cat_kind: String = "expense"
var cat_keyword: String = ""
var _cat_list_box: VBoxContainer

# ---- widgets / modal state ----
var _bg_rect: ColorRect
var _page: MarginContainer
var _modal_root: Control
var _toast_root: Control
var _toast_panel: Control
var _toast_tween: Tween
var _editor: Dictionary = {}
var _cat_editor: Dictionary = {}
var _cal: Dictionary = {}
var _time_pick: Dictionary = {}
var _pending_import: Dictionary = {}
var _account_editor: Dictionary = {}
var _iou_editor: Dictionary = {}
var _payment_editor: Dictionary = {}
# ---- soft keyboard avoidance ----
var _kb_test_height: float = -1.0   # tests can simulate a keyboard height in logical px
var _kb_pan_root: Control = null
var _kb_pan_offset: float = 0.0
var _kb_base_viewport_h: float = 0.0


func _ready() -> void:
	app = get_node("/root/App")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_rect = ColorRect.new()
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)
	_page = MarginContainer.new()
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.add_theme_constant_override("margin_left", 18)
	_page.add_theme_constant_override("margin_right", 18)
	_page.add_theme_constant_override("margin_top", 14)
	_page.add_theme_constant_override("margin_bottom", 10)
	add_child(_page)
	_modal_root = Control.new()
	_modal_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_modal_root)
	_toast_root = Control.new()
	_toast_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_toast_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_root)
	app.theme_changed.connect(_on_theme_changed)
	app.font_changed.connect(_on_theme_changed)
	_kb_base_viewport_h = get_viewport().get_visible_rect().size.y

	var now_iso: String = DateUtil.now_iso()
	entry_date = DateUtil.today_iso()
	entry_time = now_iso.substr(11, 5)
	bills_month = DateUtil.month_of(now_iso)
	stats_anchor = DateUtil.today_iso()
	if str(app.startup_error) != "":
		_show_fatal(str(app.startup_error))
		return
	UIKit.set_font_family(app.font_mode())
	_ensure_entry_category()
	_ensure_entry_accounts()
	_render()


func _exit_tree() -> void:
	if app != null and app.db != null and app.db.is_open():
		app.db.close()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _modal_root != null and _modal_root.get_child_count() > 0:
			_close_modal()
		elif screen == "categories":
			screen = "settings"
			_render()
		elif screen != "home":
			screen = "home"
			entry_date = DateUtil.today_iso()
			entry_time = DateUtil.now_iso().substr(11, 5)
			_render()
		else:
			get_tree().quit()


func _show_fatal(msg: String) -> void:
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.add_theme_constant_override("separation", 12)
	_page.add_child(box)
	var title := Label.new()
	title.text = "数据库打不开"
	title.add_theme_font_size_override("font_size", 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var detail := Label.new()
	detail.text = msg
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.custom_minimum_size = Vector2(340, 0)
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(detail)


func _on_theme_changed() -> void:
	_render.call_deferred()


func _render() -> void:
	if app == null or app.db == null or not app.db.is_open() or str(app.startup_error) != "":
		return
	_release_input_focus_in(_page)
	p = UIKit.palette(app.is_dark())
	UIKit.set_font_family(app.font_mode())
	theme = UIKit.make_theme(p)
	_ensure_entry_category()
	_ensure_entry_accounts()
	_bg_rect.color = p.bg
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(page)
	match screen:
		"bills":
			_build_bills(page)
		"assets":
			_build_assets(page)
		"stats":
			_build_stats(page)
		"settings":
			_build_settings(page)
		"categories":
			_build_categories(page)
		_:
			_build_home(page)
	if screen != "categories":
		_build_bottom_nav(page)


# ===========================================================================
# Soft keyboard avoidance: keep the focused text field visible above the keyboard
# ===========================================================================

func _release_input_focus_in(container: Control) -> void:
	if container == null or not is_instance_valid(container):
		return
	var fo := get_viewport().gui_get_focus_owner()
	if fo != null and (fo == container or container.is_ancestor_of(fo)):
		fo.release_focus()


func _find_ancestor_scroll(node: Node) -> ScrollContainer:
	var cur: Node = node.get_parent()
	while cur != null:
		if cur is ScrollContainer:
			return cur
		cur = cur.get_parent()
	return null


func _reset_keyboard_pan() -> void:
	if _kb_pan_root != null and is_instance_valid(_kb_pan_root) and absf(_kb_pan_offset) > 0.001:
		_kb_pan_root.position.y += _kb_pan_offset
	_kb_pan_root = null
	_kb_pan_offset = 0.0


func _keyboard_logical_height_raw() -> float:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return 0.0
	var phys: int = DisplayServer.virtual_keyboard_get_height()
	if phys <= 0:
		return 0.0
	var vp := get_viewport()
	var sy: float = vp.get_final_transform().get_scale().y
	if sy <= 0.01:
		var wh: int = DisplayServer.window_get_size().y
		var vh: float = vp.get_visible_rect().size.y
		sy = float(wh) / maxf(vh, 1.0) if wh > 0 else 1.0
	return float(phys) / sy


func _process(_delta: float) -> void:
	_update_keyboard_avoidance()


func _update_keyboard_avoidance() -> void:
	if _page == null or get_viewport() == null:
		return
	var vp := get_viewport()
	var vis_h: float = vp.get_visible_rect().size.y
	var kb := 0.0
	var kb_active := false
	var focus := vp.gui_get_focus_owner()
	if _kb_test_height >= 0.0:
		kb = _kb_test_height
		kb_active = kb > 0.5
		if not kb_active:
			_kb_base_viewport_h = vis_h
	else:
		kb = _keyboard_logical_height_raw()
		var vp_shrunk: bool = _kb_base_viewport_h > 0.0 and vis_h < _kb_base_viewport_h - 30.0
		# The keyboard may cover the window (kb height > 0) or Android may have resized the
		# window above it (viewport shrank while a text field is focused). Support both modes.
		if kb > 0.5 or (vp_shrunk and focus is LineEdit):
			kb_active = true
			if vp_shrunk:
				kb = 0.0
		else:
			_kb_base_viewport_h = vis_h
	if not kb_active or focus == null or not (focus is LineEdit) or not is_ancestor_of(focus) or not focus.is_visible_in_tree():
		_reset_keyboard_pan()
		return
	# Reserve the keyboard area only when it overlays the window; if the viewport itself shrank,
	# safe_bottom == vis_h already.
	var safe_bottom: float = vis_h - kb
	# Undo the previous frame's pan before measuring where the focused field really is.
	_reset_keyboard_pan()
	var margin := 16.0
	var target := focus as LineEdit
	var sc := _find_ancestor_scroll(target)
	var f_rect := target.get_global_rect()
	if sc != null and is_instance_valid(sc):
		var sc_rect := sc.get_global_rect()
		var limit_bottom: float = minf(sc_rect.end.y, safe_bottom - margin)
		var delta: float = f_rect.end.y - limit_bottom
		if delta > 0.5:
			var before: int = sc.scroll_vertical
			sc.scroll_vertical = before + int(ceil(delta))
			# scroll_vertical > old value moves the inner content up by that many pixels.
			f_rect.position.y -= float(sc.scroll_vertical - before)
	# If scrolling could not lift the field fully above the keyboard (e.g. a short page or a tall
	# modal whose bottom extends under the keyboard), pan the active page / modal upward.
	var extra: float = f_rect.end.y - (safe_bottom - margin)
	if extra > 0.5:
		var pan_root: Control = null
		if _modal_root != null and _modal_root.get_child_count() > 0 and _modal_root.is_ancestor_of(target):
			for ch in _modal_root.get_children():
				if ch is CenterContainer:
					pan_root = ch
					break
		else:
			pan_root = _page
		if pan_root != null:
			var max_up: float = maxf(0.0, f_rect.position.y - 12.0)
			extra = minf(extra, max_up)
			if extra > 0.5:
				pan_root.position.y -= extra
				_kb_pan_root = pan_root
				_kb_pan_offset = extra


# ===========================================================================
# Shared building blocks
# ===========================================================================

func _build_header(page: VBoxContainer, title: String, subtitle: String = "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	page.add_child(row)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(UIKit.make_label(title, p, 28, p.text, true))
	if subtitle != "":
		col.add_child(UIKit.make_label(subtitle, p, 13, p.muted))


func _build_bottom_nav(page: VBoxContainer) -> void:
	var panel := PanelContainer.new()
	UIKit.apply_panel(panel, p, p.surface, 22, p.border, 1, 6, 6)
	page.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	panel.add_child(row)
	for item in NAV_ITEMS:
		var id: String = str(item["id"])
		var btn := Button.new()
		btn.text = str(item["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 50)
		if screen == id:
			UIKit.style_button(btn, p, p.primary, p.on_primary, 16, 16, true, Color(0, 0, 0, 0), 0, 8, 6)
		else:
			UIKit.style_button(btn, p, Color(0, 0, 0, 0), p.muted, 16, 16, false, Color(0, 0, 0, 0), 0, 8, 6)
		btn.pressed.connect(_on_nav.bind(id))
		row.add_child(btn)


func _on_nav(id: String) -> void:
	if screen == id:
		return
	screen = id
	if id == "home":
		entry_date = DateUtil.today_iso()
		entry_time = DateUtil.now_iso().substr(11, 5)
	elif id == "bills":
		pass
	_render()


func _make_type_toggle(kind: String, on_change: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in ["expense", "income"]:
		var active: bool = k == kind
		var accent: Color = p.expense if k == "expense" else p.income
		var text := "支出" if k == "expense" else "收入"
		var btn := Button.new()
		btn.text = text
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 44)
		if active:
			UIKit.style_button(btn, p, accent, p.on_primary, 16, 12, true, Color(0, 0, 0, 0), 0, 8, 8)
		else:
			UIKit.style_button(btn, p, p.surface_alt, p.muted, 16, 12, false, p.border, 1, 8, 8)
		btn.pressed.connect(on_change.bind(k))
		row.add_child(btn)
	return row


func _make_segments(options: Array, current: String, on_change: Callable, accent: Color = Color(0, 0, 0, 0)) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for opt in options:
		var oid: String = str(opt["id"])
		var active: bool = oid == current
		var btn := Button.new()
		btn.text = str(opt["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		if active:
			var bg: Color = accent if accent.a > 0.0 else p.primary
			UIKit.style_button(btn, p, bg, p.on_primary, 15, 12, true, Color(0, 0, 0, 0), 0, 8, 6)
		else:
			UIKit.style_button(btn, p, p.surface_alt, p.muted, 15, 12, false, p.border, 1, 8, 6)
		btn.pressed.connect(on_change.bind(oid))
		row.add_child(btn)
	return row


func _friendly_date(date_str: String) -> String:
	if date_str.length() < 10:
		return date_str
	var today: String = DateUtil.today_iso()
	if date_str == today:
		return "今天 · " + DateUtil.pretty_date(date_str)
	if date_str == DateUtil.add_days(today, -1):
		return "昨天 · " + DateUtil.pretty_date(date_str)
	if date_str.substr(0, 4) != today.substr(0, 4):
		return "%d年%s" % [int(date_str.substr(0, 4)), DateUtil.pretty_date(date_str)]
	return DateUtil.pretty_date(date_str)


func _make_month_nav(ym: String, on_change: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var prev := UIKit.secondary_button("‹", p, 22, 42)
	prev.custom_minimum_size = Vector2(46, 42)
	prev.pressed.connect(func(): on_change.call(DateUtil.add_months(ym, -1)))
	row.add_child(prev)
	var title := UIKit.make_label(DateUtil.month_title(ym), p, 20, p.text, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	var nxt := UIKit.secondary_button("›", p, 22, 42)
	nxt.custom_minimum_size = Vector2(46, 42)
	nxt.pressed.connect(func(): on_change.call(DateUtil.add_months(ym, 1)))
	row.add_child(nxt)
	return row


func _make_summary_card(summary: Dictionary, exp_title: String = "本月支出") -> PanelContainer:
	var card := UIKit.card(p, 18, 14)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	v.add_child(UIKit.make_label(exp_title, p, 13, p.muted))
	v.add_child(UIKit.make_label(Money.format(int(summary["expense"])), p, 32, p.expense, true))
	v.add_child(UIKit.spacer(4))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	v.add_child(row)
	var inc_col := VBoxContainer.new()
	inc_col.add_theme_constant_override("separation", 0)
	inc_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inc_col.add_child(UIKit.make_label(exp_title.replace("支出", "收入"), p, 12, p.muted))
	inc_col.add_child(UIKit.make_label(Money.format(int(summary["income"])), p, 18, p.income, true))
	row.add_child(inc_col)
	var bal_col := VBoxContainer.new()
	bal_col.add_theme_constant_override("separation", 0)
	bal_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bal_col.add_child(UIKit.make_label(exp_title.replace("支出", "结余"), p, 12, p.muted))
	var bal: int = int(summary["balance"])
	bal_col.add_child(UIKit.make_label(Money.format(bal), p, 18, p.income if bal >= 0 else p.expense, true))
	row.add_child(bal_col)
	return card


func _make_empty_card(title: String, hint: String) -> PanelContainer:
	var card := UIKit.card(p, 20, 28)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var mark := UIKit.make_label("○", p, 34, p.muted, true)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(mark)
	var t := UIKit.make_label(title, p, 16, p.muted)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	if hint != "":
		var h := UIKit.make_label(hint, p, 13, p.muted)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(h)
	return card


# ===========================================================================
# Home: quick entry
# ===========================================================================

func _ensure_entry_category() -> void:
	var tops: Array = app.db.list_top_categories(entry_kind, false)
	if tops.is_empty():
		entry_kind = "income" if entry_kind == "expense" else "expense"
		tops = app.db.list_top_categories(entry_kind, false)
	if tops.is_empty():
		entry_top_id = ""
		entry_category_id = ""
		return
	var found := false
	for t in tops:
		if str(t["id"]) == entry_top_id:
			found = true
			break
	if not found:
		entry_top_id = str(tops[0]["id"])
		entry_category_id = entry_top_id
	# The target may be the top-level category itself ("不细分") or one of its active children.
	if entry_category_id == entry_top_id:
		return
	var leaf_ok := false
	for ch in app.db.list_child_categories(entry_top_id, false):
		if str(ch["id"]) == entry_category_id:
			leaf_ok = true
			break
	if not leaf_ok:
		entry_category_id = entry_top_id


func _clean_amount_text(raw: String) -> String:
	var s := raw.replace("。", ".").replace("，", "").replace(",", "").replace("¥", "").replace("￥", "").replace(" ", "")
	var clean := ""
	var dot := false
	var dec := 0
	for ch in s:
		if ch >= "0" and ch <= "9":
			if dot:
				if dec < 2:
					clean += ch
					dec += 1
			elif clean.length() < 9:
				clean += ch
		elif ch == ".":
			if not dot:
				dot = true
				clean += "."
	return clean


func _on_amount_text_changed(new_text: String, edit: LineEdit, state: Callable) -> void:
	var clean := _clean_amount_text(new_text)
	if clean != edit.text:
		edit.text = clean
		edit.caret_column = edit.text.length()
	state.call(clean)


func _make_amount_edit(initial: String, color: Color, state: Callable, font_size: int = 40) -> LineEdit:
	var edit := UIKit.make_line_edit(p, "0.00", font_size)
	edit.text = initial
	edit.max_length = 12
	edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	edit.add_theme_font_override("font", UIKit.bold_font())
	edit.add_theme_color_override("font_color", color)
	edit.add_theme_color_override("font_placeholder_color", Color(p.muted, 0.45))
	edit.add_theme_stylebox_override("normal", UIKit.flat_box(Color(0, 0, 0, 0), 0, 0))
	edit.add_theme_stylebox_override("focus", UIKit.flat_box(Color(0, 0, 0, 0), 0, 0))
	edit.custom_minimum_size = Vector2(0, 60)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text_changed.connect(_on_amount_text_changed.bind(edit, state))
	return edit


## An amount LineEdit styled as a clearly visible boxed input (used in the receivable editor).
func _make_boxed_amount_edit(initial: String, state: Callable, accent: Color) -> LineEdit:
	var edit := _make_amount_edit(initial, p.text, state, 24)
	edit.custom_minimum_size = Vector2(0, 48)
	edit.add_theme_stylebox_override("normal", UIKit.box(p.surface_alt, 12, Color(p.primary, 0.55), 1, 12, 8))
	edit.add_theme_stylebox_override("focus", UIKit.box(p.surface, 12, accent, 2, 12, 8))
	edit.add_theme_stylebox_override("read_only", UIKit.box(p.surface_alt, 12, p.border, 1, 12, 8))
	return edit


func _account_option_text(a: Dictionary) -> String:
	var kind: String = str(a["kind"])
	var bal: int = int(a.get("balance_cents", 0))
	var suffix := ""
	if kind == "credit":
		if bal < 0:
			suffix = "（欠 %s）" % Money.format(-bal)
		elif bal > 0:
			suffix = "（多还 %s）" % Money.format(bal)
		else:
			suffix = "（欠 ¥0.00）"
	else:
		suffix = "（%s）" % Money.format(bal)
	return "%s %s%s" % [str(a["glyph"]), str(a["name"]), suffix]


func _ensure_entry_accounts() -> void:
	if app == null or app.db == null:
		return
	var active: Array = app.db.list_accounts(false)
	if active.is_empty():
		entry_account_id = ""
		entry_from_account_id = ""
		entry_to_account_id = ""
		return
	var asset_list: Array = []
	for a in active:
		if str(a["kind"]) == ACCOUNT_ASSET_VALUE:
			asset_list.append(a)
	var acc_ok := false
	for a in active:
		if str(a["id"]) == entry_account_id:
			if entry_kind == "income" and str(a["kind"]) == ACCOUNT_CREDIT_VALUE:
				continue
			acc_ok = true
	if not acc_ok:
		entry_account_id = str(asset_list[0]["id"]) if asset_list.size() > 0 else str(active[0]["id"])
	var from_ok := false
	for a in active:
		if str(a["id"]) == entry_from_account_id:
			from_ok = true
	if not from_ok:
		entry_from_account_id = str(asset_list[0]["id"]) if asset_list.size() > 0 else str(active[0]["id"])
	var to_ok := false
	for a in active:
		if str(a["id"]) == entry_to_account_id and entry_to_account_id != entry_from_account_id:
			to_ok = true
	if not to_ok:
		entry_to_account_id = ""
		for a in active:
			if str(a["kind"]) == ACCOUNT_CREDIT_VALUE and str(a["id"]) != entry_from_account_id:
				entry_to_account_id = str(a["id"])
				break
		if entry_to_account_id == "":
			for a in active:
				if str(a["id"]) != entry_from_account_id:
					entry_to_account_id = str(a["id"])
					break


const ACCOUNT_ASSET_VALUE := "asset"
const ACCOUNT_CREDIT_VALUE := "credit"


func _make_entry_mode_selector() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in [["expense", "支出"], ["income", "收入"], ["transfer", "还款/转账"], ["advance", "垫付/借出"]]:
		var mid: String = str(item[0])
		var btn := Button.new()
		btn.text = str(item[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.clip_text = true
		if mid == entry_mode:
			UIKit.style_button(btn, p, p.primary, p.on_primary, 13, 10, true, Color(0, 0, 0, 0), 0, 4, 6)
		else:
			UIKit.style_button(btn, p, p.surface_alt, p.muted, 13, 10, false, p.border, 1, 4, 6)
		btn.pressed.connect(_on_home_mode_change.bind(mid))
		row.add_child(btn)
	return row


func _on_home_mode_change(mode: String) -> void:
	if mode == entry_mode:
		return
	entry_mode = mode
	if mode == "expense" or mode == "income":
		entry_kind = mode
		entry_top_id = ""
		entry_category_id = ""
		_ensure_entry_category()
	else:
		entry_kind = "expense"
		if mode == "advance":
			# Advances/lending reuse the existing expense category tree for their purpose.
			_ensure_entry_category()
	if mode == "transfer":
		# Repayments usually start from cash / wallet / bank and go to a credit account.
		entry_from_account_id = ""
		entry_to_account_id = ""
		for a in app.db.list_accounts(false):
			if str(a["kind"]) == ACCOUNT_ASSET_VALUE:
				entry_from_account_id = str(a["id"])
				break
		if entry_from_account_id == "":
			for a in app.db.list_accounts(false):
				entry_from_account_id = str(a["id"])
				break
	_ensure_entry_accounts()
	_render()


func _on_home_kind(kind: String) -> void:
	_on_home_mode_change(kind)


func _on_home_account_selected(index: int, opt: OptionButton) -> void:
	if index >= 0 and index < opt.get_item_count():
		entry_account_id = str(opt.get_item_metadata(index))


func _on_home_from_selected(index: int, opt: OptionButton) -> void:
	if index >= 0 and index < opt.get_item_count():
		entry_from_account_id = str(opt.get_item_metadata(index))
		_ensure_entry_accounts()
		_render.call_deferred()


func _on_home_to_selected(index: int, opt: OptionButton) -> void:
	if index >= 0 and index < opt.get_item_count():
		entry_to_account_id = str(opt.get_item_metadata(index))


func _on_home_party_kind_selected(index: int) -> void:
	var kinds := ["company", "lend", "other"]
	if index >= 0 and index < kinds.size():
		entry_party_kind = kinds[index]


func _build_home_categories(body: VBoxContainer) -> void:
	var cat_head := HBoxContainer.new()
	cat_head.add_theme_constant_override("separation", 6)
	body.add_child(cat_head)
	var cat_title := UIKit.make_label("分类", p, 16, p.text, true)
	cat_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cat_head.add_child(cat_title)
	cat_head.add_child(UIKit.hspacer())
	var manage_btn := UIKit.ghost_button("管理分类 ›", p, 14, p.primary, 34)
	manage_btn.pressed.connect(_on_manage_categories_pressed)
	cat_head.add_child(manage_btn)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(grid)
	_home_top_buttons.clear()
	for c in app.db.list_top_categories(entry_kind, false):
		var cid: String = str(c["id"])
		var btn := Button.new()
		btn.text = "%s %s" % [str(c["glyph"]), str(c["name"])]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 42)
		btn.clip_text = true
		_style_category_chip(btn, cid == entry_top_id, UIKit.hex_color(str(c["color"])))
		btn.add_theme_font_size_override("font_size", 15)
		btn.pressed.connect(_on_home_top.bind(cid))
		grid.add_child(btn)
		_home_top_buttons[cid] = btn
	_home_sub_buttons.clear()
	var top_cat: Dictionary = app.db.get_category(entry_top_id)
	if not top_cat.is_empty():
		var kids: Array = app.db.list_child_categories(entry_top_id, false)
		if kids.size() > 0:
			var sub_head := HBoxContainer.new()
			sub_head.add_theme_constant_override("separation", 6)
			body.add_child(sub_head)
			var sub_title := UIKit.make_label("「%s」细分" % str(top_cat["name"]), p, 14, p.muted, true)
			sub_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sub_head.add_child(sub_title)
			sub_head.add_child(UIKit.hspacer())
			sub_head.add_child(UIKit.make_label("可选小类，不选就是大类", p, 12, p.muted))
			var sgrid := GridContainer.new()
			sgrid.columns = 4
			sgrid.add_theme_constant_override("h_separation", 8)
			sgrid.add_theme_constant_override("v_separation", 8)
			sgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			body.add_child(sgrid)
			var entries: Array = [{"id": entry_top_id, "text": "不细分", "color": str(top_cat["color"])}]
			for ch in kids:
				entries.append({"id": str(ch["id"]), "text": "%s %s" % [str(ch["glyph"]), str(ch["name"])], "color": str(ch["color"])})
			for item in entries:
				var sid: String = str(item["id"])
				var sb := Button.new()
				sb.text = str(item["text"])
				sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				sb.custom_minimum_size = Vector2(0, 34)
				sb.clip_text = true
				_style_category_chip(sb, sid == entry_category_id, UIKit.hex_color(str(item["color"])))
				sb.add_theme_font_size_override("font_size", 14)
				sb.pressed.connect(_on_home_category.bind(sid))
				sgrid.add_child(sb)
				_home_sub_buttons[sid] = sb


func _build_home_datetime(body: VBoxContainer) -> void:
	var dt_card := UIKit.card(p, 12, 6)
	var dtv := VBoxContainer.new()
	dtv.add_theme_constant_override("separation", 4)
	dt_card.add_child(dtv)
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 8)
	dtv.add_child(drow)
	var date_btn := UIKit.secondary_button(_friendly_date(entry_date), p, 14, 38)
	date_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	date_btn.clip_text = true
	date_btn.pressed.connect(_on_entry_date_button)
	drow.add_child(date_btn)
	var time_btn := UIKit.secondary_button("时间  " + entry_time, p, 14, 38)
	time_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_btn.clip_text = true
	time_btn.pressed.connect(_on_entry_time_button)
	drow.add_child(time_btn)
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 8)
	dtv.add_child(qrow)
	for item in [["今天", _on_home_today], ["昨天", _on_home_yesterday], ["现在", _on_home_now]]:
		var qb := UIKit.ghost_button(str(item[0]), p, 13, p.primary, 30)
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.pressed.connect(item[1])
		qrow.add_child(qb)
	body.add_child(dt_card)


func _build_home(page: VBoxContainer) -> void:
	_build_header(page, "记一笔", "今天 " + DateUtil.pretty_date(DateUtil.today_iso()))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	page.add_child(scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	body.add_child(_make_entry_mode_selector())
	var accent: Color = p.expense
	var hint := "金额最多两位小数；花呗 / 信用卡付款现金不变、欠款增加"
	if entry_mode == "income":
		accent = p.income
		hint = "收入只能进现金 / 微信 / 支付宝 / 银行卡"
	elif entry_mode == "transfer":
		accent = p.primary
		hint = "还款 / 转账不计入支出和收入"
	elif entry_mode == "advance":
		accent = p.income
		hint = "垫付 / 借出记成应收，不算个人支出"

	# Amount card
	var amount_card := UIKit.card(p, 14, 8)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 4)
	amount_card.add_child(av)
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 6)
	av.add_child(arow)
	var sym := UIKit.make_label("¥", p, 30, accent, true)
	sym.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arow.add_child(sym)
	var amount_edit := _make_amount_edit(home_amount_text, p.text, func(t): home_amount_text = t, 36)
	amount_edit.custom_minimum_size = Vector2(0, 46)
	arow.add_child(amount_edit)
	# The hint must be allowed to wrap: phone system fonts are wider than the desktop font and a
	# non-wrapping hint pushes the whole page wider than the screen (everything shifts right).
	var hint_lbl := UIKit.make_label(hint, p, 12, p.muted)
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	av.add_child(hint_lbl)
	body.add_child(amount_card)

	if entry_mode == "expense" or entry_mode == "income":
		_build_home_categories(body)
		var acard := UIKit.card(p, 12, 6)
		var av2 := HBoxContainer.new()
		av2.add_theme_constant_override("separation", 6)
		acard.add_child(av2)
		var acc_lbl := UIKit.make_label("付款账户" if entry_mode == "expense" else "收款账户", p, 13, p.muted, true)
		acc_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		av2.add_child(acc_lbl)
		var candidates: Array = []
		for a in app.db.list_accounts(false):
			if entry_mode == "income" and str(a["kind"]) == ACCOUNT_CREDIT_VALUE:
				continue
			candidates.append(a)
		if candidates.size() > 0:
			var acc_opt := TouchOptionButton.new()
			acc_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			acc_opt.custom_minimum_size = Vector2(0, 38)
			acc_opt.clip_text = true
			acc_opt.fit_to_longest_item = false
			var sel := 0
			for i in range(candidates.size()):
				var a: Dictionary = candidates[i]
				acc_opt.add_item(_account_option_text(a))
				acc_opt.set_item_metadata(i, str(a["id"]))
				if str(a["id"]) == entry_account_id:
					sel = i
			acc_opt.select(sel)
			acc_opt.item_selected.connect(_on_home_account_selected.bind(acc_opt))
			av2.add_child(acc_opt)
		else:
			av2.add_child(UIKit.make_label("请先到「资产」页添加账户", p, 13, p.expense))
		body.add_child(acard)
	elif entry_mode == "transfer":
		var tcard := UIKit.card(p, 14, 10)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 4)
		tcard.add_child(tv)
		tv.add_child(UIKit.make_label("从哪个账户转出", p, 13, p.muted, true))
		var from_opt := TouchOptionButton.new()
		from_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		from_opt.custom_minimum_size = Vector2(0, 42)
		from_opt.clip_text = true
		from_opt.fit_to_longest_item = false
		var fsel := 0
		for a in app.db.list_accounts(false):
			var i2 := from_opt.get_item_count()
			from_opt.add_item(_account_option_text(a))
			from_opt.set_item_metadata(i2, str(a["id"]))
			if str(a["id"]) == entry_from_account_id:
				fsel = i2
		if from_opt.get_item_count() > 0:
			from_opt.select(fsel)
			from_opt.item_selected.connect(_on_home_from_selected.bind(from_opt))
			tv.add_child(from_opt)
		tv.add_child(UIKit.make_label("转到哪个账户（选花呗 / 信用卡 = 还款）", p, 13, p.muted, true))
		var to_opt := TouchOptionButton.new()
		to_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		to_opt.custom_minimum_size = Vector2(0, 42)
		to_opt.clip_text = true
		to_opt.fit_to_longest_item = false
		var tsel := 0
		for a in app.db.list_accounts(false):
			if str(a["id"]) == entry_from_account_id:
				continue
			var i3 := to_opt.get_item_count()
			to_opt.add_item(_account_option_text(a))
			to_opt.set_item_metadata(i3, str(a["id"]))
			if str(a["id"]) == entry_to_account_id:
				tsel = i3
		if to_opt.get_item_count() > 0:
			to_opt.select(tsel)
			to_opt.item_selected.connect(_on_home_to_selected.bind(to_opt))
			tv.add_child(to_opt)
		else:
			tv.add_child(UIKit.make_label("需要至少两个可用账户才能转账或还款", p, 13, p.expense))
		var thint := UIKit.make_label("转到花呗 / 信用卡就是还款：可用资金减少、欠款减少，不算支出，也不改变实际净资产；可以只还一部分。", p, 12, p.muted)
		thint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tv.add_child(thint)
		body.add_child(tcard)
	else:
		_build_home_categories(body)
		var adcard := UIKit.card(p, 14, 10)
		var adv := VBoxContainer.new()
		adv.add_theme_constant_override("separation", 4)
		adcard.add_child(adv)
		adv.add_child(UIKit.make_label("对方是谁 / 事由", p, 13, p.muted, true))
		var party_edit := UIKit.make_line_edit(p, "例如：公司 / 张三", 16)
		party_edit.text = entry_party_text
		party_edit.max_length = 30
		party_edit.custom_minimum_size = Vector2(0, 42)
		party_edit.text_changed.connect(func(t): entry_party_text = t)
		adv.add_child(party_edit)
		adv.add_child(UIKit.make_label("往来类型", p, 13, p.muted, true))
		var kind_opt := TouchOptionButton.new()
		kind_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kind_opt.custom_minimum_size = Vector2(0, 42)
		kind_opt.clip_text = true
		kind_opt.fit_to_longest_item = false
		var kinds_meta := ["company", "lend", "other"]
		var kind_names := ["公司垫付（待报销）", "借给他人", "其他应收"]
		for i4 in range(kinds_meta.size()):
			kind_opt.add_item(kind_names[i4])
			kind_opt.set_item_metadata(i4, kinds_meta[i4])
			if kinds_meta[i4] == entry_party_kind:
				kind_opt.select(i4)
		kind_opt.item_selected.connect(_on_home_party_kind_selected)
		adv.add_child(kind_opt)
		adv.add_child(UIKit.make_label("用哪个账户垫付 / 借出", p, 13, p.muted, true))
		var src_opt := TouchOptionButton.new()
		src_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		src_opt.custom_minimum_size = Vector2(0, 42)
		src_opt.clip_text = true
		src_opt.fit_to_longest_item = false
		var ssel := 0
		for a in app.db.list_accounts(false):
			var i5 := src_opt.get_item_count()
			src_opt.add_item(_account_option_text(a))
			src_opt.set_item_metadata(i5, str(a["id"]))
			if str(a["id"]) == entry_from_account_id:
				ssel = i5
		if src_opt.get_item_count() > 0:
			src_opt.select(ssel)
			src_opt.item_selected.connect(_on_home_from_selected.bind(src_opt))
			adv.add_child(src_opt)
		var ah := UIKit.make_label("用途分类直接复用上面的支出分类，账单里会显示这笔垫付并带「垫付」标记。用花呗 / 信用卡垫付：现金不变、信用欠款增加，同时公司欠你一笔；还卡和公司报销互相独立。", p, 12, p.muted)
		ah.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		adv.add_child(ah)
		body.add_child(adcard)

	_build_home_datetime(body)

	# Note
	var note_edit := UIKit.make_line_edit(p, "备注（选填）", 16)
	note_edit.text = home_note_text
	note_edit.max_length = 200
	note_edit.custom_minimum_size = Vector2(0, 42)
	note_edit.text_changed.connect(func(t): home_note_text = t)
	body.add_child(note_edit)

	var save_label := "保存这笔"
	if entry_mode == "income":
		save_label = "保存这笔收入"
	elif entry_mode == "transfer":
		save_label = "确认转账 / 还款"
	elif entry_mode == "advance":
		save_label = "记一笔垫付 / 借出"
	var save_btn := UIKit.primary_button(save_label, p, 17, 48)
	save_btn.pressed.connect(_save_home_entry)
	body.add_child(save_btn)
	body.add_child(UIKit.spacer(6))
	UIKit.make_scroll_drag_friendly(scroll)


func _style_category_chip(btn: Button, selected: bool, color: Color) -> void:
	if selected:
		var bg: Color = color.darkened(0.12 if not p.dark else 0.0)
		UIKit.style_button(btn, p, bg, Color("#FFFFFF"), 16, 12, true, Color(0, 0, 0, 0), 0, 8, 8)
	else:
		UIKit.style_button(btn, p, p.surface, p.text, 16, 12, false, p.border, 1, 8, 8)


func _on_home_top(top_id: String) -> void:
	if top_id == entry_top_id:
		return
	entry_top_id = top_id
	# Default to the top-level category itself ("不细分"); tapping a child refines it.
	entry_category_id = top_id
	_render()


func _on_home_category(cid: String) -> void:
	entry_category_id = cid
	var top_color: Color = UIKit.hex_color(str(app.db.get_category(entry_top_id).get("color", "#9B958A")))
	for k in _home_sub_buttons.keys():
		var btn: Button = _home_sub_buttons[k]
		var kid: String = str(k)
		var col: Color = top_color
		if kid != entry_top_id:
			col = UIKit.hex_color(str(app.db.get_category(kid).get("color", "#9B958A")))
		_style_category_chip(btn, kid == cid, col)
		btn.add_theme_font_size_override("font_size", 14)


func _on_entry_date_button() -> void:
	_pick_date(entry_date, _set_entry_date)


func _on_entry_time_button() -> void:
	_pick_time(entry_time, _set_entry_time)


func _set_entry_date(d: String) -> void:
	entry_date = d
	_render()


func _set_entry_time(t: String) -> void:
	entry_time = t
	_render()


func _on_home_today() -> void:
	entry_date = DateUtil.today_iso()
	_render()


func _on_home_yesterday() -> void:
	entry_date = DateUtil.add_days(DateUtil.today_iso(), -1)
	_render()


func _on_home_now() -> void:
	entry_date = DateUtil.today_iso()
	entry_time = DateUtil.now_iso().substr(11, 5)
	_render()


func _save_home_entry() -> void:
	var cents := Money.parse_to_cents(home_amount_text)
	if cents < 0:
		_toast("请输入正确的金额（最多两位小数）")
		return
	_ensure_entry_category()
	_ensure_entry_accounts()
	var occ: String = "%sT%s:00" % [entry_date, entry_time]
	var toast_text := ""
	if entry_mode == "expense" or entry_mode == "income":
		if entry_category_id == "":
			_toast("请先添加至少一个分类")
			return
		if entry_account_id == "":
			_toast("请先到「资产」页添加账户")
			return
		var res: Dictionary = app.db.add_record(entry_kind, cents, entry_category_id, entry_account_id, occ, home_note_text)
		if not res.get("ok", false):
			_toast(str(res.get("error", "保存失败")))
			return
		var cat_name: String = str(res["record"].get("category_name", ""))
		var parent_name: String = str(res["record"].get("parent_name", ""))
		if parent_name == "<null>":
			parent_name = ""
		if parent_name != "":
			cat_name = "%s·%s" % [parent_name, cat_name]
		toast_text = "已记一笔 · %s %s" % [cat_name, Money.format(cents)]
	elif entry_mode == "transfer":
		if entry_from_account_id == "" or entry_to_account_id == "" or entry_from_account_id == entry_to_account_id:
			_toast("请选择两个不同的账户")
			return
		var res2: Dictionary = app.db.add_transfer(entry_from_account_id, entry_to_account_id, cents, occ, home_note_text)
		if not res2.get("ok", false):
			_toast(str(res2.get("error", "保存失败")))
			return
		var t: Dictionary = res2["transfer"]
		if str(t.get("to_kind", "")) == ACCOUNT_CREDIT_VALUE:
			toast_text = "已记还款 · %s %s" % [str(t.get("to_name", "")), Money.format(cents)]
		else:
			toast_text = "已转账 %s → %s" % [str(t.get("from_name", "")), str(t.get("to_name", ""))]
	else:
		if entry_party_text.strip_edges() == "":
			_toast("请输入对方名称（例如：公司 / 朋友名字）")
			return
		if entry_from_account_id == "":
			_toast("请先到「资产」页添加账户")
			return
		if entry_category_id == "":
			_toast("请先选择这笔垫付 / 借出的用途分类")
			return
		var res3: Dictionary = app.db.add_receivable(entry_party_text, entry_party_kind, entry_category_id, cents, entry_from_account_id, occ, home_note_text)
		if not res3.get("ok", false):
			_toast(str(res3.get("error", "保存失败")))
			return
		var rk: String = str(res3["receivable"].get("kind", ""))
		if rk == "company":
			toast_text = "已记垫付 · 公司待报销 %s" % Money.format(cents)
		elif rk == "lend":
			toast_text = "已记借出 %s" % Money.format(cents)
		else:
			toast_text = "已记应收 %s" % Money.format(cents)
	home_amount_text = ""
	home_note_text = ""
	# Next entry defaults to today + current time again.
	entry_date = DateUtil.today_iso()
	entry_time = DateUtil.now_iso().substr(11, 5)
	app.notify_data_changed()
	_render()
	_toast(toast_text)


func _on_manage_categories_pressed() -> void:
	cat_kind = entry_kind
	cat_keyword = ""
	screen = "categories"
	_render()


# ===========================================================================
# Bills
# ===========================================================================

func _build_bills(page: VBoxContainer) -> void:
	_build_header(page, "账单", "按月回看收支、垫付与借出")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	page.add_child(scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	if bills_range_label != "":
		var range_card := UIKit.card(p, 12, 8)
		var rrow := HBoxContainer.new()
		rrow.add_theme_constant_override("separation", 6)
		range_card.add_child(rrow)
		var rlbl := UIKit.make_label("筛选期间：" + bills_range_label, p, 13, p.primary, true)
		rlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rrow.add_child(rlbl)
		var back_month := UIKit.ghost_button("回到按月", p, 13, p.primary, 36)
		back_month.pressed.connect(_clear_bills_range)
		rrow.add_child(back_month)
		body.add_child(range_card)
	else:
		body.add_child(_make_month_nav(bills_month, _on_bills_month_change))
	var summary_for_bills: Dictionary = app.db.range_summary(bills_range_start, bills_range_end) if bills_range_label != "" else app.db.month_summary(bills_month)
	body.add_child(_make_summary_card(summary_for_bills, "本期支出" if bills_range_label != "" else "本月支出"))

	# Search + filters
	var filter_card := UIKit.card(p, 12, 12)
	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 8)
	filter_card.add_child(fv)
	var search := UIKit.make_line_edit(p, "搜索备注、分类、账户、对方或金额", 15)
	search.text = bills_keyword
	search.custom_minimum_size = Vector2(0, 44)
	search.text_changed.connect(_on_bills_keyword_changed)
	fv.add_child(search)
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 8)
	fv.add_child(frow)

	var kind_opt := TouchOptionButton.new()
	kind_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kind_opt.custom_minimum_size = Vector2(0, 44)
	kind_opt.add_item("全部类型")
	kind_opt.add_item("只看支出")
	kind_opt.add_item("只看收入")
	kind_opt.add_item("只看垫付 / 借出")
	var kind_idx := 0
	if bills_kind == "expense":
		kind_idx = 1
	elif bills_kind == "income":
		kind_idx = 2
	elif bills_kind == "advance":
		kind_idx = 3
	kind_opt.select(kind_idx)
	kind_opt.item_selected.connect(_on_bills_kind_selected)
	frow.add_child(kind_opt)

	var cat_opt := TouchOptionButton.new()
	cat_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat_opt.custom_minimum_size = Vector2(0, 44)
	cat_opt.add_item("全部分类")
	cat_opt.set_item_metadata(0, "")
	var sel_idx := 0
	var idx := 1
	var cat_list_kind: String = "expense" if bills_kind == "advance" else bills_kind
	var top_list: Array = app.db.list_top_categories(cat_list_kind, true)
	var kprefix := ""
	for top in top_list:
		var cid: String = str(top["id"])
		if cat_list_kind == "":
			kprefix = "支·" if str(top["kind"]) == "expense" else "收·"
		else:
			kprefix = ""
		var suffix := "（停用）" if int(top["is_archived"]) != 0 else ""
		cat_opt.add_item(kprefix + str(top["name"]) + suffix)
		cat_opt.set_item_metadata(idx, cid)
		if cid == bills_category:
			sel_idx = idx
		idx += 1
		for ch in app.db.list_child_categories(cid, true):
			var chid: String = str(ch["id"])
			var chsuffix := "（停用）" if int(ch["is_archived"]) != 0 else ""
			cat_opt.add_item("　　└ " + str(ch["name"]) + chsuffix)
			cat_opt.set_item_metadata(idx, chid)
			if chid == bills_category:
				sel_idx = idx
			idx += 1
	if sel_idx == 0 and bills_category != "":
		bills_category = ""
	cat_opt.select(sel_idx)
	cat_opt.item_selected.connect(_on_bills_category_selected.bind(cat_opt))
	frow.add_child(cat_opt)
	body.add_child(filter_card)

	_bills_list_box = VBoxContainer.new()
	_bills_list_box.add_theme_constant_override("separation", 8)
	_bills_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_bills_list_box)
	_refresh_bills_list()
	body.add_child(UIKit.spacer(4))
	UIKit.make_scroll_drag_friendly(scroll)


func _on_bills_month_change(ym: String) -> void:
	bills_month = ym
	bills_range_start = ""
	bills_range_end = ""
	bills_range_label = ""
	_render()


func _clear_bills_range() -> void:
	bills_range_start = ""
	bills_range_end = ""
	bills_range_label = ""
	_render()


func _on_bills_kind_selected(index: int) -> void:
	bills_kind = ["", "expense", "income", "advance"][index] if index >= 0 and index <= 3 else ""
	_render()


func _on_bills_category_selected(index: int, opt: OptionButton) -> void:
	if index >= 0 and index < opt.get_item_count():
		bills_category = str(opt.get_item_metadata(index))
	_render()


func _on_bills_keyword_changed(text: String) -> void:
	bills_keyword = text
	_refresh_bills_list()


func _receivable_in_category(r: Dictionary, fcid: String) -> bool:
	if fcid == "":
		return true
	var rcid: String = str(r.get("category_id", ""))
	if rcid == "":
		return false
	if rcid == fcid:
		return true
	var fcat: Dictionary = app.db.get_category(fcid)
	if not fcat.is_empty() and str(fcat["parent_id"]) == "":
		return str(r.get("category_parent_id", "")) == fcid
	return false


func _receivable_matches_keyword(r: Dictionary, kw: String) -> bool:
	var kind_text := "公司垫付 垫付 待报销"
	var rk := str(r.get("kind", ""))
	if rk == "lend":
		kind_text = "借出 借给 借款 应收"
	elif rk == "other":
		kind_text = "其他应收 应收"
	var parts: Array = [
		str(r.get("party", "")), str(r.get("note", "")), _receivable_category_path(r),
		str(r.get("parent_name", "")), str(r.get("source_account_name", "")),
		kind_text, Money.format_number(int(r.get("principal_cents", 0))).replace(",", ""),
	]
	for part in parts:
		if kw in str(part).to_lower():
			return true
	return false


func _receivable_matches_bills(r: Dictionary) -> bool:
	var day: String = DateUtil.date_of(str(r["occurred_at"]))
	if bills_range_label != "":
		if day < bills_range_start or day > bills_range_end:
			return false
	else:
		if day.substr(0, 7) != bills_month:
			return false
	if bills_category != "" and not _receivable_in_category(r, bills_category):
		return false
	var kw: String = bills_keyword.strip_edges().to_lower()
	if kw != "" and not _receivable_matches_keyword(r, kw):
		return false
	return true


func _receivable_to_bill_entry(r: Dictionary) -> Dictionary:
	return {
		"__iou": true, "kind": "advance", "rec_kind": str(r["kind"]),
		"id": str(r["id"]), "party": str(r["party"]),
		"amount_cents": int(r["principal_cents"]), "paid_cents": int(r["paid_cents"]), "outstanding_cents": int(r["outstanding_cents"]),
		"occurred_at": str(r["occurred_at"]), "created_at": str(r["created_at"]), "note": str(r["note"]),
		"category_id": str(r.get("category_id", "")), "category_name": str(r.get("category_name", "")),
		"category_glyph": str(r.get("category_glyph", "")), "category_color": str(r.get("category_color", "")),
		"parent_name": str(r.get("parent_name", "")), "account_name": str(r.get("source_account_name", "")),
	}


func _bill_entry_compare(a: Dictionary, b: Dictionary) -> bool:
	var ao: String = str(a["occurred_at"])
	var bo: String = str(b["occurred_at"])
	if ao != bo:
		return ao > bo
	var ac: String = str(a.get("created_at", ""))
	var bc: String = str(b.get("created_at", ""))
	if ac != bc:
		return ac > bc
	return str(a["id"]) > str(b["id"])


func _make_bill_entry_row(entry: Dictionary) -> Button:
	if bool(entry.get("__iou", false)):
		return _make_receivable_bill_row(entry)
	return _make_record_row(entry)


func _refresh_bills_list() -> void:
	if _bills_list_box == null or not is_instance_valid(_bills_list_box):
		return
	for c in _bills_list_box.get_children():
		_bills_list_box.remove_child(c)
		c.queue_free()
	var filter := {
		"kind": bills_kind,
		"category_id": bills_category,
		"keyword": bills_keyword,
	}
	if bills_range_label != "":
		filter["start_date"] = bills_range_start
		filter["end_date"] = bills_range_end
	else:
		filter["month"] = bills_month
	var recs: Array = app.db.list_records(filter)
	# Advances / lending are not income or expense, but they belong in the monthly ledger feed.
	var ious: Array = []
	if bills_kind == "" or bills_kind == "advance":
		for r in app.db.list_receivables(true):
			if _receivable_matches_bills(r):
				ious.append(_receivable_to_bill_entry(r))
	var entries: Array = recs + ious
	entries.sort_custom(_bill_entry_compare)
	if entries.is_empty():
		var filtered: bool = bills_kind != "" or bills_category != "" or bills_keyword.strip_edges() != ""
		if filtered:
			_bills_list_box.add_child(_make_empty_card("没有符合条件的账目", "试试切换筛选条件或清空搜索词"))
		else:
			_bills_list_box.add_child(_make_empty_card("这个月还没有记账", "去「记账」页记下第一笔吧"))
		UIKit.make_drag_friendly(_bills_list_box)
		return
	# Group by day (entries are already sorted newest first)
	var group_date := ""
	var group_box: VBoxContainer = null
	for entry in entries:
		var date_str: String = DateUtil.date_of(str(entry["occurred_at"]))
		if date_str != group_date:
			group_date = date_str
			var header := HBoxContainer.new()
			header.add_theme_constant_override("separation", 8)
			header.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var dl := UIKit.make_label(DateUtil.pretty_date(date_str), p, 14, p.muted, true)
			header.add_child(dl)
			header.add_child(UIKit.hspacer())
			var totals := UIKit.make_label("", p, 12, p.muted)
			totals.name = "Totals"
			header.add_child(totals)
			_bills_list_box.add_child(header)
			group_box = VBoxContainer.new()
			group_box.add_theme_constant_override("separation", 6)
			group_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			group_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_bills_list_box.add_child(group_box)
			_bills_list_box.add_child(UIKit.spacer(2))
		group_box.add_child(_make_bill_entry_row(entry))
	# Fill per-day personal income/expense totals (advances / lending excluded).
	for header in _bills_list_box.get_children():
		if header is HBoxContainer:
			var lbl := header.get_node_or_null("Totals") as Label
			if lbl == null:
				continue
			var title_text: String = (header.get_child(0) as Label).text
			for pair in _group_totals(entries):
				if pair[0] == title_text:
					lbl.text = pair[1]
					break
	UIKit.make_drag_friendly(_bills_list_box)


func _group_totals(recs: Array) -> Array:
	var result: Array = []
	var current_date := ""
	var exp := 0
	var inc := 0
	for rec in recs:
		if bool(rec.get("__iou", false)):
			continue
		var ds: String = DateUtil.date_of(str(rec["occurred_at"]))
		if ds != current_date:
			if current_date != "":
				result.append([DateUtil.pretty_date(current_date), _totals_text(exp, inc)])
			current_date = ds
			exp = 0
			inc = 0
		if str(rec["kind"]) == "expense":
			exp += int(rec["amount_cents"])
		else:
			inc += int(rec["amount_cents"])
	if current_date != "":
		result.append([DateUtil.pretty_date(current_date), _totals_text(exp, inc)])
	return result


func _totals_text(exp: int, inc: int) -> String:
	var parts: Array = []
	if exp > 0:
		parts.append("支 " + Money.format(exp))
	if inc > 0:
		parts.append("收 " + Money.format(inc))
	return "  ·  ".join(parts)


func _make_record_row(rec: Dictionary) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 68)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_button(btn, p, p.surface, p.text, 16, 14, false, p.border, 1, 0, 0)
	var row := UIKit.button_content(btn, p, 12, 10)
	var color: Color = UIKit.hex_color(str(rec.get("category_color", "#9B958A")))
	row.add_child(UIKit.glyph_circle(str(rec.get("category_glyph", "?")), color, 40, 17))
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(texts)
	var display_name: String = str(rec.get("category_name", "未分类"))
	var parent_name: String = str(rec.get("parent_name", ""))
	if parent_name == "<null>":
		parent_name = ""
	if parent_name != "":
		display_name = "%s · %s" % [parent_name, display_name]
	var name_lbl := UIKit.make_label(display_name, p, 17, p.text, true)
	name_lbl.clip_text = true
	texts.add_child(name_lbl)
	var sub_text: String = DateUtil.time_of(str(rec["occurred_at"]))
	var acc_name: String = str(rec.get("account_name", ""))
	if acc_name != "":
		sub_text += "  ·  " + acc_name
	var note_text: String = str(rec["note"])
	if note_text != "":
		sub_text += "  ·  " + note_text
	var sub_lbl := UIKit.make_label(sub_text, p, 13, p.muted)
	sub_lbl.clip_text = true
	texts.add_child(sub_lbl)
	var kind: String = str(rec["kind"])
	var amt_lbl := UIKit.make_label(Money.signed(int(rec["amount_cents"]), kind), p, 18, p.expense if kind == "expense" else p.income, true)
	amt_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(amt_lbl)
	btn.pressed.connect(_open_record_editor.bind(str(rec["id"])))
	return btn



func _make_receivable_bill_row(rec: Dictionary) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 74)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_button(btn, p, p.surface, p.text, 16, 14, false, p.border, 1, 0, 0)
	var row := UIKit.button_content(btn, p, 12, 10)
	var color: Color = p.primary
	if str(rec.get("category_color", "")) != "":
		color = UIKit.hex_color(str(rec["category_color"]))
	var glyph: String = str(rec.get("category_glyph", ""))
	if glyph == "":
		glyph = "应"
	row.add_child(UIKit.glyph_circle(glyph, color, 40, 17))
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(texts)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	title_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(title_row)
	var badge_text := "垫付"
	var rk: String = str(rec.get("rec_kind", ""))
	if rk == "lend":
		badge_text = "借出"
	elif rk == "other":
		badge_text = "应收"
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("panel", UIKit.box(p.primary, 6, Color(0, 0, 0, 0), 0, 5, 1))
	var badge_lbl := UIKit.make_label(badge_text, p, 11, Color("#FFFFFF"), true)
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(badge_lbl)
	title_row.add_child(badge)
	var title_text := "%s · %s" % [str(rec["party"]), _receivable_category_path(rec)]
	var name_lbl := UIKit.make_label(title_text, p, 16, p.text, true)
	name_lbl.clip_text = true
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(name_lbl)
	var sub_text: String = DateUtil.time_of(str(rec["occurred_at"]))
	var acc_name: String = str(rec.get("account_name", ""))
	if acc_name != "":
		sub_text += "  ·  " + acc_name
	var note_text: String = str(rec.get("note", ""))
	if note_text != "":
		sub_text += "  ·  " + note_text
	var outstanding: int = int(rec.get("outstanding_cents", 0))
	var sub_lbl := UIKit.make_label(sub_text, p, 12, p.muted)
	sub_lbl.clip_text = true
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(sub_lbl)
	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 1)
	right_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(right_col)
	var amt_lbl := UIKit.make_label(Money.format(int(rec["amount_cents"])), p, 17, p.primary, true)
	amt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.add_child(amt_lbl)
	var status_lbl := UIKit.make_label("还欠 " + Money.format(outstanding) if outstanding > 0 else "已结清", p, 11, p.primary if outstanding > 0 else p.muted, outstanding > 0)
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.add_child(status_lbl)
	btn.pressed.connect(_open_receivable_editor.bind(str(rec["id"])))
	return btn


# ===========================================================================
# Stats
# ===========================================================================

func _stats_range() -> Dictionary:
	var anchor: String = stats_anchor if stats_anchor != "" else DateUtil.today_iso()
	if stats_period == "week":
		var ws: String = DateUtil.start_of_week(anchor)
		var we: String = DateUtil.end_of_week(anchor)
		return {
			"start": ws, "end": we, "title": DateUtil.week_title(ws, we),
			"prev_start": DateUtil.add_days(ws, -7), "prev_end": DateUtil.add_days(ws, -1),
			"compare": "上周", "exp_title": "本周支出", "flow_title": "本周资金动态",
			"current": DateUtil.today_iso() >= ws and DateUtil.today_iso() <= we,
		}
	if stats_period == "year":
		var y: int = int(anchor.substr(0, 4))
		return {
			"start": "%04d-01-01" % y, "end": "%04d-12-31" % y, "title": "%d年" % y,
			"prev_start": "%04d-01-01" % (y - 1), "prev_end": "%04d-12-31" % (y - 1),
			"compare": "上年", "exp_title": "本年支出", "flow_title": "本年资金动态",
			"current": y == int(DateUtil.today_iso().substr(0, 4)),
		}
	var ym: String = DateUtil.month_of(anchor)
	var b: Array = DateUtil.month_bounds(ym)
	var prev_ym: String = DateUtil.add_months(ym, -1)
	var pb: Array = DateUtil.month_bounds(prev_ym)
	return {
		"start": str(b[0]), "end": str(b[1]), "title": DateUtil.month_title(ym),
		"prev_start": str(pb[0]), "prev_end": str(pb[1]),
		"compare": "上月", "exp_title": "本月支出", "flow_title": "本月资金动态",
		"current": ym == DateUtil.month_of(DateUtil.today_iso()),
	}


func _on_stats_period_change(period: String) -> void:
	if period != "week" and period != "month" and period != "year":
		return
	stats_period = period
	stats_anchor = DateUtil.today_iso()
	_render()


func _on_stats_shift(delta: int) -> void:
	var anchor: String = stats_anchor if stats_anchor != "" else DateUtil.today_iso()
	if stats_period == "week":
		stats_anchor = DateUtil.add_days(anchor, 7 * delta)
	elif stats_period == "year":
		stats_anchor = DateUtil.add_years(anchor, delta)
	else:
		var ym: String = DateUtil.add_months(DateUtil.month_of(anchor), delta)
		stats_anchor = ym + "-01"
	_render()


func _on_stats_month_change(ym: String) -> void:
	stats_period = "month"
	stats_anchor = ym + "-01"
	_render()


func _make_metric_cell(title: String, value_text: String, color: Color, value_size: int = 18) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UIKit.make_label(title, p, 12, p.muted))
	var val := UIKit.make_label(value_text, p, value_size, color, true)
	val.clip_text = true
	v.add_child(val)
	return v


func _make_assets_snapshot_card() -> PanelContainer:
	var s: Dictionary = app.db.financial_summary()
	var card := UIKit.card(p, 16, 14)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	v.add_child(UIKit.make_label("当前资产与负债", p, 15, p.text, true))
	var formula := UIKit.make_label("实际净资产 = 现有资金 + 应收 − 负债", p, 11, p.muted)
	v.add_child(formula)
	var nw: int = int(s["net_worth"])
	v.add_child(UIKit.make_label(Money.format(nw), p, 30, p.expense if nw < 0 else p.primary, true))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(grid)
	grid.add_child(_make_metric_cell("现有资金（现金/微信/支付宝/银行卡）", Money.format(int(s["funds"])), p.primary, 16))
	grid.add_child(_make_metric_cell("别人 / 公司欠我（应收）", Money.format(int(s["receivables"])), p.income, 16))
	grid.add_child(_make_metric_cell("我欠多少（信用 + 私人借款）", Money.format(int(s["liabilities"])), p.expense, 16))
	grid.add_child(_make_metric_cell("其中：公司待报销", Money.format(int(s["company_pending"])), p.income, 16))
	return card


func _build_stats(page: VBoxContainer) -> void:
	_build_header(page, "统计", "按周 / 月 / 年看消费，也看资产和欠款")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	page.add_child(scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	body.add_child(_make_segments([{"id": "week", "label": "周统计"}, {"id": "month", "label": "月统计"}, {"id": "year", "label": "年统计"}], stats_period, _on_stats_period_change))
	var rng: Dictionary = _stats_range()
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 8)
	nav.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(nav)
	var prev_btn := UIKit.secondary_button("‹", p, 22, 42)
	prev_btn.custom_minimum_size = Vector2(46, 42)
	prev_btn.pressed.connect(_on_stats_shift.bind(-1))
	nav.add_child(prev_btn)
	var title_lbl := UIKit.make_label(str(rng["title"]), p, 18, p.text, true)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nav.add_child(title_lbl)
	var next_btn := UIKit.secondary_button("›", p, 22, 42)
	next_btn.custom_minimum_size = Vector2(46, 42)
	next_btn.pressed.connect(_on_stats_shift.bind(1))
	nav.add_child(next_btn)
	if not bool(rng["current"]):
		var back_cur := UIKit.ghost_button("回到当前", p, 13, p.primary, 32)
		back_cur.pressed.connect(func(): stats_anchor = DateUtil.today_iso(); _render())
		body.add_child(back_cur)

	var summary: Dictionary = app.db.range_summary(str(rng["start"]), str(rng["end"]))
	body.add_child(_make_summary_card(summary, str(rng["exp_title"])))
	body.add_child(_make_assets_snapshot_card())

	# Period-over-period comparison
	var prev_summary: Dictionary = app.db.range_summary(str(rng["prev_start"]), str(rng["prev_end"]))
	var diff: int = int(summary[stats_kind]) - int(prev_summary[stats_kind])
	var kind_word: String = "支出" if stats_kind == "expense" else "收入"
	var compare_word: String = str(rng["compare"])
	var compare_text: String
	var compare_color: Color = p.muted
	if diff > 0:
		compare_text = "较%s多%s %s" % [compare_word, "花" if stats_kind == "expense" else "收入", Money.format(diff)]
		compare_color = p.expense if stats_kind == "expense" else p.income
	elif diff < 0:
		compare_text = "较%s少%s %s" % [compare_word, "花" if stats_kind == "expense" else "收入", Money.format(-diff)]
		compare_color = p.income
	else:
		compare_text = "与%s持平" % compare_word
	var cmp_card := UIKit.card(p, 14, 10)
	var cmp_row := HBoxContainer.new()
	cmp_row.add_theme_constant_override("separation", 8)
	cmp_card.add_child(cmp_row)
	var cmp_l := UIKit.make_label("%s · 对比%s" % [kind_word, compare_word], p, 13, p.muted)
	cmp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmp_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cmp_row.add_child(cmp_l)
	cmp_row.add_child(UIKit.make_label(compare_text, p, 14, compare_color, true))
	body.add_child(cmp_card)

	# Flows that are not personal income/expense
	var flows: Dictionary = app.db.period_flow_summary(str(rng["start"]), str(rng["end"]))
	var flow_card := UIKit.card(p, 14, 12)
	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 8)
	flow_card.add_child(fv)
	fv.add_child(UIKit.make_label(str(rng["flow_title"]), p, 15, p.text, true))
	var fgrid := GridContainer.new()
	fgrid.columns = 3
	fgrid.add_theme_constant_override("h_separation", 8)
	fgrid.add_theme_constant_override("v_separation", 8)
	fgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fv.add_child(fgrid)
	fgrid.add_child(_make_metric_cell("信用还款", Money.format(int(flows["repay_credit"])), p.expense, 14))
	fgrid.add_child(_make_metric_cell("其他转账", Money.format(int(flows["transfer_other"])), p.text, 14))
	fgrid.add_child(_make_metric_cell("垫付 / 借出", Money.format(int(flows["advance_out"])), p.income, 14))
	fgrid.add_child(_make_metric_cell("收回款项", Money.format(int(flows["collected"])), p.income, 14))
	fgrid.add_child(_make_metric_cell("私人借入", Money.format(int(flows["borrow_in"])), p.text, 14))
	fgrid.add_child(_make_metric_cell("归还借款", Money.format(int(flows["repay_personal"])), p.expense, 14))
	var flow_note := UIKit.make_label("这些是资金在账户 / 往来之间移动，不计入个人收入和消费支出。", p, 11, p.muted)
	flow_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fv.add_child(flow_note)
	body.add_child(flow_card)

	# Advances / money lent statistics for the selected week / month / year (not personal expense).
	_build_advance_stats(body, rng)

	body.add_child(_make_segments([{"id": "expense", "label": "支出分析"}, {"id": "income", "label": "收入分析"}], stats_kind, _on_stats_kind_change))

	var stats: Array = app.db.category_stats_range(str(rng["start"]), str(rng["end"]), stats_kind)
	var kind_total: int = int(summary[stats_kind])
	var accent: Color = p.expense if stats_kind == "expense" else p.income

	# Donut chart card
	var chart_card := UIKit.card(p, 16, 14)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	chart_card.add_child(cv)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	cv.add_child(title_row)
	var chart_title := UIKit.make_label("支出构成" if stats_kind == "expense" else "收入构成", p, 16, p.text, true)
	chart_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(chart_title)
	title_row.add_child(UIKit.make_label(Money.format(kind_total), p, 16, accent, true))
	if stats.is_empty():
		var none_lbl := UIKit.make_label("本期还没有%s记录" % kind_word, p, 14, p.muted)
		none_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none_lbl.custom_minimum_size = Vector2(0, 100)
		none_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cv.add_child(none_lbl)
	else:
		var donut := DonutChart.new()
		cv.add_child(donut)
		var items: Array = []
		for st in stats:
			items.append({"color": UIKit.hex_color(str(st["category_color"])), "total": int(st["total"])})
		donut.set_chart(items, p.surface_alt)
	body.add_child(chart_card)

	# Ranking
	if not stats.is_empty():
		var rank_card := UIKit.card(p, 14, 10)
		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", 2)
		rank_card.add_child(rv)
		rv.add_child(UIKit.make_label("分类排行（点一项看对应流水）", p, 15, p.text, true))
		for st in stats:
			rv.add_child(_make_rank_row(st, kind_total))
		body.add_child(rank_card)

	# Bars: week=7 days, month=days of month, year=12 months
	var values: Array = []
	var labels: Array = []
	var highlight: int = -1
	var max_v: int = 0
	var bars_title := ""
	var today_str: String = DateUtil.today_iso()
	if stats_period == "week":
		var ws: String = str(rng["start"])
		var daily_w: Dictionary = app.db.daily_totals_range(ws, str(rng["end"]), stats_kind)
		var week_names: Array = ["一", "二", "三", "四", "五", "六", "日"]
		for i in range(7):
			var d: String = DateUtil.add_days(ws, i)
			var v: int = int(daily_w.get(d, 0))
			values.append(float(v))
			labels.append(week_names[i])
			max_v = max(max_v, v)
			if d == today_str:
				highlight = i
		bars_title = "每日%s（周一到周日）" % kind_word
	elif stats_period == "month":
		var ym: String = DateUtil.month_of(str(rng["start"]))
		var days: int = DateUtil.days_in_month(int(ym.substr(0, 4)), int(ym.substr(5, 2)))
		var daily: Dictionary = app.db.daily_totals_range(str(rng["start"]), str(rng["end"]), stats_kind)
		for i in range(days):
			var day_key: String = "%s-%02d" % [ym, i + 1]
			var v2: int = int(daily.get(day_key, 0))
			values.append(float(v2))
			var lab := ""
			if i == 0 or i == 4 or i == 9 or i == 14 or i == 19 or i == 24 or i == days - 1:
				lab = str(i + 1)
			labels.append(lab)
			max_v = max(max_v, v2)
			if day_key == today_str:
				highlight = i
		bars_title = "本月每日%s" % kind_word
	else:
		var y: int = int(str(rng["start"]).substr(0, 4))
		var monthly: Dictionary = app.db.monthly_totals_range(str(rng["start"]), str(rng["end"]), stats_kind)
		for m in range(1, 13):
			var mk: String = "%04d-%02d" % [y, m]
			var v3: int = int(monthly.get(mk, 0))
			values.append(float(v3))
			labels.append("%d月" % m)
			max_v = max(max_v, v3)
			if y == int(today_str.substr(0, 4)) and m == int(today_str.substr(5, 2)):
				highlight = m - 1
		bars_title = "本年每月%s" % kind_word
	var bar_card := UIKit.card(p, 16, 14)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bar_card.add_child(bv)
	bv.add_child(UIKit.make_label(bars_title, p, 16, p.text, true))
	var bars := DailyBars.new()
	bv.add_child(bars)
	bars.set_data(values, labels, accent, p.surface_alt, p.muted, highlight, accent.lightened(0.15) if p.dark else accent.darkened(0.15), Money.format(max_v) if max_v > 0 else "")
	body.add_child(bar_card)
	body.add_child(UIKit.spacer(6))
	UIKit.make_scroll_drag_friendly(scroll)


func _make_advance_party_row(pe: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kind: String = str(pe.get("kind", "company"))
	var glyph := "公"
	var color: Color = p.primary
	if kind == "lend":
		glyph = "借"
		color = p.income
	elif kind == "other":
		glyph = "应"
		color = p.muted
	row.add_child(UIKit.glyph_circle(glyph, color, 34, 14))
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 1)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tv)
	var kind_lbl := "公司垫付" if kind == "company" else ("借出" if kind == "lend" else "其他应收")
	var title := UIKit.make_label("%s · %s" % [str(pe.get("party", "")), kind_lbl], p, 14, p.text, true)
	title.clip_text = true
	tv.add_child(title)
	var sub_text := "本期 %d 笔 · 累计已收 %s" % [int(pe.get("count", 0)), Money.format(int(pe.get("paid_cents", 0)))]
	var sub := UIKit.make_label(sub_text, p, 11, p.muted)
	sub.clip_text = true
	tv.add_child(sub)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 0)
	rv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(rv)
	var total_lbl := UIKit.make_label(Money.format(int(pe.get("total", 0))), p, 14, p.text, true)
	total_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(total_lbl)
	var outstanding: int = int(pe.get("outstanding_cents", 0))
	var status_lbl := UIKit.make_label("还欠 " + Money.format(outstanding) if outstanding > 0 else "已结清", p, 10, p.primary if outstanding > 0 else p.muted, outstanding > 0)
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(status_lbl)
	return row


func _build_advance_stats(body: VBoxContainer, rng: Dictionary) -> void:
	var adv: Dictionary = app.db.receivable_period_summary(str(rng["start"]), str(rng["end"]))
	var period_label: String = str(rng["exp_title"]).replace("支出", "")
	var card := UIKit.card(p, 14, 12)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	var title := UIKit.make_label("垫付 / 借出统计（%s）" % period_label, p, 16, p.text, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.clip_text = true
	head.add_child(title)
	head.add_child(UIKit.make_label("共 %d 笔" % int(adv["advance_count"]), p, 12, p.muted))
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	v.add_child(top_row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 1)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(left)
	left.add_child(UIKit.make_label("本期垫出合计（本金）", p, 12, p.muted))
	left.add_child(UIKit.make_label(Money.format(int(adv["advance_out"])), p, 26, p.primary, true))
	top_row.add_child(_make_metric_cell("本期已收回", Money.format(int(adv["collected"])), p.income, 15))
	var kgrid := GridContainer.new()
	kgrid.columns = 3
	kgrid.add_theme_constant_override("h_separation", 8)
	kgrid.add_theme_constant_override("v_separation", 8)
	kgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(kgrid)
	kgrid.add_child(_make_metric_cell("公司垫付（%d 笔）" % int(adv["company_count"]), Money.format(int(adv["company_out"])), p.primary, 14))
	kgrid.add_child(_make_metric_cell("借给他人（%d 笔）" % int(adv["lend_count"]), Money.format(int(adv["lend_out"])), p.income, 14))
	kgrid.add_child(_make_metric_cell("其他应收（%d 笔）" % int(adv["other_count"]), Money.format(int(adv["other_out"])), p.text, 14))
	v.add_child(UIKit.diverging_rule(p))
	var sgrid := GridContainer.new()
	sgrid.columns = 2
	sgrid.add_theme_constant_override("h_separation", 8)
	sgrid.add_theme_constant_override("v_separation", 8)
	sgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(sgrid)
	sgrid.add_child(_make_metric_cell("当前未收回（实时）", Money.format(int(adv["current_outstanding"])), p.text, 16))
	sgrid.add_child(_make_metric_cell("其中公司待报销", Money.format(int(adv["current_company_pending"])), p.primary, 16))
	var note := UIKit.make_label("只统计垫付 / 借出的应收本金，不算个人支出；本期已收回包含收回以前垫出的款项，当前未收回为实时全部应收。", p, 11, p.muted)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)
	if int(adv["advance_count"]) == 0:
		var none_lbl := UIKit.make_label("%s没有垫付 / 借出记录。" % period_label, p, 12, p.muted)
		v.add_child(none_lbl)
	body.add_child(card)
	var cats: Array = adv["by_category"]
	if not cats.is_empty():
		var ccard := UIKit.card(p, 12, 10)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		ccard.add_child(cv)
		var ch := HBoxContainer.new()
		ch.add_theme_constant_override("separation", 6)
		cv.add_child(ch)
		var ctitle := UIKit.make_label("按用途分类（%s垫出）" % period_label, p, 15, p.text, true)
		ctitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ctitle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ch.add_child(ctitle)
		ch.add_child(UIKit.make_label("点分类看账单", p, 11, p.muted))
		for st in cats:
			cv.add_child(_make_rank_row(st, int(adv["advance_out"]), "advance"))
		body.add_child(ccard)
	var parties: Array = adv["by_party"]
	if not parties.is_empty():
		var pcard := UIKit.card(p, 14, 12)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 8)
		pcard.add_child(pv)
		var ph := HBoxContainer.new()
		ph.add_theme_constant_override("separation", 6)
		pv.add_child(ph)
		var ptitle := UIKit.make_label("按对方看（%s垫出）" % period_label, p, 15, p.text, true)
		ptitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ph.add_child(ptitle)
		ph.add_child(UIKit.make_label("金额为本金", p, 11, p.muted))
		for pe in parties:
			pv.add_child(_make_advance_party_row(pe))
		body.add_child(pcard)


func _on_stats_kind_change(kind: String) -> void:
	stats_kind = kind
	_render()


func _make_rank_row(st: Dictionary, total: int, kind_for_bills: String = "") -> Button:
	var kids_list: Array = st.get("children", [])
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 72 if kids_list.size() > 0 else 54)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_button(btn, p, Color(0, 0, 0, 0), p.text, 15, 10, false, Color(0, 0, 0, 0), 0, 0, 0)
	btn.add_theme_stylebox_override("hover", UIKit.box(Color(p.text, 0.04), 10, Color(0, 0, 0, 0), 0, 0, 0))
	btn.add_theme_stylebox_override("pressed", UIKit.box(Color(p.text, 0.08), 10, Color(0, 0, 0, 0), 0, 0, 0))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 2)
	margin.add_theme_constant_override("margin_right", 2)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var glyph_lbl := UIKit.make_label(str(st.get("category_glyph", "?")), p, 14, UIKit.hex_color(str(st.get("category_color", "#9B958A"))), true)
	glyph_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glyph_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(glyph_lbl)
	var name_lbl := UIKit.make_label(str(st.get("category_name", "未分类")), p, 15, p.text, true)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(name_lbl)
	var pct: float = 0.0
	if total > 0:
		pct = 100.0 * float(st["total"]) / float(total)
	var pct_lbl := UIKit.make_label("%.1f%%" % pct, p, 12, p.muted)
	pct_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pct_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(pct_lbl)
	var amt_lbl := UIKit.make_label(Money.format(int(st["total"])), p, 15, p.text, true)
	amt_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(amt_lbl)
	if kids_list.size() > 0:
		var parts: Array = []
		for ch in kids_list:
			parts.append("%s %s" % [str(ch["category_name"]), Money.format(int(ch["total"]))])
		if parts.size() > 3:
			parts = parts.slice(0, 3)
			parts.append("等%d项" % kids_list.size())
		var kids_lbl := UIKit.make_label(" · ".join(parts), p, 11, p.muted)
		kids_lbl.clip_text = true
		kids_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(kids_lbl)
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = max(int(total), 1)
	bar.value = int(st["total"])
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 7)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c: Color = UIKit.hex_color(str(st.get("category_color", "#9B958A")))
	bar.add_theme_stylebox_override("background", UIKit.box(p.surface_alt, 4, Color(0, 0, 0, 0), 0, 0, 0))
	bar.add_theme_stylebox_override("fill", UIKit.box(c, 4, Color(0, 0, 0, 0), 0, 0, 0))
	v.add_child(bar)
	btn.pressed.connect(_on_rank_pressed.bind(str(st["category_id"]), kind_for_bills))
	return btn


func _on_rank_pressed(cid: String, kind_override: String = "") -> void:
	var rng: Dictionary = _stats_range()
	bills_month = DateUtil.month_of(str(rng["start"]))
	bills_kind = kind_override if kind_override != "" else stats_kind
	bills_category = cid
	bills_keyword = ""
	if stats_period == "month":
		bills_range_start = ""
		bills_range_end = ""
		bills_range_label = ""
	else:
		bills_range_start = str(rng["start"])
		bills_range_end = str(rng["end"])
		bills_range_label = str(rng["title"])
	screen = "bills"
	_render()


# ===========================================================================
# Assets page: net worth, accounts, receivables (IOUs), payables (borrowings)
# ===========================================================================

func _parse_cents_allow_zero(text: String) -> int:
	var s := text.strip_edges()
	if s == "":
		return 0
	var clean := s.replace(",", "").replace("，", "").replace("¥", "").replace("￥", "").replace(" ", "")
	if clean == "0" or clean == "0." or clean == "0.0" or clean == "0.00":
		return 0
	return Money.parse_to_cents(text)


func _account_subtype_label(kind: String, subtype: String) -> String:
	if kind == "asset":
		match subtype:
			"cash": return "现金"
			"wallet": return "电子钱包"
			"bank": return "银行卡"
			_: return "其他资金"
	match subtype:
		"huabei": return "花呗"
		"credit": return "信用卡"
		_: return "其他信用"


func _receivable_kind_label(kind: String) -> String:
	match kind:
		"company": return "公司垫付"
		"lend": return "借出"
		_: return "其他应收"


func _build_assets(page: VBoxContainer) -> void:
	_build_header(page, "资产", "现有资金 + 应收 − 负债 = 实际净资产")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	page.add_child(scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	body.add_child(_make_assets_snapshot_card())

	# Accounts header
	var a_head := HBoxContainer.new()
	a_head.add_theme_constant_override("separation", 6)
	body.add_child(a_head)
	var a_title := UIKit.make_label("我的账户", p, 17, p.text, true)
	a_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	a_head.add_child(a_title)
	var add_acc := UIKit.ghost_button("+ 添加账户", p, 14, p.primary, 36)
	add_acc.pressed.connect(_open_account_editor.bind(""))
	a_head.add_child(add_acc)

	var accounts: Array = app.db.list_accounts(true)
	var groups := [["cash", "现金"], ["wallet", "电子钱包（微信 / 支付宝等）"], ["bank", "银行卡"], ["other", "其他资金"]]
	var has_asset := false
	for g in groups:
		var list: Array = []
		for a in accounts:
			if str(a["kind"]) == "asset" and str(a["subtype"]) == str(g[0]):
				list.append(a)
		if list.size() == 0:
			continue
		has_asset = true
		var gl := UIKit.make_label(str(g[1]), p, 12, p.muted, true)
		body.add_child(gl)
		for a in list:
			body.add_child(_make_account_row(a))
	if not has_asset:
		body.add_child(UIKit.make_label("还没有资金账户，点右上角「+ 添加账户」。", p, 13, p.muted))
	var credits: Array = []
	for a in accounts:
		if str(a["kind"]) == "credit":
			credits.append(a)
	if credits.size() > 0:
		var cl := UIKit.make_label("信用账户（花呗 / 信用卡）", p, 12, p.muted, true)
		body.add_child(cl)
		for a in credits:
			body.add_child(_make_account_row(a))
	var transfer_btn := UIKit.secondary_button("查看还款 / 转账记录（%d）" % app.db.list_transfers().size(), p, 14, 42)
	transfer_btn.pressed.connect(_open_transfers_modal)
	body.add_child(transfer_btn)

	# IOUs header
	var iou_head := HBoxContainer.new()
	iou_head.add_theme_constant_override("separation", 6)
	body.add_child(iou_head)
	var iou_title := UIKit.make_label("往来款项", p, 17, p.text, true)
	iou_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	iou_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	iou_head.add_child(iou_title)
	var settle_btn := UIKit.ghost_button("隐藏已结清" if assets_show_settled else "显示已结清", p, 13, p.primary, 36)
	settle_btn.pressed.connect(func(): assets_show_settled = not assets_show_settled; _render())
	iou_head.add_child(settle_btn)

	# Receivables
	var r_head := HBoxContainer.new()
	r_head.add_theme_constant_override("separation", 6)
	body.add_child(r_head)
	var r_title := UIKit.make_label("别人 / 公司欠我", p, 15, p.primary, true)
	r_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r_head.add_child(r_title)
	var add_recv := UIKit.ghost_button("+ 记应收", p, 13, p.primary, 36)
	add_recv.pressed.connect(_open_receivable_editor.bind(""))
	r_head.add_child(add_recv)
	var recs_all: Array = app.db.list_receivables(true)
	var recs_show: Array = []
	for r in recs_all:
		if int(r["outstanding_cents"]) > 0 or assets_show_settled:
			recs_show.append(r)
	for r in recs_show:
		body.add_child(_make_receivable_row(r))
	if recs_show.is_empty():
		var rhint := UIKit.make_label("还没有应收。替公司垫付或用现金/花呗借出后，在这里记一笔。", p, 12, p.muted)
		rhint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(rhint)

	# Payables
	var p_head := HBoxContainer.new()
	p_head.add_theme_constant_override("separation", 6)
	body.add_child(p_head)
	var p_title := UIKit.make_label("我欠别人（私人借入）", p, 15, p.expense, true)
	p_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p_head.add_child(p_title)
	var add_pay := UIKit.ghost_button("+ 记录借入", p, 13, p.expense, 36)
	add_pay.pressed.connect(_open_payable_editor.bind(""))
	p_head.add_child(add_pay)
	var pays_all: Array = app.db.list_payables(true)
	var pays_show: Array = []
	for pb in pays_all:
		if int(pb["outstanding_cents"]) > 0 or assets_show_settled:
			pays_show.append(pb)
	for pb in pays_show:
		body.add_child(_make_payable_row(pb))
	if pays_show.is_empty():
		var phint := UIKit.make_label("还没有私人借入。花呗 / 信用卡欠款在「信用账户」里自动统计；私人借款可记在这里。", p, 12, p.muted)
		phint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(phint)

	var footer := UIKit.make_label("说明：还信用卡和公司报销是两件事，互不冲销；用信用卡垫付后，先记「还款」减少信用欠款，公司未报销前应收仍会保留。用「垫付/借出」记的应收可以随时编辑金额、来源账户和对方，也可以分多次收款。", p, 12, p.muted)
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(footer)
	body.add_child(UIKit.spacer(6))
	UIKit.make_scroll_drag_friendly(scroll)


func _make_account_row(a: Dictionary) -> Button:
	var archived: bool = int(a["is_archived"]) != 0
	var kind: String = str(a["kind"])
	var bal: int = int(a["balance_cents"])
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 62)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_button(btn, p, p.surface, p.text, 15, 14, false, p.border, 1, 0, 0)
	var row := UIKit.button_content(btn, p, 12, 8)
	row.add_child(UIKit.glyph_circle(str(a["glyph"]), UIKit.hex_color(str(a["color"])), 36, 15))
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 1)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(texts)
	var title := str(a["name"]) + ("（已停用）" if archived else "")
	texts.add_child(UIKit.make_label(title, p, 16, p.muted if archived else p.text, true))
	var sub := _account_subtype_label(kind, str(a["subtype"]))
	if kind == "credit":
		var lim: int = int(a["credit_limit_cents"])
		if lim > 0:
			sub += " · 可用额度 %s" % Money.format(max(lim + bal, 0))
	else:
		sub += " · 资金账户"
	texts.add_child(UIKit.make_label(sub, p, 11, p.muted))
	var val_col := VBoxContainer.new()
	val_col.add_theme_constant_override("separation", 0)
	val_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	val_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(val_col)
	var val_text := ""
	var val_color: Color = p.primary
	if kind == "credit":
		if bal < 0:
			val_text = "欠 " + Money.format(-bal)
			val_color = p.expense
		elif bal > 0:
			val_text = "多还 " + Money.format(bal)
			val_color = p.income
		else:
			val_text = "欠 ¥0.00"
			val_color = p.muted
	else:
		val_text = Money.format(bal)
		val_color = p.expense if bal < 0 else p.primary
	var val_lbl := UIKit.make_label(val_text, p, 16, val_color, true)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val_col.add_child(val_lbl)
	var kind_tag := UIKit.make_label("信用账户" if kind == "credit" else "", p, 11, p.muted)
	kind_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	kind_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val_col.add_child(kind_tag)
	btn.pressed.connect(_open_account_editor.bind(str(a["id"])))
	return btn


func _make_iou_texts(btn: Button, glyph: String, color: Color, title: String, sub: String, paid: int, principal: int, right_title: String, right_value: String, right_color: Color, settled: bool) -> void:
	btn.custom_minimum_size = Vector2(0, 80)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_button(btn, p, p.surface, p.text, 15, 14, false, p.border, 1, 0, 0)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	row.add_child(UIKit.glyph_circle(glyph, color, 36, 15))
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 3)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tv)
	var tl := UIKit.make_label(title, p, 15, p.muted if settled else p.text, true)
	tl.clip_text = true
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(tl)
	var sl := UIKit.make_label(sub, p, 11, p.muted)
	sl.clip_text = true
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(sl)
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = max(principal, 1)
	bar.value = paid
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 6)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UIKit.box(p.surface_alt, 3, Color(0, 0, 0, 0), 0, 0, 0))
	bar.add_theme_stylebox_override("fill", UIKit.box(p.income if not settled else p.muted, 3, Color(0, 0, 0, 0), 0, 0, 0))
	tv.add_child(bar)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 0)
	rv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(rv)
	var rt := UIKit.make_label(right_title, p, 10, p.muted)
	rt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_child(rt)
	var rvl := UIKit.make_label(right_value, p, 15, right_color if not settled else p.muted, true)
	rvl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rvl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_child(rvl)


func _receivable_category_path(r: Dictionary) -> String:
	var cname: String = str(r.get("category_name", ""))
	if cname == "":
		return "未分类"
	var pname: String = str(r.get("parent_name", ""))
	if pname != "" and pname != "<null>":
		return "%s · %s" % [pname, cname]
	return cname


func _make_receivable_row(r: Dictionary) -> Button:
	var btn := Button.new()
	var settled: bool = int(r["outstanding_cents"]) <= 0
	var glyph := "公"
	var color: Color = p.primary
	if str(r["kind"]) == "lend":
		glyph = "借"
		color = p.income
	elif str(r["kind"]) == "other":
		glyph = "应"
		color = p.muted
	var title: String = "%s · %s%s" % [str(r["party"]), _receivable_category_path(r), "（已结清）" if settled else ""]
	var sub := "%s · 已收 %s / 共 %s" % [_receivable_kind_label(str(r["kind"])), Money.format(int(r["paid_cents"])), Money.format(int(r["principal_cents"]))]
	_make_iou_texts(btn, glyph, color, title, sub, int(r["paid_cents"]), int(r["principal_cents"]), "还剩应收" if not settled else "状态", Money.format(int(r["outstanding_cents"])) if not settled else "已结清", p.income, settled)
	btn.pressed.connect(_open_receivable_editor.bind(str(r["id"])))
	return btn


func _make_payable_row(pb: Dictionary) -> Button:
	var btn := Button.new()
	var settled: bool = int(pb["outstanding_cents"]) <= 0
	var title: String = str(pb["party"]) + ("（已结清）" if settled else "")
	var sub := "私人借入 · 已还 %s / 共 %s" % [Money.format(int(pb["paid_cents"])), Money.format(int(pb["principal_cents"]))]
	_make_iou_texts(btn, "欠", p.expense, title, sub, int(pb["paid_cents"]), int(pb["principal_cents"]), "还剩欠款" if not settled else "状态", Money.format(int(pb["outstanding_cents"])) if not settled else "已结清", p.expense, settled)
	btn.pressed.connect(_open_payable_editor.bind(str(pb["id"])))
	return btn


# ---------------- Account editor modal ----------------

func _open_account_editor(id: String = "") -> void:
	if id == "":
		_account_editor = {"id": "", "kind": "asset", "subtype": "cash", "name": "", "glyph": "", "color": COLOR_SWATCHES[4], "opening_text": "", "limit_text": ""}
	else:
		var a: Dictionary = app.db.get_account(id)
		if a.is_empty():
			_toast("账户不存在")
			return
		var opening := int(a["opening_balance_cents"])
		_account_editor = {
			"id": id, "kind": str(a["kind"]), "subtype": str(a["subtype"]),
			"name": str(a["name"]), "glyph": str(a["glyph"]), "color": str(a["color"]),
			"opening_text": Money.format_number(absi(opening)),
			"limit_text": Money.format_number(int(a["credit_limit_cents"])) if int(a["credit_limit_cents"]) > 0 else "",
		}
	_show_account_editor_modal()


func _show_account_editor_modal() -> void:
	var content := _begin_modal()
	var editing: bool = str(_account_editor.get("id", "")) != ""
	var kind: String = str(_account_editor["kind"])
	content.add_child(UIKit.make_label("编辑账户" if editing else "添加账户", p, 21, p.text, true))
	if editing:
		var cur: Dictionary = app.db.get_account(str(_account_editor["id"]))
		content.add_child(UIKit.make_label("账户类型：%s · %s" % ["资金账户" if kind == "asset" else "信用账户", _account_subtype_label(kind, str(_account_editor["subtype"]))], p, 12, p.muted))
	else:
		content.add_child(UIKit.make_label("账户大类", p, 13, p.muted, true))
		content.add_child(_make_segments([{"id": "asset", "label": "资金账户"}, {"id": "credit", "label": "信用账户"}], kind, _on_acc_kind_change))
	content.add_child(UIKit.make_label("账户分类", p, 13, p.muted, true))
	var sub_opt := TouchOptionButton.new()
	sub_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_opt.custom_minimum_size = Vector2(0, 42)
	var subtypes: Array = ["cash", "wallet", "bank", "other"] if kind == "asset" else ["huabei", "credit", "other"]
	var sub_names: Array = ["现金", "电子钱包（微信 / 支付宝等）", "银行卡", "其他资金"] if kind == "asset" else ["花呗", "信用卡", "其他信用"]
	var sub_sel := 0
	for i in range(subtypes.size()):
		sub_opt.add_item(str(sub_names[i]))
		sub_opt.set_item_metadata(i, str(subtypes[i]))
		if str(subtypes[i]) == str(_account_editor["subtype"]):
			sub_sel = i
	sub_opt.select(sub_sel)
	sub_opt.item_selected.connect(_on_acc_subtype_selected.bind(sub_opt))
	content.add_child(sub_opt)
	content.add_child(UIKit.make_label("账户名称", p, 13, p.muted, true))
	var name_edit := UIKit.make_line_edit(p, "例如：现金 / 微信零钱 / 花呗", 16)
	name_edit.text = str(_account_editor["name"])
	name_edit.max_length = 14
	name_edit.custom_minimum_size = Vector2(0, 44)
	name_edit.text_changed.connect(func(t): _account_editor["name"] = t)
	content.add_child(name_edit)
	content.add_child(UIKit.make_label("图标字（1～2 个字）", p, 13, p.muted, true))
	var glyph_edit := UIKit.make_line_edit(p, "例如：现 / 花", 16)
	glyph_edit.text = str(_account_editor["glyph"])
	glyph_edit.max_length = 2
	glyph_edit.custom_minimum_size = Vector2(0, 44)
	glyph_edit.text_changed.connect(func(t): _account_editor["glyph"] = t)
	content.add_child(glyph_edit)
	content.add_child(UIKit.make_label("颜色", p, 13, p.muted, true))
	var swatches := GridContainer.new()
	swatches.columns = 7
	swatches.add_theme_constant_override("h_separation", 6)
	swatches.add_theme_constant_override("v_separation", 6)
	swatches.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(swatches)
	var current_color: String = str(_account_editor["color"]).to_upper()
	for hex in COLOR_SWATCHES:
		var sb := Button.new()
		sb.text = "✓" if hex.to_upper() == current_color else ""
		sb.custom_minimum_size = Vector2(0, 36)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var selected: bool = hex.to_upper() == current_color
		UIKit.style_button(sb, p, UIKit.hex_color(hex), Color("#FFFFFF"), 15, 10, true, p.text if selected else Color(0, 0, 0, 0), 2 if selected else 0, 2, 4)
		sb.pressed.connect(func():
			_account_editor["color"] = hex
			_show_account_editor_modal()
		)
		swatches.add_child(sb)
	if kind == "asset":
		content.add_child(UIKit.make_label("期初余额（现在这个账户里有多少钱）", p, 13, p.muted, true))
		var opening_edit := _make_amount_edit(str(_account_editor.get("opening_text", "")), p.text, func(t): _account_editor["opening_text"] = t, 24)
		opening_edit.custom_minimum_size = Vector2(0, 44)
		content.add_child(opening_edit)
		content.add_child(UIKit.make_label("以后用「记账」里的支出 / 收入 / 转账自动加减余额，不用手动改。", p, 11, p.muted))
	else:
		content.add_child(UIKit.make_label("期初欠款（现在这个账户一共欠多少钱）", p, 13, p.muted, true))
		var owed_edit := _make_amount_edit(str(_account_editor.get("opening_text", "")), p.expense, func(t): _account_editor["opening_text"] = t, 24)
		owed_edit.custom_minimum_size = Vector2(0, 44)
		content.add_child(owed_edit)
		content.add_child(UIKit.make_label("信用额度（选填，0 或不填表示不设）", p, 13, p.muted, true))
		var limit_edit := _make_amount_edit(str(_account_editor.get("limit_text", "")), p.text, func(t): _account_editor["limit_text"] = t, 22)
		limit_edit.custom_minimum_size = Vector2(0, 44)
		content.add_child(limit_edit)
	if editing:
		var a2: Dictionary = app.db.get_account(str(_account_editor["id"]))
		if not a2.is_empty():
			var cur_bal := int(a2["balance_cents"])
			var cur_txt := ("当前欠款 " + Money.format(-cur_bal)) if str(a2["kind"]) == "credit" and cur_bal < 0 else ("当前余额 " + Money.format(cur_bal))
			content.add_child(UIKit.make_label(cur_txt, p, 13, p.primary, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	content.add_child(row)
	var cancel := UIKit.secondary_button("取消", p, 16, 46)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_modal)
	row.add_child(cancel)
	var save := UIKit.primary_button("保存", p, 16, 46)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_account_editor)
	row.add_child(save)
	if editing:
		var a3: Dictionary = app.db.get_account(str(_account_editor["id"]))
		var archived: bool = not a3.is_empty() and int(a3["is_archived"]) != 0
		var toggle := UIKit.secondary_button("启用这个账户" if archived else "停用这个账户", p, 14, 42)
		toggle.pressed.connect(_toggle_account_archive)
		content.add_child(toggle)
		var del := UIKit.danger_button("删除这个账户", p, 14, 42, false)
		del.pressed.connect(_confirm_delete_account)
		content.add_child(del)


func _on_acc_kind_change(kind: String) -> void:
	_account_editor["kind"] = kind
	if kind == "asset":
		_account_editor["subtype"] = "cash"
		_account_editor["color"] = COLOR_SWATCHES[4]
		_account_editor["limit_text"] = ""
	else:
		_account_editor["subtype"] = "huabei"
		_account_editor["color"] = COLOR_SWATCHES[2]
	_show_account_editor_modal()


func _on_acc_subtype_selected(index: int, opt: OptionButton) -> void:
	if index >= 0 and index < opt.get_item_count():
		_account_editor["subtype"] = str(opt.get_item_metadata(index))


func _save_account_editor() -> void:
	var name: String = str(_account_editor.get("name", "")).strip_edges()
	var glyph: String = str(_account_editor.get("glyph", "")).strip_edges()
	var color: String = str(_account_editor.get("color", COLOR_SWATCHES[4]))
	var kind: String = str(_account_editor["kind"])
	var subtype: String = str(_account_editor["subtype"])
	var opening_abs: int = _parse_cents_allow_zero(str(_account_editor.get("opening_text", "")))
	if opening_abs < 0:
		_toast("请输入正确的期初金额")
		return
	var limit: int = _parse_cents_allow_zero(str(_account_editor.get("limit_text", "")))
	if limit < 0:
		_toast("请输入正确的信用额度")
		return
	var opening_signed: int = opening_abs if kind == "asset" else -opening_abs
	var id: String = str(_account_editor.get("id", ""))
	var res: Dictionary
	if id == "":
		res = app.db.add_account(name, kind, subtype, glyph, color, opening_signed, limit)
	else:
		res = app.db.update_account(id, name, subtype, glyph, color, opening_signed, limit)
	if not res.get("ok", false):
		_toast(str(res.get("error", "保存失败")))
		return
	_close_modal()
	app.notify_data_changed()
	_render()
	_toast("已保存账户")


func _toggle_account_archive() -> void:
	var id: String = str(_account_editor.get("id", ""))
	var a: Dictionary = app.db.get_account(id)
	if a.is_empty():
		_toast("账户不存在")
		return
	var target: bool = int(a["is_archived"]) == 0
	var res: Dictionary = app.db.set_account_archived(id, target)
	if not res.get("ok", false):
		_toast(str(res.get("error", "操作失败")))
		return
	_close_modal()
	app.notify_data_changed()
	_render()
	_toast("已停用账户（余额仍计入总览）" if target else "已启用账户")


func _confirm_delete_account() -> void:
	var id: String = str(_account_editor.get("id", ""))
	var a: Dictionary = app.db.get_account(id)
	if a.is_empty():
		_toast("账户不存在")
		return
	var blocker: String = app.db.account_delete_blocker(id)
	if blocker != "":
		_show_info_modal("无法删除", blocker)
		return
	_show_confirm_modal("删除账户「%s」？" % str(a["name"]), "删除后不可恢复。确定删除这个账户吗？", "删除", func():
		var res: Dictionary = app.db.delete_account(id)
		if not res.get("ok", false):
			_show_info_modal("无法删除", str(res.get("error", "删除失败")))
			return
		_close_modal()
		app.notify_data_changed()
		_render()
		_toast("已删除账户")
	, true)


# ---------------- Receivable editor + payments ----------------

func _default_advance_category() -> String:
	var c: Dictionary = app.db.get_category(entry_category_id)
	if not c.is_empty() and str(c["kind"]) == "expense" and int(c["is_archived"]) == 0:
		return str(c["id"])
	var tops: Array = app.db.list_top_categories("expense", false)
	return str(tops[0]["id"]) if tops.size() > 0 else ""


func _open_receivable_editor(id: String = "") -> void:
	if id == "":
		var pick := ""
		for a in app.db.list_accounts(false):
			pick = str(a["id"])
			break
		var default_cat := _default_advance_category()
		_iou_editor = {
			"mode": "receivable", "id": "", "party": "", "kind": "company",
			"category_id": default_cat, "top_id": app.db.top_category_id(default_cat) if default_cat != "" else "",
			"principal_text": "", "account_id": pick, "occurred_at": DateUtil.now_iso(), "note": "",
		}
	else:
		var r: Dictionary = app.db.get_receivable(id)
		if r.is_empty():
			_toast("这笔应收不存在")
			return
		var raw_cat := str(r.get("category_id", ""))
		var had_no_category: bool = raw_cat == ""
		var cat_for_ui: String = raw_cat if not had_no_category else _default_advance_category()
		_iou_editor = {
			"mode": "receivable", "id": id, "party": str(r["party"]), "kind": str(r["kind"]),
			"category_id": cat_for_ui, "top_id": app.db.top_category_id(cat_for_ui) if cat_for_ui != "" else "",
			"had_no_category": had_no_category,
			"principal_text": Money.format_number(int(r["principal_cents"])),
			"account_id": str(r["source_account_id"]), "occurred_at": str(r["occurred_at"]), "note": str(r["note"]),
		}
	_show_receivable_editor_modal()


func _show_receivable_editor_modal() -> void:
	var editing: bool = str(_iou_editor.get("id", "")) != ""
	var modal_title := "编辑应收 / 公司垫付" if editing else "记一笔应收（垫付 / 借出）"
	var ui: Dictionary = _begin_editor_modal(modal_title, 540.0)
	var content: VBoxContainer = ui["content"]
	var footer: VBoxContainer = ui["footer"]
	var scroll: ScrollContainer = ui["scroll"]
	content.add_child(UIKit.make_label("对方是谁", p, 12, p.muted, true))
	var party_edit := UIKit.make_line_edit(p, "例如：公司 / 张三", 15)
	party_edit.text = str(_iou_editor["party"])
	party_edit.max_length = 30
	party_edit.custom_minimum_size = Vector2(0, 42)
	party_edit.text_changed.connect(func(t): _iou_editor["party"] = t)
	content.add_child(party_edit)
	# Purpose category: reuse the existing expense category tree (top-level + optional child).
	content.add_child(UIKit.make_label("用途分类（复用现有支出分类）", p, 12, p.muted, true))
	var cur_cat_id: String = str(_iou_editor.get("category_id", ""))
	if cur_cat_id == "" or app.db.get_category(cur_cat_id).is_empty():
		cur_cat_id = _default_advance_category()
		_iou_editor["category_id"] = cur_cat_id
	var cur_cat: Dictionary = app.db.get_category(cur_cat_id)
	var top_id: String = str(_iou_editor.get("top_id", ""))
	if top_id == "" or app.db.get_category(top_id).is_empty():
		top_id = str(cur_cat.get("parent_id", "")) if not cur_cat.is_empty() else ""
		if top_id == "":
			top_id = cur_cat_id
		_iou_editor["top_id"] = top_id
	var top_cat_row := HBoxContainer.new()
	top_cat_row.add_theme_constant_override("separation", 6)
	content.add_child(top_cat_row)
	var top_lbl := UIKit.make_label("大类", p, 12, p.muted, true)
	top_lbl.custom_minimum_size = Vector2(38, 0)
	top_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_cat_row.add_child(top_lbl)
	var top_opt := TouchOptionButton.new()
	top_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_opt.custom_minimum_size = Vector2(0, 40)
	top_opt.clip_text = true
	var top_sel := 0
	for t in app.db.list_top_categories("expense", true):
		if int(t["is_archived"]) != 0 and str(t["id"]) != top_id:
			continue
		var ti := top_opt.get_item_count()
		top_opt.add_item(str(t["name"]) + ("（停用）" if int(t["is_archived"]) != 0 else ""))
		top_opt.set_item_metadata(ti, str(t["id"]))
		if str(t["id"]) == top_id:
			top_sel = ti
	if top_opt.get_item_count() > 0:
		top_opt.select(top_sel)
		top_opt.item_selected.connect(_on_iou_top_selected.bind(top_opt))
		top_cat_row.add_child(top_opt)
	var sub_cat_row := HBoxContainer.new()
	sub_cat_row.add_theme_constant_override("separation", 6)
	content.add_child(sub_cat_row)
	var sub_lbl := UIKit.make_label("小类", p, 12, p.muted, true)
	sub_lbl.custom_minimum_size = Vector2(38, 0)
	sub_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sub_cat_row.add_child(sub_lbl)
	var sub_opt := TouchOptionButton.new()
	sub_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_opt.custom_minimum_size = Vector2(0, 40)
	sub_opt.clip_text = true
	sub_opt.add_item("不细分（记入大类）")
	sub_opt.set_item_metadata(0, top_id)
	var sub_sel := 0
	for ch in app.db.list_child_categories(top_id, true):
		if int(ch["is_archived"]) != 0 and str(ch["id"]) != cur_cat_id:
			continue
		var ci := sub_opt.get_item_count()
		sub_opt.add_item(str(ch["name"]) + ("（停用）" if int(ch["is_archived"]) != 0 else ""))
		sub_opt.set_item_metadata(ci, str(ch["id"]))
		if str(ch["id"]) == cur_cat_id:
			sub_sel = ci
	sub_opt.select(sub_sel)
	sub_opt.item_selected.connect(_on_iou_sub_selected.bind(sub_opt))
	sub_cat_row.add_child(sub_opt)
	if bool(_iou_editor.get("had_no_category", false)):
		var no_cat_hint := UIKit.make_label("这笔是旧记录的未分类应收，已先选好默认大类；请按实际用途修改并保存。", p, 11, p.expense)
		no_cat_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(no_cat_hint)
	var kind_row := HBoxContainer.new()
	kind_row.add_theme_constant_override("separation", 8)
	content.add_child(kind_row)
	var kl := UIKit.make_label("类型", p, 12, p.muted, true)
	kl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kind_row.add_child(kl)
	var kind_opt := TouchOptionButton.new()
	kind_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kind_opt.custom_minimum_size = Vector2(0, 40)
	var rkinds := ["company", "lend", "other"]
	var rnames := ["公司垫付（待报销）", "借给他人", "其他应收"]
	for i in range(rkinds.size()):
		kind_opt.add_item(rnames[i])
		kind_opt.set_item_metadata(i, rkinds[i])
		if rkinds[i] == str(_iou_editor["kind"]):
			kind_opt.select(i)
	kind_opt.item_selected.connect(_on_iou_kind_selected.bind(kind_opt))
	kind_row.add_child(kind_opt)

	# ---- 应收总额: an obvious boxed input. TouchLineEdit only opens the keyboard when a touch
	# ends inside the box (so scrolling / dragging away never triggers a stray keyboard). ----
	content.add_child(UIKit.make_label("应收总额", p, 12, p.muted, true))
	var amount_row := HBoxContainer.new()
	amount_row.add_theme_constant_override("separation", 6)
	content.add_child(amount_row)
	amount_row.add_child(UIKit.make_label("¥", p, 20, p.income, true))
	var amount_edit := _make_boxed_amount_edit(str(_iou_editor.get("principal_text", "")), func(t): _iou_editor["principal_text"] = t, p.income)
	amount_row.add_child(amount_edit)

	content.add_child(UIKit.make_label("付款来源账户（花呗 / 信用卡也可以）", p, 12, p.muted, true))
	var src_opt := TouchOptionButton.new()
	src_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	src_opt.custom_minimum_size = Vector2(0, 42)
	var src_sel := 0
	for a in app.db.list_accounts(true):
		if int(a["is_archived"]) != 0 and str(a["id"]) != str(_iou_editor["account_id"]):
			continue
		var si := src_opt.get_item_count()
		src_opt.add_item(_account_option_text(a))
		src_opt.set_item_metadata(si, str(a["id"]))
		if str(a["id"]) == str(_iou_editor["account_id"]):
			src_sel = si
	if src_opt.get_item_count() > 0:
		src_opt.select(src_sel)
		src_opt.item_selected.connect(_on_iou_account_selected.bind(src_opt))
		content.add_child(src_opt)
	content.add_child(UIKit.make_label("发生日期时间", p, 12, p.muted, true))
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 6)
	content.add_child(drow)
	var date_btn := UIKit.secondary_button(_friendly_date(str(_iou_editor["occurred_at"]).substr(0, 10)), p, 13, 40)
	date_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	date_btn.pressed.connect(func():
		_pick_date(str(_iou_editor["occurred_at"]).substr(0, 10), func(d: String):
			_iou_editor["occurred_at"] = d + "T" + str(_iou_editor["occurred_at"]).substr(11)
			_show_receivable_editor_modal()
		)
	)
	drow.add_child(date_btn)
	var time_btn := UIKit.secondary_button("时间 " + str(_iou_editor["occurred_at"]).substr(11, 5), p, 13, 40)
	time_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_btn.pressed.connect(func():
		_pick_time(str(_iou_editor["occurred_at"]).substr(11, 5), func(t: String):
			_iou_editor["occurred_at"] = str(_iou_editor["occurred_at"]).substr(0, 10) + "T" + t + ":00"
			_show_receivable_editor_modal()
		)
	)
	drow.add_child(time_btn)

	# ---- 备注: an obvious boxed input; keyboard only appears after a tap-release inside it. ----
	content.add_child(UIKit.make_label("备注（选填）", p, 12, p.muted, true))
	var note_edit := UIKit.make_line_edit(p, "例如：办公用品 / 差旅", 14)
	note_edit.text = str(_iou_editor.get("note", ""))
	note_edit.max_length = 200
	note_edit.custom_minimum_size = Vector2(0, 44)
	note_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note_edit.add_theme_stylebox_override("normal", UIKit.box(p.surface_alt, 12, Color(p.primary, 0.55), 1, 12, 8))
	note_edit.text_changed.connect(func(t): _iou_editor["note"] = t)
	content.add_child(note_edit)

	var rec_id: String = str(_iou_editor.get("id", ""))
	if editing:
		var rec: Dictionary = app.db.get_receivable(rec_id)
		if not rec.is_empty():
			var summary_lbl := UIKit.make_label("已收 %s · 还剩 %s（共 %d 笔收回）" % [Money.format(int(rec["paid_cents"])), Money.format(int(rec["outstanding_cents"])), rec["payments"].size()], p, 13, p.primary, true)
			summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content.add_child(summary_lbl)
			if int(rec["paid_cents"]) > 0:
				content.add_child(UIKit.make_label("修改应收总额时不能低于已收金额。下面每一笔收回都可以修改或删除。", p, 11, p.muted))
			for pay in rec["payments"]:
				var prow := HBoxContainer.new()
				prow.add_theme_constant_override("separation", 4)
				content.add_child(prow)
				var pl := UIKit.make_label("%s · %s · %s" % [DateUtil.pretty_date(str(pay["occurred_at"]).substr(0, 10)), str(pay.get("account_name", "")), Money.format(int(pay["amount_cents"]))], p, 12, p.text)
				pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				pl.clip_text = true
				prow.add_child(pl)
				var ed := UIKit.ghost_button("改", p, 12, p.primary, 30)
				ed.pressed.connect(_on_iou_payment_edit.bind("receivable", rec_id, str(pay["id"])))
				prow.add_child(ed)
				var dl := UIKit.ghost_button("删", p, 12, p.expense, 30)
				dl.pressed.connect(_on_iou_payment_delete.bind("receivable", rec_id, str(pay["id"])))
				prow.add_child(dl)
			if int(rec["outstanding_cents"]) > 0:
				var add_pay := UIKit.secondary_button("＋ 收一笔款", p, 14, 42)
				add_pay.pressed.connect(_on_iou_payment_add.bind("receivable", rec_id))
				content.add_child(add_pay)

	# ---- Sticky footer: 取消 / 保存 / 删除 stay pinned below the scrolling body. ----
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	footer.add_child(brow)
	var cancel := UIKit.secondary_button("取消", p, 15, 44)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_modal)
	brow.add_child(cancel)
	var save := UIKit.primary_button("保存", p, 15, 44)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_receivable_editor)
	brow.add_child(save)
	if editing:
		var del := UIKit.danger_button("删除这笔应收", p, 14, 40, false)
		del.pressed.connect(_confirm_delete_receivable)
		footer.add_child(del)
	UIKit.make_scroll_drag_friendly(scroll)


func _finish_scroll_modal(content: VBoxContainer) -> void:
	var parent := content.get_parent()
	if parent is ScrollContainer:
		UIKit.make_scroll_drag_friendly(parent)


func _on_iou_kind_selected(index: int, opt: OptionButton) -> void:
	if index >= 0 and index < opt.get_item_count():
		_iou_editor["kind"] = str(opt.get_item_metadata(index))


func _on_iou_top_selected(index: int, opt: OptionButton) -> void:
	if index >= 0 and index < opt.get_item_count():
		var top_id := str(opt.get_item_metadata(index))
		_iou_editor["top_id"] = top_id
		_iou_editor["category_id"] = top_id
		_iou_editor.erase("had_no_category")
		_show_receivable_editor_modal()


func _on_iou_sub_selected(index: int, opt: OptionButton) -> void:
	if index >= 0 and index < opt.get_item_count():
		_iou_editor["category_id"] = str(opt.get_item_metadata(index))
		_iou_editor.erase("had_no_category")


func _on_iou_account_selected(index: int, opt: OptionButton) -> void:
	if index >= 0 and index < opt.get_item_count():
		_iou_editor["account_id"] = str(opt.get_item_metadata(index))


func _on_iou_payment_add(kind: String, parent_id: String) -> void:
	_open_payment_editor(kind, parent_id, "")


func _on_iou_payment_edit(kind: String, parent_id: String, payment_id: String) -> void:
	_open_payment_editor(kind, parent_id, payment_id)


func _on_iou_payment_delete(kind: String, parent_id: String, payment_id: String) -> void:
	_confirm_delete_payment(kind, parent_id, payment_id)


func _save_receivable_editor() -> void:
	var cents := Money.parse_to_cents(str(_iou_editor.get("principal_text", "")))
	if cents < 0:
		_toast("请输入正确的应收金额")
		return
	var id: String = str(_iou_editor.get("id", ""))
	var res: Dictionary
	if id == "":
		res = app.db.add_receivable(str(_iou_editor["party"]), str(_iou_editor["kind"]), str(_iou_editor.get("category_id", "")), cents, str(_iou_editor["account_id"]), str(_iou_editor["occurred_at"]), str(_iou_editor.get("note", "")))
	else:
		res = app.db.update_receivable(id, str(_iou_editor["party"]), str(_iou_editor["kind"]), str(_iou_editor.get("category_id", "")), cents, str(_iou_editor["account_id"]), str(_iou_editor["occurred_at"]), str(_iou_editor.get("note", "")))
	if not res.get("ok", false):
		_toast(str(res.get("error", "保存失败")))
		return
	_close_modal()
	app.notify_data_changed()
	_render()
	_toast("已保存应收")


func _confirm_delete_receivable() -> void:
	var id: String = str(_iou_editor.get("id", ""))
	var rec: Dictionary = app.db.get_receivable(id)
	if rec.is_empty():
		_toast("这笔应收不存在")
		return
	_show_confirm_modal("删除这笔应收？", "删除后不可恢复；已经用这个账户垫出去的钱会从余额里退回（不再有这笔应收）。确定删除吗？", "删除", func():
		var res: Dictionary = app.db.delete_receivable(id)
		if not res.get("ok", false):
			_show_info_modal("无法删除", str(res.get("error", "删除失败")))
			return
		_close_modal()
		app.notify_data_changed()
		_render()
		_toast("已删除应收")
	, true)


# ---------------- Payable editor ----------------

func _open_payable_editor(id: String = "") -> void:
	if id == "":
		var pick := ""
		for a in app.db.list_accounts(false):
			if str(a["kind"]) == "asset":
				pick = str(a["id"])
				break
		if pick == "":
			for a in app.db.list_accounts(false):
				pick = str(a["id"])
				break
		_iou_editor = {"mode": "payable", "id": "", "party": "", "principal_text": "", "account_id": pick, "occurred_at": DateUtil.now_iso(), "note": ""}
	else:
		var pb: Dictionary = app.db.get_payable(id)
		if pb.is_empty():
			_toast("这笔借款不存在")
			return
		_iou_editor = {
			"mode": "payable", "id": id, "party": str(pb["party"]), "principal_text": Money.format_number(int(pb["principal_cents"])),
			"account_id": str(pb["account_id"]), "occurred_at": str(pb["occurred_at"]), "note": str(pb["note"]),
		}
	_show_payable_editor_modal()


func _show_payable_editor_modal() -> void:
	var editing: bool = str(_iou_editor.get("id", "")) != ""
	var ui: Dictionary = _begin_editor_modal("编辑私人借入" if editing else "记录私人借入（我欠别人）", 540.0)
	var content: VBoxContainer = ui["content"]
	var footer: VBoxContainer = ui["footer"]
	var scroll: ScrollContainer = ui["scroll"]
	content.add_child(UIKit.make_label("谁借给我的 / 事由", p, 12, p.muted, true))
	var party_edit := UIKit.make_line_edit(p, "例如：朋友名字 / 家人", 15)
	party_edit.text = str(_iou_editor["party"])
	party_edit.max_length = 30
	party_edit.custom_minimum_size = Vector2(0, 42)
	party_edit.text_changed.connect(func(t): _iou_editor["party"] = t)
	content.add_child(party_edit)
	content.add_child(UIKit.make_label("借入总额", p, 12, p.muted, true))
	var amount_row := HBoxContainer.new()
	amount_row.add_theme_constant_override("separation", 4)
	content.add_child(amount_row)
	amount_row.add_child(UIKit.make_label("¥", p, 20, p.expense, true))
	var amount_edit := _make_amount_edit(str(_iou_editor.get("principal_text", "")), p.text, func(t): _iou_editor["principal_text"] = t, 24)
	amount_edit.custom_minimum_size = Vector2(0, 42)
	amount_row.add_child(amount_edit)
	content.add_child(UIKit.make_label("钱收到哪个账户", p, 12, p.muted, true))
	var acc_opt := TouchOptionButton.new()
	acc_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acc_opt.custom_minimum_size = Vector2(0, 42)
	var sel := 0
	for a in app.db.list_accounts(true):
		if int(a["is_archived"]) != 0 and str(a["id"]) != str(_iou_editor["account_id"]):
			continue
		var ai := acc_opt.get_item_count()
		acc_opt.add_item(_account_option_text(a))
		acc_opt.set_item_metadata(ai, str(a["id"]))
		if str(a["id"]) == str(_iou_editor["account_id"]):
			sel = ai
	if acc_opt.get_item_count() > 0:
		acc_opt.select(sel)
		acc_opt.item_selected.connect(_on_iou_account_selected.bind(acc_opt))
		content.add_child(acc_opt)
	content.add_child(UIKit.make_label("发生日期时间", p, 12, p.muted, true))
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 6)
	content.add_child(drow)
	var date_btn := UIKit.secondary_button(_friendly_date(str(_iou_editor["occurred_at"]).substr(0, 10)), p, 13, 40)
	date_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	date_btn.pressed.connect(func():
		_pick_date(str(_iou_editor["occurred_at"]).substr(0, 10), func(d: String):
			_iou_editor["occurred_at"] = d + "T" + str(_iou_editor["occurred_at"]).substr(11)
			_show_payable_editor_modal()
		)
	)
	drow.add_child(date_btn)
	var time_btn := UIKit.secondary_button("时间 " + str(_iou_editor["occurred_at"]).substr(11, 5), p, 13, 40)
	time_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_btn.pressed.connect(func():
		_pick_time(str(_iou_editor["occurred_at"]).substr(11, 5), func(t: String):
			_iou_editor["occurred_at"] = str(_iou_editor["occurred_at"]).substr(0, 10) + "T" + t + ":00"
			_show_payable_editor_modal()
		)
	)
	drow.add_child(time_btn)
	var note_edit := UIKit.make_line_edit(p, "备注（选填）", 14)
	note_edit.text = str(_iou_editor.get("note", ""))
	note_edit.max_length = 200
	note_edit.custom_minimum_size = Vector2(0, 40)
	note_edit.text_changed.connect(func(t): _iou_editor["note"] = t)
	content.add_child(note_edit)
	var hint := UIKit.make_label("借入现金：现有资金和欠款同时增加，不算收入；归还时选还款账户，资金和欠款同时减少，不算支出。", p, 11, p.muted)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(hint)
	var pay_id: String = str(_iou_editor.get("id", ""))
	if editing:
		var pb: Dictionary = app.db.get_payable(pay_id)
		if not pb.is_empty():
			var summary_lbl := UIKit.make_label("已还 %s · 还剩 %s（共 %d 笔还款）" % [Money.format(int(pb["paid_cents"])), Money.format(int(pb["outstanding_cents"])), pb["payments"].size()], p, 13, p.expense, true)
			summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content.add_child(summary_lbl)
			for pay in pb["payments"]:
				var prow := HBoxContainer.new()
				prow.add_theme_constant_override("separation", 4)
				content.add_child(prow)
				var pl := UIKit.make_label("%s · %s · %s" % [DateUtil.pretty_date(str(pay["occurred_at"]).substr(0, 10)), str(pay.get("account_name", "")), Money.format(int(pay["amount_cents"]))], p, 12, p.text)
				pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				pl.clip_text = true
				prow.add_child(pl)
				var ed := UIKit.ghost_button("改", p, 12, p.primary, 30)
				ed.pressed.connect(_on_iou_payment_edit.bind("payable", pay_id, str(pay["id"])))
				prow.add_child(ed)
				var dl := UIKit.ghost_button("删", p, 12, p.expense, 30)
				dl.pressed.connect(_on_iou_payment_delete.bind("payable", pay_id, str(pay["id"])))
				prow.add_child(dl)
			if int(pb["outstanding_cents"]) > 0:
				var add_pay := UIKit.secondary_button("＋ 还一笔款", p, 14, 42)
				add_pay.pressed.connect(_on_iou_payment_add.bind("payable", pay_id))
				content.add_child(add_pay)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	footer.add_child(brow)
	var cancel := UIKit.secondary_button("取消", p, 15, 44)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_modal)
	brow.add_child(cancel)
	var save := UIKit.primary_button("保存", p, 15, 44)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_payable_editor)
	brow.add_child(save)
	if editing:
		var del := UIKit.danger_button("删除这笔借款", p, 14, 40, false)
		del.pressed.connect(_confirm_delete_payable)
		footer.add_child(del)
	UIKit.make_scroll_drag_friendly(scroll)


func _save_payable_editor() -> void:
	var cents := Money.parse_to_cents(str(_iou_editor.get("principal_text", "")))
	if cents < 0:
		_toast("请输入正确的借入金额")
		return
	var id: String = str(_iou_editor.get("id", ""))
	var res: Dictionary
	if id == "":
		res = app.db.add_payable(str(_iou_editor["party"]), cents, str(_iou_editor["account_id"]), str(_iou_editor["occurred_at"]), str(_iou_editor.get("note", "")))
	else:
		res = app.db.update_payable(id, str(_iou_editor["party"]), cents, str(_iou_editor["account_id"]), str(_iou_editor["occurred_at"]), str(_iou_editor.get("note", "")))
	if not res.get("ok", false):
		_toast(str(res.get("error", "保存失败")))
		return
	_close_modal()
	app.notify_data_changed()
	_render()
	_toast("已保存借入")


func _confirm_delete_payable() -> void:
	var id: String = str(_iou_editor.get("id", ""))
	var pb: Dictionary = app.db.get_payable(id)
	if pb.is_empty():
		_toast("这笔借款不存在")
		return
	_show_confirm_modal("删除这笔借款？", "删除后不可恢复；当初借入收到的钱也会从账户余额里撤销。确定删除吗？", "删除", func():
		var res: Dictionary = app.db.delete_payable(id)
		if not res.get("ok", false):
			_show_info_modal("无法删除", str(res.get("error", "删除失败")))
			return
		_close_modal()
		app.notify_data_changed()
		_render()
		_toast("已删除借款")
	, true)


# ---------------- Payment modal (collect receivable / repay payable) ----------------

func _open_payment_editor(kind: String, parent_id: String, payment_id: String = "") -> void:
	var parent: Dictionary = app.db.get_receivable(parent_id) if kind == "receivable" else app.db.get_payable(parent_id)
	if parent.is_empty():
		_toast("对应的往来记录不存在")
		return
	if payment_id == "":
		var pick := ""
		for a in app.db.list_accounts(false):
			if kind == "payable" and str(a["kind"]) == "credit":
				continue
			if kind == "receivable" and str(a["kind"]) == "credit":
				continue
			pick = str(a["id"])
			break
		if pick == "":
			for a in app.db.list_accounts(false):
				pick = str(a["id"])
				break
		_payment_editor = {"kind": kind, "parent_id": parent_id, "payment_id": "", "amount_text": "", "account_id": pick, "occurred_at": DateUtil.now_iso(), "note": ""}
	else:
		var pay: Dictionary = app.db.get_receivable_payment(payment_id) if kind == "receivable" else app.db.get_payable_payment(payment_id)
		if pay.is_empty():
			_toast("这笔记录不存在")
			return
		_payment_editor = {"kind": kind, "parent_id": parent_id, "payment_id": payment_id, "amount_text": Money.format_number(int(pay["amount_cents"])), "account_id": str(pay["account_id"]), "occurred_at": str(pay["occurred_at"]), "note": str(pay["note"])}
	_show_payment_editor_modal()


func _show_payment_editor_modal() -> void:
	var kind: String = str(_payment_editor["kind"])
	var editing: bool = str(_payment_editor.get("payment_id", "")) != ""
	var parent_id: String = str(_payment_editor["parent_id"])
	var parent: Dictionary = app.db.get_receivable(parent_id) if kind == "receivable" else app.db.get_payable(parent_id)
	var content := _begin_modal()
	var base_title := "收一笔款" if kind == "receivable" else "还一笔款"
	content.add_child(UIKit.make_label("修改收回记录" if editing and kind == "receivable" else ("修改还款记录" if editing else base_title), p, 20, p.text, true))
	var max_now: int = 0
	if not parent.is_empty():
		var old_amt := 0
		if editing:
			if kind == "receivable":
				var op: Dictionary = app.db.get_receivable_payment(str(_payment_editor["payment_id"]))
				old_amt = int(op.get("amount_cents", 0))
			else:
				var op2: Dictionary = app.db.get_payable_payment(str(_payment_editor["payment_id"]))
				old_amt = int(op2.get("amount_cents", 0))
		max_now = int(parent.get("outstanding_cents", 0)) + old_amt
		var info_text: String = "「%s」%s 共 %s，已%s %s，还剩 %s" % [
			str(parent["party"]),
			"应收" if kind == "receivable" else "借款",
			Money.format(int(parent["principal_cents"])),
			"收" if kind == "receivable" else "还",
			Money.format(int(parent["paid_cents"])),
			Money.format(int(parent["outstanding_cents"])),
		]
		var info := UIKit.make_label(info_text, p, 13, p.muted)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(info)
		var max_lbl := UIKit.make_label("本次最多可%s %s（支持只收/还一部分）" % ["收" if kind == "receivable" else "还", Money.format(max_now)], p, 13, p.primary, true)
		content.add_child(max_lbl)
	content.add_child(UIKit.make_label("本次金额", p, 12, p.muted, true))
	var amount_row := HBoxContainer.new()
	amount_row.add_theme_constant_override("separation", 4)
	content.add_child(amount_row)
	amount_row.add_child(UIKit.make_label("¥", p, 20, p.income if kind == "receivable" else p.expense, true))
	var amount_edit := _make_amount_edit(str(_payment_editor.get("amount_text", "")), p.text, func(t): _payment_editor["amount_text"] = t, 24)
	amount_edit.custom_minimum_size = Vector2(0, 44)
	amount_row.add_child(amount_edit)
	# "全部": fill in the full remaining amount (for an edited record this includes the amount already being edited).
	var all_btn := UIKit.secondary_button("全部", p, 14, 40)
	all_btn.custom_minimum_size = Vector2(66, 40)
	all_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	all_btn.disabled = max_now <= 0
	all_btn.pressed.connect(func():
		var full_text := Money.format_number(max_now).replace(",", "")
		_payment_editor["amount_text"] = full_text
		amount_edit.text = full_text
		amount_edit.caret_column = full_text.length()
	)
	amount_row.add_child(all_btn)
	content.add_child(UIKit.make_label("收款账户（可选花呗 / 信用卡直接冲抵欠款）" if kind == "receivable" else "付款账户", p, 12, p.muted, true))
	var acc_opt := TouchOptionButton.new()
	acc_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acc_opt.custom_minimum_size = Vector2(0, 42)
	var sel := 0
	for a in app.db.list_accounts(true):
		if int(a["is_archived"]) != 0 and str(a["id"]) != str(_payment_editor["account_id"]):
			continue
		var ai := acc_opt.get_item_count()
		acc_opt.add_item(_account_option_text(a))
		acc_opt.set_item_metadata(ai, str(a["id"]))
		if str(a["id"]) == str(_payment_editor["account_id"]):
			sel = ai
	if acc_opt.get_item_count() > 0:
		acc_opt.select(sel)
		acc_opt.item_selected.connect(_on_iou_account_selected.bind(acc_opt))
		content.add_child(acc_opt)
	content.add_child(UIKit.make_label("日期时间", p, 12, p.muted, true))
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 6)
	content.add_child(drow)
	var date_btn := UIKit.secondary_button(_friendly_date(str(_payment_editor["occurred_at"]).substr(0, 10)), p, 13, 40)
	date_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	date_btn.pressed.connect(func():
		_pick_date(str(_payment_editor["occurred_at"]).substr(0, 10), func(d: String):
			_payment_editor["occurred_at"] = d + "T" + str(_payment_editor["occurred_at"]).substr(11)
			_show_payment_editor_modal()
		)
	)
	drow.add_child(date_btn)
	var time_btn := UIKit.secondary_button("时间 " + str(_payment_editor["occurred_at"]).substr(11, 5), p, 13, 40)
	time_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_btn.pressed.connect(func():
		_pick_time(str(_payment_editor["occurred_at"]).substr(11, 5), func(t: String):
			_payment_editor["occurred_at"] = str(_payment_editor["occurred_at"]).substr(0, 10) + "T" + t + ":00"
			_show_payment_editor_modal()
		)
	)
	drow.add_child(time_btn)
	var note_edit := UIKit.make_line_edit(p, "备注（选填）", 14)
	note_edit.text = str(_payment_editor.get("note", ""))
	note_edit.max_length = 200
	note_edit.custom_minimum_size = Vector2(0, 40)
	note_edit.text_changed.connect(func(t): _payment_editor["note"] = t)
	content.add_child(note_edit)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	content.add_child(brow)
	var cancel := UIKit.secondary_button("取消", p, 15, 44)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(func():
		if kind == "receivable":
			_open_receivable_editor(parent_id)
		else:
			_open_payable_editor(parent_id)
	)
	brow.add_child(cancel)
	var save := UIKit.primary_button("保存", p, 15, 44)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_payment_editor)
	brow.add_child(save)
	if editing:
		var del := UIKit.danger_button("删除这笔%s记录" % ("收回" if kind == "receivable" else "还款"), p, 14, 40, false)
		del.pressed.connect(func(): _confirm_delete_payment(kind, parent_id, str(_payment_editor["payment_id"])))
		content.add_child(del)


func _save_payment_editor() -> void:
	var cents := Money.parse_to_cents(str(_payment_editor.get("amount_text", "")))
	if cents < 0:
		_toast("请输入正确的金额")
		return
	var kind: String = str(_payment_editor["kind"])
	var parent_id: String = str(_payment_editor["parent_id"])
	var payment_id: String = str(_payment_editor.get("payment_id", ""))
	var res: Dictionary
	if kind == "receivable":
		if payment_id == "":
			res = app.db.add_receivable_payment(parent_id, cents, str(_payment_editor["account_id"]), str(_payment_editor["occurred_at"]), str(_payment_editor.get("note", "")))
		else:
			res = app.db.update_receivable_payment(payment_id, cents, str(_payment_editor["account_id"]), str(_payment_editor["occurred_at"]), str(_payment_editor.get("note", "")))
	else:
		if payment_id == "":
			res = app.db.add_payable_payment(parent_id, cents, str(_payment_editor["account_id"]), str(_payment_editor["occurred_at"]), str(_payment_editor.get("note", "")))
		else:
			res = app.db.update_payable_payment(payment_id, cents, str(_payment_editor["account_id"]), str(_payment_editor["occurred_at"]), str(_payment_editor.get("note", "")))
	if not res.get("ok", false):
		_toast(str(res.get("error", "保存失败")))
		return
	app.notify_data_changed()
	_render()
	if kind == "receivable":
		_open_receivable_editor(parent_id)
	else:
		_open_payable_editor(parent_id)
	_toast("已保存，剩余金额已更新")


func _confirm_delete_payment(kind: String, parent_id: String, payment_id: String) -> void:
	_show_confirm_modal("删除这笔%s记录？" % ("收回" if kind == "receivable" else "还款"), "删除后，对应的应收/借款剩余金额会相应增加。确定删除吗？", "删除", func():
		var res: Dictionary = app.db.delete_receivable_payment(payment_id) if kind == "receivable" else app.db.delete_payable_payment(payment_id)
		if not res.get("ok", false):
			_show_info_modal("无法删除", str(res.get("error", "删除失败")))
			return
		app.notify_data_changed()
		_render()
		if kind == "receivable":
			_open_receivable_editor(parent_id)
		else:
			_open_payable_editor(parent_id)
		_toast("已删除")
	, true)


# ---------------- Transfers / repayments history ----------------

func _open_transfers_modal() -> void:
	var content: VBoxContainer = _begin_modal(true, 520.0)
	content.add_child(UIKit.make_label("还款 / 转账记录", p, 20, p.text, true))
	var transfers: Array = app.db.list_transfers()
	if transfers.is_empty():
		content.add_child(UIKit.make_label("还没有还款或转账记录。", p, 14, p.muted))
	else:
		for t in transfers:
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", UIKit.box(p.surface_alt, 12, Color(0, 0, 0, 0), 0, 10, 8))
			content.add_child(card)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			card.add_child(row)
			var tv := VBoxContainer.new()
			tv.add_theme_constant_override("separation", 2)
			tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(tv)
			var is_repay: bool = str(t.get("to_kind", "")) == "credit"
			var title := "%s → %s%s" % [str(t.get("from_name", "")), str(t.get("to_name", "")), "（还款）" if is_repay else ""]
			var tl := UIKit.make_label(title, p, 14, p.text, true)
			tl.clip_text = true
			tv.add_child(tl)
			var sub := "%s  %s  %s" % [DateUtil.pretty_date(str(t["occurred_at"]).substr(0, 10)), str(t["occurred_at"]).substr(11, 5), str(t["note"])]
			var sl := UIKit.make_label(sub, p, 11, p.muted)
			sl.clip_text = true
			tv.add_child(sl)
			var amt := UIKit.make_label(Money.format(int(t["amount_cents"])), p, 15, p.expense if is_repay else p.text, true)
			amt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(amt)
			var del := UIKit.ghost_button("删除", p, 12, p.expense, 32)
			del.pressed.connect(_confirm_delete_transfer.bind(str(t["id"])))
			row.add_child(del)
	var close_btn := UIKit.secondary_button("关闭", p, 15, 44)
	close_btn.pressed.connect(_close_modal)
	content.add_child(close_btn)
	_finish_scroll_modal(content)


func _confirm_delete_transfer(id: String) -> void:
	var t: Dictionary = app.db.get_transfer(id)
	if t.is_empty():
		_toast("记录不存在")
		return
	_show_confirm_modal("删除这笔转账 / 还款？", "%s → %s，%s。删除后两个账户的余额会相应恢复。确定删除吗？" % [str(t["from_name"]), str(t["to_name"]), Money.format(int(t["amount_cents"]))], "删除", func():
		if app.db.delete_transfer(id):
			app.notify_data_changed()
			_render()
			_open_transfers_modal()
			_toast("已删除")
		else:
			_show_info_modal("删除失败", str(app.db.last_error))
	, true)

func _build_settings(page: VBoxContainer) -> void:
	_build_header(page, "设置", "数据在你手里")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	page.add_child(scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	# Data & backup
	var data_card := UIKit.card(p, 16, 16)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	data_card.add_child(dv)
	dv.add_child(UIKit.make_label("数据与备份", p, 18, p.text, true))
	var d1 := UIKit.make_label("数据保存在手机本地的 SQLite 数据库，不联网。备份是版本 2 的 JSON 文件，包含账目、分类、账户余额、应收应付、还款/转账记录与设置，换手机时可完整带走。", p, 13, p.muted)
	d1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(d1)
	var export_btn := UIKit.primary_button("导出备份（JSON）", p, 17, 50)
	export_btn.pressed.connect(_request_export)
	dv.add_child(export_btn)
	var import_btn := UIKit.secondary_button("导入备份", p, 17, 48)
	import_btn.pressed.connect(_request_import)
	dv.add_child(import_btn)
	var last_export: String = app.db.get_setting("last_export_at", "")
	var last_text := "上次导出：还没有导出过"
	if DateUtil.is_valid_iso(last_export):
		last_text = "上次导出：" + DateUtil.long_datetime(last_export)
	var last_lbl := UIKit.make_label(last_text, p, 12, p.muted)
	dv.add_child(last_lbl)
	var snaps: Array = app.list_snapshots()
	var snap_lbl := UIKit.make_label("应用内自动快照：%d 份（每天首次打开、导入前自动生成）" % snaps.size(), p, 12, p.muted)
	snap_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(snap_lbl)
	dv.add_child(UIKit.diverging_rule(p))
	var steps := UIKit.make_label("换机步骤：旧手机导出备份 → 通过微信 / 网盘 / USB 把 JSON 文件传到新手机 → 新手机安装小账本后，在设置里导入备份。", p, 13, p.muted)
	steps.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(steps)
	body.add_child(data_card)

	# Categories
	var cat_card := UIKit.card(p, 16, 16)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	cat_card.add_child(cv)
	cv.add_child(UIKit.make_label("分类管理", p, 18, p.text, true))
	var cat_desc := UIKit.make_label("大类 + 小类两层分类：新增、改名、换图标和颜色、排序、停用、删除。", p, 13, p.muted)
	cat_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(cat_desc)
	var cat_btn := UIKit.secondary_button("管理分类", p, 16, 46)
	cat_btn.pressed.connect(_on_settings_categories_pressed)
	cv.add_child(cat_btn)
	body.add_child(cat_card)

	# Appearance
	var app_card := UIKit.card(p, 16, 14)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 8)
	app_card.add_child(av)
	av.add_child(UIKit.make_label("外观", p, 18, p.text, true))
	var theme_row := HBoxContainer.new()
	theme_row.add_theme_constant_override("separation", 8)
	av.add_child(theme_row)
	var theme_lbl := UIKit.make_label("主题", p, 15, p.text)
	theme_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	theme_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	theme_row.add_child(theme_lbl)
	var theme_opt := TouchOptionButton.new()
	theme_opt.custom_minimum_size = Vector2(150, 44)
	for t in ["跟随系统", "浅色", "深色"]:
		theme_opt.add_item(t)
	var mode: String = app.theme_mode()
	theme_opt.select(2 if mode == "dark" else (1 if mode == "light" else 0))
	theme_opt.item_selected.connect(_on_theme_selected)
	theme_row.add_child(theme_opt)
	var font_row := HBoxContainer.new()
	font_row.add_theme_constant_override("separation", 8)
	av.add_child(font_row)
	var font_lbl := UIKit.make_label("字体", p, 15, p.text)
	font_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	font_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	font_row.add_child(font_lbl)
	var font_opt := TouchOptionButton.new()
	font_opt.custom_minimum_size = Vector2(150, 44)
	var font_ids: Array = UIKit.FONT_IDS
	for fid in font_ids:
		font_opt.add_item(str(UIKit.FONT_LABELS[fid]))
	var cur_font: String = app.font_mode()
	font_opt.select(max(font_ids.find(cur_font), 0))
	font_opt.item_selected.connect(_on_font_selected)
	font_row.add_child(font_opt)
	var font_tip := UIKit.make_label("字体立即生效，保存在本机设置里；「系统默认」跟随手机自带字体。", p, 12, p.muted)
	font_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	av.add_child(font_tip)
	body.add_child(app_card)

	# About
	var about_card := UIKit.card(p, 16, 14)
	var abv := VBoxContainer.new()
	abv.add_theme_constant_override("separation", 6)
	about_card.add_child(abv)
	abv.add_child(UIKit.make_label("关于", p, 18, p.text, true))
	abv.add_child(UIKit.make_label("小账本  v%s" % APP_VERSION, p, 15, p.text, true))
	var about_txt := UIKit.make_label("自用离线记账本 · Godot 4.8 + SQLite\n现有资金 + 应收 − 负债 = 实际净资产。全部数据只保存在本机，不申请网络权限。累计收支账目 %d 笔。" % app.db.record_count(), p, 13, p.muted)
	about_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	abv.add_child(about_txt)
	body.add_child(about_card)
	body.add_child(UIKit.spacer(6))
	UIKit.make_scroll_drag_friendly(scroll)


func _on_settings_categories_pressed() -> void:
	cat_kind = "expense"
	cat_keyword = ""
	screen = "categories"
	_render()


func _on_theme_selected(index: int) -> void:
	var modes := ["system", "light", "dark"]
	if index < 0 or index >= modes.size():
		return
	app.set_theme_mode(modes[index])


func _on_font_selected(index: int) -> void:
	var font_ids: Array = UIKit.FONT_IDS
	if index < 0 or index >= font_ids.size():
		return
	app.set_font_mode(str(font_ids[index]))


# ===========================================================================
# Categories page
# ===========================================================================

func _build_categories(page: VBoxContainer) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	page.add_child(head)
	var back_btn := UIKit.ghost_button("‹ 返回", p, 16, p.primary, 40)
	back_btn.pressed.connect(_on_categories_back)
	head.add_child(back_btn)
	var title := UIKit.make_label("分类管理", p, 26, p.text, true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	page.add_child(scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	body.add_child(_make_segments([{"id": "expense", "label": "支出分类"}, {"id": "income", "label": "收入分类"}], cat_kind, _on_cat_kind_change))
	var tip := UIKit.make_label("分类分两层：大类（如餐饮）下面可以有小类（早餐、午餐、晚餐、夜宵…）。记账时先选大类再选小类；小类可以不选。", p, 13, p.muted)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(tip)
	var add_btn := UIKit.primary_button("+ 新增大类", p, 17, 48)
	add_btn.pressed.connect(_open_category_editor.bind("", cat_kind, ""))
	body.add_child(add_btn)
	var search := UIKit.make_line_edit(p, "搜索大类或小类", 15)
	search.text = cat_keyword
	search.custom_minimum_size = Vector2(0, 44)
	search.text_changed.connect(_on_cat_keyword_changed)
	body.add_child(search)
	_cat_list_box = VBoxContainer.new()
	_cat_list_box.add_theme_constant_override("separation", 10)
	_cat_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_cat_list_box)
	_refresh_category_list()
	body.add_child(UIKit.spacer(8))
	UIKit.make_scroll_drag_friendly(scroll)


func _on_cat_keyword_changed(text: String) -> void:
	cat_keyword = text
	_refresh_category_list()


func _refresh_category_list() -> void:
	if _cat_list_box == null or not is_instance_valid(_cat_list_box):
		return
	for c in _cat_list_box.get_children():
		_cat_list_box.remove_child(c)
		c.queue_free()
	var keyword: String = cat_keyword.strip_edges().to_lower()
	var any := false
	for group in app.db.category_tree(cat_kind, true):
		var top: Dictionary = group["top"]
		var kids: Array = group["children"]
		var top_name: String = str(top["name"])
		var top_match: bool = keyword == "" or keyword in top_name.to_lower()
		var shown_kids: Array = []
		for ch in kids:
			if top_match or keyword in str(ch["name"]).to_lower():
				shown_kids.append(ch)
		if not top_match and shown_kids.is_empty():
			continue
		any = true
		_cat_list_box.add_child(_make_cat_parent_card(top, shown_kids, not top_match and keyword != ""))
	if not any:
		_cat_list_box.add_child(_make_empty_card("没有找到分类", "换个关键词，或点上面的「+ 新增大类」"))
	UIKit.make_drag_friendly(_cat_list_box)


func _small_cat_button(text: String, cb: Callable, width: float = 38.0, font_size: int = 14) -> Button:
	var b := UIKit.secondary_button(text, p, font_size, 36)
	b.custom_minimum_size = Vector2(width, 36)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	return b


func _make_cat_parent_card(top: Dictionary, kids: Array, children_filtered: bool) -> PanelContainer:
	var card := UIKit.card(p, 12, 12)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var top_id: String = str(top["id"])
	var archived: bool = int(top["is_archived"]) != 0
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	head.add_child(UIKit.glyph_circle(str(top["glyph"]), UIKit.hex_color(str(top["color"])), 36, 16))
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.custom_minimum_size = Vector2(0, 0)
	head.add_child(info)
	var name_lbl := UIKit.make_label(str(top["name"]), p, 16, p.muted if archived else p.text, true)
	name_lbl.clip_text = true
	info.add_child(name_lbl)
	var n_kids: int = app.db.child_count(top_id)
	var sub_text := "大类 · 小类 %d 个" % n_kids
	if archived:
		sub_text += " · 已停用"
	var sub_lbl := UIKit.make_label(sub_text, p, 11, p.muted)
	sub_lbl.clip_text = true
	info.add_child(sub_lbl)
	head.add_child(_small_cat_button("↑", _on_category_move.bind(top_id, -1)))
	head.add_child(_small_cat_button("↓", _on_category_move.bind(top_id, 1)))
	head.add_child(_small_cat_button("编辑", _open_category_editor.bind(top_id, cat_kind, ""), 52, 13))
	for ch in kids:
		v.add_child(_make_cat_child_row(ch))
	if cat_keyword.strip_edges() == "" and not children_filtered:
		var add_sub := UIKit.ghost_button("＋ 添加小类", p, 14, p.primary, 36)
		add_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_sub.alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_sub.clip_text = true
		add_sub.pressed.connect(_open_category_editor.bind("", cat_kind, top_id))
		v.add_child(add_sub)
	return card


func _make_cat_child_row(ch: Dictionary) -> HBoxContainer:
	var cid: String = str(ch["id"])
	var archived: bool = int(ch["is_archived"]) != 0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var indent := Control.new()
	indent.custom_minimum_size = Vector2(18, 0)
	indent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(indent)
	var lbl := UIKit.make_label("%s  %s%s" % [str(ch["glyph"]), str(ch["name"]), "  （已停用）" if archived else ""], p, 14, p.muted if archived else p.text)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.clip_text = true
	row.add_child(lbl)
	row.add_child(_small_cat_button("↑", _on_category_move.bind(cid, -1), 36, 13))
	row.add_child(_small_cat_button("↓", _on_category_move.bind(cid, 1), 36, 13))
	row.add_child(_small_cat_button("编辑", _open_category_editor.bind(cid, cat_kind, ""), 50, 12))
	return row


func _on_categories_back() -> void:
	screen = "settings"
	_render()


func _on_cat_kind_change(kind: String) -> void:
	cat_kind = kind
	cat_keyword = ""
	_render()


func _on_category_move(cid: String, delta: int) -> void:
	var res: Dictionary = app.db.reorder_category(cid, delta)
	if not res.get("ok", false):
		_toast(str(res.get("error", "调整顺序失败")))
		return
	if not res.get("moved", false):
		_toast("已经在最前或最后了")
		return
	_render()


# ===========================================================================
# Modal / toast infrastructure
# ===========================================================================

func _close_modal() -> void:
	if _modal_root == null:
		return
	_release_input_focus_in(_modal_root)
	for c in _modal_root.get_children():
		_modal_root.remove_child(c)
		c.queue_free()


func _begin_modal(scrollable: bool = false, scroll_height: float = 620.0) -> VBoxContainer:
	_close_modal()
	var dim := ColorRect.new()
	dim.color = p.scrim
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_modal_dim_input)
	_modal_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(396, 0)
	panel.add_theme_stylebox_override("panel", UIKit.box(p.surface, 22, p.border, 1, 18, 16))
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if scrollable:
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(360, scroll_height)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		panel.add_child(sc)
		sc.add_child(content)
	else:
		panel.add_child(content)
	return content


## Editor modal with a fixed title on top, a scrollable middle body and a fixed action footer.
## Use the returned "content" for fields, "footer" for 取消/保存/删除, and "scroll" for drag helpers.
func _begin_editor_modal(title: String, scroll_height: float = 540.0) -> Dictionary:
	_close_modal()
	var dim := ColorRect.new()
	dim.color = p.scrim
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_modal_dim_input)
	_modal_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(396, 0)
	panel.add_theme_stylebox_override("panel", UIKit.box(p.surface, 22, p.border, 1, 18, 16))
	center.add_child(panel)
	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	root_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_child(root_v)
	var title_lbl := UIKit.make_label(title, p, 20, p.text, true)
	root_v.add_child(title_lbl)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(360, scroll_height)
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	root_v.add_child(sc)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(content)
	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_child(footer)
	return {"content": content, "footer": footer, "scroll": sc}


func _on_modal_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_modal()
	elif event is InputEventScreenTouch and event.pressed:
		_close_modal()


func _show_info_modal(title: String, message: String) -> void:
	var content := _begin_modal()
	content.add_child(UIKit.make_label(title, p, 21, p.text, true))
	var msg := UIKit.make_label(message, p, 15, p.muted)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.custom_minimum_size = Vector2(340, 0)
	content.add_child(msg)
	var ok_btn := UIKit.primary_button("知道了", p, 17, 48)
	ok_btn.pressed.connect(_close_modal)
	content.add_child(ok_btn)


func _show_confirm_modal(title: String, message: String, confirm_text: String, on_confirm: Callable, danger: bool = false) -> void:
	var content := _begin_modal()
	content.add_child(UIKit.make_label(title, p, 21, p.text, true))
	var msg := UIKit.make_label(message, p, 15, p.muted)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.custom_minimum_size = Vector2(340, 0)
	content.add_child(msg)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	content.add_child(row)
	var cancel := UIKit.secondary_button("取消", p, 16, 48)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_modal)
	row.add_child(cancel)
	var confirm := UIKit.danger_button(confirm_text, p, 16, 48, true) if danger else UIKit.primary_button(confirm_text, p, 16, 48)
	confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm.pressed.connect(func():
		_close_modal()
		on_confirm.call()
	)
	row.add_child(confirm)


func _toast(message: String) -> void:
	if is_instance_valid(_toast_panel):
		_toast_panel.queue_free()
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	if is_instance_valid(_toast_root):
		for c in _toast_root.get_children():
			c.queue_free()
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.offset_left = 20
	holder.offset_right = -20
	holder.offset_top = -138
	holder.offset_bottom = -82
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_root.add_child(holder)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.box(Color(p.text, 0.92), 16, Color(0, 0, 0, 0), 0, 16, 10))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(panel)
	var lbl := UIKit.make_label(message, p, 15, p.bg, true)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(lbl)
	_toast_panel = holder
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.9)
	_toast_tween.tween_property(holder, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(holder.queue_free)


# ===========================================================================
# Date / time pickers
# ===========================================================================

func _pick_date(current_date: String, on_selected: Callable) -> void:
	_cal = {
		"year": int(current_date.substr(0, 4)),
		"month": int(current_date.substr(5, 2)),
		"selected": current_date,
		"on_selected": on_selected,
	}
	_show_date_modal()


func _show_date_modal() -> void:
	var content := _begin_modal()
	content.add_child(UIKit.make_label("选择日期", p, 20, p.text, true))
	var year: int = int(_cal["year"])
	var month: int = int(_cal["month"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	content.add_child(row)
	var prev := UIKit.secondary_button("‹", p, 20, 40)
	prev.custom_minimum_size = Vector2(40, 40)
	prev.pressed.connect(func():
		var m: int = int(_cal["month"]) - 1
		var y: int = int(_cal["year"])
		if m < 1:
			m = 12
			y -= 1
		_cal["month"] = m
		_cal["year"] = y
		_show_date_modal()
	)
	row.add_child(prev)
	var year_opt := TouchOptionButton.new()
	year_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	year_opt.custom_minimum_size = Vector2(0, 40)
	var current_year: int = int(DateUtil.today_iso().substr(0, 4))
	var y_start: int = min(1990, year)
	var y_end: int = max(current_year + 1, year)
	for y in range(y_start, y_end + 1):
		year_opt.add_item("%d年" % y)
		year_opt.set_item_metadata(year_opt.get_item_count() - 1, y)
		if y == year:
			year_opt.select(year_opt.get_item_count() - 1)
	year_opt.item_selected.connect(func(i: int):
		var yy: int = int(year_opt.get_item_metadata(i))
		_cal["year"] = yy
		_show_date_modal.call_deferred()
	)
	row.add_child(year_opt)
	var month_opt := TouchOptionButton.new()
	month_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	month_opt.custom_minimum_size = Vector2(0, 40)
	for m in range(1, 13):
		month_opt.add_item("%d月" % m)
		month_opt.set_item_metadata(m - 1, m)
	if month >= 1 and month <= 12:
		month_opt.select(month - 1)
	month_opt.item_selected.connect(func(i: int):
		var mm: int = int(month_opt.get_item_metadata(i))
		_cal["month"] = mm
		_show_date_modal.call_deferred()
	)
	row.add_child(month_opt)
	var nxt := UIKit.secondary_button("›", p, 20, 40)
	nxt.custom_minimum_size = Vector2(40, 40)
	nxt.pressed.connect(func():
		var m: int = int(_cal["month"]) + 1
		var y: int = int(_cal["year"])
		if m > 12:
			m = 1
			y += 1
		_cal["month"] = m
		_cal["year"] = y
		_show_date_modal()
	)
	row.add_child(nxt)

	# Weekday header + day grid
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(grid)
	for wd in ["一", "二", "三", "四", "五", "六", "日"]:
		var wl := UIKit.make_label(wd, p, 12, p.muted)
		wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(wl)
	var first_iso: String = "%04d-%02d-01" % [year, month]
	var offset: int = DateUtil.weekday_index(first_iso)
	for i in range(offset):
		var empty := Control.new()
		empty.custom_minimum_size = Vector2(0, 38)
		empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(empty)
	var total_days: int = DateUtil.days_in_month(year, month)
	var today: String = DateUtil.today_iso()
	var selected: String = str(_cal["selected"])
	for day_num in range(1, total_days + 1):
		var date_str: String = "%04d-%02d-%02d" % [year, month, day_num]
		var btn := Button.new()
		btn.text = str(day_num)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		btn.add_theme_font_size_override("font_size", 14)
		if date_str == selected:
			UIKit.style_button(btn, p, p.primary, p.on_primary, 14, 10, true, Color(0, 0, 0, 0), 0, 4, 8)
		elif date_str == today:
			UIKit.style_button(btn, p, Color(p.primary, 0.12), p.primary, 14, 10, true, p.primary, 1, 4, 8)
		else:
			UIKit.style_button(btn, p, Color(0, 0, 0, 0), p.text, 14, 10, false, Color(0, 0, 0, 0), 0, 4, 8)
		btn.pressed.connect(func():
			_cal["selected"] = date_str
			_show_date_modal()
		)
		grid.add_child(btn)

	var sel_lbl := UIKit.make_label("已选：" + _friendly_date(selected), p, 14, p.primary, true)
	content.add_child(sel_lbl)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	content.add_child(bottom)
	var today_btn := UIKit.ghost_button("今天", p, 15, p.primary, 44)
	today_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	today_btn.pressed.connect(func():
		_cal["year"] = int(today.substr(0, 4))
		_cal["month"] = int(today.substr(5, 2))
		_cal["selected"] = today
		_show_date_modal()
	)
	bottom.add_child(today_btn)
	var cancel := UIKit.secondary_button("取消", p, 16, 46)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_modal)
	bottom.add_child(cancel)
	var ok_btn := UIKit.primary_button("确定", p, 16, 46)
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_btn.pressed.connect(func():
		var cb: Callable = _cal["on_selected"]
		var picked: String = str(_cal["selected"])
		_close_modal()
		cb.call(picked)
	)
	bottom.add_child(ok_btn)


func _pick_time(current_hm: String, on_selected: Callable) -> void:
	var parts := current_hm.split(":")
	var hh := int(parts[0]) if parts.size() > 0 else 0
	var mm := int(parts[1]) if parts.size() > 1 else 0
	_time_pick = {"hour": hh, "minute": mm, "on_selected": on_selected}
	_show_time_modal()


func _show_time_modal() -> void:
	var content := _begin_modal()
	content.add_child(UIKit.make_label("选择时间", p, 20, p.text, true))
	var hh: int = int(_time_pick["hour"])
	var mm: int = int(_time_pick["minute"])
	var preview := UIKit.make_label("%02d:%02d" % [hh, mm], p, 40, p.primary, true)
	preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(preview)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	content.add_child(row)
	var hour_opt := TouchOptionButton.new()
	hour_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hour_opt.custom_minimum_size = Vector2(0, 46)
	for h in range(0, 24):
		hour_opt.add_item("%02d 时" % h)
	hour_opt.select(hh)
	hour_opt.item_selected.connect(func(i: int):
		_time_pick["hour"] = i
		_show_time_modal.call_deferred()
	)
	row.add_child(hour_opt)
	var min_opt := TouchOptionButton.new()
	min_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	min_opt.custom_minimum_size = Vector2(0, 46)
	for m in range(0, 60):
		min_opt.add_item("%02d 分" % m)
	min_opt.select(mm)
	min_opt.item_selected.connect(func(i: int):
		_time_pick["minute"] = i
		_show_time_modal.call_deferred()
	)
	row.add_child(min_opt)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	content.add_child(bottom)
	var now_btn := UIKit.ghost_button("现在", p, 15, p.primary, 44)
	now_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	now_btn.pressed.connect(func():
		var hm: String = DateUtil.now_iso().substr(11, 5)
		_time_pick["hour"] = int(hm.substr(0, 2))
		_time_pick["minute"] = int(hm.substr(3, 2))
		_show_time_modal()
	)
	bottom.add_child(now_btn)
	var cancel := UIKit.secondary_button("取消", p, 16, 46)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_modal)
	bottom.add_child(cancel)
	var ok_btn := UIKit.primary_button("确定", p, 16, 46)
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_btn.pressed.connect(func():
		var cb: Callable = _time_pick["on_selected"]
		var hm: String = "%02d:%02d" % [int(_time_pick["hour"]), int(_time_pick["minute"])]
		_close_modal()
		cb.call(hm)
	)
	bottom.add_child(ok_btn)


# ===========================================================================
# Record editor (edit existing)
# ===========================================================================

func _open_record_editor(rid: String) -> void:
	var rec: Dictionary = app.db.get_record(rid)
	if rec.is_empty():
		_toast("这笔账目不存在")
		return
	var rec_cat: Dictionary = app.db.get_category(str(rec["category_id"]))
	var rec_top: String = str(rec_cat.get("parent_id", ""))
	if rec_top == "":
		rec_top = str(rec["category_id"])
	_editor = {
		"id": rid,
		"kind": str(rec["kind"]),
		"amount_text": Money.format_number(int(rec["amount_cents"])),
		"top_id": rec_top,
		"category_id": str(rec["category_id"]),
		"account_id": str(rec["account_id"]),
		"occurred_at": str(rec["occurred_at"]),
		"note": str(rec["note"]),
	}
	_show_editor_modal()


func _show_editor_modal() -> void:
	var content := _begin_modal()
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	content.add_child(title_row)
	var etitle := UIKit.make_label("编辑账目", p, 21, p.text, true)
	etitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(etitle)
	content.add_child(_make_type_toggle(str(_editor["kind"]), _on_editor_kind))
	var accent: Color = p.expense if str(_editor["kind"]) == "expense" else p.income
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 6)
	content.add_child(arow)
	var sym := UIKit.make_label("¥", p, 26, accent, true)
	sym.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arow.add_child(sym)
	var amount_edit := _make_amount_edit(str(_editor["amount_text"]), p.text, func(t): _editor["amount_text"] = t, 32)
	amount_edit.custom_minimum_size = Vector2(0, 50)
	arow.add_child(amount_edit)

	content.add_child(UIKit.make_label("分类", p, 13, p.muted, true))
	var kind: String = str(_editor["kind"])
	var top_id: String = str(_editor["top_id"])
	var current_cat: String = str(_editor["category_id"])
	# Top-level category chips
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(grid)
	for c in app.db.list_top_categories(kind, true):
		var cid: String = str(c["id"])
		if int(c["is_archived"]) != 0 and cid != top_id:
			continue
		var btn := Button.new()
		btn.text = "%s %s" % [str(c["glyph"]), str(c["name"])]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.clip_text = true
		_style_category_chip(btn, cid == top_id, UIKit.hex_color(str(c["color"])))
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(_on_editor_top.bind(cid))
		grid.add_child(btn)
	# Second-level chips for the selected top category
	var top_cat: Dictionary = app.db.get_category(top_id)
	if not top_cat.is_empty():
		var allowed_kids: Array = []
		for ch in app.db.list_child_categories(top_id, true):
			if int(ch["is_archived"]) == 0 or str(ch["id"]) == current_cat:
				allowed_kids.append(ch)
		if allowed_kids.size() > 0:
			content.add_child(UIKit.make_label("「%s」小类（可不选）" % str(top_cat["name"]), p, 12, p.muted))
			var sgrid := GridContainer.new()
			sgrid.columns = 4
			sgrid.add_theme_constant_override("h_separation", 8)
			sgrid.add_theme_constant_override("v_separation", 8)
			sgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			content.add_child(sgrid)
			var entries: Array = [{"id": top_id, "text": "不细分", "color": str(top_cat["color"])}]
			for ch in allowed_kids:
				entries.append({"id": str(ch["id"]), "text": "%s %s" % [str(ch["glyph"]), str(ch["name"])], "color": str(ch["color"])})
			for item in entries:
				var sid: String = str(item["id"])
				var sb := Button.new()
				sb.text = str(item["text"])
				sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				sb.custom_minimum_size = Vector2(0, 38)
				sb.clip_text = true
				_style_category_chip(sb, sid == current_cat, UIKit.hex_color(str(item["color"])))
				sb.add_theme_font_size_override("font_size", 13)
				sb.pressed.connect(_on_editor_category.bind(sid))
				sgrid.add_child(sb)
	# Payment / receiving account
	content.add_child(UIKit.make_label("付款账户" if kind == "expense" else "收款账户", p, 12, p.muted, true))
	var acc_opt := TouchOptionButton.new()
	acc_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acc_opt.custom_minimum_size = Vector2(0, 42)
	var cur_acc: String = str(_editor.get("account_id", ""))
	var acc_sel := 0
	for a in app.db.list_accounts(true):
		var aid: String = str(a["id"])
		if int(a["is_archived"]) != 0 and aid != cur_acc:
			continue
		if kind == "income" and str(a["kind"]) == ACCOUNT_CREDIT_VALUE and aid != cur_acc:
			continue
		var ai := acc_opt.get_item_count()
		acc_opt.add_item(_account_option_text(a))
		acc_opt.set_item_metadata(ai, aid)
		if aid == cur_acc:
			acc_sel = ai
	if acc_opt.get_item_count() > 0:
		acc_opt.select(acc_sel)
		acc_opt.item_selected.connect(_on_editor_account_selected.bind(acc_opt))
		content.add_child(acc_opt)

	var occ: String = str(_editor["occurred_at"])
	var date_str: String = occ.substr(0, 10)
	var time_str: String = occ.substr(11, 5)
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 8)
	content.add_child(drow)
	var date_btn := UIKit.secondary_button("日期  " + _friendly_date(date_str), p, 14, 42)
	date_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	date_btn.pressed.connect(func():
		_pick_date(str(_editor["occurred_at"]).substr(0, 10), func(d: String):
			_editor["occurred_at"] = d + "T" + str(_editor["occurred_at"]).substr(11)
			_show_editor_modal()
		)
	)
	drow.add_child(date_btn)
	var time_btn := UIKit.secondary_button("时间  " + time_str, p, 14, 42)
	time_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_btn.pressed.connect(func():
		_pick_time(str(_editor["occurred_at"]).substr(11, 5), func(t: String):
			_editor["occurred_at"] = str(_editor["occurred_at"]).substr(0, 10) + "T" + t + ":00"
			_show_editor_modal()
		)
	)
	drow.add_child(time_btn)

	var note_edit := UIKit.make_line_edit(p, "备注（选填）", 15)
	note_edit.text = str(_editor["note"])
	note_edit.max_length = 200
	note_edit.custom_minimum_size = Vector2(0, 44)
	note_edit.text_changed.connect(func(t): _editor["note"] = t)
	content.add_child(note_edit)

	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	content.add_child(brow)
	var cancel := UIKit.secondary_button("取消", p, 16, 48)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_modal)
	brow.add_child(cancel)
	var save := UIKit.primary_button("保存修改", p, 16, 48)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_editor)
	brow.add_child(save)
	var del := UIKit.danger_button("删除这笔账目", p, 15, 44, false)
	del.pressed.connect(_confirm_delete_record)
	content.add_child(del)


func _on_editor_kind(kind: String) -> void:
	if str(_editor.get("kind", "")) == kind:
		return
	_editor["kind"] = kind
	var tops: Array = app.db.list_top_categories(kind, false)
	var first_id: String = str(tops[0]["id"]) if tops.size() > 0 else ""
	_editor["top_id"] = first_id
	_editor["category_id"] = first_id
	var acc: Dictionary = app.db.get_account(str(_editor.get("account_id", "")))
	if acc.is_empty() or (kind == "income" and str(acc["kind"]) == ACCOUNT_CREDIT_VALUE) or int(acc["is_archived"]) != 0:
		var pick := ""
		for a in app.db.list_accounts(false):
			if kind == "income" and str(a["kind"]) == ACCOUNT_CREDIT_VALUE:
				continue
			pick = str(a["id"])
			break
		_editor["account_id"] = pick
	_show_editor_modal()


func _on_editor_top(top_id: String) -> void:
	if str(_editor.get("top_id", "")) == top_id:
		return
	_editor["top_id"] = top_id
	_editor["category_id"] = top_id
	_show_editor_modal()


func _on_editor_category(cid: String) -> void:
	_editor["category_id"] = cid
	_show_editor_modal()


func _on_editor_account_selected(index: int, opt: OptionButton) -> void:
	if index >= 0 and index < opt.get_item_count():
		_editor["account_id"] = str(opt.get_item_metadata(index))


func _save_editor() -> void:
	var cents := Money.parse_to_cents(str(_editor.get("amount_text", "")))
	if cents < 0:
		_toast("请输入正确的金额（最多两位小数）")
		return
	var res: Dictionary = app.db.update_record(str(_editor["id"]), str(_editor["kind"]), cents, str(_editor["category_id"]), str(_editor.get("account_id", "")), str(_editor["occurred_at"]), str(_editor.get("note", "")))
	if not res.get("ok", false):
		_toast(str(res.get("error", "保存失败")))
		return
	_close_modal()
	app.notify_data_changed()
	_render()
	_toast("已保存修改")


func _confirm_delete_record() -> void:
	var rid: String = str(_editor.get("id", ""))
	_show_confirm_modal("删除这笔账目？", "删除后无法恢复，但可以从导入过的备份里找回。确定要删除吗？", "删除", func():
		if app.db.delete_record(rid):
			_close_modal()
			app.notify_data_changed()
			_render()
			_toast("已删除这笔账目")
		else:
			_toast(str(app.db.last_error))
	, true)


# ===========================================================================
# Category editor
# ===========================================================================

func _open_category_editor(cid: String, kind: String, parent_id: String = "") -> void:
	if cid == "":
		if parent_id != "":
			var parent: Dictionary = app.db.get_category(parent_id)
			if parent.is_empty():
				_toast("所属大类不存在")
				return
			kind = str(parent["kind"])
			_cat_editor = {"id": "", "kind": kind, "level": "child", "parent_id": parent_id, "name": "", "glyph": "", "color": str(parent["color"])}
		else:
			if kind != "expense" and kind != "income":
				kind = "expense"
			_cat_editor = {"id": "", "kind": kind, "level": "top", "parent_id": "", "name": "", "glyph": "", "color": COLOR_SWATCHES[0]}
	else:
		var cat: Dictionary = app.db.get_category(cid)
		if cat.is_empty():
			_toast("分类不存在")
			return
		var pid: String = str(cat["parent_id"])
		_cat_editor = {
			"id": cid, "kind": str(cat["kind"]),
			"level": "child" if pid != "" else "top",
			"parent_id": pid,
			"name": str(cat["name"]), "glyph": str(cat["glyph"]), "color": str(cat["color"]),
		}
	_show_category_editor_modal()


func _show_category_editor_modal() -> void:
	var content := _begin_modal()
	var editing: bool = str(_cat_editor.get("id", "")) != ""
	var kind: String = str(_cat_editor["kind"])
	var level: String = str(_cat_editor.get("level", "top"))
	var heading := "编辑分类"
	if not editing:
		heading = "新增小类" if level == "child" else "新增大类"
	content.add_child(UIKit.make_label(heading, p, 21, p.text, true))
	content.add_child(UIKit.make_label("收支类型：%s" % ("支出" if kind == "expense" else "收入"), p, 13, p.muted))
	if not editing:
		content.add_child(UIKit.make_label("这个分类放在哪一层？", p, 13, p.muted, true))
		content.add_child(_make_segments([{"id": "top", "label": "大类（第一层）"}, {"id": "child", "label": "小类（第二层）"}], level, _on_cat_level_change))
	if level == "child":
		var pid_now: String = str(_cat_editor.get("parent_id", ""))
		if editing:
			var parent_cat: Dictionary = app.db.get_category(pid_now)
			content.add_child(UIKit.make_label("所属大类：%s" % str(parent_cat.get("name", "（不存在）")), p, 13, p.primary, true))
		else:
			content.add_child(UIKit.make_label("所属大类", p, 13, p.muted, true))
			var tops: Array = app.db.list_top_categories(kind, true)
			var parent_opt := TouchOptionButton.new()
			parent_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			parent_opt.custom_minimum_size = Vector2(0, 44)
			var selected_p := 0
			for i in range(tops.size()):
				var t: Dictionary = tops[i]
				parent_opt.add_item(str(t["glyph"]) + "  " + str(t["name"]) + ("（停用）" if int(t["is_archived"]) != 0 else ""))
				if str(t["id"]) == pid_now:
					selected_p = i
			if tops.size() > 0:
				if pid_now == "":
					pid_now = str(tops[0]["id"])
					_cat_editor["parent_id"] = pid_now
				parent_opt.select(selected_p)
				parent_opt.item_selected.connect(_on_cat_parent_selected.bind(parent_opt))
				content.add_child(parent_opt)
			else:
				content.add_child(UIKit.make_label("当前还没有大类，请先新增大类。", p, 13, p.expense))
	content.add_child(UIKit.make_label("分类名称", p, 13, p.muted, true))
	var name_edit := UIKit.make_line_edit(p, "例如：午餐" if level == "child" else "例如：宠物", 17)
	name_edit.text = str(_cat_editor["name"])
	name_edit.max_length = 12
	name_edit.custom_minimum_size = Vector2(0, 46)
	name_edit.text_changed.connect(func(t): _cat_editor["name"] = t)
	content.add_child(name_edit)
	content.add_child(UIKit.make_label("图标字（1～2 个字，会显示在圆形色块里）", p, 13, p.muted, true))
	var glyph_edit := UIKit.make_line_edit(p, "例如：午" if level == "child" else "例如：宠", 17)
	glyph_edit.text = str(_cat_editor["glyph"])
	glyph_edit.max_length = 2
	glyph_edit.custom_minimum_size = Vector2(0, 46)
	glyph_edit.text_changed.connect(func(t): _cat_editor["glyph"] = t)
	content.add_child(glyph_edit)
	content.add_child(UIKit.make_label("颜色", p, 13, p.muted, true))
	var swatches := GridContainer.new()
	swatches.columns = 5
	swatches.add_theme_constant_override("h_separation", 8)
	swatches.add_theme_constant_override("v_separation", 8)
	swatches.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(swatches)
	var current_color: String = str(_cat_editor["color"]).to_upper()
	for hex in COLOR_SWATCHES:
		var btn := Button.new()
		btn.text = "✓" if hex.to_upper() == current_color else ""
		btn.custom_minimum_size = Vector2(0, 44)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var selected: bool = hex.to_upper() == current_color
		UIKit.style_button(btn, p, UIKit.hex_color(hex), Color("#FFFFFF"), 18, 12, true, p.text if selected else Color(0, 0, 0, 0), 2 if selected else 0, 4, 6)
		btn.pressed.connect(func():
			_cat_editor["color"] = hex
			_show_category_editor_modal()
		)
		swatches.add_child(btn)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	content.add_child(row)
	var cancel := UIKit.secondary_button("取消", p, 16, 48)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_modal)
	row.add_child(cancel)
	var save := UIKit.primary_button("保存", p, 16, 48)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_category_editor)
	row.add_child(save)
	if editing:
		var cat: Dictionary = app.db.get_category(str(_cat_editor["id"]))
		var archived: bool = not cat.is_empty() and int(cat["is_archived"]) != 0
		var toggle := UIKit.secondary_button("启用这个分类" if archived else "停用这个分类", p, 15, 44)
		toggle.pressed.connect(_toggle_category_archive)
		content.add_child(toggle)
		var del := UIKit.danger_button("删除这个分类", p, 15, 44, false)
		del.pressed.connect(_confirm_delete_category)
		content.add_child(del)


func _on_cat_level_change(level: String) -> void:
	_cat_editor["level"] = level
	if level == "top":
		_cat_editor["parent_id"] = ""
	else:
		var tops: Array = app.db.list_top_categories(str(_cat_editor["kind"]), false)
		if tops.size() > 0:
			_cat_editor["parent_id"] = str(tops[0]["id"])
			_cat_editor["color"] = str(tops[0]["color"])
		else:
			_cat_editor["parent_id"] = ""
	_show_category_editor_modal()


func _on_cat_parent_selected(index: int, opt: OptionButton) -> void:
	var tops: Array = app.db.list_top_categories(str(_cat_editor["kind"]), true)
	if index >= 0 and index < tops.size():
		_cat_editor["parent_id"] = str(tops[index]["id"])


func _save_category_editor() -> void:
	var name: String = str(_cat_editor.get("name", "")).strip_edges()
	var glyph: String = str(_cat_editor.get("glyph", "")).strip_edges()
	var color: String = str(_cat_editor.get("color", COLOR_SWATCHES[0]))
	var cid: String = str(_cat_editor.get("id", ""))
	var res: Dictionary
	if cid == "":
		var parent_id := ""
		if str(_cat_editor.get("level", "top")) == "child":
			parent_id = str(_cat_editor.get("parent_id", ""))
		res = app.db.add_category(str(_cat_editor["kind"]), name, glyph, color, parent_id)
	else:
		res = app.db.update_category(cid, name, glyph, color)
	if not res.get("ok", false):
		_toast(str(res.get("error", "保存失败")))
		return
	_close_modal()
	app.notify_data_changed()
	_render()
	_toast("已保存分类")


func _confirm_delete_category() -> void:
	var cid: String = str(_cat_editor.get("id", ""))
	var cat: Dictionary = app.db.get_category(cid)
	if cat.is_empty():
		_toast("分类不存在")
		return
	var blocker: String = app.db.category_delete_blocker(cid)
	if blocker != "":
		_show_info_modal("无法删除", blocker)
		return
	_show_confirm_modal("删除分类「%s」？" % str(cat["name"]), "删除后不可恢复。确定要删除这个分类吗？", "删除", func():
		var res: Dictionary = app.db.delete_category(cid)
		if not res.get("ok", false):
			_show_info_modal("无法删除", str(res.get("error", "删除失败")))
			return
		_close_modal()
		app.notify_data_changed()
		_render()
		_toast("已删除分类")
	, true)


func _toggle_category_archive() -> void:
	var cid: String = str(_cat_editor.get("id", ""))
	var cat: Dictionary = app.db.get_category(cid)
	if cat.is_empty():
		_toast("分类不存在")
		return
	var target_archived: bool = int(cat["is_archived"]) == 0
	var res: Dictionary = app.db.set_category_archived(cid, target_archived)
	if not res.get("ok", false):
		_toast(str(res.get("error", "操作失败")))
		return
	_close_modal()
	app.notify_data_changed()
	_render()
	_toast("已停用分类，历史账目仍保留" if target_archived else "已启用分类")


# ===========================================================================
# Backup export / import UI (native file dialogs / Android SAF)
# ===========================================================================

func _request_export() -> void:
	var fname: String = app.db.make_backup_filename()
	var cur: String = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	var filters := PackedStringArray(["*.json;JSON 备份文件;application/json"])
	var err: int = DisplayServer.file_dialog_show("导出备份", cur, fname, false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, filters, _on_export_path_chosen)
	if err != OK:
		if OS.has_feature("android"):
			_show_info_modal("无法导出", "系统文件选择器不可用（错误码 %d）。" % err)
		else:
			_export_fallback_and_show()


func _on_export_path_chosen(status: bool, paths: PackedStringArray, _filter_index: int) -> void:
	if not status or paths.is_empty():
		return
	var res: Dictionary = app.export_to_path(str(paths[0]))
	if not res.get("ok", false):
		_show_info_modal("导出失败", str(res.get("error", "未知错误")))
		return
	_render()
	_toast("备份已导出")


func _export_fallback_and_show() -> void:
	var res: Dictionary = app.export_fallback()
	if not res.get("ok", false):
		_show_info_modal("导出失败", str(res.get("error", "未知错误")))
		return
	_render()
	_show_info_modal("备份已导出", "系统文件选择器当前不可用，备份已保存到：\n%s" % str(res.get("path", "")))


func _request_import() -> void:
	var filters := PackedStringArray(["*/*"])
	var err: int = DisplayServer.file_dialog_show("选择备份文件", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, filters, _on_import_path_chosen)
	if err != OK:
		_show_info_modal("无法导入", "系统文件选择器不可用（错误码 %d）。" % err)


func _on_import_path_chosen(status: bool, paths: PackedStringArray, _filter_index: int) -> void:
	if not status or paths.is_empty():
		return
	var read_res: Dictionary = app.read_backup_file(str(paths[0]))
	if not read_res.get("ok", false):
		_show_info_modal("读取失败", str(read_res.get("error", "未知错误")))
		return
	var preview: Dictionary = app.db.preview_import(str(read_res["text"]))
	if not preview.get("ok", false):
		_show_info_modal("无法导入这个备份", "文件校验未通过：\n%s" % str(preview.get("error", "未知错误")))
		return
	_pending_import = {"preview": preview}
	_show_import_modal()


func _show_import_modal() -> void:
	if _pending_import.is_empty():
		return
	var pv: Dictionary = _pending_import["preview"]
	var content := _begin_modal()
	content.add_child(UIKit.make_label("确认导入备份", p, 21, p.text, true))
	var info_card := PanelContainer.new()
	info_card.add_theme_stylebox_override("panel", UIKit.box(p.surface_alt, 14, Color(0, 0, 0, 0), 0, 12, 10))
	content.add_child(info_card)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 4)
	info_card.add_child(iv)
	var exported_text: String = str(pv.get("exported_at", ""))
	if DateUtil.is_valid_iso(exported_text):
		exported_text = DateUtil.long_datetime(exported_text)
	var from_ver: String = str(pv.get("app_version", ""))
	if from_ver == "":
		from_ver = "未知"
	var lines := [
		"导出时间：%s" % exported_text,
		"来源版本：%s" % from_ver,
		"账目：共 %d 条（本机已有 %d 条，将新增 %d 条）" % [int(pv["record_total"]), int(pv["existing_record_count"]), int(pv["new_record_count"])],
		"分类：共 %d 个（将新增 %d 个）" % [int(pv["category_total"]), int(pv["new_category_count"])],
		"账户：共 %d 个（将新增 %d 个）" % [int(pv.get("account_total", 0)), int(pv.get("new_account_count", 0))],
		"往来：应收 %d 笔 · 应付 %d 笔 · 转账/还款 %d 笔" % [int(pv.get("receivable_total", 0)), int(pv.get("payable_total", 0)), int(pv.get("transfer_total", 0))],
	]
	for line in lines:
		var lbl := UIKit.make_label(str(line), p, 14, p.text)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		iv.add_child(lbl)
	var merge_note := UIKit.make_label("合并导入：只添加本机没有的账目、账户和往来记录，按 ID 跳过已存在的，不覆盖现有内容。", p, 13, p.muted)
	merge_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(merge_note)
	var merge_btn := UIKit.primary_button("合并导入（新增 %d 条）" % int(pv["new_record_count"]), p, 16, 50)
	merge_btn.pressed.connect(_execute_import.bind("merge"))
	content.add_child(merge_btn)
	var replace_note := UIKit.make_label("覆盖恢复：清空本机现有账目、分类、账户、往来、还款记录和设置，完全恢复为备份内容。", p, 13, p.muted)
	replace_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(replace_note)
	var replace_btn := UIKit.danger_button("覆盖恢复（替换全部）", p, 16, 48, true)
	replace_btn.pressed.connect(_confirm_replace_import)
	content.add_child(replace_btn)
	var cancel := UIKit.secondary_button("取消", p, 15, 42)
	cancel.pressed.connect(_close_modal)
	content.add_child(cancel)


func _confirm_replace_import() -> void:
	_show_confirm_modal("覆盖恢复？", "将清空本机现有账目、分类、账户、往来、还款记录和设置，并替换为这个备份里的内容。\n\n导入前的本机数据会自动保留一份快照。确定继续吗？", "覆盖恢复", _execute_import.bind("replace"), true)


func _execute_import(mode: String) -> void:
	if _pending_import.is_empty():
		return
	var pv: Dictionary = _pending_import["preview"]
	var res: Dictionary = app.import_payload(pv["payload"], mode)
	if not res.get("ok", false):
		_show_info_modal("导入失败", str(res.get("error", "未知错误")))
		return
	_pending_import = {}
	_close_modal()
	bills_category = ""
	bills_kind = ""
	_ensure_entry_category()
	_ensure_entry_accounts()
	_render()
	var msg: String
	if mode == "merge":
		msg = "合并完成：新增 %d 条账目、%d 个账户、%d 笔应收、%d 笔应付、%d 笔转账/还款；跳过已存在账目 %d 条。" % [int(res["added_records"]), int(res.get("added_accounts", 0)), int(res.get("added_receivables", 0)), int(res.get("added_payables", 0)), int(res.get("added_transfers", 0)), int(res["skipped_records"])]
	else:
		msg = "恢复完成：共载入 %d 条账目、%d 个分类、%d 个账户、%d 笔应收、%d 笔应付。" % [int(res["added_records"]), int(res["added_categories"]), int(res.get("added_accounts", 0)), int(res.get("added_receivables", 0)), int(res.get("added_payables", 0))]
	msg += "\n导入前的本机数据已自动保存为快照。"
	_show_info_modal("导入完成", msg)
