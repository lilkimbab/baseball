class_name HudCanvas
extends Control
## Base for the HUD layers: everything is drawn in units of a 1920 x 1080 screen and scaled
## to the window, so 720p and 1080p show the same layout. Positions projected
## from the 3D scene come in screen pixels; `from_screen` turns them into HUD units.

## The broadcast's own plates (the inning and the count, the play-by-play, its tags): their
## colours. The user, 2026-11-23: "the red that shows everywhere looks odd — are these the
## right colours for a game?"). Graphite with a gold line by default: neutral, as broadcasts
## keep their own graphics, so that the clubs' colours (red ones too) stand on it; red and
## navy kept for comparison (`--hud-style` in the capture tools). Each: the top, the foot, a
## line along the top (none when clear), the ink on a white tab.
const STYLES := {
	&"red": [Color(0.86, 0.16, 0.2), Color(0.42, 0.04, 0.09), Color(1.0, 1.0, 1.0, 0.0), Color(0.55, 0.05, 0.09)],
	&"graphite": [Color(0.2, 0.21, 0.24), Color(0.055, 0.06, 0.075), Color(0.98, 0.78, 0.3), Color(0.1, 0.11, 0.13)],
	&"navy": [Color(0.11, 0.2, 0.38), Color(0.03, 0.065, 0.15), Color(0.98, 0.78, 0.3), Color(0.06, 0.12, 0.26)],
}
static var style := &"graphite"


static func style_colour(i: int) -> Color:
	return (STYLES.get(style, STYLES[&"red"]) as Array)[i]


## The look of the match's broadcast graphics. The user, 2026-11-30: "the in-game UI and its fonts
## read as AI-made, not as a real game"; three looks were set side by side in the game (a KBO
## television bug, a console game's HUD after 2K14, a compact streaming block) and the user took
## the console game's for how easily it reads:
##   &"game"     a slim bar at the top centre with the bases and the count against its left end,
##               one thin strip at the foot with the pitcher and the batter, the pitch tracking
##               box at the right; flat plates, NEXON Football Gothic (GameHud,
##               match/hud/looks/)
##   &"classic"  the score bug and the bottom bar of 2026-11-23 (Scorebug, BottomBar,
##               PitchTrack), kept to compare against (`--hud-look classic` in match_shots)
static var look := &"game"

## Each look's faces: [text, bold, heavy] for Korean, [figures, figures heavy] and the weight a
## variable figures face is set to (0: a fixed face).
const LOOK_FACES := {
	&"game": [["res://ui/fonts/football/NEXONFootballGothic-L.otf", "res://ui/fonts/football/NEXONFootballGothic-B.otf", "res://ui/fonts/football/NEXONFootballGothic-B.otf"], ["res://ui/fonts/football/NEXONFootballGothic-B.otf", "res://ui/fonts/football/NEXONFootballGothic-B.otf"], 0],
}
static var _look_fonts: Dictionary = {}


## The HUD's Korean face at a weight (500 or less: text; 800 and more: heavy; between: bold).
static func hud_face(weight: int = 600) -> Font:
	if not LOOK_FACES.has(look):
		return UiTheme.face(&"broadcast", weight)
	var i := 0 if weight <= 500 else (2 if weight >= 800 else 1)
	return _look_font("%s:k%d" % [look, i], str((LOOK_FACES[look][0] as Array)[i]), 0)


## The HUD's figures (scores, speeds, counts).
static func hud_figures(heavy: bool = true, slanted: bool = false) -> Font:
	if not LOOK_FACES.has(look):
		return UiTheme.numeric(slanted, heavy)
	var spec: Array = LOOK_FACES[look]
	var w := int(spec[2])
	return _look_font("%s:f%d" % [look, int(heavy)], str((spec[1] as Array)[int(heavy)]), w + (100 if heavy and w > 0 else 0))


static func _look_font(key: String, path: String, weight: int) -> Font:
	if _look_fonts.has(key):
		return _look_fonts[key]
	var base := load(path) as Font if ResourceLoader.exists(path) else null
	var out: Font = UiTheme.font(700)
	if base != null:
		var v := FontVariation.new()
		v.base_font = base
		if weight > 0:
			v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		v.fallbacks = [UiTheme.font(700)]
		out = v
	_look_fonts[key] = out
	return out


