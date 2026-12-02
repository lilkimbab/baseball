class_name UniformArt
extends Control
## Paints one garment's texture: cloth colour, pinstripes, trim, lettering and
## patches, laid out at the sizes of a real uniform. The garment's UVs put the front on the
## left half and the back on the right half (mirrored, so lettering reads from behind), with
## the top of the texture at the top of the garment, so everything is placed in metres from the
## top-left of each half.
##
## Sewn as a real one is (the user, 2026-12-02: "the uniform feels flimsy"): the lettering is
## tackle twill — each layer (the letter, its outline) a piece of cloth with a zigzag stitch round
## its edge; the placket a strip with a row of stitching down each side and real buttons; the
## sleeves set in with a seam and hemmed with a double row of stitching; the patches embroidered,
## a corded edge round each. The garment's shader (garment.gdshader) reads the relief back from
## these colours. The name on the back is set as KBO names are (the user: "the letters are too
## close together — they are usually apart"): a heavy gothic, half a letter between syllables.
##
## Sizes (KBO and MLB uniforms; the numbers are regulation, the rest measured from photographs):
##   number on the back 20 cm (8 in) tall, on the front 10 cm (4 in);
##   name on the back 6 cm tall (each syllable, measured by the syllable, not by a Latin
##   capital: a Korean syllable stands taller than an H), above the number, set wide;
##   the number's 20 cm takes in its outline;
##   word across the chest 8 to 9 cm tall (its capitals), 30 cm or so wide;
##   outline round letters and numbers 5.5 mm; piping 5 mm; buttons 12 mm, 9 cm apart;
##   sponsors' patches 8.5 x 3.4 cm on the sleeves, 7.5 x 2.6 cm on the chest.

enum Garment { JERSEY, PANTS }

const BACK_NUMBER := 0.203
const FRONT_NUMBER := 0.102
const NAME_HEIGHT := 0.06
## Between two syllables of a name: this share of a syllable's width (measured on KBO backs: a
## syllable about 0.3 of the number's height, the name about 0.4 of the back's width).
const NAME_GAP := 0.45
const WORD_HEIGHT := 0.085
## No wider than this across the chest (between the sleeves).
const WORD_WIDE := 0.29
const OUTLINE := 0.0055
const PIPING := 0.005
## A twill layer's zigzag stitch: this far in from its edge, this wide, a stitch this long.
const STITCH_IN := 0.0017
const STITCH_WIDE := 0.0008
const STITCH_STEP := 0.0015

var garment: Garment = Garment.JERSEY
var style: UniformStyle
## Size of one half (front or back) in metres.
var half_size := Vector2(0.72, 0.48)
## Places on the jersey, in metres down from its top: the point of the V of the neck, the line
## of the chest, the belt.
var neck_point := 0.13
var chest := 0.25
## The sleeves, in the front half's metres: for each arm {"shoulder": Vector2, "along": Vector2
## (unit, toward the elbow), "hem": float (m from the shoulder to the sleeve's end)}.
var sleeves: Array[Dictionary] = []
## The pinstripes are laid on along the garment's second UV map instead (SkinnedPuppet, when
## the model has it), evenly round the legs and sleeves.
var stripes_on_wrap := false
## Where the garment is sewn, from its model (SkinnedPuppet.garment_lines), in UV (0..1): pairs
## of points, each pair a short piece of a seam, with the direction (UV) toward the body's
## side of it; and the same for the hems at the sleeves' ends (toward the cloth).
var seams := PackedVector2Array()
var seam_sides := PackedVector2Array()
var hems := PackedVector2Array()
var hem_sides := PackedVector2Array()
## Painted for a mirror image (each half seen through a window of its own, the other way round):
## what follows the model (the seams) is drawn the other way round too, so it lands where it is.
var mirrored := false
## Paints the garment's relief instead of its colours (for the shader, at half the size): red the
## height (0.5 the cloth, RELIEF_RANGE either way), green where it is twill (the lettering).
var relief := false
const RELIEF_RANGE := 0.003
## Heights (m): a layer of twill, the cord round a patch, a button.
const TWILL := 0.0007

var _scale := 1.0
static var _cap_ratio: Dictionary[int, float] = {}
static var _glyphs: Dictionary[String, Array] = {}


## The face of the letter on a cap or helmet for a uniform.
static func cap_font(s: UniformStyle) -> Font:
	if s == null:
		return UniformFonts.face(&"num_block")
	if s.lettering == &"script":
		return UniformFonts.face(s.script_face)
	return UniformFonts.face(&"slab" if s.lettering == &"slab" else s.numbers)


func _draw() -> void:
	if style == null:
		return
	var t := FrameProbe.now()
	_paint_all()
	FrameProbe.add(&"uniform_paint", t)


func _paint_all() -> void:
	var half_px := size.x * 0.5
	_scale = half_px / half_size.x
	if garment == Garment.JERSEY:
		_draw_jersey(half_px)
	else:
		_draw_pants(half_px)


func _m(metres: float) -> float:
	return metres * _scale


## How tall a word's letters stand, as a share of the face's size: a Korean syllable's full
## height for Korean, a capital's for anything else.
static func letter_ratio(face: Font, text: String) -> float:
	var korean := false
	for i: int in text.length():
		if text.unicode_at(i) >= 0xAC00 and text.unicode_at(i) <= 0xD7A3:
			korean = true
			break
	if not korean:
		return cap_ratio(face)
	var key := -face.get_instance_id()
	if _cap_ratio.has(key):
		return _cap_ratio[key]
	var top := INF
	var bottom := -INF
	for loop: PackedVector2Array in text_contours(face, "한", 200):
		for p: Vector2 in loop:
			top = minf(top, p.y)
			bottom = maxf(bottom, p.y)
	var ratio := (bottom - top) / 200.0 if bottom > top else 0.85
	_cap_ratio[key] = ratio
	return ratio


## How tall a face's capitals are, as a share of its size.
static func cap_ratio(face: Font) -> float:
	var key := face.get_instance_id()
	if _cap_ratio.has(key):
		return _cap_ratio[key]
	var ratio := 0.7
	var rids := face.get_rids()
	if not rids.is_empty():
		var server := TextServerManager.get_primary_interface()
		var glyph := server.font_get_glyph_index(rids[0], 200, "H".unicode_at(0), 0)
		server.font_render_glyph(rids[0], Vector2i(200, 0), glyph)
		var drawn := server.font_get_glyph_size(rids[0], Vector2i(200, 0), glyph)
		if drawn.y > 20.0:
			ratio = drawn.y / 200.0
	_cap_ratio[key] = ratio
	return ratio


