class_name BroadcastHud
extends HudCanvas
## The match's broadcast graphics in one of the looks (HudCanvas.look; the user, 2026-11-30:
## "the in-game UI and its fonts read as AI-made, not as a real game"). Every look keeps to what
## real broadcasts and console games do:
## - flat plates in a few solid colours (no gradients, gloss, cut corners or glowing edges),
##   text without outlines, one Korean face and one face for figures;
## - one thing on the screen all the time (the score, the inning, the bases, the count, the
##   pitcher and the batter); everything else comes for a moment and goes: the batter's lower
##   third as he comes up, the pitch's speed after it, the play's result in a few words (no
##   sentence of commentary: the caster says it);
## - no row of keys under the game: the controls show for the first seconds and while Tab is
##   held, with a small "Tab" note in a corner.
## This base keeps the data and the timing and draws the pieces the looks share; each look
## (match/hud/looks/) places them.

var scene: MatchScene

const BG := Color(0.06, 0.065, 0.08, 0.93)
const BG_LIGHT := Color(0.13, 0.14, 0.165, 0.93)
const PAPER := Color(0.965, 0.965, 0.97)
const DARK := Color(0.07, 0.075, 0.095)
const GREY := Color(0.42, 0.44, 0.49)
const SOFT := Color(1.0, 1.0, 1.0, 0.64)
const LAMP_B := Color(0.36, 0.86, 0.46)
const LAMP_S := Color(1.0, 0.8, 0.2)
const LAMP_O := Color(0.97, 0.33, 0.3)
const LAMP_OFF := Color(1.0, 1.0, 1.0, 0.15)
const RUNNER := Color(1.0, 0.8, 0.24)
## A pitch's call, as its chip shows it.
const CALL_COLOURS := {"볼": LAMP_B, "볼넷": LAMP_B, "스트라이크": LAMP_S, "헛스윙": LAMP_S, "파울": Color(0.75, 0.78, 0.85), "삼진": LAMP_O}
const TIMING_TEXT := {&"perfect": "타이밍 완벽", &"good": "타이밍 좋음", &"early": "타이밍 빠름", &"late": "타이밍 늦음", &"miss": "헛스윙"}

## How long the lower third of a man coming up stays (s), and how long a pitch's speed and a
## play's result stay.
const INTRO := 5.0
const PITCH_SHOWN := 4.0
const RESULT_SHOWN := 4.5
## The controls are shown this long once the game is under way.
const HINTS_FIRST := 10.0

## Where the play's small diamond goes (its top left), left free by the look.
static var free_top_left := Vector2(28.0, 160.0)

## The graphics for a look (HudCanvas.look), or null for the classic one.
static func make(name: StringName) -> BroadcastHud:
	match name:
		&"game":
			return GameHud.new()
	return null


var _seen_batter := ""
var _batter_waiting := false
var _batter_at := -100.0
var _seen_pitchers: Array[String] = ["", ""]
var _pitcher_at := -100.0
var _pitcher_id := ""
var _live_from := -1.0


## The look's graphics are not drawn over the broadcast's own segments that take the whole
## screen, over the manager's board, or after the game.
func showing() -> bool:
	if scene == null or scene.game == null:
		return false
	if scene.pregame_showing() or scene.post_game_showing():
		return false
	var b := scene.broadcast
	if b != null and b.current != null and b.current.kind in [Broadcast.Kind.FAREWELL, Broadcast.Kind.CHAMPION]:
		return false
	var board := scene as ManagerMatch
	if board != null and not board.game.over and board.board_visible():
		return false
	return true


func _draw_hud() -> void:
	if not showing():
		return
	begin()
	_follow_men()
	draw_look()


## Drawn by each look.
func draw_look() -> void:
	pass


# --- Time ---


func now() -> float:
	return scene.hud_clock


## Seconds since a stamped record (last_pitch, last_result) was made; a large number without one.
func since(record: Dictionary) -> float:
	return now() - float(record.get("at", -1000.0))


