class_name GameHud
extends BroadcastHud
## The console game's look (HudCanvas.look &"game"; NEXON Football Gothic), laid out as 2K14
## had its game screen: a slim bar at the top centre with the two clubs at its ends and the
## inning between them, the bases and the count in a small box at the top left, one thin strip
## along the foot with the pitcher at the left and the batter at the right, the pitch tracking
## box at the right. A pitch's speed and a play's result drop under the bar; a man coming up
## gets a card that rises from his end of the strip.

const BAR := Vector2(780.0, 46.0)
const BAR_Y := 14.0
const SIDE_W := 326.0
const SCORE_W := 62.0
## The bases and the count, at the bar's left end (one glance for the score and the count: the
## user, 2026-11-30, chose this look for how easily it reads).
const SIT_W := 262.0
const GAP := 4.0
const STRIP := 40.0
const CARD := Vector2(600.0, 108.0)
const TRACK := Vector2(190.0, 232.0)


func draw_look() -> void:
	var g := scene.game
	# The bar in the middle of the top, as 2K14 had it; the situation against its left end.
	var bx := (view.x - BAR.x) * 0.5
	_situation(Rect2(Vector2(bx - GAP - SIT_W, BAR_Y), Vector2(SIT_W, BAR.y)), g)
	_bar(bx, g)
	if clock_text() != "":
		var c := Rect2(Vector2(bx + BAR.x + GAP, BAR_Y), Vector2(58.0, BAR.y))
		box(c, Color(LAMP_O, 0.95) if clock_urgent() else BG)
		num(c.position + Vector2(0.0, 36.0), clock_text(), 32, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, c.size.x)
	BroadcastHud.free_top_left = Vector2(24.0, BAR_Y)
	var under := Vector2(view.x * 0.5, BAR_Y + BAR.y + 6.0)
	if not _result(under):
		_pitch(under)
	_strip(g)
	var pa := pitcher_intro()
	if pa > 0.0:
		_card(pitcher(), g.fielding(), pa, true)
	var ba := batter_intro()
	if ba > 0.0:
		_card(batter(), g.batting(), ba, false)
	_track()
	pip_frame(BG)


# --- What stays ---


func _bar(x: float, g: GameState) -> void:
	var mid := BAR.x - 2.0 * SIDE_W
	for t: int in 2:
		var club := scene.club(t)
		var half := Rect2(Vector2(x if t == 0 else x + SIDE_W + mid, BAR_Y), Vector2(SIDE_W, BAR.y))
		box(half, BG)
		box(Rect2(Vector2(half.position.x, half.end.y - 4.0), Vector2(half.size.x, 4.0)), BroadcastHud.block(club))
		var score := Rect2(Vector2(half.end.x - SCORE_W if t == 0 else half.position.x, half.position.y), Vector2(SCORE_W, BAR.y - 4.0))
		box(score, BG_LIGHT)
		num(Vector2(score.position.x, score.position.y + 33.0), str(g.score[t]), 31, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, score.size.x)
		var lit := g.batting() == t or g.over
		var name := g.teams[t].short_name
		var mark := Rect2(Vector2(half.position.x + 8.0 if t == 0 else half.end.x - 42.0, half.position.y + 4.0), Vector2(34.0, 34.0))
		if club != null:
			Emblem.draw_emblem(self, club, mark)
		var room := SIDE_W - SCORE_W - 64.0
		var size := fit(name, 21, room, 800)
		if t == 0:
			say(Vector2(mark.end.x + 10.0, half.position.y + 29.0), name, size, Color.WHITE if lit else SOFT, 800)
		else:
			say(Vector2(score.end.x + 12.0, half.position.y + 29.0), name, size, Color.WHITE if lit else SOFT, 800, HORIZONTAL_ALIGNMENT_RIGHT, mark.position.x - score.end.x - 22.0)
	var inning := Rect2(Vector2(x + SIDE_W, BAR_Y), Vector2(mid, BAR.y))
	box(inning, Color(0.17, 0.18, 0.21, 0.95))
	say(Vector2(inning.position.x, inning.position.y + 29.0), "%d회%s" % [g.inning, "초" if g.top else "말"], 20, Color.WHITE, 800, HORIZONTAL_ALIGNMENT_CENTER, inning.size.x)


