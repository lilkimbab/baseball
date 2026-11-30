extends SceneTree
## A side-by-side sheet of faces for the match's broadcast graphics (the user, 2026-11-30: "the
## in-game UI and its fonts read as AI-made"): each cell is the same small piece of a broadcast —
## the two clubs and their scores, the inning, a batter's lower third, a pitch's speed, a
## result — in one face, its figures in the face named with it.
##
##   ./dev tool-win hud_face_sheet build/hudfaces/sheet.png --dir build/hudfonts

## [label, Korean face (heavy), Korean face (text), figures face, figures weight (variable faces)]
const FACES := [
	["지금 · Giants + Barlow Condensed", "res://ui/fonts/giants/Giants-Bold.woff2", "res://ui/fonts/giants/Giants-Regular.woff2", "res://ui/fonts/BarlowCondensed-Bold.ttf", 0],
	["넥슨 풋볼고딕 (자체 숫자)", "res://ui/fonts/football/NEXONFootballGothic-B.otf", "res://ui/fonts/football/NEXONFootballGothic-L.otf", "res://ui/fonts/football/NEXONFootballGothic-B.otf", 0],
	["SUIT + Barlow Condensed", "dir:SUIT-Heavy.ttf", "dir:SUIT-SemiBold.ttf", "res://ui/fonts/BarlowCondensed-Bold.ttf", 0],
	["SUIT (자체 숫자)", "dir:SUIT-ExtraBold.ttf", "dir:SUIT-SemiBold.ttf", "dir:SUIT-ExtraBold.ttf", 0],
	["나눔스퀘어 네오 + Saira Condensed", "dir:NanumSquareNeo-Heavy.woff2", "res://ui/fonts/nanum/NanumSquareNeo-Bold.woff2", "dir:SairaCondensed-Bold.ttf", 0],
	["이사만루체 + Oswald", "dir:GongGothicBold.woff", "dir:GongGothicMedium.woff", "dir:Oswald.ttf", 600],
	["G마켓 산스 + Oswald", "res://ui/fonts/GmarketSans-Bold.woff", "res://ui/fonts/GmarketSans-Medium.woff", "dir:Oswald.ttf", 600],
	["에스코어 드림 + Saira SemiCondensed", "res://ui/fonts/SCoreDream-Heavy.woff", "res://ui/fonts/SCoreDream-Medium.woff", "dir:SairaSemiCondensed-Bold.ttf", 0],
	["넥슨 Lv.2 고딕 (메뉴 글꼴) + Barlow", "res://ui/fonts/nexon_lv2/NEXONLv2Gothic-Bold.woff", "res://ui/fonts/nexon_lv2/NEXONLv2Gothic-Regular.woff", "res://ui/fonts/BarlowCondensed-Bold.ttf", 0],
	["페이퍼로지 + Saira Condensed", "res://ui/fonts/Paperlogy-ExtraBold.woff2", "res://ui/fonts/Paperlogy-SemiBold.woff2", "dir:SairaCondensed-Bold.ttf", 0],
]
const NAVY := Color(0.08, 0.16, 0.36)
const RED := Color(0.72, 0.1, 0.16)
const INK := Color(0.07, 0.075, 0.09)

var _canvas: Control
var _dir := ""
var _label_font: Font


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	var out := str(args.get("out", "user://hud_faces.png"))
	_dir = ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir().path_join(str(args.get("dir", "build/hudfonts")))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1920, 1080)
	_label_font = load("res://ui/fonts/nexon_lv2/NEXONLv2Gothic-Bold.woff") as Font
	_canvas = Control.new()
	_canvas.size = Vector2(1920, 1080)
	_canvas.draw.connect(_draw_sheet)
	root.add_child(_canvas)
	# (Glyphs are rasterised as they are first drawn: drawn again until every atlas is filled.)
	for i: int in 12:
		_canvas.queue_redraw()
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("hud_face_sheet: %s" % out)
	quit()


func _draw_sheet() -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(1920, 1080)), Color(0.36, 0.5, 0.32))
	# A field's green and dirt behind, as the graphics sit over a game.
	_canvas.draw_rect(Rect2(Vector2(0, 540), Vector2(1920, 540)), Color(0.55, 0.4, 0.28))
	for i: int in FACES.size():
		var spec: Array = FACES[i]
		var cell := Rect2(Vector2(20.0 + (i % 2) * 950.0, 14.0 + (i / 2) * 212.0), Vector2(930.0, 200.0))
		_cell(cell, spec)


