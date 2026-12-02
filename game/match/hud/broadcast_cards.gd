class_name BroadcastCards
extends HudCanvas
## The broadcast's cards, on the HUD's plates: the match-up
## before the first pitch, the starting pitcher, the visitors' order; the inning with the half
## just over; the batter coming up (a lower third); the pitching change; "REPLAY". They slide
## in and out with their segment (Broadcast), and say how to skip one that holds the game.

const SLIDE := 0.25

var scene: MatchScene


func _draw_hud() -> void:
	if scene == null or scene.game == null or scene.broadcast.current == null:
		return
	if scene.pause_menu.visible or scene.menu.visible:
		return
	begin()
	var b := scene.broadcast
	var seg := b.current
	var t := b.time
	var a := clampf(t / SLIDE, 0.0, 1.0) * clampf((seg.duration - t) / SLIDE, 0.0, 1.0)
	match seg.kind:
		Broadcast.Kind.PREGAME:
			if t < 4.5:
				_matchup(seg.data, a * clampf((4.5 - t) / SLIDE, 0.0, 1.0))
			elif t < 7.5:
				_person(seg.data.get("starter", ""), 1, "선발 투수", clampf((t - 4.5) / SLIDE, 0.0, 1.0) * clampf((7.5 - t) / SLIDE, 0.0, 1.0))
			elif t < 14.5:
				_order(0, t - 7.5, clampf((t - 7.5) / SLIDE, 0.0, 1.0) * clampf((14.5 - t) / SLIDE, 0.0, 1.0))
			else:
				_order(1, t - 14.5, clampf((t - 14.5) / SLIDE, 0.0, 1.0) * a)
		Broadcast.Kind.HALF:
			_half(seg.data, a)
		Broadcast.Kind.BATTER:
			if HudCanvas.look == &"classic":
				_person(str(seg.data.get("id", "")), scene.game.batting(), "", a)
		Broadcast.Kind.PITCHER_CHANGE:
			if HudCanvas.look == &"classic":
				_person(str(seg.data.get("id", "")), scene.game.fielding(), "투수 교체", a)
		Broadcast.Kind.REPLAY:
			_replay_tag(a)
		Broadcast.Kind.GAME_END:
			_game_end(a)
		Broadcast.Kind.CHAMPION:
			_champion(seg.data, t, a)
		Broadcast.Kind.FAREWELL:
			_farewell(seg.data, t, a)
	if seg.holds:
		# (In the corner when a band has the bottom of the screen.)
		if seg.kind in [Broadcast.Kind.CHAMPION, Broadcast.Kind.FAREWELL]:
			keycaps(Vector2(view.x - 260.0, view.y - 28.0), "Space 건너뛰기", 240.0, 15)
		else:
			keycaps(Vector2(0.0, view.y - BottomBar.HEIGHT - 34.0), "Space 건너뛰기", view.x, 15)


## The cards' lettering rendered ahead (HudCanvas.warm), behind the loading screen: the clubs'
## names, every man's name and the figures, at the sizes the cards set them in.
static func warm_for(game: GameState) -> void:
	var t0 := Time.get_ticks_msec()
	var names := PackedStringArray(["원정 · 선발 라인업", "홈 · 선발 라인업", "선발 투수", "투수 교체", "상대", "포지션", "좌투", "우투", "좌타", "우타", "양타"])
	for side: int in 2:
		var team := game.teams[side]
		names.append(team.name)
		for p: Player in team.players.values():
			names.append(p.name)
	for k: Position.Kind in Position.Kind.values():
		names.append(Position.name_of(k))
	for weight: int in [500, 600, 700, 800]:
		var face := HudCanvas.hud_face(weight)
		for line: String in names:
			for size: int in [14, 17, 19, 21, 24, 26, 36, 46]:
				HudCanvas.warm(face, line, size)
	# The line-up's own faces (_order).
	names.append("타순")
	for bold: bool in [false, true]:
		for line: String in names:
			for size: int in [23, 30, 34]:
				HudCanvas.warm(name_face(bold), line, size)
	for size: int in [22, 28, 34]:
		HudCanvas.warm(code_face(), "0123456789PC1B2B3BSSLFCFRFDH", size)
	var digits := "0123456789.-:%VSNo"
	for slanted: bool in [true, false]:
		var figures := HudCanvas.hud_figures(true, slanted)
		for size: int in [22, 24, 26, 30, 52, 64, 220]:
			HudCanvas.warm(figures, digits, size)
	print("broadcast_cards: lettering warmed in %d ms" % (Time.get_ticks_msec() - t0))


