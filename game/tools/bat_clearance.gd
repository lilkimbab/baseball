extends SceneTree
## How near the bat comes to the batter's own body through each recorded swing, on the game's
## model (the user, 2026-12-03: "방망이가 몸을 관통해"): the bat from just past the hands to its
## end against the trunk (hips to the base of the neck) and the head, as rounded shapes of
## about a man's size. Prints, for each form, the deepest the bat goes into either and when.
##
##   godot --headless --path game --script res://tools/bat_clearance.gd [-- --form b03]

## The trunk's and the head's sizes (m): half the trunk's depth (a bat passing in front of or
## behind him has to clear this), and the head with its helmet.
const TRUNK_RADIUS := 0.14
const HEAD_RADIUS := 0.13
const SHOULDER_RADIUS := 0.08
## The bat from this far past the grip (the hands are on it).
const PAST_HANDS := 0.12

var _scene: DuelScene
var _frames := 0
var _forms: PackedStringArray = []
var _only := ""


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	_only = str(args.get("form", ""))
	_scene = (load("res://match/duel.tscn") as PackedScene).instantiate() as DuelScene
	_scene.mode = &"watch"
	root.add_child(_scene)
	var dir := MotionLibrary.pack_root().path_join("animations/swing")
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".json") or file.contains("_high") or file.contains("_low"):
			continue
		var form := file.get_basename()
		if _only == "" or form == _only:
			_forms.append(form)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	_scene.set_process(false)
	_scene.set_physics_process(false)
	var batter := _scene.batter as SkinnedPuppet
	if batter == null:
		print("bat_clearance: no model")
		return true
	var worst_all := 0.0
	for form: String in _forms:
		var clip := MotionLibrary.find(&"swing", StringName(form))
		if clip == null:
			continue
		var worst := 0.0
		var worst_at := -1.0
		var worst_what := ""
		var t := 0.0
		batter.frame_time = 1.0 / 60.0
		# (As the game does for each batter's form: what carried over from the last man drawn
		# turned his trunk the other way round.)
		batter.reset_motion()
		while t <= clip.duration:
			batter.apply_joints(clip.sample(t), clip)
			var hit := deepest(batter)
			if hit.x > worst:
				worst = hit.x
				worst_at = t
				worst_what = ["trunk", "head", "shoulders"][int(hit.y)]
			t += 1.0 / 60.0
		worst_all = maxf(worst_all, worst)
		print("bat_clearance: %-8s %s  %.0f cm into the %s at %.2f s of %.2f (contact %.2f)" % [form, "THROUGH" if worst > 0.02 else "clear  ", worst * 100.0, worst_what, worst_at, clip.duration, clip.event(&"contact", -1.0)])
		# As the game plays it: the stance, the load, a swing at a low, a middle and a high
		# pitch, the finish held and the way back into the stance.
		for aim: float in [0.55, 0.85, 1.15]:
			var motion := SwingMotion.new(clip)
			motion.high = MotionLibrary.find(&"swing", StringName(form + "_high"))
			motion.low = MotionLibrary.find(&"swing", StringName(form + "_low"))
			motion.aim_height(aim)
			batter.reset_motion()
			var played := 0.0
			var deepest_played := 0.0
			var deepest_when := ""
			var dt := 1.0 / 60.0
			var steps := 0
			while played < 4.5:
				if steps == 30:
					motion.begin_load()
				if steps == 70:
					motion.begin_swing(0.25)
				motion.advance(dt)
				batter.apply_joints(motion.frame(), motion.clip)
				var into := deepest(batter)
				if into.x > deepest_played:
					deepest_played = into.x
					deepest_when = "%s %s at %.2f s" % [SwingMotion.Phase.keys()[motion.phase], ["trunk", "head", "shoulders"][int(into.y)], played]
				played += dt
				steps += 1
			worst_all = maxf(worst_all, deepest_played)
			if deepest_played > 0.02:
				print("bat_clearance:   played, pitch at %.2f m: %.0f cm, %s" % [aim, deepest_played * 100.0, deepest_when])
	print("bat_clearance: worst %.0f cm" % (worst_all * 100.0))
	return true


## How far (m) the bat is inside the trunk or the head, and which (0 the trunk, 1 the head): in
## the pose just given (the joints it was worked out to, as the bat is; the skeleton drawn is
## only brought up to it when the frame is drawn).
static func deepest(p: SkinnedPuppet) -> Vector2:
	if p.bat_dir.length() < 0.1:
		return Vector2.ZERO
	var grip := p.bat_grip
	var dir := p.bat_dir.normalized()
	var a := grip + dir * PAST_HANDS
	var b := grip + dir * (PuppetClips.BAT_LENGTH - Puppet.BAT_GRIP_FROM_KNOB)
	var hips: Vector3 = p.joints[&"Hips"]
	var shoulders: Vector3 = (p.joints[&"LeftUpperArm"] as Vector3).lerp(p.joints[&"RightUpperArm"], 0.5)
	var up := (shoulders - hips).normalized()
	var neck := shoulders + up * 0.05
	var on := Geometry3D.get_closest_points_between_segments(a, b, hips + up * 0.05, neck)
	var into_trunk := TRUNK_RADIUS - on[0].distance_to(on[1])
	var crown := neck + up * 0.2
	var near_head := Geometry3D.get_closest_point_to_segment(crown, a, b)
	var into_head := HEAD_RADIUS - near_head.distance_to(crown)
	# The shoulders and the top of the back (a bat rested on the shoulder went through it).
	var l: Vector3 = p.joints[&"LeftUpperArm"]
	var r: Vector3 = p.joints[&"RightUpperArm"]
	var across := (r - l).normalized()
	var by := Geometry3D.get_closest_points_between_segments(a, b, l - across * 0.04, r + across * 0.04)
	var into_shoulders := SHOULDER_RADIUS - by[0].distance_to(by[1])
	if into_shoulders > into_head and into_shoulders > into_trunk:
		return Vector2(into_shoulders, 2.0)
	return Vector2(into_head, 1.0) if into_head > into_trunk else Vector2(into_trunk, 0.0)
