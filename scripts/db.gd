class_name BookkeepingDB
extends RefCounted
## SQLite data layer for XiaoZhangBen (schema v3, clean ledger model).
## Accounts (funds + credit), income/expense records, transfers/repayments,
## receivables (company advances / lending) and payables (private borrowings).
## Every balance and outstanding amount is derived from the ledger rows + opening balances.

const DateUtils = preload("res://scripts/date_util.gd")
const MoneyUtils = preload("res://scripts/money.gd")

const SCHEMA_VERSION := 4
const BACKUP_FORMAT := "xiaozhangben-backup"
const BACKUP_VERSION := 2
const KIND_EXPENSE := "expense"
const KIND_INCOME := "income"
const ACCOUNT_ASSET := "asset"
const ACCOUNT_CREDIT := "credit"
const MAX_NOTE_LEN := 200
const MAX_NAME_LEN := 14
const RECEIVABLE_KINDS := ["company", "lend", "other"]
const ASSET_SUBTYPES := ["cash", "wallet", "bank", "other"]
const CREDIT_SUBTYPES := ["huabei", "credit", "other"]

const DEFAULT_CATEGORIES := [
	{"id": "exp_food", "name": "餐饮", "kind": "expense", "glyph": "餐", "color": "#E8835C", "sort_order": 10},
	{"id": "exp_transport", "name": "交通", "kind": "expense", "glyph": "行", "color": "#5B8FD9", "sort_order": 20},
	{"id": "exp_daily", "name": "日用", "kind": "expense", "glyph": "用", "color": "#5FA778", "sort_order": 30},
	{"id": "exp_shopping", "name": "购物", "kind": "expense", "glyph": "购", "color": "#D984A8", "sort_order": 40},
	{"id": "exp_housing", "name": "居住", "kind": "expense", "glyph": "居", "color": "#8E7CC3", "sort_order": 50},
	{"id": "exp_telecom", "name": "通讯", "kind": "expense", "glyph": "讯", "color": "#4FAFC4", "sort_order": 60},
	{"id": "exp_medical", "name": "医疗", "kind": "expense", "glyph": "医", "color": "#D9534F", "sort_order": 70},
	{"id": "exp_fun", "name": "娱乐", "kind": "expense", "glyph": "娱", "color": "#E0A458", "sort_order": 80},
	{"id": "exp_study", "name": "学习", "kind": "expense", "glyph": "学", "color": "#46A89B", "sort_order": 90},
	{"id": "exp_gift", "name": "人情", "kind": "expense", "glyph": "礼", "color": "#D77C93", "sort_order": 100},
	{"id": "exp_other", "name": "其他", "kind": "expense", "glyph": "杂", "color": "#9B958A", "sort_order": 110},
	{"id": "inc_salary", "name": "工资", "kind": "income", "glyph": "薪", "color": "#4E9F7A", "sort_order": 10},
	{"id": "inc_bonus", "name": "奖金", "kind": "income", "glyph": "奖", "color": "#D9A24E", "sort_order": 20},
	{"id": "inc_parttime", "name": "兼职", "kind": "income", "glyph": "兼", "color": "#4FAF9F", "sort_order": 30},
	{"id": "inc_reimburse", "name": "报销", "kind": "income", "glyph": "报", "color": "#5B8FD9", "sort_order": 40},
	{"id": "inc_redpacket", "name": "红包", "kind": "income", "glyph": "红", "color": "#D96C8E", "sort_order": 50},
	{"id": "inc_invest", "name": "理财", "kind": "income", "glyph": "财", "color": "#8E7CC3", "sort_order": 60},
	{"id": "inc_other", "name": "其他", "kind": "income", "glyph": "杂", "color": "#9B958A", "sort_order": 70},
]

const DEFAULT_CHILD_CATEGORIES := [
	{"id": "exp_food_breakfast", "parent_id": "exp_food", "name": "早餐", "glyph": "早", "color": "#E8835C", "sort_order": 10},
	{"id": "exp_food_lunch", "parent_id": "exp_food", "name": "午餐", "glyph": "午", "color": "#E8835C", "sort_order": 20},
	{"id": "exp_food_dinner", "parent_id": "exp_food", "name": "晚餐", "glyph": "晚", "color": "#E8835C", "sort_order": 30},
	{"id": "exp_food_latenight", "parent_id": "exp_food", "name": "夜宵", "glyph": "夜", "color": "#E8835C", "sort_order": 40},
	{"id": "exp_food_snack", "parent_id": "exp_food", "name": "零食饮料", "glyph": "零", "color": "#E8835C", "sort_order": 50},
	{"id": "exp_food_grocery", "parent_id": "exp_food", "name": "买菜做饭", "glyph": "菜", "color": "#E8835C", "sort_order": 60},
	{"id": "exp_food_other", "parent_id": "exp_food", "name": "其他", "glyph": "杂", "color": "#E8835C", "sort_order": 70},
	{"id": "exp_transport_public", "parent_id": "exp_transport", "name": "公交地铁", "glyph": "公", "color": "#5B8FD9", "sort_order": 10},
	{"id": "exp_transport_taxi", "parent_id": "exp_transport", "name": "打车", "glyph": "打", "color": "#5B8FD9", "sort_order": 20},
	{"id": "exp_transport_fuel", "parent_id": "exp_transport", "name": "加油充电", "glyph": "油", "color": "#5B8FD9", "sort_order": 30},
	{"id": "exp_transport_parking", "parent_id": "exp_transport", "name": "停车", "glyph": "停", "color": "#5B8FD9", "sort_order": 40},
	{"id": "exp_transport_travel", "parent_id": "exp_transport", "name": "火车飞机", "glyph": "飞", "color": "#5B8FD9", "sort_order": 50},
	{"id": "exp_transport_other", "parent_id": "exp_transport", "name": "其他", "glyph": "杂", "color": "#5B8FD9", "sort_order": 60},
	{"id": "exp_daily_goods", "parent_id": "exp_daily", "name": "日用百货", "glyph": "百", "color": "#5FA778", "sort_order": 10},
	{"id": "exp_daily_clean", "parent_id": "exp_daily", "name": "清洁用品", "glyph": "洁", "color": "#5FA778", "sort_order": 20},
	{"id": "exp_daily_other", "parent_id": "exp_daily", "name": "其他", "glyph": "杂", "color": "#5FA778", "sort_order": 30},
	{"id": "exp_shopping_clothes", "parent_id": "exp_shopping", "name": "衣服鞋帽", "glyph": "衣", "color": "#D984A8", "sort_order": 10},
	{"id": "exp_shopping_digital", "parent_id": "exp_shopping", "name": "数码家电", "glyph": "数", "color": "#D984A8", "sort_order": 20},
	{"id": "exp_shopping_beauty", "parent_id": "exp_shopping", "name": "美妆护肤", "glyph": "妆", "color": "#D984A8", "sort_order": 30},
	{"id": "exp_shopping_other", "parent_id": "exp_shopping", "name": "其他", "glyph": "杂", "color": "#D984A8", "sort_order": 40},
	{"id": "exp_housing_rent", "parent_id": "exp_housing", "name": "房租房贷", "glyph": "房", "color": "#8E7CC3", "sort_order": 10},
	{"id": "exp_housing_utility", "parent_id": "exp_housing", "name": "水电燃气", "glyph": "水", "color": "#8E7CC3", "sort_order": 20},
	{"id": "exp_housing_repair", "parent_id": "exp_housing", "name": "物业维修", "glyph": "物", "color": "#8E7CC3", "sort_order": 30},
	{"id": "exp_housing_other", "parent_id": "exp_housing", "name": "其他", "glyph": "杂", "color": "#8E7CC3", "sort_order": 40},
	{"id": "exp_telecom_phone", "parent_id": "exp_telecom", "name": "话费", "glyph": "话", "color": "#4FAFC4", "sort_order": 10},
	{"id": "exp_telecom_internet", "parent_id": "exp_telecom", "name": "宽带", "glyph": "网", "color": "#4FAFC4", "sort_order": 20},
	{"id": "exp_telecom_other", "parent_id": "exp_telecom", "name": "其他", "glyph": "杂", "color": "#4FAFC4", "sort_order": 30},
	{"id": "exp_medical_medicine", "parent_id": "exp_medical", "name": "挂号买药", "glyph": "药", "color": "#D9534F", "sort_order": 10},
	{"id": "exp_medical_checkup", "parent_id": "exp_medical", "name": "体检", "glyph": "检", "color": "#D9534F", "sort_order": 20},
	{"id": "exp_medical_other", "parent_id": "exp_medical", "name": "其他", "glyph": "杂", "color": "#D9534F", "sort_order": 30},
	{"id": "exp_fun_movie", "parent_id": "exp_fun", "name": "电影演出", "glyph": "影", "color": "#E0A458", "sort_order": 10},
	{"id": "exp_fun_game", "parent_id": "exp_fun", "name": "游戏", "glyph": "游", "color": "#E0A458", "sort_order": 20},
	{"id": "exp_fun_sport", "parent_id": "exp_fun", "name": "运动健身", "glyph": "动", "color": "#E0A458", "sort_order": 30},
	{"id": "exp_fun_travel", "parent_id": "exp_fun", "name": "旅游", "glyph": "旅", "color": "#E0A458", "sort_order": 40},
	{"id": "exp_fun_other", "parent_id": "exp_fun", "name": "其他", "glyph": "杂", "color": "#E0A458", "sort_order": 50},
	{"id": "exp_study_books", "parent_id": "exp_study", "name": "书籍", "glyph": "书", "color": "#46A89B", "sort_order": 10},
	{"id": "exp_study_course", "parent_id": "exp_study", "name": "课程", "glyph": "课", "color": "#46A89B", "sort_order": 20},
	{"id": "exp_study_stationery", "parent_id": "exp_study", "name": "文具", "glyph": "文", "color": "#46A89B", "sort_order": 30},
	{"id": "exp_study_other", "parent_id": "exp_study", "name": "其他", "glyph": "杂", "color": "#46A89B", "sort_order": 40},
	{"id": "exp_gift_present", "parent_id": "exp_gift", "name": "礼物", "glyph": "礼", "color": "#D77C93", "sort_order": 10},
	{"id": "exp_gift_redpacket", "parent_id": "exp_gift", "name": "红包", "glyph": "包", "color": "#D77C93", "sort_order": 20},
	{"id": "exp_gift_treat", "parent_id": "exp_gift", "name": "请客", "glyph": "请", "color": "#D77C93", "sort_order": 30},
	{"id": "exp_gift_other", "parent_id": "exp_gift", "name": "其他", "glyph": "杂", "color": "#D77C93", "sort_order": 40},
]

const DEFAULT_ACCOUNTS := [
	{"id": "acc_cash", "name": "现金", "kind": "asset", "subtype": "cash", "glyph": "现", "color": "#5FA778", "sort_order": 10},
	{"id": "acc_wechat", "name": "微信零钱", "kind": "asset", "subtype": "wallet", "glyph": "微", "color": "#4E9F7A", "sort_order": 20},
	{"id": "acc_alipay", "name": "支付宝余额", "kind": "asset", "subtype": "wallet", "glyph": "支", "color": "#5B8FD9", "sort_order": 30},
	{"id": "acc_bank", "name": "储蓄卡", "kind": "asset", "subtype": "bank", "glyph": "卡", "color": "#8E7CC3", "sort_order": 40},
	{"id": "acc_huabei", "name": "花呗", "kind": "credit", "subtype": "huabei", "glyph": "花", "color": "#E0A458", "sort_order": 50},
	{"id": "acc_credit", "name": "信用卡", "kind": "credit", "subtype": "credit", "glyph": "信", "color": "#D984A8", "sort_order": 60},
]

var _db: SQLite
var db_path: String = ""
var last_error: String = ""


func _init(path: String = "") -> void:
	db_path = path


func _abs_path(path: String) -> String:
	if path.begins_with("user://") or path.begins_with("res://"):
		return ProjectSettings.globalize_path(path)
	return path


func open(path: String = "") -> bool:
	if path != "":
		db_path = path
	if db_path == "":
		db_path = "user://bookkeeping.db"
	var abs_path := _abs_path(db_path)
	var parent := abs_path.get_base_dir()
	if parent != "" and not DirAccess.dir_exists_absolute(parent):
		DirAccess.make_dir_recursive_absolute(parent)
	_db = SQLite.new()
	_db.path = abs_path
	if not _db.open_db():
		last_error = "无法打开数据库：%s" % str(_db.error_message)
		return false
	if not _exec("PRAGMA foreign_keys = ON;"):
		return false
	if not _exec("PRAGMA journal_mode = WAL;"):
		return false
	if not _exec("PRAGMA synchronous = NORMAL;"):
		return false
	return _migrate()


func close() -> void:
	if _db != null:
		_db.close_db()
		_db = null


func is_open() -> bool:
	return _db != null


func _exec(sql: String, params: Array = []) -> bool:
	if _db == null:
		last_error = "数据库尚未打开"
		return false
	var ok: bool
	if params.is_empty():
		ok = _db.query(sql)
	else:
		ok = _db.query_with_bindings(sql, params)
	if not ok:
		last_error = "数据库操作失败：%s" % str(_db.error_message)
	return ok


func _rows() -> Array:
	if _db == null:
		return []
	return _db.query_result


func _new_id(prefix: String) -> String:
	return prefix + Crypto.new().generate_random_bytes(12).hex_encode()


