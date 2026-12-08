class_name SkinnedPuppet
extends Puppet
## The same poses as Puppet, shown on the skinned player model instead of capsules.
##
## Key poses (apply) give hand and foot targets: Puppet.solve() works out joint positions and
## this turns them into bone rotations. Recorded motion (apply_joints) gives the joints of a
## real player; the trunk takes the recorded orientations and the limbs are fitted to this
## model's proportions with two-bone IK.

const MODEL := "res://assets/characters/player_base.glb"
const SKIN_SHADER := preload("res://match/skin.gdshader")
## The painted skin's fine relief as a normal map, the same for every build (make_player.py).
const SKIN_RELIEF := "res://assets/characters/player_skin_relief.png"
const LIMBS: Array[Array] = [
	[&"LeftUpperArm", &"LeftLowerArm"], [&"LeftLowerArm", &"LeftHand"],
	[&"RightUpperArm", &"RightLowerArm"], [&"RightLowerArm", &"RightHand"],
	[&"LeftUpperLeg", &"LeftLowerLeg"], [&"LeftLowerLeg", &"LeftFoot"],
	[&"RightUpperLeg", &"RightLowerLeg"], [&"RightLowerLeg", &"RightFoot"],
]

## Worn only by those who wear them (Puppet.gear): the umpire's mask; the catcher's
## hockey-style helmet (shell, cage, throat guard), chest protector and shin guards.
const OPTIONAL_GEAR: Array[StringName] = [&"Mask", &"CatcherHelmet", &"CatcherCage", &"ThroatGuard", &"ChestProtector", &"ShinGuards", &"PoloCollar", &"BallBags", &"UmpireCap", &"ElbowGuard", &"LegGuard"]
## What a batter may wear on his front arm and leg (worn with the helmet: at bat and on the
## bases). Each player wears his own choice of them (set_face).
const BATTER_GUARDS: Array[StringName] = [&"ElbowGuard", &"LegGuard"]
## What an umpire wears over the body every figure has (tools/blender/officials.py): a polo
## shirt's collar; and behind the plate his mask over his cap and the ball bags on his belt.
const UMPIRE_GEAR: Array[StringName] = [&"PoloCollar"]
## (His cap has a short bill, to go under the mask: worn with `headgear` none.)
const PLATE_UMPIRE_GEAR: Array[StringName] = [&"Mask", &"PoloCollar", &"BallBags", &"UmpireCap"]
## A catcher's gear, as one list.
const CATCHER_GEAR: Array[StringName] = [&"CatcherHelmet", &"CatcherCage", &"ThroatGuard", &"ChestProtector", &"ShinGuards"]
## Metres beyond which small parts are not drawn (A): the eyes, brows and lashes are a few
## pixels at 30 m on a 1080-line screen, the hair and the cap button a few more.
const FAR_DETAIL := {"face": 30.0, "hair": 45.0, "button": 35.0, "trim": 40.0}
## Parts too small to throw a shadow anyone sees: each was drawn again into all four of the sun's
## shadow maps, for every man on the field (2026-12-02, optimising for an integrated GPU).
const NO_SHADOW: Array[String] = ["Eyes", "Buckle", "CapButton", "Collar", "PantsStripe", "Piping", "ThroatGuard", "BallBags"]


static func _detail_kind(part: String) -> String:
	if part == "Eyes" or part.begins_with("Eyebrows") or part == "Eyelashes":
		return "face"
	if part.begins_with("Hair"):
		return "hair"
	if part == "CapButton":
		return "button"
	if part == "Buckle":
		return "trim"
	return ""
const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Little"]
## Curl in degrees for [finger base, middle, tip, thumb] per grip.
const CURL := {
	Grip.RELAXED: [18.0, 22.0, 14.0, 10.0],
	Grip.BAT: [72.0, 84.0, 58.0, 34.0],
	Grip.BALL: [32.0, 44.0, 30.0, 38.0],
	Grip.GLOVE: [14.0, 8.0, 5.0, 12.0],
}
## Recorded trunk axes lean forward of the true ones (the markers sit on the front of the
## body), so the pelvis and ribcage are tipped back by this much, in radians.
const PELVIS_UPRIGHT := 0.0
const CHEST_UPRIGHT := 0.0

## Curl of the ring and little fingers [base, middle, tip] around a ball: they tuck in beside
## it while the index and middle fingers lie over the top.
const BALL_TUCK: Array[float] = [78.0, 88.0, 60.0]
## Equipment built to real sizes by tools/blender/make_props.py. Gloves are modelled in the
## hand's own frame (see _hand_frame), for the left hand.
const PROPS := {
	&"glove": "res://assets/props/glove.glb", &"mitt": "res://assets/props/mitt.glb", &"bat": "res://assets/props/bat.glb",
	&"outfield": "res://assets/props/outfield_glove.glb", &"first_base": "res://assets/props/first_base_mitt.glb",
}

## Team look and lettering. Change it and call repaint().
var uniform := UniformStyle.new()
## Batting gloves instead of bare hands.
var gloves := false
## Standing height in metres; the model is scaled to it. Set before adding to the scene, or
## change it with set_body().
var height := 1.83
## The body build: &"lean", &"standard", &"solid" or &"heavy", each a model
## built by ./dev model.
var build: StringName = &"standard"
## The batting helmet's ear flaps: &"left" (on the model's left ear: the ear toward the
## pitcher for a right-handed batter, and for a left-hander too once the figure is mirrored),
## or &"both" for a switch hitter.
var helmet_flaps: StringName = &"left"
## The team's letter on the front of the cap and helmet ("" none).
var logo := ""
var _flaps: Dictionary[StringName, MeshInstance3D] = {}
var _logos: Array[Label3D] = []
## Which of the model's four short hair styles shows (1 to 4; 0 none), and its colour.
var hair := 1
var hair_color := Color(0.07, 0.06, 0.055)
## How this player wears his uniform (set_face decides, from his id): a long-sleeved undershirt
## under the jersey, his trousers pulled up to the knee over long socks, and which guards he
## bats in.
var long_sleeves := false
var high_socks := false
var guards: Array[StringName] = []
## &"glove" for an infielder's or pitcher's glove, &"outfield" for an outfielder's,
## &"first_base" for a first baseman's mitt, &"mitt" for the catcher's.
var glove_kind: StringName = &"glove"
var _glove_shown: StringName = &""

var _skeleton: Skeleton3D
var _mesh: MeshInstance3D
var _pants: MeshInstance3D
var _jersey: MeshInstance3D
## How far each leg's trousers and each side of the jersey were last shown bent (bend_l, bend_r
## in match/garment.gdshader).
var _bent_shown: Array[float] = [-1.0, -1.0, -1.0, -1.0]
var _cap: MeshInstance3D
var _helmet: MeshInstance3D
var _logo_colour := Color.WHITE
var _model: Node3D
var _gear_parts: Dictionary[StringName, MeshInstance3D] = {}
## Finger curls for the grips they were last worked out for, and bones that the first posing
## pass can skip (arms, legs and fingers hang off the joints that pass is run to find).
var _curls: Dictionary[int, Basis] = {}
var _curls_for := -1
var _is_limb: PackedByteArray = PackedByteArray()
## Axis (skeleton space, at rest) each finger bone curls about, by bone index.
var _curl_axis: Dictionary[int, Vector3] = {}
## Skeleton space -> puppet space, and back.
var _to_puppet := Transform3D.IDENTITY
var _to_skeleton := Transform3D.IDENTITY
var _bone: Dictionary[StringName, int] = {}
var _rest: Array[Transform3D] = []
var _local_rest: Array[Transform3D] = []
var _parent: PackedInt32Array = PackedInt32Array()
## Rest direction (skeleton space) from each limb bone to the next joint.
var _aim_rest: Dictionary[StringName, Vector3] = {}
## Pelvis bone origin relative to the midpoint of the hip joints, at rest.
var _hips_offset := Vector3.ZERO
## Height of the ankle joint above the ground when standing, in the puppet's space.
var _ankle_height := 0.07
## Rest axis (skeleton space) each limb bone's elbow or knee bends about.
var _hinge_rest: Dictionary[StringName, Vector3] = {}
## Rest direction of each hand from the wrist to the knuckles, across the palm from the little
## finger to the index finger, and of each foot toward the toes along the ground.
var _hand_rest: Dictionary[String, Vector3] = {}
var _grip_rest: Dictionary[String, Vector3] = {}
var _toe_rest: Dictionary[String, Vector3] = {}
## Hinge axis and direction of each upper limb bone in the last recorded frame shown. A
## straight limb does not say how it is twisted, so the twist carries over from when it bent.
var _hinge_last: Dictionary[StringName, Vector3] = {}
var _dir_last: Dictionary[StringName, Vector3] = {}
## The way each palm faces at rest (skeleton space), and each wrist's place in the last
## recorded frame shown (puppet space), from which the hand's speed is worked out.
var _palm_rest: Dictionary[String, Vector3] = {}
var _wrist_last: Dictionary[String, Vector3] = {}
## Each hand as posed, in the puppet's space: origin in the palm, X across it toward the
## index finger, Y along the fingers, Z out of the palm.
var _hand_frame: Dictionary[String, Transform3D] = {}


static func available() -> bool:
	return ResourceLoader.exists(MODEL)


static var _tops: Dictionary[int, float] = {}


## The top of the head in the model at rest: the highest point of the body mesh itself. Its
## bounds would do, but they also take in how far the face keys can move it.
static func mesh_top(mesh: Mesh) -> float:
	var key := mesh.get_instance_id()
	if not _tops.has(key):
		var top := -INF
		for surface: int in mesh.get_surface_count():
			var verts: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				top = maxf(top, v.y)
		_tops[key] = top if top > -INF else mesh.get_aabb().end.y
	return _tops[key]


## The model file for a build (the standard one if that build has not been made).
static func model_for(b: StringName) -> String:
	var path := "res://assets/characters/player_%s.glb" % b
	return path if b != &"standard" and ResourceLoader.exists(path) else MODEL


## The build for a player of this height, weight and position (A): by body mass index, with
## catchers and first basemen a little thicker and centre fielders and middle infielders a
## little leaner, as clubs tend to play them.
static func build_for(height_cm: float, weight_kg: float, position: Position.Kind = Position.Kind.DH) -> StringName:
	var m := height_cm / 100.0
	var bmi := weight_kg / maxf(m * m, 1.0)
	match position:
		Position.Kind.C, Position.Kind.B1:
			bmi += 0.8
		Position.Kind.CF, Position.Kind.SS, Position.Kind.B2:
			bmi -= 0.6
	if bmi < 25.0:
		return &"lean"
	if bmi < 27.6:
		return &"standard"
	if bmi < 29.8:
		return &"solid"
	return &"heavy"


## Gives the figure another player's body: his build's model and his height.
## True when the figure took another model (and painted it in its uniform).
func set_body(height_m: float, b: StringName) -> bool:
	var t := FrameProbe.now()
	var changed := _set_body(height_m, b)
	FrameProbe.add(&"set_body" if changed else &"set_height", t)
	return changed


func _set_body(height_m: float, b: StringName) -> bool:
	if _model == null:
		height = height_m
		build = b
		return false
	if b != build or model_for(b) != model_for(build):
		var was := model_for(build)
		build = b
		height = height_m
		var old := _model
		remove_child(old)
		var again: Node3D = null
		if keep_worn:
			_worn[was] = old
			again = _worn.get(model_for(b))
			_worn.erase(model_for(b))
			while _worn.size() > worn_limit:
				var oldest: String = _worn.keys()[0]
				(_worn[oldest] as Node).queue_free()
				_worn.erase(oldest)
		else:
			old.queue_free()
		var t_load := FrameProbe.now()
		if again != null:
			_adopt_model(again)
		else:
			_load_model()
		FrameProbe.add(&"model_adopt" if again != null else &"model_load", t_load)
		_measure()
		_measure_fingers()
		_curls_for = -1
		_hinge_last.clear()
		_dir_last.clear()
		_wrist_last.clear()
		_paint()
		if logo != "":
			set_logo(logo, _logo_colour)
		return true
	if not is_equal_approx(height_m, height):
		height = height_m
		_model.scale = Vector3.ONE * (height / mesh_top(_mesh.mesh))
		_recompute_frames()
		_measure()
	return false


func _ready() -> void:
	_load_model()
	_measure()
	_measure_fingers()
	_paint()
	_build_props()
	apply(PuppetClips.fielder_ready())
	set_notify_local_transform(true)


## A left-hander is drawn as his own mirror image (scale.x = -1). Two things go wrong on a
## mirror image unless it is painted for it (the user, 2026-11-23: "a batter whose helmet is
## see-through"): what is written on him reads backwards, and every surface drawn from both
## sides is lit inside-out (the engine tells a surface's front from its back by its winding,
## which a mirror image turns round: a glossy helmet then mirrored the park and looked like
## glass). So a figure is painted again whenever it becomes, or stops being, a mirror image.
var _mirrored := false
## Surfaces given a material only for the mirror image: [part, surface].
var _mirror_only: Array[Array] = []


