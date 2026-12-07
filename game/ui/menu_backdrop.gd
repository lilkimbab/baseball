class_name MenuBackdrop
extends CanvasLayer
## What is behind the menus (docs/04 section 5): the ballpark itself, live — stands, crowd,
## lights — seen by a camera that drifts slowly and moves to another vantage as the screen
## changes (behind the plate for the hub, the outfield for a quick game, the mound for the
## practice field). It sits under every menu screen and stays through the changes between
## them; when a game starts it goes away (the game builds its own park).
##
## Not made when there is no display (tests).

## Each vantage: where the camera is, what it looks at (field coordinates: x first base, y
## centre field, z up), its field of view, and how far it drifts side to side (m).
const VIEWS := {
	&"title": [Vector3(0.0, -46.0, 30.0), Vector3(0.0, 62.0, 0.0), 48.0, 5.0],
	&"home": [Vector3(5.0, -9.0, 5.5), Vector3(-2.0, 48.0, 5.0), 60.0, 2.0],
	&"field": [Vector3(13.0, 3.0, 2.3), Vector3(-22.0, 62.0, 7.0), 54.0, 1.2],
	&"outfield": [Vector3(-28.0, 124.0, 24.0), Vector3(2.0, 18.0, 0.0), 42.0, 4.0],
	&"mound": [Vector3(3.2, 27.0, 3.4), Vector3(0.0, 0.0, 1.2), 44.0, 0.8],
	&"dugout": [Vector3(-15.0, -7.0, 2.2), Vector3(14.0, 38.0, 6.0), 58.0, 1.2],
	&"stands": [Vector3(46.0, 30.0, 16.0), Vector3(-6.0, 22.0, 0.0), 50.0, 2.5],
	# The quick game's park, as a fan in the first-base stands sees it (ui2.md's review, 2026-12-06:
	# the park chosen, not its outline, is what the screen should show).
	&"first_stands": [Vector3(26.0, 2.0, 12.0), Vector3(4.0, 16.0, 0.0), 62.0, 1.0],
	# Before a quick game, from the first-base side by the dugout, the scoreboard (which shows the
	# other club's starter) high in the middle of the picture: aimed at the park's own board
	# (_pregame_view), this entry only where a park has none.
	&"pregame": [Vector3(9.0, 2.0, 2.2), Vector3(-30.0, 100.0, 4.0), PREGAME_FOV, 0.5],
}
const PREGAME_FOV := 34.0
## Where the scoreboard stands in the pregame picture, from its top and from its left (0..1):
## clear of the club's name on the left and the starter on the right.
const PREGAME_BOARD_HEIGHT := 0.24
const PREGAME_BOARD_ACROSS := 0.5
const MOVE_SECONDS := 1.6

static var _instance: MenuBackdrop

var view: StringName = &"home"
var _camera: Camera3D
var _from: Array = []
var _to: Array = []
var _moved := MOVE_SECONDS
var _clock := 0.0
var _viewport: SubViewport


## The park a screen asks for and its time of day (null for the lobby's own, in the afternoon),
## and seen clear (no darkened edges, no blur far off: the park is the picture, not a ground).
static var _want_def: StadiumDef = null
static var _want_time: StringName = &"day"
static var _want_clear := false
## What the park's scoreboard shows for a screen (the quick game's other club and its starter),
## or null for the park's own name.
static var _want_board: Control = null


## Shows this park at this time of day (the quick game's chosen park), clear. Built anew on the
## next frame if it is not the one standing.
static func show_park(def: StadiumDef, time: StringName) -> void:
	_want_def = def
	_want_time = time
	_want_clear = true


## Puts this on the park's scoreboard (null: the park's name again). The same board asked for
## again (its "key") is kept, so a screen that rebuilds does not draw it anew.
static func show_board(board: Control) -> void:
	if board != null and DisplayServer.get_name() == "headless":
		board.free()
		return
	var standing := _want_board if _want_board != null and is_instance_valid(_want_board) else null
	if board != null and standing != null and board.get_meta(&"key", "") == standing.get_meta(&"key", "-"):
		board.free()
		return
	if standing != null:
		standing.queue_free()
	_want_board = board


