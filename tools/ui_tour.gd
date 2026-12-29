extends Node
## Developer-only visual tour for v2.0.0. Boots the real main scene against a throwaway database,
## seeds a realistic two-level ledger (accounts, credit, IOUs, repayments) and saves screenshots.
## Not shipped in the APK.

const DB = preload("res://scripts/db.gd")
const DateUtil = preload("res://scripts/date_util.gd")
const MainScene = preload("res://scenes/main.tscn")

var main: Control
var app: Node
var db


func _ready() -> void:
	call_deferred("_run")


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	var dir: String = ProjectSettings.globalize_path("res://.cache/screens")
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join(shot_name + ".png"))
	print("SHOT ", shot_name, " ", img.get_size())


func _cleanup(p: String) -> void:
	for suffix in ["", "-wal", "-shm"]:
		var fp: String = p + str(suffix)
		if FileAccess.file_exists(fp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fp))


func _frames(n: int = 2) -> void:
	for i in range(n):
		await get_tree().process_frame


func _add(kind: String, cents: int, cid: String, account: String, day: int, hour: int, minute: int, note: String) -> void:
	var ym: String = DateUtil.month_of(DateUtil.today_iso())
	var occ: String = "%s-%02dT%02d:%02d:00" % [ym, day, hour, minute]
	var res: Dictionary = db.add_record(kind, cents, cid, account, occ, note)
	if not res.get("ok", false):
		push_error("seed record failed: " + str(res.get("error", "")))


