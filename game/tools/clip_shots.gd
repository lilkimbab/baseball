extends SceneTree
## Photographs a recorded motion (a joint clip file, such as one tools/mocap/extract_video.py
## made from a video) on the game's player model: a row of moments from each of several
## angles, so motion taken from footage can be judged on the figure it will move.
##
##   ./dev tool-win clip_shots build/video/clip --clip <path to .json> [--count 12]
##       [--times 0.1,0.4,...] [--from 0.0] [--to 9.9] [--views 0,90] [--travel] [--mirror]
##
## --views are the angles the figure is seen from (0 from behind, 90 from its right side);
## --travel moves each figure by the ground the clip covers (its Root), seen from the first
## view only.

var _out := "user://clip.png"
var _frames := 0
var _args: Dictionary = {}


func _initialize() -> void:
	_args = CmdArgs.parse(OS.get_cmdline_user_args())
	_out = str(_args.get("out", _out))
	if not _out.ends_with(".png"):
		_out += ".png"


func _build() -> void:
	var clip := JointClip.load_file(str(_args.get("clip", "")))
	if clip == null:
		print("clip_shots: no clip at ", _args.get("clip", ""))
		quit(1)
		return
	var times: Array[float] = []
	for part: String in str(_args.get("times", "")).split(",", false):
		times.append(float(part))
	if times.is_empty():
		var count := int(str(_args.get("count", "12")))
		var from := float(str(_args.get("from", "0")))
		var to := minf(float(str(_args.get("to", str(clip.duration)))), clip.duration)
		for i: int in count:
			times.append(lerpf(from, to, float(i) / maxf(count - 1, 1)))
	var views: Array[float] = []
	for part: String in str(_args.get("views", "0,90")).split(",", false):
		views.append(float(part))

	var stage := Node3D.new()
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.23, 0.24, 0.27)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.74, 0.82)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var world := WorldEnvironment.new()
	world.environment = env
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.5
	stage.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200.0, 200.0)
	floor_mesh.mesh = plane
	var ground := StandardMaterial3D.new()
	ground.albedo_color = Color(0.36, 0.3, 0.24)
	floor_mesh.material_override = ground
	stage.add_child(floor_mesh)

	var clubs := RosterIO.load_pack(LeagueSession.PACK)
	var team: Team = clubs[0]
	var player: Player = team.players[3]
	var spacing := 1.5
	var row_gap := 2.6
	for r: int in views.size():
		for i: int in times.size():
			var puppet := SkinnedPuppet.new()
			var style := UniformStyle.for_team(team, true)
			puppet.uniform = style
			puppet.set_colors(style.jersey, style.pants, style.cap)
			puppet.show_glove = true
			stage.add_child(puppet)
			puppet.set_body(1.83, &"standard")
			PlayerLooks.dress(puppet, player, 27)
			puppet.repaint()
			# Run in to the moment so limbs carry their twist as they would in play.
			for k: int in 8:
				puppet.apply_joints(clip.sample(times[i] - 0.03 * (8 - k)), clip)
			var frame := clip.sample(times[i])
			puppet.apply_joints(frame, clip)
			var at := Vector3((i - (times.size() - 1) * 0.5) * spacing, -r * row_gap, 0.0)
			# Seen from views[r]: the figure is turned rather than the camera.
			puppet.rotation.y = PI + deg_to_rad(views[r])
			if _args.has("mirror"):
				puppet.scale.x = -1.0
			if _args.has("travel") and r == 0 and frame.has(&"Root"):
				var travel: Vector3 = puppet.basis * frame[&"Root"]
				at += Vector3(travel.x, 0.0, travel.z)
			puppet.position = at
			var label := Label3D.new()
			label.text = "%.2f" % times[i]
			label.font_size = 48
			label.pixel_size = 0.004
			label.position = Vector3(at.x, at.y + 2.05, 0.5)
			stage.add_child(label)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var window := root.get_visible_rect().size
	var span := spacing * times.size()
	var tall := row_gap * views.size()
	camera.size = maxf(tall, span * window.y / window.x)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	stage.add_child(camera)
	var centre := 1.0 - (views.size() - 1) * row_gap * 0.5
	camera.look_at_from_position(Vector3(0.0, centre, 30.0), Vector3(0.0, centre, 0.0))
	camera.make_current()
	# Each row stands on its own strip of ground: the floor is lowered under the last row, and
	# rows above it float; a thin dark band marks each row's ground.
	floor_mesh.position.y = -(views.size() - 1) * row_gap - 0.002
	for r: int in views.size() - 1:
		var band := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(span + 2.0, 0.02, 1.2)
		band.mesh = box
		band.material_override = ground
		band.position = Vector3(0.0, -r * row_gap - 0.011, 0.0)
		stage.add_child(band)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		_build()
	if _frames < 40:
		return false
	root.get_texture().get_image().save_png(_out)
	print("clip_shots: ", _out)
	return true