## How much of a piece shown for `shown` seconds is on the screen `t` seconds in (0..1): in over
## `come`, out over `go`.
static func presence(t: float, shown: float, come: float = 0.2, go: float = 0.3) -> float:
	if t < 0.0 or t > shown:
		return 0.0
	return clampf(t / come, 0.0, 1.0) * clampf((shown - t) / go, 0.0, 1.0)


## Eases a presence for a slide (fast out of the start, settling).
static func ease_in(a: float) -> float:
	return 1.0 - pow(1.0 - clampf(a, 0.0, 1.0), 3.0)


## The man coming up and a new pitcher are noticed here (their lower thirds).
func _follow_men() -> void:
	var g := scene.game
	if _live_from < 0.0:
		_live_from = now()
	var f := g.fielding()
	var pid := g.pitcher_id()
	if pid != _seen_pitchers[f]:
		if _seen_pitchers[f] != "":
			_pitcher_at = now()
			_pitcher_id = pid
			# Brought in by a scene: his card comes up as he gets to the mound.
			var b := scene.broadcast
			if b != null and b.showing(Broadcast.Kind.PITCHER_CHANGE) and scene.field_scenes != null and scene.field_scenes.kind == &"change":
				_pitcher_at += maxf(FieldScenes.CHANGE_CARD_AT - b.time, 0.0)
			var p := g.fielding_team().player(pid)
			if p != null:
				PortraitStudio.request(scene, p, scene.club(f), func(_t: Texture2D) -> void: pass)
		_seen_pitchers[f] = pid
	var bid := g.batter_id()
	if bid != _seen_batter:
		_seen_batter = bid
		_batter_waiting = true
		var p := g.batting_team().player(bid)
		if p != null:
			PortraitStudio.request(scene, p, scene.club(g.batting()), func(_t: Texture2D) -> void: pass)
	# His lower third starts once he is seen at the plate (not over the end of the last play, a
	# home run's trot or a replay), and after a new pitcher's.
	if _batter_waiting and scene._play_time < 0.0 and scene.plate_marks_visible() and not scene.cutaway_showing() and (scene.broadcast == null or scene.broadcast.current == null or scene.broadcast.current.kind == Broadcast.Kind.BATTER):
		_batter_waiting = false
		_batter_at = now() if now() - _pitcher_at >= INTRO else _pitcher_at + INTRO


## How far the batter's lower third is shown (0..1); it goes once the first pitch is on its way
## or a play is on.
func batter_intro() -> float:
	if scene._play_time >= 0.0 or not scene.plate_marks_visible() or scene.bottom_bar.detail:
		return 0.0
	var t := now() - _batter_at
	if t > 1.0 and _pitch_in_flight():
		return 0.0
	return presence(t, INTRO, 0.25, 0.3)


func pitcher_intro() -> float:
	if _pitcher_id != scene.game.pitcher_id() or scene._play_time >= 0.0 or scene.bottom_bar.detail:
		return 0.0
	return presence(now() - _pitcher_at, INTRO, 0.25, 0.3)


func _pitch_in_flight() -> bool:
	var d := scene.duel
	return d != null and d.pitch != null and d.phase == PitchDuel.Phase.FLIGHT


## How far the last pitch's speed is shown: from its end until a new pitch is on its way.
func pitch_shown() -> float:
	if scene.last_pitch.is_empty() or scene._play_time >= 0.0:
		return 0.0
	var t := since(scene.last_pitch)
	if t > 0.4 and _pitch_in_flight():
		return 0.0
	return presence(t, PITCH_SHOWN)


func result_shown() -> float:
	if scene.last_result.is_empty():
		return 0.0
	return presence(since(scene.last_result), RESULT_SHOWN, 0.18, 0.35)


## The controls in full: for the first seconds of the game and while Tab is held.
func hints_shown() -> float:
	if scene.bottom_bar != null and scene.bottom_bar.detail:
		return 1.0
	return presence(now() - _live_from, HINTS_FIRST, 0.3, 0.6)