## The small field with the runners, then the ball, strike and out lamps in one row.
func _situation(r: Rect2, g: GameState) -> void:
	box(r, BG)
	var c := r.position + Vector2(30.0, r.size.y * 0.5)
	var d := 19.0
	draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -d), c + Vector2(d, 0.0), c + Vector2(0.0, d), c + Vector2(-d, 0.0)]), Color(0.2, 0.45, 0.24))
	var dirt := d * 0.55
	draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -dirt), c + Vector2(dirt, 0.0), c + Vector2(0.0, dirt), c + Vector2(-dirt, 0.0)]), Color(0.55, 0.4, 0.27))
	var corners: Array[Vector2] = [c + Vector2(d - 4.0, 0.0), c + Vector2(0.0, -d + 4.0), c + Vector2(-d + 4.0, 0.0)]
	for b: int in 3:
		var p := corners[b]
		var h := 5.5
		var on := not g.base_empty(b + 1)
		var pts := PackedVector2Array([p + Vector2(0.0, -h), p + Vector2(h, 0.0), p + Vector2(0.0, h), p + Vector2(-h, 0.0)])
		draw_colored_polygon(pts, RUNNER if on else Color(1, 1, 1, 0.85))
	var x := r.position.x + 64.0
	var y := r.position.y + r.size.y * 0.5
	var rows: Array = [["B", 3, g.balls, LAMP_B], ["S", 2, g.strikes, LAMP_S], ["O", 2, g.outs, LAMP_O]]
	for row: Array in rows:
		num(Vector2(x, y + 7.0), str(row[0]), 19, SOFT)
		x += num_width(str(row[0]), 19) + 5.0
		lamps(Vector2(x + 6.5, y), int(row[1]), int(row[2]), row[3], 6.5, 3.5)
		x += int(row[1]) * 16.5 + 12.0


## The foot: the pitcher at the left, the batter at the right, the keys between them.
func _strip(g: GameState) -> void:
	var r := Rect2(Vector2(0.0, view.y - STRIP), Vector2(view.x, STRIP))
	box(r, BG)
	var base := r.position.y + 27.0
	var p := pitcher()
	var fclub := scene.club(g.fielding())
	box(Rect2(r.position, Vector2(8.0, STRIP)), BroadcastHud.block(fclub))
	var x := 20.0
	if fclub != null:
		Emblem.draw_emblem(self, fclub, Rect2(Vector2(x, r.position.y + 5.0), Vector2(30.0, 30.0)))
	x += 40.0
	if p != null:
		say(Vector2(x, base), pitcher_head(p).split(" · ")[0], 15, SOFT, 500)
		x += say_width(pitcher_head(p).split(" · ")[0], 15, 500) + 10.0
		num(Vector2(x, base + 1.0), str(p.number), 21, RUNNER)
		x += num_width(str(p.number), 21) + 8.0
		say(Vector2(x, base), p.name, 20, Color.WHITE, 800)
		x += say_width(p.name, 20, 800) + 18.0
		say(Vector2(x, base), "투구", 15, SOFT, 500)
		x += say_width("투구", 15, 500) + 6.0
		num(Vector2(x, base + 1.0), str(pitch_count()), 21, Color.WHITE)
		x += num_width(str(pitch_count()), 21) + 16.0
		var left := stamina_left(p)
		var bar := Rect2(Vector2(x, r.position.y + 16.0), Vector2(76.0, 8.0))
		box(bar, Color(1, 1, 1, 0.12))
		var tint := LAMP_B if left > 0.5 else (LAMP_S if left > 0.25 else LAMP_O)
		box(Rect2(bar.position, Vector2(bar.size.x * left, bar.size.y)), tint)
	var b := batter()
	var bclub := scene.club(g.batting())
	box(Rect2(Vector2(view.x - 8.0, r.position.y), Vector2(8.0, STRIP)), BroadcastHud.block(bclub))
	var rx := view.x - 20.0
	if bclub != null:
		Emblem.draw_emblem(self, bclub, Rect2(Vector2(rx - 30.0, r.position.y + 5.0), Vector2(30.0, 30.0)))
	rx -= 40.0
	if b != null:
		var day := batter_today(b)
		var head := batter_head(b).replace(" · ", " ")
		rx -= say_width(b.name, 20, 800)
		say(Vector2(rx, base), b.name, 20, Color.WHITE, 800)
		rx -= num_width(str(b.number), 21) + 8.0
		num(Vector2(rx, base + 1.0), str(b.number), 21, RUNNER)
		rx -= say_width(head, 15, 500) + 10.0
		say(Vector2(rx, base), head, 15, SOFT, 500)
		rx -= say_width(day, 16, 600) + 20.0
		say(Vector2(rx, base), day, 16, Color.WHITE, 600)
	# The keys: in full for the first seconds and while Tab is held, else a note.
	var a := hints_shown()
	if a > 0.0:
		var line := hint_text()
		var w := keys_width(line, 14)
		keys_line(Vector2((view.x - w) * 0.5, base), line, 14, Color(1, 1, 1, 0.9 * a), Color(DARK, a), Color(SOFT, SOFT.a * a))
	elif scene.human_bats() and scene.steal_base() > 0:
		# (Set: said until the pitch, so he knows his runner will go.)
		var line := "도루 예약됨   Shift 취소" if scene.steal_reserved() > 0 else "Shift 도루 예약   Tab 정보"
		keys_line(Vector2((view.x - keys_width(line, 14)) * 0.5, base), line, 14)
	else:
		var line := "Tab 정보   Esc 메뉴"
		keys_line(Vector2((view.x - keys_width(line, 13)) * 0.5, base), line, 13, Color(1, 1, 1, 0.55), DARK, Color(1, 1, 1, 0.5))


