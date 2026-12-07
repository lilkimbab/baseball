class_name MatchupBoard
extends Control
## Two clubs face to face as a broadcast's match-up board (ui2.md, 2026-12-07). The visitors
## stand on a dark face of their colour on the left, the home club on a light face on the right,
## and the two faces meet at one slanted seam: the board's only slant. Two clubs of one colour
## still split, dark against light. Each club's mascot is drawn large in its face and cut by the
## board's end. The names stand upright on one line, with the record under them.

var away: Team
var home: Team
## The lines under each club's name (its record, its starter).
var away_facts: Array[String] = []
var home_facts: Array[String] = []

## Where the seam crosses the top and the foot (of the width).
const SEAM_TOP := 0.53
const SEAM_FOOT := 0.49
const CREAM := Color(0.93, 0.9, 0.85)
const NIGHT := Color(0.05, 0.055, 0.08)


static func make(away_club: Team, home_club: Team, away_lines: Array[String], home_lines: Array[String], height: float = 210.0) -> MatchupBoard:
	var b := MatchupBoard.new()
	b.away = away_club
	b.home = home_club
	b.away_facts = away_lines
	b.home_facts = home_lines
	b.custom_minimum_size = Vector2(0.0, height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(queue_redraw)


## The visitors' face: their colour taken most of the way to night, never quite black.
static func dark_face(club: Team) -> Color:
	var c := club.primary.lerp(NIGHT, 0.55)
	if c.get_luminance() < 0.06:
		c = club.primary.lerp(Color(0.24, 0.26, 0.32), 0.45)
	return c


## The home face: cream with a breath of the club's colour.
static func light_face(club: Team) -> Color:
	return CREAM.lerp(club.primary, 0.07)


## The club's colour dark enough to read on the cream.
static func ink_on_light(club: Team) -> Color:
	var c := club.primary
	for i: int in 8:
		if c.get_luminance() <= 0.28:
			break
		c = c.darkened(0.18)
	return c


func _draw() -> void:
	if away == null or home == null:
		return
	var w := size.x
	var h := size.y
	var top := w * SEAM_TOP
	var foot := w * SEAM_FOOT
	var dark := dark_face(away)
	var light := light_face(home)
	# The two faces: the dark one lighter at its outer end, the light one even.
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(top, 0.0), Vector2(foot, h), Vector2(0.0, h)]),
		PackedColorArray([dark.lightened(0.1), dark.darkened(0.2), dark.darkened(0.2), dark.lightened(0.1)]))
	draw_polygon(PackedVector2Array([Vector2(top, 0.0), Vector2(w, 0.0), Vector2(w, h), Vector2(foot, h)]),
		PackedColorArray([light, light.darkened(0.04), light.darkened(0.04), light]))
	# Each club's mascot large in its face, cut by the board's end, a tone of the face (not a
	# second picture beside the man on the right, ui2.md: the light face must not outshine him).
	var side := h * 1.12
	_mascot(away, Rect2(Vector2(-side * 0.32, (h - side) * 0.5), Vector2(side, side)), dark.lerp(away.primary.lerp(Color.WHITE, 0.2), 0.5))
	_mascot(home, Rect2(Vector2(w - side * 0.6, (h - side) * 0.5), Vector2(side, side)), light.lerp(home.primary, 0.22))
	# A line of each club's colour along the top.
	var edge := 4.0
	var at := top - (top - foot) * edge / h
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(top, 0.0), Vector2(at, edge), Vector2(0.0, edge)]), away.primary.lightened(0.15))
	draw_colored_polygon(PackedVector2Array([Vector2(top, 0.0), Vector2(w, 0.0), Vector2(w, edge), Vector2(at, edge)]), home.primary)
	# The names.
	var x_away := w * 0.17
	var x_home := top + w * 0.065
	_words(away, "원정", away_facts, x_away, foot - x_away - 84.0,
		[away.primary.lerp(Color.WHITE, 0.62), Color(1.0, 0.97, 0.92), Color(1.0, 0.94, 0.92, 0.82)])
	_words(home, "홈", home_facts, x_home, w - x_home - 24.0,
		[ink_on_light(home), Color(0.14, 0.11, 0.13), Color(0.18, 0.15, 0.18, 0.82)])
	# VS by the seam, on the dark side.
	var vs_font := UiTheme.numeric(true)
	var vs_w := vs_font.get_string_size("VS", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 34).x
	draw_string(vs_font, Vector2((top + foot) * 0.5 - vs_w - 30.0, h * 0.5 + 12.0), "VS", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 34, Color(1.0, 0.96, 0.9, 0.9))


func _mascot(club: Team, box: Rect2, tint: Color) -> void:
	var figure := Emblem.mascot(club)
	if figure != null:
		draw_texture_rect(figure, box, false, tint)
		return
	# A club without one: its first letter, as large.
	var letter := club.short_name.substr(0, 1) if club.short_name != "" else club.name.substr(0, 1)
	var font := UiTheme.display(700)
	var px := int(box.size.y * 0.8)
	var lw := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x
	draw_string(font, Vector2(box.get_center().x - lw * 0.5, box.get_center().y + px * 0.36), letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, tint)


## A club's words: where it is from and whether it is at home, its name large (smaller if it
## would not fit `room`), its facts under it. `inks`: from, name, facts.
func _words(club: Team, tag: String, facts: Array[String], x: float, room: float, inks: Array) -> void:
	var h := size.y
	var parts := club.name.trim_suffix(" 2군").rsplit(" ", true, 1)
	var from := parts[0] if parts.size() == 2 else ""
	var nick := parts[parts.size() - 1]
	var latin := _latin(from)
	var from_font := UiTheme.numeric(false, true) if latin else UiTheme.display(700)
	var name_font := UiTheme.display(700)
	var body := UiTheme.font(600)
	var name_px := 62
	var wide := name_font.get_string_size(nick, HORIZONTAL_ALIGNMENT_LEFT, -1.0, name_px).x
	if wide > room:
		name_px = maxi(int(name_px * room / wide), 30)
	var lines := mini(facts.size(), 2)
	# The block (from, name, facts) set in the middle of the board's height.
	var block := 30.0 + name_px * 0.98 + 30.0 * lines
	var y := (h - block) * 0.5 + 26.0
	var from_px := 32 if latin else 26
	var after := x
	if from != "":
		draw_string(from_font, Vector2(x, y), from, HORIZONTAL_ALIGNMENT_LEFT, -1.0, from_px, inks[0])
		after = x + from_font.get_string_size(from, HORIZONTAL_ALIGNMENT_LEFT, -1.0, from_px).x + 12.0
	draw_string(body, Vector2(after, y - 2.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 19, Color(inks[0], 0.9))
	y += name_px * 0.98
	draw_string(name_font, Vector2(x - 2.0, y), nick, HORIZONTAL_ALIGNMENT_LEFT, -1.0, name_px, inks[1])
	for i: int in lines:
		y += 32.0 if i == 0 else 28.0
		draw_string(body, Vector2(x, y), facts[i], HORIZONTAL_ALIGNMENT_LEFT, room + 40.0, 21, inks[2])


static func _latin(s: String) -> bool:
	for i: int in s.length():
		if s.unicode_at(i) > 0x7F:
			return false
	return true