func _cell(cell: Rect2, spec: Array) -> void:
	var heavy := _font(str(spec[1]))
	var light := _font(str(spec[2]))
	var digits := _font(str(spec[3]), int(spec[4]))
	_canvas.draw_rect(cell, Color(0.0, 0.0, 0.0, 0.28))
	_canvas.draw_string(_label_font, cell.position + Vector2(12.0, 24.0), str(spec[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1.0, 0.88, 0.5))
	if heavy == null or digits == null:
		_canvas.draw_string(_label_font, cell.position + Vector2(12.0, 80.0), "(글꼴 없음)", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
		return
	if light == null:
		light = heavy
	# The score bug: two clubs side by side, the inning, the count.
	var bug := Rect2(cell.position + Vector2(12.0, 38.0), Vector2(430.0, 46.0))
	_canvas.draw_rect(Rect2(bug.position, Vector2(150.0, 46.0)), NAVY)
	_canvas.draw_rect(Rect2(bug.position + Vector2(150.0, 0.0), Vector2(150.0, 46.0)), RED)
	_canvas.draw_rect(Rect2(bug.position + Vector2(300.0, 0.0), Vector2(130.0, 46.0)), INK)
	_canvas.draw_string(heavy, bug.position + Vector2(12.0, 32.0), "다솜", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
	_canvas.draw_string(digits, bug.position + Vector2(100.0, 36.0), "3", HORIZONTAL_ALIGNMENT_RIGHT, 40.0, 34, Color.WHITE)
	_canvas.draw_string(heavy, bug.position + Vector2(162.0, 32.0), "늘봄", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
	_canvas.draw_string(digits, bug.position + Vector2(250.0, 36.0), "12", HORIZONTAL_ALIGNMENT_RIGHT, 40.0, 34, Color.WHITE)
	_canvas.draw_string(heavy, bug.position + Vector2(312.0, 32.0), "7회말", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
	_canvas.draw_string(digits, bug.position + Vector2(378.0, 34.0), "2-1", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(1.0, 0.85, 0.35))
	# A pitch's speed and kind.
	var tag := Rect2(cell.position + Vector2(456.0, 38.0), Vector2(262.0, 46.0))
	_canvas.draw_rect(tag, INK)
	_canvas.draw_string(digits, tag.position + Vector2(12.0, 37.0), "148", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color.WHITE)
	_canvas.draw_string(digits, tag.position + Vector2(74.0, 37.0), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.7))
	_canvas.draw_string(heavy, tag.position + Vector2(128.0, 32.0), "포심 패스트볼", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color.WHITE)
	# A result.
	var result := Rect2(cell.position + Vector2(732.0, 38.0), Vector2(186.0, 46.0))
	_canvas.draw_rect(result, Color(0.95, 0.95, 0.96))
	_canvas.draw_string(heavy, result.position + Vector2(0.0, 33.0), "우전 안타", HORIZONTAL_ALIGNMENT_CENTER, result.size.x, 26, INK)
	# A batter's lower third.
	var third := Rect2(cell.position + Vector2(12.0, 96.0), Vector2(906.0, 92.0))
	_canvas.draw_rect(Rect2(third.position, Vector2(14.0, third.size.y)), NAVY.lightened(0.15))
	_canvas.draw_rect(Rect2(third.position + Vector2(14.0, 0.0), Vector2(third.size.x - 14.0, third.size.y)), Color(0.96, 0.96, 0.97))
	_canvas.draw_rect(Rect2(third.position + Vector2(14.0, 0.0), Vector2(96.0, third.size.y)), NAVY)
	_canvas.draw_string(digits, third.position + Vector2(14.0, 66.0), "32", HORIZONTAL_ALIGNMENT_CENTER, 96.0, 52, Color.WHITE)
	_canvas.draw_string(light, third.position + Vector2(126.0, 30.0), "1번 타자 · 유격수 · 우투우타", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.3, 0.32, 0.38))
	_canvas.draw_string(heavy, third.position + Vector2(124.0, 76.0), "김윤민", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, INK)
	var x := third.position.x + 390.0
	for item: Array in [["타율", ".312"], ["홈런", "15"], ["타점", "62"], ["OPS", ".884"]]:
		_canvas.draw_string(light, Vector2(x, third.position.y + 34.0), str(item[0]), HORIZONTAL_ALIGNMENT_CENTER, 110.0, 17, Color(0.35, 0.37, 0.42))
		_canvas.draw_string(digits, Vector2(x, third.position.y + 76.0), str(item[1]), HORIZONTAL_ALIGNMENT_CENTER, 110.0, 38, INK)
		x += 120.0
	_canvas.draw_string(light, third.position + Vector2(390.0 + 480.0 - 4.0, 30.0), "", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)


var _cache := {}


func _font(spec: String, weight: int = 0) -> Font:
	var key := "%s|%d" % [spec, weight]
	if not _cache.has(key):
		_cache[key] = _make_font(spec, weight)
	return _cache[key]


func _make_font(spec: String, weight: int) -> Font:
	var f: Font = null
	if spec.begins_with("dir:"):
		var path := _dir.path_join(spec.trim_prefix("dir:"))
		if not FileAccess.file_exists(path):
			return null
		var file := FontFile.new()
		if file.load_dynamic_font(path) != OK:
			return null
		f = file
	else:
		f = load(spec) as Font
	if f == null:
		return null
	var v := FontVariation.new()
	v.base_font = f
	if weight > 0:
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	v.fallbacks = [_label_font]
	return v
