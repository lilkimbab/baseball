class_name PlayerStage
extends SubViewportContainer
## A player standing in the menus (docs/04 section 5; the reference's player screens): the game's
## own figure — his height and build, his face, his club's uniform and number — lit as in a
## studio, turning slowly, on a clear background so the ballpark shows behind him.

## How the camera frames him: the whole figure, head and chest, or a headshot (head and the
## top of the shoulders, as the reference games' lists show a player), or a poster's (head to
## belt, from a little below, for the home's match-day poster: ArtLook).
enum Framing { FULL, BUST, HEAD, POSTER }
## A headshot's reach above the head bone (to the top of a cap) and below the neck bone (m).
const HEAD_TOP := 0.25
const NECK_BELOW := 0.04

var framing: Framing = Framing.FULL
var turning := true
## How far he is turned when he does not turn (radians; negative toward the viewer's left).
var rest_angle := -0.12
## Swinging instead of standing (the title's cover player): the batter's own recorded swing
## (MotionLibrary), round and round — set, the swing slowed for show, the finish held — or the
## game's key poses without the motion pack.
var swinging := false
## Pitching instead of standing (the creation screen's pitcher): his own recorded delivery,
## round and round. Swinging or pitching, a left-hander is shown as one (the figure mirrored,
## as in a game: the recordings are all kept right-handed).
var pitching := false
## Held still in one moment of his own recorded motion instead of standing (the home's poster;
## ui2.md, 2026-12-06: every club's man stood alike): &"bat" a batter's stance as the load
## begins, his hands and the bat by his face, &"glove" a pitcher's set, the glove gathered at his
## chest. Seen close, head to belt, from where he looks: the mound for the batter, the plate for
## the pitcher.
var pose: StringName = &""
## The moment held (s after the swing's launch, or after the set begins) and the turn toward the
## viewer (radians), when the capture tools try others (NAN for the chosen ones).
static var pose_at := NAN
static var pose_turn := NAN
const BAT_AT := -0.28
const BAT_TURN := PI + 0.35
## (0.35 s and 4.16 caught the ball hand still on its way, its fingers spread in front of the
## glove, and the face turned away: the home, 2026-12-07. At 0.55 both hands are in the glove.)
const GLOVE_AT := 0.55
const GLOVE_TURN := 4.5
var _held: Dictionary = {}
var _held_clip: JointClip
## Looks in place of his own (the creation screen, before the career begins: PlayerLooks).
var looks: Dictionary = {}
var _pitch: JointClip
var _swing: JointClip
## Which way the swinging batter is turned toward the viewer (radians; the capture tool tries
## others).
static var swing_turn := PI
var _viewport: SubViewport
var _puppet: SkinnedPuppet
var _camera: Camera3D
var _angle := -0.12
var _clock := 0.0
var _pending: Array = []
var _lights: Array[DirectionalLight3D] = []
var _keyed := false
var _env: Environment


## Lit as a sports poster's key art (the home's match-day poster; the user, 2026-12-02): the key
## high in front so the cap's bill shades the eyes, strong rims from behind on both sides
## outlining the face and shoulders, less light all round, and a faint light at the camera for
## the eyes' catchlights.
func _key_art() -> void:
	if _lights.size() < 3:
		return
	_lights[0].rotation_degrees = Vector3(-50.0, -20.0, 0.0)
	_lights[0].light_energy = 2.1
	# (The bill's shade where it falls, over the eyes: with the engine's usual offsets for a
	# stadium, it slid down to a hard band across the nose.)
	_lights[0].shadow_bias = 0.01
	_lights[0].shadow_normal_bias = 0.3
	_lights[0].shadow_blur = 1.6
	# (Rims that outline, not a white edge cut round the jaw and neck.)
	_lights[1].rotation_degrees = Vector3(-14.0, 146.0, 0.0)
	_lights[1].light_color = Color(0.72, 0.84, 1.0)
	_lights[1].light_energy = 1.6
	_lights[2].rotation_degrees = Vector3(-12.0, -150.0, 0.0)
	_lights[2].light_color = Color(1.0, 0.86, 0.7)
	_lights[2].light_energy = 1.1
	_env.ambient_light_energy = 0.42
	var eye_light := OmniLight3D.new()
	eye_light.light_energy = 0.35
	eye_light.omni_range = 4.0
	eye_light.shadow_enabled = false
	_camera.add_child(eye_light)


