extends SceneTree
## For every pitching form, from the windup and from the set, waiting and 0.2 s into the
## delivery: how far the ball is from the glove's pocket (it should be in it), and which way the
## pocket faces (+1 toward his right, the ball hand: the glove hides the hand from the batter).
## The user, 2026-12-04: "투수 공 던지기 전 손 모양이 아예 이상하다".
##
##   godot --headless --path game --script res://tools/glove_check.gd

var _scene: DuelScene
var _frames := 0


func _initialize() -> void:
	_scene = (load("res://match/duel.tscn") as PackedScene).instantiate() as DuelScene
	_scene.mode = &"watch"
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	_scene.set_process(false)
	_scene.set_physics_process(false)
	var dir := MotionLibrary.pack_root().path_join("animations/pitch")
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".json"):
			continue
		var clip := MotionLibrary.find(&"pitch", StringName(file.get_basename()))
		for stretch: bool in [true, false]:
			_scene.set_motion(clip, null)
			_scene.pitch_motion.use_stretch(stretch)
			var p := _scene.pitcher as SkinnedPuppet
			p.rotation.y = PI
			p.reset_motion()
			p.frame_time = 1.0 / 60.0
			for clock: float in [-0.5, 0.1, 0.2, 0.22, 0.26, 0.3, 0.35]:
				_scene.pose_delivery(p, clock)
				_scene.pose_delivery(p, clock)
				var ball := p.ball_spot(&"RightHand")
				var pocket := p.glove_pocket()
				var palm: Vector3 = (p._hand_frame["Left"] as Transform3D).basis.z.normalized()
				var across := ((p.joints[&"RightUpperArm"] as Vector3) - (p.joints[&"LeftUpperArm"] as Vector3)).normalized()
				var lw: Vector3 = p.joints[&"LeftHand"]
				var rw: Vector3 = p.joints[&"RightHand"]
				var ls: Vector3 = p.joints[&"LeftUpperArm"]
				var rs: Vector3 = p.joints[&"RightUpperArm"]
				print("glove_check: %-7s %s %+.1f  gap %4.0f cm  pocket faces his right %+.2f  wrists %.0f cm apart, reach L %.0f/%.0f R %.0f/%.0f cm" % [file.get_basename(), "set " if stretch else "wind", clock,
					ball.distance_to(pocket) * 100.0, palm.dot(across), lw.distance_to(rw) * 100.0, lw.distance_to(ls) * 100.0, (p.upper_arm + p.lower_arm) * 100.0, rw.distance_to(rs) * 100.0, (p.upper_arm + p.lower_arm) * 100.0])
	return true
