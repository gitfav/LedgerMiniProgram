extends SceneTree
## One-off tool: bake the bundled OFL Chinese fonts into plain Godot FontFile resources
## so they work in headless runs and exported builds without relying on editor import state.
## Run: godot --headless --path . --script res://tools/build_font.gd

func _initialize() -> void:
	var jobs := [
		["res://assets/fonts/NotoSansSC-Regular.otf", "res://assets/fonts/NotoSansSC-Regular.res"],
		["res://assets/fonts/NotoSerifSC-Regular.otf", "res://assets/fonts/NotoSerifSC-Regular.res"],
		["res://assets/fonts/LXGWWenKai-Regular.ttf", "res://assets/fonts/LXGWWenKai-Regular.res"],
	]
	var ok := true
	for job in jobs:
		var src: String = job[0]
		var dst: String = job[1]
		var font := FontFile.new()
		var err := font.load_dynamic_font(src)
		print("load ", src, " err=", err)
		if err != OK:
			ok = false
			continue
		font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		font.multichannel_signed_distance_field = false
		font.allow_system_fallback = true
		var serr := ResourceSaver.save(font, dst)
		print("save ", dst, " err=", serr)
		if serr != OK:
			ok = false
			continue
		var check: FontFile = ResourceLoader.load(dst)
		print("  reload=", check != null, " bytes=", FileAccess.get_file_as_bytes(dst).size(),
			" 账=", check.has_char("账".unicode_at(0)),
			" ¥=", check.has_char("¥".unicode_at(0)),
			" ‹=", check.has_char("‹".unicode_at(0)),
			" →=", check.has_char("→".unicode_at(0)),
			" ✓=", check.has_char("✓".unicode_at(0)),
			" ○=", check.has_char("○".unicode_at(0)),
			" ↑=", check.has_char("↑".unicode_at(0)))
	quit(0 if ok else 1)