## Keep the models this figure has worn (by model file), hidden, for when a man of that build comes
## up again (the batter: a model loaded and painted anew for each batter of another build stalled
## the game some 70 ms — the user, 2026-11-23: "it stutters a little"). Off for the rest: a field
## of figures each keeping four would cost too much memory.
var keep_worn := false
## How many it keeps besides the one it wears: a fielder, the man at his place in the other side
## (the sides changing over loaded and painted a model for each of them, 50-160 ms in all).
var worn_limit := 4
var _worn: Dictionary = {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for kept: Variant in _worn.values():
			if is_instance_valid(kept):
				(kept as Node).free()
		_worn.clear()
		return
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED and _model != null and _mesh != null:
		if (transform.basis.determinant() < 0.0) != _mirrored:
			_paint()
			set_logo(logo, _logo_colour)


func _recompute_frames() -> void:
	_to_puppet = Transform3D.IDENTITY
	var node: Node3D = _skeleton
	while node != self:
		_to_puppet = node.transform * _to_puppet
		node = node.get_parent() as Node3D
	_to_skeleton = _to_puppet.affine_inverse()


## The body models, kept loaded once read: when the last figure of a build let go of its
## model the engine dropped it, and the next batter of that build read the 13 MB file again,
## stalling the game for a second or more at a change of sides (the user, 2026-11-23).
static var _scenes: Dictionary = {}


static func scene_for(b: StringName) -> PackedScene:
	var path := model_for(b)
	if not _scenes.has(path):
		_scenes[path] = load(path) as PackedScene
	return _scenes[path]


## Every build's model read now (a game, as it loads).
static func warm() -> void:
	for b: StringName in [&"standard", &"lean", &"solid", &"heavy"]:
		scene_for(b)


func _load_model() -> void:
	var model := scene_for(build).instantiate() as Node3D
	# glTF characters face +Z; the puppet's space faces -Z.
	model.rotation.y = PI
	_adopt_model(model)


## Puts a model on the figure (one just loaded, or one it wore before) and finds its parts.
func _adopt_model(model: Node3D) -> void:
	add_child(model)
	_model = model
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_mesh = model.find_child("Body", true, false) as MeshInstance3D
	_pants = model.find_child("Pants", true, false) as MeshInstance3D
	_jersey = model.find_child("Jersey", true, false) as MeshInstance3D
	_bent_shown = [-1.0, -1.0, -1.0, -1.0]
	model.scale = Vector3.ONE * (height / mesh_top(_mesh.mesh))
	_cap = model.find_child("Cap", true, false) as MeshInstance3D
	_helmet = model.find_child("Helmet", true, false) as MeshInstance3D
	_flaps.clear()
	for side: StringName in [&"Left", &"Right"]:
		var flap := model.find_child("HelmetFlap" + side, true, false) as MeshInstance3D
		if flap != null:
			_flaps[side] = flap
			# The flap's thin front edge threw a hairline shadow down the cheek, like a tear
			# track; the helmet's shell shades the face without it.
			flap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The letters it had on its cap and helmet when it was last worn (made anew for a model put back
	# on, they piled up on it, two more at every change of sides, the old club's letter under the
	# new one's: 2026-11-29).
	_logos.clear()
	if model.has_meta(&"logos"):
		_logos.assign(model.get_meta(&"logos"))
	# Detail too small to see from afar stops being drawn there; the body and
	# clothes drop to simpler meshes with distance by themselves (the import makes their LODs).
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var far: float = FAR_DETAIL.get(_detail_kind(String(part.name)), 0.0)
		if far > 0.0:
			part.visibility_range_end = far
			part.visibility_range_end_margin = 2.0
		if NO_SHADOW.has(String(part.name)):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gear_parts.clear()
	for piece: StringName in OPTIONAL_GEAR:
		var part := model.find_child(piece, true, false) as MeshInstance3D
		if part != null:
			_gear_parts[piece] = part
	_recompute_frames()


func set_colors(jersey_color: Color, pants_color: Color, cap_color: Color) -> void:
	super.set_colors(jersey_color, pants_color, cap_color)
	uniform.jersey = jersey_color
	uniform.pants = pants_color
	uniform.cap = cap_color
	uniform.socks = cap_color
	uniform.trim = cap_color
	repaint()


## Applies the current uniform style, lettering and gloves to the model.
func repaint() -> void:
	if _mesh != null:
		var t := FrameProbe.now()
		_paint()
		FrameProbe.add(&"repaint", t)


func set_back_lettering(number: int, player_name: String, ink: Color = Color.BLACK) -> void:
	uniform.number = number
	uniform.player_name = player_name
	uniform.ink = ink
	repaint()


func apply(pose: PuppetPose) -> void:
	var t := FrameProbe.now()
	_apply_pose(pose)
	FrameProbe.add(&"puppet_pose", t)


func _apply_pose(pose: PuppetPose) -> void:
	bat_grip_share = 0.5
	solve(pose)
	_show_gear()
	_hinge_last.clear()
	var basis_for: Dictionary[int, Basis] = {}
	var curl := _finger_curls()

	# Spine: from the pelvis frame (heading plus a little lean) to the chest frame.
	var hip_right := hip_basis * Vector3.RIGHT
	var pelvis := Basis(hip_right, -pose.lean * 0.3) * hip_basis
	var chest := Basis(hip_right, -pose.lean) * chest_basis
	_turn_spine(basis_for, pelvis, chest)
	_turn(basis_for, &"Neck", Basis(pelvis.get_rotation_quaternion().slerp(chest.get_rotation_quaternion(), 0.6)))
	_turn(basis_for, &"Head", chest_basis)
	_turn(basis_for, &"LeftFoot", hip_basis)
	_turn(basis_for, &"RightFoot", hip_basis)

	# First pass: bend the spine, then read where the model's own shoulders and hips ended
	# up and solve the arms and legs again from there, so hands and feet land on target.
	var globals := _walk(basis_for, curl, pose.hips, true)
	if has_look_target:
		_aim_head(basis_for, _to_puppet * globals[_bone[&"Head"]].origin)
	var elbow_out := chest_basis * Vector3.RIGHT
	var back := chest_basis * Vector3.BACK
	for side: int in [-1, 1] as Array[int]:
		var name := "Right" if side > 0 else "Left"
		var shoulder := _to_puppet * globals[_bone[StringName(name + "UpperArm")]].origin
		var hand := _reach(shoulder, pose.r_hand if side > 0 else pose.l_hand, upper_arm + lower_arm)
		joints[StringName(name + "UpperArm")] = shoulder
		joints[StringName(name + "LowerArm")] = _two_bone(shoulder, hand, upper_arm, lower_arm, elbow_out * (0.5 * side) - Vector3.UP + back * 0.5)
		joints[StringName(name + "Hand")] = hand
		var hip := _to_puppet * globals[_bone[StringName(name + "UpperLeg")]].origin
		var ankle := _reach(hip, pose.r_foot if side > 0 else pose.l_foot, upper_leg + lower_leg)
		joints[StringName(name + "UpperLeg")] = hip
		joints[StringName(name + "LowerLeg")] = _two_bone(hip, ankle, upper_leg, lower_leg, hip_basis * Vector3.FORWARD + hip_right * (0.3 * side))
		joints[StringName(name + "Foot")] = ankle

	# Limbs: aim each bone from its joint toward the next one.
	for pair: Array in LIMBS:
		var from: StringName = pair[0]
		var to: StringName = pair[1]
		var want := _to_skeleton.basis * (joints[to] - joints[from])
		if want.length() < 1e-5:
			continue
		var index := _bone[from]
		basis_for[index] = Basis(Quaternion(_aim_rest[from], want.normalized())) * _rest[index].basis

	_pose_bones(_walk(basis_for, curl, pose.hips))
	_place_props(pose.bat_dir)


## The middle of the head (with its helmet) above the head bone's root (m).
const HEAD_ABOVE_BONE := 0.09


## Two hands on one bat stay on it together: where one arm of the game's man could not reach
## where his hand was to go (a follow-through out at the end of the arms), the other hand goes
## with it, as far from it as the recording's are apart (the user, 2026-12-04: the bat floating
## off between hands half a metre apart after contact). Only while the recording holds the bat
## in both hands.
const HANDS_ON_BAT := 0.25


func _hands_together(frame: Dictionary[StringName, Vector3], globals: Array, wrists: Dictionary, upper_arm: float, lower_arm: float) -> void:
	if not frame.has(&"BatGrip") or frame[&"LeftHand"].distance_to(frame[&"RightHand"]) > HANDS_ON_BAT:
		return
	var short := 0.0
	for side: String in JointClip.SIDES:
		short = maxf(short, (wrists[side] as Vector3).distance_to(joints[StringName(side + "Hand")]))
	if short < 0.02:
		return
	# Both hands drawn in together toward the chest, as they are to each other, till both arms
	# reach them.
	var shoulders := {}
	for side: String in JointClip.SIDES:
		shoulders[side] = _to_puppet * (globals[_bone[StringName(side + "UpperArm")]] as Transform3D).origin
	var chest: Vector3 = (shoulders["Left"] as Vector3).lerp(shoulders["Right"], 0.5)
	var reach := (upper_arm + lower_arm) * 0.97
	var left: Vector3 = wrists["Left"]
	var right: Vector3 = wrists["Right"]
	for i: int in 12:
		if left.distance_to(shoulders["Left"]) <= reach and right.distance_to(shoulders["Right"]) <= reach:
			break
		var middle := left.lerp(right, 0.5)
		var pull := (chest - middle).limit_length(0.04)
		left += pull
		right += pull
	_fit_limb(frame, "Left", ["UpperArm", "LowerArm", "Hand"], shoulders["Left"], left, upper_arm, lower_arm)
	_fit_limb(frame, "Right", ["UpperArm", "LowerArm", "Hand"], shoulders["Right"], right, upper_arm, lower_arm)


## Where the recording holds its bat between its hands (Puppet.bat_grip_share): its grip's
## place along the line from the left wrist to the right, kept between the two. (Always half
## way, a batter who let go with his top hand after contact had his bat floating in the air
## between his hands: the user, 2026-12-04.)
static func recorded_grip_share(frame: Dictionary[StringName, Vector3]) -> float:
	if not frame.has(&"BatGrip") or not frame.has(&"LeftHand") or not frame.has(&"RightHand"):
		return 0.5
	var l: Vector3 = frame[&"LeftHand"]
	var r: Vector3 = frame[&"RightHand"]
	var across := r - l
	if across.length_squared() < 0.0001:
		return 0.5
	return clampf((frame[&"BatGrip"] - l).dot(across) / across.length_squared(), 0.0, 1.0)


## Poses the model from recorded joint positions. The recording is of someone with other
## proportions, so it is fitted: the pelvis path is scaled by leg length, the trunk takes the
## recorded orientations, and feet and hands are placed with two-bone IK from the model's own
## hips and shoulders, bending toward the recorded knees and elbows. Feet therefore stay where
## the recorded feet stood, and two hands on a bat stay together.
func apply_joints(frame: Dictionary[StringName, Vector3], source: JointClip, hands_offset: Vector3 = Vector3.ZERO) -> void:
	var t := FrameProbe.now()
	_apply_joints(frame, source, hands_offset)
	FrameProbe.add(&"puppet_joints", t)


func _apply_joints(frame: Dictionary[StringName, Vector3], source: JointClip, hands_offset: Vector3 = Vector3.ZERO) -> void:
	_show_gear()
	var basis_for: Dictionary[int, Basis] = {}
	var curl := _finger_curls()

	var hip_mid := frame[&"LeftUpperLeg"].lerp(frame[&"RightUpperLeg"], 0.5)
	var top := frame[&"ThoraxTop"]
	var bottom := frame[&"ThoraxBottom"]
	var across_chest := frame[&"RightUpperArm"] - frame[&"LeftUpperArm"]
	if frame.has(&"ThoraxRight"):
		across_chest = frame[&"ThoraxRight"] - top
	var pelvis := _body_frame(frame[&"RightUpperLeg"] - frame[&"LeftUpperLeg"], bottom - hip_mid, PELVIS_UPRIGHT)
	var chest := _body_frame(across_chest, top - bottom, CHEST_UPRIGHT)
	hip_basis = pelvis
	chest_basis = chest
	spine_dir = chest.y
	_turn_spine(basis_for, pelvis, chest)
	_turn(basis_for, &"Neck", chest)
	_turn(basis_for, &"Head", chest)

	var leg_scale := (upper_leg + lower_leg) / source.leg_length
	var arm_scale := (upper_arm + lower_arm) / source.arm_length
	var hips := _fit(hip_mid, source, leg_scale)
	joints[&"Hips"] = hips

	# First pass places the trunk; arms and legs are then solved from where the model's own
	# shoulders and hips are. Hands are placed relative to the middle of the shoulders, so the
	# distance between them is the recorded one.
	var globals := _walk(basis_for, curl, hips, true)
	_face_target(basis_for, _to_puppet * globals[_bone[&"Head"]].origin, chest)
	# (Where his head is, for the bat to keep clear of: Puppet.bat_clear_of_body.)
	joints[&"Head"] = _to_puppet * globals[_bone[&"Head"]].origin + Vector3.UP * HEAD_ABOVE_BONE
	var recorded_mid := frame[&"LeftUpperArm"].lerp(frame[&"RightUpperArm"], 0.5)
	var model_mid := _to_puppet * globals[_bone[&"LeftUpperArm"]].origin.lerp(globals[_bone[&"RightUpperArm"]].origin, 0.5)
	var wrists := {}
	for side: String in JointClip.SIDES:
		var shoulder := _to_puppet * globals[_bone[StringName(side + "UpperArm")]].origin
		var wrist := model_mid + (frame[StringName(side + "Hand")] - recorded_mid) * arm_scale + hands_offset
		wrists[side] = wrist
		_fit_limb(frame, side, ["UpperArm", "LowerArm", "Hand"], shoulder, wrist, upper_arm, lower_arm)
	_hands_together(frame, globals, wrists, upper_arm, lower_arm)
	for side: String in JointClip.SIDES:
		var hip := _to_puppet * globals[_bone[StringName(side + "UpperLeg")]].origin
		var ankle := _fit(frame[StringName(side + "Foot")], source, leg_scale)
		_fit_limb(frame, side, ["UpperLeg", "LowerLeg", "Foot"], hip, ankle, upper_leg, lower_leg)

	bat_grip_share = recorded_grip_share(frame) if frame.has(&"LeftHand") and frame[&"LeftHand"].distance_to(frame[&"RightHand"]) > HANDS_ON_BAT else 0.5
	var bat := bat_steady(bat_direction(frame))
	var pelvis_turn := basis_for[_bone[&"Hips"]] * _rest[_bone[&"Hips"]].basis.inverse()
	var chest_turn := basis_for[_bone[&"UpperChest"]] * _rest[_bone[&"UpperChest"]].basis.inverse()
	for side: String in JointClip.SIDES:
		_orient_limb(basis_for, StringName(side + "UpperArm"), StringName(side + "LowerArm"), StringName(side + "Hand"), chest_turn, false)
		_orient_limb(basis_for, StringName(side + "UpperLeg"), StringName(side + "LowerLeg"), StringName(side + "Foot"), pelvis_turn, true)
		_orient_hand(basis_for, side, frame, bat)
		_orient_foot(basis_for, side, joints[StringName(side + "Foot")].y - _ankle_height)

	_pose_bones(_walk(basis_for, curl, hips))
	_place_props(bat)


## Forgets the limb twists carried over from earlier recorded frames. Call when the figure
## is about to show an unrelated motion.
func reset_motion() -> void:
	super.reset_motion()
	_hinge_last.clear()
	_dir_last.clear()
	_wrist_last.clear()


## A baseball's radius (m), and how far a finger's pad is from its bone (half its thickness).
const BALL_RADIUS := 0.0367
const PAD_DEPTH := 0.008


## A held ball: where it touches the pads of the index and middle fingers and of the thumb, as
## a pitcher holds it (the user, 2026-12-02: "the pitcher's hand and the ball look apart" — it
## had been set a fixed way out along the fingers, the fingers going into it and their tips
## hidden, the ball sitting on the ends of them). Of the two places a ball touching all three
## can be, the one inside the hand (toward the palm) but clear of the knuckles.
func ball_spot(hand: StringName) -> Vector3:
	var side := "Left" if hand == &"LeftHand" else "Right"
	if not _hand_frame.has(side):
		return joints[hand]
	var frame := _hand_frame[side]
	var fallback := frame.origin + frame.basis.y * 0.03 + frame.basis.z * 0.044
	var pads: Array[Vector3] = []
	for chain: Array in [["IndexIntermediate", "IndexDistal", 0.011], ["MiddleIntermediate", "MiddleDistal", 0.011], ["ThumbProximal", "ThumbDistal", 0.012]]:
		var from := StringName(side + str(chain[0]))
		var to := StringName(side + str(chain[1]))
		if _shown.is_empty() or not _bone.has(from) or not _bone.has(to):
			return fallback
		var a := _to_puppet * _shown[_bone[from]].origin
		var b := _to_puppet * _shown[_bone[to]].origin
		pads.append(b + (b - a).normalized() * float(chain[2]))
	var ab := pads[1] - pads[0]
	var ac := pads[2] - pads[0]
	var normal := ab.cross(ac)
	if normal.length_squared() < 1e-10:
		return fallback
	var around := pads[0] + (normal.cross(ab) * ac.length_squared() + ac.cross(normal) * ab.length_squared()) / (2.0 * normal.length_squared())
	var reach := BALL_RADIUS + PAD_DEPTH
	# (Pads in a line, or spread wider than a ball, have no ball between them: the circle through
	# three nearly in a line has its middle metres off, and a ball held in a fielder's hand as
	# he got up from a dive jumped 1.9 m and 3.4 m between frames, 2026-12-08.)
	if around.distance_to(pads[0]) > reach * 1.5:
		return fallback
	var off := sqrt(maxf(reach * reach - around.distance_squared_to(pads[0]), 0.0))
	normal = normal.normalized()
	# (Toward the palm: the side of the pads' plane the palm faces.)
	if normal.dot(frame.basis.z) < 0.0:
		normal = -normal
	var inside := around + normal * off
	var knuckle := frame.origin
	if inside.distance_to(knuckle) < reach + 0.004:
		return around - normal * off
	return inside


func _build_props() -> void:
	super._build_props()
	_use_prop(&"Bat", &"bat", Color(0.66, 0.5, 0.32), 0.55, 26.0)
	if _parts[&"Bat"].material_override != null and ResourceLoader.exists(BatWood.SHADER):
		_parts[&"Bat"].material_override = BatWood.material()


## Replaces a stand-in shape with the real piece of equipment, if it has been built.
func _use_prop(part: StringName, prop: StringName, colour: Color, roughness: float, grain_scale: float) -> void:
	var path: String = PROPS[prop]
	if not ResourceLoader.exists(path):
		return
	var scene := (load(path) as PackedScene).instantiate()
	var source := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var surface := StandardMaterial3D.new()
	surface.albedo_color = colour
	surface.roughness = roughness
	surface.normal_enabled = true
	surface.normal_texture = _grain()
	surface.normal_scale = 0.6
	surface.uv1_triplanar = true
	surface.uv1_scale = Vector3.ONE * grain_scale
	if part == &"Glove":
		# A glove is leather: the scan's grain and creases, and oiled leather's uneven sheen.
		SurfaceLibrary.dress(surface, "leather", 0.14, 1.0, false, false)
	_parts[part].mesh = source.mesh
	_parts[part].material_override = surface
	# A glove's second surface is its laces (make_props.py glove_laces): lighter rawhide.
	if part == &"Glove" and source.mesh.get_surface_count() > 1:
		_parts[part].material_override = null
		var lace := surface.duplicate() as StandardMaterial3D
		lace.albedo_color = LACE_COLOUR
		lace.roughness = 0.6
		for i: int in source.mesh.get_surface_count():
			_parts[part].set_surface_override_material(i, lace if i == 1 else surface)
	scene.free()


## The rawhide laces of a glove.
const LACE_COLOUR := Color(0.62, 0.43, 0.24)


## Where a caught ball's centre sits in each glove, in the hand's frame (make_props.py: the
## pocket's floor is some 2.5 cm off the palm side, and the ball is 3.7 cm round it).
const POCKET := {
	&"glove": Vector3(-0.03, 0.05, 0.062), &"outfield": Vector3(-0.03, 0.055, 0.062),
	&"first_base": Vector3(-0.005, 0.06, 0.055), &"mitt": Vector3(-0.012, 0.05, 0.052),
}


func glove_pocket() -> Vector3:
	if not _hand_frame.has("Left"):
		return super.glove_pocket()
	return _hand_frame["Left"] * (POCKET.get(glove_kind, POCKET[&"glove"]) as Vector3)


## Where the glove's pocket is in the pose last given, before any easing from the one shown
## (the same as glove_pocket when nothing is easing): a glove drawn to a ball has to be measured
## in the pose it is drawn in (measured part way through an easing, each pass made up for a
## miss the easing would make up itself, and the glove went a metre past: 2026-12-03).
func target_glove_pocket() -> Vector3:
	if _target.size() != _rest.size() or _ease_left <= 0.0:
		return glove_pocket()
	var index := _bone[&"LeftHand"]
	var middle: int = _bone.get(&"LeftMiddleProximal", index)
	var turn := _to_puppet.basis.orthonormalized() * (_target[index].basis * _rest[index].basis.inverse())
	var fingers := (turn * _hand_rest["Left"]).normalized()
	var palm := _square_to(turn * _palm_rest["Left"], fingers)
	var frame := Transform3D(Basis(fingers.cross(palm), fingers, palm), _to_puppet * _target[middle].origin)
	return frame * (POCKET.get(glove_kind, POCKET[&"glove"]) as Vector3)


func _place_props(direction: Vector3) -> void:
	super._place_props(direction)
	var glove := _parts[&"Glove"]
	if not glove.visible or not _hand_frame.has("Left"):
		return
	if _glove_shown != glove_kind:
		_glove_shown = glove_kind
		_use_prop(&"Glove", glove_kind, Color(0.35, 0.19, 0.085), 0.72, 12.0)
	# The glove is worn: it sits in the hand's frame, knuckles at its origin.
	glove.transform = _hand_frame["Left"]


func _show_gear() -> void:
	# headgear: &"cap", &"helmet" (batting), or &"none" (the catcher's helmet is gear).
	_cap.visible = headgear == &"cap"
	_helmet.visible = headgear == &"helmet"
	for side: StringName in _flaps:
		_flaps[side].visible = headgear == &"helmet" and (side == &"Left" or helmet_flaps == &"both")
	var button := _model.find_child("CapButton", true, false) as MeshInstance3D
	if button != null:
		button.visible = _cap.visible
	for i: int in _logos.size():
		_logos[i].visible = logo != "" and ((_cap.visible or gear.has(&"UmpireCap")) if i == 0 else _helmet.visible)
	# The piping down the trousers, on the uniforms that have it.
	var stripe := _model.find_child("PantsStripe", true, false) as MeshInstance3D
	if stripe != null:
		stripe.visible = uniform.pants_stripe and not high_socks
	# Under a cap or a helmet all that shows of the hair is what is cropped close to the
	# skull (drawn on the skin, match/skin.gdshader); the locks are for a bare head.
	var bare := headgear == &"none" and not gear.has(&"CatcherHelmet") and not gear.has(&"UmpireCap")
	for part: Node in _model.find_children("Hair*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).visible = bare and String(part.name) == "Hair%d" % hair
	for piece: StringName in _gear_parts:
		_gear_parts[piece].visible = gear.has(piece) or (headgear == &"helmet" and guards.has(piece))


## The body and the parts that carry the face keys (eyes, brows, lashes).
func _face_meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = [_mesh]
	for part: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var n := String(part.name)
		if n == "Eyes" or n == "Eyelashes" or n.begins_with("Eyebrows"):
			out.append(part as MeshInstance3D)
	return out


## Sets a face key on the body and the parts that have it; true when the body has it.
static func _set_face_key(faces: Array[MeshInstance3D], key: String, amount: float) -> bool:
	var found := false
	for m: MeshInstance3D in faces:
		var index := m.find_blend_shape_by_name(StringName(key))
		if index >= 0:
			m.set_blend_shape_value(index, amount)
			found = found or m == faces[0]
	return found


## Only his own brows show (Eyebrows for the first style, Eyebrows2..4 the others); none over a
## photographed face (its own brows are in the photograph).
func _show_brows() -> void:
	if _model == null:
		return
	var photo := not face_photo.is_empty()
	for part: Node in _model.find_children("Eyebrows*", "MeshInstance3D", true, false):
		var n := String(part.name)
		(part as MeshInstance3D).visible = not photo and n == ("Eyebrows" if brow == 1 else "Eyebrows%d" % brow)


## The photographed face he wears (FaceLibrary.pick), or empty: the painted skin.
var face_photo: Dictionary = {}


static func _gain_of(photo: Dictionary) -> Vector3:
	var g: Array = photo.get("gain", [1.0, 1.0, 1.0])
	return Vector3(float(g[0]), float(g[1]), float(g[2]))


## The skin's surfaces painted again (another face): only they, not the uniform.
func _repaint_skin() -> void:
	if _mesh == null or _mesh.mesh == null:
		return
	for surface: int in _mesh.mesh.get_surface_count():
		var original := _mesh.mesh.surface_get_material(surface)
		if original != null and (original.resource_name == "Skin" or original.resource_name == "Hands"):
			_paint_one(_mesh, surface, original, original.resource_name, {})
	_show_brows()


## How far a lifted foot's toes hang down, past the right angle to the shin (degrees).
const FOOT_HANG_DEG := 32.0


## Sets the bones from pelvis to upper chest, spreading the turn and lean between the two
## frames along the spine.
func _turn_spine(basis_for: Dictionary[int, Basis], pelvis: Basis, chest: Basis) -> void:
	var pelvis_q := pelvis.get_rotation_quaternion()
	var chest_q := chest.get_rotation_quaternion()
	_turn(basis_for, &"Hips", pelvis)
	_turn(basis_for, &"Spine", Basis(pelvis_q.slerp(chest_q, 0.34)))
	_turn(basis_for, &"Chest", Basis(pelvis_q.slerp(chest_q, 0.67)))
	_turn(basis_for, &"UpperChest", chest)


## Writes bone poses to the skeleton from global transforms, and records where the model's
## hands really are so the ball and bat sit in them.
## The bones as last shown and as last posed (skeleton space), as they were shown at the end
## of the last frame, and an easing from a pose shown before: the bones it started from, how
## long it takes and how much of it is left.
var _shown: Array[Transform3D] = []
var _target: Array[Transform3D] = []
var _frame_shown: Array[Transform3D] = []
var _ease_from: Array[Transform3D] = []
var _ease_length := 0.0
var _ease_left := 0.0


## Eases from the bones shown at the end of the last frame: the pose given in this frame is
## shown again from there.
func ease_from_shown(seconds: float) -> void:
	if _frame_shown.size() != _rest.size() or seconds <= 0.0:
		return
	_ease_from = _frame_shown.duplicate()
	_ease_length = seconds
	_ease_left = seconds
	if _target.size() == _rest.size():
		_pose_bones(_target.duplicate())
		_place_props(bat_dir)


## No easing: the next pose is shown as it is (a replay's first frame, put in place outright).
func ease_stop() -> void:
	_ease_left = 0.0


## The end of a frame: the easing moves on, and what is shown now is kept for the next change.
func ease_step(dt: float) -> void:
	_ease_left = maxf(_ease_left - dt, 0.0)
	_frame_shown = _shown


func shown_hips_height() -> float:
	if _shown.is_empty():
		return super.shown_hips_height()
	return (_to_puppet * _shown[_bone[&"Hips"]].origin).y


func _pose_bones(globals: Array[Transform3D]) -> void:
	_target = globals.duplicate()
	if _ease_left > 0.0 and _ease_from.size() == globals.size():
		# Part way from the bones shown when the change came to the new pose.
		var f := smoothstep(0.0, 1.0, 1.0 - _ease_left / _ease_length)
		for i: int in globals.size():
			globals[i] = _ease_from[i].interpolate_with(globals[i], f)
	_shown = globals
	for i: int in _rest.size():
		var parent_global := Transform3D.IDENTITY if _parent[i] < 0 else globals[_parent[i]]
		var local := parent_global.affine_inverse() * globals[i]
		_skeleton.set_bone_pose_position(i, local.origin)
		_skeleton.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())
	_bend_garments(globals)
	for side: String in JointClip.SIDES:
		var hand := StringName(side + "Hand")
		var index := _bone[hand]
		var middle: int = _bone.get(StringName(side + "MiddleProximal"), index)
		joints[hand] = _to_puppet * globals[index].origin.lerp(globals[middle].origin, 0.7)
		var turn := _to_puppet.basis.orthonormalized() * (globals[index].basis * _rest[index].basis.inverse())
		var fingers := (turn * _hand_rest[side]).normalized()
		var palm := _square_to(turn * _palm_rest[side], fingers)
		_hand_frame[side] = Transform3D(Basis(fingers.cross(palm), fingers, palm), _to_puppet * globals[middle].origin)


## How far a leg bends at the hip and the knee where the trousers' bent folds are baked
## (tools/blender/make_player.py BENT_HIP, BENT_KNEE).
const BENT_HIP := 40.0
const BENT_KNEE := 55.0


## How far each leg is bent, 0 straight to 1 bent as far as the trousers' bent folds were
## baked: its knee, or its hip bent forward (the thigh in the pelvis's frame, against how it
## hangs at rest), whichever is further.
func leg_bend(globals: Array[Transform3D], side: String) -> float:
	var hip := _bone[StringName(side + "UpperLeg")]
	var knee := _bone[StringName(side + "LowerLeg")]
	var thigh := globals[knee].origin - globals[hip].origin
	var shin := globals[_bone[StringName(side + "Foot")]].origin - globals[knee].origin
	var upper := StringName(side + "UpperLeg")
	var lower := StringName(side + "LowerLeg")
	var knee_bend := rad_to_deg(thigh.angle_to(shin) - _aim_rest[upper].angle_to(_aim_rest[lower]))
	var hips := _bone[&"Hips"]
	var pelvis := globals[hips].basis.orthonormalized() * _rest[hips].basis.orthonormalized().inverse()
	var hung := pelvis.inverse() * thigh
	var forward := _square_to((_origin(&"LeftUpperLeg") - _origin(&"RightUpperLeg")).cross(Vector3.UP), _aim_rest[upper])
	var hip_bend := rad_to_deg(atan2(hung.dot(forward), hung.dot(_aim_rest[upper])))
	return clampf(maxf(knee_bend / BENT_KNEE, hip_bend / BENT_HIP), 0.0, 1.0)


## Where each upper arm points in the jersey's stance folds (tools/blender/make_player.py
## BENT_ARMS, here in the game's axes: x to the model's left, y up, z to the front), in the frame
## of the shoulder it hangs from: a right-handed batter's, the front arm out in front of the
## chest, the back one out to the side (the mean of the 20 recorded stances).
const ARM_BENT: Dictionary[String, Vector3] = {"Left": Vector3(-0.36, -0.26, 0.89), "Right": Vector3(-0.83, -0.41, 0.39)}


## How near an arm is to where it is in the jersey's stance folds: 1 there, 0 as far from it as
## at rest (or further).
func arm_bend(globals: Array[Transform3D], side: String) -> float:
	var upper := StringName(side + "UpperArm")
	var shoulder := _bone[StringName(side + "Shoulder")]
	var arm := globals[_bone[StringName(side + "LowerArm")]].origin - globals[_bone[upper]].origin
	var turn := globals[shoulder].basis.orthonormalized() * _rest[shoulder].basis.orthonormalized().inverse()
	var here := turn.inverse() * arm
	var bent := ARM_BENT[side].normalized()
	return clampf(1.0 - here.angle_to(bent) / maxf(_aim_rest[upper].angle_to(bent), 0.1), 0.0, 1.0)


func _bend_garments(globals: Array[Transform3D]) -> void:
	for i: int in 4:
		var part := _pants if i < 2 else _jersey
		if part == null or not part.visible:
			continue
		var side := JointClip.SIDES[i % 2]
		var bend := leg_bend(globals, side) if i < 2 else arm_bend(globals, side)
		# (Only when it has changed enough to see: one call to the renderer a side.)
		if absf(bend - _bent_shown[i]) > 0.02:
			_bent_shown[i] = bend
			part.set_instance_shader_parameter(&"bend_l" if i % 2 == 0 else &"bend_r", bend)


## A recorded point moved to where it belongs for this model: scaled about the origin on the
## ground, with the standing ankle height of the recording mapped to the model's.
func _fit(point: Vector3, source: JointClip, scale_by: float) -> Vector3:
	return Vector3(point.x * scale_by, (point.y - source.ankle_height) * scale_by + _ankle_height, point.z * scale_by)


## Works out the joints of one arm or leg: from the model's own shoulder or hip to a target
## for the wrist or ankle, bending toward the recorded elbow or knee.
##
## A nearly straight limb is a bad case for IK: a few millimetres in the target swing the bend
## by many degrees, and recordings are not that exact. So when the target is near full stretch
## and the recorded limb is nearly straight too, the bend is taken from the recording, and the
## end lands where that bend puts it, which is within a centimetre or so of the target.
func _fit_limb(frame: Dictionary[StringName, Vector3], side: String, parts: Array[String], root: Vector3, target: Vector3, l1: float, l2: float) -> void:
	var names: Array[StringName] = [StringName(side + parts[0]), StringName(side + parts[1]), StringName(side + parts[2])]
	var upper := frame[names[1]] - frame[names[0]]
	var lower := frame[names[2]] - frame[names[1]]
	var reach := l1 + l2
	var to := target - root
	var distance := maxf(to.length(), 1e-4)
	# Cosine of the recorded bend: 1 is a straight limb.
	var straightness := upper.normalized().dot(lower.normalized())
	var same_bend := sqrt(maxf(l1 * l1 + l2 * l2 + 2.0 * l1 * l2 * straightness, 0.0))
	var weight := smoothstep(0.9, 0.985, distance / reach) * smoothstep(0.82, 0.95, straightness)
	var tip := root + to / distance * lerpf(minf(distance, reach * 0.9995), same_bend, weight)
	joints[names[0]] = root
	joints[names[1]] = _two_bone(root, tip, l1, l2, upper)
	joints[names[2]] = tip


## Orientation of the pelvis or ribcage from its side-to-side and upward directions, tipped
## back by `upright` radians.
static func _body_frame(right: Vector3, up: Vector3, upright: float) -> Basis:
	var x := right.normalized()
	var z := x.cross(up)
	if z.length() < 1e-5:
		return Basis.IDENTITY
	z = z.normalized()
	return Basis(x, upright) * Basis(x, z.cross(x), z)


## Rotation taking a rest direction and a rest axis square to it onto a direction and axis.
static func _align(dir: Vector3, axis: Vector3, rest_dir: Vector3, rest_axis: Vector3) -> Basis:
	return Basis(dir, axis, dir.cross(axis)) * Basis(rest_dir, rest_axis, rest_dir.cross(rest_axis)).inverse()


static func _square_to(v: Vector3, dir: Vector3) -> Vector3:
	return (v - dir * v.dot(dir)).normalized()


## Orients the two bones of an arm or leg whose joints are in `joints`. Both bones point along
## the limb and share the hinge axis of the elbow or knee, so the joint bends like a hinge and
## the twist of the upper bone comes from the plane the limb lies in. When the limb is nearly
## straight that plane is not defined and the twist carries over from the last frame.
func _orient_limb(basis_for: Dictionary[int, Basis], upper: StringName, lower: StringName, tip: StringName, parent_turn: Basis, is_leg: bool) -> void:
	var to_skeleton := _to_skeleton.basis
	var d1 := (to_skeleton * (joints[lower] - joints[upper])).normalized()
	var d2 := (to_skeleton * (joints[tip] - joints[lower])).normalized()
	var bend := d1.cross(d2)
	var hinge := parent_turn * _hinge_rest[upper]
	# (A thigh along the hips' own axis — a leg out to the side — leaves that axis undefined:
	# then as an arm.)
	if is_leg and (hinge - d1 * hinge.dot(d1)).length() > 0.3:
		_orient_leg(basis_for, upper, lower, d1, d2, bend, _square_to(hinge, d1))
		return
	if _hinge_last.has(upper):
		hinge = Quaternion(_dir_last[upper], d1) * _hinge_last[upper]
	hinge = _square_to(hinge, d1)
	var weight := smoothstep(0.1, 0.35, bend.length())
	if weight > 0.0:
		# Turn the carried-over axis about the bone toward the one the bend shows.
		var shown := bend.normalized()
		var angle := hinge.signed_angle_to(shown, d1)
		# A knee does not bend backward: a leg that seems to is straight, and tells nothing.
		if is_leg and absf(angle) > PI * 0.5:
			angle = 0.0
		hinge = _square_to(hinge.rotated(d1, angle * weight), d1)
	_hinge_last[upper] = hinge
	_dir_last[upper] = d1
	basis_for[_bone[upper]] = _align(d1, hinge, _aim_rest[upper], _hinge_rest[upper]) * _rest[_bone[upper]].basis
	basis_for[_bone[lower]] = _align(d2, _square_to(hinge, d2), _aim_rest[lower], _hinge_rest[lower]) * _rest[_bone[lower]].basis


## How far (rad) a thigh turns in or out from the way the hips face: the hip's own range and a
## little of the knee's.
const LEG_TWIST_MAX := deg_to_rad(60.0)


## A leg: the knee faces where the hips face (`hips_hinge`, the knee's axis as the hips hold
## it), turned in or out by as much as the recorded bend shows, within LEG_TWIST_MAX. A straight
## leg's bend shows nothing and it simply faces with the hips. (The twist used to carry over
## from the last frame in which the leg bent, as an arm's does: through a delivery and the walk
## back it gathered, and a pitcher stood in his set with a knee turned round to the side or
## behind him — the user, 2026-12-01, "his legs are twisted"; 125° and 167° in two forms.)
func _orient_leg(basis_for: Dictionary[int, Basis], upper: StringName, lower: StringName, d1: Vector3, d2: Vector3, bend: Vector3, hips_hinge: Vector3) -> void:
	var hinge := hips_hinge
	var weight := smoothstep(0.1, 0.35, bend.length())
	if weight > 0.0:
		var shown := hips_hinge.signed_angle_to(bend.normalized(), d1)
		# A knee does not bend backward: a leg that seems to is straight, and tells nothing.
		if absf(shown) <= PI * 0.5:
			hinge = _square_to(hips_hinge.rotated(d1, clampf(shown, -LEG_TWIST_MAX, LEG_TWIST_MAX) * weight), d1)
	_hinge_last[upper] = hinge
	_dir_last[upper] = d1
	basis_for[_bone[upper]] = _align(d1, hinge, _aim_rest[upper], _hinge_rest[upper]) * _rest[_bone[upper]].basis
	basis_for[_bone[lower]] = _align(d2, _square_to(hinge, d2), _aim_rest[lower], _hinge_rest[lower]) * _rest[_bone[lower]].basis


## Points a hand the way the recorded hand points. A hand on the bat is turned so that the
## handle lies across the palm, from the little finger toward the index finger.
func _orient_hand(basis_for: Dictionary[int, Basis], side: String, frame: Dictionary[StringName, Vector3], bat: Vector3) -> void:
	var lower := _bone[StringName(side + "LowerArm")]
	var hand := _bone[StringName(side + "Hand")]
	var forearm_turn := basis_for[lower] * _rest[lower].basis.inverse()
	var straight := forearm_turn * _hand_rest[side]
	var want := straight
	var tip := StringName(side + "HandTip")
	if frame.has(tip):
		var recorded := _to_skeleton.basis * (frame[tip] - frame[StringName(side + "Hand")])
		if recorded.length() > 1e-4:
			# A wrist bends about 70 degrees at most; recordings are noisy at speed.
			var turn := Quaternion(straight, recorded.normalized())
			var limit := deg_to_rad(65.0)
			if turn.get_angle() > limit:
				turn = Quaternion.IDENTITY.slerp(turn, limit / turn.get_angle())
			want = turn * straight
	var grip: Grip = left_grip if side == "Left" else right_grip
	if grip == Grip.BAT and bat.length() > 0.5:
		var along := (_to_skeleton.basis * bat).normalized()
		var across := want - along * want.dot(along)
		if across.length() > 0.05:
			var rest_across := _square_to(_hand_rest[side], _grip_rest[side])
			basis_for[hand] = _align(along, across.normalized(), _grip_rest[side], rest_across) * _rest[hand].basis
			return
	var turned := Basis(Quaternion(straight, want)) * forearm_turn
	var wrist := joints[StringName(side + "Hand")]
	# Where the palm faces, when the frame says (a point it faces: "LeftPalm", "RightPalm"; a
	# pitcher's set, PitchMotion.set_hands, has the glove's pocket toward the ball hand and that
	# hand's palm into it).
	var palm_at := StringName(side + "Palm")
	if frame.has(palm_at):
		var to_palm := _to_skeleton.basis * (frame[palm_at] - frame[StringName(side + "Hand")])
		to_palm -= want * to_palm.dot(want)
		if to_palm.length() > 1e-4:
			var palm_now := _square_to(turned * _palm_rest[side], want)
			turned = Basis(want, palm_now.signed_angle_to(to_palm.normalized(), want)) * turned
			_wrist_last[side] = wrist
			basis_for[hand] = turned * _rest[hand].basis
			return
	# The recording does not say how the forearm is rolled. A free hand moving fast leads with
	# its palm: the throwing hand is behind the ball as it comes forward, not beside it.
	if _wrist_last.has(side) and frame_time > 0.0:
		var moved := wrist - _wrist_last[side]
		var weight := smoothstep(1.5, 6.0, moved.length() / frame_time)
		var push := _to_skeleton.basis * moved
		push -= want * push.dot(want)
		if weight > 0.0 and push.length() > 1e-6:
			var palm := _square_to(turned * _palm_rest[side], want)
			var roll := clampf(palm.signed_angle_to(push.normalized(), want), -1.9, 1.9)
			turned = Basis(want, roll * weight) * turned
	_wrist_last[side] = wrist
	basis_for[hand] = turned * _rest[hand].basis


## A foot near the ground lies flat, pointing where the knee points; a lifted foot follows
## the shin, its toes hanging down as a relaxed foot's do (at right angles to the shin, as at
## rest, it stuck out stiff as a board under the pitcher's lifted knee).
func _orient_foot(basis_for: Dictionary[int, Basis], side: String, lift: float) -> void:
	var lower := _bone[StringName(side + "LowerLeg")]
	var foot := _bone[StringName(side + "Foot")]
	var shin_turn := basis_for[lower] * _rest[lower].basis.inverse()
	var follow := shin_turn * _rest[foot].basis
	var hang := smoothstep(0.08, 0.3, lift)
	if hang > 0.0:
		var shin_down := (_to_skeleton.basis * (joints[StringName(side + "Foot")] - joints[StringName(side + "LowerLeg")])).normalized()
		var toes_now := (shin_turn * _toe_rest[side]).normalized()
		var axis := toes_now.cross(shin_down)
		if axis.length() > 1e-3:
			follow = Basis(axis.normalized(), deg_to_rad(FOOT_HANG_DEG) * hang) * follow
	var toes := _to_puppet.basis * (shin_turn * _toe_rest[side])
	var level := Vector2(toes.x, toes.z)
	var steep := 1.0 - smoothstep(0.15, 0.7, level.length() / toes.length())
	if steep >= 1.0:
		basis_for[foot] = follow
		return
	var flat := _to_skeleton.basis * Basis(Vector3.UP, atan2(-level.x, -level.y)) * _to_puppet.basis * _rest[foot].basis
	# The more the heel is lifted, or the more the shin is laid over, the less the foot is flat.
	var weight := maxf(smoothstep(0.03, 0.12, lift), steep)
	basis_for[foot] = Basis(flat.get_rotation_quaternion().slerp(follow.get_rotation_quaternion(), weight))


## Turns the head toward look_target, keeping it fairly level however the trunk is tilted,
## within what a neck can do. The neck takes half of the turn.
func _face_target(basis_for: Dictionary[int, Basis], head_at: Vector3, chest: Basis) -> void:
	if not has_look_target or look_target.distance_to(head_at) < 0.05:
		return
	var z := (head_at - look_target).normalized()
	var x := Vector3.UP.lerp(chest.y, 0.35).cross(z)
	if x.length() < 1e-3:
		return
	x = x.normalized()
	var turn := (chest.inverse() * Basis(x, z.cross(x), z)).get_rotation_quaternion()
	var limit := deg_to_rad(75.0)
	if turn.get_angle() > limit:
		turn = Quaternion.IDENTITY.slerp(turn, limit / turn.get_angle())
	_turn(basis_for, &"Head", chest * Basis(turn))
	_turn(basis_for, &"Neck", chest * Basis(Quaternion.IDENTITY.slerp(turn, 0.5)))


## Global transform of every bone (skeleton space) for the given target orientations,
## walking parent-first. Bones without a target keep their rest pose relative to the parent.
## With trunk_only the bones below the shoulders and hips are left out: the first pass only
## needs to know where those joints and the head are.
func _walk(basis_for: Dictionary[int, Basis], curl: Dictionary[int, Basis], hips_at: Vector3, trunk_only: bool = false) -> Array[Transform3D]:
	var globals: Array[Transform3D] = []
	globals.resize(_rest.size())
	var hips := _bone[&"Hips"]
	for i: int in _rest.size():
		if trunk_only and _is_limb[i] == 1:
			continue
		var parent_global := Transform3D.IDENTITY if _parent[i] < 0 else globals[_parent[i]]
		var g := parent_global * _local_rest[i]
		if basis_for.has(i):
			g.basis = basis_for[i]
		elif curl.has(i):
			# A curl is the bone's orientation relative to its parent; carry it along with
			# however the parent has moved.
			g.basis = parent_global.basis * curl[i]
		if i == hips:
			g.origin = _to_skeleton * hips_at + g.basis * (_rest[i].basis.inverse() * _hips_offset)
		globals[i] = g
	return globals


## Turns the head (and half as much the neck) toward look_target, within what a neck can do.
func _aim_head(basis_for: Dictionary[int, Basis], head_at: Vector3) -> void:
	var to_target := chest_basis.inverse() * (look_target - head_at)
	if to_target.length() < 0.05:
		return
	var yaw := clampf(atan2(to_target.x, -to_target.z), deg_to_rad(-85.0), deg_to_rad(85.0))
	var pitch := clampf(atan2(to_target.y, Vector2(to_target.x, to_target.z).length()), deg_to_rad(-35.0), deg_to_rad(30.0))
	_turn(basis_for, &"Head", chest_basis * Basis(Vector3.UP, -yaw) * Basis(Vector3.RIGHT, pitch))
	_turn(basis_for, &"Neck", chest_basis * Basis(Vector3.UP, -yaw * 0.5) * Basis(Vector3.RIGHT, pitch * 0.5))


## Orientations of the finger bones relative to their parents that close the fingers for the
## current grips. Worked out again only when a grip changes.
func _finger_curls() -> Dictionary[int, Basis]:
	var grips := int(left_grip) * 16 + int(right_grip)
	if grips == _curls_for:
		return _curls
	_curls_for = grips
	var out: Dictionary[int, Basis] = {}
	for side: String in ["Left", "Right"]:
		var grip: Grip = left_grip if side == "Left" else right_grip
		var degrees: Array = CURL[grip]
		for finger: String in FINGERS:
			var tucked := grip == Grip.BALL and (finger == "Ring" or finger == "Little")
			var parts: Array[String] = ["Proximal", "Intermediate", "Distal"]
			for part: int in parts.size():
				_add_curl(out, StringName(side + finger + parts[part]), BALL_TUCK[part] if tucked else float(degrees[part]))
		for part: String in ["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"]:
			_add_curl(out, StringName(side + part), degrees[3])
	_curls = out
	return out


func _add_curl(out: Dictionary[int, Basis], bone: StringName, degrees: float) -> void:
	if not _bone.has(bone):
		return
	var index := _bone[bone]
	if _curl_axis.has(index):
		# Stored relative to the parent bone, ready to be carried along by it.
		out[index] = _rest[_parent[index]].basis.inverse() * Basis(_curl_axis[index], deg_to_rad(degrees)) * _rest[index].basis


## Finds, for each finger bone, the axis it bends about. The resting hand is slightly curled,
## which shows which way the palm faces.
func _measure_fingers() -> void:
	for side: String in ["Left", "Right"]:
		var hand := _origin(StringName(side + "Hand"))
		var palm := Vector3.ZERO
		for finger: String in FINGERS:
			var a := _origin(StringName(side + finger + "Proximal"))
			var b := _origin(StringName(side + finger + "Intermediate"))
			var c := _origin(StringName(side + finger + "Distal"))
			var first := (b - a).normalized()
			var bend := (c - b).normalized() - first
			palm += bend - first * bend.dot(first)
		if palm.length() < 0.02:
			var across := _origin(StringName(side + "IndexProximal")) - _origin(StringName(side + "LittleProximal"))
			palm = across.cross(_origin(StringName(side + "MiddleProximal")) - hand) * (1.0 if side == "Left" else -1.0)
		palm = palm.normalized()
		_palm_rest[side] = palm
		for finger: String in FINGERS:
			var chain: Array[StringName] = [StringName(side + finger + "Proximal"), StringName(side + finger + "Intermediate"), StringName(side + finger + "Distal")]
			for i: int in chain.size():
				var from := _origin(chain[mini(i, 1)])
				var to := _origin(chain[mini(i, 1) + 1])
				_curl_axis[_bone[chain[i]]] = (to - from).normalized().cross(palm).normalized()
		# The thumb closes across the palm, toward the base of the index finger.
		var thumb: Array[StringName] = [StringName(side + "ThumbMetacarpal"), StringName(side + "ThumbProximal"), StringName(side + "ThumbDistal")]
		var toward := _origin(StringName(side + "IndexProximal")) - _origin(thumb[1])
		for i: int in thumb.size():
			var from := _origin(thumb[mini(i, 1)])
			var to := _origin(thumb[mini(i, 1) + 1])
			var along := (to - from).normalized()
			_curl_axis[_bone[thumb[i]]] = along.cross((toward - along * toward.dot(along)).normalized() + palm * 0.6).normalized()


## Sets a bone's target orientation: its rest orientation carried along by a rotation of the
## body given in puppet space.
func _turn(basis_for: Dictionary[int, Basis], bone: StringName, body_rotation: Basis) -> void:
	var index := _bone[bone]
	basis_for[index] = _to_skeleton.basis * body_rotation * _to_puppet.basis * _rest[index].basis


func _measure() -> void:
	var count := _skeleton.get_bone_count()
	_rest.resize(count)
	_local_rest.resize(count)
	_parent.resize(count)
	for i: int in count:
		_bone[StringName(_skeleton.get_bone_name(i))] = i
		_rest[i] = _skeleton.get_bone_global_rest(i)
		_local_rest[i] = _skeleton.get_bone_rest(i)
		_parent[i] = _skeleton.get_bone_parent(i)
	for pair: Array in LIMBS:
		var from: StringName = pair[0]
		var to: StringName = pair[1]
		_aim_rest[from] = (_origin(to) - _origin(from)).normalized()
	# Everything below an upper arm or an upper leg.
	_is_limb.resize(count)
	for i: int in count:
		var above := _parent[i]
		_is_limb[i] = 0
		while above >= 0:
			var name := _skeleton.get_bone_name(above)
			if name.ends_with("UpperArm") or name.ends_with("UpperLeg"):
				_is_limb[i] = 1
				break
			above = _parent[above]

	# Lengths are measured on the skeleton and used in the puppet's space, where the model
	# has been scaled to the player's height.
	var size := _to_puppet.basis.get_scale().x
	upper_arm = _origin(&"LeftUpperArm").distance_to(_origin(&"LeftLowerArm")) * size
	lower_arm = _origin(&"LeftLowerArm").distance_to(_origin(&"LeftHand")) * size
	upper_leg = _origin(&"LeftUpperLeg").distance_to(_origin(&"LeftLowerLeg")) * size
	lower_leg = _origin(&"LeftLowerLeg").distance_to(_origin(&"LeftFoot")) * size
	shoulder_half = absf(_origin(&"LeftUpperArm").x - _origin(&"RightUpperArm").x) * 0.5 * size
	hip_half = absf(_origin(&"LeftUpperLeg").x - _origin(&"RightUpperLeg").x) * 0.5 * size
	var hip_mid := _origin(&"LeftUpperLeg").lerp(_origin(&"RightUpperLeg"), 0.5)
	var shoulder_mid := _origin(&"LeftUpperArm").lerp(_origin(&"RightUpperArm"), 0.5)
	spine = shoulder_mid.distance_to(hip_mid) * size + shoulder_drop
	_hips_offset = _origin(&"Hips") - hip_mid
	_ankle_height = (_to_puppet * _origin(&"LeftFoot")).y

	# The model rests with elbows and knees slightly bent, which shows the axis each bends about.
	for side: String in JointClip.SIDES:
		for limb: Array in [["UpperArm", "LowerArm", "Hand"], ["UpperLeg", "LowerLeg", "Foot"]]:
			var upper := StringName(side + str(limb[0]))
			var lower := StringName(side + str(limb[1]))
			var d1 := _aim_rest[upper]
			var d2 := _aim_rest[lower]
			var axis := d1.cross(d2)
			if axis.length() < 0.05:
				axis = Vector3.RIGHT if limb[0] == "UpperLeg" else d1.cross(Vector3.BACK)
			_hinge_rest[upper] = _square_to(axis, d1)
			_hinge_rest[lower] = _square_to(axis, d2)
		var wrist := _origin(StringName(side + "Hand"))
		_hand_rest[side] = (_origin(StringName(side + "MiddleProximal")) - wrist).normalized()
		_grip_rest[side] = (_origin(StringName(side + "IndexProximal")) - _origin(StringName(side + "LittleProximal"))).normalized()
		var toes := _origin(StringName(side + "Toes")) - _origin(StringName(side + "Foot"))
		_toe_rest[side] = Vector3(toes.x, 0.0, toes.z).normalized()


func _origin(bone: StringName) -> Vector3:
	return _rest[_bone[bone]].origin


static var _shared_grain: NoiseTexture2D


static func _grain() -> NoiseTexture2D:
	if _shared_grain == null:
		_shared_grain = StadiumBuilder.grain_texture(true)
	return _shared_grain


func _paint() -> void:
	_mirrored = transform.basis.determinant() < 0.0
	for entry: Array in _mirror_only:
		if is_instance_valid(entry[0]):
			(entry[0] as MeshInstance3D).set_surface_override_material(int(entry[1]), null)
	_mirror_only.clear()
	var plain := {
		"Socks": uniform.socks, "Cap": uniform.cap, "Helmet": uniform.cap,
		# The neck's trim: in the club colour on a jersey with piping or sleeve bands, plain otherwise.
		"Collar": uniform.trim if (uniform.piping or uniform.sleeve_bands > 0) else uniform.jersey.darkened(0.04),
		"Undershirt": uniform.undershirt,
		# The catcher's gear in the club's colour, bound in a darker one: nearly black, its
		# padding and edges could not be told apart at the plate.
		"Gear": uniform.cap.lightened(0.05), "Bars": Color(0.05, 0.05, 0.055),
		"HelmetPads": Color(0.045, 0.045, 0.05), "GearTrim": uniform.cap.darkened(0.55),
		"Shoes": Color(0.06, 0.06, 0.07), "Belt": Color(0.05, 0.05, 0.06),
		"Soles": Color(0.88, 0.88, 0.86), "Laces": Color(0.9, 0.9, 0.9), "Buckle": Color(0.42, 0.42, 0.44),
		"Piping": uniform.trim, "MaskPads": Color(0.2, 0.14, 0.09),
	}
	if uniform.official:
		# An umpire wears his shirt and trousers as they are made.
		long_sleeves = false
		high_socks = false
		guards.clear()
		# An umpire's shoes are black all over, his belt and bags black leather.
		plain["Soles"] = Color(0.05, 0.05, 0.055)
		plain["Laces"] = Color(0.06, 0.06, 0.065)
		plain["Gear"] = Color(0.05, 0.05, 0.06)
		plain["GearTrim"] = Color(0.04, 0.04, 0.05)
		plain["Bars"] = Color(0.03, 0.03, 0.035)
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for surface: int in part.mesh.get_surface_count():
			var original := part.mesh.surface_get_material(surface)
			_paint_one(part, surface, original, original.resource_name, plain)
		if part.name == &"PantsStripe":
			# (Not with the trousers pulled up to the knee: the strip runs to the ankle.)
			part.visible = uniform.pants_stripe and not high_socks
	_wear_sleeves()
	if _mirrored:
		_light_mirror_image()


## One surface of the model in its material for the uniform, the skin, the hair...
func _paint_one(part: MeshInstance3D, surface: int, original: Material, source: String, plain: Dictionary) -> void:
	if source == "Jersey" or source == "Pants":
		part.set_surface_override_material(surface, _garment_material(part, source == "Jersey"))
	elif source == "Hands":
		part.set_surface_override_material(surface, _glove_material() if gloves else _skin(original, build, _has_limbs(part), face_photo))
	elif source == "Skin":
		part.set_surface_override_material(surface, _skin(original, build, _has_limbs(part), face_photo))
	elif part.name == &"Eyes":
		part.set_surface_override_material(surface, _eyes(original))
	elif String(part.name).begins_with("Hair"):
		part.set_surface_override_material(surface, _hair_material(original))
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif String(part.name).begins_with("Eyebrows") or part.name == &"Eyelashes":
		part.set_surface_override_material(surface, _brow_material(original, part.name == &"Eyelashes"))
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif source == "SocksHigh":
		# The sock well up inside the trousers: only with the trousers to the knee.
		part.set_surface_override_material(surface, _plain_material("Socks", plain["Socks"]) if high_socks else _not_drawn())
	elif source == "Belt" and _has_wrap_uv(part):
		part.set_surface_override_material(surface, _belt_material(part, plain[source]))
	elif source == "Cap" and part.name == &"Cap" and plain.has(source):
		part.set_surface_override_material(surface, _cap_material(plain[source]))
	elif plain.has(source):
		part.set_surface_override_material(surface, _plain_material(source, plain[source]))


## On a mirror image, a surface drawn from both sides becomes two drawn from one side each:
## its outside as it is, and its inside after it. Each is then lit from the side it faces.
func _light_mirror_image() -> void:
	var copies: Dictionary[int, BaseMaterial3D] = {}
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or part.material_override != null:
			continue
		for surface: int in part.mesh.get_surface_count():
			var active := part.get_active_material(surface)
			if active is ShaderMaterial and (active as ShaderMaterial).shader in [GARMENT_SHADER, BELT_SHADER]:
				var cloth := active as ShaderMaterial
				var copy := cloth.get_meta(&"mirror_copy") as ShaderMaterial if cloth.has_meta(&"mirror_copy") else null
				if copy == null:
					copy = cloth.duplicate() as ShaderMaterial
					copy.shader = one_sided(cloth.shader, 1)
					var under := cloth.duplicate() as ShaderMaterial
					under.shader = one_sided(cloth.shader, 2)
					copy.next_pass = under
					cloth.set_meta(&"mirror_copy", copy)
				part.set_surface_override_material(surface, copy)
				continue
			var m := active as BaseMaterial3D
			if m == null or m.cull_mode != BaseMaterial3D.CULL_DISABLED:
				continue
			var key := m.get_instance_id()
			if not copies.has(key):
				# Kept on the material: made anew at every repaint, the two copies' shaders were
				# compiled again each time — 1.2 to 1.9 s for each left-handed batter (the user,
				# 2026-11-23: "it stutters").
				var outside := m.get_meta(&"mirror_copy") as BaseMaterial3D if m.has_meta(&"mirror_copy") else null
				if outside == null:
					outside = m.duplicate() as BaseMaterial3D
					outside.cull_mode = BaseMaterial3D.CULL_BACK
					var inside := m.duplicate() as BaseMaterial3D
					inside.cull_mode = BaseMaterial3D.CULL_FRONT
					outside.next_pass = inside
					m.set_meta(&"mirror_copy", outside)
					# (The last copies held besides, so that the two shaders they need stay
					# compiled when the garments they were made for are thrown away: a shader is
					# dropped with the last material using it, and compiling it again took the
					# second and more.)
					_mirror_keep.append(outside)
					if _mirror_keep.size() > 64:
						_mirror_keep.pop_front()
				copies[key] = outside
			if part.get_surface_override_material(surface) == null:
				_mirror_only.append([part, surface])
			part.set_surface_override_material(surface, copies[key])


static var _mirror_keep: Array[BaseMaterial3D] = []
static var _solid_copies: Dictionary[int, StandardMaterial3D] = {}
static var _skin_copies: Dictionary[String, ShaderMaterial] = {}
static var _pores: NoiseTexture2D


## Skin: the painted MakeHuman skin through match/skin.gdshader, with
## the maps make_player.py bakes for each build — creases shaded (ambient occlusion), where
## skin shines and where it is matte, where the beard grows — and the painted skin's own fine
## relief, pores, a second sharp highlight for oil and sweat, light scattering under the
## surface and a sheen at the edges. Without the maps (an older model) the shader still runs.
static func _skin(original: Material, for_build: StringName = &"standard", limbs: bool = false, face: Dictionary = {}) -> Material:
	var base := original as StandardMaterial3D
	if base == null:
		return original
	var face_id := str(face.get("id", ""))
	var key := "%d|%s|%s" % [base.get_instance_id(), face_id, limbs]
	if _skin_copies.has(key):
		return _skin_copies[key]
	var m := ShaderMaterial.new()
	m.shader = SKIN_SHADER
	m.set_shader_parameter(&"albedo_texture", base.albedo_texture)
	# A face of his own: the photographed face on the head, the body's skin from his group's base
	# (FaceLibrary; the painted MakeHuman skin read as a doll's: the user, 2026-12-02).
	var photo := FaceLibrary.texture(face) if face_id != "" else null
	if photo != null:
		var skin := FaceLibrary.base(str(face.get("group", "east_asian")))
		if skin != null:
			m.set_shader_parameter(&"albedo_texture", skin)
		m.set_shader_parameter(&"face_texture", photo)
		m.set_shader_parameter(&"has_face", true)
		m.set_shader_parameter(&"face_rect", FaceLibrary.rect())
	m.set_shader_parameter(&"pore_texture", _skin_pores())
	var detail := "%s_skin_detail.png" % model_for(for_build).get_basename()
	if ResourceLoader.exists(detail):
		m.set_shader_parameter(&"detail_texture", load(detail))
		m.set_shader_parameter(&"has_detail", true)
	if ResourceLoader.exists(SKIN_RELIEF):
		m.set_shader_parameter(&"relief_texture", load(SKIN_RELIEF))
		m.set_shader_parameter(&"has_relief", true)
	# The veins and tendons of the arms, drawn from the model's own arm coordinates.
	m.set_shader_parameter(&"vein_table", SkinVeins.table())
	var wander := PackedFloat32Array()
	wander.resize(8)
	for i: int in SkinVeins.ARM.size():
		wander[i] = float(SkinVeins.ARM[i]["wander"])
	m.set_shader_parameter(&"vein_wander", wander)
	m.set_shader_parameter(&"has_limbs", limbs)
	_skin_copies[key] = m
	return m


## Does this part of the model carry the arm coordinates the skin shader draws veins from
## (vertex colours and a second UV map; tools/blender/make_player.py)?
static func _has_limbs(part: MeshInstance3D) -> bool:
	var mesh := part.mesh as ArrayMesh
	if mesh == null or mesh.get_surface_count() == 0:
		return false
	var format := mesh.surface_get_format(0)
	return (format & Mesh.ARRAY_FORMAT_COLOR) != 0 and (format & Mesh.ARRAY_FORMAT_TEX_UV2) != 0


static func _skin_pores() -> NoiseTexture2D:
	if _pores == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.35
		noise.fractal_octaves = 2
		_pores = NoiseTexture2D.new()
		_pores.width = 256
		_pores.height = 256
		_pores.seamless = true
		_pores.as_normal_map = true
		_pores.bump_strength = 2.0
		_pores.noise = noise
	return _pores


## The team letter on the front of the cap and the helmet: a small label riding on the head
## bone, placed at the front of each in the model's rest pose.
func set_logo(letter: String, colour: Color) -> void:
	logo = letter
	_logo_colour = colour
	if _logos.is_empty() and letter != "":
		for gear: MeshInstance3D in [_cap, _helmet]:
			var box := gear.get_aabb()
			# On the front panel: a cap's 5 cm below its top, a helmet's a little above its middle.
			var y := box.end.y - 0.05 if gear == _cap else box.position.y + box.size.y * 0.58
			var front := _front_of(gear, y)
			var above := _front_of(gear, y + 0.015)
			var below := _front_of(gear, y - 0.015)
			# Laid on the panel's own slope, a hair off the surface.
			var slope := atan2(below.z - above.z, 0.03)
			var attach := BoneAttachment3D.new()
			attach.bone_name = "Head"
			_skeleton.add_child(attach)
			var label := Label3D.new()
			label.pixel_size = 0.0006
			label.font = UniformArt.cap_font(uniform)
			label.font_size = 64
			label.outline_size = 0
			label.double_sided = false
			label.shaded = true
			label.visibility_range_end = 40.0
			var rest := _skeleton.get_bone_global_rest(_bone[&"Head"])
			var basis := Basis(Vector3.RIGHT, -slope)
			label.transform = rest.affine_inverse() * Transform3D(basis, front + basis.z * 0.0015)
			label.set_meta(&"rest", label.transform)
			attach.add_child(label)
			_logos.append(label)
			# Raised embroidery (a cap's front logo stands 2-3 mm proud of the panel): the letter
			# again beneath it, in two darker layers down to the cloth, so its side shows when it
			# is seen at an angle (the user, 2026-12-02: "make the cap like a real player's").
			# (A helmet's is a flat decal.)
			for depth: float in ([0.0007, 0.0013] if gear == _cap else []):
				var under := Label3D.new()
				under.name = "Under%d" % roundi(depth * 10000.0)
				under.pixel_size = label.pixel_size
				under.font_size = label.font_size
				under.double_sided = false
				under.shaded = true
				under.visibility_range_end = 12.0
				under.position = Vector3(0.0, 0.0, -depth)
				label.add_child(under)
		_model.set_meta(&"logos", _logos.duplicate())
	for label: Label3D in _logos:
		# On a mirror image the letter is turned round in its place, so that it reads.
		var rest_at: Transform3D = label.get_meta(&"rest", label.transform)
		label.transform = Transform3D(rest_at.basis * Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), rest_at.origin) if _mirrored else rest_at
		label.text = letter
		label.modulate = colour
		for under: Node in label.get_children():
			if under is Label3D:
				var layer := under as Label3D
				layer.text = letter
				layer.font = UniformArt.cap_font(uniform)
				layer.pixel_size = 0.0006 / maxf(1.0, letter.length() * 0.62)
				layer.modulate = colour.darkened(0.45 if layer.position.z < -0.001 else 0.3)
				layer.outline_size = 10 if uniform.outline.a > 0.0 else 0
				layer.outline_modulate = uniform.outline.darkened(0.4)
		# A league's initials (an umpire's cap) are set smaller than a club's one letter.
		label.pixel_size = 0.0006 / maxf(1.0, letter.length() * 0.62)
		label.font = UniformArt.cap_font(uniform)
		# Embroidered with an edge in the club's second colour, when it has one.
		label.outline_size = 10 if uniform.outline.a > 0.0 else 0
		label.outline_modulate = uniform.outline
	_show_gear()


## The front of a piece of headgear at a height (model space, +Z ahead): the furthest forward
## its surface comes within 2 cm of the middle.
static func _front_of(part: MeshInstance3D, y: float) -> Vector3:
	var best := Vector3(0.0, y, -INF)
	for surface: int in part.mesh.get_surface_count():
		var verts: PackedVector3Array = part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			if absf(v.x) < 0.02 and absf(v.y - y) < 0.009 and v.z > best.z:
				best = Vector3(0.0, y, v.z)
	if best.z == -INF:
		var box := part.get_aabb()
		best.z = box.end.z
	return best


## Hair: the style's strand texture as a cut-out, tinted to the player's colour.
func _hair_material(original: Material) -> Material:
	var base := _solid(original, true) as StandardMaterial3D
	if base == null:
		return original
	var m := base.duplicate() as StandardMaterial3D
	m.albedo_color = hair_color * 2.2
	m.roughness = 0.55
	m.alpha_scissor_threshold = 0.4
	return m


## Which face keys, how far (queue 2-1, 2026-11-23: no two men with one face):
## for each group one key picked from the player's id and how far. The eyes, brows and lashes
## carry the same keys (tools/blender/make_player.py: face_keys_to_parts), so the face around
## the eyes may change too: their size, spacing, height and slant, the fold of the lid, the
## brows' angle and height; the jaw, lips, nose, forehead, cheeks, ears, the head's fullness
## and the neck. Returns the weights set, by key.
## (The lower face: the model's own face already has a wider jaw and chin, cheekbones and a
## squarer head — a man's, tools/blender/make_player.py — and these had only made it wider:
## the jaw's bones, its drop and the neck only grew, the chin as often wider as narrower, a
## square head as likely as any; together some came out broader at the jaw than at the
## temples, the neck as wide as the head (the user, 2026-12-02: "some players' lower faces
## look noticeably big"). Narrower as often as not now, and less of each. Each group: its keys
## (one picked), the most of it and, if given, the least.)
const FACE_GROUPS: Array[Array] = [
	[["face_head-oval", "face_head-oval", "face_head-round", "face_head-triangular", "face_head-square"], 0.4],
	# (Always a little narrower than the model's own man's jaw, by between the third number and
	# the second: at most as wide as it.)
	[["face_chin-width-decr"], 0.55, 0.1],
	[["face_chin-prominent-incr", "face_chin-prominent-decr"], 0.5],
	[["face_nose-scale-horiz-incr", "face_nose-scale-horiz-decr"], 0.6],
	[["face_nose-scale-vert-incr"], 0.5],
	[["face_nose-hump-incr"], 0.5],
	[["face_mouth-scale-horiz-incr", "face_mouth-scale-horiz-decr"], 0.5],
	[["face_eyes-scale-incr", "face_eyes-scale-decr"], 0.55],
	[["face_eyes-trans-in", "face_eyes-trans-out"], 0.5],
	[["face_eyes-trans-up", "face_eyes-trans-down"], 0.4],
	[["face_eyes-corner-up", "face_eyes-corner-down"], 0.6],
	[["face_eyes-fold-down"], 0.6],
	[["face_eyes-bag-incr"], 0.5],
	[["face_eyes-height-decr"], 0.5],
	[["face_eyebrows-angle-up", "face_eyebrows-angle-down"], 0.6],
	[["face_eyebrows-trans-up", "face_eyebrows-trans-down"], 0.5],
	[["face_chin-height-incr", "face_chin-height-decr"], 0.5],
	[["face_chin-jaw-drop-incr"], 0.2],
	[["face_chin-bones-incr"], 0.25],
	[["face_mouth-lowerlip-volume-incr", "face_mouth-lowerlip-volume-decr"], 0.6],
	[["face_mouth-upperlip-volume-incr", "face_mouth-upperlip-volume-decr"], 0.5],
	[["face_nose-point-width-incr", "face_nose-point-width-decr"], 0.6],
	[["face_nose-base-up", "face_nose-base-down"], 0.5],
	[["face_nose-flaring-incr"], 0.5],
	[["face_forehead-scale-vert-incr", "face_forehead-scale-vert-decr"], 0.5],
	[["face_cheeks-volume-incr", "face_cheeks-volume-decr"], 0.5],
	[["face_ears-scale-incr", "face_ears-scale-decr"], 0.5],
	[["face_ears-flap-incr"], 0.5],
	[["face_head-fat-incr", "face_head-fat-decr", "face_head-fat-decr"], 0.3],
	[["face_neck-scale-horiz-incr"], 0.2],
]
## A man's brows: one of the model's four (Eyebrows, Eyebrows2..4), from his id.
var brow := 1


## Where a bone of his is now, in the world (the head's and the neck's: a picture framed by his
## own head whatever his height and build).
func bone_world(bone_name: StringName) -> Vector3:
	if _skeleton == null or not _bone.has(bone_name):
		return global_position
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_bone[bone_name]).origin