func _migrate() -> bool:
	var ver := 0
	if _exec("PRAGMA user_version;"):
		var rows := _rows()
		if rows.size() > 0:
			ver = int(rows[0]["user_version"])
	if ver == SCHEMA_VERSION:
		return true
	if ver == 3:
		# v3 -> v4: advances/lending reuse the existing category tree for their purpose.
		if not _exec("BEGIN IMMEDIATE;"):
			return false
		if not _exec("ALTER TABLE receivables ADD COLUMN category_id TEXT NOT NULL DEFAULT ''"):
			_exec("ROLLBACK;")
			return false
		if not _exec("PRAGMA user_version = %d;" % SCHEMA_VERSION):
			_exec("ROLLBACK;")
			return false
		return _exec("COMMIT;")
	if ver != 0:
		last_error = "数据库版本（%d）与本版本（schema v%d）不兼容。本版本使用全新账务结构，请使用新的数据库文件（bookkeeping_v3.db）或清除旧测试数据。" % [ver, SCHEMA_VERSION]
		return false
	if not _exec("BEGIN IMMEDIATE;"):
		return false
	var statements := [
		"""CREATE TABLE IF NOT EXISTS categories (
			id TEXT PRIMARY KEY,
			name TEXT NOT NULL,
			kind TEXT NOT NULL CHECK (kind IN ('expense', 'income')),
			glyph TEXT NOT NULL DEFAULT '杂',
			color TEXT NOT NULL DEFAULT '#9B958A',
			sort_order INTEGER NOT NULL DEFAULT 0,
			is_archived INTEGER NOT NULL DEFAULT 0,
			is_builtin INTEGER NOT NULL DEFAULT 0,
			created_at TEXT NOT NULL,
			parent_id TEXT NOT NULL DEFAULT ''
		)""",
		"""CREATE TABLE IF NOT EXISTS accounts (
			id TEXT PRIMARY KEY,
			name TEXT NOT NULL,
			kind TEXT NOT NULL CHECK (kind IN ('asset', 'credit')),
			subtype TEXT NOT NULL DEFAULT 'other',
			glyph TEXT NOT NULL DEFAULT '账',
			color TEXT NOT NULL DEFAULT '#9B958A',
			opening_balance_cents INTEGER NOT NULL DEFAULT 0,
			credit_limit_cents INTEGER NOT NULL DEFAULT 0,
			sort_order INTEGER NOT NULL DEFAULT 0,
			is_archived INTEGER NOT NULL DEFAULT 0,
			created_at TEXT NOT NULL
		)""",
		"""CREATE TABLE IF NOT EXISTS records (
			id TEXT PRIMARY KEY,
			kind TEXT NOT NULL CHECK (kind IN ('expense', 'income')),
			amount_cents INTEGER NOT NULL CHECK (amount_cents > 0),
			category_id TEXT NOT NULL REFERENCES categories(id) ON DELETE RESTRICT,
			account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
			occurred_at TEXT NOT NULL,
			note TEXT NOT NULL DEFAULT '',
			created_at TEXT NOT NULL,
			updated_at TEXT NOT NULL
		)""",
		"""CREATE TABLE IF NOT EXISTS transfers (
			id TEXT PRIMARY KEY,
			from_account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
			to_account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
			amount_cents INTEGER NOT NULL CHECK (amount_cents > 0),
			occurred_at TEXT NOT NULL,
			note TEXT NOT NULL DEFAULT '',
			created_at TEXT NOT NULL
		)""",
		"""CREATE TABLE IF NOT EXISTS receivables (
			id TEXT PRIMARY KEY,
			party TEXT NOT NULL,
			kind TEXT NOT NULL CHECK (kind IN ('company', 'lend', 'other')),
			category_id TEXT NOT NULL DEFAULT '',
			principal_cents INTEGER NOT NULL CHECK (principal_cents > 0),
			source_account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
			occurred_at TEXT NOT NULL,
			note TEXT NOT NULL DEFAULT '',
			created_at TEXT NOT NULL,
			updated_at TEXT NOT NULL
		)""",
		"""CREATE TABLE IF NOT EXISTS receivable_payments (
			id TEXT PRIMARY KEY,
			receivable_id TEXT NOT NULL REFERENCES receivables(id) ON DELETE RESTRICT,
			amount_cents INTEGER NOT NULL CHECK (amount_cents > 0),
			account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
			occurred_at TEXT NOT NULL,
			note TEXT NOT NULL DEFAULT '',
			created_at TEXT NOT NULL
		)""",
		"""CREATE TABLE IF NOT EXISTS payables (
			id TEXT PRIMARY KEY,
			party TEXT NOT NULL,
			principal_cents INTEGER NOT NULL CHECK (principal_cents > 0),
			account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
			occurred_at TEXT NOT NULL,
			note TEXT NOT NULL DEFAULT '',
			created_at TEXT NOT NULL,
			updated_at TEXT NOT NULL
		)""",
		"""CREATE TABLE IF NOT EXISTS payable_payments (
			id TEXT PRIMARY KEY,
			payable_id TEXT NOT NULL REFERENCES payables(id) ON DELETE RESTRICT,
			amount_cents INTEGER NOT NULL CHECK (amount_cents > 0),
			account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
			occurred_at TEXT NOT NULL,
			note TEXT NOT NULL DEFAULT '',
			created_at TEXT NOT NULL
		)""",
		"CREATE INDEX IF NOT EXISTS idx_records_occurred_at ON records(occurred_at)",
		"CREATE INDEX IF NOT EXISTS idx_records_category_id ON records(category_id)",
		"CREATE INDEX IF NOT EXISTS idx_records_account_id ON records(account_id)",
		"CREATE INDEX IF NOT EXISTS idx_records_kind ON records(kind)",
		"CREATE INDEX IF NOT EXISTS idx_categories_parent ON categories(parent_id)",
		"CREATE INDEX IF NOT EXISTS idx_accounts_kind ON accounts(kind)",
		"CREATE INDEX IF NOT EXISTS idx_transfers_occurred_at ON transfers(occurred_at)",
		"CREATE INDEX IF NOT EXISTS idx_receivables_kind ON receivables(kind)",
		"CREATE INDEX IF NOT EXISTS idx_recv_pay_receivable ON receivable_payments(receivable_id)",
		"CREATE INDEX IF NOT EXISTS idx_recv_pay_occurred ON receivable_payments(occurred_at)",
		"CREATE INDEX IF NOT EXISTS idx_pay_pay_payable ON payable_payments(payable_id)",
		"CREATE INDEX IF NOT EXISTS idx_pay_pay_occurred ON payable_payments(occurred_at)",
		"""CREATE TABLE IF NOT EXISTS settings (
			key TEXT PRIMARY KEY,
			value TEXT NOT NULL
		)""",
	]
	for sql in statements:
		if not _exec(sql):
			_exec("ROLLBACK;")
			return false
	var created_at := DateUtils.now_iso()
	for c in DEFAULT_CATEGORIES:
		if not _exec("INSERT INTO categories (id, name, kind, glyph, color, sort_order, is_archived, is_builtin, created_at, parent_id) VALUES (?, ?, ?, ?, ?, ?, 0, 1, ?, '')", [c["id"], c["name"], c["kind"], c["glyph"], c["color"], c["sort_order"], created_at]):
			_exec("ROLLBACK;")
			return false
	for c in DEFAULT_CHILD_CATEGORIES:
		if not _exec("INSERT INTO categories (id, name, kind, glyph, color, sort_order, is_archived, is_builtin, created_at, parent_id) VALUES (?, ?, 'expense', ?, ?, ?, 0, 1, ?, ?)", [c["id"], c["name"], c["glyph"], c["color"], c["sort_order"], created_at, c["parent_id"]]):
			_exec("ROLLBACK;")
			return false
	for a in DEFAULT_ACCOUNTS:
		if not _exec("INSERT INTO accounts (id, name, kind, subtype, glyph, color, opening_balance_cents, credit_limit_cents, sort_order, is_archived, created_at) VALUES (?, ?, ?, ?, ?, ?, 0, 0, ?, 0, ?)", [a["id"], a["name"], a["kind"], a["subtype"], a["glyph"], a["color"], a["sort_order"], created_at]):
			_exec("ROLLBACK;")
			return false
	if not _exec("PRAGMA user_version = %d;" % SCHEMA_VERSION):
		_exec("ROLLBACK;")
		return false
	return _exec("COMMIT;")


# ===========================================================================
# Categories (two levels)
# ===========================================================================

const _CATEGORY_COLS := "id, name, kind, glyph, color, sort_order, is_archived, is_builtin, parent_id"


func _row_to_category(row: Dictionary) -> Dictionary:
	return {
		"id": str(row["id"]),
		"name": str(row["name"]),
		"kind": str(row["kind"]),
		"glyph": str(row["glyph"]),
		"color": str(row["color"]),
		"sort_order": int(row["sort_order"]),
		"is_archived": int(row["is_archived"]),
		"is_builtin": int(row["is_builtin"]),
		"parent_id": str(row.get("parent_id", "")),
	}


## Flat list in display order: every top-level category followed by its children.
func list_categories(kind: String = "", include_archived: bool = true) -> Array:
	var sql := "SELECT " + _CATEGORY_COLS + " FROM categories"
	var where: Array[String] = []
	var params: Array = []
	if kind != "":
		where.append("kind = ?")
		params.append(kind)
	if not include_archived:
		where.append("is_archived = 0")
	if where.size() > 0:
		sql += " WHERE " + " AND ".join(where)
	sql += " ORDER BY kind ASC, sort_order ASC, rowid ASC"
	if not _exec(sql, params):
		return []
	var all: Array = []
	for row in _rows():
		all.append(_row_to_category(row))
	var children_by_parent := {}
	for c in all:
		var pid: String = str(c["parent_id"])
		if pid != "":
			if not children_by_parent.has(pid):
				children_by_parent[pid] = []
			children_by_parent[pid].append(c)
	var out: Array = []
	for c in all:
		if str(c["parent_id"]) != "":
			continue
		out.append(c)
		var pid2: String = str(c["id"])
		if children_by_parent.has(pid2):
			for ch in children_by_parent[pid2]:
				out.append(ch)
	return out


func list_top_categories(kind: String = "", include_archived: bool = true) -> Array:
	var sql := "SELECT " + _CATEGORY_COLS + " FROM categories WHERE parent_id = ''"
	var params: Array = []
	if kind != "":
		sql += " AND kind = ?"
		params.append(kind)
	if not include_archived:
		sql += " AND is_archived = 0"
	sql += " ORDER BY kind ASC, sort_order ASC, rowid ASC"
	if not _exec(sql, params):
		return []
	var out: Array = []
	for row in _rows():
		out.append(_row_to_category(row))
	return out


func list_child_categories(parent_id: String, include_archived: bool = true) -> Array:
	var sql := "SELECT " + _CATEGORY_COLS + " FROM categories WHERE parent_id = ?"
	var params: Array = [parent_id]
	if not include_archived:
		sql += " AND is_archived = 0"
	sql += " ORDER BY sort_order ASC, rowid ASC"
	if not _exec(sql, params):
		return []
	var out: Array = []
	for row in _rows():
		out.append(_row_to_category(row))
	return out


func category_tree(kind: String, include_archived: bool = true) -> Array:
	var out: Array = []
	for top in list_top_categories(kind, include_archived):
		out.append({"top": top, "children": list_child_categories(str(top["id"]), include_archived)})
	return out


func has_children(category_id: String) -> bool:
	if not _exec("SELECT 1 AS x FROM categories WHERE parent_id = ? LIMIT 1", [category_id]):
		return false
	return _rows().size() > 0


func child_count(category_id: String) -> int:
	if not _exec("SELECT COUNT(*) AS c FROM categories WHERE parent_id = ?", [category_id]):
		return 0
	var rows := _rows()
	return int(rows[0]["c"]) if rows.size() > 0 else 0


func top_category_id(category_id: String) -> String:
	var cat := get_category(category_id)
	if cat.is_empty():
		return category_id
	var pid: String = str(cat["parent_id"])
	return pid if pid != "" else category_id


func get_category(id: String) -> Dictionary:
	if not _exec("SELECT " + _CATEGORY_COLS + " FROM categories WHERE id = ?", [id]):
		return {}
	var rows := _rows()
	return _row_to_category(rows[0]) if rows.size() > 0 else {}


func _category_name_taken(kind: String, name: String, parent_id: String, exclude_id: String = "") -> bool:
	var sql := "SELECT id FROM categories WHERE kind = ? AND name = ? AND parent_id = ? AND is_archived = 0"
	var params: Array = [kind, name, parent_id]
	if exclude_id != "":
		sql += " AND id != ?"
		params.append(exclude_id)
	if not _exec(sql, params):
		return false
	return _rows().size() > 0


func _validate_category_fields(kind: String, name: String, glyph: String) -> String:
	if kind != KIND_EXPENSE and kind != KIND_INCOME:
		return "收支类型不正确"
	var n := name.strip_edges()
	if n == "":
		return "请输入分类名称"
	if n.length() > MAX_NAME_LEN:
		return "分类名称不能超过 %d 个字" % MAX_NAME_LEN
	if glyph.strip_edges() == "":
		return "请输入分类图标字"
	if glyph.strip_edges().length() > 2:
		return "图标最多 2 个字"
	return ""


func add_category(kind: String, name: String, glyph: String, color: String, parent_id: String = "") -> Dictionary:
	var err := _validate_category_fields(kind, name, glyph)
	if err != "":
		return {"ok": false, "error": err}
	if parent_id != "":
		var parent := get_category(parent_id)
		if parent.is_empty():
			return {"ok": false, "error": "所属大类不存在"}
		if str(parent["kind"]) != kind:
			return {"ok": false, "error": "所属大类与收支类型不匹配"}
		if str(parent["parent_id"]) != "":
			return {"ok": false, "error": "分类最多只能有两层"}
	var n := name.strip_edges()
	if _category_name_taken(kind, n, parent_id):
		if parent_id == "":
			return {"ok": false, "error": "已存在同名大类「%s」" % n}
		return {"ok": false, "error": "这个大类下已有同名小类「%s」" % n}
	var order := 10
	if _exec("SELECT COALESCE(MAX(sort_order), 0) AS m FROM categories WHERE kind = ? AND parent_id = ?", [kind, parent_id]):
		var rows := _rows()
		if rows.size() > 0:
			order = int(rows[0]["m"]) + 10
	var id := _new_id("cat_")
	if not _exec("INSERT INTO categories (id, name, kind, glyph, color, sort_order, is_archived, is_builtin, created_at, parent_id) VALUES (?, ?, ?, ?, ?, ?, 0, 0, ?, ?)", [id, n, kind, glyph.strip_edges(), color, order, DateUtils.now_iso(), parent_id]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "category": get_category(id)}


func update_category(id: String, name: String, glyph: String, color: String) -> Dictionary:
	var cat := get_category(id)
	if cat.is_empty():
		return {"ok": false, "error": "分类不存在"}
	var err := _validate_category_fields(str(cat["kind"]), name, glyph)
	if err != "":
		return {"ok": false, "error": err}
	var n := name.strip_edges()
	if _category_name_taken(str(cat["kind"]), n, str(cat["parent_id"]), id):
		if str(cat["parent_id"]) == "":
			return {"ok": false, "error": "已存在同名大类「%s」" % n}
		return {"ok": false, "error": "这个大类下已有同名小类「%s」" % n}
	if not _exec("UPDATE categories SET name = ?, glyph = ?, color = ? WHERE id = ?", [n, glyph.strip_edges(), color, id]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "category": get_category(id)}


