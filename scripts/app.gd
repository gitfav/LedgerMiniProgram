extends Node
## Autoload singleton "App": owns the SQLite database, backup files, snapshots and theme mode.

signal data_changed
signal theme_changed
signal font_changed

const DB = preload("res://scripts/db.gd")
const DateUtils = preload("res://scripts/date_util.gd")
const DB_PATH := "user://bookkeeping_v3.db"
const SNAPSHOT_DIR := "user://snapshots"
const EXPORT_FALLBACK_DIR := "user://exports"
const MAX_SNAPSHOTS := 12
const MAX_BACKUP_BYTES := 50 * 1024 * 1024

var db: RefCounted
var startup_error: String = ""


func _ready() -> void:
	db = DB.new(DB_PATH)
	if not db.open():
		startup_error = db.last_error
		push_error("数据库打开失败：" + startup_error)
		return
	_ensure_daily_snapshot()


func _ensure_daily_snapshot() -> void:
	if db == null or not db.is_open():
		return
	var today_compact: String = DateUtils.today_iso().replace("-", "")
	var dir_path: String = ProjectSettings.globalize_path(SNAPSHOT_DIR)
	var d := DirAccess.open(dir_path)
	if d != null:
		for fname in d.get_files():
			if fname.begins_with("auto-" + today_compact):
				return
	snapshot_now("auto")


func snapshot_now(prefix: String = "snap") -> String:
	if db == null or not db.is_open():
		return ""
	var dir_path: String = ProjectSettings.globalize_path(SNAPSHOT_DIR)
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var stamp: String = DateUtils.now_iso().replace("-", "").replace(":", "").replace("T", "-")
	var path: String = dir_path.path_join("%s-%s.db" % [prefix, stamp])
	var counter := 1
	while FileAccess.file_exists(path):
		path = dir_path.path_join("%s-%s-%02d.db" % [prefix, stamp, counter])
		counter += 1
	if not db.snapshot_to(path):
		push_error("自动快照失败：" + str(db.last_error))
		return ""
	_prune_snapshots(dir_path)
	return path


func _prune_snapshots(dir_path: String) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	var names: Array = []
	for fname in d.get_files():
		if fname.ends_with(".db"):
			names.append(fname)
	names.sort()
	names.reverse()
	for i in range(MAX_SNAPSHOTS, names.size()):
		d.remove(names[i])


func list_snapshots() -> Array:
	var out: Array = []
	var dir_path: String = ProjectSettings.globalize_path(SNAPSHOT_DIR)
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	for fname in d.get_files():
		if fname.ends_with(".db"):
			out.append(fname)
	out.sort()
	out.reverse()
	return out


func theme_mode() -> String:
	if db == null or not db.is_open():
		return "system"
	var mode: String = db.get_setting("theme", "system")
	if mode != "light" and mode != "dark":
		mode = "system"
	return mode


func set_theme_mode(mode: String) -> void:
	if mode != "light" and mode != "dark" and mode != "system":
		mode = "system"
	if db != null and db.is_open():
		db.set_setting("theme", mode)
	theme_changed.emit()


func font_mode() -> String:
	if db == null or not db.is_open():
		return "system"
	var id: String = db.get_setting("font_family", "system")
	if id != "system" and id != "sans" and id != "serif" and id != "wengkai":
		id = "system"
	return id


func set_font_mode(id: String) -> void:
	if id != "system" and id != "sans" and id != "serif" and id != "wengkai":
		id = "system"
	if db != null and db.is_open():
		db.set_setting("font_family", id)
	font_changed.emit()


func is_dark() -> bool:
	var mode := theme_mode()
	if mode == "dark":
		return true
	if mode == "light":
		return false
	if DisplayServer.is_dark_mode_supported():
		return DisplayServer.is_dark_mode()
	return false


func notify_data_changed() -> void:
	data_changed.emit()


## ----- Backup file helpers (work for native paths and Android SAF content:// URIs) -----

func export_to_path(path: String) -> Dictionary:
	if db == null or not db.is_open():
		return {"ok": false, "error": "数据库未打开"}
	var content: String = db.export_json()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "无法写入所选位置（错误码 %d）" % FileAccess.get_open_error()}
	f.store_string(content)
	f.flush()
	f.close()
	var bytes: int = content.to_utf8_buffer().size()
	db.set_setting("last_export_at", DateUtils.now_iso())
	db.set_setting("last_export_file", path)
	return {"ok": true, "bytes": bytes, "file_name": path.get_file()}


func read_backup_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "找不到所选文件"}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "无法读取所选文件（错误码 %d）" % FileAccess.get_open_error()}
	if f.get_length() > MAX_BACKUP_BYTES:
		f.close()
		return {"ok": false, "error": "文件太大，不像是本应用的备份文件"}
	var text := f.get_as_text()
	f.close()
	if text.strip_edges() == "":
		return {"ok": false, "error": "文件内容为空"}
	return {"ok": true, "text": text}


func import_payload(payload: Dictionary, mode: String) -> Dictionary:
	if db == null or not db.is_open():
		return {"ok": false, "error": "数据库未打开"}
	if mode != "merge" and mode != "replace":
		return {"ok": false, "error": "未知的导入模式"}
	var snap := snapshot_now("before-import")
	if snap == "":
		return {"ok": false, "error": "导入前自动备份当前数据失败，已取消导入。%s" % str(db.last_error)}
	var res: Dictionary = db.apply_import(payload, mode)
	if not res.get("ok", false):
		return res
	res["snapshot"] = snap
	data_changed.emit()
	return res


func export_fallback() -> Dictionary:
	var filename: String = db.make_backup_filename() if db != null and db.is_open() else "xiaozhangben-backup.json"
	var dir_path: String = ProjectSettings.globalize_path(EXPORT_FALLBACK_DIR)
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var path: String = dir_path.path_join(filename)
	var res := export_to_path(path)
	if res.get("ok", false):
		res["path"] = path
	return res