func _run() -> void:
	app = get_node("/root/App")
	if app.db != null and app.db.is_open():
		app.db.close()
	var dbpath := "res://.cache/ui_tour.db"
	_cleanup(dbpath)
	db = DB.new(dbpath)
	if not db.open():
		push_error("tour db open failed: " + str(db.last_error))
		get_tree().quit(1)
		return
	app.db = db
	app.startup_error = ""
	app.set_theme_mode("light")

	# opening balances for the sample ledger
	db.update_account("acc_cash", "现金", "cash", "现", "#5FA778", 300000, 0)
	db.update_account("acc_wechat", "微信零钱", "wallet", "微", "#4E9F7A", 180000, 0)
	db.update_account("acc_alipay", "支付宝余额", "wallet", "支", "#5B8FD9", 120000, 0)
	db.update_account("acc_bank", "储蓄卡", "bank", "卡", "#8E7CC3", 500000, 0)
	db.update_account("acc_huabei", "花呗", "huabei", "花", "#E0A458", 0, 1000000)
	db.update_account("acc_credit", "信用卡", "credit", "信", "#D984A8", 0, 2000000)

	var ym: String = DateUtil.month_of(DateUtil.today_iso())
	_add("income", 850000, "inc_salary", "acc_bank", 10, 9, 0, "月薪")
	_add("income", 52000, "inc_invest", "acc_wechat", 15, 15, 0, "基金分红")
	_add("income", 200000, "inc_parttime", "acc_alipay", 22, 19, 0, "周末外包")
	_add("expense", 2850, "exp_food_lunch", "acc_huabei", 28, 12, 20, "午饭 牛肉面")
	_add("expense", 600, "exp_transport_public", "acc_alipay", 28, 8, 15, "地铁")
	_add("expense", 3590, "exp_daily_goods", "acc_wechat", 27, 20, 5, "日用品补货")
	_add("expense", 1800, "exp_fun_movie", "acc_credit", 26, 19, 40, "电影票")
	_add("expense", 12000, "exp_food_dinner", "acc_huabei", 25, 19, 0, "同事聚餐 AA")
	_add("expense", 45000, "exp_housing_utility", "acc_bank", 20, 9, 0, "水电燃气")
	_add("expense", 800, "exp_food_breakfast", "acc_cash", 20, 8, 30, "早餐")
	_add("expense", 26000, "exp_study_books", "acc_wechat", 15, 21, 0, "买书")
	_add("expense", 9900, "exp_telecom_phone", "acc_alipay", 10, 10, 0, "话费")
	_add("expense", 52000, "exp_gift_present", "acc_credit", 8, 18, 0, "朋友生日礼物")
	_add("expense", 1500, "exp_food_lunch", "acc_cash", 5, 12, 10, "工作餐")

	db.add_transfer("acc_cash", "acc_huabei", 120000, ym + "-24T19:00:00", "先还一部分花呗")
	var adv: Dictionary = db.add_receivable("公司", "company", "exp_daily_goods", 200000, "acc_huabei", ym + "-23T11:00:00", "办公用品（待报销）")
	if adv.get("ok", false):
		db.add_receivable_payment(str(adv["receivable"]["id"]), 80000, "acc_cash", ym + "-25T10:00:00", "公司先报销一部分")
	db.add_receivable("张三", "lend", "exp_gift", 50000, "acc_cash", ym + "-21T15:00:00", "朋友临时周转")
	var pb: Dictionary = db.add_payable("李四", 100000, "acc_bank", ym + "-18T10:00:00", "短期周转")
	if pb.get("ok", false):
		db.add_payable_payment(str(pb["payable"]["id"]), 40000, "acc_bank", ym + "-26T10:00:00", "先还一部分")
	app.set_theme_mode("light")

	main = MainScene.instantiate()
	add_child(main)
	await _frames(2)
	await _shot("v2_01_home_expense_empty")

	main.home_amount_text = "28.50"
	main.home_note_text = "午饭 牛肉面"
	main._render()
	await _frames(1)
	await _shot("v2_02_home_expense_filled")

	main._on_home_mode_change("transfer")
	main.entry_from_account_id = "acc_cash"
	main.entry_to_account_id = "acc_huabei"
	main.home_amount_text = "500"
	main.home_note_text = "再还一部分花呗"
	main._render()
	await _frames(1)
	await _shot("v2_03_home_transfer")

	main._on_home_mode_change("advance")
	main.entry_party_text = "公司"
	main.entry_party_kind = "company"
	main.entry_from_account_id = "acc_huabei"
	main.home_amount_text = "2000"
	main.home_note_text = "办公用品"
	main._render()
	await _frames(1)
	await _shot("v2_04_home_advance")

	main._on_nav("assets")
	await _frames(2)
	await _shot("v2_05_assets_top")
	var sc: ScrollContainer = main.find_children("*", "ScrollContainer", true, false)[0]
	sc.scroll_vertical = 520
	await _frames(2)
	await _shot("v2_06_assets_accounts_credit")
	sc.scroll_vertical = 1150
	await _frames(2)
	await _shot("v2_07_assets_receivables")
	sc.scroll_vertical = 1700
	await _frames(2)
	await _shot("v2_08_assets_payables")

	# Receivable editor (with payment history)
	var company_id := ""
	for r in db.list_receivables(true):
		if str(r["kind"]) == "company":
			company_id = str(r["id"])
	main._open_receivable_editor(company_id)
	await _frames(2)
	await _shot("v2_09_receivable_editor")
	var modal_sc: ScrollContainer = null
	for ch in main._modal_root.find_children("*", "ScrollContainer", true, false):
		modal_sc = ch
		break
	if modal_sc != null:
		modal_sc.scroll_vertical = 100000
		await _frames(2)
		await _shot("v2_09b_receivable_editor_bottom")
	main._close_modal()

	# Payment modal
	main._open_payment_editor("receivable", company_id, "")
	await _frames(2)
	await _shot("v2_10_receipt_modal")
	main._close_modal()

	# Account editor
	main._open_account_editor("acc_huabei")
	await _frames(2)
	await _shot("v2_11_account_editor")
	main._close_modal()

	# Transfer history
	main._open_transfers_modal()
	await _frames(2)
	await _shot("v2_12_transfer_history")
	main._close_modal()

	# Stats: month / week / year
	main._on_nav("stats")
	await _frames(2)
	await _shot("v2_13_stats_month_top")
	sc = main.find_children("*", "ScrollContainer", true, false)[0]
	sc.scroll_vertical = 600
	await _frames(2)
	await _shot("v2_23_stats_advance")
	sc.scroll_vertical = 760
	await _frames(2)
	await _shot("v2_14_stats_month_charts")
	main._on_stats_period_change("week")
	await _frames(2)
	await _shot("v2_15_stats_week")
	main._on_stats_period_change("year")
	await _frames(2)
	await _shot("v2_16_stats_year")

	# Bills and settings
	main._on_stats_period_change("month")
	await _frames(2)
	main._on_nav("bills")
	await _frames(2)
	await _shot("v2_17_bills")
	main.bills_keyword = "垫付"
	main._render()
	await _frames(2)
	await _shot("v2_22_bills_advance_filtered")
	main.bills_keyword = ""
	main._on_nav("settings")
	await _frames(2)
	await _shot("v2_18_settings")
	main._on_settings_categories_pressed()
	await _frames(2)
	await _shot("v2_20_categories_expense")
	main._on_cat_kind_change("income")
	await _frames(2)
	await _shot("v2_21_categories_income")
	main._on_categories_back()
	await _frames(2)

	# Dark theme assets snapshot
	main._on_theme_selected(2)
	await _frames(3)
	main._on_nav("assets")
	await _frames(2)
	await _shot("v2_19_assets_dark")

	db.close()
	_cleanup(dbpath)
	await _frames(1)
	get_tree().quit(0)
