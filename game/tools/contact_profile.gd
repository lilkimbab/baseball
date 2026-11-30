extends SceneTree
## The batted balls of the computer's batters, alone: plate appearances of single pitches (no field,
## no runners), pitched by the practice pitcher and decided by AiBatter, counted as the league
## counts them. Seconds where a league of games takes minutes, to set the swing's aim and timing
## (2026-11-29: the batted balls went up — launch angle 17-20 degrees, ground balls a third — after
## the batter was redone; MLB: launch angle 10-14, ground balls 43-47%, line drives ~24%, fly
## balls ~25%, pop-ups ~7%).
##
##   godot --headless --path game --script res://tools/contact_profile.gd -- [--pa 3000] [--seed 1]
##
## Each ball in play is also played out (PlaySim: bases empty, none out, average fielders where they
## stand) and the hits counted by kind of batted ball, beside Statcast's (MLB 2024): ground balls
## hit about .245, line drives .650, fly balls .215 (home runs among them), pop-ups .02; a ground
## ball that is a hit is mostly a single through the infield, about one in six an infield hit.

var _cfg: PhysicsConfig
var _field: AnalyticField
var _catalog: Dictionary[StringName, PitchType]
var _motion: MotionModel
var _alignment: FieldingAlignment
## By kind of batted ball: [balls, singles, doubles, triples, home runs, infield hits, errors].
var _plays: Dictionary = {}
## By pitch: [pitches, out of the zone, chased, swings, misses, in play, on the ground].
var _types: Dictionary = {}
## Ground balls by direction (10-degree bands, -45 = third-base line) and by exit speed (10 km/h):
## [balls, hits, extra-base hits, fielded by an outfielder first].
var _gb_spray: Dictionary = {}
var _gb_speed: Dictionary = {}
var _ld_spray: Dictionary = {}
## Exit speed by launch angle (10-degree bands): [balls, sum of km/h, sum of backspin rpm, sum of
## the backspin of Nathan's fit]. Statcast's (MLB): below -10 about 129 km/h, -10..0 138, 0..10
## 148, 10..30 153, 30..40 146, 40..50 135, above 50 121. The fit (his trajectory calculator, from
## which the batted-ball drag and lift come, docs/03 section 4.2): 2072 rpm x (mph / 100) x
## (launch angle - 7.2) / 20.3.
var _ev_by_la: Dictionary = {}
## Hits to the outfield (ground balls and line drives) by when the outfielder had the ball (0.5 s
## bands): [singles, doubles or more].
var _of_time: Dictionary = {}


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	var pas := int(str(args.get("pa", "3000")))
	var rng := Rng.new(int(str(args.get("seed", "1"))))
	_cfg = PhysicsConfigIO.load_default()
	_field = AnalyticField.create(FenceProfile.symmetric(100.0, 116.0, 122.0, 2.6))
	_catalog = PitchCatalogIO.load_default()
	_motion = MotionIO.load_default()
	_alignment = MotionIO.alignment()
	var n := {"pitches": 0, "swing": 0, "contact": 0, "foul": 0, "in_play": 0, "k": 0, "bb": 0, "pa": 0}
	var la: Array[float] = []
	var ev: Array[float] = []
	var tau_play: Array[float] = []
	var tau_foul: Array[float] = []
	var kinds := {"gb": 0, "ld": 0, "fb": 0, "pu": 0}
	var hard := 0
	for pa: int in pas:
		var balls := 0
		var strikes := 0
		n["pa"] += 1
		var last := -1.0
		while true:
			var duel := PitchDuel.new(_cfg, _field, _settings(), rng)
			duel.throw_pitch(AiPitcher.choose(_catalog, duel.zone, rng))
			AiBatter.decide(duel, balls, strikes, PackedInt32Array(), AiBatter.expected_speed(150.0, last), rng)
			last = duel.decision.type.speed_kmh * duel.decision.effort
			var guard := 0
			while not duel.is_over() and guard < 20000:
				duel.tick(BallFlight.DT)
				guard += 1
			n["pitches"] += 1
			if duel.swing != null:
				n["swing"] += 1
				if duel.swing.made_contact:
					n["contact"] += 1
			var tid := String(duel.decision.type.id)
			var t: Array = _types.get(tid, [0, 0, 0, 0, 0, 0, 0])
			var off := not duel.zone.contains(duel.pitch.plate_pos.x, duel.pitch.plate_pos.z, 0.0)
			t[0] += 1
			t[1] += 1 if off else 0
			t[2] += 1 if off and duel.swing != null else 0
			t[3] += 1 if duel.swing != null else 0
			t[4] += 1 if duel.swing != null and not duel.swing.made_contact else 0
			if duel.result == PitchDuel.Result.IN_PLAY or duel.result == PitchDuel.Result.HOME_RUN:
				t[5] += 1
				t[6] += 1 if duel.contact.launch_deg() < 10.0 else 0
			_types[tid] = t
			var r := duel.result
			if r == PitchDuel.Result.BALL:
				balls += 1
				if balls == 4:
					n["bb"] += 1
					break
			elif r == PitchDuel.Result.CALLED_STRIKE or r == PitchDuel.Result.SWINGING_STRIKE or r == PitchDuel.Result.FOUL_TIP:
				strikes += 1
				if strikes == 3:
					n["k"] += 1
					break
			elif r == PitchDuel.Result.FOUL:
				n["foul"] += 1
				tau_foul.append(duel.swing.tau)
				strikes = mini(strikes + 1, 2)
			elif r == PitchDuel.Result.IN_PLAY or r == PitchDuel.Result.HOME_RUN:
				n["in_play"] += 1
				tau_play.append(duel.swing.tau)
				var a := duel.contact.launch_deg()
				var v := duel.contact.exit_speed_kmh()
				la.append(a)
				ev.append(v)
				var lb := clampi(int(floor(a / 10.0)) * 10, -20, 60)
				var er: Array = _ev_by_la.get(lb, [0, 0.0, 0.0, 0.0])
				er[0] += 1
				er[1] += v
				var vh := Vector3(duel.contact.velocity.x, duel.contact.velocity.y, 0.0).normalized()
				er[2] += duel.contact.spin.dot(vh.cross(Vector3(0.0, 0.0, 1.0))) * 60.0 / TAU
				er[3] += 2072.0 * (v / 3.6 / 0.44704 / 100.0) * (a - 7.2) / 20.3
				_ev_by_la[lb] = er
				if v >= 153.0:
					hard += 1
				_play(duel, rng, "gb" if a < 10.0 else ("ld" if a < 25.0 else ("fb" if a < 50.0 else "pu")))
				if a < 10.0:
					kinds["gb"] += 1
				elif a < 25.0:
					kinds["ld"] += 1
				elif a < 50.0:
					kinds["fb"] += 1
				else:
					kinds["pu"] += 1
				break
			else:
				break
	var bip := maxf(la.size(), 1)
	print("contact_profile: %d PA · %.2f pitches/PA · K %.3f · BB %.3f · swing %.1f%% · contact %.1f%% · foul %.1f%% of pitches" % [
		n["pa"], float(n["pitches"]) / n["pa"], float(n["k"]) / n["pa"], float(n["bb"]) / n["pa"],
		100.0 * n["swing"] / maxf(n["pitches"], 1), 100.0 * n["contact"] / maxf(n["swing"], 1), 100.0 * n["foul"] / maxf(n["pitches"], 1)])
	print("contact_profile: %d in play · LA mean %.1f median %.1f sd %.1f · EV mean %.1f · hard (≥153) %.1f%%" % [
		la.size(), _mean(la), _median(la), _sd(la), _mean(ev), 100.0 * hard / bip])
	print("contact_profile: GB %.1f%% · LD %.1f%% · FB %.1f%% · PU %.1f%%" % [
		100.0 * kinds["gb"] / bip, 100.0 * kinds["ld"] / bip, 100.0 * kinds["fb"] / bip, 100.0 * kinds["pu"] / bip])
	for k: String in ["gb", "ld", "fb", "pu"]:
		var row: Array = _plays.get(k, [0, 0, 0, 0, 0, 0, 0])
		var hits: int = row[1] + row[2] + row[3] + row[4]
		var m := maxf(row[0], 1)
		print("contact_profile: %s %d · BA %.3f · 1B %.3f 2B %.3f 3B %.3f HR %.3f · infield hits %.0f%% of hits · errors %.3f" % [
			k.to_upper(), row[0], hits / m, row[1] / m, row[2] / m, row[3] / m, row[4] / m, 100.0 * row[5] / maxf(hits, 1), row[6] / m])
	var lks := _ev_by_la.keys()
	lks.sort()
	var lparts := PackedStringArray()
	for k: int in lks:
		var er: Array = _ev_by_la[k]
		lparts.append("%d: %.0f km/h %.0f rpm (fit %.0f) (%d)" % [k, er[1] / er[0], er[2] / er[0], er[3] / er[0], er[0]])
	print("contact_profile: EV and backspin by LA " + " · ".join(lparts))
	var sorted_ev := ev.duplicate()
	sorted_ev.sort()
	var pct := PackedStringArray()
	for q: float in [0.1, 0.25, 0.5, 0.75, 0.9]:
		pct.append("%d%% %.0f" % [roundi(q * 100.0), sorted_ev[int(q * (sorted_ev.size() - 1))]])
	print("contact_profile: EV percentiles " + " · ".join(pct))
	var tks := _of_time.keys()
	tks.sort()
	var tparts := PackedStringArray()
	for k: float in tks:
		var tr: Array = _of_time[k]
		tparts.append("%.1fs: %d/%d" % [k, tr[0], tr[1]])
	print("contact_profile: outfield hits on the ground/line by fielded time (singles/doubles+) " + " · ".join(tparts))
	for pair: Array in [["spray", _gb_spray], ["speed", _gb_speed], ["LD spray", _ld_spray]]:
		var d: Dictionary = pair[1]
		var keys := d.keys()
		keys.sort()
		var parts := PackedStringArray()
		for k: int in keys:
			var r: Array = d[k]
			parts.append("%d: %d %.2f/%.2f/%.0f%%" % [k, r[0], float(r[1]) / r[0], float(r[2]) / r[0], 100.0 * r[3] / r[0]])
		print("contact_profile: GB by %s (n BA/XBH/through) %s" % [pair[0], " · ".join(parts)])
	for tid: String in _types:
		var t: Array = _types[tid]
		print("contact_profile: %-10s %5d · chase %.0f%% · whiff %.0f%% of swings · ground %.0f%% of in play" % [
			tid, t[0], 100.0 * t[2] / maxf(t[1], 1), 100.0 * t[4] / maxf(t[3], 1), 100.0 * t[6] / maxf(t[5], 1)])
	print("contact_profile: tau in play mean %.2f sd %.2f · foul mean %.2f sd %.2f" % [_mean(tau_play), _sd(tau_play), _mean(tau_foul), _sd(tau_foul)])
	quit()