## Screen pixels per HUD unit, and the window's size in HUD units.
var k := 1.0
var view := Vector2(1920.0, 1080.0)


## Each layer draws itself in `_draw_hud` (timed here for tools/perf_probe.gd --sections).
func _draw() -> void:
	var t := FrameProbe.now()
	_draw_hud()
	if FrameProbe.enabled:
		FrameProbe.add(StringName("hud " + str((get_script() as Script).get_global_name())), t)


func _draw_hud() -> void:
	pass


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Call first in _draw().
func begin() -> void:
	k = UiTheme.scale_for(size.y)
	view = size / k
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))


func from_screen(p: Vector2) -> Vector2:
	return p / k


## Shaped lines kept between frames (the user, 2026-11-23: "the game stutters a little"). The HUD
## is redrawn every frame and a font keeps only a few dozen shaped strings, so its Korean was
## shaped again every frame: a manager's game ran at 42 fps with 70 ms hitches, and at 69 fps
## with the HUD hidden. Each string is shaped once per face and size into a TextLine and drawn
## from it (cleared when LINES_MOST pile up).
static var _lines: Dictionary = {}
const LINES_MOST := 4000


static func shaped(f: Font, line: String, font_size: int) -> TextLine:
	var key := "%d|%d|%s" % [f.get_instance_id(), font_size, line]
	var t: TextLine = _lines.get(key)
	if t == null:
		if _lines.size() >= LINES_MOST:
			_lines.clear()
		t = TextLine.new()
		t.add_string(line, f, font_size)
		_lines[key] = t
	return t


## Renders a line's glyphs into its font's cache now (behind the loading screen), so the frame it
## is first drawn in is not held up rasterising them: the broadcast's first cards, their names
## and a 220-point number, took 20 to 230 ms the first time (2026-12-02).
static func warm(f: Font, line: String, font_size: int, outline: int = 0) -> void:
	if line == "" or f == null:
		return
	var server := TextServerManager.get_primary_interface()
	for g: Dictionary in server.shaped_text_get_glyphs(shaped(f, line, font_size).get_rid()):
		var rid: RID = g["font_rid"]
		if not rid.is_valid():
			continue
		server.font_render_glyph(rid, Vector2i(int(g["font_size"]), 0), int(g["index"]))
		if outline > 0:
			server.font_render_glyph(rid, Vector2i(int(g["font_size"]), outline), int(g["index"]))


## Draws a shaped line as draw_string would (`at` on the baseline, aligned within `width`), with
## an outline under it when `outline` > 0.
func line_at(f: Font, at: Vector2, line: String, align: HorizontalAlignment, width: float, font_size: int, color: Color, outline: int = 0, outline_color: Color = Color.BLACK) -> void:
	if line == "":
		return
	var t := shaped(f, line, font_size)
	var x := at.x
	if width > 0.0:
		if align == HORIZONTAL_ALIGNMENT_CENTER:
			x += (width - t.get_line_width()) * 0.5
		elif align == HORIZONTAL_ALIGNMENT_RIGHT:
			x += width - t.get_line_width()
	var top := Vector2(x, at.y - t.get_line_ascent())
	if outline > 0 and outline_color.a > 0.0:
		t.draw_outline(get_canvas_item(), top, outline, outline_color)
	t.draw(get_canvas_item(), top, color)


## Text of the broadcast graphics (the score bug, the bars, the panels): the television face.
func text(at: Vector2, line: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, weight: int = 600) -> void:
	line_at(HudCanvas.hud_face(weight), at, line, align, width, font_size, color, _edge_size(color), _edge_of(color))


## Whether this layer's text gets a dark edge. Over the field (the duel's marks, the play's
## markers) it does; on the flat plates of the chosen look it does not, as a broadcast's and a
## game's lettering has none (the classic look edged everything). A dark ink (a rating's black
## tier) keeps its light edge everywhere.
func edged() -> bool:
	return look == &"classic"


func _edge_size(color: Color) -> int:
	return 4 if edged() or UiTheme.ink_edge(color).a > 0.0 else 0


func _edge_of(color: Color) -> Color:
	var edge := UiTheme.ink_edge(color)
	return edge if edge.a > 0.0 else Color(UiTheme.SHADOW, UiTheme.SHADOW.a * color.a)


func text_width(line: String, font_size: int, weight: int = 600) -> float:
	return shaped(HudCanvas.hud_face(weight), line, font_size).get_line_width()


