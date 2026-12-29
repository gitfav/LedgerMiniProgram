extends SceneTree
## Headless interaction tests for the schema-v3 UI (accounts, ledger modes, IOUs, periods, backup).
## Drives real buttons/signals against a throwaway database.

const DB = preload("res://scripts/db.gd")
const DateUtil = preload("res://scripts/date_util.gd")
const UIKit = preload("res://scripts/ui_kit.gd")

var main: Control
var app: Node
var db
var _passed := 0
var _failed := 0
const DB_PATH := "res://.cache/ui_test.db"
const BACKUP_PATH := "res://.cache/ui_test_backup.json"


func check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  [FAIL] ", msg)


func eq(actual: Variant, expected: Variant, msg: String) -> void:
	check(actual == expected, "%s (expected=%s, actual=%s)" % [msg, str(expected), str(actual)])


func _cleanup(p: String) -> void:
	for suffix in ["", "-wal", "-shm"]:
		var fp: String = p + str(suffix)
		if FileAccess.file_exists(fp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fp))


func _frames(n: int = 1) -> void:
	for i in range(n):
		await process_frame


func _find_button(node: Node, text: String, exact: bool = true) -> Button:
	if node == null:
		return null
	for ch in node.find_children("*", "Button", true, false):
		if ch is OptionButton:
			continue
		var b: Button = ch
		if exact and b.text == text:
			return b
		if not exact and b.text.contains(text):
			return b
	return null


func _find_line_edit(node: Node, placeholder: String) -> LineEdit:
	if node == null:
		return null
	for ch in node.find_children("*", "LineEdit", true, false):
		var e: LineEdit = ch
		if e.placeholder_text == placeholder:
			return e
	return null


func _find_option_containing(node: Node, text: String) -> OptionButton:
	if node == null:
		return null
	for ch in node.find_children("*", "OptionButton", true, false):
		var o: OptionButton = ch
		for i in range(o.get_item_count()):
			if o.get_item_text(i).contains(text):
				return o
	return null


func _select_meta(opt: OptionButton, meta: String) -> bool:
	for i in range(opt.get_item_count()):
		if str(opt.get_item_metadata(i)) == meta:
			opt.select(i)
			opt.item_selected.emit(i)
			return true
	return false


func _find_option_by_meta(node: Node, meta: String) -> OptionButton:
	if node == null:
		return null
	for ch in node.find_children("*", "OptionButton", true, false):
		var o: OptionButton = ch
		for i in range(o.get_item_count()):
			if str(o.get_item_metadata(i)) == meta:
				return o
	return null


func _press(node: Node, text: String, exact: bool = true) -> bool:
	var b := _find_button(node, text, exact)
	if b == null:
		check(false, "button not found: " + text)
		return false
	b.pressed.emit()
	return true


func _set_text(edit: LineEdit, text: String) -> void:
	edit.text = text
	edit.text_changed.emit(text)


func _has_label_containing(node: Node, text: String) -> bool:
	if node == null:
		return false
	for ch in node.find_children("*", "Label", true, false):
		if (ch as Label).text.contains(text):
			return true
	return false


func _inside_scroll(node: Node) -> bool:
	var cur: Node = node.get_parent()
	while cur != null:
		if cur is ScrollContainer:
			return true
		cur = cur.get_parent()
	return false


func _find_row_button_by_label(root_node: Node, text: String) -> Button:
	if root_node == null:
		return null
	for ch in root_node.find_children("*", "Button", true, false):
		if ch is OptionButton:
			continue
		var b: Button = ch
		if b.text == "" and _has_label_containing(b, text):
			return b
	return null


