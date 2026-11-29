extends SceneTree
## How the computer's batters treat pitches (the user, 2026-11-24: "the batter swings at
## anything in the zone and fouls it off, he never takes a pitch"). Plays a manager's game in
## summary, pitch by pitch, both sides the computer, and counts each pitch's end in the zone and
## out of it: taken, swung at and missed, fouled, put in play. The league's own rates (MLB 2024,
## Statcast; the KBO's are close): swing at 67% of strikes and 29% of balls, contact on 82% and
## 58% of those swings, a foul on 17% of all pitches, a ball in play on 17%.
##
##   godot --headless --path game --script res://tools/batter_report.gd -- [--pitches 600]

var _scene: ManagerMatch
var _pitches := 0
var _goal := 600
var _last: PitchDuel = null
var _rows: Dictionary = {}
var _frames := 0
## Timing (tau: negative early, positive late, as a share of the window) of fouls and of balls put
## in play, to see which way the fouls go.
var _tau: Dictionary = {}


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	_goal = int(str(args.get("pitches", "600")))
	_scene = (load("res://match/manager_match.tscn") as PackedScene).instantiate() as ManagerMatch
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	_frames += 1
	if _scene == null or _scene.game == null:
		return false
	if _scene.broadcast.current != null:
		_scene.broadcast.current = null
	_scene.speed = 4.0
	for i: int in 8:
		_scene.step(1.0 / 30.0)
		_note()
	if _scene.game.over:
		_scene.queue_free()
		_scene = (load("res://match/manager_match.tscn") as PackedScene).instantiate() as ManagerMatch
		root.add_child(_scene)
		_last = null
	if _pitches >= _goal or _frames > 200000:
		_print()
		return true
	return false


func _note() -> void:
	var d := _scene.duel
	if d == null or d == _last:
		return
	if _last != null and _last.result != PitchDuel.Result.NONE and _last.pitch != null:
		var inside := _last.zone.contains(_last.pitch.plate_pos.x, _last.pitch.plate_pos.z, 0.0)
		var where := "zone" if inside else "out"
		var kind := ""
		match _last.result:
			PitchDuel.Result.BALL, PitchDuel.Result.CALLED_STRIKE, PitchDuel.Result.HIT_BY_PITCH:
				kind = "taken"
			PitchDuel.Result.SWINGING_STRIKE:
				kind = "missed"
			PitchDuel.Result.FOUL, PitchDuel.Result.FOUL_TIP:
				kind = "foul"
			_:
				kind = "in play"
		if kind in ["foul", "in play"] and _last.swing != null:
			var list: Array = _tau.get(kind, [])
			list.append(_last.swing.tau)
			_tau[kind] = list
		var row: Dictionary = _rows.get(where, {})
		row[kind] = int(row.get(kind, 0)) + 1
		_rows[where] = row
		_pitches += 1
	_last = d


func _print() -> void:
	var all := {}
	for where: String in _rows:
		var r: Dictionary = _rows[where]
		var n := 0
		for k: String in r:
			n += int(r[k])
			all[k] = int(all.get(k, 0)) + int(r[k])
		var swings := n - int(r.get("taken", 0))
		var contact := int(r.get("foul", 0)) + int(r.get("in play", 0))
		print("%s: %d pitches · swing %.0f%% · contact %.0f%% of swings · foul %.0f%% · in play %.0f%% of pitches" % [where, n,
			100.0 * swings / maxf(n, 1), 100.0 * contact / maxf(swings, 1), 100.0 * int(r.get("foul", 0)) / maxf(n, 1), 100.0 * int(r.get("in play", 0)) / maxf(n, 1)])
	for kind: String in _tau:
		var list: Array = _tau[kind]
		var early := 0
		var late := 0
		var mean := 0.0
		for t: float in list:
			mean += t
			if t < -0.3:
				early += 1
			elif t > 0.3:
				late += 1
		print("%s timing: mean %.2f · early %.0f%% · late %.0f%% · on time %.0f%%" % [kind, mean / maxf(list.size(), 1), 100.0 * early / maxf(list.size(), 1), 100.0 * late / maxf(list.size(), 1), 100.0 * (list.size() - early - late) / maxf(list.size(), 1)])
	var total := 0
	for k: String in all:
		total += int(all[k])
	print("all: %d pitches · foul %.0f%% · in play %.0f%% · missed %.0f%% · taken %.0f%%" % [total, 100.0 * int(all.get("foul", 0)) / maxf(total, 1),
		100.0 * int(all.get("in play", 0)) / maxf(total, 1), 100.0 * int(all.get("missed", 0)) / maxf(total, 1), 100.0 * int(all.get("taken", 0)) / maxf(total, 1)])
