extends SceneTree
## Every pitching form as the game plays it, photographed on the game's model: waiting in the
## set, the leg lift, the hands' break, the release and the finish, from the windup and from
## the stretch (the user, 2026-12-04: "투수 손 모양이 이상해", "공이 글러브에서 아직도 떠
## 있는 느낌, 모든 투수들을 다 제대로 봐야"). From the pitching camera (behind him, as the
## person pitching sees him) and from in front on the first-base side; a line per shot with
## how far the ball is from the glove's pocket and how high the hands are against his chin.
##
##   ./dev tool-win pitch_sheet -- --out build/pitches/p [--forms p01,p02] [--view back|front|both]
##       [--lefty]

const DT := 1.0 / 60.0

var _scene: DuelScene
var _camera: Camera3D
var _prefix := "user://pitches/p"
var _forms: PackedStringArray = []
var _views: PackedStringArray = ["back", "front"]
var _queue: Array = []
var _frames := 0
var _wait := 0
var _pending := ""
var _lefty := false


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	_prefix = str(args.get("out", _prefix))
	var only := str(args.get("forms", ""))
	var view := str(args.get("view", "both"))
	_lefty = args.has("lefty")
	if view != "both":
		_views = PackedStringArray([view])
	var dir := MotionLibrary.pack_root().path_join("animations/pitch")
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".json"):
			continue
		var form := file.get_basename()
		if only == "" or form in only.split(","):
			_forms.append(form)
	_scene = (load("res://match/duel.tscn") as PackedScene).instantiate() as DuelScene
	_scene.mode = &"watch"
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		_scene.set_process(false)
		_scene.set_physics_process(false)
		_scene.hud.visible = false
		_scene.batter.visible = false
		_scene.catcher.visible = false
		_scene.umpire.visible = false
		_camera = Camera3D.new()
		_scene.add_child(_camera)
		_camera.make_current()
		for form: String in _forms:
			for stretch: bool in [false, true]:
				_plan(form, stretch)
		print("pitch_sheet: %d shots" % _queue.size())
	if _frames < 4:
		return false
	if _pending != "":
		_wait -= 1
		if _wait > 0:
			return false
		root.get_texture().get_image().save_png(_pending)
		_pending = ""
	if _queue.is_empty():
		return true
	var shot: Dictionary = _queue.pop_front()
	_show(shot)
	_pending = shot["path"]
	_wait = 3
	return false


## The moments photographed in a form: (name, seconds into the delivery).
func _plan(form: String, stretch: bool) -> void:
	var clip := MotionLibrary.find(&"pitch", StringName(form))
	if clip == null:
		return
	var motion := PitchMotion.new(clip)
	motion.use_stretch(stretch)
	var peak := clip.event(&"knee_peak", -1.0) - motion.offset
	var broke := motion.hand_break - motion.offset
	var times := [["set", -0.5], ["start", 0.15], ["lift", peak if peak > 0.0 else 0.4], ["break", broke - 0.05],
		["apart", broke + 0.1], ["release", motion.release_time], ["finish", motion.release_time + 0.5], ["back", motion.length() - 0.3]]
	var i := 0
	for shot: Array in times:
		for view: String in _views:
			_queue.append({"form": form, "clip": clip, "stretch": stretch, "clock": float(shot[1]), "view": view, "name": shot[0],
				"path": "%s_%s_%s_%s_%d_%s.png" % [_prefix, form, "set" if stretch else "wind", view, i, shot[0]]})
		i += 1


func _show(shot: Dictionary) -> void:
	var clip: JointClip = shot["clip"]
	_scene.settings.throws_left = _lefty
	_scene.set_motion(clip, null)
	_scene.pitch_motion.use_stretch(shot["stretch"])
	var pitcher := _scene.pitcher
	pitcher.rotation.y = PI
	pitcher.scale.x = -1.0 if _lefty else 1.0
	pitcher.reset_motion()
	pitcher.frame_time = DT
	var clock: float = shot["clock"]
	var ball_out := clock >= _scene.pitch_motion.release_time
	pitcher.right_grip = Puppet.Grip.RELAXED if ball_out else Puppet.Grip.BALL
	_scene.pose_delivery(pitcher, clock)
	_scene.pose_delivery(pitcher, clock)
	# The ball where the game draws it: in the throwing hand (in the glove, which covers it).
	var hand: Vector3 = pitcher.global_transform * pitcher.ball_spot(_scene._throwing_hand)
	if ball_out:
		_scene.ball_actor.visible = false
	else:
		_scene.ball_actor.show_at(Field.to_field(hand))
	var chest := pitcher.global_position + Vector3.UP * 1.3
	if shot["view"] == "back":
		var preset: Array = DuelScene.PITCH_CAMERA
		_camera.fov = float(preset[2])
		_camera.look_at_from_position(Field.to_world(preset[0]), Field.to_world(preset[1]))
	elif shot["view"] == "hands":
		# Close on his hands from the plate's side, a little to the first-base side (as a batter
		# sees them).
		var hands_at: Vector3 = pitcher.global_transform * (pitcher.joints[&"LeftHand"] as Vector3)
		var at_f := Field.to_field(hands_at)
		_camera.fov = 22.0
		_camera.look_at_from_position(Field.to_world(at_f + Vector3(0.5, -1.6, 0.1)), hands_at)
	else:
		var at := Field.to_field(pitcher.global_position)
		_camera.fov = 30.0
		_camera.look_at_from_position(Field.to_world(at + Vector3(2.2, -4.5, 1.5)), Field.to_world(at + Vector3(0.0, 0.0, 1.2)))
	if shot["view"] != _views[0]:
		return
	var pocket: Vector3 = pitcher.global_transform * pitcher.glove_pocket()
	var head: Vector3 = pitcher.global_transform * (pitcher.joints[&"Head"] as Vector3) if pitcher.joints.has(&"Head") else chest
	var wrists: Vector3 = (pitcher.global_transform * (pitcher.joints[&"LeftHand"] as Vector3)).lerp(pitcher.global_transform * (pitcher.joints[&"RightHand"] as Vector3), 0.5)
	print("pitch_sheet: %s %s %-7s ball %.0f cm from the pocket (%s), hands %.0f cm below the head" % [shot["form"], "set " if shot["stretch"] else "wind", shot["name"],
		hand.distance_to(pocket) * 100.0, "shown" if _scene.ball_actor.visible else "hidden", (head.y - wrists.y) * 100.0])