func set_face(seed_text: String, age: int = 27, face_group: String = "east_asian", team: Team = null) -> Dictionary[String, float]:
	var out: Dictionary[String, float] = {}
	if _mesh == null or _mesh.mesh == null:
		return out
	# His own photographed face (FaceLibrary), one his club-mates do not share; the body's skin
	# brought to its complexion.
	var photo := FaceLibrary.pick(seed_text, face_group, team)
	_mesh.set_instance_shader_parameter(&"skin_gain", _gain_of(photo))
	if str(photo.get("id", "")) != str(face_photo.get("id", "")):
		face_photo = photo
		_repaint_skin()
	var faces := _face_meshes()
	for m: MeshInstance3D in faces:
		for i: int in m.get_blend_shape_count():
			m.set_blend_shape_value(i, 0.0)
	var rng := Rng.new(hash(seed_text + ":face"))
	for group: Array in FACE_GROUPS:
		var keys: Array = group[0]
		var key: String = keys[rng.next_int(keys.size())]
		var amount := lerpf(float(group[2]) if group.size() > 2 else 0.0, float(group[1]), rng.next_float())
		if _set_face_key(faces, key, amount):
			out[key] = amount
	var cheeks := 0.4 * rng.next_float()
	for key: String in ["face_l-cheek-bones-incr", "face_r-cheek-bones-incr"]:
		if _set_face_key(faces, key, cheeks):
			out[key] = cheeks
	# A foreign player's head as the man he is modelled on (the model is built East Asian:
	# tools/blender/make_player.py race_keys): a white man's deeper-set eyes and higher nose, a
	# Black man's broader nose and fuller lips, a Latin American's between.
	var race: Dictionary = {"white": {"face_race-caucasian": 1.0}, "black": {"face_race-african": 1.0},
		"latino": {"face_race-caucasian": 0.55, "face_race-african": 0.15}}.get(face_group, {})
	for key: String in race:
		if _set_face_key(faces, key, float(race[key])):
			out[key] = float(race[key])
	# Older men look it: from the late twenties on.
	var older := clampf((age - 26) / 14.0, 0.0, 0.8)
	if older > 0.0 and _set_face_key(faces, "face_head-age-incr", older):
		out["face_head-age-incr"] = older
	brow = 1 + absi(hash(seed_text + ":brow")) % 4
	_show_brows()
	# Complexion: from fair to sun-browned (men who play outdoors all summer), how much beard
	# shadow, how sweaty.
	var sun := rng.next_float()
	_mesh.set_instance_shader_parameter(&"tone", SKIN_FAIR.lerp(SKIN_TANNED, sun))
	_mesh.set_instance_shader_parameter(&"stubble", 0.15 + 0.6 * rng.next_float())
	_mesh.set_instance_shader_parameter(&"sweat", 0.2 + 0.35 * rng.next_float())
	# Veins show on lean arms and hardly at all on heavy ones; no two men's alike.
	var lean: float = {&"lean": 0.75, &"standard": 0.55, &"solid": 0.35, &"heavy": 0.15}.get(build, 0.5)
	out["veins"] = clampf(lean + 0.5 * (rng.next_float() - 0.5), 0.05, 1.0)
	_mesh.set_instance_shader_parameter(&"veins", out["veins"])
	_mesh.set_instance_shader_parameter(&"vein_seed", 100.0 * rng.next_float())
	_mesh.set_instance_shader_parameter(&"hair_tint", hair_color)
	# No grown beard and an ordinary crop unless chosen (set_looks: the figure may have been
	# someone else's a moment ago).
	_mesh.set_instance_shader_parameter(&"beard_style", 0.0)
	_mesh.set_instance_shader_parameter(&"crop", 1.0)
	_mesh.set_instance_shader_parameter(&"hair_reach", 0.0)
	# How he wears it (an umpire wears his shirt and trousers as they are).
	var worn := Rng.new(hash(seed_text + ":wear"))
	long_sleeves = not uniform.official and worn.next_float() < 0.35
	var socks_up := not uniform.official and worn.next_float() < 0.3
	guards.clear()
	if worn.next_float() < 0.55:
		guards.append(&"ElbowGuard")
	if worn.next_float() < 0.4:
		guards.append(&"LegGuard")
	_wear_sleeves()
	if socks_up != high_socks:
		high_socks = socks_up
		repaint()
	_show_gear()
	out["tone"] = sun
	return out