# --- What comes and goes ---


## The pitch's speed under the bar's middle.
func _pitch(at: Vector2) -> void:
	var a := pitch_shown()
	if a <= 0.0:
		return
	var lp := scene.last_pitch
	var speed := "%d" % roundi(float(lp.get("speed", 0.0)))
	var label := str(lp.get("label", ""))
	var call := str(lp.get("call", ""))
	var timing: String = BroadcastHud.TIMING_TEXT.get(lp.get("timing", &""), "")
	var parts := num_width(speed, 28) + 4.0 + num_width("km/h", 14) + 14.0 + say_width(label, 16, 700)
	var call_w := say_width(call, 14, 800) + 18.0 if call != "" else 0.0
	var timing_w := say_width(timing, 13, 700) + 16.0 if timing != "" else 0.0
	var w := 28.0 + parts + (call_w + 12.0 if call_w > 0.0 else 0.0) + (timing_w + 6.0 if timing_w > 0.0 else 0.0)
	var drop := (1.0 - BroadcastHud.ease_in(a)) * -10.0
	var r := Rect2(Vector2(at.x - w * 0.5, at.y + drop), Vector2(w, 36.0))
	box(r, Color(BG, BG.a * a))
	var x := r.position.x + 14.0
	num(Vector2(x, r.position.y + 29.0), speed, 28, Color(1, 1, 1, a))
	x += num_width(speed, 28) + 4.0
	num(Vector2(x, r.position.y + 28.0), "km/h", 14, Color(SOFT, SOFT.a * a))
	x += num_width("km/h", 14) + 14.0
	say(Vector2(x, r.position.y + 25.0), label, 16, Color(1, 1, 1, a), 700)
	x += say_width(label, 16, 700) + 12.0
	if call != "":
		var chip := Rect2(Vector2(x, r.position.y + 7.0), Vector2(call_w, 22.0))
		box(chip, Color(BroadcastHud.CALL_COLOURS.get(call, Color.WHITE), a))
		say(Vector2(chip.position.x, chip.position.y + 17.0), call, 14, Color(DARK, a), 800, HORIZONTAL_ALIGNMENT_CENTER, chip.size.x)
		x += call_w + 6.0
	if timing != "":
		var chip := Rect2(Vector2(x, r.position.y + 7.0), Vector2(timing_w, 22.0))
		box(chip, Color(1, 1, 1, 0.14 * a))
		say(Vector2(chip.position.x, chip.position.y + 17.0), timing, 13, Color(1, 1, 1, a), 700, HORIZONTAL_ALIGNMENT_CENTER, chip.size.x)


## The play's result under the bar's middle (or a notice); true when something was shown.
func _result(at: Vector2) -> bool:
	var a := result_shown()
	var line := ""
	var side := -1
	var big := false
	var runs := 0
	if a > 0.0:
		var lr := scene.last_result
		line = str(lr.get("text", ""))
		side = int(lr.get("side", -1))
		runs = int(lr.get("runs", 0))
		big = int(lr.get("kind", -1)) == PaResult.Kind.HOME_RUN
	else:
		line = notice()
		a = clampf(scene.banner_time / 0.3, 0.0, 1.0)
	if line == "" or a <= 0.0:
		return false
	var club := scene.club(side) if side >= 0 else null
	var runs_text := "%d득점" % runs if runs > 0 and not big else ""
	var rw := say_width(runs_text, 15, 800) + 18.0 if runs_text != "" else 0.0
	var w := say_width(line, 23, 800) + 48.0 + (rw + 10.0 if rw > 0.0 else 0.0)
	var drop := (1.0 - BroadcastHud.ease_in(a)) * -10.0
	var r := Rect2(Vector2(at.x - w * 0.5, at.y + drop), Vector2(w, 40.0))
	var fill := BroadcastHud.block(club) if big else (PAPER if side >= 0 else BG)
	box(r, Color(fill, a))
	if side >= 0 and not big:
		box(Rect2(r.position, Vector2(6.0, r.size.y)), Color(BroadcastHud.block(club), a))
		box(Rect2(Vector2(r.end.x - 6.0, r.position.y), Vector2(6.0, r.size.y)), Color(BroadcastHud.block(club), a))
	var ink := Color.WHITE if big or side < 0 else DARK
	say(Vector2(r.position.x + 24.0, r.position.y + 29.0), line, 23, Color(ink, a), 800)
	if runs_text != "":
		var chip := Rect2(Vector2(r.end.x - rw - 18.0, r.position.y + 8.0), Vector2(rw, 24.0))
		box(chip, Color(BroadcastHud.block(club), a))
		say(Vector2(chip.position.x, chip.position.y + 18.0), runs_text, 15, Color(1, 1, 1, a), 800, HORIZONTAL_ALIGNMENT_CENTER, chip.size.x)
	return true


