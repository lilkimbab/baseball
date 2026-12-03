class_name PlayOverlay
extends HudCanvas
## What the screen shows while a ball is in play: the bases marked on
## the field, where a fly ball will come down, an edge that lights up toward a ball off the
## screen, the runners on a small diamond, and the umpire's call on a close play. When the
## player's team is in the field, the throw keys and the gauge, and a gold ring under the fielder
## only while he is the player's own to move (a fielder who plays the ball by himself gets no
## mark: the user, 2026-11-23); at bat, the running keys (S12).
## The other side's fielding is only watched: nothing is drawn on it. A slow-motion highlight
## is a clean picture: only the call is drawn over it.

## Calls closer than this (seconds between ball and runner) are shown.
const CLOSE := 0.25
const CALL_SHOWN := 1.1

var scene: MatchScene


func _draw_hud() -> void:
	if scene == null or scene._play == null or scene._play_time < 0.0:
		return
	begin()
	var t := scene._play_time
	var tl := scene._play.timeline
	# A home run's trot can be skipped.
	if scene.hr_trot_on():
		var line := Rect2(Vector2(view.x - 230.0, view.y - BottomBar.HEIGHT - 58.0), Vector2(200.0, 40.0))
		panel(line)
		keycaps(line.position + Vector2(0.0, 26.0), "Space 건너뛰기", line.size.x, 16)
	var h := scene.highlight()
	if h != null:
		if h.kind == PlayHighlight.Kind.CLOSE_PLAY:
			_close_call(t, h)
		else:
			_call(t)
		return
	_base_markers()
	_landing_spot(t)
	_fielder_ring(tl, t)
	_edge_glow(scene.ball_position(t))
	_mini_diamond(tl, t)
	_call(t)
	_controls()


## (Its marks are drawn over the field: edged in every look.)
func edged() -> bool:
	return true


func _project(field_pos: Vector3) -> Vector2:
	return from_screen(scene.camera.unproject_position(Field.to_world(field_pos)))


func _in_front(field_pos: Vector3) -> bool:
	return not scene.camera.is_position_behind(Field.to_world(field_pos))


func _base_markers() -> void:
	var labels: Array[String] = ["1", "2", "3", "H"]
	for i: int in 4:
		var b := PlaySim.base_xy(i + 1)
		var at := Vector3(b.x, b.y, 1.3)
		if not _in_front(at):
			continue
		var p := _project(at)
		# Right beside the camera a point projects far off the screen (or to nothing).
		if not p.is_finite() or not Rect2(-view, view * 3.0).has_point(p):
			continue
		var r := 13.0
		var pts := PackedVector2Array([p + Vector2(0.0, -r), p + Vector2(r, 0.0), p + Vector2(0.0, r), p + Vector2(-r, 0.0)])
		draw_colored_polygon(pts, Color(UiTheme.GOLD, 0.85))
		text(p + Vector2(-13.0, 6.0), labels[i], 15, Color(0.05, 0.05, 0.08), HORIZONTAL_ALIGNMENT_CENTER, 26.0, 700)


## A ring where a ball in the air will first come down, until it does.
func _landing_spot(t: float) -> void:
	# (Always for a ball the player has to get under himself.)
	if not (Settings.landing_spot or scene.manual_chasing()) or not scene.landing_known or t > scene.landing_time:
		return
	var at := scene.landing_point
	if not _in_front(at):
		return
	var p := _project(at)
	var edge := _project(at + Vector3(1.2, 0.0, 0.0))
	var r := maxf(p.distance_to(edge), 8.0)
	var pulse := 0.6 + 0.4 * sin(t * 8.0)
	draw_arc(p, r, 0.0, TAU, 40, Color(UiTheme.GOLD, pulse), 3.0, true)
	draw_arc(p, r * 0.45, 0.0, TAU, 24, Color(UiTheme.GOLD, pulse * 0.7), 2.0, true)