func set_category_archived(id: String, archived: bool) -> Dictionary:
	var cat := get_category(id)
	if cat.is_empty():
		return {"ok": false, "error": "分类不存在"}
	if archived and int(cat["is_archived"]) == 0 and str(cat["parent_id"]) == "":
		var active_others := 0
		for c in list_top_categories(str(cat["kind"]), false):
			if str(c["id"]) != id:
				active_others += 1
		if active_others == 0:
			return {"ok": false, "error": "每种收支至少保留一个可用大类"}
	if not _exec("UPDATE categories SET is_archived = ? WHERE id = ?", [1 if archived else 0, id]):
		return {"ok": false, "error": last_error}
	return {"ok": true}


func reorder_category(id: String, delta: int) -> Dictionary:
	var cat := get_category(id)
	if cat.is_empty():
		return {"ok": false, "error": "分类不存在"}
	var list: Array
	if str(cat["parent_id"]) == "":
		list = list_top_categories(str(cat["kind"]), true)
	else:
		list = list_child_categories(str(cat["parent_id"]), true)
	var idx := -1
	for i in range(list.size()):
		if str(list[i]["id"]) == id:
			idx = i
			break
	var target_idx := idx + delta
	if idx < 0 or target_idx < 0 or target_idx >= list.size():
		return {"ok": true, "moved": false}
	if not _exec("BEGIN IMMEDIATE;"):
		return {"ok": false, "error": last_error}
	var ids: Array = []
	for c in list:
		ids.append(str(c["id"]))
	var tmp = ids[idx]
	ids[idx] = ids[target_idx]
	ids[target_idx] = tmp
	var order := 10
	for cid in ids:
		if not _exec("UPDATE categories SET sort_order = ? WHERE id = ?", [order, cid]):
			_exec("ROLLBACK;")
			return {"ok": false, "error": last_error}
		order += 10
	if not _exec("COMMIT;"):
		return {"ok": false, "error": last_error}
	return {"ok": true, "moved": true}


func category_delete_blocker(id: String) -> String:
	var cat := get_category(id)
	if cat.is_empty():
		return "分类不存在"
	var kids := list_child_categories(id, true)
	if kids.size() > 0:
		return "「%s」下面还有 %d 个小类，请先删除那些小类。" % [str(cat["name"]), kids.size()]
	var used := 0
	if _exec("SELECT COUNT(*) AS c FROM records WHERE category_id = ?", [id]):
		var rows := _rows()
		if rows.size() > 0:
			used = int(rows[0]["c"])
	if used > 0:
		return "还有 %d 笔账目在使用「%s」，不能删除。可以改为停用，或先修改/删除那些账目。" % [used, str(cat["name"])]
	return ""


func delete_category(id: String) -> Dictionary:
	var blocker := category_delete_blocker(id)
	if blocker != "":
		return {"ok": false, "error": blocker}
	if not _exec("DELETE FROM categories WHERE id = ?", [id]):
		return {"ok": false, "error": last_error}
	return {"ok": true}


# ===========================================================================
# Accounts (asset wallets/cash/bank + credit accounts)
# ===========================================================================

const _ACCOUNT_COLS := "id, name, kind, subtype, glyph, color, opening_balance_cents, credit_limit_cents, sort_order, is_archived, created_at"


func _row_to_account(row: Dictionary) -> Dictionary:
	return {
		"id": str(row["id"]),
		"name": str(row["name"]),
		"kind": str(row["kind"]),
		"subtype": str(row["subtype"]),
		"glyph": str(row["glyph"]),
		"color": str(row["color"]),
		"opening_balance_cents": int(row["opening_balance_cents"]),
		"credit_limit_cents": int(row["credit_limit_cents"]),
		"sort_order": int(row["sort_order"]),
		"is_archived": int(row["is_archived"]),
	}


func _account_balances() -> Dictionary:
	var bal := {}
	if not _exec("SELECT id, opening_balance_cents FROM accounts"):
		return bal
	for row in _rows():
		bal[str(row["id"])] = int(row["opening_balance_cents"])
	var effects := [
		["SELECT account_id AS aid, SUM(amount_cents) AS total FROM records WHERE kind = 'income' GROUP BY account_id", 1],
		["SELECT account_id AS aid, SUM(amount_cents) AS total FROM records WHERE kind = 'expense' GROUP BY account_id", -1],
		["SELECT from_account_id AS aid, SUM(amount_cents) AS total FROM transfers GROUP BY from_account_id", -1],
		["SELECT to_account_id AS aid, SUM(amount_cents) AS total FROM transfers GROUP BY to_account_id", 1],
		["SELECT source_account_id AS aid, SUM(principal_cents) AS total FROM receivables GROUP BY source_account_id", -1],
		["SELECT account_id AS aid, SUM(amount_cents) AS total FROM receivable_payments GROUP BY account_id", 1],
		["SELECT account_id AS aid, SUM(principal_cents) AS total FROM payables GROUP BY account_id", 1],
		["SELECT account_id AS aid, SUM(amount_cents) AS total FROM payable_payments GROUP BY account_id", -1],
	]
	for e in effects:
		if _exec(str(e[0])):
			for row in _rows():
				var aid := str(row["aid"])
				if bal.has(aid):
					bal[aid] = int(bal[aid]) + int(e[1]) * int(row["total"])
	return bal


func list_accounts(include_archived: bool = true) -> Array:
	var sql := "SELECT " + _ACCOUNT_COLS + " FROM accounts"
	if not include_archived:
		sql += " WHERE is_archived = 0"
	sql += " ORDER BY kind ASC, sort_order ASC, rowid ASC"
	if not _exec(sql):
		return []
	var raw_rows: Array = _rows().duplicate(true)
	var balances := _account_balances()
	var out: Array = []
	for row in raw_rows:
		var a := _row_to_account(row)
		a["balance_cents"] = int(balances.get(str(a["id"]), a["opening_balance_cents"]))
		out.append(a)
	return out


func get_account(id: String) -> Dictionary:
	if not _exec("SELECT " + _ACCOUNT_COLS + " FROM accounts WHERE id = ?", [id]):
		return {}
	var rows: Array = _rows().duplicate(true)
	if rows.size() == 0:
		return {}
	var a := _row_to_account(rows[0])
	a["balance_cents"] = int(_account_balances().get(id, a["opening_balance_cents"]))
	return a


func _validate_account_fields(kind: String, subtype: String, name: String, glyph: String, credit_limit_cents: int) -> String:
	if kind != ACCOUNT_ASSET and kind != ACCOUNT_CREDIT:
		return "账户类型不正确"
	if kind == ACCOUNT_ASSET and not (subtype in ASSET_SUBTYPES):
		return "资金账户分类不正确"
	if kind == ACCOUNT_CREDIT and not (subtype in CREDIT_SUBTYPES):
		return "信用账户分类不正确"
	if name.strip_edges() == "":
		return "请输入账户名称"
	if name.strip_edges().length() > MAX_NAME_LEN:
		return "账户名称不能超过 %d 个字" % MAX_NAME_LEN
	if glyph.strip_edges() == "":
		return "请输入账户图标字"
	if glyph.strip_edges().length() > 2:
		return "图标最多 2 个字"
	if credit_limit_cents < 0:
		return "信用额度不能为负数"
	return ""


func _account_name_taken(name: String, exclude_id: String = "") -> bool:
	var sql := "SELECT id FROM accounts WHERE name = ? AND is_archived = 0"
	var params: Array = [name]
	if exclude_id != "":
		sql += " AND id != ?"
		params.append(exclude_id)
	if not _exec(sql, params):
		return false
	return _rows().size() > 0


## opening_balance_cents is signed: positive for money you have (asset), negative for money you owe (credit).
func add_account(name: String, kind: String, subtype: String, glyph: String, color: String, opening_balance_cents: int, credit_limit_cents: int = 0) -> Dictionary:
	var err := _validate_account_fields(kind, subtype, name, glyph, credit_limit_cents)
	if err != "":
		return {"ok": false, "error": err}
	var n := name.strip_edges()
	if _account_name_taken(n):
		return {"ok": false, "error": "已有同名账户「%s」" % n}
	var order := 10
	if _exec("SELECT COALESCE(MAX(sort_order), 0) AS m FROM accounts WHERE kind = ?", [kind]):
		var rows := _rows()
		if rows.size() > 0:
			order = int(rows[0]["m"]) + 10
	var id := _new_id("acc_")
	var stored_opening := opening_balance_cents
	if kind == ACCOUNT_ASSET and stored_opening < 0:
		return {"ok": false, "error": "资金账户的期初余额不能为负数"}
	if kind == ACCOUNT_CREDIT and stored_opening > 0:
		return {"ok": false, "error": "信用账户的期初欠款请输入正数金额"}
	if kind == ACCOUNT_ASSET:
		credit_limit_cents = 0
	if not _exec("INSERT INTO accounts (id, name, kind, subtype, glyph, color, opening_balance_cents, credit_limit_cents, sort_order, is_archived, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?)", [id, n, kind, subtype, glyph.strip_edges(), color, stored_opening, credit_limit_cents, order, DateUtils.now_iso()]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "account": get_account(id)}


func update_account(id: String, name: String, subtype: String, glyph: String, color: String, opening_balance_cents: int, credit_limit_cents: int = 0) -> Dictionary:
	var old := get_account(id)
	if old.is_empty():
		return {"ok": false, "error": "账户不存在"}
	var kind: String = str(old["kind"])
	var err := _validate_account_fields(kind, subtype, name, glyph, credit_limit_cents)
	if err != "":
		return {"ok": false, "error": err}
	var n := name.strip_edges()
	if _account_name_taken(n, id):
		return {"ok": false, "error": "已有同名账户「%s」" % n}
	if kind == ACCOUNT_ASSET and opening_balance_cents < 0:
		return {"ok": false, "error": "资金账户的期初余额不能为负数"}
	if kind == ACCOUNT_CREDIT and opening_balance_cents > 0:
		return {"ok": false, "error": "信用账户的期初欠款请输入正数金额"}
	if kind == ACCOUNT_ASSET:
		credit_limit_cents = 0
	if not _exec("UPDATE accounts SET name = ?, subtype = ?, glyph = ?, color = ?, opening_balance_cents = ?, credit_limit_cents = ? WHERE id = ?", [n, subtype, glyph.strip_edges(), color, opening_balance_cents, credit_limit_cents, id]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "account": get_account(id)}


func set_account_archived(id: String, archived: bool) -> Dictionary:
	var a := get_account(id)
	if a.is_empty():
		return {"ok": false, "error": "账户不存在"}
	if archived and int(a["is_archived"]) == 0 and str(a["kind"]) == ACCOUNT_ASSET:
		var others := 0
		for x in list_accounts(false):
			if str(x["kind"]) == ACCOUNT_ASSET and str(x["id"]) != id:
				others += 1
		if others == 0:
			return {"ok": false, "error": "至少保留一个可用资金账户"}
	if not _exec("UPDATE accounts SET is_archived = ? WHERE id = ?", [1 if archived else 0, id]):
		return {"ok": false, "error": last_error}
	return {"ok": true}


func account_reference_count(id: String) -> int:
	var total := 0
	var queries := [
		"SELECT COUNT(*) AS c FROM records WHERE account_id = ?",
		"SELECT COUNT(*) AS c FROM transfers WHERE from_account_id = ? OR to_account_id = ?",
		"SELECT COUNT(*) AS c FROM receivables WHERE source_account_id = ?",
		"SELECT COUNT(*) AS c FROM receivable_payments WHERE account_id = ?",
		"SELECT COUNT(*) AS c FROM payables WHERE account_id = ?",
		"SELECT COUNT(*) AS c FROM payable_payments WHERE account_id = ?",
	]
	for q in queries:
		var params: Array = [id, id] if str(q).contains("OR") else [id]
		if _exec(str(q), params):
			var rows := _rows()
			if rows.size() > 0:
				total += int(rows[0]["c"])
	return total


func account_delete_blocker(id: String) -> String:
	var a := get_account(id)
	if a.is_empty():
		return "账户不存在"
	var n := account_reference_count(id)
	if n > 0:
		return "还有 %d 条流水在使用「%s」，不能删除。可以改为停用（余额仍会保留在总览里）。" % [n, str(a["name"])]
	return ""


func delete_account(id: String) -> Dictionary:
	var blocker := account_delete_blocker(id)
	if blocker != "":
		return {"ok": false, "error": blocker}
	if not _exec("DELETE FROM accounts WHERE id = ?", [id]):
		return {"ok": false, "error": last_error}
	return {"ok": true}


# ===========================================================================
# Income / expense records
# ===========================================================================

func _validate_record_fields(kind: String, amount_cents: int, category_id: String, account_id: String, occurred_at: String, note: String, old_rec: Dictionary = {}) -> String:
	if kind != KIND_EXPENSE and kind != KIND_INCOME:
		return "收支类型不正确"
	if amount_cents <= 0:
		return "金额必须大于 0"
	if amount_cents > 99999999999:
		return "金额过大"
	if not DateUtils.is_valid_iso(occurred_at):
		return "日期时间格式不正确"
	if note.length() > MAX_NOTE_LEN:
		return "备注不能超过 %d 个字" % MAX_NOTE_LEN
	var cat := get_category(category_id)
	if cat.is_empty():
		return "所选分类不存在"
	if str(cat["kind"]) != kind:
		return "所选分类与收支类型不匹配"
	if int(cat["is_archived"]) != 0 and str(old_rec.get("category_id", "")) != category_id:
		return "所选分类已停用"
	var acc := get_account(account_id)
	if acc.is_empty():
		return "所选账户不存在"
	if str(acc["kind"]) == ACCOUNT_CREDIT and kind == KIND_INCOME:
		return "收入请选择资金账户（现金 / 微信 / 支付宝 / 银行卡）"
	if int(acc["is_archived"]) != 0 and str(old_rec.get("account_id", "")) != account_id:
		return "所选账户已停用"
	return ""