func _stripes(colour: Color) -> void:
	var gap := _m(0.025)
	var x := gap * 0.5
	while x < size.x:
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), colour, maxf(_m(0.0018), 1.0))
		x += gap


## What to paint with: the colour, or (painting the relief) the height above the cloth and
## whether it is twill.
func _ink(colour: Color, height_m: float = 0.0, twill: float = 0.0) -> Color:
	if not relief:
		return colour
	return Color(clampf(0.5 + height_m / RELIEF_RANGE * 0.5, 0.0, 1.0), twill, 0.0, colour.a)


# --- Thread ---------------------------------------------------------------------------------

## The thread a piece of cloth of this colour is sewn with: the same colour, a shade off it, so
## the stitches show as they do in life (by their relief more than their colour).
static func thread(cloth: Color) -> Color:
	return cloth.darkened(0.16) if cloth.get_luminance() > 0.55 else cloth.lightened(0.16)


## A zigzag stitch along a closed outline (px).
func _zigzag(loop: PackedVector2Array, colour: Color) -> void:
	if loop.size() < 3 or relief:
		return
	var out := zigzag_points(loop, maxf(_m(STITCH_STEP), 1.2), _m(STITCH_WIDE))
	if out.size() > 3:
		draw_polyline(out, colour, maxf(_m(0.0005), 0.7), true)