## The player's own fielder: a ring at his feet and a marker over his head while he is the
## player's to move. Seen through his own eyes (the fielder's view) there is no figure to
## mark: the catch key and the glove's ring are shown at the top of the picture instead.
func _fielder_ring(_tl: PlayTimeline, _t: float) -> void:
	if not scene._controls_fielding():
		return
	var own := scene.manual_fielder()
	if own == null:
		return
	var at := Vector3(own.pos.x, own.pos.y, 0.0)
	var eyes := scene.fielder_view_on()
	if not eyes and not _in_front(at):
		return
	var p := Vector2(view.x * 0.5, view.y * 0.5) if eyes else _project(at)
	if not eyes:
		var edge := _project(at + Vector3(0.8, 0.0, 0.0))
		var r := maxf(p.distance_to(edge), 9.0)
		draw_arc(p, r, 0.0, TAU, 32, UiTheme.GOLD, 3.5, true)
	if scene.manual_chasing():
		var head := Vector2(view.x * 0.5, 210.0) if eyes else _project(at + Vector3(0.0, 0.0, 2.3))
		var t_now := scene._play_time
		if own.glove_up(t_now):
			# The glove is up: a green ring round the marker while it stays up.
			draw_arc(head + Vector2(0.0, -30.0), 20.0, 0.0, TAU, 28, UiTheme.GREEN, 4.0, true)
		if own.catch_soon(t_now, scene.duel.path) and not own.glove_up(t_now):
			# The ball is about to reach him: the catch key, pulsing, over his head.
			var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 70.0)
			var cap := Rect2(head + Vector2(-20.0, -54.0), Vector2(40.0, 40.0))
			draw_rect(cap, Color(1.0, 1.0, 1.0, 0.9 * pulse))
			draw_rect(cap, Color(0.0, 0.0, 0.0, 0.6), false, 2.0)
			figure(Vector2(cap.position.x, cap.end.y - 9.0), "C", 30, Color(0.05, 0.05, 0.08), HORIZONTAL_ALIGNMENT_CENTER, cap.size.x)
		else:
			draw_colored_polygon(PackedVector2Array([head + Vector2(-9.0, -16.0), head + Vector2(9.0, -16.0), head]), UiTheme.GOLD)


## When the ball is off the screen, the edge toward it lights up.
func _edge_glow(ball: Vector3) -> void:
	var world := Field.to_world(ball)
	var behind := scene.camera.is_position_behind(world)
	var p := from_screen(scene.camera.unproject_position(world))
	if not behind and Rect2(Vector2.ZERO, view).has_point(p):
		return
	if behind:
		p = view - p
	var c := Color(UiTheme.GOLD, 0.55)
	var thick := 10.0
	if p.x < 0.0:
		draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(thick, view.y)), c)
	elif p.x > view.x:
		draw_rect(Rect2(Vector2(view.x - thick, 0.0), Vector2(thick, view.y)), c)
	if p.y < 0.0:
		draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(view.x, thick)), c)
	elif p.y > view.y:
		draw_rect(Rect2(Vector2(0.0, view.y - thick), Vector2(view.x, thick)), c)


## Top left: the diamond with the runners where they are now, numbered by batting order.
func _mini_diamond(tl: PlayTimeline, t: float) -> void:
	var classic := HudCanvas.look == &"classic"
	var box := Rect2(Vector2(Scorebug.AT.x, Scorebug.BOTTOM + 12.0) if classic else BroadcastHud.free_top_left, Vector2(190.0, 190.0))
	if classic:
		panel(box)
	else:
		draw_rect(box, BroadcastHud.BG)
	var centre := box.get_center() + Vector2(0.0, 48.0)
	var scale := 2.5
	var corners := PackedVector2Array()
	for b: int in [4, 1, 2, 3, 4]:
		var xy := PlaySim.base_xy(b)
		corners.append(centre + Vector2(xy.x, -xy.y) * scale)
	draw_polyline(corners, Color(1, 1, 1, 0.5), 2.0, true)
	for id: String in scene.runner_ids_in_play():
		var key := "R:%s" % id
		if not tl.tracks.has(key):
			continue
		var at := tl.position(key, t)
		var p := centre + Vector2(at.x, -at.y) * scale
		draw_circle(p, 11.0, UiTheme.ORANGE)
		text(p + Vector2(-11.0, 6.0), str(scene.order_of(id)), 14, Color(0.05, 0.05, 0.08), HORIZONTAL_ALIGNMENT_CENTER, 22.0, 700)
	var ball := scene.ball_position(t)
	draw_circle(centre + Vector2(ball.x, -ball.y) * scale, 4.0, UiTheme.INK)