func _row_to_record(row: Dictionary) -> Dictionary:
	var raw_parent_name: Variant = row.get("parent_name", null)
	var raw_parent_glyph: Variant = row.get("parent_glyph", null)
	var raw_parent_color: Variant = row.get("parent_color", null)
	return {
		"id": str(row["id"]),
		"kind": str(row["kind"]),
		"amount_cents": int(row["amount_cents"]),
		"category_id": str(row["category_id"]),
		"account_id": str(row["account_id"]),
		"occurred_at": str(row["occurred_at"]),
		"note": str(row["note"]),
		"created_at": str(row["created_at"]),
		"updated_at": str(row["updated_at"]),
		"category_name": str(row.get("category_name", "")),
		"category_glyph": str(row.get("category_glyph", "?")),
		"category_color": str(row.get("category_color", "#9B958A")),
		"category_parent_id": str(row.get("category_parent_id", "")),
		# A top-level category has no parent row, so the LEFT JOIN yields SQL NULL here.
		# Never stringify SQL NULL (str(null) == "<null>"); normalize it to an empty string.
		"parent_name": "" if raw_parent_name == null else str(raw_parent_name),
		"parent_glyph": "" if raw_parent_glyph == null else str(raw_parent_glyph),
		"parent_color": "" if raw_parent_color == null else str(raw_parent_color),
		"account_name": str(row.get("account_name", "")),
		"account_kind": str(row.get("account_kind", "")),
		"account_glyph": str(row.get("account_glyph", "")),
		"account_color": str(row.get("account_color", "")),
	}


const _RECORD_SELECT := "SELECT r.id, r.kind, r.amount_cents, r.category_id, r.account_id, r.occurred_at, r.note, r.created_at, r.updated_at, c.name AS category_name, c.glyph AS category_glyph, c.color AS category_color, c.parent_id AS category_parent_id, p.name AS parent_name, p.glyph AS parent_glyph, p.color AS parent_color, a.name AS account_name, a.kind AS account_kind, a.glyph AS account_glyph, a.color AS account_color FROM records r LEFT JOIN categories c ON c.id = r.category_id LEFT JOIN categories p ON p.id = c.parent_id AND c.parent_id != '' LEFT JOIN accounts a ON a.id = r.account_id"


func get_record(id: String) -> Dictionary:
	if not _exec(_RECORD_SELECT + " WHERE r.id = ?", [id]):
		return {}
	var rows := _rows()
	return _row_to_record(rows[0]) if rows.size() > 0 else {}


func add_record(kind: String, amount_cents: int, category_id: String, account_id: String, occurred_at: String, note: String = "") -> Dictionary:
	var clean_note := note.strip_edges()
	var err := _validate_record_fields(kind, amount_cents, category_id, account_id, occurred_at, clean_note)
	if err != "":
		return {"ok": false, "error": err}
	var id := _new_id("rec_")
	var now := DateUtils.now_iso()
	if not _exec("INSERT INTO records (id, kind, amount_cents, category_id, account_id, occurred_at, note, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", [id, kind, amount_cents, category_id, account_id, occurred_at, clean_note, now, now]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "record": get_record(id)}


func update_record(id: String, kind: String, amount_cents: int, category_id: String, account_id: String, occurred_at: String, note: String = "") -> Dictionary:
	var old := get_record(id)
	if old.is_empty():
		return {"ok": false, "error": "账目不存在"}
	var clean_note := note.strip_edges()
	var err := _validate_record_fields(kind, amount_cents, category_id, account_id, occurred_at, clean_note, old)
	if err != "":
		return {"ok": false, "error": err}
	if not _exec("UPDATE records SET kind = ?, amount_cents = ?, category_id = ?, account_id = ?, occurred_at = ?, note = ?, updated_at = ? WHERE id = ?", [kind, amount_cents, category_id, account_id, occurred_at, clean_note, DateUtils.now_iso(), id]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "record": get_record(id)}


func delete_record(id: String) -> bool:
	return _exec("DELETE FROM records WHERE id = ?", [id])


func list_records(filter: Dictionary = {}) -> Array:
	var sql := _RECORD_SELECT
	var where: Array[String] = []
	var params: Array = []
	if filter.has("month"):
		where.append("substr(r.occurred_at, 1, 7) = ?")
		params.append(str(filter["month"]))
	if filter.has("start_date"):
		where.append("substr(r.occurred_at, 1, 10) >= ?")
		params.append(str(filter["start_date"]))
	if filter.has("end_date"):
		where.append("substr(r.occurred_at, 1, 10) <= ?")
		params.append(str(filter["end_date"]))
	if filter.has("kind") and str(filter["kind"]) != "":
		where.append("r.kind = ?")
		params.append(str(filter["kind"]))
	if filter.has("account_id") and str(filter["account_id"]) != "":
		where.append("r.account_id = ?")
		params.append(str(filter["account_id"]))
	if filter.has("category_id") and str(filter["category_id"]) != "":
		var fcid := str(filter["category_id"])
		var fcat := get_category(fcid)
		if not fcat.is_empty() and str(fcat["parent_id"]) == "":
			where.append("(r.category_id = ? OR c.parent_id = ?)")
			params.append(fcid)
			params.append(fcid)
		else:
			where.append("r.category_id = ?")
			params.append(fcid)
	if where.size() > 0:
		sql += " WHERE " + " AND ".join(where)
	sql += " ORDER BY r.occurred_at DESC, r.created_at DESC, r.rowid DESC"
	if not _exec(sql, params):
		return []
	var out: Array = []
	var keyword := str(filter.get("keyword", "")).strip_edges().to_lower()
	for row in _rows():
		var rec := _row_to_record(row)
		if keyword != "":
			var amount_plain := MoneyUtils.format_number(int(rec["amount_cents"])).to_lower().replace(",", "")
			var hit: bool = keyword in str(rec["note"]).to_lower() or keyword in str(rec["category_name"]).to_lower() or keyword in str(rec["parent_name"]).to_lower() or keyword in str(rec["account_name"]).to_lower() or keyword in amount_plain
			if not hit:
				continue
		out.append(rec)
	return out


func record_count() -> int:
	if not _exec("SELECT COUNT(*) AS c FROM records"):
		return 0
	var rows := _rows()
	return int(rows[0]["c"]) if rows.size() > 0 else 0


# ===========================================================================
# Transfers / repayments (never income or expense)
# ===========================================================================

func _validate_transfer(from_id: String, to_id: String, amount_cents: int, occurred_at: String, note: String) -> String:
	if amount_cents <= 0:
		return "金额必须大于 0"
	if amount_cents > 99999999999:
		return "金额过大"
	if not DateUtils.is_valid_iso(occurred_at):
		return "日期时间格式不正确"
	if note.length() > MAX_NOTE_LEN:
		return "备注不能超过 %d 个字" % MAX_NOTE_LEN
	if from_id == to_id:
		return "转出账户和转入账户不能相同"
	var a := get_account(from_id)
	var b := get_account(to_id)
	if a.is_empty() or b.is_empty():
		return "账户不存在"
	if int(a["is_archived"]) != 0 or int(b["is_archived"]) != 0:
		return "所选账户已停用"
	return ""


func add_transfer(from_id: String, to_id: String, amount_cents: int, occurred_at: String, note: String = "") -> Dictionary:
	var clean_note := note.strip_edges()
	var err := _validate_transfer(from_id, to_id, amount_cents, occurred_at, clean_note)
	if err != "":
		return {"ok": false, "error": err}
	var id := _new_id("trf_")
	if not _exec("INSERT INTO transfers (id, from_account_id, to_account_id, amount_cents, occurred_at, note, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)", [id, from_id, to_id, amount_cents, occurred_at, clean_note, DateUtils.now_iso()]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "transfer": get_transfer(id)}


const _TRANSFER_SELECT := "SELECT t.id, t.from_account_id, t.to_account_id, t.amount_cents, t.occurred_at, t.note, t.created_at, fa.name AS from_name, fa.kind AS from_kind, ta.name AS to_name, ta.kind AS to_kind FROM transfers t LEFT JOIN accounts fa ON fa.id = t.from_account_id LEFT JOIN accounts ta ON ta.id = t.to_account_id"


func _row_to_transfer(row: Dictionary) -> Dictionary:
	return {
		"id": str(row["id"]),
		"from_account_id": str(row["from_account_id"]),
		"to_account_id": str(row["to_account_id"]),
		"amount_cents": int(row["amount_cents"]),
		"occurred_at": str(row["occurred_at"]),
		"note": str(row["note"]),
		"created_at": str(row["created_at"]),
		"from_name": str(row.get("from_name", "")),
		"from_kind": str(row.get("from_kind", "")),
		"to_name": str(row.get("to_name", "")),
		"to_kind": str(row.get("to_kind", "")),
	}


func get_transfer(id: String) -> Dictionary:
	if not _exec(_TRANSFER_SELECT + " WHERE t.id = ?", [id]):
		return {}
	var rows := _rows()
	return _row_to_transfer(rows[0]) if rows.size() > 0 else {}


func list_transfers(start_date: String = "", end_date: String = "") -> Array:
	var sql := _TRANSFER_SELECT
	var where: Array[String] = []
	var params: Array = []
	if start_date != "":
		where.append("substr(t.occurred_at, 1, 10) >= ?")
		params.append(start_date)
	if end_date != "":
		where.append("substr(t.occurred_at, 1, 10) <= ?")
		params.append(end_date)
	if where.size() > 0:
		sql += " WHERE " + " AND ".join(where)
	sql += " ORDER BY t.occurred_at DESC, t.created_at DESC, t.rowid DESC"
	if not _exec(sql, params):
		return []
	var out: Array = []
	for row in _rows():
		out.append(_row_to_transfer(row))
	return out


func delete_transfer(id: String) -> bool:
	return _exec("DELETE FROM transfers WHERE id = ?", [id])


# ===========================================================================
# Receivables (company advances / money lent out)
# ===========================================================================

func _sum_by(table: String, group_col: String, sum_col: String) -> Dictionary:
	var out := {}
	if _exec("SELECT %s AS k, SUM(%s) AS total FROM %s GROUP BY %s" % [group_col, sum_col, table, group_col]):
		for row in _rows():
			out[str(row["k"])] = int(row["total"])
	return out


func _validate_party(party: String, label: String = "对方") -> String:
	if party.strip_edges() == "":
		return "请输入%s名称（如公司、朋友名字）" % label
	if party.strip_edges().length() > 30:
		return "%s名称不能超过 30 个字" % label
	return ""


func _validate_iou_common(party: String, principal_cents: int, occurred_at: String, note: String, account_id: String) -> String:
	var e := _validate_party(party)
	if e != "":
		return e
	if principal_cents <= 0:
		return "金额必须大于 0"
	if principal_cents > 99999999999:
		return "金额过大"
	if not DateUtils.is_valid_iso(occurred_at):
		return "日期时间格式不正确"
	if note.length() > MAX_NOTE_LEN:
		return "备注不能超过 %d 个字" % MAX_NOTE_LEN
	if get_account(account_id).is_empty():
		return "所选账户不存在"
	return ""


func _row_to_receivable(row: Dictionary, paid_map: Dictionary) -> Dictionary:
	var pid := str(row["id"])
	var paid := int(paid_map.get(pid, 0))
	var principal := int(row["principal_cents"])
	return {
		"id": pid,
		"party": str(row["party"]),
		"kind": str(row["kind"]),
		"category_id": str(row.get("category_id", "")),
		"category_name": str(row.get("category_name", "")),
		"category_glyph": str(row.get("category_glyph", "")),
		"category_color": str(row.get("category_color", "")),
		"category_parent_id": str(row.get("category_parent_id", "")),
		"parent_name": str(row.get("parent_name", "")),
		"principal_cents": principal,
		"source_account_id": str(row["source_account_id"]),
		"occurred_at": str(row["occurred_at"]),
		"note": str(row["note"]),
		"created_at": str(row["created_at"]),
		"updated_at": str(row["updated_at"]),
		"paid_cents": paid,
		"outstanding_cents": principal - paid,
		"source_account_name": str(row.get("source_account_name", "")),
		"source_account_kind": str(row.get("source_account_kind", "")),
	}


const _RECEIVABLE_SELECT := "SELECT r.id, r.party, r.kind, r.category_id, r.principal_cents, r.source_account_id, r.occurred_at, r.note, r.created_at, r.updated_at, a.name AS source_account_name, a.kind AS source_account_kind, COALESCE(c.name, '') AS category_name, COALESCE(c.glyph, '') AS category_glyph, COALESCE(c.color, '') AS category_color, COALESCE(c.parent_id, '') AS category_parent_id, COALESCE(p.name, '') AS parent_name FROM receivables r LEFT JOIN accounts a ON a.id = r.source_account_id LEFT JOIN categories c ON c.id = r.category_id LEFT JOIN categories p ON p.id = c.parent_id AND c.parent_id != ''"


func list_receivables(include_settled: bool = true) -> Array:
	var paid_map := _sum_by("receivable_payments", "receivable_id", "amount_cents")
	if not _exec(_RECEIVABLE_SELECT + " ORDER BY r.occurred_at DESC, r.created_at DESC, r.rowid DESC"):
		return []
	var out: Array = []
	for row in _rows():
		var item := _row_to_receivable(row, paid_map)
		if include_settled or int(item["outstanding_cents"]) > 0:
			out.append(item)
	return out


func _row_to_payment(row: Dictionary) -> Dictionary:
	return {
		"id": str(row["id"]),
		"parent_id": str(row["receivable_id"]) if row.has("receivable_id") else str(row["payable_id"]),
		"amount_cents": int(row["amount_cents"]),
		"account_id": str(row["account_id"]),
		"occurred_at": str(row["occurred_at"]),
		"note": str(row["note"]),
		"created_at": str(row["created_at"]),
		"account_name": str(row.get("account_name", "")),
		"account_kind": str(row.get("account_kind", "")),
	}


func get_receivable(id: String) -> Dictionary:
	var paid_map := _sum_by("receivable_payments", "receivable_id", "amount_cents")
	if not _exec(_RECEIVABLE_SELECT + " WHERE r.id = ?", [id]):
		return {}
	var rows := _rows()
	if rows.size() == 0:
		return {}
	var rec := _row_to_receivable(rows[0], paid_map)
	var payments: Array = []
	if _exec("SELECT p.id, p.receivable_id, p.amount_cents, p.account_id, p.occurred_at, p.note, p.created_at, a.name AS account_name, a.kind AS account_kind FROM receivable_payments p LEFT JOIN accounts a ON a.id = p.account_id WHERE p.receivable_id = ? ORDER BY p.occurred_at DESC, p.created_at DESC, p.rowid DESC", [id]):
		for row in _rows():
			payments.append(_row_to_payment(row))
	rec["payments"] = payments
	return rec


func receivable_paid_sum(id: String) -> int:
	if not _exec("SELECT COALESCE(SUM(amount_cents), 0) AS s FROM receivable_payments WHERE receivable_id = ?", [id]):
		return 0
	var rows := _rows()
	return int(rows[0]["s"]) if rows.size() > 0 else 0


