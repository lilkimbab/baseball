extends SceneTree
## A sheet of the headshots (PortraitStudio) of one club's men, the shortest to the tallest, to
## check that every picture is framed alike — from the foot of the neck to the top of the cap —
## whatever a man's height (the user, 2026-12-02).
##
##   ./dev tool-win portrait_sheet build/portraits/sheet [--team 4] [--count 10]

var _prefix := "build/portraits/sheet"
var _faces: Array = []
var _men: Array[Player] = []
var _frames := 0
var _holder: Control
var _team: Team


func _initialize() -> void:
	var args := {}
	var raw := OS.get_cmdline_user_args()
	for i: int in raw.size():
		if raw[i].begins_with("--"):
			args[raw[i].substr(2)] = raw[i + 1] if i + 1 < raw.size() and not raw[i + 1].begins_with("--") else "1"
	_prefix = str(args.get("out", _prefix))
	var clubs := RosterIO.load_pack(LeagueSession.PACK)
	var team: Team = clubs[clampi(int(str(args.get("team", "4"))), 0, clubs.size() - 1)]
	var men: Array[Player] = team.first_team()
	men.sort_custom(func(a: Player, b: Player) -> bool: return a.height_cm < b.height_cm)
	var count := mini(int(str(args.get("count", "10"))), men.size())
	for i: int in count:
		_men.append(men[int(round(float(i) * (men.size() - 1) / maxf(count - 1, 1)))])
	_team = team
	_holder = Control.new()
	root.add_child.call_deferred(_holder)


func _process(_delta: float) -> bool:
	_frames += 1
	# (Asked once the holder is in the tree.)
	if _frames == 2:
		for p: Player in _men:
			var index := _faces.size()
			_faces.append(null)
			PortraitStudio.request(_holder, p, _team, func(face: Texture2D) -> void: _faces[index] = face)
		return false
	var done := true
	for f: Variant in _faces:
		if f == null:
			done = false
	if _frames % 240 == 0:
		var got := 0
		for f: Variant in _faces:
			if f != null:
				got += 1
		print("portrait_sheet: frame %d, %d of %d, pending %d" % [_frames, got, _faces.size(), PortraitStudio.pending()])
	if (not done or _faces.is_empty()) and _frames < 3000:
		return false
	var side := PortraitStudio.SIDE
	var sheet := Image.create(side * _faces.size(), side + 24, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.12, 0.13, 0.16))
	for i: int in _faces.size():
		var tex: Texture2D = _faces[i]
		if tex == null:
			continue
		var img := tex.get_image()
		img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(img, Rect2i(0, 0, side, side), Vector2i(i * side, 0))
	sheet.save_png(_prefix + ".png")
	var heights := PackedStringArray()
	for p: Player in _men:
		heights.append("%d" % p.height_cm)
	print("portrait_sheet: %s.png  heights %s" % [_prefix, ", ".join(heights)])
	return true
