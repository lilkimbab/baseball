extends SceneTree
## Joins screenshots into one contact sheet, to look at a motion frame by frame (match_shots
## --moves --burst, motion_shots) in one picture. No image tools are needed on the machine.
##
##   godot --headless --path game --script res://tools/contact_sheet.gd -- --out sheet.png
##       [--cols 5] [--crop x,y,w,h] [--scale 0.5] a.png b.png ...

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := ""
	var cols := 4
	var crop := Rect2i()
	var scale := 0.5
	var files: Array[String] = []
	var i := 0
	while i < args.size():
		match args[i]:
			"--out": out = args[i + 1]; i += 1
			"--cols": cols = int(args[i + 1]); i += 1
			"--crop":
				var c := args[i + 1].split(","); crop = Rect2i(int(c[0]), int(c[1]), int(c[2]), int(c[3])); i += 1
			"--scale": scale = float(args[i + 1]); i += 1
			_: files.append(args[i])
		i += 1
	var tiles: Array[Image] = []
	for f: String in files:
		var img := Image.load_from_file(f)
		if crop.size.x > 0:
			img = img.get_region(crop)
		img.resize(int(img.get_width() * scale), int(img.get_height() * scale))
		tiles.append(img)
	var w := tiles[0].get_width()
	var h := tiles[0].get_height()
	var rows := ceili(float(tiles.size()) / cols)
	var sheet := Image.create(w * cols, h * rows, false, tiles[0].get_format())
	for k: int in tiles.size():
		sheet.blit_rect(tiles[k], Rect2i(0, 0, w, h), Vector2i((k % cols) * w, (k / cols) * h))
	sheet.save_png(out)
	quit()