func _validate_receivable_category(category_id: String, allow_archived: bool = false) -> String:
	if category_id == "":
		return "请选择用途分类"
	var cat := get_category(category_id)
	if cat.is_empty():
		return "所选用途分类不存在"
	if str(cat["kind"]) != KIND_EXPENSE:
		return "垫付/借出请选择支出分类"
	if not allow_archived and int(cat["is_archived"]) != 0:
		return "所选分类已停用"
	return ""


func add_receivable(party: String, kind: String, category_id: String, principal_cents: int, source_account_id: String, occurred_at: String, note: String = "") -> Dictionary:
	if not (kind in RECEIVABLE_KINDS):
		return {"ok": false, "error": "往来类型不正确"}
	var cat_err := _validate_receivable_category(category_id)
	if cat_err != "":
		return {"ok": false, "error": cat_err}
	var clean_note := note.strip_edges()
	var err := _validate_iou_common(party, principal_cents, occurred_at, clean_note, source_account_id)
	if err != "":
		return {"ok": false, "error": err}
	var acc := get_account(source_account_id)
	if int(acc["is_archived"]) != 0:
		return {"ok": false, "error": "付款来源账户已停用"}
	var id := _new_id("recv_")
	var now := DateUtils.now_iso()
	if not _exec("INSERT INTO receivables (id, party, kind, category_id, principal_cents, source_account_id, occurred_at, note, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)", [id, party.strip_edges(), kind, category_id, principal_cents, source_account_id, occurred_at, clean_note, now, now]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "receivable": get_receivable(id)}


func update_receivable(id: String, party: String, kind: String, category_id: String, principal_cents: int, source_account_id: String, occurred_at: String, note: String = "") -> Dictionary:
	var old := get_receivable(id)
	if old.is_empty():
		return {"ok": false, "error": "这笔应收不存在"}
	if not (kind in RECEIVABLE_KINDS):
		return {"ok": false, "error": "往来类型不正确"}
	var cat_err := _validate_receivable_category(category_id, category_id == str(old.get("category_id", "")))
	if cat_err != "":
		return {"ok": false, "error": cat_err}
	var clean_note := note.strip_edges()
	var err := _validate_iou_common(party, principal_cents, occurred_at, clean_note, source_account_id)
	if err != "":
		return {"ok": false, "error": err}
	var paid := int(old["paid_cents"])
	if principal_cents < paid:
		return {"ok": false, "error": "总额不能低于已收金额 %s" % MoneyUtils.format(paid)}
	if source_account_id != str(old["source_account_id"]) and int(get_account(source_account_id)["is_archived"]) != 0:
		return {"ok": false, "error": "付款来源账户已停用"}
	if not _exec("UPDATE receivables SET party = ?, kind = ?, category_id = ?, principal_cents = ?, source_account_id = ?, occurred_at = ?, note = ?, updated_at = ? WHERE id = ?", [party.strip_edges(), kind, category_id, principal_cents, source_account_id, occurred_at, clean_note, DateUtils.now_iso(), id]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "receivable": get_receivable(id)}


func delete_receivable(id: String) -> Dictionary:
	var old := get_receivable(id)
	if old.is_empty():
		return {"ok": false, "error": "这笔应收不存在"}
	var n := int(old["paid_cents"])
	if old["payments"].size() > 0:
		return {"ok": false, "error": "这笔应收已有 %d 笔收回记录，请先删除/修改那些收回记录，再删除它。" % old["payments"].size()}
	if not _exec("DELETE FROM receivables WHERE id = ?", [id]):
		return {"ok": false, "error": last_error}
	return {"ok": true}


func _validate_payment_amount(parent_id: String, table: String, fk_col: String, principal: int, amount_cents: int, exclude_payment_id: String = "") -> String:
	if amount_cents <= 0:
		return "金额必须大于 0"
	if amount_cents > 99999999999:
		return "金额过大"
	var sql := "SELECT COALESCE(SUM(amount_cents), 0) AS s FROM %s WHERE %s = ?" % [table, fk_col]
	var params: Array = [parent_id]
	if exclude_payment_id != "":
		sql += " AND id != ?"
		params.append(exclude_payment_id)
	if not _exec(sql, params):
		return last_error
	var paid_others := int(_rows()[0]["s"])
	var remaining := principal - paid_others
	if amount_cents > remaining:
		return "金额超过了剩余未结清金额 %s" % MoneyUtils.format(remaining)
	return ""


func add_receivable_payment(receivable_id: String, amount_cents: int, account_id: String, occurred_at: String, note: String = "") -> Dictionary:
	var rec := get_receivable(receivable_id)
	if rec.is_empty():
		return {"ok": false, "error": "这笔应收不存在"}
	if not DateUtils.is_valid_iso(occurred_at):
		return {"ok": false, "error": "日期时间格式不正确"}
	if note.length() > MAX_NOTE_LEN:
		return {"ok": false, "error": "备注不能超过 %d 个字" % MAX_NOTE_LEN}
	var acc := get_account(account_id)
	if acc.is_empty() or int(acc["is_archived"]) != 0:
		return {"ok": false, "error": "收款账户不存在或已停用"}
	var err := _validate_payment_amount(receivable_id, "receivable_payments", "receivable_id", int(rec["principal_cents"]), amount_cents)
	if err != "":
		return {"ok": false, "error": err}
	var id := _new_id("rp_")
	if not _exec("INSERT INTO receivable_payments (id, receivable_id, amount_cents, account_id, occurred_at, note, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)", [id, receivable_id, amount_cents, account_id, occurred_at, note.strip_edges(), DateUtils.now_iso()]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "payment": get_receivable_payment(id), "receivable": get_receivable(receivable_id)}


func get_receivable_payment(id: String) -> Dictionary:
	if not _exec("SELECT p.id, p.receivable_id, p.amount_cents, p.account_id, p.occurred_at, p.note, p.created_at, a.name AS account_name, a.kind AS account_kind FROM receivable_payments p LEFT JOIN accounts a ON a.id = p.account_id WHERE p.id = ?", [id]):
		return {}
	var rows := _rows()
	return _row_to_payment(rows[0]) if rows.size() > 0 else {}


func update_receivable_payment(payment_id: String, amount_cents: int, account_id: String, occurred_at: String, note: String = "") -> Dictionary:
	var pay := get_receivable_payment(payment_id)
	if pay.is_empty():
		return {"ok": false, "error": "这笔收回记录不存在"}
	var rec := get_receivable(str(pay["parent_id"]))
	if rec.is_empty():
		return {"ok": false, "error": "对应的应收不存在"}
	if not DateUtils.is_valid_iso(occurred_at):
		return {"ok": false, "error": "日期时间格式不正确"}
	if note.length() > MAX_NOTE_LEN:
		return {"ok": false, "error": "备注不能超过 %d 个字" % MAX_NOTE_LEN}
	var acc := get_account(account_id)
	if acc.is_empty() or (int(acc["is_archived"]) != 0 and account_id != str(pay["account_id"])):
		return {"ok": false, "error": "收款账户不存在或已停用"}
	var err := _validate_payment_amount(str(pay["parent_id"]), "receivable_payments", "receivable_id", int(rec["principal_cents"]), amount_cents, payment_id)
	if err != "":
		return {"ok": false, "error": err}
	if not _exec("UPDATE receivable_payments SET amount_cents = ?, account_id = ?, occurred_at = ?, note = ? WHERE id = ?", [amount_cents, account_id, occurred_at, note.strip_edges(), payment_id]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "payment": get_receivable_payment(payment_id), "receivable": get_receivable(str(pay["parent_id"]))}


func delete_receivable_payment(payment_id: String) -> Dictionary:
	var pay := get_receivable_payment(payment_id)
	if pay.is_empty():
		return {"ok": false, "error": "这笔收回记录不存在"}
	if not _exec("DELETE FROM receivable_payments WHERE id = ?", [payment_id]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "receivable": get_receivable(str(pay["parent_id"]))}


# ===========================================================================
# Payables (private borrowings; credit cards are represented by credit accounts)
# ===========================================================================

func _row_to_payable(row: Dictionary, paid_map: Dictionary) -> Dictionary:
	var pid := str(row["id"])
	var paid := int(paid_map.get(pid, 0))
	var principal := int(row["principal_cents"])
	return {
		"id": pid,
		"party": str(row["party"]),
		"principal_cents": principal,
		"account_id": str(row["account_id"]),
		"occurred_at": str(row["occurred_at"]),
		"note": str(row["note"]),
		"created_at": str(row["created_at"]),
		"updated_at": str(row["updated_at"]),
		"paid_cents": paid,
		"outstanding_cents": principal - paid,
		"account_name": str(row.get("account_name", "")),
		"account_kind": str(row.get("account_kind", "")),
	}


const _PAYABLE_SELECT := "SELECT p.id, p.party, p.principal_cents, p.account_id, p.occurred_at, p.note, p.created_at, p.updated_at, a.name AS account_name, a.kind AS account_kind FROM payables p LEFT JOIN accounts a ON a.id = p.account_id"


func list_payables(include_settled: bool = true) -> Array:
	var paid_map := _sum_by("payable_payments", "payable_id", "amount_cents")
	if not _exec(_PAYABLE_SELECT + " ORDER BY p.occurred_at DESC, p.created_at DESC, p.rowid DESC"):
		return []
	var out: Array = []
	for row in _rows():
		var item := _row_to_payable(row, paid_map)
		if include_settled or int(item["outstanding_cents"]) > 0:
			out.append(item)
	return out


func get_payable(id: String) -> Dictionary:
	var paid_map := _sum_by("payable_payments", "payable_id", "amount_cents")
	if not _exec(_PAYABLE_SELECT + " WHERE p.id = ?", [id]):
		return {}
	var rows := _rows()
	if rows.size() == 0:
		return {}
	var pay := _row_to_payable(rows[0], paid_map)
	var payments: Array = []
	if _exec("SELECT p.id, p.payable_id, p.amount_cents, p.account_id, p.occurred_at, p.note, p.created_at, a.name AS account_name, a.kind AS account_kind FROM payable_payments p LEFT JOIN accounts a ON a.id = p.account_id WHERE p.payable_id = ? ORDER BY p.occurred_at DESC, p.created_at DESC, p.rowid DESC", [id]):
		for row in _rows():
			payments.append(_row_to_payment(row))
	pay["payments"] = payments
	return pay


func add_payable(party: String, principal_cents: int, account_id: String, occurred_at: String, note: String = "") -> Dictionary:
	var clean_note := note.strip_edges()
	var err := _validate_iou_common(party, principal_cents, occurred_at, clean_note, account_id)
	if err != "":
		return {"ok": false, "error": err}
	var acc := get_account(account_id)
	if int(acc["is_archived"]) != 0:
		return {"ok": false, "error": "收款账户已停用"}
	var id := _new_id("pay_")
	var now := DateUtils.now_iso()
	if not _exec("INSERT INTO payables (id, party, principal_cents, account_id, occurred_at, note, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)", [id, party.strip_edges(), principal_cents, account_id, occurred_at, clean_note, now, now]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "payable": get_payable(id)}


func update_payable(id: String, party: String, principal_cents: int, account_id: String, occurred_at: String, note: String = "") -> Dictionary:
	var old := get_payable(id)
	if old.is_empty():
		return {"ok": false, "error": "这笔借款不存在"}
	var clean_note := note.strip_edges()
	var err := _validate_iou_common(party, principal_cents, occurred_at, clean_note, account_id)
	if err != "":
		return {"ok": false, "error": err}
	var paid := int(old["paid_cents"])
	if principal_cents < paid:
		return {"ok": false, "error": "借款总额不能低于已还金额 %s" % MoneyUtils.format(paid)}
	if account_id != str(old["account_id"]) and int(get_account(account_id)["is_archived"]) != 0:
		return {"ok": false, "error": "收款账户已停用"}
	if not _exec("UPDATE payables SET party = ?, principal_cents = ?, account_id = ?, occurred_at = ?, note = ?, updated_at = ? WHERE id = ?", [party.strip_edges(), principal_cents, account_id, occurred_at, clean_note, DateUtils.now_iso(), id]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "payable": get_payable(id)}


func delete_payable(id: String) -> Dictionary:
	var old := get_payable(id)
	if old.is_empty():
		return {"ok": false, "error": "这笔借款不存在"}
	if old["payments"].size() > 0:
		return {"ok": false, "error": "这笔借款已有 %d 笔还款记录，请先删除/修改那些还款记录，再删除它。" % old["payments"].size()}
	if not _exec("DELETE FROM payables WHERE id = ?", [id]):
		return {"ok": false, "error": last_error}
	return {"ok": true}


func add_payable_payment(payable_id: String, amount_cents: int, account_id: String, occurred_at: String, note: String = "") -> Dictionary:
	var pay := get_payable(payable_id)
	if pay.is_empty():
		return {"ok": false, "error": "这笔借款不存在"}
	if not DateUtils.is_valid_iso(occurred_at):
		return {"ok": false, "error": "日期时间格式不正确"}
	if note.length() > MAX_NOTE_LEN:
		return {"ok": false, "error": "备注不能超过 %d 个字" % MAX_NOTE_LEN}
	var acc := get_account(account_id)
	if acc.is_empty() or int(acc["is_archived"]) != 0:
		return {"ok": false, "error": "付款账户不存在或已停用"}
	var err := _validate_payment_amount(payable_id, "payable_payments", "payable_id", int(pay["principal_cents"]), amount_cents)
	if err != "":
		return {"ok": false, "error": err}
	var id := _new_id("pp_")
	if not _exec("INSERT INTO payable_payments (id, payable_id, amount_cents, account_id, occurred_at, note, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)", [id, payable_id, amount_cents, account_id, occurred_at, note.strip_edges(), DateUtils.now_iso()]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "payment": get_payable_payment(id), "payable": get_payable(payable_id)}


func get_payable_payment(id: String) -> Dictionary:
	if not _exec("SELECT p.id, p.payable_id, p.amount_cents, p.account_id, p.occurred_at, p.note, p.created_at, a.name AS account_name, a.kind AS account_kind FROM payable_payments p LEFT JOIN accounts a ON a.id = p.account_id WHERE p.id = ?", [id]):
		return {}
	var rows := _rows()
	return _row_to_payment(rows[0]) if rows.size() > 0 else {}