## The umpire's call, for a moment after it is made, over its bag: a close one, a pickoff's
## (however clear: it is all there is to see), and each out of a double play, one and then the
## other (the user, 2026-12-03: a double play read as one out and a skip, "탁탁 아웃"이 아니라).
func _call(t: float) -> void:
	var outs := 0
	for c: PlayCall in scene._play.calls:
		if c.out:
			outs += 1
	for c: PlayCall in scene._play.calls:
		if t < c.time or t > c.time + CALL_SHOWN:
			continue
		var shown := c.margin < CLOSE or scene.pickoff_on() or (outs >= 2 and c.out)
		if not shown:
			continue
		call_badge(_over_bag(c.base), c.out, t - c.time, CALL_SHOWN, 1.0)


## Where a call over `base` is drawn: above the bag as the camera has it, kept inside the
## picture; the upper middle when the bag is out of it.
func _over_bag(base: int) -> Vector2:
	var fallback := Vector2(view.x * 0.5, view.y * 0.3)
	if base < 1:
		return fallback
	var bag := PlaySim.base_xy(base)
	var spot := Vector3(bag.x, bag.y, 2.6)
	if not _in_front(spot):
		return fallback
	var at := _project(spot)
	if not at.is_finite() or not Rect2(Vector2.ZERO, view).has_point(at):
		return fallback
	return Vector2(clampf(at.x, 200.0, view.x - 200.0), clampf(at.y, 120.0, view.y * 0.62))


## The call as a broadcast graphic (the user, 2026-12-03: "다른 게임을 참고해서 리얼하고 볼맛나는
## 디자인" — after the Korean mobile games' calls: a slanted broadcast strip that slides in with
## speed lines, the word in a heavy condensed italic, a smoky shadow under it to stand off the
## field): OUT in red, SAFE in blue. `centre` in the overlay's units, `seen` seconds since the
## call (as seen), `life` how long it stays, `size` 1 over a bag and larger for a close play.
const BADGE_IN := 0.14
const BADGE_OUT := 0.22