## The undershirt's sleeves: none below the jersey's, or down to the wrists in its colour
## (drawn on the arms by the skin's shader, from the arm coordinates in the model).
func _wear_sleeves() -> void:
	if _mesh == null:
		return
	_mesh.set_instance_shader_parameter(&"sleeve", 1.0 if long_sleeves else 0.0)
	_mesh.set_instance_shader_parameter(&"sleeve_tint", uniform.undershirt)


## The two ends of the complexions (multipliers on the painted skin, which is pale).
const SKIN_FAIR := Color(0.97, 0.92, 0.88)
const SKIN_TANNED := Color(0.83, 0.7, 0.6)
## A dark complexion, past the tanned (only chosen: PlayerLooks).
const SKIN_DARK := Color(0.6, 0.45, 0.36)


## Looks chosen rather than drawn from his id (the career's player, PlayerLooks), after
## set_face: `skin` 0 fair, 0.5 the middle of the tanned, 1 dark; `beard` 0 none (light
## stubble), 1 a moustache, 2 a full beard; `crop` how much cropped hair shows on the scalp
## (1, less for a shaved head).
func set_looks(skin: float, beard: int, crop: float) -> void:
	if _mesh == null:
		return
	var s := clampf(skin, 0.0, 1.0)
	var tone := SKIN_FAIR.lerp(SKIN_TANNED, s * 2.0) if s <= 0.5 else SKIN_TANNED.lerp(SKIN_DARK, (s - 0.5) * 2.0)
	_mesh.set_instance_shader_parameter(&"tone", tone)
	_mesh.set_instance_shader_parameter(&"stubble", 0.12 if beard == 0 else 0.55)
	_mesh.set_instance_shader_parameter(&"beard_style", float(beard))
	_mesh.set_instance_shader_parameter(&"beard_size", 0.7)
	_mesh.set_instance_shader_parameter(&"crop", crop)