func update_payable_payment(payment_id: String, amount_cents: int, account_id: String, occurred_at: String, note: String = "") -> Dictionary:
	var payrec := get_payable_payment(payment_id)
	if payrec.is_empty():
		return {"ok": false, "error": "这笔还款记录不存在"}
	var parent := get_payable(str(payrec["parent_id"]))
	if parent.is_empty():
		return {"ok": false, "error": "对应的借款不存在"}
	if not DateUtils.is_valid_iso(occurred_at):
		return {"ok": false, "error": "日期时间格式不正确"}
	if note.length() > MAX_NOTE_LEN:
		return {"ok": false, "error": "备注不能超过 %d 个字" % MAX_NOTE_LEN}
	var acc := get_account(account_id)
	if acc.is_empty() or (int(acc["is_archived"]) != 0 and account_id != str(payrec["account_id"])):
		return {"ok": false, "error": "付款账户不存在或已停用"}
	var err := _validate_payment_amount(str(payrec["parent_id"]), "payable_payments", "payable_id", int(parent["principal_cents"]), amount_cents, payment_id)
	if err != "":
		return {"ok": false, "error": err}
	if not _exec("UPDATE payable_payments SET amount_cents = ?, account_id = ?, occurred_at = ?, note = ? WHERE id = ?", [amount_cents, account_id, occurred_at, note.strip_edges(), payment_id]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "payment": get_payable_payment(payment_id), "payable": get_payable(str(payrec["parent_id"]))}


func delete_payable_payment(payment_id: String) -> Dictionary:
	var payrec := get_payable_payment(payment_id)
	if payrec.is_empty():
		return {"ok": false, "error": "这笔还款记录不存在"}
	if not _exec("DELETE FROM payable_payments WHERE id = ?", [payment_id]):
		return {"ok": false, "error": last_error}
	return {"ok": true, "payable": get_payable(str(payrec["parent_id"]))}


# ===========================================================================
# Financial overview & range statistics
# ===========================================================================

func financial_summary() -> Dictionary:
	var funds := 0
	var credit_signed := 0
	var credit_positive := 0
	var credit_debt := 0
	for a in list_accounts(true):
		var bal := int(a["balance_cents"])
		if str(a["kind"]) == ACCOUNT_ASSET:
			funds += bal
		else:
			credit_signed += bal
			if bal < 0:
				credit_debt += -bal
			else:
				credit_positive += bal
	var rec_total := 0
	var company_pending := 0
	var lend_outstanding := 0
	for r in list_receivables(true):
		var o := int(r["outstanding_cents"])
		rec_total += o
		if str(r["kind"]) == "company":
			company_pending += o
		elif str(r["kind"]) == "lend":
			lend_outstanding += o
	var payable_total := 0
	for p in list_payables(true):
		payable_total += int(p["outstanding_cents"])
	var liabilities := credit_debt + payable_total
	var net_worth := funds + credit_positive + rec_total - liabilities
	return {
		"funds": funds,
		"receivables": rec_total,
		"company_pending": company_pending,
		"lend_outstanding": lend_outstanding,
		"credit_debt": credit_debt,
		"payables": payable_total,
		"liabilities": liabilities,
		"net_worth": net_worth,
		"credit_positive": credit_positive,
	}


func range_summary(start_date: String, end_date: String) -> Dictionary:
	var out := {"expense": 0, "income": 0, "balance": 0, "count": 0}
	if not _exec("SELECT kind, COALESCE(SUM(amount_cents), 0) AS total, COUNT(*) AS cnt FROM records WHERE substr(occurred_at, 1, 10) >= ? AND substr(occurred_at, 1, 10) <= ? GROUP BY kind", [start_date, end_date]):
		return out
	for row in _rows():
		var kind := str(row["kind"])
		if kind == KIND_EXPENSE or kind == KIND_INCOME:
			out[kind] = int(row["total"])
			out["count"] = int(out["count"]) + int(row["cnt"])
	out["balance"] = int(out["income"]) - int(out["expense"])
	return out


func month_summary(ym: String) -> Dictionary:
	if ym.length() != 7:
		return {"expense": 0, "income": 0, "balance": 0, "count": 0}
	var days := DateUtils.days_in_month(int(ym.substr(0, 4)), int(ym.substr(5, 2)))
	return range_summary(ym + "-01", "%s-%02d" % [ym, days])


func category_stats_range(start_date: String, end_date: String, kind: String) -> Array:
	var sql := "SELECT r.category_id, COALESCE(c.name, '未分类') AS cat_name, c.parent_id AS parent_id, COALESCE(c.glyph, '?') AS cat_glyph, COALESCE(c.color, '#9B958A') AS cat_color, COALESCE(NULLIF(c.parent_id, ''), c.id, r.category_id) AS top_id, COALESCE(p.name, c.name, '未分类') AS top_name, COALESCE(p.glyph, c.glyph, '?') AS top_glyph, COALESCE(p.color, c.color, '#9B958A') AS top_color, SUM(r.amount_cents) AS total, COUNT(*) AS cnt FROM records r LEFT JOIN categories c ON c.id = r.category_id LEFT JOIN categories p ON p.id = c.parent_id AND c.parent_id != '' WHERE substr(r.occurred_at, 1, 10) >= ? AND substr(r.occurred_at, 1, 10) <= ? AND r.kind = ? GROUP BY r.category_id ORDER BY total DESC"
	if not _exec(sql, [start_date, end_date, kind]):
		return []
	var by_top := {}
	for row in _rows():
		var top_id := str(row["top_id"])
		var total := int(row["total"])
		var cnt := int(row["cnt"])
		if not by_top.has(top_id):
			by_top[top_id] = {
				"category_id": top_id,
				"category_name": str(row["top_name"]),
				"category_glyph": str(row["top_glyph"]),
				"category_color": str(row["top_color"]),
				"total": 0,
				"count": 0,
				"_direct_total": 0,
				"_direct_count": 0,
				"_kids": [],
			}
		var entry: Dictionary = by_top[top_id]
		entry["total"] = int(entry["total"]) + total
		entry["count"] = int(entry["count"]) + cnt
		if str(row["parent_id"]) != "":
			entry["_kids"].append({"category_id": str(row["category_id"]), "category_name": str(row["cat_name"]), "total": total, "count": cnt})
		else:
			entry["_direct_total"] = int(entry["_direct_total"]) + total
			entry["_direct_count"] = int(entry["_direct_count"]) + cnt
	var out: Array = []
	for top_id in by_top.keys():
		var e: Dictionary = by_top[top_id]
		var kids: Array = e["_kids"]
		kids.sort_custom(func(a, b): return int(a["total"]) > int(b["total"]))
		if kids.size() > 0 and int(e["_direct_total"]) > 0:
			kids.append({"category_id": str(top_id), "category_name": "未细分", "total": int(e["_direct_total"]), "count": int(e["_direct_count"])})
		out.append({
			"category_id": str(e["category_id"]),
			"category_name": str(e["category_name"]),
			"category_glyph": str(e["category_glyph"]),
			"category_color": str(e["category_color"]),
			"total": int(e["total"]),
			"count": int(e["count"]),
			"children": kids,
		})
	out.sort_custom(func(a, b):
		if int(a["total"]) != int(b["total"]):
			return int(a["total"]) > int(b["total"])
		return str(a["category_name"]) < str(b["category_name"])
	)
	return out


func category_stats(ym: String, kind: String) -> Array:
	var days := DateUtils.days_in_month(int(ym.substr(0, 4)), int(ym.substr(5, 2)))
	return category_stats_range(ym + "-01", "%s-%02d" % [ym, days], kind)


func daily_totals_range(start_date: String, end_date: String, kind: String) -> Dictionary:
	var out := {}
	if not _exec("SELECT substr(occurred_at, 1, 10) AS day, SUM(amount_cents) AS total FROM records WHERE substr(occurred_at, 1, 10) >= ? AND substr(occurred_at, 1, 10) <= ? AND kind = ? GROUP BY day ORDER BY day", [start_date, end_date, kind]):
		return out
	for row in _rows():
		out[str(row["day"])] = int(row["total"])
	return out


func daily_totals(ym: String, kind: String) -> Dictionary:
	var days := DateUtils.days_in_month(int(ym.substr(0, 4)), int(ym.substr(5, 2)))
	return daily_totals_range(ym + "-01", "%s-%02d" % [ym, days], kind)


func monthly_totals_range(start_date: String, end_date: String, kind: String) -> Dictionary:
	var out := {}
	if not _exec("SELECT substr(occurred_at, 1, 7) AS ym, SUM(amount_cents) AS total FROM records WHERE substr(occurred_at, 1, 10) >= ? AND substr(occurred_at, 1, 10) <= ? AND kind = ? GROUP BY ym ORDER BY ym", [start_date, end_date, kind]):
		return out
	for row in _rows():
		out[str(row["ym"])] = int(row["total"])
	return out


func period_flow_summary(start_date: String, end_date: String) -> Dictionary:
	var out := {"repay_credit": 0, "transfer_other": 0, "advance_out": 0, "collected": 0, "borrow_in": 0, "repay_personal": 0}
	if _exec("SELECT COALESCE(SUM(t.amount_cents), 0) AS total, COALESCE(SUM(CASE WHEN a.kind = 'credit' THEN t.amount_cents ELSE 0 END), 0) AS credit_total FROM transfers t LEFT JOIN accounts a ON a.id = t.to_account_id WHERE substr(t.occurred_at, 1, 10) >= ? AND substr(t.occurred_at, 1, 10) <= ?", [start_date, end_date]):
		var rows := _rows()
		if rows.size() > 0:
			var total := int(rows[0]["total"])
			out["repay_credit"] = int(rows[0]["credit_total"])
			out["transfer_other"] = total - int(out["repay_credit"])
	if _exec("SELECT COALESCE(SUM(principal_cents), 0) AS s FROM receivables WHERE substr(occurred_at, 1, 10) >= ? AND substr(occurred_at, 1, 10) <= ?", [start_date, end_date]):
		out["advance_out"] = int(_rows()[0]["s"])
	if _exec("SELECT COALESCE(SUM(amount_cents), 0) AS s FROM receivable_payments WHERE substr(occurred_at, 1, 10) >= ? AND substr(occurred_at, 1, 10) <= ?", [start_date, end_date]):
		out["collected"] = int(_rows()[0]["s"])
	if _exec("SELECT COALESCE(SUM(principal_cents), 0) AS s FROM payables WHERE substr(occurred_at, 1, 10) >= ? AND substr(occurred_at, 1, 10) <= ?", [start_date, end_date]):
		out["borrow_in"] = int(_rows()[0]["s"])
	if _exec("SELECT COALESCE(SUM(amount_cents), 0) AS s FROM payable_payments WHERE substr(occurred_at, 1, 10) >= ? AND substr(occurred_at, 1, 10) <= ?", [start_date, end_date]):
		out["repay_personal"] = int(_rows()[0]["s"])
	return out


## Statistics for advances / money lent (receivables) in a period: how much was paid out
## (by kind and purpose category / party), how much was collected in the period, and how much
## is still outstanding right now. These amounts are NOT personal expense.
func receivable_period_summary(start_date: String, end_date: String) -> Dictionary:
	var out := {
		"advance_out": 0, "advance_count": 0,
		"company_out": 0, "company_count": 0,
		"lend_out": 0, "lend_count": 0,
		"other_out": 0, "other_count": 0,
		"collected": 0,
		"current_outstanding": 0, "current_company_pending": 0,
		"by_category": [], "by_party": [],
	}
	var all_receivables: Array = list_receivables(true)
	for r in all_receivables:
		out["current_outstanding"] = int(out["current_outstanding"]) + int(r["outstanding_cents"])
		if str(r["kind"]) == "company":
			out["current_company_pending"] = int(out["current_company_pending"]) + int(r["outstanding_cents"])
	var by_cat := {}
	var by_party := {}
	for r in all_receivables:
		var day: String = DateUtils.date_of(str(r["occurred_at"]))
		if day < start_date or day > end_date:
			continue
		var principal: int = int(r["principal_cents"])
		out["advance_out"] = int(out["advance_out"]) + principal
		out["advance_count"] = int(out["advance_count"]) + 1
		var kind: String = str(r["kind"])
		if kind == "company":
			out["company_out"] = int(out["company_out"]) + principal
			out["company_count"] = int(out["company_count"]) + 1
		elif kind == "lend":
			out["lend_out"] = int(out["lend_out"]) + principal
			out["lend_count"] = int(out["lend_count"]) + 1
		else:
			out["other_out"] = int(out["other_out"]) + principal
			out["other_count"] = int(out["other_count"]) + 1
		# ---- roll up by existing purpose category (top-level category + child breakdown) ----
		var cid: String = str(r.get("category_id", ""))
		var top_id: String = ""
		var top_name := "未分类"
		var top_glyph := "?"
		var top_color := "#9B958A"
		var is_child := false
		if cid != "":
			var cat: Dictionary = get_category(cid)
			if not cat.is_empty():
				var pid: String = str(cat["parent_id"])
				if pid != "":
					top_id = pid
					is_child = true
				else:
					top_id = cid
				var top_cat: Dictionary = get_category(top_id)
				if not top_cat.is_empty():
					top_name = str(top_cat["name"])
					top_glyph = str(top_cat["glyph"])
					top_color = str(top_cat["color"])
		if not by_cat.has(top_id):
			by_cat[top_id] = {
				"category_id": top_id, "category_name": top_name, "category_glyph": top_glyph,
				"category_color": top_color, "total": 0, "count": 0,
				"_kids": [], "_direct_total": 0, "_direct_count": 0,
			}
		var cg: Dictionary = by_cat[top_id]
		cg["total"] = int(cg["total"]) + principal
		cg["count"] = int(cg["count"]) + 1
		if is_child:
			cg["_kids"].append({"category_id": cid, "category_name": str(r.get("category_name", "")), "total": principal, "count": 1})
		else:
			cg["_direct_total"] = int(cg["_direct_total"]) + principal
			cg["_direct_count"] = int(cg["_direct_count"]) + 1
		# ---- group by party + kind (only receivables created in this period) ----
		var pkey: String = str(r["party"]) + "\u0001" + kind
		if not by_party.has(pkey):
			by_party[pkey] = {
				"party": str(r["party"]), "kind": kind, "total": 0, "count": 0,
				"paid_cents": 0, "outstanding_cents": 0,
			}
		var pg: Dictionary = by_party[pkey]
		pg["total"] = int(pg["total"]) + principal
		pg["count"] = int(pg["count"]) + 1
		pg["paid_cents"] = int(pg["paid_cents"]) + int(r["paid_cents"])
		pg["outstanding_cents"] = int(pg["outstanding_cents"]) + int(r["outstanding_cents"])
	var cats: Array = []
	for key in by_cat.keys():
		var e: Dictionary = by_cat[key]
		var kids: Array = e["_kids"]
		kids.sort_custom(func(a, b): return int(a["total"]) > int(b["total"]))
		if kids.size() > 0 and int(e["_direct_total"]) > 0:
			kids.append({"category_id": str(e["category_id"]), "category_name": "未细分", "total": int(e["_direct_total"]), "count": int(e["_direct_count"])})
		cats.append({
			"category_id": str(e["category_id"]), "category_name": str(e["category_name"]),
			"category_glyph": str(e["category_glyph"]), "category_color": str(e["category_color"]),
			"total": int(e["total"]), "count": int(e["count"]), "children": kids,
		})
	cats.sort_custom(func(a, b):
		if int(a["total"]) != int(b["total"]):
			return int(a["total"]) > int(b["total"])
		return str(a["category_name"]) < str(b["category_name"])
	)
	out["by_category"] = cats
	var parties: Array = []
	for key in by_party.keys():
		parties.append(by_party[key])
	parties.sort_custom(func(a, b):
		if int(a["total"]) != int(b["total"]):
			return int(a["total"]) > int(b["total"])
		return str(a["party"]) < str(b["party"])
	)
	out["by_party"] = parties
	if _exec("SELECT COALESCE(SUM(amount_cents), 0) AS s FROM receivable_payments WHERE substr(occurred_at, 1, 10) >= ? AND substr(occurred_at, 1, 10) <= ?", [start_date, end_date]):
		out["collected"] = int(_rows()[0]["s"])
	return out