static func make(width: float, height: float, frame: Framing = Framing.FULL) -> PlayerStage:
	var stage := PlayerStage.new()
	stage.custom_minimum_size = Vector2(width, height)
	stage.framing = frame
	return stage


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.78)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 1.6
	var world := WorldEnvironment.new()
	world.environment = env
	_viewport.add_child(world)
	# Key from the front left above, a cool rim from behind, a soft fill from the right.
	for spec: Array in [[Vector3(-38.0, -35.0, 0.0), Color(1.0, 0.95, 0.88), 1.5, true], [Vector3(-25.0, 150.0, 0.0), Color(0.7, 0.82, 1.0), 1.3, false], [Vector3(-10.0, 60.0, 0.0), Color(0.9, 0.9, 1.0), 0.35, false]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = spec[1]
		light.light_energy = spec[2]
		light.shadow_enabled = spec[3]
		# (A small scene: the shadows drawn for a few metres only, sharp enough for a cap's
		# bill over the eyes.)
		light.directional_shadow_max_distance = 8.0
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		_lights.append(light)
		_viewport.add_child(light)
	_env = env
	_camera = Camera3D.new()
	_viewport.add_child(_camera)


## Shows a player in his club's uniform (home whites unless `home` is off).
func show_player(p: Player, team: Team, home: bool = true) -> void:
	_pending = [p, team, home]
	# The figure builds itself as it enters the scene: wait until the stage is in it.
	if is_inside_tree():
		_show()


func _ready() -> void:
	if not _pending.is_empty():
		_show()


func _show() -> void:
	var p: Player = _pending[0]
	var team: Team = _pending[1]
	var home: bool = _pending[2]
	_pending = []
	if not SkinnedPuppet.available():
		return
	if _puppet != null:
		_puppet.queue_free()
	_puppet = SkinnedPuppet.new()
	var style := UniformStyle.for_team(team, home) if team != null else UniformStyle.make(Color(0.94, 0.94, 0.96), Color(0.92, 0.92, 0.94), Color(0.1, 0.15, 0.35), Color(0.1, 0.15, 0.35), "")
	style.number = p.number
	style.player_name = p.name
	_puppet.uniform = style
	_puppet.set_colors(style.jersey, style.pants, style.cap)
	_puppet.uniform = style
	_puppet.show_glove = false
	_viewport.add_child(_puppet)
	_puppet.set_body(p.height_cm / 100.0, SkinnedPuppet.build_for(p.height_cm, p.weight_kg, p.primary_position()))
	PlayerLooks.dress(_puppet, p, 2026 - p.born, looks, team)
	if team != null:
		_puppet.set_logo(style.cap_letter, style.cap_ink())
	_puppet.repaint()
	_puppet.apply(PuppetClips.standing())
	# Facing the viewer from the first frame (turned only in _process, a picture taken as the
	# stage was made showed his back).
	_puppet.rotation.y = PI + _angle
	var lefty := p.batting_side(&"R") == &"L" if (swinging or pose == &"bat") else ((pitching or pose == &"glove") and p.throws == &"L")
	_puppet.scale.x = -1.0 if lefty else 1.0
	if pose == &"bat":
		_puppet.show_bat = true
		_puppet.left_grip = Puppet.Grip.BAT
		_puppet.right_grip = Puppet.Grip.BAT
		var form := FormCatalog.swing_form(p, &"R")
		_held_clip = MotionLibrary.find(&"swing", StringName(form) if form != "" else &"default")
		if _held_clip == null:
			_held_clip = MotionLibrary.find(&"swing")
		if _held_clip != null:
			var launch := _held_clip.event(&"launch", _held_clip.duration * 0.6)
			_held = _held_clip.sample(clampf(launch + (BAT_AT if is_nan(pose_at) else pose_at), 0.0, _held_clip.duration))
	elif pose == &"glove":
		_puppet.show_glove = true
		var glove_form := FormCatalog.pitch_form(p)
		_held_clip = MotionLibrary.find(&"pitch", StringName(glove_form) if glove_form != "" else &"default")
		if _held_clip == null:
			_held_clip = MotionLibrary.find(&"pitch")
		if _held_clip != null:
			_held = _held_clip.sample(clampf(set_moment(_held_clip) + (GLOVE_AT if is_nan(pose_at) else pose_at), 0.0, _held_clip.duration))
	if pitching:
		_puppet.show_glove = true
		var pitch_form := FormCatalog.pitch_form(p)
		_pitch = MotionLibrary.find(&"pitch", StringName(pitch_form) if pitch_form != "" else &"default")
		if _pitch == null:
			_pitch = MotionLibrary.find(&"pitch")
	elif swinging:
		# Both hands round the bat, as a batter in a game holds it (else the fingers stay open
		# and the bat floats off the palms).
		_puppet.show_bat = true
		_puppet.left_grip = Puppet.Grip.BAT
		_puppet.right_grip = Puppet.Grip.BAT
		var form := FormCatalog.swing_form(p, &"R")
		_swing = MotionLibrary.find(&"swing", StringName(form) if form != "" else &"default")
		if _swing == null:
			_swing = MotionLibrary.find(&"swing")
		_motion = null
	_frame(p.height_cm / 100.0)


func _frame(height: float) -> void:
	if framing == Framing.POSTER and not _keyed:
		_keyed = true
		_key_art()
	if pitching and _pitch != null:
		# Wide enough for his stride, from his side and a little in front.
		_camera.fov = 34.0
		_camera.look_at_from_position(Vector3(0.0, height * 0.5, 5.4), Vector3(0.0, height * 0.48, 0.0))
		return
	if swinging:
		# A little wider and lower than standing, for the bat's sweep.
		_camera.fov = 30.0
		_camera.look_at_from_position(Vector3(0.0, height * 0.5, 4.9), Vector3(0.0, height * 0.5, 0.0))
		return
	if framing == Framing.HEAD:
		_frame_head(height)
	elif framing == Framing.POSTER:
		_camera.fov = 18.5
		_camera.look_at_from_position(Vector3(0.0, height * 0.74, 2.9), Vector3(0.0, height * 0.8, 0.0))
	elif framing == Framing.BUST:
		_camera.fov = 20.0
		_camera.look_at_from_position(Vector3(0.0, height - 0.16, 2.3), Vector3(0.0, height - 0.2, 0.0))
	else:
		_camera.fov = 26.0
		_camera.look_at_from_position(Vector3(0.0, height * 0.56, 4.6), Vector3(0.0, height * 0.52, 0.0))


## A headshot: from the foot of his neck to the top of his cap, by where his head and neck are
## (the user, 2026-12-02: by a height, a tall man's picture showed his neck and a short one's
## his face alone — a head does not grow with the body). Before his skeleton is posed, by his
## height.
func _frame_head(height: float) -> void:
	_camera.fov = 16.0
	var head := _puppet.bone_world(&"Head") if _puppet != null else Vector3.ZERO
	var neck := _puppet.bone_world(&"Neck") if _puppet != null else Vector3.ZERO
	if head.y < 1.0 or neck.y < 0.9 or head.y <= neck.y:
		if height > 0.0:
			_camera.look_at_from_position(Vector3(0.0, height - 0.1, 1.45), Vector3(0.0, height - 0.15, 0.0))
		return
	var top := head.y + HEAD_TOP
	var bottom := neck.y - NECK_BELOW
	var middle := Vector3(head.x, (top + bottom) * 0.5, head.z)
	var away := (top - bottom) * 1.08 * 0.5 / tan(deg_to_rad(_camera.fov * 0.5))
	_camera.look_at_from_position(middle + Vector3(0.0, 0.02, away), middle)


func _process(delta: float) -> void:
	if _puppet == null:
		return
	_clock += delta
	# (A headshot follows his head as he settles into the pose.)
	if framing == Framing.HEAD and not pitching and not swinging:
		_frame_head(0.0)
	if pitching and _pitch != null:
		_pitch_pose()
		return
	if swinging:
		_swing_pose(delta)
		return
	if not _held.is_empty():
		_hold_pose()
		return
	# He turns a little one way and the other, never his back to the viewer.
	if turning:
		_angle = 0.28 * sin(_clock * 0.4) - 0.12
	else:
		_angle = rest_angle
	# The figure faces away from the camera at rest: turned to face it.
	_puppet.rotation.y = PI + _angle


## The set in a recorded delivery (s): the first moment the hands are together at his chest
## (some recordings start with the arms down and bring them up), a little after it so he has
## settled; before the leg lift and the break in any case.
static func set_moment(clip: JointClip) -> float:
	var motion := PitchMotion.new(clip)
	var t := 0.0
	while t < motion.hand_break:
		var f := clip.sample(t)
		if f.has(&"LeftHand") and f.has(&"RightHand") and f.has(&"Hips") and f.has(&"Head"):
			var l: Vector3 = f[&"LeftHand"]
			var r: Vector3 = f[&"RightHand"]
			var hips: Vector3 = f[&"Hips"]
			var head: Vector3 = f[&"Head"]
			var chest := lerpf(hips.y, head.y, 0.55)
			if l.distance_to(r) <= 0.2 and (l.y + r.y) * 0.5 >= chest - 0.12:
				return minf(t + 0.25, motion.hand_break - 0.3)
		t += 1.0 / 30.0
	return maxf(motion.hand_break - 0.5, 0.0)


## The held moment, framed head to belt round where his head and hands are (his stance or set
## moves them off the middle), from a little below as a poster has him.
func _hold_pose() -> void:
	var turn := (BAT_TURN if pose == &"bat" else GLOVE_TURN) if is_nan(pose_turn) else pose_turn
	_puppet.rotation.y = turn if _puppet.scale.x > 0.0 else -turn
	_puppet.apply_joints(_held, _held_clip)
	var head := _puppet.bone_world(&"Head")
	var hips := _puppet.bone_world(&"Hips")
	if head.y < 0.5:
		return
	var top := head.y + 0.3
	var bottom := hips.y - 0.08
	var middle := Vector3(head.x * 0.55 + hips.x * 0.45, (top + bottom) * 0.5, head.z * 0.55 + hips.z * 0.45)
	_camera.fov = 22.0
	var away := (top - bottom) * 0.5 / tan(deg_to_rad(_camera.fov * 0.5))
	_camera.look_at_from_position(middle + Vector3(0.0, -0.12, away), middle + Vector3(0.0, 0.02, 0.0))


## One turn of the delivery: from his set (PITCH_SET), at his own speed to a little after the
## release, the finish held (PITCH_HOLD), then back to the set (PITCH_BACK).
const PITCH_SET := 0.9
const PITCH_HOLD := 1.1
const PITCH_BACK := 0.45


func _pitch_pose() -> void:
	# Turned side on, a little toward the viewer: the arm comes through in front of him.
	_puppet.rotation.y = PI * 0.5 + 0.45 * _puppet.scale.x
	var release := _pitch.event(&"release", _pitch.duration * 0.7)
	var end := minf(_pitch.duration, release + 0.7)
	var turn := PITCH_SET + end + PITCH_HOLD + PITCH_BACK
	var t := fmod(_clock, turn)
	var at := clampf(t - PITCH_SET, 0.0, end)
	var frame := _pitch.sample(at)
	# Centred on his stride, not on where he starts it.
	var start_frame := _pitch.sample(0.0)
	var finish_frame := _pitch.sample(release)
	var travel: Vector3 = (finish_frame[&"LeftUpperLeg"] + finish_frame[&"RightUpperLeg"] - start_frame[&"LeftUpperLeg"] - start_frame[&"RightUpperLeg"]) * 0.5
	travel.y = 0.0
	_puppet.position = -(_puppet.basis * travel) * 0.5
	if t >= PITCH_SET + end + PITCH_HOLD:
		var k := ease((t - PITCH_SET - end - PITCH_HOLD) / PITCH_BACK, -1.8)
		var rest := _pitch.sample(0.0)
		for joint: StringName in frame:
			if rest.has(joint):
				frame[joint] = frame[joint].lerp(rest[joint], k)
	_puppet.apply_joints(frame, _pitch)


## One turn of the swing, played as a game plays it (SwingMotion): the stance held (SET), the load
## and the swing at SLOW of their speed, the finish held (HOLD), then back into the stance the
## game's way, the upper body turning back and the bat over the top. (Drawn straight from the
## finish to the stance, the joints went through him and the bat jumped from one side of him to
## the other: the user, 2026-12-07, "방망이가 갑자기 순간이동해".)
const SET := 0.9
const SLOW := 0.55
## (With SwingMotion.FINISH_HOLD after it.)
const HOLD := 0.75
enum Beat { SET, LOAD, SWING, BACK }
var _motion: SwingMotion
var _beat: Beat = Beat.SET
var _beat_clock := 0.0


## The swing at this moment of its turn, the batter seen from the third-base side and in front,
## as a cover shot has him.
func _swing_pose(delta: float) -> void:
	# (From behind the plate's side: his name and number in the finish, his chest at the set —
	# the user's pick of four, 2026-11-23.)
	_puppet.rotation.y = swing_turn
	if _swing == null:
		# Without the motion pack: the game's own key poses.
		var u := fmod(_clock, 3.2) / 3.2
		_puppet.apply(PuppetClips.swing(clampf((u - 0.3) * 2.2, 0.0, 1.0), 0.0, 0.8))
		return
	if _motion == null:
		_motion = SwingMotion.new(_swing)
		_motion.stand()
		_beat = Beat.SET
		_beat_clock = 0.0
	var m := _motion
	_beat_clock += delta
	match _beat:
		Beat.SET:
			m.advance(delta)
			if _beat_clock >= SET:
				m.begin_load()
				_beat = Beat.LOAD
				_beat_clock = 0.0
		Beat.LOAD:
			m.advance(delta * SLOW)
			if m.clip_time() >= m.launch - 0.01:
				# At the recording's own pace from the launch.
				m.begin_swing(m.contact - m.clip_time())
				_beat = Beat.SWING
				_beat_clock = 0.0
		Beat.SWING:
			# Slowed to the finish, held there, then on at the game's pace: its own short hold
			# and the way back.
			var done := m.phase == SwingMotion.Phase.FINISH and m.clip_time() >= m.finish
			if not done:
				_beat_clock = 0.0
				m.advance(delta * SLOW)
			elif _beat_clock >= HOLD:
				m.advance(delta)
			if m.phase == SwingMotion.Phase.IDLE:
				_beat = Beat.BACK
				_beat_clock = 0.0
		Beat.BACK:
			m.advance(delta)
			if _beat_clock >= SwingMotion.RETURN_BLEND:
				_beat = Beat.SET
				_beat_clock = 0.0
	_puppet.frame_time = maxf(delta, 1e-4)
	_puppet.apply_joints(m.frame(), _swing)