## A figure or Latin capitals (a speed, a count, a score): the condensed face.
func figure(at: Vector2, line: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, slanted: bool = false) -> void:
	line_at(HudCanvas.hud_figures(true, slanted), at, line, align, width, font_size, color, _edge_size(color), _edge_of(color))


## What is shouted (an umpire's call, a judgment): the heavy face, with a dark edge.
func shout(at: Vector2, line: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var f := UiTheme.face(&"impact") if look == &"classic" else HudCanvas.hud_face(800)
	line_at(f, at, line, align, width, font_size, color, maxi(font_size / 6, 4), Color(0.03, 0.03, 0.05, 0.9 * color.a))


## A plate of the menus (docs/04 section 5) drawn with plain draw calls (no shader, so a dozen
## on screen cost nothing): graphite, lighter at the top, the top-left and bottom-right
## corners cut on the slant, a hairline edge with a light line along the top, a soft shadow.
func panel(rect: Rect2, color: Color = UiTheme.PANEL, cut: float = 10.0) -> void:
	if look != &"classic":
		# Flat, square, no edge or shadow (the chosen look's plates).
		draw_rect(rect, Color(color.darkened(0.3), clampf(color.a * 1.06, 0.0, 1.0)))
		return
	var shape := plate_shape(rect, cut)
	var shadow := PackedVector2Array()
	for p: Vector2 in shape:
		shadow.append(p + Vector2(0.0, 5.0))
	draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.3 * color.a))
	var top := Color(color.lightened(0.07), color.a)
	var foot := Color(color.darkened(0.3), minf(color.a + 0.04, 1.0))
	var shades := PackedColorArray()
	for p: Vector2 in shape:
		shades.append(top.lerp(foot, (p.y - rect.position.y) / maxf(rect.size.y, 1.0)))
	draw_polygon(shape, shades)
	var edge := shape.duplicate()
	edge.append(shape[0])
	draw_polyline(edge, Color(1.0, 1.0, 1.0, 0.12 * color.a), 1.2, true)
	draw_line(shape[0] + Vector2(0.0, 1.5), Vector2(rect.end.x - 1.0, rect.position.y + 1.5), Color(1.0, 1.0, 1.0, 0.08 * color.a), 1.0)


## The outline of a plate: a rectangle with its top-left and bottom-right corners cut off.
static func plate_shape(rect: Rect2, cut: float) -> PackedVector2Array:
	var c := minf(cut, minf(rect.size.x, rect.size.y) * 0.4)
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([Vector2(a.x + c, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y - c), Vector2(b.x - c, b.y), Vector2(a.x, b.y), Vector2(a.x, a.y + c)])


## A club's colour as the HUD shows it on graphite: its main colour, lifted when it is so
## dark (a navy, a black) that it would vanish into the plate.
static func club_colour(club: Team) -> Color:
	if club == null:
		return Color(0.4, 0.42, 0.48)
	var c := club.primary
	var light := c.get_luminance()
	if light < 0.2:
		c = c.lerp(Color.WHITE, clampf((0.2 - light) * 2.2, 0.0, 0.45))
	return c