# ===========================================================================
# Settings
# ===========================================================================

func get_setting(key: String, default_value: String = "") -> String:
	if not _exec("SELECT value FROM settings WHERE key = ?", [key]):
		return default_value
	var rows := _rows()
	return str(rows[0]["value"]) if rows.size() > 0 else default_value


func set_setting(key: String, value: String) -> bool:
	return _exec("INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value", [key, value])


func all_settings() -> Dictionary:
	var out := {}
	if not _exec("SELECT key, value FROM settings"):
		return out
	for row in _rows():
		out[str(row["key"])] = str(row["value"])
	return out


# ===========================================================================
# Backup v2: full JSON export/import of all ledger tables
# ===========================================================================

func _rows_for_backup(table: String, order: String) -> Array:
	var out: Array = []
	if not _exec("SELECT * FROM " + table + " ORDER BY " + order):
		return out
	for row in _rows():
		var d := {}
		for k in row.keys():
			d[str(k)] = row[k]
		out.append(d)
	return out


func export_data() -> Dictionary:
	return {
		"format": BACKUP_FORMAT,
		"format_version": BACKUP_VERSION,
		"app_version": str(ProjectSettings.get_setting("application/config/version", "2.4.0")),
		"exported_at": DateUtils.now_iso(),
		"categories": _rows_for_backup("categories", "parent_id ASC, sort_order ASC, rowid ASC"),
		"accounts": _rows_for_backup("accounts", "kind ASC, sort_order ASC, rowid ASC"),
		"records": _rows_for_backup("records", "occurred_at ASC, id ASC"),
		"transfers": _rows_for_backup("transfers", "occurred_at ASC, id ASC"),
		"receivables": _rows_for_backup("receivables", "occurred_at ASC, id ASC"),
		"receivable_payments": _rows_for_backup("receivable_payments", "occurred_at ASC, id ASC"),
		"payables": _rows_for_backup("payables", "occurred_at ASC, id ASC"),
		"payable_payments": _rows_for_backup("payable_payments", "occurred_at ASC, id ASC"),
		"settings": all_settings(),
	}


func export_json() -> String:
	return JSON.stringify(export_data(), "\t")


func make_backup_filename() -> String:
	return "xiaozhangben-backup-%s.json" % DateUtils.now_iso().replace("-", "").replace(":", "").substr(0, 15)


func _num_to_int(v: Variant, field: String, id: String) -> Dictionary:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return {"ok": false, "error": "备份文件中有%s数值无效：%s" % [field, id]}
	var f := float(v)
	var i := int(f)
	if float(i) != f:
		return {"ok": false, "error": "备份文件中有%s数值无效：%s" % [field, id]}
	return {"ok": true, "value": i}


func _validate_backup_payload(payload: Variant) -> Dictionary:
	if typeof(payload) != TYPE_DICTIONARY:
		return {"ok": false, "error": "备份文件不是有效的 JSON 对象"}
	var data: Dictionary = payload
	if str(data.get("format", "")) != BACKUP_FORMAT:
		return {"ok": false, "error": "这不是小账本的备份文件"}
	var fv_float := float(data.get("format_version", 0))
	var fv := int(fv_float)
	if fv < 1 or float(fv) != fv_float:
		return {"ok": false, "error": "备份文件格式版本无效"}
	if fv != BACKUP_VERSION:
		return {"ok": false, "error": "备份文件格式版本为 %d，当前应用只支持格式版本 %d（旧版测试备份不兼容）" % [fv, BACKUP_VERSION]}
	if typeof(data.get("categories")) != TYPE_ARRAY or typeof(data.get("records")) != TYPE_ARRAY or typeof(data.get("accounts")) != TYPE_ARRAY:
		return {"ok": false, "error": "备份文件缺少账目、分类或账户数据"}
	for key in ["transfers", "receivables", "receivable_payments", "payables", "payable_payments"]:
		if typeof(data.get(key, [])) != TYPE_ARRAY:
			return {"ok": false, "error": "备份文件中的 %s 数据格式错误" % key}

	# ---- categories ----
	var norm_cats: Array = []
	var cat_ids := {}
	for raw_cat in data["categories"]:
		if typeof(raw_cat) != TYPE_DICTIONARY:
			return {"ok": false, "error": "备份文件中的分类数据格式错误"}
		var c: Dictionary = raw_cat
		var cid := str(c.get("id", "")).strip_edges()
		if cid == "":
			return {"ok": false, "error": "备份文件中有分类缺少 id"}
		if cat_ids.has(cid):
			return {"ok": false, "error": "备份文件中分类 id 重复：%s" % cid}
		var ckind := str(c.get("kind", ""))
		if ckind != KIND_EXPENSE and ckind != KIND_INCOME:
			return {"ok": false, "error": "备份文件中的分类收支类型无效：%s" % cid}
		var cname := str(c.get("name", "")).strip_edges()
		if cname == "":
			return {"ok": false, "error": "备份文件中的分类缺少名称：%s" % cid}
		cat_ids[cid] = true
		norm_cats.append({
			"id": cid, "name": cname, "kind": ckind,
			"glyph": str(c.get("glyph", "杂")).substr(0, 2), "color": str(c.get("color", "#9B958A")),
			"sort_order": int(c.get("sort_order", 0)),
			"is_archived": 1 if bool(int(float(c.get("is_archived", 0)))) else 0,
			"is_builtin": 1 if bool(int(float(c.get("is_builtin", 0)))) else 0,
			"created_at": str(c.get("created_at", DateUtils.now_iso())),
			"parent_id": str(c.get("parent_id", "")).strip_edges(),
		})
	var cat_by_id := {}
	for c in norm_cats:
		cat_by_id[str(c["id"])] = c
	for c in norm_cats:
		var pid: String = str(c["parent_id"])
		if pid == "":
			continue
		if pid == str(c["id"]) or not cat_by_id.has(pid):
			return {"ok": false, "error": "备份文件中的分类引用了不存在的大类：%s" % str(c["name"])}
		var parent_cat: Dictionary = cat_by_id[pid]
		if str(parent_cat["parent_id"]) != "":
			return {"ok": false, "error": "备份文件中的分类层级超过两层：%s" % str(c["name"])}
		if str(parent_cat["kind"]) != str(c["kind"]):
			return {"ok": false, "error": "备份文件中的分类与所属大类收支类型不一致：%s" % str(c["name"])}

	# ---- accounts ----
	var norm_accounts: Array = []
	var acc_ids := {}
	for raw_acc in data["accounts"]:
		if typeof(raw_acc) != TYPE_DICTIONARY:
			return {"ok": false, "error": "备份文件中的账户数据格式错误"}
		var a: Dictionary = raw_acc
		var aid := str(a.get("id", "")).strip_edges()
		if aid == "":
			return {"ok": false, "error": "备份文件中有账户缺少 id"}
		if acc_ids.has(aid):
			return {"ok": false, "error": "备份文件中账户 id 重复：%s" % aid}
		var akind := str(a.get("kind", ""))
		if akind != ACCOUNT_ASSET and akind != ACCOUNT_CREDIT:
			return {"ok": false, "error": "备份文件中有账户类型无效：%s" % aid}
		if str(a.get("name", "")).strip_edges() == "":
			return {"ok": false, "error": "备份文件中有账户缺少名称：%s" % aid}
		var op := _num_to_int(a.get("opening_balance_cents", 0), "账户期初金额", aid)
		if not op["ok"]:
			return op
		var lim := _num_to_int(a.get("credit_limit_cents", 0), "信用额度", aid)
		if not lim["ok"]:
			return lim
		if int(lim["value"]) < 0:
			return {"ok": false, "error": "备份文件中账户信用额度为负：%s" % aid}
		acc_ids[aid] = true
		norm_accounts.append({
			"id": aid, "name": str(a.get("name", "")).strip_edges(), "kind": akind,
			"subtype": str(a.get("subtype", "other")), "glyph": str(a.get("glyph", "账")).substr(0, 2),
			"color": str(a.get("color", "#9B958A")),
			"opening_balance_cents": int(op["value"]), "credit_limit_cents": int(lim["value"]),
			"sort_order": int(a.get("sort_order", 0)),
			"is_archived": 1 if bool(int(float(a.get("is_archived", 0)))) else 0,
			"created_at": str(a.get("created_at", DateUtils.now_iso())),
		})

	# ---- records ----
	var norm_records: Array = []
	var rec_ids := {}
	for raw_rec in data["records"]:
		if typeof(raw_rec) != TYPE_DICTIONARY:
			return {"ok": false, "error": "备份文件中的账目数据格式错误"}
		var r: Dictionary = raw_rec
		var rid := str(r.get("id", "")).strip_edges()
		if rid == "":
			return {"ok": false, "error": "备份文件中有账目缺少 id"}
		if rec_ids.has(rid):
			return {"ok": false, "error": "备份文件中账目 id 重复：%s" % rid}
		var rkind := str(r.get("kind", ""))
		if rkind != KIND_EXPENSE and rkind != KIND_INCOME:
			return {"ok": false, "error": "备份文件中有账目收支类型无效：%s" % rid}
		var amt := _num_to_int(r.get("amount_cents", null), "账目金额", rid)
		if not amt["ok"] or int(amt["value"]) <= 0:
			return {"ok": false, "error": "备份文件中有账目金额无效：%s" % rid}
		var rcat := str(r.get("category_id", ""))
		if not cat_ids.has(rcat):
			return {"ok": false, "error": "备份文件中有账目引用了不存在的分类：%s" % rid}
		var racc := str(r.get("account_id", ""))
		if not acc_ids.has(racc):
			return {"ok": false, "error": "备份文件中有账目引用了不存在的账户：%s" % rid}
		var occ := str(r.get("occurred_at", ""))
		if not DateUtils.is_valid_iso(occ):
			return {"ok": false, "error": "备份文件中有账目日期时间格式错误：%s" % rid}
		rec_ids[rid] = true
		norm_records.append({
			"id": rid, "kind": rkind, "amount_cents": int(amt["value"]), "category_id": rcat, "account_id": racc,
			"occurred_at": occ, "note": str(r.get("note", "")),
			"created_at": str(r.get("created_at", occ)), "updated_at": str(r.get("updated_at", occ)),
		})

	# ---- transfers ----
	var norm_transfers: Array = []
	var trf_ids := {}
	for raw_t in data.get("transfers", []):
		if typeof(raw_t) != TYPE_DICTIONARY:
			return {"ok": false, "error": "备份文件中的转账数据格式错误"}
		var t: Dictionary = raw_t
		var tid := str(t.get("id", "")).strip_edges()
		if tid == "" or trf_ids.has(tid):
			return {"ok": false, "error": "备份文件中有转账 id 缺失或重复：%s" % tid}
		var famt := _num_to_int(t.get("amount_cents", null), "转账金额", tid)
		if not famt["ok"] or int(famt["value"]) <= 0:
			return {"ok": false, "error": "备份文件中有转账金额无效：%s" % tid}
		var fa := str(t.get("from_account_id", ""))
		var ta := str(t.get("to_account_id", ""))
		if not acc_ids.has(fa) or not acc_ids.has(ta) or fa == ta:
			return {"ok": false, "error": "备份文件中有转账引用了无效账户：%s" % tid}
		var tocc := str(t.get("occurred_at", ""))
		if not DateUtils.is_valid_iso(tocc):
			return {"ok": false, "error": "备份文件中有转账日期时间格式错误：%s" % tid}
		trf_ids[tid] = true
		norm_transfers.append({"id": tid, "from_account_id": fa, "to_account_id": ta, "amount_cents": int(famt["value"]), "occurred_at": tocc, "note": str(t.get("note", "")), "created_at": str(t.get("created_at", tocc))})

	# ---- receivables + payments ----
	var norm_receivables: Array = []
	var recv_ids := {}
	var recv_principal := {}
	for raw_r in data.get("receivables", []):
		if typeof(raw_r) != TYPE_DICTIONARY:
			return {"ok": false, "error": "备份文件中的应收数据格式错误"}
		var rr: Dictionary = raw_r
		var rid2 := str(rr.get("id", "")).strip_edges()
		if rid2 == "" or recv_ids.has(rid2):
			return {"ok": false, "error": "备份文件中有应收 id 缺失或重复：%s" % rid2}
		var rk := str(rr.get("kind", ""))
		if not (rk in RECEIVABLE_KINDS):
			return {"ok": false, "error": "备份文件中应收类型无效：%s" % rid2}
		if str(rr.get("party", "")).strip_edges() == "":
			return {"ok": false, "error": "备份文件中有应收缺少对方名称：%s" % rid2}
		# category_id is optional for v2 backups exported before the purpose-category feature.
		var rcatid := str(rr.get("category_id", "")).strip_edges()
		if rcatid != "":
			if not cat_by_id.has(rcatid):
				return {"ok": false, "error": "备份文件中有应收引用了不存在的分类：%s" % rid2}
			if str(cat_by_id[rcatid]["kind"]) != KIND_EXPENSE:
				return {"ok": false, "error": "备份文件中有应收引用了收入分类：%s" % rid2}
		var pamt := _num_to_int(rr.get("principal_cents", null), "应收金额", rid2)
		if not pamt["ok"] or int(pamt["value"]) <= 0:
			return {"ok": false, "error": "备份文件中有应收金额无效：%s" % rid2}
		var srca := str(rr.get("source_account_id", ""))
		if not acc_ids.has(srca):
			return {"ok": false, "error": "备份文件中有应收引用了不存在的账户：%s" % rid2}
		var rocc := str(rr.get("occurred_at", ""))
		if not DateUtils.is_valid_iso(rocc):
			return {"ok": false, "error": "备份文件中有应收日期时间格式错误：%s" % rid2}
		recv_ids[rid2] = true
		recv_principal[rid2] = int(pamt["value"])
		norm_receivables.append({"id": rid2, "party": str(rr.get("party", "")).strip_edges(), "kind": rk, "category_id": rcatid, "principal_cents": int(pamt["value"]), "source_account_id": srca, "occurred_at": rocc, "note": str(rr.get("note", "")), "created_at": str(rr.get("created_at", rocc)), "updated_at": str(rr.get("updated_at", rocc))})
	var norm_recv_pay: Array = []
	var rp_ids := {}
	var rp_sum := {}
	for raw_p in data.get("receivable_payments", []):
		if typeof(raw_p) != TYPE_DICTIONARY:
			return {"ok": false, "error": "备份文件中的收回记录格式错误"}
		var rp: Dictionary = raw_p
		var rpid := str(rp.get("id", "")).strip_edges()
		if rpid == "" or rp_ids.has(rpid):
			return {"ok": false, "error": "备份文件中有收回记录 id 缺失或重复：%s" % rpid}
		var parent_id := str(rp.get("receivable_id", ""))
		if not recv_ids.has(parent_id):
			return {"ok": false, "error": "备份文件中有收回记录引用了不存在的应收：%s" % rpid}
		var rpamt := _num_to_int(rp.get("amount_cents", null), "收回金额", rpid)
		if not rpamt["ok"] or int(rpamt["value"]) <= 0:
			return {"ok": false, "error": "备份文件中有收回金额无效：%s" % rpid}
		var rpacc := str(rp.get("account_id", ""))
		if not acc_ids.has(rpacc):
			return {"ok": false, "error": "备份文件中有收回记录引用了不存在的账户：%s" % rpid}
		var rpocc := str(rp.get("occurred_at", ""))
		if not DateUtils.is_valid_iso(rpocc):
			return {"ok": false, "error": "备份文件中有收回记录日期时间格式错误：%s" % rpid}
		rp_ids[rpid] = true
		rp_sum[parent_id] = int(rp_sum.get(parent_id, 0)) + int(rpamt["value"])
		norm_recv_pay.append({"id": rpid, "receivable_id": parent_id, "amount_cents": int(rpamt["value"]), "account_id": rpacc, "occurred_at": rpocc, "note": str(rp.get("note", "")), "created_at": str(rp.get("created_at", rpocc))})
	for rid3 in recv_ids.keys():
		if int(rp_sum.get(rid3, 0)) > int(recv_principal[rid3]):
			return {"ok": false, "error": "备份文件中有一笔应收的收回总额超过了本金：%s" % rid3}

	# ---- payables + payments ----
	var norm_payables: Array = []
	var pay_ids := {}
	var pay_principal := {}
	for raw_p in data.get("payables", []):
		if typeof(raw_p) != TYPE_DICTIONARY:
			return {"ok": false, "error": "备份文件中的借款数据格式错误"}
		var pb: Dictionary = raw_p
		var pid3 := str(pb.get("id", "")).strip_edges()
		if pid3 == "" or pay_ids.has(pid3):
			return {"ok": false, "error": "备份文件中有借款 id 缺失或重复：%s" % pid3}
		if str(pb.get("party", "")).strip_edges() == "":
			return {"ok": false, "error": "备份文件中有借款缺少对方名称：%s" % pid3}
		var ppamt := _num_to_int(pb.get("principal_cents", null), "借款金额", pid3)
		if not ppamt["ok"] or int(ppamt["value"]) <= 0:
			return {"ok": false, "error": "备份文件中有借款金额无效：%s" % pid3}
		var pacc := str(pb.get("account_id", ""))
		if not acc_ids.has(pacc):
			return {"ok": false, "error": "备份文件中有借款引用了不存在的账户：%s" % pid3}
		var pocc := str(pb.get("occurred_at", ""))
		if not DateUtils.is_valid_iso(pocc):
			return {"ok": false, "error": "备份文件中有借款日期时间格式错误：%s" % pid3}
		pay_ids[pid3] = true
		pay_principal[pid3] = int(ppamt["value"])
		norm_payables.append({"id": pid3, "party": str(pb.get("party", "")).strip_edges(), "principal_cents": int(ppamt["value"]), "account_id": pacc, "occurred_at": pocc, "note": str(pb.get("note", "")), "created_at": str(pb.get("created_at", pocc)), "updated_at": str(pb.get("updated_at", pocc))})
	var norm_pay_pay: Array = []
	var ppay_ids := {}
	var ppay_sum := {}
	for raw_pp in data.get("payable_payments", []):
		if typeof(raw_pp) != TYPE_DICTIONARY:
			return {"ok": false, "error": "备份文件中的还款记录格式错误"}
		var pp: Dictionary = raw_pp
		var ppid := str(pp.get("id", "")).strip_edges()
		if ppid == "" or ppay_ids.has(ppid):
			return {"ok": false, "error": "备份文件中有还款记录 id 缺失或重复：%s" % ppid}
		var pp_parent := str(pp.get("payable_id", ""))
		if not pay_ids.has(pp_parent):
			return {"ok": false, "error": "备份文件中有还款记录引用了不存在的借款：%s" % ppid}
		var ppv := _num_to_int(pp.get("amount_cents", null), "还款金额", ppid)
		if not ppv["ok"] or int(ppv["value"]) <= 0:
			return {"ok": false, "error": "备份文件中有还款金额无效：%s" % ppid}
		var ppacc := str(pp.get("account_id", ""))
		if not acc_ids.has(ppacc):
			return {"ok": false, "error": "备份文件中有还款记录引用了不存在的账户：%s" % ppid}
		var ppocc := str(pp.get("occurred_at", ""))
		if not DateUtils.is_valid_iso(ppocc):
			return {"ok": false, "error": "备份文件中有还款记录日期时间格式错误：%s" % ppid}
		ppay_ids[ppid] = true
		ppay_sum[pp_parent] = int(ppay_sum.get(pp_parent, 0)) + int(ppv["value"])
		norm_pay_pay.append({"id": ppid, "payable_id": pp_parent, "amount_cents": int(ppv["value"]), "account_id": ppacc, "occurred_at": ppocc, "note": str(pp.get("note", "")), "created_at": str(pp.get("created_at", ppocc))})
	for pid4 in pay_ids.keys():
		if int(ppay_sum.get(pid4, 0)) > int(pay_principal[pid4]):
			return {"ok": false, "error": "备份文件中有一笔借款的还款总额超过了本金：%s" % pid4}

	var norm_settings := {}
	if typeof(data.get("settings")) == TYPE_DICTIONARY:
		for k in data["settings"].keys():
			norm_settings[str(k)] = str(data["settings"][k])

	# Order parents before children for insertion.
	var ordered_cats: Array = []
	for c in norm_cats:
		if str(c["parent_id"]) == "":
			ordered_cats.append(c)
	for c in norm_cats:
		if str(c["parent_id"]) != "":
			ordered_cats.append(c)
	return {
		"ok": true,
		"payload": {
			"format": BACKUP_FORMAT,
			"format_version": fv,
			"app_version": str(data.get("app_version", "")),
			"exported_at": str(data.get("exported_at", "")),
			"categories": ordered_cats,
			"accounts": norm_accounts,
			"records": norm_records,
			"transfers": norm_transfers,
			"receivables": norm_receivables,
			"receivable_payments": norm_recv_pay,
			"payables": norm_payables,
			"payable_payments": norm_pay_pay,
			"settings": norm_settings,
		},
	}