## A line the umpire or the game says over the play (a pitch-clock violation, "인필드 플라이", an
## injury, the end of the game): the old banner, without the pitch's call or the play's line
## (those have their own pieces).
func notice() -> String:
	if scene.banner_time <= 0.0 or scene.banner == "" or scene.banner == scene.last_text:
		return ""
	if CALL_COLOURS.has(scene.banner) or scene.banner == str(scene.last_pitch.get("call", "")):
		return ""
	return scene.banner


# --- The game's facts ---


func batter() -> Player:
	return scene.game.batting_team().player(scene.game.batter_id())


func pitcher() -> Player:
	return scene.game.fielding_team().player(scene.game.pitcher_id())


func pitch_count() -> int:
	return int(scene.game.pitch_counts.get(scene.game.pitcher_id(), 0))


## "1번 · 유격수 · 우타".
func batter_head(p: Player) -> String:
	var g := scene.game
	var team := g.batting_team()
	var slot := team.slot_of(p.id)
	var pos := team.lineup[slot].position if slot >= 0 else Position.Kind.DH
	var throws := pitcher()
	var side := p.batting_side(throws.throws if throws != null else &"R")
	return "%d번 · %s · %s타" % [slot + 1, Position.name_of(pos), "좌" if side == &"L" else "우"]


## "선발 · 우투" / "구원 · 좌투".
func pitcher_head(p: Player) -> String:
	var starter := p.id == scene.game.fielding_team().starter_id
	return "%s · %s투" % ["선발" if starter else "구원", "좌" if p.throws == &"L" else "우"]


## The batter's day: "2타수 1안타", "첫 타석".
func batter_today(p: Player) -> String:
	return BottomBar.today_batting(scene.scorer.book.bat(p.id))


## The pitcher's day: "3⅔이닝 1실점 4삼진".
func pitcher_today(p: Player) -> String:
	var line := scene.scorer.book.pitch(p.id)
	return "%s이닝 %d실점 %d탈삼진" % [line.innings_text(), line.runs, line.strikeouts]


## His plate appearances today, as a broadcast lists them.
func batter_plays(p: Player) -> PackedStringArray:
	return scene.pa_lines.get(p.id, PackedStringArray())


## Four figures for a lower third: his season (the game's, else his real one), else what he is
## (named in Korean: no "OVR").
func season_items(p: Player) -> Array:
	var out: Array = []
	for item: Array in scene.season_figures(p):
		out.append([("종합" if str(item[0]) == "OVR" else str(item[0])), str(item[1])])
	return out


## Whether the figures are a season's (or ratings).
func has_season(p: Player) -> bool:
	var items := scene.season_figures(p)
	return not items.is_empty() and str(items[0][0]) != "OVR"


func stamina_left(p: Player) -> float:
	return BottomBar.stamina_left(p, pitch_count(), p.id == scene.game.fielding_team().starter_id)


# --- Colour ---


## A club's colour for a flat block that white text sits on: its main colour, deepened when it
## is too light for white letters.
static func block(club: Team) -> Color:
	if club == null:
		return Color(0.25, 0.27, 0.32)
	var c := club.primary
	if c.get_luminance() > 0.55:
		c = club.secondary if club.secondary.get_luminance() < 0.45 else c.darkened(0.5)
	return Color(c, 1.0)


## A second colour of the club that shows against its block (a stripe, a rule).
static func trim(club: Team) -> Color:
	if club == null:
		return Color(0.8, 0.8, 0.82)
	var base := block(club)
	for c: Color in [club.accent, club.secondary]:
		if absf(c.get_luminance() - base.get_luminance()) > 0.18:
			return c
	return Color.WHITE


# --- Drawing ---