func call_badge(centre: Vector2, out: bool, seen: float, life: float, size: float) -> void:
	if seen < 0.0 or seen > life:
		return
	var word := "OUT" if out else "SAFE"
	var hot := Color(0.93, 0.16, 0.13) if out else Color(0.13, 0.58, 1.0)
	var deep := Color(0.32, 0.02, 0.03) if out else Color(0.02, 0.1, 0.3)
	var come := ease(clampf(seen / BADGE_IN, 0.0, 1.0), 0.3)
	var leave := clampf((seen - (life - BADGE_OUT)) / BADGE_OUT, 0.0, 1.0)
	var alpha := clampf(seen / 0.06, 0.0, 1.0) * (1.0 - leave)
	var font := UiTheme.numeric(true, true)
	var font_size := int(round(58.0 * size))
	var shaped_word := shaped(font, word, font_size)
	var word_w := shaped_word.get_line_width()
	var tall := 62.0 * size
	var wide := word_w + 96.0 * size
	var slant := tall * 0.32
	# In from the left, out to the right.
	var at := centre + Vector2(lerpf(-70.0 * size, 0.0, come) + 46.0 * size * leave, 0.0)
	# The smoke under it, thinning out to nothing at its edge (in a few even steps it showed as
	# a grey ring against the sky).
	for i: int in 14:
		var r := 1.0 - i * 0.055
		draw_set_transform(at * k, 0.0, Vector2(k * (wide * 0.6 * r), k * (tall * 1.05 * r)))
		draw_circle(Vector2.ZERO, 1.0, Color(0.0, 0.0, 0.02, 0.028 * alpha * (1.0 + i * 0.12)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	# Speed lines trailing it as it comes.
	var trail := (1.0 - come) * 0.9 + 0.1
	for i: int in 4:
		var y := at.y - tall * 0.36 + tall * 0.24 * i
		var length := (120.0 + 50.0 * ((i * 7) % 3)) * size * trail
		var x0 := at.x - wide * 0.5 - 14.0 * size - length + slant * (0.5 - (y - (at.y - tall * 0.5)) / tall)
		draw_line(Vector2(x0, y), Vector2(x0 + length, y), Color(hot.lightened(0.3), 0.55 * alpha * trail), 2.0 * size)
	# The strip: dark at its tail, the call's colour toward its head, a hairline top and foot.
	var a := Vector2(at.x - wide * 0.5, at.y - tall * 0.5)
	var b := Vector2(at.x + wide * 0.5, at.y + tall * 0.5)
	var strip := PackedVector2Array([Vector2(a.x + slant, a.y), Vector2(b.x + slant, a.y), Vector2(b.x - slant, b.y), Vector2(a.x - slant, b.y)])
	draw_polygon(strip, PackedColorArray([Color(deep, 0.92 * alpha), Color(hot.darkened(0.15), 0.92 * alpha), Color(hot.darkened(0.45), 0.92 * alpha), Color(deep.darkened(0.3), 0.92 * alpha)]))
	var gloss := PackedVector2Array([strip[0], strip[1], strip[1].lerp(strip[2], 0.42), strip[0].lerp(strip[3], 0.42)])
	draw_polygon(gloss, PackedColorArray([Color(1, 1, 1, 0.03 * alpha), Color(1, 1, 1, 0.16 * alpha), Color(1, 1, 1, 0.02 * alpha), Color(1, 1, 1, 0.0)]))
	draw_line(strip[0], strip[1], Color(hot.lightened(0.45), 0.95 * alpha), 2.5 * size)
	draw_line(strip[3], strip[2], Color(hot.lightened(0.2), 0.8 * alpha), 2.0 * size)
	# A shine across it once it is in.
	var sweep := clampf((seen - BADGE_IN * 0.7) / 0.28, 0.0, 1.0)
	if sweep > 0.0 and sweep < 1.0:
		var x := lerpf(a.x - slant, b.x + slant, sweep)
		var band := 26.0 * size
		var shine := PackedVector2Array([Vector2(x + slant, a.y), Vector2(x + slant + band, a.y), Vector2(x - slant + band, b.y), Vector2(x - slant, b.y)])
		draw_colored_polygon(shine, Color(1, 1, 1, 0.22 * alpha * sin(sweep * PI)))
	# The word: slammed down from larger, its own colour glowing round it, a dark drop under it.
	var grow := lerpf(1.35, 1.0, ease(clampf((seen - 0.02) / BADGE_IN, 0.0, 1.0), 0.35))
	draw_set_transform(at * k * (1.0 - grow), 0.0, Vector2(k * grow, k * grow))
	var base := Vector2(at.x - word_w * 0.5 + slant * 0.15, at.y + font_size * 0.36)
	var top := Vector2(base.x, base.y - shaped_word.get_line_ascent())
	shaped_word.draw(get_canvas_item(), top + Vector2(3.0, 4.0) * size, Color(0, 0, 0, 0.55 * alpha))
	shaped_word.draw_outline(get_canvas_item(), top, int(10.0 * size), Color(hot.lightened(0.1), 0.45 * alpha))
	shaped_word.draw_outline(get_canvas_item(), top, int(4.0 * size), Color(deep.darkened(0.4), 0.95 * alpha))
	shaped_word.draw(get_canvas_item(), top, Color(1.0, 1.0, 1.0, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))


## The call on a close play shown slowly (PlayHighlight CLOSE_PLAY), as the moment it is: large
## across the middle of the picture (the user, 2026-12-02: "on a close play, out or safe big in
## the middle with an effect, unlike the others") — a flash as it is made, a band opening across
## the screen in the call's colour, the word slammed down from larger, "SAFE" or "OUT" under it.
func _close_call(t: float, h: PlayHighlight) -> void:
	var call: PlayCall = null
	for c: PlayCall in scene._play.calls:
		if c.base == h.base and (call == null or absf(c.margin) < absf(call.margin)):
			call = c
	if call == null or t < call.time:
		return
	# Seconds as seen: the play runs at the highlight's pace through the call.
	var seen := (t - call.time) / maxf(h.pace, 0.05)
	var life := (h.until - call.time) / maxf(h.pace, 0.05) + 0.6
	# The flash as it is made.
	if seen < 0.16:
		draw_rect(Rect2(Vector2.ZERO, view), Color(1.0, 1.0, 1.0, 0.28 * (1.0 - seen / 0.16)))
	# (Above the play: the close camera has the bag in the lower part of the picture.)
	call_badge(Vector2(view.x * 0.5, view.y * 0.3), call.out, seen, life, 1.75)


## Bottom centre, until the fielder has the ball: where the throw can go and the gauge, or
## the runners' keys. What is chosen is lit.
func _controls() -> void:
	if not scene.choice_open():
		return
	var chosen := scene.choice()
	if scene._controls_fielding() and scene.manual_chasing():
		# Going after the ball himself: one slim line, low, out of the field's way. (The throw
		# panel sat in the middle of the outfield he had to see.)
		var line := Rect2(Vector2(view.x * 0.5 - 330.0, view.y - BottomBar.HEIGHT - 52.0), Vector2(660.0, 40.0))
		panel(line)
		keycaps(line.position + Vector2(0.0, 26.0), "WASD 야수 이동   C 잡기   Space 다이빙   ←↑→↓ 송구", line.size.x, 16)
		return
	# Throw: the bases and the gauge; running: the two keys (nothing explained in small print).
	var tall := 96.0 if scene._controls_fielding() else 56.0
	var box := Rect2(Vector2(view.x * 0.5 - 300.0, view.y - BottomBar.HEIGHT - 12.0 - tall), Vector2(600.0, tall))
	panel(box)
	if scene._controls_fielding():
		text(box.position + Vector2(20.0, 34.0), "송구", 20, UiTheme.GOLD, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700)
		var keys: Array[String] = ["→ 1루", "↑ 2루", "← 3루", "↓ 홈"]
		for i: int in 4:
			var base := i + 1
			var lit := chosen.throw_to == base or (scene.charge() >= 0.0 and scene.charging_base() == base)
			text(box.position + Vector2(100.0 + i * 120.0, 34.0), keys[i], 20, UiTheme.INK if lit else Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700 if lit else 500)
		# The gauge: let go in the green for a firm, accurate throw.
		var gauge := Rect2(box.position + Vector2(20.0, 60.0), Vector2(560.0, 22.0))
		draw_rect(gauge, Color(1, 1, 1, 0.12))
		var per := gauge.size.x / PlayChoice.FULL
		draw_rect(Rect2(gauge.position + Vector2(PlayChoice.GREEN.x * per, 0.0), Vector2((PlayChoice.GREEN.y - PlayChoice.GREEN.x) * per, gauge.size.y)), Color(UiTheme.GREEN, 0.35))
		var level := scene.charge() if scene.charge() >= 0.0 else (chosen.gauge if chosen.throw_to > 0 else 0.0)
		var hot := level > PlayChoice.GREEN.y
		draw_rect(Rect2(gauge.position, Vector2(level * per, gauge.size.y)), UiTheme.RED if hot else UiTheme.GOLD)
	elif scene._controls_running():
		text(box.position + Vector2(20.0, 34.0), "주루", 20, UiTheme.GOLD, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700)
		var go := chosen.running == 1
		var back := chosen.running == -1
		text(box.position + Vector2(100.0, 34.0), "E  모두 진루", 20, UiTheme.INK if go else Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700 if go else 500)
		text(box.position + Vector2(300.0, 34.0), "Q  모두 귀루", 20, UiTheme.INK if back else Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 700 if back else 500)