func preview_import(json_text: String) -> Dictionary:
	if json_text == null or json_text.strip_edges() == "":
		return {"ok": false, "error": "备份文件内容为空"}
	var parser := JSON.new()
	var perr := parser.parse(json_text)
	if perr != OK:
		return {"ok": false, "error": "备份文件不是有效的 JSON（第 %d 行：%s）" % [parser.get_error_line(), parser.get_error_message()]}
	var checked := _validate_backup_payload(parser.data)
	if not checked["ok"]:
		return checked
	var payload: Dictionary = checked["payload"]
	var existing_records := _id_set("records")
	var existing_cats := _id_set("categories")
	var existing_accounts := _id_set("accounts")
	var existing_count := 0
	for r in payload["records"]:
		if existing_records.has(str(r["id"])):
			existing_count += 1
	var new_cats := 0
	for c in payload["categories"]:
		if not existing_cats.has(str(c["id"])):
			new_cats += 1
	var new_accounts := 0
	for a in payload["accounts"]:
		if not existing_accounts.has(str(a["id"])):
			new_accounts += 1
	return {
		"ok": true,
		"payload": payload,
		"exported_at": payload["exported_at"],
		"app_version": payload["app_version"],
		"record_total": payload["records"].size(),
		"new_record_count": payload["records"].size() - existing_count,
		"existing_record_count": existing_count,
		"category_total": payload["categories"].size(),
		"new_category_count": new_cats,
		"account_total": payload["accounts"].size(),
		"new_account_count": new_accounts,
		"receivable_total": payload["receivables"].size(),
		"payable_total": payload["payables"].size(),
		"transfer_total": payload["transfers"].size(),
	}


func _id_set(table: String) -> Dictionary:
	var out := {}
	if _exec("SELECT id FROM " + table):
		for row in _rows():
			out[str(row["id"])] = true
	return out


func _insert_backup_rows(table: String, cols: Array, rows: Array, existing: Dictionary, mode: String) -> int:
	var added := 0
	var placeholders := []
	for i in range(cols.size()):
		placeholders.append("?")
	var sql := "INSERT INTO %s (%s) VALUES (%s)" % [table, ", ".join(cols), ", ".join(placeholders)]
	for row in rows:
		var rid := str(row["id"])
		if existing.has(rid):
			continue
		var params: Array = []
		for col in cols:
			params.append(row.get(str(col), ""))
		if not _exec(sql, params):
			return -1
		existing[rid] = true
		added += 1
	return added


func apply_import(payload_or_json: Variant, mode: String) -> Dictionary:
	if mode != "merge" and mode != "replace":
		return {"ok": false, "error": "未知的导入模式"}
	var checked: Dictionary
	if typeof(payload_or_json) == TYPE_STRING:
		var p := preview_import(payload_or_json)
		if not p["ok"]:
			return p
		checked = p
	else:
		checked = _validate_backup_payload(payload_or_json)
		if not checked["ok"]:
			return checked
	var payload: Dictionary = checked["payload"]
	if not _exec("BEGIN IMMEDIATE;"):
		return {"ok": false, "error": last_error}
	if mode == "replace":
		for table in ["payable_payments", "payables", "receivable_payments", "receivables", "transfers", "records", "categories", "accounts", "settings"]:
			if not _exec("DELETE FROM " + table):
				_exec("ROLLBACK;")
				return {"ok": false, "error": last_error}
		if payload.has("settings") and typeof(payload["settings"]) == TYPE_DICTIONARY:
			for k in payload["settings"].keys():
				if not _exec("INSERT INTO settings (key, value) VALUES (?, ?)", [str(k), str(payload["settings"][k])]):
					_exec("ROLLBACK;")
					return {"ok": false, "error": last_error}
	# Insert parents before children.
	var adds := {}
	var steps := [
		["accounts", ["id", "name", "kind", "subtype", "glyph", "color", "opening_balance_cents", "credit_limit_cents", "sort_order", "is_archived", "created_at"]],
		["categories", ["id", "name", "kind", "glyph", "color", "sort_order", "is_archived", "is_builtin", "created_at", "parent_id"]],
		["records", ["id", "kind", "amount_cents", "category_id", "account_id", "occurred_at", "note", "created_at", "updated_at"]],
		["transfers", ["id", "from_account_id", "to_account_id", "amount_cents", "occurred_at", "note", "created_at"]],
		["receivables", ["id", "party", "kind", "category_id", "principal_cents", "source_account_id", "occurred_at", "note", "created_at", "updated_at"]],
		["payables", ["id", "party", "principal_cents", "account_id", "occurred_at", "note", "created_at", "updated_at"]],
		["receivable_payments", ["id", "receivable_id", "amount_cents", "account_id", "occurred_at", "note", "created_at"]],
		["payable_payments", ["id", "payable_id", "amount_cents", "account_id", "occurred_at", "note", "created_at"]],
	]
	for step in steps:
		var table := str(step[0])
		var existing := _id_set(table)
		var rows: Array = payload.get(table, [])
		var added := _insert_backup_rows(table, step[1], rows, existing, mode)
		if added < 0:
			_exec("ROLLBACK;")
			return {"ok": false, "error": last_error}
		adds[table] = added
	if not _exec("COMMIT;"):
		_exec("ROLLBACK;")
		return {"ok": false, "error": last_error}
	var total_records: int = payload["records"].size()
	var added_records: int = int(adds.get("records", 0))
	return {
		"ok": true,
		"mode": mode,
		"added_records": added_records,
		"skipped_records": total_records - added_records,
		"added_categories": int(adds.get("categories", 0)),
		"added_accounts": int(adds.get("accounts", 0)),
		"added_transfers": int(adds.get("transfers", 0)),
		"added_receivables": int(adds.get("receivables", 0)),
		"added_payables": int(adds.get("payables", 0)),
		"record_total": total_records,
	}


# ===========================================================================
# Consistent SQLite snapshots
# ===========================================================================

func snapshot_to(dest_path: String) -> bool:
	if _db == null:
		return false
	var abs_dest := _abs_path(dest_path)
	var parent := abs_dest.get_base_dir()
	if parent != "" and not DirAccess.dir_exists_absolute(parent):
		DirAccess.make_dir_recursive_absolute(parent)
	if FileAccess.file_exists(abs_dest):
		DirAccess.remove_absolute(abs_dest)
	var escaped := abs_dest.replace("\\", "/").replace("'", "''")
	if not _exec("VACUUM INTO '%s';" % escaped):
		return false
	var f := FileAccess.open(abs_dest, FileAccess.READ)
	if f == null:
		last_error = "快照文件未生成：%s" % abs_dest
		return false
	var sz := f.get_length()
	f.close()
	if sz <= 0:
		last_error = "快照文件为空"
		return false
	return true