## A plate in a club's colours (the user, 2026-11-23: "less black, more colour — as a KBO
## broadcast, 2K14 and The Show have it"): the club's colour from bright at the left to deep at
## the right, a gloss along the top, a slanted stripe of its second colour, its emblem large and
## faint behind, the plate's cut corners and shadow. Text on it stays white.
## `watermark`: the club's emblem faint behind the plate's right end (on a tall plate).
func team_plate(rect: Rect2, club: Team, cut: float = 12.0, alpha: float = 0.96, watermark: bool = true) -> void:
	if look != &"classic":
		# The club's colour flat, a line of its second colour at the foot.
		draw_rect(rect, Color(BroadcastHud.block(club), alpha))
		draw_rect(Rect2(Vector2(rect.position.x, rect.end.y - 3.0), Vector2(rect.size.x, 3.0)), Color(BroadcastHud.trim(club), 0.9 * alpha))
		return
	var base := HudCanvas.club_colour(club)
	var accent := club.accent if club != null else UiTheme.ACCENT
	if absf(accent.get_luminance() - base.get_luminance()) < 0.12:
		accent = club.secondary if club != null else Color.WHITE
	var shape := plate_shape(rect, cut)
	var shadow := PackedVector2Array()
	for p: Vector2 in shape:
		shadow.append(p + Vector2(0.0, 5.0))
	draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.35 * alpha))
	var bright := Color(base.lightened(0.08), alpha)
	var deep := Color(base.darkened(0.62), alpha)
	var shades := PackedColorArray()
	for p: Vector2 in shape:
		var u := (p.x - rect.position.x) / maxf(rect.size.x, 1.0)
		var v := (p.y - rect.position.y) / maxf(rect.size.y, 1.0)
		shades.append(bright.lerp(deep, clampf(u * 0.85 + v * 0.25, 0.0, 1.0)))
	draw_polygon(shape, shades)
	if club != null and watermark and rect.size.y >= 70.0:
		# (Inside the plate, behind its right end.)
		var side := rect.size.y - 10.0
		var mark := Rect2(Vector2(rect.end.x - side - rect.size.x * 0.2, rect.position.y + 5.0), Vector2(side, side))
		Emblem.draw_emblem(self, club, mark)
		# (Pushed back into the plate: a wash of its deep colour over the emblem.)
		var wash := PackedVector2Array([mark.position, Vector2(mark.end.x, mark.position.y), mark.end, Vector2(mark.position.x, mark.end.y)])
		draw_colored_polygon(wash, Color(deep.lerp(bright, 0.25), 0.78))
	# The slanted stripe of the second colour, and a gloss along the top.
	var x := rect.position.x + rect.size.x * 0.62
	draw_colored_polygon(PackedVector2Array([Vector2(x, rect.position.y), Vector2(x + 16.0, rect.position.y), Vector2(x + 16.0 - rect.size.y * 0.35, rect.end.y), Vector2(x - rect.size.y * 0.35, rect.end.y)]), Color(accent, 0.22 * alpha))
	draw_rect(Rect2(rect.position + Vector2(cut, 1.0), Vector2(rect.size.x - cut, rect.size.y * 0.42)), Color(1.0, 1.0, 1.0, 0.07 * alpha))
	draw_rect(Rect2(Vector2(rect.position.x, rect.end.y - 4.0), Vector2(rect.size.x - cut, 4.0)), Color(accent, 0.9 * alpha))
	var edge := shape.duplicate()
	edge.append(shape[0])
	draw_polyline(edge, Color(1.0, 1.0, 1.0, 0.18 * alpha), 1.2, true)


## The broadcast's own colour block (the inning, the bases, the count; a line of play-by-play):
## a deep red running to a darker one, glossed.
func brand_plate(rect: Rect2, cut: float = 10.0, alpha: float = 0.96) -> void:
	if look != &"classic":
		draw_rect(rect, Color(BroadcastHud.BG_LIGHT, alpha))
		return
	var shape := plate_shape(rect, cut)
	var shadow := PackedVector2Array()
	for p: Vector2 in shape:
		shadow.append(p + Vector2(0.0, 5.0))
	draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.35 * alpha))
	var top := Color(style_colour(0), alpha)
	var foot := Color(style_colour(1), alpha)
	var shades := PackedColorArray()
	for p: Vector2 in shape:
		shades.append(top.lerp(foot, clampf((p.y - rect.position.y) / maxf(rect.size.y, 1.0) * 0.8 + (p.x - rect.position.x) / maxf(rect.size.x, 1.0) * 0.3, 0.0, 1.0)))
	draw_polygon(shape, shades)
	draw_rect(Rect2(rect.position + Vector2(cut, 1.0), Vector2(rect.size.x - cut, rect.size.y * 0.4)), Color(1.0, 1.0, 1.0, 0.08 * alpha))
	var edge := shape.duplicate()
	edge.append(shape[0])
	draw_polyline(edge, Color(1.0, 1.0, 1.0, 0.2 * alpha), 1.2, true)
	var line := style_colour(2)
	if line.a > 0.0:
		draw_rect(Rect2(rect.position + Vector2(cut, 0.0), Vector2(rect.size.x - cut, 3.0)), Color(line, line.a * alpha))


## A band of a club's colour down the left edge of a plate; with `cut`, its top follows the
## plate's cut corner.
func club_band(rect: Rect2, colour: Color, cut: float = 0.0) -> void:
	if cut <= rect.size.x:
		draw_rect(rect, colour)
		return
	var a := rect.position
	var w := rect.size.x
	draw_colored_polygon(PackedVector2Array([Vector2(a.x, a.y + cut), Vector2(a.x + w, a.y + cut - w), Vector2(a.x + w, rect.end.y), Vector2(a.x, rect.end.y)]), colour)