## Text without an outline (it sits on a plate).
func say(at: Vector2, line: String, font_size: int, colour: Color, weight: int = 700, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	line_at(HudCanvas.hud_face(weight), at, line, align, width, font_size, colour)


func say_width(line: String, font_size: int, weight: int = 700) -> float:
	return shaped(HudCanvas.hud_face(weight), line, font_size).get_line_width()


## A figure without an outline.
func num(at: Vector2, line: String, font_size: int, colour: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, heavy: bool = true) -> void:
	line_at(HudCanvas.hud_figures(heavy), at, line, align, width, font_size, colour)


func num_width(line: String, font_size: int, heavy: bool = true) -> float:
	return shaped(HudCanvas.hud_figures(heavy), line, font_size).get_line_width()


## The largest size up to `font_size` at which a line fits `width`.
func fit(line: String, font_size: int, width: float, weight: int = 700, smallest: int = 12) -> int:
	var size := font_size
	while size > smallest and say_width(line, size, weight) > width:
		size -= 1
	return size


func box(r: Rect2, colour: Color) -> void:
	draw_rect(r, colour)


## The three bases as small squares on their corners, the occupied ones lit.
func bases(centre: Vector2, half: float, gap: float, lit: Color = RUNNER, empty: Color = Color(1, 1, 1, 0.5), filled_empty: Color = Color(1, 1, 1, 0.06)) -> void:
	var g := scene.game
	var step := half * 2.0 * 0.7071 + gap
	var spots: Array[Vector2] = [centre + Vector2(step, 0.0), centre + Vector2(0.0, -step), centre + Vector2(-step, 0.0)]
	for b: int in 3:
		var p := spots[b]
		var pts := PackedVector2Array([p + Vector2(0.0, -half * 1.4142), p + Vector2(half * 1.4142, 0.0), p + Vector2(0.0, half * 1.4142), p + Vector2(-half * 1.4142, 0.0)])
		var on := not g.base_empty(b + 1)
		draw_colored_polygon(pts, lit if on else filled_empty)
		if not on:
			pts.append(pts[0])
			draw_polyline(pts, empty, 1.5, true)


## Lamps in a row: `count` of them, the first `lit` in the colour.
func lamps(at: Vector2, count: int, lit: int, colour: Color, radius: float, gap: float, off: Color = LAMP_OFF) -> void:
	for i: int in count:
		draw_circle(at + Vector2(i * (radius * 2.0 + gap), 0.0), radius, colour if i < lit else off)


## The zone from the catcher's side with this plate appearance's pitches numbered in order and
## coloured by kind, in `rect` (the zone takes its middle).
func pitch_zone(rect: Rect2, dot: float, ink: Color = Color(1, 1, 1, 0.5), font_size: int = 13) -> void:
	if scene.duel == null:
		return
	var zone := scene.duel.zone
	var zw := rect.size.x * 0.56
	var zh := rect.size.y * 0.6
	var z := Rect2(rect.get_center() - Vector2(zw, zh) * 0.5, Vector2(zw, zh))
	draw_rect(z, Color(1, 1, 1, 0.05))
	for i: int in 4:
		var x := z.position.x + zw * i / 3.0
		var y := z.position.y + zh * i / 3.0
		var a := ink.a if i % 3 == 0 else ink.a * 0.35
		draw_line(Vector2(x, z.position.y), Vector2(x, z.end.y), Color(ink, a), 1.2)
		draw_line(Vector2(z.position.x, y), Vector2(z.end.x, y), Color(ink, a), 1.2)
	for i: int in scene.pa_pitches.size():
		var p: MatchScene.TrackedPitch = scene.pa_pitches[i]
		var at := PitchTrack.to_panel(z, zone, p.x, p.z).clamp(rect.position + Vector2(dot, dot), rect.end - Vector2(dot, dot))
		var last := i == scene.pa_pitches.size() - 1
		draw_circle(at, dot, UiTheme.pitch_color(p.family))
		if last:
			draw_arc(at, dot + 2.0, 0.0, TAU, 24, Color.WHITE, 2.0, true)
		num(at + Vector2(-dot, font_size * 0.36), str(i + 1), font_size, DARK, HORIZONTAL_ALIGNMENT_CENTER, dot * 2.0)


## Whether the pitch locations box is shown: between pitches and in flight, not in a play, a
## cut-away or under the Tab cards.
## The pitch tracker: from the at-bat's first pitch on (before it an empty zone stood open
## beside the batter: the design review, 2026-12-01).
func track_visible() -> bool:
	return scene.duel != null and not scene.pa_pitches.is_empty() and not scene.bottom_bar.detail and scene._play_time < 0.0 and not scene.trot_showing() and not scene.cutaway_showing()


## The pitch's kinds as dots with names, for under a zone.
func pitch_key(at: Vector2, font_size: int, colour: Color, spacing: float) -> void:
	var items: Array = [["직구", UiTheme.FASTBALL], ["변화구", UiTheme.BREAKING], ["체인지업", UiTheme.OFFSPEED]]
	var x := at.x
	for item: Array in items:
		draw_circle(Vector2(x + 4.0, at.y - font_size * 0.32), 4.0, item[1])
		say(Vector2(x + 12.0, at.y), str(item[0]), font_size, colour, 500)
		x += spacing


## A small key as a game shows it: a light cap with the key's name, the action after it.
## Returns the width taken.
func key(at: Vector2, name: String, action: String, font_size: int, cap: Color = Color(1, 1, 1, 0.9), ink: Color = DARK, label: Color = SOFT) -> float:
	var kw := maxf(num_width(name, font_size) + 12.0, font_size + 8.0)
	var r := Rect2(at + Vector2(0.0, -font_size - 2.0), Vector2(kw, font_size + 7.0))
	draw_rect(r, cap)
	num(Vector2(r.position.x, at.y + 1.0), name, font_size, ink, HORIZONTAL_ALIGNMENT_CENTER, kw)
	if action == "":
		return kw + 14.0
	say(at + Vector2(kw + 7.0, 0.0), action, font_size, label, 500)
	return kw + 7.0 + say_width(action, font_size, 500) + 18.0


## A line of keys ("Space 번트   F 작전·교체", items two spaces apart), its width.
func keys_width(line: String, font_size: int) -> float:
	var w := 0.0
	for item: PackedStringArray in HudCanvas.key_items(line):
		w += maxf(num_width(item[0], font_size) + 12.0, font_size + 8.0) + 7.0 + say_width(item[1], font_size, 500) + 18.0
	return w


func keys_line(at: Vector2, line: String, font_size: int, cap: Color = Color(1, 1, 1, 0.9), ink: Color = DARK, label: Color = SOFT) -> void:
	var x := at.x
	for item: PackedStringArray in HudCanvas.key_items(line):
		x += key(Vector2(x, at.y), item[0], item[1], font_size, cap, ink, label)


## The controls for now: the scene's keys and Tab.
func hint_text() -> String:
	return scene.help_keys() + "   Tab 선수 정보"


## The small picture at the top right in a plain frame, its label under it.
func pip_frame(label_colour: Color = BG) -> void:
	var pip := scene.pip_rect
	if pip == null or not pip.visible:
		return
	var r := Rect2(from_screen(pip.position), pip.size / k)
	var edge := r.grow(3.0)
	draw_rect(edge, label_colour, false, 3.0)
	var label := "주자 리드" if scene.game.runners_on() > 0 else "마운드"
	var w := say_width(label, 15, 700) + 24.0
	var tab := Rect2(Vector2(edge.end.x - w, edge.end.y), Vector2(w, 26.0))
	draw_rect(tab, label_colour)
	say(tab.position + Vector2(0.0, 19.0), label, 15, Color.WHITE, 700, HORIZONTAL_ALIGNMENT_CENTER, w)


## A face for a lower third: the man's portrait if it has been drawn, else his number large.
func portrait(p: Player, side: int, r: Rect2, fallback_colour: Color, a: float = 1.0) -> void:
	var face := PortraitStudio.cached(p, scene.club(side))
	if face != null:
		draw_texture_rect(face, r, false, Color(1, 1, 1, a))
	else:
		num(Vector2(r.position.x, r.position.y + r.size.y * 0.72), str(p.number), int(r.size.y * 0.62), Color(fallback_colour, a), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


## The pitch clock (seconds left), red in its last five.
func clock_text() -> String:
	return str(ceili(scene.pitch_clock)) if scene.pitch_clock >= 0.0 else ""


func clock_urgent() -> bool:
	return scene.pitch_clock >= 0.0 and scene.pitch_clock <= 5.0
