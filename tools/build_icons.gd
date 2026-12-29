extends SceneTree
## One-off tool: bake generated PNG icons into ImageTexture resources so the exporter can
## use them directly in headless mode without an editor import pass.

func _initialize() -> void:
	var jobs := [
		["res://assets/icon_src/icon_192.png", "res://assets/icon_main_192.res"],
		["res://assets/icon_src/icon_fg_432.png", "res://assets/icon_fg_432.res"],
		["res://assets/icon_src/icon_bg_432.png", "res://assets/icon_bg_432.res"],
		["res://assets/icon_src/icon_512.png", "res://assets/icon_512.res"],
	]
	for job in jobs:
		var src: String = job[0]
		var dst: String = job[1]
		var img := Image.load_from_file(ProjectSettings.globalize_path(src))
		if img == null:
			push_error("cannot load " + src)
			quit(1)
			return
		var tex := ImageTexture.create_from_image(img)
		var err := ResourceSaver.save(tex, dst)
		print(dst, " err=", err, " size=", img.get_size(), " bytes=", FileAccess.get_file_as_bytes(dst).size())
	quit(0)