func _swipe(viewport: Window, from: Vector2, to: Vector2, steps: int = 8) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = from
	touch.pressed = true
	viewport.push_input(touch)
	await _frames(1)
	var prev: Vector2 = from
	for i in range(1, steps + 1):
		var pos: Vector2 = from.lerp(to, float(i) / float(steps))
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = pos
		drag.relative = pos - prev
		drag.velocity = (pos - prev) * 60.0
		viewport.push_input(drag)
		prev = pos
		await _frames(1)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = to
	up.pressed = false
	viewport.push_input(up)
	await _frames(1)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	print("== ui test setup ==")
	app = root.get_node("App")
	if app.db != null and app.db.is_open():
		app.db.close()
	_cleanup(DB_PATH)
	_cleanup(BACKUP_PATH)
	db = DB.new(DB_PATH)
	check(db.open(), "open test db: " + str(db.last_error))
	app.db = db
	app.startup_error = ""
	db.set_setting("theme", "light")
	check(db.update_account("acc_cash", "现金", "cash", "现", "#5FA778", 1000000, 0)["ok"], "set test cash opening 10000")
	check(db.update_account("acc_huabei", "花呗", "huabei", "花", "#E0A458", 0, 1000000)["ok"], "set test huabei limit 10000")
	root.size = Vector2i(432, 900)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(2)
	check(main.screen == "home", "starts on home screen")
	eq(main.entry_mode, "expense", "default entry mode is expense")
	eq(main.entry_top_id, "exp_food", "default top category 餐饮")
	eq(main.entry_category_id, "exp_food", "default target 不细分")
	eq(main.entry_account_id, "acc_cash", "default account is 现金")
	check(_find_button(main, "收入", true) != null and _find_button(main, "还款/转账", true) != null and _find_button(main, "垫付/借出", true) != null, "all four entry mode buttons exist")

	print("== home layout: no horizontal overflow, amount stays left aligned ==")
	for mode_check in ["expense", "income", "transfer", "advance"]:
		if str(main.entry_mode) != mode_check:
			main._on_home_mode_change(mode_check)
			await _frames(3)
		var home_page: Control = main._page.get_child(0)
		check(home_page.size.x <= 396.6, "home page width stays inside screen (%s: %.1f)" % [mode_check, home_page.size.x])
		var home_scroll: ScrollContainer = null
		for ch in home_page.find_children("*", "ScrollContainer", true, false):
			home_scroll = ch
			break
		if home_scroll != null:
			var home_body: Control = home_scroll.get_child(0)
			check(home_body.get_combined_minimum_size().x <= 340.0, "home content minimum width stays compact even with wider phone fonts (%s: %.1f)" % [mode_check, home_body.get_combined_minimum_size().x])
		var home_amt := _find_line_edit(main, "0.00")
		check(home_amt != null and home_amt.alignment == HORIZONTAL_ALIGNMENT_LEFT, "home amount input remains left aligned (%s)" % mode_check)
		check(home_amt != null and home_amt.size_flags_horizontal == Control.SIZE_EXPAND_FILL, "home amount input expands like before (%s)" % mode_check)
		if mode_check == "expense":
			var hint_wrap_ok := false
			for lbl in home_page.find_children("*", "Label", true, false):
				var l: Label = lbl
				if l.text.contains("金额最多两位小数") and l.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART:
					hint_wrap_ok = true
			check(hint_wrap_ok, "home amount hint wraps so it cannot widen the page")
	main._on_home_mode_change("expense")
	await _frames(3)
	eq(main.entry_mode, "expense", "reset to expense mode for the remaining tests")

	print("== keyboard avoidance: bottom home note stays above the keyboard ==")
	main._kb_test_height = 280.0
	var home_note := _find_line_edit(main, "备注（选填）")
	check(home_note != null, "home note field exists")
	if home_note != null:
		var note_bottom_before: float = home_note.get_global_rect().end.y
		home_note.grab_focus()
		await _frames(6)
		var safe_bottom_home: float = 900.0 - 280.0 - 16.0
		check(home_note.get_global_rect().end.y <= safe_bottom_home + 1.0, "focused home note is lifted above the simulated keyboard (before=%.1f after=%.1f safe=%.1f)" % [note_bottom_before, home_note.get_global_rect().end.y, safe_bottom_home])
		check(main._page.position.y < -0.5 or main._page.get_child(0).size.y < 876.0, "home page pans upward while the keyboard covers its bottom")
		home_note.release_focus()
		await _frames(3)
	main._kb_test_height = -1.0
	await _frames(3)
	check(absf(main._page.position.y) < 0.5, "home page returns to normal position after keyboard closes")

	print("== dropdowns open only on tap-release inside ==")
	var home_options: Array = main.find_children("*", "OptionButton", true, false)
	check(home_options.size() >= 1, "home page has dropdowns")
	var all_dd_guarded := true
	for o in home_options:
		if not o.has_method("is_touch_option_button") or o.get_node_or_null("TapShield") == null:
			all_dd_guarded = false
	check(all_dd_guarded, "all home dropdowns use TouchOptionButton with a tap shield")
	var acc_dd = _find_option_by_meta(main, "acc_huabei")
	check(acc_dd != null and acc_dd.has_method("is_touch_option_button"), "home account dropdown is gesture-gated")
	if acc_dd != null:
		var dd_popup: PopupMenu = acc_dd.get_popup()
		var dd_center: Vector2 = acc_dd.get_global_rect().get_center()
		var dd_count_before: int = acc_dd.popup_open_count
		var dd_down := InputEventScreenTouch.new()
		dd_down.index = 0
		dd_down.position = dd_center
		dd_down.pressed = true
		root.push_input(dd_down)
		await _frames(2)
		check(not dd_popup.visible and acc_dd.popup_open_count == dd_count_before, "touch-down on a dropdown does not open it")
		var dd_out := InputEventScreenTouch.new()
		dd_out.index = 0
		dd_out.position = Vector2(6, 6)
		dd_out.pressed = false
		root.push_input(dd_out)
		await _frames(3)
		check(not dd_popup.visible and acc_dd.popup_open_count == dd_count_before, "releasing outside a dropdown does not open it")
		var dd_tap_down := InputEventScreenTouch.new()
		dd_tap_down.index = 0
		dd_tap_down.position = dd_center
		dd_tap_down.pressed = true
		root.push_input(dd_tap_down)
		await _frames(1)
		check(not dd_popup.visible and acc_dd.popup_open_count == dd_count_before, "dropdown stays closed while finger is still down")
		var dd_tap_up := InputEventScreenTouch.new()
		dd_tap_up.index = 0
		dd_tap_up.position = dd_center
		dd_tap_up.pressed = false
		root.push_input(dd_tap_up)
		await _frames(3)
		check(acc_dd.popup_open_count == dd_count_before + 1 and dd_popup.visible, "tap-release inside a dropdown opens its popup")
		dd_popup.hide()
		await _frames(2)

	print("== expense with huabei ==")
	var amount_edit := _find_line_edit(main, "0.00")
	check(amount_edit != null, "home amount field exists")
	if amount_edit != null:
		_set_text(amount_edit, "1000")
	check(_press(main, "购物", false), "choose top category 购物")
	await _frames(2)
	check(_press(main, "数码家电", false), "choose child 数码家电")
	await _frames()
	eq(main.entry_category_id, "exp_shopping_digital", "child category selected")
	var acc_opt := _find_option_by_meta(main, "acc_huabei")
	check(acc_opt != null, "home account picker lists 花呗")
	if acc_opt != null:
		_select_meta(acc_opt, "acc_huabei")
	eq(main.entry_account_id, "acc_huabei", "payment account switched to 花呗")
	var note_edit := _find_line_edit(main, "备注（选填）")
	if note_edit != null:
		_set_text(note_edit, "耳机")
	await _frames()
	check(_press(main, "保存这笔", true), "save credit purchase")
	await _frames(2)
	eq(db.record_count(), 1, "one credit expense stored")
	var recs: Array = db.list_records({})
	if recs.size() == 1:
		eq(str(recs[0]["account_id"]), "acc_huabei", "record saved on 花呗")
		eq(int(recs[0]["amount_cents"]), 100000, "amount in cents")
		eq(str(recs[0]["category_name"]), "数码家电", "child category saved")
		eq(str(recs[0]["parent_name"]), "购物", "parent resolved")
	var s1: Dictionary = db.financial_summary()
	eq(int(db.get_account("acc_cash")["balance_cents"]), 1000000, "cash unchanged by credit purchase")
	eq(int(db.get_account("acc_huabei")["balance_cents"]), -100000, "huabei owes 1000")
	eq(int(s1["funds"]), 1000000, "funds still 10000")
	eq(int(s1["credit_debt"]), 100000, "credit debt 1000")
	eq(int(s1["net_worth"]), 900000, "net worth 9000 after 1000 personal expense")
	var toast_lbl: Label = null
	for ch in main._toast_root.find_children("*", "Label", true, false):
		toast_lbl = ch
	check(toast_lbl != null and toast_lbl.autowrap_mode == TextServer.AUTOWRAP_OFF, "toast still single-line nowrap")

	print("== expense with cash + lunch child ==")
	var amt2 := _find_line_edit(main, "0.00")
	if amt2 != null:
		_set_text(amt2, "30")
	check(_press(main, "餐饮", false), "choose top 餐饮")
	await _frames(2)
	check(_press(main, "午餐", false), "choose child 午餐")
	await _frames()
	var opt_cash := _find_option_by_meta(main, "acc_cash")
	if opt_cash != null:
		_select_meta(opt_cash, "acc_cash")
	await _frames()
	check(_press(main, "保存这笔", true), "save cash lunch")
	await _frames(2)
	eq(db.record_count(), 2, "two expenses stored")
	eq(int(db.get_account("acc_cash")["balance_cents"]), 997000, "cash down 30")
	eq(int(db.financial_summary()["net_worth"]), 897000, "net worth 8970")

	print("== income ==")
	check(_press(main, "收入", true), "switch to income mode")
	await _frames(2)
	eq(main.entry_mode, "income", "income mode active")
	eq(main.entry_kind, "income", "entry_kind income")
	eq(main.entry_category_id, "inc_salary", "income default category 工资")
	check(_find_option_by_meta(main, "acc_huabei") == null, "income account picker excludes credit accounts")
	var amt3 := _find_line_edit(main, "0.00")
	if amt3 != null:
		_set_text(amt3, "5000")
	await _frames()
	check(_press(main, "保存这笔收入", true), "save income")
	await _frames(2)
	eq(db.record_count(), 3, "three records incl income")
	eq(int(db.get_account("acc_cash")["balance_cents"]), 1497000, "cash up 5000 salary")
	eq(int(db.financial_summary()["net_worth"]), 1397000, "net worth 13970")

	print("== advance company via huabei ==")
	check(_press(main, "垫付/借出", true), "switch to advance mode")
	await _frames(2)
	eq(main.entry_mode, "advance", "advance mode active")
	eq(main.entry_kind, "expense", "advance reuses expense categories")
	check(_find_button(main, "购物", false) != null, "advance screen shows the existing category grid")
	check(_press(main, "购物", false), "choose existing top category for advance")
	await _frames(2)
	check(_press(main, "数码家电", false), "choose existing child category for advance")
	await _frames()
	eq(main.entry_category_id, "exp_shopping_digital", "advance category selected")
	var party_edit := _find_line_edit(main, "例如：公司 / 张三")
	check(party_edit != null, "advance party field exists")
	if party_edit != null:
		_set_text(party_edit, "公司")
	var adv_amt := _find_line_edit(main, "0.00")
	if adv_amt != null:
		_set_text(adv_amt, "2000")
	var adv_src := _find_option_by_meta(main, "acc_huabei")
	check(adv_src != null, "advance source picker lists 花呗")
	if adv_src != null:
		_select_meta(adv_src, "acc_huabei")
	await _frames(2)
	var adv_note := _find_line_edit(main, "备注（选填）")
	if adv_note != null:
		_set_text(adv_note, "办公用品")
	await _frames()
	eq(main.entry_from_account_id, "acc_huabei", "advance uses 花呗 as source")
	check(_press(main, "记一笔垫付 / 借出", true), "save company advance")
	await _frames(2)
	eq(db.list_receivables(true).size(), 1, "one receivable stored")
	var company: Dictionary = db.list_receivables(true)[0]
	var company_id: String = str(company["id"])
	eq(str(company["kind"]), "company", "receivable kind company")
	eq(str(company["party"]), "公司", "party stored")
	eq(int(company["principal_cents"]), 200000, "company advance 2000")
	eq(str(company["category_id"]), "exp_shopping_digital", "advance stored reused category")
	eq(str(company["category_name"]), "数码家电", "advance category name stored")
	eq(str(company["parent_name"]), "购物", "advance category parent stored")
	eq(int(db.get_account("acc_cash")["balance_cents"]), 1497000, "cash unchanged for credit advance")
	eq(int(db.get_account("acc_huabei")["balance_cents"]), -300000, "huabei owes 3000 (1000 personal + 2000 company)")
	var s2: Dictionary = db.financial_summary()
	eq(int(s2["company_pending"]), 200000, "company pending 2000")
	eq(int(s2["net_worth"]), 1397000, "advance keeps net worth unchanged")
	eq(int(db.range_summary(DateUtil.month_bounds(DateUtil.month_of(DateUtil.today_iso()))[0], DateUtil.month_bounds(DateUtil.month_of(DateUtil.today_iso()))[1])["expense"]), 103000, "advance not counted in expense")

	print("== partial credit repayment (transfer) ==")
	check(_press(main, "还款/转账", true), "switch to transfer mode")
	await _frames(2)
	eq(main.entry_mode, "transfer", "transfer mode active")
	eq(main.entry_from_account_id, "acc_cash", "default from 现金")
	eq(main.entry_to_account_id, "acc_huabei", "default to credit 花呗")
	var tr_amt := _find_line_edit(main, "0.00")
	if tr_amt != null:
		_set_text(tr_amt, "1200")
	await _frames()
	check(_press(main, "确认转账 / 还款", true), "save partial credit repayment")
	await _frames(2)
	eq(db.list_transfers().size(), 1, "one transfer stored")
	eq(db.record_count(), 3, "repayment adds no income/expense record")
	eq(int(db.get_account("acc_cash")["balance_cents"]), 1377000, "cash down 1200 after repayment")
	eq(int(db.get_account("acc_huabei")["balance_cents"]), -180000, "huabei still owes 1800 after partial repayment")
	var s3: Dictionary = db.financial_summary()
	eq(int(s3["net_worth"]), 1397000, "repayment keeps net worth")
	eq(int(s3["company_pending"]), 200000, "repaying card does not reduce company pending")
	eq(int(db.range_summary(DateUtil.month_bounds(DateUtil.month_of(DateUtil.today_iso()))[0], DateUtil.month_bounds(DateUtil.month_of(DateUtil.today_iso()))[1])["expense"]), 103000, "repayment not counted as expense")

	print("== assets page & editing company advance ==")
	check(_press(main, "资产", true), "bottom nav assets")
	await _frames(2)
	eq(main.screen, "assets", "assets screen active")
	check(_has_label_containing(main, "实际净资产"), "assets screen shows net worth formula")
	check(_has_label_containing(main, "花呗") and _has_label_containing(main, "微信零钱"), "accounts list shows credit and wallet accounts")
	var company_row := _find_row_button_by_label(main, "公司")
	check(company_row != null, "company receivable row exists")
	if company_row != null:
		company_row.pressed.emit()
	await _frames(2)
	check(main._modal_root.get_child_count() > 0, "receivable editor modal opens")
	check(_has_label_containing(main._modal_root, "编辑应收 / 公司垫付"), "receivable editor keeps a fixed title")
	# Sticky footer: cancel / save / delete must live outside the scrolling body.
	var modal_save_btn := _find_button(main._modal_root, "保存", true)
	var modal_cancel_btn := _find_button(main._modal_root, "取消", true)
	var modal_del_btn := _find_button(main._modal_root, "删除这笔应收", true)
	check(modal_save_btn != null and modal_cancel_btn != null and modal_del_btn != null, "receivable editor has 取消/保存/删除 buttons")
	check(modal_save_btn != null and not _inside_scroll(modal_save_btn), "保存 is pinned in the fixed footer")
	check(modal_cancel_btn != null and not _inside_scroll(modal_cancel_btn), "取消 is pinned in the fixed footer")
	check(modal_del_btn != null and not _inside_scroll(modal_del_btn), "删除这笔应收 is pinned in the fixed footer")
	# Amount and note are real boxed LineEdits again (no 修改金额 / 修改备注 buttons). They use
	# TouchLineEdit: touch-down alone never focuses; release inside a tap focuses + requests the
	# keyboard; dragging away/outside or scrolling from inside does not open the keyboard.
	var amount2 := _find_line_edit(main._modal_root, "0.00")
	var note2 := _find_line_edit(main._modal_root, "例如：办公用品 / 差旅")
	check(amount2 != null and note2 != null, "应收总额 and 备注 are real LineEdit inputs again")
	check(_find_button(main._modal_root, "修改金额", true) == null and _find_button(main._modal_root, "修改备注", true) == null and _find_button(main._modal_root, "添加备注", true) == null, "no extra 修改金额/修改备注 buttons on text fields")
	check(amount2 != null and amount2.has_method("is_touch_line_edit") and amount2.get_node_or_null("TapShield") != null, "应收总额 uses TouchLineEdit with a tap shield")
	check(note2 != null and note2.has_method("is_touch_line_edit") and note2.get_node_or_null("TapShield") != null, "备注 uses TouchLineEdit with a tap shield")
	check(amount2 != null and not amount2.virtual_keyboard_enabled and not amount2.virtual_keyboard_show_on_focus, "keyboard never auto-shows on focus")
	check(amount2 != null and amount2.has_theme_stylebox_override("normal") and amount2.has_theme_stylebox_override("focus"), "应收总额 has an obvious boxed input style")
	check(note2 != null and note2.has_theme_stylebox_override("normal"), "备注 has an obvious boxed input style")
	check(_has_label_containing(main._modal_root, "备注（选填）"), "备注 has a visible field label")
	check(not amount2.has_focus() and not note2.has_focus(), "no text field is focused when the editor opens")
	# Dropdowns inside the scrollable editor: swiping from them scrolls; only tap-release opens them.
	var dd_cat = _find_option_by_meta(main._modal_root, "exp_study")
	var modal_sc_dd: ScrollContainer = null
	for ch in main._modal_root.find_children("*", "ScrollContainer", true, false):
		modal_sc_dd = ch
		break
	check(dd_cat != null and dd_cat.has_method("is_touch_option_button") and dd_cat.get_node_or_null("TapShield") != null, "modal category dropdown uses TouchOptionButton with a tap shield")
	if dd_cat != null and modal_sc_dd != null:
		var dd_modal_before: int = dd_cat.popup_open_count
		var dd_cat_center0: Vector2 = dd_cat.get_global_rect().get_center()
		var dd_scroll_before: int = modal_sc_dd.scroll_vertical
		await _swipe(root, dd_cat_center0, dd_cat_center0 + Vector2(0, -110), 8)
		await _frames(3)
		check(not dd_cat.get_popup().visible and dd_cat.popup_open_count == dd_modal_before, "swiping from a dropdown does not open it")
		check(modal_sc_dd.scroll_vertical > dd_scroll_before, "swiping from a dropdown still scrolls the modal body")
		modal_sc_dd.scroll_vertical = 0
		await _frames(3)
		dd_cat = _find_option_by_meta(main._modal_root, "exp_study")
		var dd_cat_center1: Vector2 = dd_cat.get_global_rect().get_center()
		var dd_cat_down := InputEventScreenTouch.new()
		dd_cat_down.index = 0
		dd_cat_down.position = dd_cat_center1
		dd_cat_down.pressed = true
		root.push_input(dd_cat_down)
		await _frames(1)
		check(not dd_cat.get_popup().visible, "touching a dropdown down keeps its popup closed")
		var dd_cat_up := InputEventScreenTouch.new()
		dd_cat_up.index = 0
		dd_cat_up.position = dd_cat_center1
		dd_cat_up.pressed = false
		root.push_input(dd_cat_up)
		await _frames(3)
		check(dd_cat.popup_open_count == dd_modal_before + 1 and dd_cat.get_popup().visible, "tap-release inside a dropdown opens its popup")
		dd_cat.get_popup().hide()
		await _frames(2)
	# Touch down must NOT focus or request the keyboard.
	var amount_center := amount2.get_global_rect().get_center()
	var touch_down := InputEventScreenTouch.new()
	touch_down.index = 0
	touch_down.position = amount_center
	touch_down.pressed = true
	root.push_input(touch_down)
	await _frames(2)
	check(root.gui_get_focus_owner() != amount2, "touching 应收总额 down does not focus it yet")
	eq(amount2.keyboard_show_count, 0, "touching down does not request the keyboard")
	var touch_up := InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.position = amount_center
	touch_up.pressed = false
	root.push_input(touch_up)
	await _frames(3)
	check(root.gui_get_focus_owner() == amount2, "releasing a tap still inside 应收总额 focuses it")
	eq(amount2.keyboard_show_count, 1, "tap-release inside 应收总额 requests the keyboard once")
	amount2.release_focus()
	await _frames(2)
	eq(amount2.mouse_filter, Control.MOUSE_FILTER_IGNORE, "after focus loss the field is shielded again")
	# Swipe starting on the note field: must scroll the modal body, not focus / request keyboard.
	var modal_scroll: ScrollContainer = null
	for ch in main._modal_root.find_children("*", "ScrollContainer", true, false):
		modal_scroll = ch
		break
	check(modal_scroll != null, "receivable editor scroll body exists")
	if modal_scroll != null:
		modal_scroll.scroll_vertical = 100000
		await _frames(3)
	note2 = _find_line_edit(main._modal_root, "例如：办公用品 / 差旅")
	var note_center0 := note2.get_global_rect().get_center()
	check(modal_scroll != null and modal_scroll.get_global_rect().has_point(note_center0), "备注 is visible after scrolling the modal body")
	var modal_scroll_before: int = modal_scroll.scroll_vertical if modal_scroll != null else 0
	await _swipe(root, note_center0, note_center0 + Vector2(0, 100), 8)
	await _frames(3)
	check(root.gui_get_focus_owner() != note2, "swiping from 备注 does not focus it")
	eq(note2.keyboard_show_count, 0, "swiping from 备注 does not request the keyboard")
	if modal_scroll != null:
		check(modal_scroll.scroll_vertical < modal_scroll_before, "swiping from inside 备注 still scrolls the modal body (before=%d after=%d)" % [modal_scroll_before, modal_scroll.scroll_vertical])
		modal_scroll.scroll_vertical = 100000
		await _frames(3)
	# Press on the note field then release far outside: no focus, no keyboard, and the shield recovers.
	note2 = _find_line_edit(main._modal_root, "例如：办公用品 / 差旅")
	note_center0 = note2.get_global_rect().get_center()
	var away_down := InputEventScreenTouch.new()
	away_down.index = 0
	away_down.position = note_center0
	away_down.pressed = true
	root.push_input(away_down)
	await _frames(1)
	var away_up := InputEventScreenTouch.new()
	away_up.index = 0
	away_up.position = Vector2(6, 6)
	away_up.pressed = false
	root.push_input(away_up)
	await _frames(3)
	check(root.gui_get_focus_owner() != note2, "releasing outside 备注 does not focus it")
	eq(note2.keyboard_show_count, 0, "releasing outside 备注 does not request the keyboard")
	# A clean tap inside the note field focuses it and requests the keyboard once.
	if modal_scroll != null:
		modal_scroll.scroll_vertical = 100000
		await _frames(3)
	note2 = _find_line_edit(main._modal_root, "例如：办公用品 / 差旅")
	note_center0 = note2.get_global_rect().get_center()
	var tap_down := InputEventScreenTouch.new()
	tap_down.index = 0
	tap_down.position = note_center0
	tap_down.pressed = true
	root.push_input(tap_down)
	await _frames(1)
	check(root.gui_get_focus_owner() != note2, "touch-down on 备注 does not focus it yet")
	var tap_up := InputEventScreenTouch.new()
	tap_up.index = 0
	tap_up.position = note_center0
	tap_up.pressed = false
	root.push_input(tap_up)
	await _frames(3)
	check(root.gui_get_focus_owner() == note2, "tap-release inside 备注 focuses it")
	eq(note2.keyboard_show_count, 1, "tap-release inside 备注 requests the keyboard once")
	note2.release_focus()
	await _frames(2)
	check(_has_label_containing(main._modal_root, "用途分类（复用现有支出分类）"), "receivable editor shows purpose category selector")
	eq(str(main._iou_editor.get("category_id", "")), "exp_shopping_digital", "receivable editor preselects the saved category")
	var top_cat_opt := _find_option_by_meta(main._modal_root, "exp_study")
	check(top_cat_opt != null, "receivable editor lists existing expense top categories")
	if top_cat_opt != null:
		_select_meta(top_cat_opt, "exp_study")
		await _frames(3)
	var leaf_cat_opt := _find_option_by_meta(main._modal_root, "exp_study_books")
	check(leaf_cat_opt != null, "receivable editor lists children for selected top category")
	if leaf_cat_opt != null:
		_select_meta(leaf_cat_opt, "exp_study_books")
		await _frames(1)
	eq(str(main._iou_editor.get("category_id", "")), "exp_study_books", "receivable editor category changed to 学习·书籍")
	# Modal was rebuilt by the category pickers; fetch the fresh fields and edit them.
	var party2 := _find_line_edit(main._modal_root, "例如：公司 / 张三")
	amount2 = _find_line_edit(main._modal_root, "0.00")
	note2 = _find_line_edit(main._modal_root, "例如：办公用品 / 差旅")
	check(party2 != null and amount2 != null and note2 != null, "receivable editor fields exist after category change")
	if party2 != null:
		_set_text(party2, "公司（改）")
	if amount2 != null:
		_set_text(amount2, "2200")
	if note2 != null:
		_set_text(note2, "出差住宿")
	await _frames()
	print("== keyboard avoidance: modal note stays above the keyboard ==")
	var modal_scroll2: ScrollContainer = null
	for ch in main._modal_root.find_children("*", "ScrollContainer", true, false):
		modal_scroll2 = ch
		break
	if modal_scroll2 != null:
		modal_scroll2.scroll_vertical = 100000
		await _frames(3)
	note2 = _find_line_edit(main._modal_root, "例如：办公用品 / 差旅")
	var modal_center: CenterContainer = null
	for ch in main._modal_root.get_children():
		if ch is CenterContainer:
			modal_center = ch
			break
	main._kb_test_height = 280.0
	note2.grab_focus()
	await _frames(8)
	var safe_modal_bottom: float = 900.0 - 280.0 - 16.0
	check(note2.get_global_rect().end.y <= safe_modal_bottom + 1.0, "focused modal note is lifted above the simulated keyboard (bottom=%.1f safe=%.1f scroll=%d pan=%.1f)" % [note2.get_global_rect().end.y, safe_modal_bottom, modal_scroll2.scroll_vertical if modal_scroll2 != null else -1, main._kb_pan_offset])
	note2.release_focus()
	await _frames(3)
	main._kb_test_height = -1.0
	await _frames(3)
	if modal_center != null:
		check(absf(modal_center.position.y) < 0.5, "modal returns to its centered position after the keyboard closes")
	check(_press(main._modal_root, "保存", true), "save edited company advance")
	await _frames(3)
	var edited_comp: Dictionary = db.get_receivable(company_id)
	eq(int(edited_comp.get("principal_cents", 0)), 220000, "company advance principal edited to 2200")
	eq(str(edited_comp.get("party", "")), "公司（改）", "company name edited")
	eq(str(edited_comp.get("category_id", "")), "exp_study_books", "company advance category edited")
	eq(str(edited_comp.get("category_name", "")), "书籍", "edited category joined")
	eq(str(edited_comp.get("parent_name", "")), "学习", "edited category parent joined")
	eq(str(edited_comp.get("note", "")), "出差住宿", "edited note saved")
	eq(int(db.get_account("acc_cash")["balance_cents"]), 1377000, "editing principal on credit leaves cash unchanged")
	eq(int(db.get_account("acc_huabei")["balance_cents"]), -200000, "huabei owes 2000 after editing advance on credit")
	eq(int(db.financial_summary()["net_worth"]), 1397000, "net worth invariant after editing advance")
	check(_has_label_containing(main, "公司（改）"), "edited name shown in assets list")
	check(_has_label_containing(main, "学习 · 书籍"), "assets row shows edited purpose category")

	print("== partial reimbursement + edit/delete receipt ==")
	var row2 := _find_row_button_by_label(main, "公司（改）")
	check(row2 != null, "edited company row exists")
	if row2 != null:
		row2.pressed.emit()
	await _frames(2)
	check(_press(main._modal_root, "＋ 收一笔款", true), "open receipt modal")
	await _frames(2)
	var pay_amt := _find_line_edit(main._modal_root, "0.00")
	check(pay_amt != null, "receipt amount field exists")
	var all_btn := _find_button(main._modal_root, "全部", true)
	check(all_btn != null, "receipt modal has 全部 button after amount input")
	if all_btn != null:
		all_btn.pressed.emit()
		await _frames(1)
		check(str(main._payment_editor.get("amount_text", "")) == "2200.00", "全部 fills remaining receivable 2200 in state")
		check(pay_amt != null and pay_amt.text == "2200.00", "全部 fills the amount input text")
	if pay_amt != null:
		_set_text(pay_amt, "800")
	await _frames()
	check(_press(main._modal_root, "保存", true), "save partial receipt 800")
	await _frames(3)
	eq(db.get_receivable(company_id).get("paid_cents", 0), 80000, "receivable paid 800")
	eq(db.get_receivable(company_id).get("outstanding_cents", 0), 140000, "receivable outstanding 1400")
	eq(int(db.get_account("acc_cash")["balance_cents"]), 1457000, "cash +800 reimbursement")
	eq(int(db.financial_summary()["net_worth"]), 1397000, "collection keeps net worth")
	eq(int(db.financial_summary()["company_pending"]), 140000, "company pending reduced to 1400")
	check(_has_label_containing(main._modal_root, "已收 ¥800.00") and _has_label_containing(main._modal_root, "还剩 ¥1,400.00"), "receivable editor shows updated paid/outstanding")
	# edit receipt amount to 900
	check(_press(main._modal_root, "改", true), "press edit receipt")
	await _frames(2)
	var pay_amt2 := _find_line_edit(main._modal_root, "0.00")
	check(pay_amt2 != null, "edit receipt amount field exists")
	var all_btn2 := _find_button(main._modal_root, "全部", true)
	check(all_btn2 != null, "edit receipt modal also has 全部 button")
	if all_btn2 != null:
		all_btn2.pressed.emit()
		await _frames(1)
		check(pay_amt2 != null and pay_amt2.text == "2200.00", "全部 in edit mode fills full outstanding including edited record")
	if pay_amt2 != null:
		_set_text(pay_amt2, "900")
	await _frames()
	check(_press(main._modal_root, "保存", true), "save edited receipt 900")
	await _frames(3)
	eq(db.get_receivable(company_id).get("paid_cents", 0), 90000, "receipt edited to 900")
	eq(db.get_receivable(company_id).get("outstanding_cents", 0), 130000, "outstanding 1300 after edit")
	eq(int(db.get_account("acc_cash")["balance_cents"]), 1467000, "cash reflects edited receipt")
	# delete receipt
	check(_press(main._modal_root, "删", true), "press delete receipt")
	await _frames(2)
	check(_press(main._modal_root, "删除", true), "confirm delete receipt")
	await _frames(3)
	eq(db.get_receivable(company_id).get("paid_cents", -1), 0, "receipt deleted -> paid 0")
	eq(db.get_receivable(company_id).get("outstanding_cents", -1), 220000, "outstanding back to 2200")
	eq(int(db.get_account("acc_cash")["balance_cents"]), 1377000, "cash back after deleting receipt")
	check(_press(main._modal_root, "取消", true), "close receivable editor")
	await _frames(2)

	print("== private borrowing ==")
	check(_press(main, "+ 记录借入", true), "open new payable modal")
	await _frames(2)
	var pb_party := _find_line_edit(main._modal_root, "例如：朋友名字 / 家人")
	var pb_amt := _find_line_edit(main._modal_root, "0.00")
	check(pb_party != null and pb_amt != null, "payable editor fields exist")
	if pb_party != null:
		_set_text(pb_party, "李四")
	if pb_amt != null:
		_set_text(pb_amt, "1000")
	await _frames()
	check(_press(main._modal_root, "保存", true), "save private borrowing 1000")
	await _frames(3)
	eq(db.list_payables(true).size(), 1, "one payable stored")
	var pb_id: String = str(db.list_payables(true)[0]["id"])
	eq(int(db.list_payables(true)[0]["outstanding_cents"]), 100000, "payable outstanding 1000")
	eq(int(db.get_account("acc_cash")["balance_cents"]), 1477000, "borrowed cash increases funds")
	eq(int(db.financial_summary()["net_worth"]), 1397000, "borrowing keeps net worth")
	var pb_row := _find_row_button_by_label(main, "李四")
	check(pb_row != null, "payable row shown")
	if pb_row != null:
		pb_row.pressed.emit()
	await _frames(2)
	check(_press(main._modal_root, "＋ 还一笔款", true), "open repay payable modal")
	await _frames(2)
	var pp_amt := _find_line_edit(main._modal_root, "0.00")
	check(pp_amt != null, "repay amount field exists")
	var all_pp := _find_button(main._modal_root, "全部", true)
	check(all_pp != null, "repay modal also has 全部 button")
	if all_pp != null:
		all_pp.pressed.emit()
		await _frames(1)
		check(pp_amt != null and pp_amt.text == "1000.00", "全部 fills full payable outstanding 1000")
	if pp_amt != null:
		_set_text(pp_amt, "400")
	await _frames()
	check(_press(main._modal_root, "保存", true), "save partial repay 400")
	await _frames(3)
	eq(db.get_payable(pb_id).get("paid_cents", 0), 40000, "payable paid 400")
	eq(db.get_payable(pb_id).get("outstanding_cents", 0), 60000, "payable outstanding 600")
	eq(int(db.get_account("acc_cash")["balance_cents"]), 1437000, "cash down 400 after repay")
	eq(int(db.financial_summary()["net_worth"]), 1397000, "repaying private loan keeps net worth")
	check(_press(main._modal_root, "取消", true), "close payable editor")
	await _frames(2)

	print("== account editor & transfer history ==")
	var cash_row := _find_row_button_by_label(main, "现金")
	check(cash_row != null, "cash account row exists")
	if cash_row != null:
		cash_row.pressed.emit()
	await _frames(2)
	check(main._modal_root.get_child_count() > 0, "account editor opens")
	check(_has_label_containing(main._modal_root, "编辑账户"), "account editor heading shown")
	check(_press(main._modal_root, "取消", true), "close account editor")
	await _frames(2)
	check(_press(main, "查看还款 / 转账记录", false), "open transfer history")
	await _frames(2)
	check(_has_label_containing(main._modal_root, "还款 / 转账记录") and _has_label_containing(main._modal_root, "现金 → 花呗"), "transfer history shows repayment")
	check(_press(main._modal_root, "关闭", true), "close transfer history")
	await _frames(2)

	print("== stats: week / month / year + assets snapshot ==")
	check(_press(main, "统计", true), "bottom nav stats")
	await _frames(2)
	eq(main.screen, "stats", "stats screen active")
	eq(main.stats_period, "month", "stats default month")
	check(_has_label_containing(main, "当前资产与负债") and _has_label_containing(main, "实际净资产"), "stats has asset snapshot")
	check(_has_label_containing(main, "本月资金动态") and _has_label_containing(main, "信用还款"), "stats has flow summary")
	check(_has_label_containing(main, "垫付 / 借出统计（本月）"), "stats has monthly advance / lending statistics")
	check(_has_label_containing(main, "本期垫出合计（本金）") and _has_label_containing(main, "公司垫付（1 笔）"), "advance stats shows payout total and company count")
	check(_has_label_containing(main, "借给他人（0 笔）") and _has_label_containing(main, "其他应收（0 笔）"), "advance stats shows lending and other buckets")
	check(_has_label_containing(main, "本期已收回") and _has_label_containing(main, "当前未收回（实时）") and _has_label_containing(main, "其中公司待报销"), "advance stats shows collected / current outstanding / company pending")
	check(_has_label_containing(main, "¥2,200.00"), "advance stats shows 2200 total")
	check(_has_label_containing(main, "按用途分类（本月垫出）") and _has_label_containing(main, "按对方看（本月垫出）"), "advance stats has category and party breakdowns")
	check(_has_label_containing(main, "学习") and _has_label_containing(main, "书籍 ¥2,200.00"), "advance stats category rollup uses reused category 学习·书籍")
	check(_has_label_containing(main, "公司（改） · 公司垫付") and _has_label_containing(main, "本期 1 笔 · 累计已收 ¥0.00"), "advance stats party row shows company and paid amount")
	check(_press(main, "周统计", true), "switch to week stats")
	await _frames(3)
	eq(main.stats_period, "week", "stats period week")
	check(_has_label_containing(main, "垫付 / 借出统计（本周）") and _has_label_containing(main, "按用途分类（本周垫出）"), "advance stats follows week period")
	var rng_w: Dictionary = main._stats_range()
	eq(str(rng_w["start"]), DateUtil.start_of_week(DateUtil.today_iso()), "week stats range Monday-Sunday")
	check(_has_label_containing(main, "本周支出"), "week card title 本周支出")
	var ws: Dictionary = db.range_summary(str(rng_w["start"]), str(rng_w["end"]))
	eq(int(ws["expense"]), 103000, "week expense = today's credit + cash expenses")
	eq(int(ws["income"]), 500000, "week income = today's salary")
	eq(str(rng_w["compare"]), "上周", "week comparison label")
	main._on_stats_shift(-1)
	await _frames(3)
	eq(main.stats_period, "week", "still week after shift")
	check(str(main._stats_range()["start"]) < str(rng_w["start"]), "previous week shifts back 7 days")
	check(_has_label_containing(main, "本周没有垫付 / 借出记录。"), "advance stats shows empty state for a period without advances")
	check(not _has_label_containing(main, "按用途分类（本周垫出）"), "empty advance week hides category breakdown")
	main._on_stats_period_change("year")
	await _frames(3)
	eq(main.stats_period, "year", "stats period year")
	eq(str(main._stats_range()["compare"]), "上年", "year comparison label")
	check(_has_label_containing(main, "本年支出") and _has_label_containing(main, "本年资金动态"), "year titles shown")
	check(_has_label_containing(main, "垫付 / 借出统计（本年）") and _has_label_containing(main, "按用途分类（本年垫出）"), "advance stats follows year period")
	eq(int(db.range_summary("2026-01-01", "2026-12-31")["expense"]), 103000, "year range expense")
	check(_press(main, "月统计", true), "switch back to month stats")
	await _frames(3)
	eq(main.stats_period, "month", "stats period month")

	print("== bills page with account info ==")
	check(_press(main, "账单", true), "bottom nav bills")
	await _frames(2)
	eq(main.screen, "bills", "bills screen active")
	check(_has_label_containing(main._bills_list_box, "花呗"), "bills list shows payment account 花呗")
	check(_has_label_containing(main._bills_list_box, "购物 · 数码家电"), "bills list shows two-level category path")
	check(_has_label_containing(main._bills_list_box, "工资"), "bills list shows top-level income category 工资")
	check(not _has_label_containing(main._bills_list_box, "<null>"), "bills list never renders <null> for top-level categories")
	check(_has_label_containing(main._bills_list_box, "垫付"), "bills list marks company advances with 垫付 badge")
	check(_has_label_containing(main._bills_list_box, "公司（改） · 学习 · 书籍"), "bills advance row shows party and reused category path")
	check(_has_label_containing(main._bills_list_box, "还欠 ¥2,200.00"), "bills advance row shows outstanding balance")
	var adv_bill_row := _find_row_button_by_label(main._bills_list_box, "公司（改） · 学习 · 书籍")
	check(adv_bill_row != null, "advance bill row exists")
	if adv_bill_row != null:
		adv_bill_row.pressed.emit()
		await _frames(2)
		check(_has_label_containing(main._modal_root, "编辑应收 / 公司垫付"), "tapping advance in bills opens receivable editor")
		check(_press(main._modal_root, "取消", true), "close receivable editor opened from bills")
		await _frames(2)
	check(main._bills_list_box.find_children("*", "Button", true, false).size() >= 3, "bills has record buttons")
	var bills_scroll: ScrollContainer = main.find_children("*", "ScrollContainer", true, false)[0]
	eq(bills_scroll.scroll_deadzone, 6, "bills scroll deadzone 6")
	# synthetic swipe starting on a record row button
	var dummy_ids: Array = []
	var today_iso: String = DateUtil.today_iso()
	for di in range(10):
		var dummy: Dictionary = db.add_record("expense", 100 + di, "exp_daily_goods", "acc_cash", today_iso + "T0%d:00:00" % (di % 9), "滑动测试")
		if dummy["ok"]:
			dummy_ids.append(str(dummy["record"]["id"]))
	main._refresh_bills_list()
	await _frames(3)
	var swipe_btn: Button = null
	for b in main._bills_list_box.find_children("*", "Button", true, false):
		if b is Button and not (b is OptionButton) and (b as Button).text == "":
			var center: Vector2 = (b as Button).get_global_rect().get_center()
			if center.y > 600.0 and center.y < 810.0:
				swipe_btn = b
				break
	check(swipe_btn != null, "visible record row for swipe test")
	if swipe_btn != null:
		var v_before: float = bills_scroll.get_v_scroll()
		var start_pt: Vector2 = swipe_btn.get_global_rect().get_center()
		await _swipe(root, start_pt, start_pt + Vector2(0, -240), 12)
		await _frames(4)
		var v_after: float = bills_scroll.get_v_scroll()
		check(v_after > v_before + 20.0, "touch swipe starting on a record row scrolls bills (before=%.1f after=%.1f)" % [v_before, v_after])
	for did in dummy_ids:
		db.delete_record(str(did))
	main._refresh_bills_list()
	await _frames(3)
	bills_scroll.scroll_vertical = 0
	await _frames()

	# Type filter includes advances / lending
	var kind_filter := _find_option_containing(main, "只看垫付")
	check(kind_filter != null, "bills type filter has 只看垫付 / 借出")
	if kind_filter != null:
		var adv_idx := -1
		for i in range(kind_filter.get_item_count()):
			if kind_filter.get_item_text(i).contains("只看垫付"):
				adv_idx = i
		kind_filter.select(adv_idx)
		kind_filter.item_selected.emit(adv_idx)
		await _frames(3)
		eq(main.bills_kind, "advance", "bills kind filter advance")
		check(_has_label_containing(main._bills_list_box, "垫付") and _has_label_containing(main._bills_list_box, "公司（改） · 学习 · 书籍"), "advance-only filter shows advance row")
		check(not _has_label_containing(main._bills_list_box, "餐饮 · 午餐") and not _has_label_containing(main._bills_list_box, "工资"), "advance-only filter hides income/expense records")
	var kind_filter_all := _find_option_containing(main, "全部类型")
	if kind_filter_all != null:
		kind_filter_all.select(0)
		kind_filter_all.item_selected.emit(0)
		await _frames(2)
		eq(main.bills_kind, "", "bills type filter back to all")

	print("== advance stats category rank jumps to advance bills ==")
	check(_press(main, "统计", true), "go to stats for the advance category jump")
	await _frames(3)
	eq(main.stats_period, "month", "advance jump test uses month stats")
	var adv_rank_btn := _find_row_button_by_label(main, "书籍 ¥2,200.00")
	check(adv_rank_btn != null, "advance stats category rank row exists")
	if adv_rank_btn != null:
		adv_rank_btn.pressed.emit()
		await _frames(3)
		eq(main.screen, "bills", "advance category rank jumps to bills")
		eq(main.bills_kind, "advance", "advance category rank sets bills kind to advance")
		eq(main.bills_category, "exp_study", "advance category rank sets top category filter")
		check(_has_label_containing(main._bills_list_box, "公司（改） · 学习 · 书籍"), "advance category bills list shows the matching advance")
		check(not _has_label_containing(main._bills_list_box, "餐饮 · 午餐") and not _has_label_containing(main._bills_list_box, "工资"), "advance category bills list hides income/expense records")
		main.bills_kind = ""
		main.bills_category = ""
		main.bills_range_start = ""
		main.bills_range_end = ""
		main.bills_range_label = ""
		main._render()
		await _frames(2)

	print("== export / import merge ==")
	var count_before: int = db.record_count()
	main._on_export_path_chosen(true, PackedStringArray([BACKUP_PATH]), 0)
	await _frames(2)
	check(FileAccess.file_exists(BACKUP_PATH), "backup v2 JSON written")
	var extra: Dictionary = db.add_record("expense", 100, "exp_daily_goods", "acc_cash", today_iso + "T10:30:00", "本地新增")
	check(extra["ok"], "add local-only record before merge")
	main._on_import_path_chosen(true, PackedStringArray([BACKUP_PATH]), 0)
	await _frames(2)
	check(not main._pending_import.is_empty(), "import preview pending")
	var merge_btn := _find_button(main._modal_root, "合并导入", false)
	check(merge_btn != null, "merge button visible")
	if merge_btn != null:
		merge_btn.pressed.emit()
		await _frames(3)
		check(_has_label_containing(main._modal_root, "导入完成"), "import result modal shown")
		check(_has_label_containing(main._modal_root, "新增 0 条账目"), "merge adds zero duplicate records")
		eq(db.record_count(), count_before + 1, "merge keeps local-only record")
	main._close_modal()
	await _frames()

	print("== theme & font sanity ==")
	main._on_theme_selected(2)
	await _frames(3)
	check(app.is_dark(), "dark theme applies")
	main._on_theme_selected(1)
	await _frames(3)
	check(not app.is_dark(), "light theme applies")
	main._on_font_selected(3)
	await _frames(3)
	eq(UIKit.get_font_id(), "wengkai", "font switch works")
	main._on_font_selected(0)
	await _frames(3)

	print("== categories page fits narrow screen ==")
	main._on_nav("settings")
	await _frames(2)
	check(_press(main, "管理分类", true), "open categories page")
	await _frames(3)
	eq(main.screen, "categories", "categories screen active")
	for kind_check in ["expense", "income"]:
		if str(main.cat_kind) != kind_check:
			main._on_cat_kind_change(kind_check)
			await _frames(3)
		var cat_page: Control = main._page.get_child(0)
		check(cat_page.size.x <= 396.6, "categories page width stays inside screen (%s: %.1f)" % [kind_check, cat_page.size.x])
		var cat_scroll: ScrollContainer = null
		for ch in main.find_children("*", "ScrollContainer", true, false):
			cat_scroll = ch
			break
		if cat_scroll != null:
			var cat_body: Control = cat_scroll.get_child(0)
			check(cat_body.get_combined_minimum_size().x <= 396.6, "categories list minimum width fits (%s: %.1f)" % [kind_check, cat_body.get_combined_minimum_size().x])
		var bad_card := ""
		for card in main._cat_list_box.get_children():
			if card is Control and (card as Control).get_combined_minimum_size().x > 396.6:
				bad_card = str(card.get_combined_minimum_size().x)
		eq(bad_card, "", "no oversized category card (%s)" % kind_check)
	main._on_cat_kind_change("expense")
	await _frames(2)
	main._on_categories_back()
	await _frames(2)
	eq(main.screen, "settings", "back to settings from categories")

	print("== snapshot & reopen ==")
	var snap: String = app.snapshot_now("test-ui")
	check(snap != "" and FileAccess.file_exists(snap), "snapshot created")
	var count_now: int = db.record_count()
	var nw_now: int = int(db.financial_summary()["net_worth"])
	main.queue_free()
	await _frames(2)
	db.close()
	var db2 = DB.new(DB_PATH)
	check(db2.open(), "reopen UI test db")
	eq(db2.record_count(), count_now, "records persisted")
	eq(int(db2.financial_summary()["net_worth"]), nw_now, "financial state persisted")
	db2.close()
	_cleanup(DB_PATH)
	_cleanup(BACKUP_PATH)
	print("UI_TEST_RESULT passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
