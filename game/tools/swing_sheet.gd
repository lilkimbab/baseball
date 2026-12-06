extends SceneTree
## Every batting form as the game plays it, photographed on the game's model: the stance, the
## load, the swing through contact, the finish held and the way back into the stance (the user,
## 2026-12-04: "몇몇 타자들 타격폼이 이상해, 방망이도 손에서 떨어져 있는 애들도 있고"). From the
## batting camera (behind the plate) and from the side; a line per shot with how far each hand
## is off the bat's handle and how deep the bat is in him.
##
##   ./dev tool-win swing_sheet -- --out build/swings/s [--forms b01,b02] [--view bat|side|both] [--lefty]
##
## --lefty: as a left-handed batter, the mirror image in the other box, as the game shows him
## (the user, 2026-12-06: a left-handed batter's stance "이상하지 않아?").

const SHOTS := [["stance", 0.5], ["load", 1.05], ["swing", 1.17], ["contact", 1.25], ["follow", 1.42], ["finish", 1.75], ["back1", 2.35], ["back2", 2.7], ["set", 3.6]]
const DT := 1.0 / 60.0

var _scene: DuelScene
var _camera: Camera3D
var _prefix := "user://swings/s"
var _forms: PackedStringArray = []
var _views: PackedStringArray = ["bat", "side"]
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
	var dir := MotionLibrary.pack_root().path_join("animations/swing")
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".json") or file.contains("_high") or file.contains("_low"):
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
		_scene.ball_actor.visible = false
		_scene.catcher.visible = false
		_scene.umpire.visible = false
		_camera = Camera3D.new()
		_scene.add_child(_camera)
		_camera.make_current()
		for form: String in _forms:
			_plan(form)
		print("swing_sheet: %d shots" % _queue.size())
	if _frames < 4:
		return false
	# Each shot: posed, two frames drawn, then saved.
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
	_wait = 2
	return false


## The form played through as the game plays it, the poses at the shot times kept.
func _plan(form: String) -> void:
	var clip := MotionLibrary.find(&"swing", StringName(form))
	if clip == null:
		return
	var motion := SwingMotion.new(clip)
	motion.high = MotionLibrary.find(&"swing", StringName(form + "_high"))
	motion.low = MotionLibrary.find(&"swing", StringName(form + "_low"))
	motion.aim_height(0.85)
	var t := 0.0
	var shot := 0
	var loaded := false
	var swung := false
	while shot < SHOTS.size():
		if not loaded and t >= 0.6:
			motion.begin_load()
			loaded = true
		if not swung and t >= 1.0:
			motion.begin_swing(0.25)
			swung = true
		motion.advance(DT)
		t += DT
		if t >= float(SHOTS[shot][1]):
			for view: String in _views:
				_queue.append({"form": form, "clip": clip, "frame": motion.frame(), "view": view, "name": SHOTS[shot][0],
					"path": "%s_%s_%s_%d_%s.png" % [_prefix, form, view, shot, SHOTS[shot][0]]})
			shot += 1


func _show(shot: Dictionary) -> void:
	var batter := _scene.batter
	if _lefty:
		batter.scale.x = -1.0
		batter.position = Field.to_world(Vector3(1.05, 0.25, 0.0))
		batter.rotation.y = PI / 2.0
	batter.reset_motion()
	batter.frame_time = DT
	var frame: Dictionary[StringName, Vector3] = shot["frame"]
	batter.apply_joints(frame, shot["clip"])
	batter.apply_joints(frame, shot["clip"])
	var hip := batter.global_position + Vector3.UP * 1.0
	if shot["view"] == "bat":
		var preset: Array = DuelScene.BAT_CAMERA
		_camera.fov = 30.0
		_camera.look_at_from_position(Field.to_world(preset[0]), hip)
	else:
		_camera.fov = 32.0
		_camera.look_at_from_position(batter.global_transform * Vector3(0.0, 1.2, -4.2), hip)
	# How far each hand is from the handle, and how deep the bat is in him.
	var off := _hands_off(batter)
	# The recording's own bat against the one drawn (Puppet.bat_clear_of_body turns it out of him).
	var rec := Puppet.bat_direction(frame)
	var shown := batter.bat_dir.normalized()
	print("swing_sheet: %s %s %-7s hands off the handle %.0f / %.0f cm  bat turned %.0f deg from the recording (up %.2f -> %.2f)" % [shot["form"], shot["view"], shot["name"], off.x * 100.0, off.y * 100.0,
		rad_to_deg(rec.angle_to(shown)) if rec.length() > 0.1 and shown.length() > 0.1 else -1.0, rec.y, shown.y])
	# The knees against the hips and feet, shown and recorded (m apart, across the ground): a
	# knock-kneed stance (the user, 2026-12-06).
	var flat := func(a: Vector3, b: Vector3) -> float: return Vector2(a.x - b.x, a.z - b.z).length()
	var j := batter.joints
	print("swing_sheet:   apart (hips knees feet) shown %.2f %.2f %.2f  recorded %.2f %.2f %.2f" % [flat.call(j[&"LeftUpperLeg"], j[&"RightUpperLeg"]), flat.call(j[&"LeftLowerLeg"], j[&"RightLowerLeg"]), flat.call(j[&"LeftFoot"], j[&"RightFoot"]),
		flat.call(frame[&"LeftUpperLeg"], frame[&"RightUpperLeg"]), flat.call(frame[&"LeftLowerLeg"], frame[&"RightLowerLeg"]), flat.call(frame[&"LeftFoot"], frame[&"RightFoot"])])


## Each hand's distance (m) from the line of the handle (the bat's first 0.3 m from the knob).
static func _hands_off(p: Puppet) -> Vector2:
	if p.bat_dir.length() < 0.1:
		return Vector2.ZERO
	var dir := p.bat_dir.normalized()
	var knob := p.bat_grip - dir * Puppet.BAT_GRIP_FROM_KNOB
	var end := knob + dir * 0.32
	var out := Vector2.ZERO
	var i := 0
	for hand: StringName in [&"LeftHand", &"RightHand"]:
		var at: Vector3 = p.ball_spot(hand)
		var near := Geometry3D.get_closest_point_to_segment(at, knob, end)
		out[i] = at.distance_to(near)
		i += 1
	return out