## How a man who chose nothing keeps his beard and hair (PlayerLooks.drawn): the beard's style
## (as set_looks), how dark his stubble, how much of the crop shows and how far the hair comes
## down below the cap.
func set_grooming(beard: int, beard_size: float, stubble_amount: float, crop_amount: float, reach: float) -> void:
	if _mesh == null:
		return
	_mesh.set_instance_shader_parameter(&"beard_style", float(beard))
	_mesh.set_instance_shader_parameter(&"beard_size", beard_size)
	_mesh.set_instance_shader_parameter(&"stubble", stubble_amount)
	_mesh.set_instance_shader_parameter(&"crop", crop_amount)
	_mesh.set_instance_shader_parameter(&"hair_reach", reach)


## Brows and lashes: cut-outs in the player's hair colour; the brows a little fuller (the
## painted ones are thin and pale and left the face blank from a few metres away).
func _brow_material(original: Material, lashes: bool = false) -> Material:
	var base := _solid(original, true) as StandardMaterial3D
	if base == null:
		return original
	var m := base.duplicate() as StandardMaterial3D
	m.albedo_color = (hair_color * 3.0).clamp() if hair_color.v < 0.3 else hair_color
	m.alpha_scissor_threshold = 0.22
	# The brows' hairs dithered by their own alpha (the upscaler's temporal smoothing blends it):
	# cut out at one threshold, a full brow was a solid black bar.
	if not lashes:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
		m.alpha_hash_scale = 1.0
		m.albedo_color = Color(0.11, 0.085, 0.07) if hair_color.v < 0.3 else hair_color
	# The lashes: the denser hairs only, and a deep brown — drawn whole and black they read as
	# mascara from the stands.
	if lashes:
		m.alpha_scissor_threshold = 0.5
		m.albedo_color = Color(0.09, 0.07, 0.06)
	# Matte: with a sheen, single hairs of the lashes caught the sun as white specks beside
	# and under the eyes.
	m.roughness = 1.0
	m.metallic_specular = 0.0
	return m