## A key as the menus' bottom bar shows it: a small light cap with the key's name, the action
## after it in grey. Returns the width it took (with the gap before the next).
func keycap(at: Vector2, key: String, label: String, font_size: int = 15) -> float:
	var f := HudCanvas.hud_figures(true)
	var key_size := font_size + 1
	var kw := maxf(shaped(f, key, key_size).get_line_width() + 16.0, 26.0)
	var cap := Rect2(at + Vector2(0.0, -font_size - 1.0), Vector2(kw, font_size + 8.0))
	if look == &"classic":
		draw_rect(cap, Color(1.0, 1.0, 1.0, 0.13))
		draw_rect(cap, Color(1.0, 1.0, 1.0, 0.42), false, 1.0)
		line_at(f, Vector2(cap.position.x, at.y + 1.0), key, HORIZONTAL_ALIGNMENT_CENTER, kw, key_size, Color.WHITE)
	else:
		# A light cap with dark lettering, as the game's own key hints.
		draw_rect(cap, Color(1.0, 1.0, 1.0, 0.9))
		line_at(f, Vector2(cap.position.x, at.y + 1.0), key, HORIZONTAL_ALIGNMENT_CENTER, kw, key_size, BroadcastHud.DARK)
	text(at + Vector2(kw + 8.0, 0.0), label, font_size, UiTheme.DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 500)
	return kw + 8.0 + text_width(label, font_size, 500) + 22.0


## A line of key hints ("Space 번트   F 작전·교체 …", items two or more spaces apart, the key
## first) drawn as caps, centred in `width` from `at` (the baseline's left end); a smaller
## size when the line would not fit.
func keycaps(at: Vector2, line: String, width: float, font_size: int = 15) -> void:
	var items := key_items(line)
	var size := font_size
	var total := _keycaps_width(items, size)
	while total > width and size > 11:
		size -= 1
		total = _keycaps_width(items, size)
	var x := at.x + maxf((width - total + 22.0) * 0.5, 0.0)
	for item: PackedStringArray in items:
		x += keycap(Vector2(x, at.y), item[0], item[1], size)


func _keycaps_width(items: Array[PackedStringArray], font_size: int) -> float:
	var f := HudCanvas.hud_figures(true)
	var total := 0.0
	for item: PackedStringArray in items:
		total += maxf(shaped(f, item[0], font_size + 1).get_line_width() + 16.0, 26.0) + 8.0 + text_width(item[1], font_size, 500) + 22.0
	return total


## "Space 번트   F 작전·교체" → [["Space", "번트"], ["F", "작전·교체"]].
static func key_items(line: String) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	var gaps := RegEx.create_from_string("\\s{2,}")
	for part: String in gaps.sub(line.strip_edges(), "\n", true).split("\n", false):
		var space := part.find(" ")
		if space < 0:
			out.append(PackedStringArray([part, ""]))
		else:
			out.append(PackedStringArray([part.substr(0, space), part.substr(space + 1).strip_edges()]))
	return out


## A plate's title as the menus write it: a slanted stroke in the accent, the title in white,
## a grey note after it.
func heading(at: Vector2, title: String, note: String = "", accent: Color = UiTheme.ACCENT, font_size: int = 20) -> void:
	var h := font_size * 0.95
	if look == &"classic":
		draw_colored_polygon(PackedVector2Array([at + Vector2(5.0, -h), at + Vector2(10.0, -h), at + Vector2(5.0, 2.0), at + Vector2(0.0, 2.0)]), accent)
	else:
		draw_rect(Rect2(at + Vector2(2.0, -h), Vector2(4.0, h + 2.0)), accent)
	text(at + Vector2(18.0, 0.0), title, font_size, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700)
	if note != "":
		text(at + Vector2(28.0 + text_width(title, font_size, 700), 0.0), note, font_size - 4, UiTheme.DIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 500)


## A horizontal bar filled to `fraction`.
func bar(rect: Rect2, fraction: float, color: Color) -> void:
	draw_rect(rect, Color(1, 1, 1, 0.1))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(fraction, 0.0, 1.0), rect.size.y)), color)