## A man's card rising from his end of the strip: the pitcher's at the left, the batter's at
## the right.
func _card(p: Player, side: int, a: float, is_pitcher: bool) -> void:
	if p == null:
		return
	var club := scene.club(side)
	var e := BroadcastHud.ease_in(a)
	var x := 24.0 if is_pitcher else view.x - 24.0 - CARD.x
	var r := Rect2(Vector2(x, view.y - STRIP - 10.0 - CARD.y + (1.0 - e) * 40.0), CARD)
	box(r, Color(BG, BG.a * a))
	box(Rect2(r.position, Vector2(r.size.x, 4.0)), Color(BroadcastHud.block(club), a))
	var face := Rect2(r.position + Vector2(10.0, 10.0), Vector2(94.0, 94.0))
	box(face, Color(BroadcastHud.block(club), a))
	portrait(p, side, face, Color(1, 1, 1, 0.85), a)
	var tx := face.end.x + 16.0
	var head := pitcher_head(p) if is_pitcher else batter_head(p)
	if is_pitcher:
		head = "투수 교체 · " + head
	elif scene.pinch_hitters.has(p.id) and not scene.pa_results.has(p.id):
		head = "대타 · " + head
	say(Vector2(tx, r.position.y + 32.0), head, 16, Color(SOFT, SOFT.a * a), 500)
	num(Vector2(tx, r.position.y + 72.0), str(p.number), 30, Color(RUNNER, a))
	say(Vector2(tx + num_width(str(p.number), 30) + 10.0, r.position.y + 71.0), p.name, fit(p.name, 32, 170.0, 800), Color(1, 1, 1, a), 800)
	var day := ""
	if is_pitcher:
		day = "오늘 " + pitcher_today(p) if scene.scorer.book.pitch(p.id).outs > 0 else "오늘 첫 등판"
	else:
		var plays := batter_plays(p)
		day = "오늘 첫 타석" if plays.is_empty() else "오늘  " + " · ".join(plays)
	say(Vector2(tx, r.position.y + 98.0), day, fit(day, 15, 210.0, 500), Color(SOFT, SOFT.a * a), 500)
	var items := season_items(p)
	var cell := 72.0
	var sx := r.end.x - 12.0 - cell * items.size()
	box(Rect2(Vector2(sx - 6.0, r.position.y + 16.0), Vector2(cell * items.size() + 6.0, 80.0)), Color(1, 1, 1, 0.05 * a))
	for i: int in items.size():
		var item: Array = items[i]
		var cx := sx + cell * i
		say(Vector2(cx, r.position.y + 42.0), str(item[0]), 15, Color(SOFT, SOFT.a * a), 500, HORIZONTAL_ALIGNMENT_CENTER, cell)
		num(Vector2(cx, r.position.y + 82.0), str(item[1]), 30, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, cell)


func _track() -> void:
	if not track_visible():
		return
	# (Under the pitch wheel when the player pitches: the wheel has the right's middle.)
	var r := Rect2(Vector2(view.x - 24.0 - TRACK.x, 660.0 if scene.human_pitches() else 300.0), TRACK)
	box(r, Color(BG, 0.86))
	var head := Rect2(r.position, Vector2(r.size.x, 28.0))
	box(head, BG_LIGHT)
	say(head.position + Vector2(12.0, 20.0), "투구 추적", 14, Color.WHITE, 700)
	say(Vector2(head.position.x, head.position.y + 20.0), "현재 타석", 12, SOFT, 500, HORIZONTAL_ALIGNMENT_RIGHT, head.size.x - 10.0)
	pitch_zone(Rect2(r.position + Vector2(10.0, 34.0), Vector2(r.size.x - 20.0, r.size.y - 62.0)), 10.0, Color(1, 1, 1, 0.5), 12)
	pitch_key(Vector2(r.position.x + 12.0, r.end.y - 10.0), 11, SOFT, 58.0)