## Shows the backdrop behind a menu screen, from this vantage.
static func show_for(screen: Node, vantage: StringName) -> void:
	if DisplayServer.get_name() == "headless" or not screen.is_inside_tree():
		return
	# (A screen with an opaque ground says so after this: ArtLook.ground; a screen with a park of
	# its own, show_park.)
	_covered = false
	_want_def = null
	_want_time = &"day"
	_want_clear = false
	show_board(null)
	if _instance != null and is_instance_valid(_instance) and _instance._viewport != null:
		_instance._apply_cover()
	if _instance == null or not is_instance_valid(_instance):
		_instance = MenuBackdrop.new()
		_instance.view = vantage
		screen.get_tree().root.add_child.call_deferred(_instance)
	else:
		_instance.go(vantage)


## Stops drawing the park while a screen covers it with an opaque ground (the shop's showroom,
## the first home's paper), and draws it again when one does not.
static func cover(covered: bool) -> void:
	_covered = covered
	if _instance != null and is_instance_valid(_instance) and _instance._viewport != null:
		_instance._apply_cover()


static var _covered := false


func _apply_cover() -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if _covered else SubViewport.UPDATE_ALWAYS
	visible = not _covered


static func active() -> bool:
	return _instance != null and is_instance_valid(_instance)


func _ready() -> void:
	layer = -10
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	# The picture is behind glass panels and out of focus: three quarters of the size will do.
	_viewport.scaling_3d_scale = 0.75
	holder.add_child(_viewport)
	_ensure_park()
	_camera = Camera3D.new()
	_camera.far = 900.0
	_lens = CameraAttributesPractical.new()
	_lens.dof_blur_far_enabled = true
	_lens.dof_blur_far_distance = 60.0
	_lens.dof_blur_far_transition = 80.0
	_lens.dof_blur_amount = 0.035
	_camera.attributes = _lens
	_viewport.add_child(_camera)
	_to = VIEWS.get(view, VIEWS[&"home"])
	_from = _to
	_place(0.0)
	# The park dimmed toward the edges, so the menus read over it.
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec2 c = UV - vec2(0.5);\n\tfloat edge = smoothstep(0.35, 0.9, length(c * vec2(1.0, 1.2)));\n\tCOLOR = vec4(0.015, 0.018, 0.025, 0.2 + 0.5 * edge);\n}\n"
	material.shader = shader
	shade.material = material
	add_child(shade)
	_shade = shade
	_apply_cover()


var _lens: CameraAttributesPractical
var _shade: ColorRect
var _park_nodes: Array[Node] = []
var _built := ""


## Builds the park asked for (StadiumBuilder, its lighting at that time of day, its crowd) if it
## is not the one standing; the lobby's own in the afternoon when none is asked for.
func _ensure_park() -> void:
	var def := _want_def if _want_def != null else _lobby_park()
	var key := "%s@%s" % [def.id, _want_time]
	if key == _built:
		return
	_built = key
	# (The screen's board outlives the park it was on.)
	if _want_board != null and is_instance_valid(_want_board) and _want_board.get_parent() != null:
		_want_board.get_parent().remove_child(_want_board)
	for node: Node in _park_nodes:
		node.queue_free()
	_park_nodes.clear()
	var park := StadiumBuilder.new(def)
	_viewport.add_child(park)
	# A bright afternoon unless asked: the lobby is the park on a game day.
	var lighting := ParkLighting.new(def, _want_time)
	_viewport.add_child(lighting)
	park.set_lights(lighting.lights_on(), lighting.darkness())
	var crowd := Crowd.new(park)
	crowd.fill = 0.75
	crowd.density = [0.3, 0.6, 1.0][clampi(Settings.quality, 0, 2)]
	_viewport.add_child(crowd)
	_park_nodes = [park, lighting, crowd]


## The screen's board onto the park's scoreboard, or the board taken off it.
func _place_board() -> void:
	var park := _park_nodes[0] as StadiumBuilder if not _park_nodes.is_empty() else null
	if park == null or park.scoreboard == null:
		return
	var board := _want_board if _want_board != null and is_instance_valid(_want_board) else null
	if board != null and board.get_parent() != park.scoreboard:
		if board.get_parent() != null:
			board.get_parent().remove_child(board)
		board.position = Vector2.ZERO
		board.size = Vector2(park.scoreboard.size)
		park.scoreboard.add_child(board)
		park.scoreboard.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		# (The poles along the outfield stands stand in front of the board, as in a game's look
		# at it.)
		park.show_flags(false)
	elif board == null and park.scoreboard.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		park.scoreboard.render_target_update_mode = SubViewport.UPDATE_ONCE
		park.show_flags(true)