## The points of a zigzag stitch along a closed outline: a stitch every `step` px, `wide` px
## either side of it; closed.
static func zigzag_points(loop: PackedVector2Array, step: float, wide: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var flip := 1.0
	var carry := 0.0
	for i: int in loop.size():
		var a := loop[i]
		var b := loop[(i + 1) % loop.size()]
		var run := a.distance_to(b)
		if run < 1e-4:
			continue
		var dir := (b - a) / run
		var side := Vector2(-dir.y, dir.x)
		var t := carry
		while t < run:
			out.append(a + dir * t + side * wide * flip)
			flip = -flip
			t += step
		carry = t - run
	if out.size() >= 3:
		out.append(out[0])
	return out


## A row of straight stitches along a polyline (px): dashes with gaps.
func _stitch_row(line: PackedVector2Array, colour: Color, closed: bool = false) -> void:
	if relief:
		return
	var dash := maxf(_m(0.0026), 1.6)
	var gap := maxf(_m(0.0011), 0.9)
	var width := maxf(_m(0.0006), 0.8)
	var points := line.duplicate()
	if closed and points.size() > 2:
		points.append(points[0])
	var on := true
	var left := dash
	for i: int in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var run := a.distance_to(b)
		var t := 0.0
		while t < run:
			var piece := minf(left, run - t)
			if on:
				draw_line(a.lerp(b, t / run), a.lerp(b, (t + piece) / run), colour, width, true)
			t += piece
			left -= piece
			if left <= 1e-4:
				on = not on
				left = dash if on else gap


# --- Letters as cut cloth ---------------------------------------------------------------------

## The outlines of a word's letters (px, from the left end of its baseline, y down), at a font
## size: each letter's contours as closed polygons.
static func text_contours(face: Font, text: String, px: int) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var server := TextServerManager.get_primary_interface()
	var shaped := server.create_shaped_text()
	server.shaped_text_add_string(shaped, text, face.get_rids(), px)
	var x := 0.0
	for g: Dictionary in server.shaped_text_get_glyphs(shaped):
		var origin := Vector2(x, 0.0) + (g["offset"] as Vector2)
		for contour: PackedVector2Array in _glyph(server, g["font_rid"], int(g["font_size"]), int(g["index"])):
			var moved := PackedVector2Array()
			moved.resize(contour.size())
			for i: int in contour.size():
				moved[i] = contour[i] + origin
			out.append(moved)
		x += float(g["advance"]) * int(g["repeat"])
	server.free_rid(shaped)
	return out


static func _glyph(server: TextServer, rid: RID, px: int, index: int) -> Array:
	var key := "%d|%d|%d" % [rid.get_id(), px, index]
	if _glyphs.has(key):
		return _glyphs[key]
	var loops: Array = []
	var data := server.font_get_glyph_contours(rid, px, index)
	var points: PackedVector3Array = data.get("points", PackedVector3Array())
	var ends: PackedInt32Array = data.get("contours", PackedInt32Array())
	var start := 0
	for end: int in ends:
		var loop := _flatten(points, start, end)
		if loop.size() >= 3:
			loops.append(loop)
		start = end + 1
	loops = _union(loops)
	_glyphs[key] = loops
	return loops


## A glyph's outlines with the pieces that overlap made one (a Korean syllable's parts are drawn
## overlapping in some faces: stitched each on its own, a row of stitches ran across the letter).
static func _union(loops: Array) -> Array:
	var outers: Array[PackedVector2Array] = []
	var holes: Array[PackedVector2Array] = []
	for i: int in loops.size():
		var depth := 0
		for j: int in loops.size():
			if j != i and Geometry2D.is_point_in_polygon((loops[i] as PackedVector2Array)[0], loops[j]):
				depth += 1
		if depth % 2 == 0:
			outers.append(loops[i])
		else:
			holes.append(loops[i])
	var merged := true
	var guard := 0
	while merged and guard < 64:
		merged = false
		guard += 1
		for i: int in outers.size():
			for j: int in range(i + 1, outers.size()):
				if Geometry2D.intersect_polygons(outers[i], outers[j]).is_empty():
					continue
				var parts := Geometry2D.merge_polygons(outers[i], outers[j])
				var joined: Array[PackedVector2Array] = []
				for part: PackedVector2Array in parts:
					if Geometry2D.is_polygon_clockwise(part) != Geometry2D.is_polygon_clockwise(outers[i]) and parts.size() > 1:
						holes.append(part)
					else:
						joined.append(part)
				outers.remove_at(j)
				outers.remove_at(i)
				outers.append_array(joined)
				merged = true
				break
			if merged:
				break
	var out: Array = []
	out.append_array(outers)
	out.append_array(holes)
	return out


## One contour of a glyph as a polygon: its curves (TrueType quadratics, CFF cubics) in short
## straight pieces.
static func _flatten(points: PackedVector3Array, start: int, end: int) -> PackedVector2Array:
	var n := end - start + 1
	var out := PackedVector2Array()
	if n < 2:
		return out
	var on := TextServer.CONTOUR_CURVE_TAG_ON
	var cubic := TextServer.CONTOUR_CURVE_TAG_OFF_CUBIC
	var first := -1
	for i: int in n:
		if int(points[start + i].z) == on:
			first = i
			break
	var at := func(k: int) -> Vector3:
		return points[start + ((first + k) % n + n) % n]
	var cur: Vector2
	if first == -1:
		# Every point a control point: the contour starts between the first two.
		first = 0
		var p0: Vector3 = at.call(0)
		var p1: Vector3 = at.call(1)
		cur = (Vector2(p0.x, p0.y) + Vector2(p1.x, p1.y)) * 0.5
	else:
		var p: Vector3 = at.call(0)
		cur = Vector2(p.x, p.y)
	out.append(cur)
	var k := 1
	var guard := 0
	while k <= n and guard < n * 3:
		guard += 1
		var p: Vector3 = at.call(k)
		var tag := int(p.z)
		if tag == on:
			cur = Vector2(p.x, p.y)
			out.append(cur)
			k += 1
		elif tag == cubic:
			var c2: Vector3 = at.call(k + 1)
			var e3: Vector3 = at.call(k + 2)
			var c1v := Vector2(p.x, p.y)
			var c2v := Vector2(c2.x, c2.y)
			var e := Vector2(e3.x, e3.y)
			for s: int in range(1, 9):
				var t := s / 8.0
				var u := 1.0 - t
				out.append(cur * u * u * u + c1v * 3.0 * u * u * t + c2v * 3.0 * u * t * t + e * t * t * t)
			cur = e
			k += 3
		else:
			var ctrl := Vector2(p.x, p.y)
			var nxt: Vector3 = at.call(k + 1)
			var e: Vector2
			if int(nxt.z) == on:
				e = Vector2(nxt.x, nxt.y)
				k += 2
			else:
				e = (ctrl + Vector2(nxt.x, nxt.y)) * 0.5
				k += 1
			for s: int in range(1, 7):
				var t := s / 6.0
				out.append(cur.lerp(ctrl, t).lerp(ctrl.lerp(e, t), t))
			cur = e
	return out


## The edge of a layer of twill cut round these outlines `grow` px beyond them (less than none:
## inside them). Counters (the hole of an O) are outlines too: they shrink as the layer grows.
static func layer_edge(contours: Array[PackedVector2Array], grow: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for i: int in contours.size():
		var c := contours[i]
		var depth := 0
		for j: int in contours.size():
			if j != i and Geometry2D.is_point_in_polygon(c[0], contours[j]):
				depth += 1
		var d := grow if depth % 2 == 0 else -grow
		if absf(d) < 0.05:
			out.append(c)
			continue
		for piece: PackedVector2Array in Geometry2D.offset_polygon(c, d, Geometry2D.JOIN_ROUND):
			if piece.size() >= 3:
				out.append(piece)
	return out


## The pieces of a layer of twill cut round these outlines `grow` px beyond them: [polygon, true
## where it is a hole in the layer (a counter)].
static func layer_pieces(contours: Array[PackedVector2Array], grow: float) -> Array:
	var out: Array = []
	for i: int in contours.size():
		var c := contours[i]
		var depth := 0
		for j: int in contours.size():
			if j != i and Geometry2D.is_point_in_polygon(c[0], contours[j]):
				depth += 1
		var hole := depth % 2 == 1
		for piece: PackedVector2Array in Geometry2D.offset_polygon(c, -grow if hole else grow, Geometry2D.JOIN_ROUND):
			if piece.size() >= 3:
				out.append([piece, hole])
	return out


## The cut and the stitching of a word in twill at a size, from its baseline's left end (px):
## the outline's pieces ([polygon, hole]), the letters' stitching and the outline's (zigzags).
## Kept, by face, word, size and scale: a man's name and number come round again every few
## batters, and working them out anew each time held the game up as he came to the plate.
func _twill(face: Font, text: String, px: int) -> Array:
	var key := "%d|%s|%d|%d|%s" % [face.get_instance_id(), text, px, roundi(_scale), relief]
	var kept: Variant = _twill_cache.get(key)
	if kept != null:
		return kept
	var contours := text_contours(face, text, px)
	var pieces := layer_pieces(contours, _m(OUTLINE))
	var ink: Array[PackedVector2Array] = []
	var outer: Array[PackedVector2Array] = []
	if not relief:
		var step := maxf(_m(STITCH_STEP), 1.2)
		var wide := _m(STITCH_WIDE)
		for loop: PackedVector2Array in layer_edge(contours, -_m(STITCH_IN)):
			var z := zigzag_points(loop, step, wide)
			if z.size() > 3:
				ink.append(z)
		for loop: PackedVector2Array in layer_edge(contours, _m(OUTLINE - STITCH_IN)):
			var z := zigzag_points(loop, step, wide)
			if z.size() > 3:
				outer.append(z)
	if _twill_cache.size() > 400:
		_twill_cache.clear()
	var made := [pieces, ink, outer]
	_twill_cache[key] = made
	return made


static var _twill_cache: Dictionary = {}


## Works out ahead, behind the loading screen, what sewing these men's names and numbers on will
## take — their glyphs at the sizes they are sewn at, and the cut and stitching of their twill, at
## the painting's two sizes (colours and relief) — so that no batter's first time up holds the
## game while it is done. `pixels_per_metre`: the jersey painting's (SkinnedPuppet).
static func prewarm(style: UniformStyle, players: Array[Player], pixels_per_metre: float) -> void:
	var name_face := UniformFonts.face(style.name_face)
	var numbers := UniformFonts.face(style.numbers)
	var outlined := 2.0 * OUTLINE if style.outline.a > 0.0 else 0.0
	for relief_pass: bool in [false, true]:
		var art := UniformArt.new()
		art.style = style
		art.relief = relief_pass
		art._scale = pixels_per_metre * (0.5 if relief_pass else 1.0)
		for p: Player in players:
			if p.name != "":
				art._warm_letters(name_face, p.name, NAME_HEIGHT, NAME_GAP, 0.26)
			if p.number > 0:
				art._warm_word(numbers, str(p.number), BACK_NUMBER - outlined, 10.0)
				if style.front_number:
					art._warm_word(numbers, str(p.number), FRONT_NUMBER - outlined, 0.105)
		art.free()


## As _lettered sizes a word: its glyphs rendered and its twill worked out.
func _warm_word(face: Font, text: String, height_m: float, fit_m: float) -> void:
	var ratio := letter_ratio(face, text)
	var px := maxi(roundi(_m(height_m) / ratio), 4)
	var width := face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x
	if width > _m(fit_m):
		px = maxi(roundi(_m(height_m * _m(fit_m) / width) / ratio), 4)
	_twill(face, text, px)
	HudCanvas.warm(face, text, px)


## As _set_letters sizes a name: each letter's glyph rendered and its twill worked out.
func _warm_letters(face: Font, text: String, height_m: float, gap: float, fit_m: float) -> void:
	var ratio := letter_ratio(face, text)
	var px := maxi(roundi(_m(height_m) / ratio), 4)
	var total := 0.0
	for i: int in text.length():
		total += face.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x
	var space := (total / maxf(text.length(), 1.0)) * gap
	var span := total + space * (text.length() - 1)
	if span > _m(fit_m):
		space = maxf((_m(fit_m) - total) / maxf(text.length() - 1, 1.0), (total / maxf(text.length(), 1.0)) * 0.15)
		span = total + space * (text.length() - 1)
		if span > _m(fit_m):
			_warm_letters(face, text, height_m * _m(fit_m) / span, gap * 0.3, fit_m)
			return
	for i: int in text.length():
		_twill(face, text[i], px)
		HudCanvas.warm(face, text[i], px)


## The outline: a second layer of twill under the letters, cut `OUTLINE` beyond their edges
## (drawn from their outlines, so that it and its stitching agree to the millimetre). `xf`: the
## transform the word is drawn in.
func _outline_layer(face: Font, text: String, px: int, at: Vector2, edge: Color, xf: Transform2D) -> void:
	var pieces: Array = _twill(face, text, px)[0]
	draw_set_transform_matrix(xf * Transform2D(0.0, at))
	for want_hole: bool in [false, true]:
		var colour := _ink(style.jersey) if want_hole else _ink(edge, TWILL, 1.0)
		for piece: Array in pieces:
			if bool(piece[1]) != want_hole:
				continue
			var poly: PackedVector2Array = piece[0]
			draw_colored_polygon(poly, colour)
			var ring := poly.duplicate()
			ring.append(poly[0])
			draw_polyline(ring, colour, 1.0, true)
	draw_set_transform_matrix(xf)


## The stitching round a word set at `at` (its baseline's left end) in the current transform:
## a zigzag just inside each letter's edge, and one just inside its outline's.
func _stitch_letters(face: Font, text: String, px: int, at: Vector2, colour: Color, edge: Color, xf: Transform2D) -> void:
	if relief:
		return
	var twill := _twill(face, text, px)
	var width := maxf(_m(0.0005), 0.7)
	draw_set_transform_matrix(xf * Transform2D(0.0, at))
	for z: PackedVector2Array in twill[1]:
		draw_polyline(z, thread(colour), width, true)
	if edge.a > 0.0:
		for z: PackedVector2Array in twill[2]:
			draw_polyline(z, thread(edge), width, true)
	draw_set_transform_matrix(xf)


## A word or number with its capitals `height_m` tall (smaller if it would be wider than
## `fit_m`), centred on `centre` (px), turned by `slant`; edged in the style's second colour when
## it has one, and stitched. Returns its width (px).
func _lettered(face: Font, text: String, centre: Vector2, height_m: float, colour: Color, slant: float = 0.0, edge: Color = Color(0, 0, 0, 0), stitched: bool = true, fit_m: float = 10.0) -> float:
	var ratio := letter_ratio(face, text)
	var px := maxi(roundi(_m(height_m) / ratio), 4)
	var width := face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x
	if width > _m(fit_m):
		height_m *= _m(fit_m) / width
		px = maxi(roundi(_m(height_m) / ratio), 4)
		width = face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x
	var xf := Transform2D(slant, centre)
	draw_set_transform_matrix(xf)
	var at := Vector2(-width * 0.5, _m(height_m) * 0.5)
	var layers := 1.0 if stitched else 0.6
	if edge.a > 0.0:
		_outline_layer(face, text, px, at, edge, xf)
		layers += 1.0
	draw_string(face, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, _ink(colour, TWILL * layers, 1.0))
	if stitched:
		_stitch_letters(face, text, px, at, colour, edge, xf)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return width


## Letters one by one: `gap` (a share of a letter's width) between them, on an arc that rises in
## the middle (`radius_m` to the feet of the letters; 0, straight). Returns the width (px).
func _set_letters(face: Font, text: String, centre: Vector2, height_m: float, colour: Color, edge: Color, radius_m: float, gap: float, fit_m: float = 10.0) -> float:
	var ratio := letter_ratio(face, text)
	var px := maxi(roundi(_m(height_m) / ratio), 4)
	var widths: Array[float] = []
	var total := 0.0
	for i: int in text.length():
		var w := face.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x
		widths.append(w)
		total += w
	var space := (total / maxf(text.length(), 1.0)) * gap
	var span := total + space * (text.length() - 1)
	# Too wide for the back: the gaps close up first, then the letters shrink.
	if span > _m(fit_m):
		space = maxf((_m(fit_m) - total) / maxf(text.length() - 1, 1.0), (total / maxf(text.length(), 1.0)) * 0.15)
		span = total + space * (text.length() - 1)
		if span > _m(fit_m):
			return _set_letters(face, text, centre, height_m * _m(fit_m) / span, colour, edge, radius_m, gap * 0.3, fit_m)
	var straight := radius_m <= 0.0
	var radius := _m(maxf(radius_m, 0.01))
	var pivot := centre + Vector2(0.0, radius + _m(height_m) * 0.5)
	for pass_index: int in 3:
		if pass_index == 0 and edge.a <= 0.0:
			continue
		var run := -span * 0.5
		for i: int in text.length():
			var middle := run + widths[i] * 0.5
			var xf := Transform2D(0.0, centre + Vector2(middle, 0.0))
			if not straight:
				var angle := middle / radius
				xf = Transform2D(angle, pivot + Vector2(sin(angle), -cos(angle)) * radius)
			draw_set_transform_matrix(xf)
			var at := Vector2(-widths[i] * 0.5, _m(height_m) * 0.5 if straight else 0.0)
			if pass_index == 0:
				_outline_layer(face, text[i], px, at, edge, xf)
			elif pass_index == 1:
				draw_string(face, at, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, _ink(colour, TWILL * (2.0 if edge.a > 0.0 else 1.0), 1.0))
			else:
				_stitch_letters(face, text[i], px, at, colour, edge, xf)
			run += widths[i] + space
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return span


## The tail under a script word: from under its last letter back under its first, tapering.
func _tail(centre: Vector2, width: float, slant: float, colour: Color, edge: Color) -> void:
	var from := width * 0.5 - _m(0.012)
	var to := -width * 0.5 + _m(0.03)
	var drop := _m(WORD_HEIGHT) * 0.5 + _m(0.014)
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for i: int in 25:
		var f := i / 24.0
		var x := lerpf(to, from, f)
		# Bowed a little, thick under the end of the word and thinning to a point.
		var y := drop + _m(0.012) * sin(f * PI) * 0.6 - _m(0.004) * f
		var thick := _m(0.003 + 0.016 * pow(f, 0.75))
		upper.append(Vector2(x, y))
		lower.append(Vector2(x, y + thick))
	lower.reverse()
	var shape := upper + lower
	draw_set_transform(centre, slant, Vector2.ONE)
	if edge.a > 0.0:
		var closed := shape.duplicate()
		closed.append(shape[0])
		draw_polyline(closed, _ink(edge, TWILL, 1.0), _m(OUTLINE) * 2.0, true)
	draw_colored_polygon(shape, _ink(colour, TWILL * (2.0 if edge.a > 0.0 else 1.0), 1.0))
	for loop: PackedVector2Array in layer_edge([shape] as Array[PackedVector2Array], -_m(STITCH_IN)):
		_zigzag(loop, thread(colour))
	if edge.a > 0.0:
		for loop: PackedVector2Array in layer_edge([shape] as Array[PackedVector2Array], _m(OUTLINE - STITCH_IN)):
			_zigzag(loop, thread(edge))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _rounded(rect: Rect2, radius: float, colour: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(roundi(radius))
	box.anti_aliasing = true
	draw_style_box(box, rect)


## A rounded rectangle's outline (px), for stitching round it.
static func _rounded_loop(rect: Rect2, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var corners := [rect.position + Vector2(rect.size.x - r, r), rect.end - Vector2(r, r), Vector2(rect.position.x + r, rect.end.y - r), rect.position + Vector2(r, r)]
	for c: int in 4:
		for s: int in 7:
			var angle := -PI * 0.5 + (c + s / 6.0) * PI * 0.5
			out.append((corners[c] as Vector2) + Vector2(cos(angle), sin(angle)) * r)
	return out


# --- Following the model ------------------------------------------------------------------------

## A point of the garment's UV map where it lands in this painting.
func _at_uv(uv: Vector2) -> Vector2:
	var p := uv * size
	if mirrored:
		var half := size.x * 0.5
		p.x = half - p.x if p.x < half else half * 3.0 - p.x
	return p


func _side_uv(side: Vector2) -> Vector2:
	var d := side * size
	if mirrored:
		d.x = -d.x
	return d.normalized()


## The seams where the sleeves are set in (a groove, a row of stitching on the body's side) and
## the hems at the sleeves' ends (two rows of stitching, a finger's breadth in).
func _sewn_jersey(with_hems: bool = true) -> void:
	var groove := style.jersey.darkened(0.1) if style.jersey.get_luminance() > 0.5 else style.jersey.darkened(0.3)
	var stitch := thread(style.jersey)
	for i: int in seams.size() / 2:
		var a := _at_uv(seams[i * 2])
		var b := _at_uv(seams[i * 2 + 1])
		var side := _side_uv(seam_sides[i])
		draw_line(a, b, _ink(groove, -0.0006), maxf(_m(0.0014), 1.0), true)
		_stitch_row(PackedVector2Array([a + side * _m(0.0045), b + side * _m(0.0045)]), stitch)
	for i: int in hems.size() / 2 if with_hems else 0:
		var a := _at_uv(hems[i * 2])
		var b := _at_uv(hems[i * 2 + 1])
		var side := _side_uv(hem_sides[i])
		for inset: float in [0.017, 0.023] as Array[float]:
			_stitch_row(PackedVector2Array([a + side * _m(inset), b + side * _m(inset)]), stitch)


func _draw_jersey(half_px: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), _ink(style.jersey))
	if style.official:
		if not relief:
			_draw_polo(half_px)
		return
	if style.jersey_pinstripes and not stripes_on_wrap and not relief:
		_stripes(style.pinstripe)
	var numbers := UniformFonts.face(style.numbers)
	var front := half_px * 0.5
	var back := half_px * 1.5
	_sewn_jersey()
	_sleeve_trim(half_px)

	# The front: the placket from the point of the V down — a strip 3.2 cm wide, its edges sewn
	# down with a row of stitching each side, the button side lapped over the other (a thin
	# shadow down its edge) — the piping either side of it, and the buttons.
	var strip := _m(0.016)
	var top := _m(neck_point - 0.01)
	var light := style.jersey.get_luminance() > 0.5
	var seam := style.jersey.darkened(0.12 if light else 0.3)
	var lap := style.jersey.darkened(0.2 if light else 0.4)
	var stitch := thread(style.jersey)
	for side: float in [-1.0, 1.0] as Array[float]:
		var x := front + side * strip
		draw_line(Vector2(x, top), Vector2(x, size.y), _ink(seam if side < 0.0 else lap, -0.0005), maxf(_m(0.0014), 1.0), true)
		_stitch_row(PackedVector2Array([Vector2(x - side * _m(0.004), top + _m(0.006)), Vector2(x - side * _m(0.004), size.y)]), stitch)
		if style.piping:
			var px := front + side * (strip + _m(0.006))
			draw_line(Vector2(px, top - _m(0.02)), Vector2(px, size.y), _ink(style.trim, 0.0008), _m(PIPING))
	var button := Color(0.95, 0.95, 0.93) if light else style.jersey.lightened(0.22)
	var y := neck_point + 0.03
	while _m(y) < size.y - _m(0.03):
		_button(Vector2(front, _m(y)), button)
		y += 0.09

	# The word across the chest (the club's company name small over it, letter-spaced), and the
	# small number under it on the wearer's left.
	var word_at := Vector2(front, _m(chest - 0.05))
	var word_face := UniformFonts.face(&"slab" if style.lettering == &"slab" else &"block")
	if style.wordmark != "":
		if style.lettering == &"script":
			var face := UniformFonts.face(style.script_face)
			var slant := -0.1
			var width := _lettered(face, style.wordmark, word_at, WORD_HEIGHT, style.ink, slant, style.outline, true, WORD_WIDE)
			if style.tail:
				_tail(word_at, width, slant, style.ink, style.outline)
			if style.over_word != "":
				# Over the start of the word, clear of the placket.
				_set_letters(word_face, style.over_word, word_at + Vector2(-width * 0.27, -_m(0.066)), 0.022, style.ink, Color(0, 0, 0, 0), 0.0, 0.32, 0.1)
		elif style.arch:
			_set_letters(word_face, style.wordmark, word_at, WORD_HEIGHT * 0.82, style.ink, style.outline, 0.42, 0.06, WORD_WIDE)
		else:
			_lettered(word_face, style.wordmark, word_at, WORD_HEIGHT * 0.82, style.ink, 0.0, style.outline, true, WORD_WIDE)
	var outlined := 2.0 * OUTLINE if style.outline.a > 0.0 else 0.0
	if style.number > 0 and style.front_number:
		# Under the word on the wearer's left, clear of the placket and short of the sleeve.
		_lettered(numbers, str(style.number), Vector2(front + _m(0.082), _m(chest + 0.095)), FRONT_NUMBER - outlined, style.ink, 0.0, style.outline, true, 0.105)
	# Sponsors' patches high on the wearer's right chest and under the word; the maker's small
	# mark on his left by the collar.
	if not style.chest_sponsor.is_empty():
		_sponsor(style.chest_sponsor, Vector2(front - _m(0.1), _m(neck_point - (0.036 if style.over_word != "" else 0.022))), 0.0, 0.075, 0.026)
	if not style.belly_sponsor.is_empty():
		_sponsor(style.belly_sponsor, Vector2(front - _m(0.09), _m(chest + 0.1)), 0.0, 0.075, 0.026)
	_maker(Vector2(front + _m(0.09), _m(neck_point - 0.005)))

	# The back: the name (in Korean, set wide, as KBO names are) over a large number.
	if style.player_name != "":
		var name_face := UniformFonts.face(style.name_face)
		var name_at := Vector2(back, _m(0.13))
		_set_letters(name_face, style.player_name, name_at, NAME_HEIGHT, style.ink, style.outline, 0.9 if style.name_arch else 0.0, NAME_GAP, 0.26)
	if style.number > 0:
		_lettered(numbers, str(style.number), Vector2(back, _m(0.29)), BACK_NUMBER - 2.0 * OUTLINE * float(style.outline.a > 0.0), style.ink, 0.0, style.outline)


## A shirt button (12 mm): its rim, its dished face and four holes, sewn on with a cross.
func _button(at: Vector2, colour: Color) -> void:
	var r := _m(0.006)
	if relief:
		draw_circle(at, r, _ink(colour, 0.0014))
		draw_circle(at, r * 0.7, _ink(colour, 0.0011))
		return
	draw_circle(at + Vector2(0.0, _m(0.0008)), r * 1.08, colour.darkened(0.45))
	draw_circle(at, r, colour.darkened(0.08))
	draw_circle(at, r * 0.78, colour)
	draw_circle(at - Vector2(r, r) * 0.25, r * 0.35, colour.lightened(0.35))
	var hole := r * 0.26
	for d: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)] as Array[Vector2]:
		draw_circle(at + d * hole, maxf(r * 0.11, 0.5), colour.darkened(0.55))
	draw_line(at + Vector2(-hole, -hole), at + Vector2(hole, hole), thread(colour), maxf(r * 0.1, 0.6), true)
	draw_line(at + Vector2(hole, -hole), at + Vector2(-hole, hole), thread(colour), maxf(r * 0.1, 0.6), true)


## The maker's mark, embroidered small by the collar (made up for the game: two arcs facing like
## a ball's seams).
func _maker(at: Vector2) -> void:
	var ink := style.ink if style.ink != style.jersey else style.trim
	var r := _m(0.0085)
	draw_circle(at, r, _ink(ink, 0.0006))
	if relief:
		return
	# The ball's seams, cut out of it in the cloth's colour.
	for side: float in [-1.0, 1.0] as Array[float]:
		var arc := PackedVector2Array()
		for i: int in 11:
			var angle := lerpf(-1.1, 1.1, i / 10.0)
			arc.append(at + Vector2(side * (r * 1.55 - cos(angle) * r * 1.05), sin(angle) * r * 0.95))
		draw_polyline(arc, style.jersey, maxf(_m(0.0012), 1.0), true)


## An umpire's polo shirt: a short buttoned opening under the collar, a pocket on the wearer's
## left chest with the league's badge over it, the badge on one sleeve and his number on the
## other, each sleeve finished with a ribbed cuff.
func _draw_polo(half_px: float) -> void:
	var front := half_px * 0.5
	var seam := style.jersey.lightened(0.09)
	var thin := maxf(_m(0.0014), 1.0)
	# The opening: a strip from the collar to a hand below the point of the V, two buttons.
	var strip := _m(0.017)
	var top := _m(neck_point - 0.03)
	var foot := _m(neck_point + 0.085)
	draw_rect(Rect2(front - strip, top, strip * 2.0, foot - top), style.jersey.lightened(0.03))
	for x: float in [front - strip, front + strip] as Array[float]:
		draw_line(Vector2(x, top), Vector2(x, foot), seam, thin)
	draw_line(Vector2(front - strip, foot), Vector2(front + strip, foot), seam, thin)
	for y: float in [neck_point + 0.012, neck_point + 0.058] as Array[float]:
		draw_circle(Vector2(front, _m(y)), _m(0.0055), Color(0.2, 0.2, 0.22))
		draw_circle(Vector2(front, _m(y)), _m(0.0042), Color(0.1, 0.1, 0.12))
	# The pocket (a stitched outline, its foot coming to a shallow point) and the badge.
	var pocket := Rect2(front + _m(0.05), _m(chest - 0.035), _m(0.1), _m(0.105))
	var outline := PackedVector2Array([pocket.position, Vector2(pocket.end.x, pocket.position.y), pocket.end - Vector2(0.0, _m(0.012)),
		Vector2(pocket.get_center().x, pocket.end.y), Vector2(pocket.position.x, pocket.end.y - _m(0.012)), pocket.position])
	draw_polyline(outline, seam, thin * 1.4, true)
	_badge(Vector2(pocket.get_center().x, pocket.position.y - _m(0.03)), 0.036, 0.0)
	# Sleeves: a ribbed cuff, the league's badge on the wearer's left, his number on his right.
	for i: int in sleeves.size():
		var sleeve := sleeves[i]
		var along: Vector2 = sleeve["along"]
		for half: int in 2:
			var flip := 1.0 if half == 0 else -1.0
			var origin := Vector2(half_px * half, 0.0) if half == 0 else Vector2(half_px * 2.0, 0.0)
			var shoulder := origin + Vector2(_m(float(sleeve["shoulder"].x)) * flip, _m(float(sleeve["shoulder"].y)))
			var dir := Vector2(along.x * flip, along.y)
			var side := Vector2(-dir.y, dir.x)
			var hem := shoulder + dir * _m(float(sleeve["hem"]))
			var reach := side * _m(0.085)
			draw_colored_polygon(PackedVector2Array([hem - reach, hem + reach, hem - dir * _m(0.022) + reach, hem - dir * _m(0.022) - reach]), style.jersey.lightened(0.05))
			if half != 0:
				continue
			var spot := shoulder + dir * _m(float(sleeve["hem"]) * 0.52) + Vector2(-along.y, along.x) * _m(0.02) * (-1.0 if i == 0 else 1.0)
			var turn := dir.angle() - PI * 0.5
			if i == 0:
				_badge(spot, 0.04, turn)
			elif style.number > 0:
				_lettered(UniformFonts.face(&"block"), str(style.number), spot, 0.052, style.ink, turn)


## The league's badge: a shield with its initials.
func _badge(centre: Vector2, height_m: float, turn: float) -> void:
	var h := _m(height_m)
	var w := h * 0.82
	draw_set_transform(centre, turn, Vector2.ONE)
	var shield := PackedVector2Array([Vector2(-w * 0.5, -h * 0.5), Vector2(w * 0.5, -h * 0.5), Vector2(w * 0.5, h * 0.12), Vector2(0.0, h * 0.5), Vector2(-w * 0.5, h * 0.12)])
	draw_colored_polygon(shield, Color(0.93, 0.93, 0.94))
	var inner := PackedVector2Array()
	for p: Vector2 in shield:
		inner.append(p * 0.84)
	draw_colored_polygon(inner, Color(0.1, 0.16, 0.38))
	draw_rect(Rect2(-w * 0.42, -h * 0.42, w * 0.84, h * 0.16), Color(0.75, 0.12, 0.14))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_lettered(UiTheme.numeric(false, true), UniformStyle.LEAGUE, centre + Vector2(0.0, h * 0.02).rotated(turn), height_m * 0.26, Color(0.96, 0.96, 0.96), turn, Color(0, 0, 0, 0), false)


## Bands or piping at the ends of the sleeves (along the hems, from the model, when the painter
## has them), the club's patch on the wearer's left sleeve with a sponsor's under it, and
## sponsors' patches on his right (on the front of each, which is what the texture's front half covers).
func _sleeve_trim(half_px: float) -> void:
	var bands: Array[Vector2] = []
	if style.sleeve_bands == 1:
		bands.append(Vector2(0.004, 0.03))
	elif style.sleeve_bands == 2:
		bands.append(Vector2(0.004, 0.012))
		bands.append(Vector2(0.022, 0.012))
	elif style.piping:
		bands.append(Vector2(0.0, PIPING * 1.6))
	var along_hems := hems.size() >= 2
	if along_hems:
		for i: int in hems.size() / 2:
			var a := _at_uv(hems[i * 2])
			var b := _at_uv(hems[i * 2 + 1])
			var side := _side_uv(hem_sides[i])
			for band: Vector2 in bands:
				var near := side * _m(band.x)
				var far := side * _m(band.x + band.y)
				# (A little past each end, so the pieces meet without a gap.)
				var run := (b - a).normalized() * 0.6
				draw_colored_polygon(PackedVector2Array([a + near - run, b + near + run, b + far + run, a + far - run]), _ink(style.trim, 0.0004))
				# Each band sewn down along both its edges.
				for at_edge: Vector2 in [near + side * _m(0.0015), far - side * _m(0.0015)] as Array[Vector2]:
					_stitch_row(PackedVector2Array([a + at_edge, b + at_edge]), thread(style.trim))
	for i: int in sleeves.size():
		var sleeve := sleeves[i]
		var along: Vector2 = sleeve["along"]
		var across := Vector2(-along.y, along.x)
		for half: int in 2:
			# The back half is the front's mirror image.
			var flip := 1.0 if half == 0 else -1.0
			var origin := Vector2(half_px * half, 0.0) if half == 0 else Vector2(half_px * 2.0, 0.0)
			var shoulder := origin + Vector2(_m(float(sleeve["shoulder"].x)) * flip, _m(float(sleeve["shoulder"].y)))
			var dir := Vector2(along.x * flip, along.y)
			var side := Vector2(across.x * flip, across.y)
			var hem := shoulder + dir * _m(float(sleeve["hem"]))
			if not along_hems:
				for band: Vector2 in bands:
					var a := hem - dir * _m(band.x)
					var b := hem - dir * _m(band.x + band.y)
					# Across the sleeve and no further (the ribs are a hand's breadth beyond it).
					var reach := side * _m(0.085)
					draw_colored_polygon(PackedVector2Array([a - reach, a + reach, b + reach, b - reach]), _ink(style.trim, 0.0004))
			if half != 0:
				continue
			var turn := dir.angle() - PI * 0.5
			var outward := side * (-1.0 if i == 0 else 1.0)
			# Wearer's left arm (the first): the club's round patch, a sponsor's under it. His
			# right: one sponsor's patch, or two stacked.
			if i == 0:
				var spot := shoulder + dir * _m(float(sleeve["hem"]) * 0.42) + outward * _m(0.022)
				if style.patch != "":
					_club_patch(spot, turn)
				if not style.left_sleeve_sponsor.is_empty():
					_sponsor(style.left_sleeve_sponsor, spot + dir * _m(0.06), turn, 0.08, 0.03)
			elif not style.sleeve_sponsor.is_empty():
				var stacked := not style.sleeve_sponsor_2.is_empty()
				var spot := shoulder + dir * _m(float(sleeve["hem"]) * (0.4 if stacked else 0.55)) + outward * _m(0.022)
				_sponsor(style.sleeve_sponsor, spot, turn, 0.085, 0.034)
				if stacked:
					_sponsor(style.sleeve_sponsor_2, spot + dir * _m(0.041), turn, 0.085, 0.034)


## The club's round patch: a corded ring in the trim colour, the cap's letter in the middle, a
## star either side of it.
func _club_patch(at: Vector2, turn: float) -> void:
	var field := style.jersey.lerp(Color.WHITE, 0.3) if style.trim.get_luminance() < 0.5 else style.jersey.darkened(0.6)
	var r := _m(0.035)
	draw_circle(at, r, _ink(style.trim, 0.0014))
	draw_circle(at, r * 0.8, _ink(field, 0.0009))
	var ring := PackedVector2Array()
	for i: int in 48:
		ring.append(at + Vector2.from_angle(TAU * i / 48.0) * r * 0.93)
	_zigzag(ring, thread(style.trim))
	_lettered(cap_font(style), style.patch, at, 0.026, style.trim, turn, Color(0, 0, 0, 0), false)
	if relief:
		return
	for side: float in [-1.0, 1.0] as Array[float]:
		var c := at + Vector2(side * r * 0.62, 0.0).rotated(turn)
		var star := PackedVector2Array()
		for k: int in 10:
			var rad := r * (0.12 if k % 2 == 0 else 0.05)
			star.append(c + Vector2.from_angle(-PI * 0.5 + k * PI / 5.0 + turn) * rad)
		draw_colored_polygon(star, style.trim)


## A sponsor's patch as KBO jerseys wear them: its Korean name embroidered in white on black (on
## a dark jersey, on a darker shade of it), a corded white edge round it.
func _sponsor(sponsor: Dictionary, centre: Vector2, turn: float, width_m: float, height_m: float) -> void:
	var light := style.jersey.get_luminance() > 0.5
	var bg := Color(0.07, 0.07, 0.08) if light else style.jersey.darkened(0.45)
	var fg := Color(0.95, 0.95, 0.94)
	draw_set_transform(centre, turn, Vector2.ONE)
	var box := Rect2(Vector2(-_m(width_m), -_m(height_m)) * 0.5, Vector2(_m(width_m), _m(height_m)))
	var radius := _m(0.004)
	_rounded(box, radius, _ink(fg, 0.0014))
	_rounded(box.grow(-_m(0.0018)), radius * 0.6, _ink(bg, 0.0009))
	_zigzag(_rounded_loop(box.grow(-_m(0.0009)), radius), Color(0.8, 0.8, 0.8))
	var faces := {"heavy": &"name", "square": &"name_square"}
	var face := UniformFonts.face(faces.get(str(sponsor.get("face", "")), &"name_gothic"))
	var words := str(sponsor.get("name", sponsor.get("latin", "")))
	var px := maxi(roundi(_m(height_m) * 0.58), 4)
	var width := face.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x
	if width > box.size.x * 0.84:
		px = maxi(roundi(px * box.size.x * 0.84 / width), 4)
		width = face.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x
	draw_string(face, Vector2(-width * 0.5, px * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, _ink(fg, 0.0013))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_pants(half_px: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), _ink(style.pants))
	if style.pants_pinstripes and not stripes_on_wrap and not relief:
		_stripes(style.pinstripe)
	# (The piping down the sides is a strip of its own on the model, "PantsStripe": painted
	# here, at the edges of the front and back views, it landed on whatever stood furthest out.)
	var seam := style.pants.darkened(0.14 if style.pants.get_luminance() > 0.5 else 0.3)
	var stitch := thread(style.pants)
	for half: int in 2:
		var x0 := half_px * half
		# Belt loops round the waistband, each sewn down at both ends.
		for f: float in [0.18, 0.38, 0.62, 0.82] as Array[float]:
			var loop := Rect2(x0 + half_px * f - _m(0.006), 0.0, _m(0.012), _m(0.042))
			draw_rect(loop, _ink(style.pants.darkened(0.08), 0.0012))
			draw_line(Vector2(loop.position.x, loop.end.y - _m(0.004)), Vector2(loop.end.x, loop.end.y - _m(0.004)), stitch, maxf(_m(0.0008), 0.8))
	# The fly in front: its edge, and the J of stitching that holds its flap down.
	var front := half_px * 0.5
	draw_line(Vector2(front, _m(0.045)), Vector2(front, _m(0.19)), _ink(seam, -0.0005), maxf(_m(0.0015), 1.0), true)
	var j := PackedVector2Array()
	for i: int in 13:
		var t := i / 12.0
		if t < 0.7:
			j.append(Vector2(front + _m(0.032), _m(lerpf(0.05, 0.165, t / 0.7))))
		else:
			var angle := (t - 0.7) / 0.3 * PI * 0.5
			j.append(Vector2(front + _m(0.032) * cos(angle), _m(0.165) + _m(0.025) * sin(angle)))
	_stitch_row(j, stitch)
	# The two hip pockets behind: a welt, sewn round, a button under it.
	var back := half_px * 1.5
	for side: float in [-1.0, 1.0] as Array[float]:
		var pocket := Rect2(back + side * _m(0.085) - _m(0.065), _m(0.105), _m(0.13), _m(0.012))
		draw_rect(pocket, _ink(style.pants.darkened(0.05), 0.0007))
		draw_line(pocket.position + Vector2(0.0, pocket.size.y * 0.5), pocket.position + Vector2(pocket.size.x, pocket.size.y * 0.5), _ink(seam, -0.0006), maxf(_m(0.0015), 1.0), true)
		_stitch_row(_rounded_loop(pocket.grow(_m(0.003)), _m(0.002)), stitch, true)
		_button(Vector2(pocket.get_center().x, pocket.end.y + _m(0.014)), style.pants.darkened(0.06))
	# The hems at the ankles, from the model.
	for i: int in hems.size() / 2:
		var a := _at_uv(hems[i * 2])
		var b := _at_uv(hems[i * 2 + 1])
		var side := _side_uv(hem_sides[i])
		_stitch_row(PackedVector2Array([a + side * _m(0.025), b + side * _m(0.025)]), stitch)
