class_name DateUtil
extends RefCounted
## Local date/time helpers. Records store local wall-clock time as "YYYY-MM-DDTHH:MM:SS".

const WEEKDAYS := ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]


static func now_iso() -> String:
	return Time.get_datetime_string_from_system(false, false)


static func today_iso() -> String:
	return now_iso().substr(0, 10)


static func now_hm() -> String:
	return now_iso().substr(11, 5)


static func is_leap_year(year: int) -> bool:
	return (year % 4 == 0 and year % 100 != 0) or year % 400 == 0


static func days_in_month(year: int, month: int) -> int:
	match month:
		1, 3, 5, 7, 8, 10, 12:
			return 31
		4, 6, 9, 11:
			return 30
		2:
			return 29 if is_leap_year(year) else 28
	return 30


static func is_valid_iso(s: String) -> bool:
	# Expected exact format: YYYY-MM-DDTHH:MM:SS
	if s.length() != 19:
		return false
	if s[4] != "-" or s[7] != "-" or s[10] != "T" or s[13] != ":" or s[16] != ":":
		return false
	for i in [0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18]:
		if not (s[i] >= "0" and s[i] <= "9"):
			return false
	var y := int(s.substr(0, 4))
	var mo := int(s.substr(5, 2))
	var d := int(s.substr(8, 2))
	var h := int(s.substr(11, 2))
	var mi := int(s.substr(14, 2))
	var se := int(s.substr(17, 2))
	if y < 1970 or y > 2100 or mo < 1 or mo > 12:
		return false
	if d < 1 or d > days_in_month(y, mo):
		return false
	if h > 23 or mi > 59 or se > 59:
		return false
	return true


static func parse(iso: String) -> Dictionary:
	return {
		"year": int(iso.substr(0, 4)),
		"month": int(iso.substr(5, 2)),
		"day": int(iso.substr(8, 2)),
		"hour": int(iso.substr(11, 2)),
		"minute": int(iso.substr(14, 2)),
		"second": int(iso.substr(17, 2)),
	}


static func make_iso(year: int, month: int, day: int, hour: int, minute: int, second: int = 0) -> String:
	return "%04d-%02d-%02dT%02d:%02d:%02d" % [year, month, day, hour, minute, second]


static func weekday_index(iso_date: String) -> int:
	# Monday = 0 ... Sunday = 6
	var parts := iso_date.split("-")
	if parts.size() != 3:
		return 0
	var ts := Time.get_unix_time_from_datetime_dict({"year": int(parts[0]), "month": int(parts[1]), "day": int(parts[2]), "hour": 12, "minute": 0, "second": 0})
	var d := Time.get_datetime_dict_from_unix_time(ts)
	return (int(d.get("weekday", 0)) + 6) % 7


static func weekday_name(iso_date: String) -> String:
	return WEEKDAYS[weekday_index(iso_date)]


static func month_title(ym: String) -> String:
	if ym.length() < 7:
		return ym
	return "%d年%d月" % [int(ym.substr(0, 4)), int(ym.substr(5, 2))]


static func add_months(ym: String, delta: int) -> String:
	var y := int(ym.substr(0, 4))
	var m := int(ym.substr(5, 2)) + delta
	while m < 1:
		m += 12
		y -= 1
	while m > 12:
		m -= 12
		y += 1
	return "%04d-%02d" % [y, m]


static func add_days(iso_date: String, delta: int) -> String:
	# Calendar arithmetic on local wall-clock date strings (noon is used to avoid DST edges).
	var parts := iso_date.split("-")
	if parts.size() != 3:
		return iso_date
	var ts := Time.get_unix_time_from_datetime_dict({"year": int(parts[0]), "month": int(parts[1]), "day": int(parts[2]), "hour": 12, "minute": 0, "second": 0})
	var d := Time.get_datetime_dict_from_unix_time(ts + delta * 86400)
	return "%04d-%02d-%02d" % [int(d["year"]), int(d["month"]), int(d["day"])]


static func start_of_week(iso_date: String) -> String:
	# Monday is the first day of the week.
	return add_days(iso_date, -weekday_index(iso_date))


static func end_of_week(iso_date: String) -> String:
	return add_days(start_of_week(iso_date), 6)


static func add_years(iso_date: String, delta: int) -> String:
	var p := parse(iso_date + "T00:00:00" if iso_date.length() == 10 else iso_date)
	var y: int = int(p["year"]) + delta
	var m: int = int(p["month"])
	var d: int = min(int(p["day"]), days_in_month(y, m))
	return "%04d-%02d-%02d" % [y, m, d]


static func month_bounds(ym: String) -> Array:
	var y: int = int(ym.substr(0, 4))
	var m: int = int(ym.substr(5, 2))
	return ["%04d-%02d-01" % [y, m], "%04d-%02d-%02d" % [y, m, days_in_month(y, m)]]


static func week_title(start_date: String, end_date: String) -> String:
	var a := parse(start_date + "T00:00:00")
	var b := parse(end_date + "T00:00:00")
	if int(a["year"]) != int(b["year"]):
		return "%d年%d月%d日 – %d年%d月%d日" % [a["year"], a["month"], a["day"], b["year"], b["month"], b["day"]]
	if int(a["month"]) != int(b["month"]):
		return "%d年%d月%d日 – %d月%d日" % [a["year"], a["month"], a["day"], b["month"], b["day"]]
	return "%d年%d月%d日 – %d日" % [a["year"], a["month"], a["day"], b["day"]]


static func month_of(iso: String) -> String:
	return iso.substr(0, 7)


static func date_of(iso: String) -> String:
	return iso.substr(0, 10)


static func time_of(iso: String) -> String:
	return iso.substr(11, 5)


static func pretty_date(iso_date: String) -> String:
	if iso_date.length() < 10:
		return iso_date
	var d := parse(iso_date.substr(0, 10) + "T00:00:00")
	return "%d月%d日 %s" % [d["month"], d["day"], weekday_name(iso_date)]


static func long_datetime(iso: String) -> String:
	if iso.length() < 16:
		return iso
	var d := parse(iso)
	return "%d年%d月%d日 %s %02d:%02d" % [d["year"], d["month"], d["day"], weekday_name(iso.substr(0, 10)), d["hour"], d["minute"]]
