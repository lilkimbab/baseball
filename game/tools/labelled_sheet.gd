extends SceneTree
## Screenshots side by side with a label on each, to set choices next to one another (the HUD's
## looks, faces) for the user to pick from. Drawn with the GPU (labels need a renderer):
##
##   ./dev tool-win labelled_sheet build/hudcmp/sheet_intro --cols 2 --labels "지금|A|B|C" a.png b.png ...
##
## The output is <out>.png at 1920 pixels across.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := ""
	var cols := 2
	var labels := PackedStringArray()
	var files: Array[String] = []
	var i := 0
	while i < args.size():
		match args[i]:
			"--out": out = args[i + 1]; i += 1
			"--cols": cols = int(args[i + 1]); i += 1
			"--labels": labels = args[i + 1].split("|"); i += 1
			_: files.append(args[i])
		i += 1
	# (The window cannot be taller than the screen: the tiles are made to fit 1920 x 1080.)
	var first := Image.load_from_file(files[0])
	var aspect := float(first.get_width()) / first.get_height()
	var rows := ceili(float(files.size()) / cols)
	var band := 44.0 if not labels.is_empty() else 0.0
	var h := minf(1920.0 / cols / aspect, (1080.0 - band * rows) / rows)
	var w := h * aspect
	var left := (1920.0 - w * cols) * 0.5
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1920, 1080)
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.105, 0.12)
	bg.size = Vector2(root.size)
	root.add_child(bg)
	var face := load("res://ui/fonts/nexon_lv2/NEXONLv2Gothic-Bold.woff") as Font
	for k: int in files.size():
		var img := Image.load_from_file(files[k])
		var rect := TextureRect.new()
		rect.texture = ImageTexture.create_from_image(img)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.position = Vector2(left + (k % cols) * w, (k / cols) * (h + band) + band)
		rect.size = Vector2(w, h)
		root.add_child(rect)
		var frame := ReferenceRect.new()
		frame.border_color = Color(0, 0, 0)
		frame.border_width = 2.0
		frame.editor_only = false
		frame.position = rect.position
		frame.size = rect.size
		root.add_child(frame)
		if k < labels.size() and labels[k] != "":
			var tag := Label.new()
			tag.text = " %s " % labels[k]
			tag.add_theme_font_override(&"font", face)
			tag.add_theme_font_size_override(&"font_size", 24)
			tag.add_theme_color_override(&"font_color", Color(0.08, 0.08, 0.1))
			var plate := StyleBoxFlat.new()
			plate.bg_color = Color(1.0, 0.84, 0.3)
			plate.content_margin_left = 10
			plate.content_margin_right = 10
			plate.content_margin_top = 4
			plate.content_margin_bottom = 4
			tag.add_theme_stylebox_override(&"normal", plate)
			tag.position = rect.position + Vector2(0.0, -band + 3.0)
			tag.size = Vector2(0.0, 0.0)
			root.add_child(tag)
	for f: int in 10:
		await process_frame
	root.get_texture().get_image().save_png(out + ".png")
	print("labelled_sheet: %s.png" % out)
	quit()
