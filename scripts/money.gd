class_name Money
extends RefCounted
## Money helpers. All amounts are stored as integer cents (分) to avoid floating point errors.

const SYMBOL := "¥"


static func format(cents: int, with_symbol: bool = true) -> String:
	var negative := cents < 0
	var value := absi(cents)
	var yuan := value / 100
	var fen := value % 100
	var yuan_text := str(yuan)
	var grouped := ""
	var count := 0
	for i in range(yuan_text.length() - 1, -1, -1):
		grouped = yuan_text[i] + grouped
		count += 1
		if count % 3 == 0 and i > 0:
			grouped = "," + grouped
	var text := "%s.%02d" % [grouped, fen]
	if with_symbol:
		text = SYMBOL + text
	if negative:
		text = "-" + text
	return text


static func format_number(cents: int) -> String:
	return format(cents, false)


static func signed(cents: int, kind: String) -> String:
	var sign_text := "-" if kind == "expense" else "+"
	return "%s%s" % [sign_text, format(cents, true)]


## Parses user-entered yuan text into integer cents. Returns -1 for invalid input.
## Accepts up to 9 integer digits and at most 2 decimal digits. Does not use floats.
static func parse_to_cents(text: String) -> int:
	var s := text.strip_edges().replace(",", "").replace("，", "").replace("¥", "").replace("￥", "").replace(" ", "")
	if s == "":
		return -1
	var ok := RegEx.new()
	ok.compile("^(\\d{0,9})(\\.(\\d{0,2}))?$")
	var m := ok.search(s)
	if m == null:
		return -1
	var int_part := m.get_string(1)
	var frac_part := m.get_string(3)
	if int_part == "" and frac_part == "":
		return -1
	var yuan := int(int_part) if int_part != "" else 0
	var fen := 0
	if frac_part.length() == 1:
		fen = int(frac_part) * 10
	elif frac_part.length() == 2:
		fen = int(frac_part)
	var total := yuan * 100 + fen
	return total if total > 0 else -1