## Plays the ball out with nobody on and none out, and counts what it was.
func _play(duel: PitchDuel, rng: Rng, kind: String) -> void:
	var state := GameState.new()
	state.rules = RuleSet.kbo_2026()
	var at := _alignment.positions(state, null, duel.settings.bats_left)
	var c := PlayContext.new()
	c.path = duel.path
	c.field = _field
	c.motion = _motion
	for f: Position.Kind in Position.FIELD:
		c.fielders[f] = PlayFielder.make(f, at[f])
	c.batter = PlayRunner.make("b", 0)
	c.batter.bats_left = duel.settings.bats_left
	var out := PlaySim.run(c, rng)
	if out.foul:
		return
	if kind == "gb" or kind == "ld":
		var hit := out.result in [PaResult.Kind.SINGLE, PaResult.Kind.DOUBLE, PaResult.Kind.TRIPLE]
		var xbh := out.result in [PaResult.Kind.DOUBLE, PaResult.Kind.TRIPLE]
		var through := out.direction >= 7
		var band := int(floor(duel.contact.spray_deg() / 10.0)) * 10
		var sp := int(floor(duel.contact.exit_speed_kmh() / 10.0)) * 10
		for pair: Array in ([[_gb_spray, band], [_gb_speed, sp]] if kind == "gb" else [[_ld_spray, band]]):
			var d: Dictionary = pair[0]
			var r: Array = d.get(pair[1], [0, 0, 0, 0])
			r[0] += 1
			r[1] += 1 if hit else 0
			r[2] += 1 if xbh else 0
			r[3] += 1 if through else 0
			d[pair[1]] = r
	if (kind == "gb" or kind == "ld") and out.direction >= 7 and out.result in [PaResult.Kind.SINGLE, PaResult.Kind.DOUBLE, PaResult.Kind.TRIPLE]:
		var tb := snappedf(out.timeline.fielded_time, 0.5)
		var tr: Array = _of_time.get(tb, [0, 0, 0.0])
		tr[0 if out.result == PaResult.Kind.SINGLE else 1] += 1
		tr[2] += Vector2(duel.path.end_point().x, duel.path.end_point().y).length()
		_of_time[tb] = tr
	var row: Array = _plays.get(kind, [0, 0, 0, 0, 0, 0, 0])
	row[0] += 1
	match out.result:
		PaResult.Kind.SINGLE:
			row[1] += 1
			if out.direction > 0 and out.direction < 7:
				row[5] += 1
		PaResult.Kind.DOUBLE:
			row[2] += 1
		PaResult.Kind.TRIPLE:
			row[3] += 1
		PaResult.Kind.HOME_RUN:
			row[4] += 1
		PaResult.Kind.REACHED_ON_ERROR:
			row[6] += 1
	_plays[kind] = row


## The computer batter's settings, as PhysicalResolver gives them.
func _settings() -> DuelSettings:
	var s := DuelSettings.new()
	s.aim_scale = PhysicalResolver.AI_AIM_SCALE
	s.aim_forgiving = false
	s.aim_across = PhysicalResolver.AI_AIM_ACROSS
	s.yaw_spread = SwingModel.YAW_SPREAD_DEG
	return s


func _mean(a: Array[float]) -> float:
	var s := 0.0
	for x: float in a:
		s += x
	return s / maxf(a.size(), 1)


func _sd(a: Array[float]) -> float:
	var m := _mean(a)
	var s := 0.0
	for x: float in a:
		s += (x - m) * (x - m)
	return sqrt(s / maxf(a.size(), 1))


func _median(a: Array[float]) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	return b[b.size() / 2]