## The pregame picture aimed at this park's scoreboard: across from the first-base side, the
## board high in the middle, the ground below it.
func _pregame_view() -> Array:
	var view_at: Array = VIEWS[&"pregame"]
	var park := _park_nodes[0] as StadiumBuilder if not _park_nodes.is_empty() else null
	if park == null or park.scoreboard == null:
		return view_at
	var eye: Vector3 = view_at[0]
	var board := park.scoreboard_at
	var flat := Vector2(board.x - eye.x, board.y - eye.y).length()
	var pitch := atan2(board.z - eye.z, flat) - deg_to_rad(PREGAME_FOV * (0.5 - PREGAME_BOARD_HEIGHT))
	# Turned left of the board by its share of the picture's width (16:9).
	var wide := 2.0 * atan(tan(deg_to_rad(PREGAME_FOV) * 0.5) * 16.0 / 9.0)
	var aim := Vector2(board.x - eye.x, board.y - eye.y).rotated(wide * (PREGAME_BOARD_ACROSS - 0.5))
	return [eye, Vector3(eye.x + aim.x, eye.y + aim.y, eye.z + flat * tan(pitch)), PREGAME_FOV, view_at[3]]


## The lobby's park, worked out again only when the club managed changes (it was worked out every
## frame, reading the whole club pack from disk each time: the title and the home ran at 15 fps,
## 2026-12-07).
var _lobby_key := "?"
var _lobby_def: StadiumDef


func _lobby_park() -> StadiumDef:
	var key := "" if LeagueSession.season == null else str(LeagueSession.season.my_team)
	if key != _lobby_key or _lobby_def == null:
		_lobby_key = key
		_lobby_def = _park()
	return _lobby_def


## The park of the club being managed, if a league is on; otherwise the first of the parks.
static func _park() -> StadiumDef:
	var ids := StadiumIO.ids()
	if ids.is_empty():
		return StadiumDef.standard()
	if LeagueSession.season != null:
		return MatchScene.home_def(LeagueSession.season.teams[LeagueSession.season.my_team])
	# No club yet: the first club's own park.
	var clubs := RosterIO.load_pack(LeagueSession.PACK)
	return MatchScene.home_def(clubs[0]) if not clubs.is_empty() else StadiumIO.load_park(ids[0])


## Moves the camera to another vantage.
func go(vantage: StringName) -> void:
	if vantage == view or not VIEWS.has(vantage):
		return
	_from = _now()
	_to = VIEWS[vantage]
	view = vantage
	_moved = 0.0


func _now() -> Array:
	var k := ease(clampf(_moved / MOVE_SECONDS, 0.0, 1.0), -2.2)
	return [(_from[0] as Vector3).lerp(_to[0], k), (_from[1] as Vector3).lerp(_to[1], k), lerpf(_from[2], _to[2], k), lerpf(_from[3], _to[3], k)]


func _place(delta: float) -> void:
	_clock += delta
	_moved = minf(_moved + delta, MOVE_SECONDS)
	var at := _now()
	var eye: Vector3 = at[0]
	var target: Vector3 = at[1]
	var across := (target - eye).cross(Vector3(0.0, 0.0, 1.0)).normalized()
	eye += across * sin(_clock * 0.11) * float(at[3]) + Vector3(0.0, 0.0, sin(_clock * 0.07) * float(at[3]) * 0.25)
	_camera.fov = float(at[2])
	_camera.look_at_from_position(Field.to_world(eye), Field.to_world(target))


func _process(delta: float) -> void:
	# A scene that is not a menu has started (a game): the backdrop goes.
	var scene := get_tree().current_scene
	if scene != null and not scene.is_in_group(&"menu"):
		_instance = null
		queue_free()
		return
	_ensure_park()
	_place_board()
	if view == &"pregame":
		_to = _pregame_view()
	if _shade != null:
		_shade.visible = not _want_clear
		_lens.dof_blur_far_enabled = not _want_clear
	_place(delta)