## Before the first pitch: the two clubs, their records and the park.
func _matchup(data: Dictionary, a: float) -> void:
	var rect := Rect2(Vector2(view.x * 0.5 - 560.0, view.y * 0.5 - 150.0 + (1.0 - a) * 40.0), Vector2(1120.0, 300.0))
	panel(rect, Color(UiTheme.PANEL, 0.94 * a), 16.0)
	for side: int in 2:
		var club := scene.club(side)
		var x := rect.position.x + (60.0 if side == 0 else rect.size.x - 60.0 - 180.0)
		if club != null:
			Emblem.draw_emblem(self, club, Rect2(Vector2(x, rect.position.y + 40.0), Vector2(180.0, 180.0)))
		var team := scene.game.teams[side]
		text(Vector2(x - 60.0, rect.position.y + 262.0), team.name, 26, Color(UiTheme.INK, a), HORIZONTAL_ALIGNMENT_CENTER, 300.0, 700)
		var record := str(data.get("record%d" % side, ""))
		if record != "":
			text(Vector2(x - 60.0, rect.position.y + 290.0), record, 17, Color(UiTheme.DIM, a), HORIZONTAL_ALIGNMENT_CENTER, 300.0, 500)
	figure(Vector2(rect.position.x, rect.position.y + 150.0), "VS", 64, Color(UiTheme.ACCENT, a), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, true)
	text(Vector2(rect.position.x, rect.position.y + 196.0), str(data.get("park", "")), 18, Color(UiTheme.DIM, a), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 500)
	text(Vector2(rect.position.x, rect.position.y + 222.0), str(data.get("weather", "")), 16, Color(UiTheme.DIM, a), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 500)