## A player's hair: style 1 to 4 and colour.
func set_hair(style: int, colour: Color) -> void:
	if style == hair and colour == hair_color:
		return
	hair = style
	hair_color = colour
	if _mesh != null:
		_mesh.set_instance_shader_parameter(&"hair_tint", hair_color)
	repaint()


## Eyes: a wet, glossy surface, so the sky shows as a highlight on the cornea; not so strong
## a reflection that it covers the iris (at full strength the whole eye mirrored the blue sky
## and dark brown eyes looked blue).
static func _eyes(original: Material) -> Material:
	var base := _solid(original, false) as StandardMaterial3D
	if base == null:
		return original
	# (One material for every man's eyes: match/eye.gdshader draws the iris smaller and dark
	# brown, the white in the lid's shade, the cornea wet. The painted iris filled the opening,
	# red-brown, and the eye read as a doll's: the user, 2026-12-02.)
	if _eye_material == null:
		_eye_material = ShaderMaterial.new()
		_eye_material.shader = load("res://match/eye.gdshader")
		_eye_material.set_shader_parameter(&"albedo_texture", base.albedo_texture)
		_eye_material.set_shader_parameter(&"iris_colour", Color(0.16, 0.1, 0.065))
		_eye_material.set_shader_parameter(&"iris_shrink", 1.22)
	return _eye_material


