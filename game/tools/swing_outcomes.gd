extends SceneTree
## What a person's swings come to at the plate (the user, 2026-12-04: "타격이 너무 어렵고 맞아도
## 파울이 잘 나는 느낌, 공이 타격에 비해 높게 뜨는 것 같다"): pitches in and near the zone
## swung at with a person's timing and aiming errors (difficulty_report's model) at a level of
## difficulty, contact and power swings apart. Counts misses, fouls and balls in play, the
## launch angles and the kinds of batted ball, and how high and how long the balls in the air
## go — beside MLB's (Statcast 2024): of swings, about 24% missed, 38% fouled, 38% in play;
## of balls in play, ground balls 43%, line drives 24%, fly balls 25%, pop-ups 8%, launch
## angle about 12 degrees on average; a fly ball (25-50 degrees) hangs about 4-5 s.
##
##   godot --headless --path game --script res://tools/swing_outcomes.gd -- [--pitches 3000]
##       [--difficulty pro] [--timing 0.04] [--aim 0.05] [--contact 55] [--power 55]

var _cfg: PhysicsConfig
var _field: AnalyticField
var _catalog: Dictionary[StringName, PitchType]


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	var pitches := int(str(args.get("pitches", "3000")))
	var level := Difficulty.by_id(str(args.get("difficulty", "pro")))
	var timing := float(str(args.get("timing", "0.04")))
	var aim := float(str(args.get("aim", "0.05")))
	var rng := Rng.new(int(str(args.get("seed", "3"))))
	_cfg = PhysicsConfigIO.load_default()
	_field = AnalyticField.create(FenceProfile.symmetric(100.0, 116.0, 122.0, 2.6))
	_catalog = PitchCatalogIO.load_default()
	print("swing_outcomes: %s, timing ±%.0f ms, aim ±%.0f cm" % [Difficulty.NAMES[level], timing * 1000.0, aim * 100.0])
	for kind: SwingAttempt.Kind in [SwingAttempt.Kind.CONTACT, SwingAttempt.Kind.POWER]:
		var n := {"swings": 0, "miss": 0, "foul": 0, "tip": 0, "play": 0, "gb": 0, "ld": 0, "fb": 0, "pu": 0, "fair_tau": 0}
		var las: Array[float] = []
		var evs: Array[float] = []
		var hang: Array[float] = []
		var apex: Array[float] = []
		var miss_why := {}
		var foul_why := {}
		for i: int in pitches:
			var s := DuelSettings.new()
			s.contact = float(str(args.get("contact", "55")))
			s.power = float(str(args.get("power", "55")))
			Difficulty.for_batter(s, level)
			var duel := PitchDuel.new(_cfg, _field, s, rng)
			duel.throw_pitch(AiPitcher.choose(_catalog, duel.zone, rng))
			var crossing := Vector2(duel.pitch.plate_pos.x, duel.pitch.plate_pos.z)
			if duel.zone.distance_outside(crossing.x, crossing.y) > 0.08:
				continue
			var when := duel.ideal_contact_time + rng.next_normal() * timing
			var at := Vector2(duel.ideal_contact_pos.x, duel.ideal_contact_pos.z) + Vector2(rng.next_normal(), rng.next_normal()) * aim
			duel.swing_at(when, kind, at, true)
			var top := 0.0
			var landed := -1.0
			var contact_at := -1.0
			var guard := 0
			while not duel.is_over() and guard < 40000:
				duel.tick(BallFlight.DT)
				guard += 1
				if duel.contact != null and duel.swing != null and duel.swing.made_contact:
					if contact_at < 0.0:
						contact_at = duel.time
					top = maxf(top, duel.ball.pos.z)
					if landed < 0.0 and duel.time > contact_at + 0.2 and duel.ball.pos.z < 0.1:
						landed = duel.time - contact_at
			n["swings"] += 1
			var r := duel.result
			if duel.swing == null or not duel.swing.made_contact:
				n["miss"] += 1
				var why := String(duel.swing.miss_reason) if duel.swing != null else "none"
				miss_why[why] = int(miss_why.get(why, 0)) + 1
				continue
			if absf(duel.swing.tau) < 0.54:
				n["fair_tau"] += 1
			if r == PitchDuel.Result.FOUL_TIP:
				n["tip"] += 1
				continue
			if r == PitchDuel.Result.FOUL:
				n["foul"] += 1
				var v := duel.contact.velocity
				var spray := rad_to_deg(atan2(v.x, v.y))
				var way := "back" if v.y < 0.0 else ("side" if absf(spray) > 45.0 else "fair way, up")
				var why := "late/early" if absf(duel.swing.tau) >= 0.54 else ("place/yaw" if way == "side" else "barrel")
				foul_why[way + " (" + why + ")"] = int(foul_why.get(way + " (" + why + ")", 0)) + 1
				continue
			n["play"] += 1
			var a := duel.contact.launch_deg()
			las.append(a)
			evs.append(duel.contact.exit_speed_kmh())
			var kind_of := "gb" if a < 10.0 else ("ld" if a < 25.0 else ("fb" if a < 50.0 else "pu"))
			n[kind_of] += 1
			if a >= 25.0 and a < 50.0 and landed > 0.0:
				hang.append(landed)
				apex.append(top)
		var sw := float(maxi(n["swings"], 1))
		var inplay := float(maxi(n["play"], 1))
		las.sort()
		evs.sort()
		print("swing_outcomes: %s swing — %d swings: missed %.0f%%, fouled %.0f%% (+tips %.0f%%), in play %.0f%%; misses by %s; fouls %s" % [
			"contact" if kind == SwingAttempt.Kind.CONTACT else "power", n["swings"], 100.0 * n["miss"] / sw, 100.0 * n["foul"] / sw, 100.0 * n["tip"] / sw, 100.0 * n["play"] / sw, str(miss_why), str(foul_why)])
		if not las.is_empty():
			print("swing_outcomes:   launch angle: mean %.1f, quartiles %.0f / %.0f / %.0f; exit speed median %.0f km/h; GB %.0f%% LD %.0f%% FB %.0f%% PU %.0f%%" % [
				_mean(las), las[las.size() / 4], las[las.size() / 2], las[las.size() * 3 / 4], evs[evs.size() / 2], 100.0 * n["gb"] / inplay, 100.0 * n["ld"] / inplay, 100.0 * n["fb"] / inplay, 100.0 * n["pu"] / inplay])
		if not hang.is_empty():
			print("swing_outcomes:   fly balls (25-50 deg): hang %.1f s, top %.0f m on average" % [_mean(hang), _mean(apex)])
	quit(0)


static func _mean(a: Array[float]) -> float:
	var total := 0.0
	for v: float in a:
		total += v
	return total / maxf(a.size(), 1.0)