## A lower third for a man: his club's colour, number, name, what he does, his numbers.
func _person(id: String, side: int, label: String, a: float) -> void:
	var team := scene.game.teams[side]
	var p := team.player(id)
	if p == null:
		return
	var rect := Rect2(Vector2(view.x * 0.5 - 520.0 - (1.0 - a) * 60.0, view.y - BottomBar.HEIGHT - 170.0), Vector2(1040.0, 112.0))
	panel(rect, Color(UiTheme.PANEL, 0.95 * a), 14.0)
	club_band(Rect2(rect.position, Vector2(10.0, rect.size.y)), Color(HudCanvas.club_colour(scene.club(side)), a), 14.0)
	var club := scene.club(side)
	if club != null and a > 0.5:
		Emblem.draw_emblem(self, club, Rect2(rect.position + Vector2(26.0, 20.0), Vector2(72.0, 72.0)))
	figure(rect.position + Vector2(116.0, 74.0), "%d" % p.number, 52, Color(UiTheme.ACCENT, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, true)
	var role := label
	if role == "":
		var slot := team.slot_of(p.id)
		var pos := team.lineup[slot].position if slot >= 0 else Position.Kind.DH
		role = "%d번 타자 · %s" % [slot + 1, Position.name_of(pos)]
	text(rect.position + Vector2(196.0, 42.0), role, 17, Color(UiTheme.DIM, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 500)
	text(rect.position + Vector2(196.0, 86.0), p.name, 36, Color(Color.WHITE, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700)
	var lines := scene.broadcast_lines(p)
	for i: int in lines.size():
		text(Vector2(rect.end.x - 430.0, rect.position.y + 44.0 + 34.0 * i), lines[i], 19 if i == 0 else 17, Color(UiTheme.INK if i == 0 else UiTheme.DIM, a), HORIZONTAL_ALIGNMENT_RIGHT, 400.0, 600 if i == 0 else 500)


## A club's line-up before the first pitch, as a broadcast shows it (the user: "like the KBO's
## broadcasts, the players on the shape of a ballpark, in order"; ui.md, 2026-12-02: the map
## says where each man stands, the table where he bats, and only the man being introduced is lit
## in both): the park drawn from above to its own fences, each fielder's place and name on it;
## the batting order whole from the first moment on the right; the starting pitcher along the
## foot. The men are lit one after another in batting order, the pitcher last, and the whole
## line-up is then held still for its last two seconds.
const ORDER_STEP := 0.47
const ORDER_FROM := 0.35
## Where each fielder stands (field metres: x toward first base, y out toward centre field); the
## outfielders by their share of the fence's distance at their bearing.
const STANDS := {Position.Kind.P: Vector2(0.0, 18.4), Position.Kind.C: Vector2(0.0, -2.6), Position.Kind.B1: Vector2(17.5, 25.0),
	Position.Kind.B2: Vector2(9.0, 37.0), Position.Kind.SS: Vector2(-9.0, 37.0), Position.Kind.B3: Vector2(-17.5, 25.0)}
const OUT_BEARING := {Position.Kind.LF: -27.0, Position.Kind.CF: 0.0, Position.Kind.RF: 27.0}
const TAG_H := 46.0

static var _name_faces: Dictionary = {}


## The faces of the line-up (ui.md): the men's names in S-Core Dream (medium, the one introduced
## bold), the order and the places in Barlow Condensed; the clubs' names stay the HUD's own.
static func name_face(bold: bool) -> Font:
	var key := "bold" if bold else "medium"
	if not _name_faces.has(key):
		var path := "res://ui/fonts/SCoreDream-%s.woff" % ("Bold" if bold else "Medium")
		var loaded := load(path) as Font if ResourceLoader.exists(path) else null
		_name_faces[key] = loaded if loaded != null else HudCanvas.hud_face(700 if bold else 500)
	return _name_faces[key]


static func code_face() -> Font:
	return UiTheme.numeric(false, true)


func _order(side: int, t: float, a: float) -> void:
	var team := scene.game.teams[side]
	var club := scene.club(side)
	var colour := HudCanvas.club_colour(club)
	var rect := Rect2(Vector2(48.0 - (1.0 - a) * 80.0, 84.0), Vector2(view.x - 96.0, view.y - 84.0 - BottomBar.HEIGHT - 50.0))
	panel(rect, Color(UiTheme.PANEL, 0.95 * a), 18.0)
	# The header: the club's colour running out to the right, its emblem and name, the opponent.
	var head := 92.0
	var band := PackedVector2Array([rect.position + Vector2(18.0, 0.0), rect.position + Vector2(rect.size.x * 0.66, 0.0), rect.position + Vector2(rect.size.x * 0.66, head), rect.position + Vector2(0.0, head), rect.position + Vector2(0.0, 18.0)])
	draw_polygon(band, PackedColorArray([Color(colour, 0.92 * a), Color(colour, 0.0), Color(colour, 0.0), Color(colour, 0.92 * a), Color(colour, 0.92 * a)]))
	draw_rect(Rect2(rect.position + Vector2(0.0, head), Vector2(rect.size.x, 2.0)), Color(1.0, 1.0, 1.0, 0.1 * a))
	if club != null and a > 0.3:
		Emblem.draw_emblem(self, club, Rect2(rect.position + Vector2(26.0, 12.0), Vector2(68.0, 68.0)))
	text(rect.position + Vector2(110.0, 50.0), team.name, 36, Color(Color.WHITE, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 800)
	# (Home or away is the club introduced: it had stood by the opponent's name — text.md.)
	text(rect.position + Vector2(112.0, 78.0), "%s · 선발 라인업" % ("원정" if side == 0 else "홈"), 19, Color(1.0, 1.0, 1.0, 0.82 * a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 600)
	var other := scene.game.teams[1 - side]
	var other_club := scene.club(1 - side)
	var other_w := text_width(other.name, 24, 700)
	text(Vector2(rect.end.x - 28.0 - other_w, rect.position.y + 58.0), other.name, 24, Color(UiTheme.INK, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700)
	if other_club != null and a > 0.3:
		Emblem.draw_emblem(self, other_club, Rect2(Vector2(rect.end.x - 28.0 - other_w - 62.0, rect.position.y + 22.0), Vector2(50.0, 50.0)))
	text(Vector2(rect.end.x - 28.0 - other_w - 200.0, rect.position.y + 58.0), "상대", 20, Color(UiTheme.DIM, a), HORIZONTAL_ALIGNMENT_RIGHT, 120.0, 500)

	# The one being introduced: each of the order in turn, then the pitcher; then none (the
	# whole held).
	var count := team.lineup.size()
	var lit := int(floor((t - ORDER_FROM) / ORDER_STEP)) if t >= ORDER_FROM else -1
	if lit > count:
		lit = -1
	var strip_h := 70.0
	var body := Rect2(rect.position + Vector2(24.0, head + 18.0), Vector2(rect.size.x - 48.0, rect.size.y - head - 18.0 - strip_h - 8.0))
	var table_w := minf(600.0, body.size.x * 0.34)
	var map := Rect2(body.position, Vector2(body.size.x - table_w - 36.0, body.size.y))
	var table := Rect2(Vector2(map.end.x + 36.0, body.position.y), Vector2(table_w, body.size.y))
	_lineup_map(map, team, club, colour, lit, t, a)
	_lineup_table(table, team, lit, colour, a)
	# The starting pitcher along the foot.
	var strip := Rect2(Vector2(rect.position.x + 24.0, rect.end.y - strip_h), Vector2(rect.size.x - 48.0, strip_h))
	draw_rect(Rect2(strip.position, Vector2(strip.size.x, 1.0)), Color(1.0, 1.0, 1.0, 0.12 * a))
	var pitcher := team.player(team.pitcher_id)
	if pitcher != null:
		var mid := strip.position.y + strip.size.y * 0.5 + 9.0
		text(Vector2(strip.position.x + 8.0, mid), "선발 투수", 20, Color(UiTheme.DIM, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 500)
		var on := lit == count
		var name_w := shaped(name_face(true), pitcher.name, 34).get_line_width()
		_say(name_face(true), Vector2(strip.position.x + 140.0, mid + 3.0), pitcher.name, 34, Color(UiTheme.ACCENT if on else Color.WHITE, a))
		text(Vector2(strip.position.x + 140.0 + name_w + 26.0, mid), "좌투" if pitcher.throws == &"L" else "우투", 20, Color(UiTheme.DIM, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 500)


## The park from above, drawn to its own fences (FenceProfile), and the nine on it.
func _lineup_map(r: Rect2, team: TeamInGame, club: Team, colour: Color, lit: int, t: float, a: float) -> void:
	var fence: FenceProfile = scene.resolver.fence if scene.resolver != null else null
	var reach := func(az: float) -> float:
		return fence.distance_at(az) if fence != null else (99.0 + (122.0 - 99.0) * (1.0 - absf(az) / 45.0))
	var far := 0.0
	var wide := 0.0
	for i: int in 37:
		var az := -45.0 + 2.5 * i
		var d: float = reach.call(az)
		far = maxf(far, d * cos(deg_to_rad(az)))
		wide = maxf(wide, d * absf(sin(deg_to_rad(az))))
	# Metres to pixels: the whole fair ground in, room below the plate for the catcher's name.
	var scale := minf((r.size.x - 40.0) / (2.0 * wide), (r.size.y - 16.0 - TAG_H - 20.0) / far)
	var home := Vector2(r.position.x + r.size.x * 0.5, r.end.y - TAG_H - 20.0)
	var at := func(f: Vector2) -> Vector2:
		return home + Vector2(f.x, -f.y) * scale
	var fan := func(radius_of: Callable) -> PackedVector2Array:
		var points := PackedVector2Array([home])
		for i: int in 37:
			var az := deg_to_rad(-45.0 + 2.5 * i)
			var d: float = radius_of.call(rad_to_deg(az))
			points.append(home + Vector2(sin(az), -cos(az)) * d * scale)
		return points
	# The warning track, the grass inside it mown in stripes, the wall.
	draw_colored_polygon(fan.call(func(az: float) -> float: return reach.call(az)), Color(0.42, 0.31, 0.22, 0.95 * a))
	var grass: PackedVector2Array = fan.call(func(az: float) -> float: return reach.call(az) - 4.6)
	draw_colored_polygon(grass, Color(0.13, 0.3, 0.19, 0.97 * a))
	for k: int in 14:
		var y0 := -8.0 + k * 9.0
		if k % 2 == 0:
			continue
		var stripe := PackedVector2Array([at.call(Vector2(-80.0, y0 + 30.0)), at.call(Vector2(80.0, y0 - 10.0)), at.call(Vector2(80.0, y0 - 1.0)), at.call(Vector2(-80.0, y0 + 39.0))])
		var clipped := Geometry2D.intersect_polygons(stripe, grass)
		for piece: PackedVector2Array in clipped:
			draw_colored_polygon(piece, Color(1.0, 1.0, 1.0, 0.035 * a))
	var wall := PackedVector2Array()
	for i: int in 37:
		var az := deg_to_rad(-45.0 + 2.5 * i)
		wall.append(home + Vector2(sin(az), -cos(az)) * float(reach.call(rad_to_deg(az))) * scale)
	draw_polyline(wall, Color(colour.lightened(0.25), 0.9 * a), 4.0, true)
	# The infield: the dirt to its arc (Field.INFIELD_ARC_RADIUS from the rubber), the grass inside
	# the base paths, the circles at the plate and the mound.
	var dirt := PackedVector2Array([home])
	for i: int in 41:
		var ang := deg_to_rad(-45.0 + 90.0 * i / 40.0)
		var dir := Vector2(sin(ang), cos(ang))
		# Where the ray from the plate meets the arc round the rubber.
		var b := -2.0 * dir.y * Field.RUBBER_Y
		var c := Field.RUBBER_Y * Field.RUBBER_Y - Field.INFIELD_ARC_RADIUS * Field.INFIELD_ARC_RADIUS
		var d := (-b + sqrt(b * b - 4.0 * c)) * 0.5
		dirt.append(at.call(dir * d))
	draw_colored_polygon(dirt, Color(0.55, 0.39, 0.26, 0.97 * a))
	var corners: Array[Vector2] = [Vector2.ZERO, Vector2(Field.BASE_DIAGONAL, Field.BASE_DIAGONAL), Vector2(0.0, 2.0 * Field.BASE_DIAGONAL), Vector2(-Field.BASE_DIAGONAL, Field.BASE_DIAGONAL)]
	var middle := Vector2(0.0, Field.BASE_DIAGONAL)
	var inner := PackedVector2Array()
	for corner: Vector2 in corners:
		inner.append(at.call(corner.lerp(middle, 0.2)))
	draw_colored_polygon(inner, Color(0.15, 0.34, 0.21, 0.98 * a))
	draw_circle(at.call(Vector2.ZERO), 4.0 * scale, Color(0.55, 0.39, 0.26, a))
	draw_circle(at.call(Vector2(0.0, Field.MOUND_CENTER_Y)), Field.MOUND_RADIUS * scale, Color(0.55, 0.39, 0.26, a))
	for side_az: float in [-45.0, 45.0] as Array[float]:
		var ang := deg_to_rad(side_az)
		draw_line(home, home + Vector2(sin(ang), -cos(ang)) * float(reach.call(side_az)) * scale, Color(1.0, 1.0, 1.0, 0.8 * a), 2.0, true)
	for corner: Vector2 in corners.slice(1):
		var c := at.call(corner) as Vector2
		draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -7.0), c + Vector2(7.0, 0.0), c + Vector2(0.0, 7.0), c + Vector2(-7.0, 0.0)]), Color(1, 1, 1, a))
	draw_colored_polygon(PackedVector2Array([home + Vector2(-7.0, -6.0), home + Vector2(7.0, -6.0), home + Vector2(7.0, 1.0), home + Vector2(0.0, 8.0), home + Vector2(-7.0, 1.0)]), Color(1, 1, 1, a))

	# The nine: a small plate over each one's place (his place's code, his name), kept clear of
	# one another and of the bags; the one introduced lit.
	var tags: Array[Dictionary] = []
	for i: int in team.lineup.size():
		var slot := team.lineup[i]
		if slot.position == Position.Kind.DH or not Position.is_field(slot.position):
			continue
		tags.append({"kind": slot.position, "p": team.player(slot.player_id), "on": lit == i, "order": i})
	tags.append({"kind": Position.Kind.P, "p": team.player(team.pitcher_id), "on": lit == team.lineup.size(), "order": team.lineup.size()})
	for tag: Dictionary in tags:
		var kind: Position.Kind = tag["kind"]
		var spot: Vector2
		if OUT_BEARING.has(kind):
			var az := float(OUT_BEARING[kind])
			var d := float(reach.call(az)) * (0.8 if kind == Position.Kind.CF else 0.74)
			spot = at.call(Vector2(sin(deg_to_rad(az)), cos(deg_to_rad(az))) * d)
		else:
			spot = at.call(STANDS[kind])
		var p: Player = tag["p"]
		var name := p.name if p != null else ""
		var w := 16.0 + shaped(code_face(), Position.code(kind), 22).get_line_width() + 10.0 + shaped(name_face(bool(tag["on"])), name, 23).get_line_width() + 16.0
		var box := Rect2(Vector2(spot.x - w * 0.5, spot.y - 12.0 - TAG_H), Vector2(w, TAG_H))
		match kind:
			Position.Kind.B1:
				box.position.x = spot.x + 6.0
			Position.Kind.B3:
				box.position.x = spot.x - 6.0 - w
			Position.Kind.B2:
				box.position.x = spot.x - 26.0
			Position.Kind.SS:
				box.position.x = spot.x + 26.0 - w
			Position.Kind.C:
				box.position.y = spot.y + 12.0
		tag["spot"] = spot
		tag["box"] = box
	# Plates that overlap are moved apart up and down.
	for _pass: int in 8:
		var moved := false
		for i: int in tags.size():
			for j: int in range(i + 1, tags.size()):
				var bi: Rect2 = tags[i]["box"]
				var bj: Rect2 = tags[j]["box"]
				var grown := bi.grow(4.0)
				if not grown.intersects(bj):
					continue
				var push := (grown.intersection(bj).size.y + 1.0) * 0.5
				var down := 1.0 if bj.get_center().y >= bi.get_center().y else -1.0
				bi.position.y -= push * down
				bj.position.y += push * down
				tags[i]["box"] = bi
				tags[j]["box"] = bj
				moved = true
		if not moved:
			break
	for tag: Dictionary in tags:
		var pop := clampf((t - 0.04 * float(tag["order"])) / 0.2, 0.0, 1.0) * a
		_tag(tag, colour, pop)


## A fielder's plate: the code of his place and his name; a dot where he stands; lit when he is
## the one introduced.
func _tag(tag: Dictionary, colour: Color, a: float) -> void:
	var p: Player = tag["p"]
	if p == null or a <= 0.0:
		return
	var box: Rect2 = tag["box"]
	var spot: Vector2 = tag["spot"]
	var on := bool(tag["on"])
	# (A plate moved off its place keeps a thin line to it.)
	var near := Vector2(clampf(spot.x, box.position.x, box.end.x), clampf(spot.y, box.position.y, box.end.y))
	if near.distance_to(spot) > 14.0:
		draw_line(spot, near, Color(1.0, 1.0, 1.0, 0.35 * a), 1.5, true)
	draw_circle(spot, 4.5, Color(UiTheme.ACCENT if on else Color(0.92, 0.94, 0.9), a))
	draw_rect(Rect2(box.position + Vector2(0.0, 3.0), box.size), Color(0.0, 0.0, 0.0, 0.3 * a))
	draw_rect(box, Color(UiTheme.ACCENT, a) if on else Color(0.07, 0.08, 0.1, 0.92 * a))
	if not on:
		draw_rect(Rect2(box.position, Vector2(4.0, box.size.y)), Color(colour.lightened(0.15), a))
	var ink := Color(0.06, 0.06, 0.08, a) if on else Color(Color.WHITE, a)
	var code := Position.code(tag["kind"])
	var code_w := shaped(code_face(), code, 22).get_line_width()
	var base_y := box.position.y + box.size.y * 0.5 + 8.0
	_say(code_face(), Vector2(box.position.x + 16.0, base_y), code, 22, Color(ink, 0.75 * a) if not on else ink)
	_say(name_face(on), Vector2(box.position.x + 26.0 + code_w, base_y + 1.0), p.name, 23, ink)


## A line in one of the line-up's own faces (no edge: it sits on a plate).
func _say(f: Font, at: Vector2, line: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	line_at(f, at, line, align, width, font_size, color)


## The batting order, whole: each man's number in it, his name, his place; the one introduced
## lit, with a short bar of the same colour at its edge.
func _lineup_table(r: Rect2, team: TeamInGame, lit: int, colour: Color, a: float) -> void:
	panel(r, Color(1.0, 1.0, 1.0, 0.035 * a), 10.0)
	_say(name_face(true), r.position + Vector2(26.0, 50.0), "타순", 30, Color(Color.WHITE, a))
	text(Vector2(r.position.x, r.position.y + 48.0), "포지션", 18, Color(UiTheme.DIM, a), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 26.0, 500)
	draw_rect(Rect2(r.position + Vector2(22.0, 72.0), Vector2(r.size.x - 44.0, 2.0)), Color(1.0, 1.0, 1.0, 0.18 * a))
	var count := team.lineup.size()
	var top := r.position.y + 82.0
	var step := minf(72.0, (r.end.y - 14.0 - top) / maxf(count, 1))
	for i: int in count:
		var slot := team.lineup[i]
		var who := team.player(slot.player_id)
		var row := Rect2(Vector2(r.position.x + 12.0, top + step * i), Vector2(r.size.x - 24.0, step - 2.0))
		var on := lit == i
		if on:
			draw_rect(row, Color(colour.lightened(0.2), 0.22 * a))
			draw_rect(Rect2(row.position, Vector2(5.0, row.size.y)), Color(UiTheme.ACCENT, a))
		elif i > 0:
			draw_rect(Rect2(row.position + Vector2(10.0, -1.0), Vector2(row.size.x - 20.0, 1.0)), Color(1.0, 1.0, 1.0, 0.08 * a))
		var mid := row.position.y + row.size.y * 0.5 + 11.0
		var ink := Color(UiTheme.ACCENT, a) if on else Color(Color.WHITE, a)
		_say(code_face(), Vector2(row.position.x + 20.0, mid + 1.0), "%d" % (i + 1), 34, ink)
		if who != null:
			_say(name_face(on), Vector2(row.position.x + 82.0, mid), who.name, 30, ink)
		_say(code_face(), Vector2(row.position.x, mid + 1.0), Position.code(slot.position), 28, Color(ink, 0.85 * a) if not on else ink, HORIZONTAL_ALIGNMENT_RIGHT, row.size.x - 16.0)


## The inning coming up in big letters with its batting club, and the half just over.
func _half(data: Dictionary, a: float) -> void:
	var g := scene.game
	var rect := Rect2(Vector2(view.x * 0.5 - 330.0, 150.0 - (1.0 - a) * 30.0), Vector2(660.0, 150.0 if str(data.get("summary", "")) != "" else 110.0))
	panel(rect, Color(UiTheme.PANEL, 0.95 * a), 16.0)
	draw_rect(Rect2(rect.position + Vector2(16.0, 0.0), Vector2(rect.size.x - 16.0, 5.0)), Color(HudCanvas.club_colour(scene.club(g.batting())), a))
	var club := scene.club(g.batting())
	if club != null and a > 0.5:
		Emblem.draw_emblem(self, club, Rect2(rect.position + Vector2(30.0, 18.0), Vector2(74.0, 74.0)))
	figure(Vector2(rect.position.x + 120.0, rect.position.y + 82.0), "%d" % g.inning, 70, Color(Color.WHITE, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, true)
	text(Vector2(rect.position.x + 120.0 + text_width("%d" % g.inning, 70) * 0.62 + 18.0, rect.position.y + 74.0), "회초" if g.top else "회말", 36, Color(Color.WHITE, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700)
	text(Vector2(rect.position.x + 330.0, rect.position.y + 74.0), "%s 공격" % g.batting_team().short_name, 24, Color(UiTheme.ACCENT, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 600)
	var summary := str(data.get("summary", ""))
	if summary != "":
		draw_line(rect.position + Vector2(24.0, 106.0), rect.position + Vector2(rect.size.x - 24.0, 106.0), Color(1, 1, 1, 0.1 * a), 1.0)
		text(Vector2(rect.position.x, rect.position.y + 136.0), summary, 18, Color(UiTheme.DIM, a), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 500)


func _replay_tag(a: float) -> void:
	var r := Rect2(Vector2(view.x - 260.0, 40.0), Vector2(220.0, 54.0))
	panel(r, Color(UiTheme.PANEL, 0.95 * a), 10.0)
	draw_rect(Rect2(r.position + Vector2(0.0, r.size.y - 4.0), Vector2(r.size.x - 10.0, 4.0)), Color(UiTheme.BRAND if HudCanvas.style == &"red" else HudCanvas.style_colour(2), a))
	figure(r.position + Vector2(0.0, 38.0), "REPLAY", 30, Color(Color.WHITE, a), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, true)
	var kind: StringName = scene.broadcast.current.data.get("kind", &"home_run")
	text(Vector2(r.position.x, r.end.y + 26.0), "홈런" if kind == &"home_run" else "호수비", 17, Color(UiTheme.INK, a), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 600)


## The title won (the user, 2026-11-23: "bigger, less awkward, not that red"): as a broadcast
## crowns its champions — confetti in gold, white and the club's colours over the whole
## screen, and across the middle a wide black band edged in gold: the year and the round in
## gold, the club's emblem large, its name and "우승" in the shouting face, CHAMPIONS under it.
const CONFETTI := 150
const CROWN_FROM := 3.4
## Seconds after it comes that the band settles low (CHAMPION's toss starts soon after).
const SETTLE_AT := 3.0


func _champion(data: Dictionary, t: float, a: float) -> void:
	if t < CROWN_FROM:
		return
	var u := t - CROWN_FROM
	a *= clampf(u / 0.45, 0.0, 1.0)
	var side := int(data.get("side", GameState.HOME))
	var club := scene.club(side)
	var colours: Array[Color] = [UiTheme.GOLD, Color(1.0, 0.93, 0.66), Color.WHITE]
	if club != null:
		colours.append(HudCanvas.club_colour(club))
		colours.append(club.secondary)
	_confetti(u, colours, a)
	# Big in the middle as it comes; after a few seconds it settles smaller low on the screen,
	# out of the way of the toss (drawn about the band's middle, then moved and scaled).
	var settle := smoothstep(SETTLE_AT, SETTLE_AT + 0.8, u)
	var s := lerpf(1.0, 0.7, settle)
	var centre_y := lerpf(view.y * 0.56, view.y - 150.0, settle)
	draw_set_transform(Vector2(view.x * 0.5 * (1.0 - s), centre_y) * k, 0.0, Vector2(k * s, k * s))
	# The band: dark in the middle, fading out to the sides, gold lines along its edges.
	var h := 250.0
	var y := -h * 0.5
	var grow := 1.0 + 0.08 * (1.0 - clampf(u / 0.35, 0.0, 1.0))
	var band := Rect2(Vector2(0.0, y - h * (grow - 1.0) * 0.5), Vector2(view.x, h * grow))
	var mid := Color(0.02, 0.02, 0.03, 0.86 * a)
	var edge := Color(0.02, 0.02, 0.03, 0.0)
	draw_polygon(PackedVector2Array([band.position, Vector2(view.x * 0.5, band.position.y), Vector2(view.x * 0.5, band.end.y), Vector2(0.0, band.end.y)]), PackedColorArray([edge, mid, mid, edge]))
	draw_polygon(PackedVector2Array([Vector2(view.x * 0.5, band.position.y), Vector2(view.x, band.position.y), band.end, Vector2(view.x * 0.5, band.end.y)]), PackedColorArray([mid, edge, edge, mid]))
	for line_y: float in [band.position.y, band.end.y - 3.0]:
		var gold := Color(UiTheme.GOLD, 0.95 * a)
		var clear := Color(UiTheme.GOLD, 0.0)
		draw_polygon(PackedVector2Array([Vector2(view.x * 0.08, line_y), Vector2(view.x * 0.5, line_y), Vector2(view.x * 0.5, line_y + 3.0), Vector2(view.x * 0.08, line_y + 3.0)]), PackedColorArray([clear, gold, gold, clear]))
		draw_polygon(PackedVector2Array([Vector2(view.x * 0.5, line_y), Vector2(view.x * 0.92, line_y), Vector2(view.x * 0.92, line_y + 3.0), Vector2(view.x * 0.5, line_y + 3.0)]), PackedColorArray([gold, clear, clear, gold]))
	# The words, centred as a group with the emblem at their left.
	var name := club.name if club != null else scene.game.teams[side].short_name
	var title := "%s 우승!" % name
	var big := 96
	while big > 60 and text_width(title, big, 800) * 1.05 > view.x - 520.0:
		big -= 4
	var words := maxf(text_width(title, big, 800) * 1.05, 420.0)
	var mark := 190.0
	var left := (view.x - (mark + 40.0 + words)) * 0.5
	var slide := (1.0 - clampf(u / 0.45, 0.0, 1.0)) * 40.0
	if club != null and a > 0.3:
		# A ring of light behind it, the club's two colours as a stripe under it.
		draw_circle(Vector2(left + mark * 0.5, y + h * 0.5), mark * 0.56, Color(UiTheme.GOLD, 0.12 * a))
		Emblem.draw_emblem(self, club, Rect2(Vector2(left - slide, y + h * 0.5 - mark * 0.5), Vector2(mark, mark)))
	var tx := left + mark + 40.0 + slide
	var tag := "%d %s" % [int(data.get("year", 2026)), str(data.get("round", "")) if str(data.get("round", "")) != "" else "포스트시즌"]
	text(Vector2(tx, y + 62.0), tag, 28, Color(UiTheme.GOLD, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700)
	shout(Vector2(tx, y + 62.0 + big * 1.02), title, big, Color(Color.WHITE, a))
	var champs := y + 62.0 + big * 1.02 + 52.0
	figure(Vector2(tx, champs), "C H A M P I O N S", 30, Color(UiTheme.GOLD, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))


## A retirement at his park (FarewellScene): the ceremony's name in the corner from the start;
## as his number goes up, a band low across the screen — his name large, his number retired or
## his career in a line — and paper falling for the toss.
func _farewell(data: Dictionary, t: float, a: float) -> void:
	var side := GameState.HOME
	var club := scene.club(side)
	# The ceremony's name, top left, as a broadcast heads its special.
	var tag := str(data.get("title", ""))
	var tw := text_width(tag, 22, 700) + 44.0
	var tag_rect := Rect2(Vector2(40.0, 36.0), Vector2(tw, 44.0))
	team_plate(tag_rect, club, 10.0, 0.95 * a, false)
	text(Vector2(tag_rect.position.x, tag_rect.position.y + 30.0), tag, 22, Color(Color.WHITE, a), HORIZONTAL_ALIGNMENT_CENTER, tw, 700)
	if t >= FieldScenes.FAREWELL_TOSS:
		var colours: Array[Color] = [UiTheme.GOLD, Color.WHITE]
		if club != null:
			colours.append(HudCanvas.club_colour(club))
		_confetti(t - FieldScenes.FAREWELL_TOSS, colours, a)
	var from := FieldScenes.FAREWELL_REVEAL - 0.4
	if t < from:
		return
	var b := clampf((t - from) / 0.5, 0.0, 1.0) * a
	var h := 150.0
	var band := Rect2(Vector2(0.0, view.y - h - 70.0 + (1.0 - b) * 40.0), Vector2(view.x, h))
	var mid := Color(0.02, 0.02, 0.03, 0.82 * b)
	var edge := Color(0.02, 0.02, 0.03, 0.0)
	draw_polygon(PackedVector2Array([band.position, Vector2(view.x * 0.5, band.position.y), Vector2(view.x * 0.5, band.end.y), Vector2(0.0, band.end.y)]), PackedColorArray([edge, mid, mid, edge]))
	draw_polygon(PackedVector2Array([Vector2(view.x * 0.5, band.position.y), Vector2(view.x, band.position.y), band.end, Vector2(view.x * 0.5, band.end.y)]), PackedColorArray([mid, edge, edge, mid]))
	draw_rect(Rect2(Vector2(view.x * 0.2, band.position.y), Vector2(view.x * 0.6, 3.0)), Color(UiTheme.GOLD, 0.9 * b))
	var name := str(data.get("name", ""))
	var retired := bool(data.get("retired", false))
	var left := view.x * 0.5 - 420.0
	if club != null:
		Emblem.draw_emblem(self, club, Rect2(Vector2(left, band.position.y + 22.0), Vector2(104.0, 104.0)))
	# As KBO clubs write it: "THANK YOU" and his name, and under it his number retired, "영원한
	# ○○맨", or his years (CareerLegacy.slogan); his career in a line beside.
	figure(Vector2(left + 128.0, band.position.y + 74.0), "THANK YOU", 50, Color(UiTheme.GOLD, b), HORIZONTAL_ALIGNMENT_LEFT, -1.0, true)
	var thanks_w := UiTheme.numeric(true, true).get_string_size("THANK YOU", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 50).x
	shout(Vector2(left + 128.0 + thanks_w + 18.0, band.position.y + 76.0), name, 54, Color(Color.WHITE, b))
	text(Vector2(left + 130.0, band.position.y + 118.0), str(data.get("slogan", "")), 24, Color(UiTheme.GOLD if retired else Color.WHITE, b), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700)
	var slogan_w := text_width(str(data.get("slogan", "")), 24, 700)
	text(Vector2(left + 130.0 + slogan_w + 22.0, band.position.y + 118.0), str(data.get("line", "")), 19, Color(UiTheme.DIM, b), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 500)


## Confetti falling over the screen (`u` seconds since it began): small paper strips that
## tumble (narrowing as they turn edge-on) and sway, each its own from its index.
func _confetti(u: float, colours: Array[Color], a: float) -> void:
	for i: int in CONFETTI:
		var r1 := fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
		var r2 := fposmod(sin(float(i) * 78.233) * 12543.123, 1.0)
		var r3 := fposmod(sin(float(i) * 39.425) * 24634.634, 1.0)
		var speed := 150.0 + 170.0 * r2
		# (Half of it on the screen at once, as it is fired, the rest following from above.)
		var fall := (r3 - 0.5) * (view.y + 80.0) + u * speed
		if fall < -40.0:
			continue
		var y := fposmod(fall, view.y + 80.0) - 40.0
		var x := r1 * view.x + sin(u * (1.2 + r3) + i) * 38.0
		var turn := u * (2.0 + 3.0 * r2) + i
		var w := 7.0 * absf(cos(u * (3.0 + 4.0 * r1) + i))
		var c: Color = colours[i % colours.size()]
		var along := Vector2(cos(turn), sin(turn))
		var across := along.orthogonal()
		var at := Vector2(x, y)
		var quad := PackedVector2Array([at - along * 7.0 - across * w * 0.5, at + along * 7.0 - across * w * 0.5, at + along * 7.0 + across * w * 0.5, at - along * 7.0 + across * w * 0.5])
		draw_colored_polygon(quad, Color(c, 0.95 * a))


## The last out: the winner and the final score, before the summary.
func _game_end(a: float) -> void:
	var g := scene.game
	var rect := Rect2(Vector2(view.x * 0.5 - 420.0, view.y * 0.32 - (1.0 - a) * 30.0), Vector2(840.0, 190.0))
	panel(rect, Color(UiTheme.PANEL, 0.95 * a), 16.0)
	var w := g.winner
	if w >= 0:
		draw_rect(Rect2(rect.position + Vector2(16.0, 0.0), Vector2(rect.size.x - 16.0, 6.0)), Color(HudCanvas.club_colour(scene.club(w)), a))
		var club := scene.club(w)
		if club != null and a > 0.5:
			Emblem.draw_emblem(self, club, Rect2(rect.position + Vector2(36.0, 30.0), Vector2(130.0, 130.0)))
		text(Vector2(rect.position.x + 190.0, rect.position.y + 78.0), "%s 승리" % g.teams[w].short_name, 40, Color(Color.WHITE, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700)
	else:
		text(Vector2(rect.position.x + 40.0, rect.position.y + 78.0), "무승부", 40, Color(Color.WHITE, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700)
	figure(Vector2(rect.position.x + 190.0, rect.position.y + 150.0), "%d : %d" % [g.score[0], g.score[1]], 52, Color(UiTheme.ACCENT, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, true)
	text(Vector2(rect.position.x + 400.0, rect.position.y + 140.0), "%s  ·  %s" % [g.teams[0].short_name, g.teams[1].short_name], 20, Color(UiTheme.DIM, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 500)
	figure(Vector2(rect.position.x, rect.position.y + 30.0), "FINAL", 18, Color(UiTheme.ACCENT, a * 0.9), HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - 30.0, true)