static var _eye_material: ShaderMaterial


## The model's own materials arrive marked see-through, which draws skin with speckled edges
## and dark patches where brows and lashes lie over it. Skin and eyes are made solid; brows
## and lashes become cut-outs.
static func _solid(original: Material, cutout: bool) -> Material:
	var base := original as StandardMaterial3D
	if base == null:
		return original
	var key := base.get_instance_id() * 2 + int(cutout)
	if not _solid_copies.has(key):
		var copy := base.duplicate() as StandardMaterial3D
		copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR if cutout else BaseMaterial3D.TRANSPARENCY_DISABLED
		copy.alpha_scissor_threshold = 0.35
		copy.cull_mode = BaseMaterial3D.CULL_DISABLED if cutout else BaseMaterial3D.CULL_BACK
		_solid_copies[key] = copy
	return _solid_copies[key]


## The cap's cloth: its panels' seams and stitching, eyelets, the bill's rows and dark underside
## (match/cap.gdshader), one material per colour. A model without the cap's UV map (before
## 2026-12-02) keeps the plain cloth.
func _cap_material(colour: Color) -> Material:
	var mesh := _cap.mesh if _cap != null else null
	if mesh == null or mesh.get_surface_count() == 0 or (mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV) == 0:
		return _plain_material("Cap", colour)
	var key := colour.to_html()
	if not _cap_materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://match/cap.gdshader")
		m.set_shader_parameter(&"colour", colour)
		_cap_materials[key] = m
	return _cap_materials[key]


static var _cap_materials: Dictionary[String, ShaderMaterial] = {}


func _plain_material(source: String, colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = {"Helmet": 0.32, "Shoes": 0.5, "Belt": 0.62, "Gear": 0.5, "Bars": 0.45,
		"HelmetPads": 0.85, "GearTrim": 0.75, "Soles": 0.7, "Laces": 0.9, "Buckle": 0.35}.get(source, 0.85)
	if source != "Shoes" and source != "Socks":
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if source == "Bars":
		# Powder-coated steel: dark, a dull metallic sheen.
		material.metallic = 0.6
	if source == "Buckle":
		material.metallic = 0.9
	if source == "Helmet":
		# A painted shell under a clear coat: the coat carries the sharp reflection (the
		# stadium, from the park's reflection probe), the paint under it is satin.
		material.clearcoat_enabled = true
		material.clearcoat = 0.55
		material.clearcoat_roughness = 0.08
		# Moulded plastic under the coat: fine scuffs from a season's use.
		material.uv1_triplanar = true
		SurfaceLibrary.dress(material, "plastic", 0.3, 0.35, false, false)
	else:
		material.normal_enabled = true
		material.normal_texture = _grain()
		material.normal_scale = 0.5
		material.uv1_triplanar = true
		material.uv1_scale = Vector3.ONE * 13.0
		if source == "Socks" or source == "Cap" or source == "Collar" or source == "GearTrim" or source == "Piping":
			_make_fabric(material)
		elif source == "Shoes" or source == "Belt" or source == "Gear" or source == "MaskPads":
			# Real leather (a CC0 scan): its grain and the way its sheen breaks up.
			SurfaceLibrary.dress(material, "leather", 0.16 if source != "Gear" else 0.24, 0.9, false, false)
		elif source == "Bars":
			SurfaceLibrary.dress(material, "metal", 0.2, 0.5, false, false)
	return material


## A surface not drawn at all (in the model for a way of wearing the uniform he does not).
static func _not_drawn() -> ShaderMaterial:
	if _hidden == null:
		_hidden = ShaderMaterial.new()
		_hidden.shader = Shader.new()
		_hidden.shader.code = "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() {\n\tdiscard;\n}\n"
	return _hidden


static var _hidden: ShaderMaterial


func _glove_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.07, 0.07, 0.08)
	material.roughness = 0.55
	material.normal_enabled = true
	material.normal_texture = _grain()
	material.normal_scale = 0.6
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 30.0
	return material


## Cloth material whose colour comes from a texture painted for this player: the texture is
## drawn once in an off-screen viewport sized to the garment so lettering is not stretched, and
## its relief in another at half the size (garment.gdshader).
func _garment_material(part: MeshInstance3D, is_jersey: bool) -> ShaderMaterial:
	var bounds := part.mesh.get_aabb().size
	var half_size := Vector2(bounds.x, bounds.y)
	var pixels_per_metre := JERSEY_PPM if is_jersey else 560.0
	var old := part.get_node_or_null("Art") as SubViewport
	var old_relief := part.get_node_or_null("Relief") as SubViewport
	# The same uniform on him again with only the name and number changed (the next batter, in
	# the same half): the garment's painting is drawn again where it is, not built anew. A new
	# viewport and material for every man at the plate stalled the game about 70 ms each time
	# (the user, 2026-11-23: "it stutters a little").
	# Nor in another club's uniform (the sides changing over): what the painting is laid out by is
	# kept to — the mirror, the trousers to the knee, the pinstripes in the cloth — and the colours
	# and lettering drawn again. (Keyed by the uniform itself, a copy at every half, every man's
	# viewport was made anew as the sides changed over: 75-145 ms, 2026-11-29.)
	var stripes_key := "%s|%s" % [uniform.pants_pinstripes, uniform.pinstripe.to_html()] if not is_jersey else ""
	var look := "%s|%s|%s|%s" % [_mirrored, high_socks, gloves, stripes_key]
	if old != null and old_relief != null and str(old.get_meta(&"look", "")) == look and old.has_meta(&"material"):
		for viewport: SubViewport in [old, old_relief]:
			for art: Node in viewport.find_children("*", "", true, false):
				if art is UniformArt:
					(art as UniformArt).style = uniform
					if is_jersey:
						_place_lettering(art as UniformArt, part.mesh.get_aabb())
					(art as UniformArt).queue_redraw()
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		return old.get_meta(&"material") as ShaderMaterial
	for gone: SubViewport in [old, old_relief]:
		if gone != null:
			gone.free()
	# Trousers worn to the knee: nothing of them is drawn below it (the long socks show).
	var cut := 1.0
	if not is_jersey and high_socks:
		var box := part.mesh.get_aabb()
		var knee := _skeleton.get_bone_global_rest(_bone[&"LeftLowerLeg"]).origin.y
		cut = clampf((box.end.y - (knee - 0.075)) / box.size.y, 0.3, 1.0)
	var wrap := _has_wrap_uv(part)
	var viewport := _art_viewport(part, "Art", is_jersey, half_size, pixels_per_metre, false, cut, wrap)
	var relief := _art_viewport(part, "Relief", is_jersey, half_size, pixels_per_metre * 0.5, true, 1.0, wrap)

	var material := ShaderMaterial.new()
	material.shader = GARMENT_SHADER
	material.set_shader_parameter(&"art", viewport.get_texture())
	material.set_shader_parameter(&"relief", relief.get_texture())
	material.set_shader_parameter(&"relief_size", Vector2(relief.size))
	material.set_shader_parameter(&"relief_metres_per_texel", 1.0 / (pixels_per_metre * 0.5))
	material.set_shader_parameter(&"relief_range", UniformArt.RELIEF_RANGE)
	material.set_shader_parameter(&"cut", cut < 1.0)
	material.set_shader_parameter(&"knit", load(KNIT_NORMAL))
	material.set_shader_parameter(&"knit_arm", load(KNIT_ARM))
	material.set_shader_parameter(&"twill", load(TWILL_NORMAL))
	# The garment's second UV map is metres of cloth round each leg, the trunk and each sleeve
	# (make_player.py, wrap_uvs): the knit follows it, evenly round the limb and fixed to the cloth.
	# The trousers' pinstripes too; the jersey's stay in its painted texture, under the lettering.
	if wrap and not is_jersey and uniform.pants_pinstripes:
		material.set_shader_parameter(&"has_stripes", true)
		material.set_shader_parameter(&"stripes", _weave(uniform.pinstripe))
		material.set_shader_parameter(&"stripe_tile", WEAVE_TILE)
	# The folds the cloth settled into, baked for this build (tools/blender/make_player.py).
	var stem := "%s_%s" % [model_for(build).get_basename(), "jersey" if is_jersey else "pants"]
	if ResourceLoader.exists(stem + "_folds.png"):
		material.set_shader_parameter(&"has_folds", true)
		material.set_shader_parameter(&"folds", load(stem + "_folds.png") as Texture2D)
		# (At twice this the creases caught the light like wet cloth, most of all on a dark
		# jersey and at the fork of the trousers.)
		material.set_shader_parameter(&"folds_depth", 1.0 if is_jersey else 0.9)
	# The creases are darker inside (baked with the folds): the light does not reach into them.
	if ResourceLoader.exists(stem + "_shade.png"):
		material.set_shader_parameter(&"has_shade", true)
		material.set_shader_parameter(&"shade", load(stem + "_shade.png") as Texture2D)
	# And those of the cloth with the hips and knees bent, laid over them as each leg bends.
	if ResourceLoader.exists(stem + "_bent_folds.png") and ResourceLoader.exists(stem + "_bent_shade.png"):
		material.set_shader_parameter(&"has_bent", true)
		material.set_shader_parameter(&"folds_bent", load(stem + "_bent_folds.png") as Texture2D)
		material.set_shader_parameter(&"shade_bent", load(stem + "_bent_shade.png") as Texture2D)
	viewport.set_meta(&"look", look)
	viewport.set_meta(&"material", material)
	return material


## Pixels a metre the jersey is painted at (its lettering sharp up close).
const JERSEY_PPM := 1100.0
const GARMENT_SHADER := preload("res://match/garment.gdshader")
const BELT_SHADER := preload("res://match/belt.gdshader")
const KNIT_NORMAL := "res://assets/materials/knit_normal.jpg"
const KNIT_ARM := "res://assets/materials/knit_arm.jpg"
const TWILL_NORMAL := "res://assets/materials/twill_normal.jpg"
static var _garment_variants: Dictionary[int, Shader] = {}


## A cloth shader drawing one side only (for a mirror image): 1 the outside, 2 the inside.
static func one_sided(shader: Shader, side: int) -> Shader:
	var key := shader.get_instance_id() * 4 + side
	if not _garment_variants.has(key):
		var copy := Shader.new()
		copy.code = shader.code.replace("cull_disabled", "cull_back" if side == 1 else "cull_front")
		_garment_variants[key] = copy
	return _garment_variants[key]


## The belt: leather, the trousers' loops over it (belt.gdshader), one material a look.
func _belt_material(part: MeshInstance3D, colour: Color) -> ShaderMaterial:
	var key := "%s|%s|%.3f" % [colour.to_html(), uniform.pants.to_html(), part.mesh.get_aabb().size.x]
	if not _belts.has(key):
		var m := ShaderMaterial.new()
		m.shader = BELT_SHADER
		m.set_shader_parameter(&"leather", colour)
		m.set_shader_parameter(&"cloth", uniform.pants)
		m.set_shader_parameter(&"across_m", part.mesh.get_aabb().size.x)
		m.set_shader_parameter(&"grain", SurfaceLibrary.texture("leather", "normal"))
		m.set_shader_parameter(&"knit", load(KNIT_NORMAL))
		_belts[key] = m
	return _belts[key]


static var _belts: Dictionary[String, ShaderMaterial] = {}


## One painting of a garment in an off-screen viewport: the front and back side by side. On a
## mirror image each of the two is painted the other way round (seen through a window of its
## own), so that the lettering reads the right way on him. `cut`: the share of its height drawn
## (trousers to the knee).
func _art_viewport(part: MeshInstance3D, node_name: String, is_jersey: bool, half_size: Vector2, pixels_per_metre: float, relief: bool, cut: float, wrap: bool) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.name = node_name
	viewport.size = Vector2i(roundi(half_size.x * pixels_per_metre) * 2, roundi(half_size.y * pixels_per_metre))
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.disable_3d = true
	if cut < 1.0:
		viewport.transparent_bg = true
	var lines := garment_lines(part, is_jersey)
	for half: int in (2 if _mirrored else 1):
		var art := UniformArt.new()
		art.garment = UniformArt.Garment.JERSEY if is_jersey else UniformArt.Garment.PANTS
		art.style = uniform
		art.relief = relief
		art.half_size = half_size
		art.mirrored = _mirrored
		art.seams = lines["seams"]
		art.seam_sides = lines["seam_sides"]
		art.hems = lines["hems"]
		art.hem_sides = lines["hem_sides"]
		art.stripes_on_wrap = wrap and not is_jersey
		if is_jersey:
			_place_lettering(art, part.mesh.get_aabb())
		art.size = Vector2(viewport.size)
		var seen: Control = art
		if _mirrored:
			var window := Control.new()
			window.clip_contents = true
			window.position = Vector2(viewport.size.x * 0.5 * half, 0.0)
			window.size = Vector2(viewport.size.x * 0.5, viewport.size.y)
			art.scale = Vector2(-1.0, 1.0)
			art.position = Vector2(viewport.size.x * 0.5 * (1 + half), 0.0)
			window.add_child(art)
			seen = window
		viewport.add_child(seen)
		if cut < 1.0:
			seen.clip_contents = true
			seen.size.y = viewport.size.y * cut
	part.add_child(viewport)
	return viewport


static var _lines: Dictionary[int, Dictionary] = {}


## Where a garment is sewn, read from its model once (UV, 0..1; for UniformArt): the seams where
## the sleeves are set in (where the cloth stops following the trunk and follows the arm: half
## its weight on the arm's bones) with the side toward the body, and the hems — the open edges
## at the sleeves' ends, or at the ankles — with the side toward the cloth.
func garment_lines(part: MeshInstance3D, is_jersey: bool) -> Dictionary:
	var mesh := part.mesh as ArrayMesh
	var key := mesh.get_instance_id() if mesh != null else 0
	if _lines.has(key):
		return _lines[key]
	var out := {"seams": PackedVector2Array(), "seam_sides": PackedVector2Array(), "hems": PackedVector2Array(), "hem_sides": PackedVector2Array()}
	_lines[key] = out
	if mesh == null or part.skin == null:
		return out
	var surface := -1
	for i: int in mesh.get_surface_count():
		var name := mesh.surface_get_material(i).resource_name if mesh.surface_get_material(i) != null else ""
		if name == "Jersey" or name == "Pants":
			surface = i
	if surface < 0:
		return out
	var arrays := mesh.surface_get_arrays(surface)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if verts.is_empty() or uvs.size() != verts.size() or index.is_empty():
		return out
	# Metres a unit of UV, across and down (the front and back each half the width).
	var box := mesh.get_aabb()
	var metric := Vector2(box.size.x * 2.0, box.size.y)
	var per := weights.size() / verts.size()
	var arm := PackedFloat32Array()
	arm.resize(verts.size())
	var arm_binds := {}
	for b: int in part.skin.get_bind_count():
		var bone_name := String(part.skin.get_bind_name(b))
		if bone_name == "" and part.skin.get_bind_bone(b) >= 0:
			bone_name = _skeleton.get_bone_name(part.skin.get_bind_bone(b))
		if bone_name.contains("UpperArm") or bone_name.contains("LowerArm") or bone_name.contains("Hand"):
			arm_binds[b] = true
	for v: int in verts.size():
		var w := 0.0
		for k: int in per:
			if arm_binds.has(bones[v * per + k]):
				w += weights[v * per + k]
		arm[v] = w
	# Points at the same place are one point (the map is cut between the front and the back).
	var weld := PackedInt32Array()
	weld.resize(verts.size())
	var first := {}
	for v: int in verts.size():
		var at := Vector3i((verts[v] * 2000.0).round())
		if not first.has(at):
			first[at] = v
		weld[v] = first[at]
	var edges := {}
	for t: int in index.size() / 3:
		for e: int in 3:
			var a := weld[index[t * 3 + e]]
			var b := weld[index[t * 3 + (e + 1) % 3]]
			var edge := Vector2i(mini(a, b), maxi(a, b))
			edges[edge] = int(edges.get(edge, 0)) + 1
	var low := box.position.y + 0.2
	for t: int in index.size() / 3:
		var ids := [index[t * 3], index[t * 3 + 1], index[t * 3 + 2]]
		# The seam: the line through the triangle where half the weight is on the arm.
		if is_jersey:
			var cross := PackedVector2Array()
			for e: int in 3:
				var i0: int = ids[e]
				var i1: int = ids[(e + 1) % 3]
				var d0 := arm[i0] - 0.5
				var d1 := arm[i1] - 0.5
				if (d0 < 0.0) != (d1 < 0.0):
					cross.append(uvs[i0].lerp(uvs[i1], d0 / (d0 - d1)))
			if cross.size() == 2:
				var lightest: int = ids[0]
				for i: int in ids:
					if arm[i] < arm[lightest]:
						lightest = i
				out["seams"].append(cross[0])
				out["seams"].append(cross[1])
				out["seam_sides"].append(_across(cross[0], cross[1], uvs[lightest], metric))
		# The hems: open edges at the sleeves' ends (the jersey) or at the ankles (the trousers).
		for e: int in 3:
			var i0: int = ids[e]
			var i1: int = ids[(e + 1) % 3]
			var edge := Vector2i(mini(weld[i0], weld[i1]), maxi(weld[i0], weld[i1]))
			if int(edges[edge]) != 1:
				continue
			var hem := (arm[i0] > 0.6 and arm[i1] > 0.6) if is_jersey else (verts[i0].y < low and verts[i1].y < low)
			if hem:
				out["hems"].append(uvs[i0])
				out["hems"].append(uvs[i1])
				out["hem_sides"].append(_across(uvs[i0], uvs[i1], uvs[ids[(e + 2) % 3]], metric))
	return out


## The direction (UV) square to the line a-b, toward `toward`, square in metres on the cloth.
static func _across(a: Vector2, b: Vector2, toward: Vector2, metric: Vector2) -> Vector2:
	var along := ((b - a) * metric).normalized()
	var side := Vector2(-along.y, along.x)
	if side.dot((toward - a) * metric) < 0.0:
		side = -side
	return side / metric


## One tile of the cloth's second UV map (m): a pinstripe's spacing (two knit tiles across).
const WEAVE_TILE := 0.025
static var _weaves: Dictionary[Color, ImageTexture] = {}


static func _has_wrap_uv(part: MeshInstance3D) -> bool:
	var mesh := part.mesh as ArrayMesh
	return mesh != null and mesh.get_surface_count() > 0 and (mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2) != 0


## One tile of pinstripe for the cloth's second UV map: clear, with a thin line of the stripe
## colour down one edge (clear everywhere when the colour is).
static func _weave(colour: Color) -> ImageTexture:
	if _weaves.has(colour):
		return _weaves[colour]
	const N := 64
	var image := Image.create(N, N, true, Image.FORMAT_RGBA8)
	image.fill(Color(colour.r, colour.g, colour.b, 0.0))
	if colour.a > 0.0:
		# 2.2 mm wide in a 25 mm tile, with soft edges.
		for x: int in N:
			var d := absf(float(x) + 0.5 - N * 0.5) / N * WEAVE_TILE
			var a := clampf(1.0 - (d - 0.0011) / 0.0006, 0.0, 1.0)
			if a > 0.0:
				for y: int in N:
					image.set_pixel(x, y, Color(colour.r, colour.g, colour.b, a))
	image.generate_mipmaps()
	_weaves[colour] = ImageTexture.create_from_image(image)
	return _weaves[colour]


## Woven polyester rather than painted plastic: a fine knit in the surface (a detail normal
## laid on in the model's own space, so it needs no unwrapping), the soft bright edge cloth
## has against the light (rim), and little shine.
static func _make_fabric(material: StandardMaterial3D) -> void:
	# Polyester knit: a soft sheen at grazing angles, otherwise matte (more sheen than this
	# and a dark jersey looked like satin).
	material.roughness = 0.86
	material.metallic_specular = 0.3
	material.rim_enabled = true
	material.rim = 0.16
	material.rim_tint = 0.7
	material.detail_enabled = true
	material.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	material.detail_normal = _knit()
	material.uv2_triplanar = true
	material.uv2_scale = Vector3.ONE * 70.0
	material.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	material.detail_albedo = _white()


static var _knit_texture: ImageTexture
static var _white_texture: ImageTexture


## A knit: rows of small interlocking loops, as a normal map (one tile).
static func _knit() -> ImageTexture:
	if _knit_texture == null:
		_knit_texture = _knit_tile(4, 8, 64)
	return _knit_texture


## The knit for a garment's second UV map, whose tile is wider (WEAVE_TILE): more loops a
## tile, so they come out the same size.
static func _knit_wrap() -> ImageTexture:
	if _knit_wrap_texture == null:
		_knit_wrap_texture = _knit_tile(7, 14, 112)
	return _knit_wrap_texture


static var _knit_wrap_texture: ImageTexture


static func _knit_tile(columns: int, rows: int, size_px: int) -> ImageTexture:
	var N := size_px
	var height := PackedFloat32Array()
	height.resize(N * N)
	for y: int in N:
		for x: int in N:
			# Columns of loops, each loop a rounded bump, offset row by row.
			var u := fmod(float(x) / N * columns + (0.5 if (y * rows / N) % 2 == 1 else 0.0), 1.0)
			var v := fmod(float(y) / N * rows, 1.0)
			height[y * N + x] = sin(u * PI) * sin(v * PI)
	var image := Image.create(N, N, true, Image.FORMAT_RGB8)
	for y: int in N:
		for x: int in N:
			var dx := height[y * N + (x + 1) % N] - height[y * N + (x + N - 1) % N]
			var dy := height[((y + 1) % N) * N + x] - height[((y + N - 1) % N) * N + x]
			var n := Vector3(-dx * 1.2, -dy * 1.2, 1.0).normalized()
			image.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	image.generate_mipmaps(true)
	return ImageTexture.create_from_image(image)


static func _white() -> ImageTexture:
	if _white_texture == null:
		var image := Image.create(4, 4, false, Image.FORMAT_RGB8)
		image.fill(Color.WHITE)
		_white_texture = ImageTexture.create_from_image(image)
	return _white_texture


## How far along the upper arm the sleeve ends (tools/blender/make_player.py, SLEEVE_HEM), and
## how far below the base of the neck the V of the jersey's neck comes to its point (V_DEPTH).
const SLEEVE_HEM := 0.66
const V_DEPTH := 0.105


## Tells the jersey's painter where things are on this model, in metres on the front of the
## jersey from its top-left corner: the point of the V, the line of the chest, and each sleeve
## (the wearer's left first), so the lettering, the sleeve trim and the patches land on them.
func _place_lettering(art: UniformArt, box: AABB) -> void:
	var top := box.end.y
	var tall := mesh_top(_mesh.mesh)
	art.chest = top - tall * 0.72
	var neck := _skeleton.get_bone_global_rest(_bone[&"Neck"]).origin
	art.neck_point = top - (neck.y - V_DEPTH)
	art.sleeves.clear()
	for side: String in ["Left", "Right"]:
		var shoulder := _skeleton.get_bone_global_rest(_bone[StringName(side + "UpperArm")]).origin
		var elbow := _skeleton.get_bone_global_rest(_bone[StringName(side + "LowerArm")]).origin
		var along := Vector2(elbow.x - shoulder.x, -(elbow.y - shoulder.y))
		art.sleeves.append({
			"shoulder": Vector2(shoulder.x - box.position.x, top - shoulder.y),
			"along": along.normalized(), "hem": along.length() * SLEEVE_HEM,
		})
