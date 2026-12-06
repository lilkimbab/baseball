class_name FieldScenes
extends RefCounted
## Two staged cutscenes on the field (the user, 2026-11-23, after the first pass: "the
## bench-clearing looks odd — make it a cutscene where the batter, catcher and fielders all
## gather and both dugouts run in and tangle, as in KBO photos; the injury: medics carrying him
## off on a stretcher, as in a KBO game"). While one plays the game's own cast is hidden and the
## scene's own figures (MatchScene's rush figures, dressed as the men they are) play it out, the
## broadcast cutting between its shots.
##
## The brawl: the batter and the pitcher face each other between the plate and the mound, the
## catcher holds the batter from behind, the plate umpire steps between; the fielders run in
## from where they stand and both benches out of their dugouts, the outfielders last; then a
## knot of men pushing, grabbing, holding their own back and pointing, the whole of it heaving
## back and forth. Nobody throws a punch (KBO's usual: a stand-off and the umpires and coaches
## pulling them apart).
##
## The injury (KBO: an ambulance comes onto the field through the outfield gate): he lies where
## he was hit, holding it, his trainer kneeling by him; the ambulance comes in with its lights
## going; three medics run the stretcher to him, lift him onto it, carry him to the back of the
## ambulance and it drives off, the crowd applauding.

const BRAWL_LENGTH := 8.5
## The title won: the pile at the mound, then the manager tossed (헹가래).
const CHAMPION_LENGTH := 13.0
const MEDICAL_LENGTH := 12.0
## Where the benches meet (field coordinates): between the plate and the mound.
const BRAWL_AT := Vector2(0.0, 6.5)
## The medics' outfits: a bright vest and dark trousers.
const MEDIC_VEST := Color(0.88, 0.95, 0.18)
const MEDIC_PANTS := Color(0.12, 0.13, 0.16)

var scene: MatchScene
## &"brawl", &"medical" or &"champion" while one is planned.
var kind := &""
## Each figure: {side, from, slot, delay, role, speed, face}.
var plan: Array[Dictionary] = []
var _hidden: Array[Node3D] = []
var _stretcher: Node3D
var _ambulance: Node3D
var _lights: Array[MeshInstance3D] = []
var _gate := Vector3.ZERO
var _stop := Vector3.ZERO
var _down := Vector3.ZERO
var _yaw_down := 0.0
var _applauded := false
## A farewell's words over centre field (his number, or a thank-you).
var _banner: Label3D


func _init(s: MatchScene) -> void:
	scene = s


# --- The brawl ---


func plan_brawl() -> void:
	kind = &"brawl"
	plan.clear()
	var g := scene.game
	var rng := Rng.new(hash("brawl:%d:%d" % [scene.seed_value, scene._pitch_count]))
	var centre := Vector3(BRAWL_AT.x, BRAWL_AT.y, 0.0)
	var bat := g.batting()
	var field := g.fielding()
	var batter_id := g.batter_id()
	var pitcher_id := g.pitcher_id()
	var bx := scene._box.x * (-1.0 if scene.settings.bats_left else 1.0)
	var taken: Dictionary[String, bool] = {batter_id: true, pitcher_id: true}
	# The two at the heart of it, the catcher behind the batter.
	_add(bat, g.teams[bat].player(batter_id), Vector3(bx, scene._box.y, 0.0), centre + Vector3(0.0, -0.45, 0.0), 0.15, &"core", 4.5, centre + Vector3(0.0, 0.45, 0.0))
	_add(field, g.teams[field].player(pitcher_id), Vector3(0.0, Field.RUBBER_Y - 1.0, 0.0), centre + Vector3(0.0, 0.45, 0.0), 0.4, &"core", 5.5, centre + Vector3(0.0, -0.45, 0.0))
	var catcher_id := g.teams[field].fielder_at(Position.Kind.C)
	taken[catcher_id] = true
	_add(field, g.teams[field].player(catcher_id), Vector3(0.0, -1.15, 0.0), centre + Vector3(0.3, -1.05, 0.0), 0.05, &"restrain", 5.0, centre + Vector3(0.0, -0.45, 0.0))
	if not plan.is_empty() and (plan[-1]["player"] as Player).id == catcher_id:
		plan[-1]["catcher"] = true
	# The fielders from where they stand.
	for kind_on: Position.Kind in [Position.Kind.B1, Position.Kind.B2, Position.Kind.B3, Position.Kind.SS, Position.Kind.LF, Position.Kind.CF, Position.Kind.RF]:
		var id := g.teams[field].fielder_at(kind_on)
		if id == "" or taken.has(id):
			continue
		taken[id] = true
		var fig_at: Vector3 = Field.to_field(scene.fielders[kind_on].position) if scene.fielders.has(kind_on) else Vector3(0.0, 30.0, 0.0)
		var outfield := kind_on in Position.OUTFIELD
		_add(field, g.teams[field].player(id), Vector3(fig_at.x, fig_at.y, 0.0), _ring(centre, rng, true, 1.0 if not outfield else 2.0, 2.4 if not outfield else 3.2), 0.3 + rng.next_float() * 0.4, &"push" if not outfield else &"point", 8.0, centre)
	# The runners on base.
	for base: int in [1, 2, 3]:
		var id := scene._id_on(base)
		if id == "" or taken.has(id):
			continue
		taken[id] = true
		var bag := PlaySim.base_xy(base)
		_add(bat, g.teams[bat].player(id), Vector3(bag.x, bag.y, 0.0), _ring(centre, rng, false, 1.0, 2.2), 0.4, &"grab", 7.0, centre)
	# Both benches.
	for side: int in [bat, field]:
		var men: Array[Player] = []
		for id: String in g.teams[side].players:
			if not taken.has(id) and not g.teams[side].removed.has(id) and men.size() < (8 if side == bat else 6):
				men.append(g.teams[side].players[id])
				taken[id] = true
		var dugout := scene._dugout(side)
		var roles: Array[StringName] = [&"restrain", &"push", &"grab", &"point", &"push", &"grab", &"restrain", &"point"]
		for i: int in men.size():
			var from := dugout + Vector3(rng.next_range(-2.5, 2.5), rng.next_range(-1.5, 1.5), 0.0)
			var near := roles[i] in [&"restrain", &"push", &"grab"]
			_add(side, men[i], from, _ring(centre, rng, side == field, 0.9 if near else 2.0, 2.0 if near else 3.0), 0.6 + rng.next_float() * 1.2, roles[i], 7.5, centre)
	_prepare_figures()


## A place in the knot: on the side's own half (the fielding side toward the mound), between
## `inner` and `outer` from its middle.
func _ring(centre: Vector3, rng: Rng, mound_side: bool, inner: float, outer: float) -> Vector3:
	var ang := rng.next_range(0.25, PI - 0.25)
	if not mound_side:
		ang = -ang
	var r := rng.next_range(inner, outer)
	return centre + Vector3(cos(ang) * r, sin(ang) * r * 0.8, 0.0)


func _add(side: int, p: Player, from: Vector3, slot: Vector3, delay: float, role: StringName, speed: float, face: Vector3) -> void:
	if p == null:
		return
	plan.append({"side": side, "player": p, "from": from, "slot": slot, "delay": delay, "role": role, "speed": speed, "face": face})


func _prepare_figures() -> void:
	scene._rush_figures(plan.size())
	for i: int in plan.size():
		var e := plan[i]
		var p: Player = e["player"]
		# Gloves on the fielding side's men only: the batter, the runners and their bench, and
		# the medics, have none (the man down and the medics had fielders' gloves on: injury
		# capture, 2026-12-05). The catcher in his gear, his mask off, his mitt on.
		var fig := scene._rush[i]
		fig.show_glove = not e.has("style") and int(e["side"]) == scene.game.fielding()
		var skinned := fig as SkinnedPuppet
		if skinned != null:
			skinned.glove_kind = &"mitt" if e.get("catcher", false) else &"glove"
		# (Nothing left on from the last scene: a medic had knelt in the brawl's catcher's gear.)
		fig.headgear = &"none" if e.get("catcher", false) else &"cap"
		fig.gear.clear()
		if e.get("catcher", false):
			fig.gear.append_array([&"CatcherHelmet", &"ChestProtector", &"ShinGuards"])
		if e.has("style"):
			scene._dress(scene._rush[i], e["style"], 0, "", false)
			var model := scene._rush[i] as SkinnedPuppet
			if model != null:
				var boss: bool = e["role"] == &"manager"
				model.set_body(1.76 if boss else 1.75, &"solid" if boss else &"standard")
				model.set_face("manager" if boss else "medic%d" % i, 57 if boss else 35)
				model.set_hair(1 + i % 4, Color(0.06, 0.05, 0.045))
		else:
			scene._dress_rush(scene._rush[i], int(e["side"]), p)


func brawl_shots() -> Array[Broadcast.Shot]:
	var c := Vector3(BRAWL_AT.x, BRAWL_AT.y, 0.0)
	var bx := scene._box.x * (-1.0 if scene.settings.bats_left else 1.0)
	return [
		# Over the batter's shoulder as he starts for the mound.
		Broadcast.Shot.make(0.0, Vector3(bx - 2.6, -2.2, 1.6), c + Vector3(0.0, 4.0, 1.3), 36.0, Vector3(bx - 1.8, -0.8, 1.6), c + Vector3(0.0, 3.0, 1.3), 34.0),
		# Wide from high behind the plate: the benches empty.
		Broadcast.Shot.make(1.7, Vector3(0.0, -16.0, 10.0), c + Vector3(0.0, 8.0, 0.0), 52.0, Vector3(0.0, -13.0, 8.5), c + Vector3(0.0, 4.0, 0.0), 46.0),
		# Close on the knot from the first-base side.
		Broadcast.Shot.make(3.8, c + Vector3(6.5, -1.5, 2.1), c + Vector3(0.0, 0.0, 1.2), 32.0, c + Vector3(5.8, 0.5, 2.0), c + Vector3(0.0, 0.0, 1.2), 30.0),
		# And from the other side, tighter.
		Broadcast.Shot.make(6.2, c + Vector3(-5.2, 3.5, 2.3), c + Vector3(0.0, -0.2, 1.3), 28.0, c + Vector3(-4.6, 3.0, 2.2), c + Vector3(0.0, -0.2, 1.3), 27.0),
	]


func _show_brawl(t: float) -> void:
	# The knot heaves back and forth.
	var heave := Vector3(0.55 * sin(t * 0.9), 0.4 * sin(t * 0.63 + 1.0), 0.0)
	for i: int in scene._rush.size():
		var fig := scene._rush[i]
		if i >= plan.size():
			fig.visible = false
			continue
		var e := plan[i]
		var from: Vector3 = e["from"]
		var slot: Vector3 = (e["slot"] as Vector3) + heave * (1.0 if e["role"] != &"core" else 0.6)
		var delay: float = e["delay"]
		var run_time := maxf(Vector2(slot.x - from.x, slot.y - from.y).length() / float(e["speed"]), 0.01)
		var u := clampf((t - delay) / run_time, 0.0, 1.0)
		var at := from.lerp(slot, smoothstep(0.0, 1.0, u) if e["role"] == &"core" else u)
		var face: Vector3 = (e["face"] as Vector3) + heave
		var pose := PuppetClips.standing()
		var moving := false
		var role: StringName = e["role"]
		var sway := 0.12 * sin(t * 2.4 + i * 1.7)
		if t < delay:
			pose = PuppetClips.standing()
		elif u < 1.0:
			pose = PuppetClips.run_at((t - delay) * 3.3, 1.0)
			moving = true
			face = slot
		else:
			at += Vector3(sway, 0.6 * sway, 0.0)
			var beat := fmod(t * 1.3 + i * 0.37, 2.0)
			match role:
				&"core":
					pose = PuppetClips.square_up() if beat < 1.0 else PuppetClips.point_at()
				&"restrain":
					pose = PuppetClips.hold(1.15, 0.32, 0.38).blend(PuppetClips.hold(1.3, 0.4, 0.3), 0.5 + 0.5 * sin(t * 3.0 + i))
				&"push":
					pose = PuppetClips.shove(0.5 + 0.5 * sin(t * 4.0 + i * 2.1))
				&"grab":
					pose = PuppetClips.hold(1.48, 0.5, 0.42).blend(PuppetClips.shove(0.6), 0.5 + 0.5 * sin(t * 3.4 + i))
				_:
					pose = PuppetClips.point_at() if beat < 1.2 else PuppetClips.square_up()
		fig.visible = true
		fig.position = Field.to_world(Vector3(at.x, at.y, 0.0))
		fig.rotation = Vector3(0.0, MatchScene._yaw_toward(Vector2(at.x, at.y), Vector2(face.x, face.y)), 0.0)
		_apply(fig, pose, moving)
	# (The plate umpire: late(), after the duel's own posing of him.)


# --- The injury: the stretcher and the ambulance ---


## He is down where he was hit (`hurt_id` of `side`).
func plan_medical(hurt_id: String, side: int) -> void:
	kind = &"medical"
	plan.clear()
	_applauded = false
	var g := scene.game
	var man := g.teams[side].player(hurt_id)
	if man == null:
		kind = &""
		return
	var bx := scene._box.x * (-1.0 if scene.settings.bats_left else 1.0)
	_down = Vector3(bx + signf(bx) * 0.6, scene._box.y + 0.4, 0.0)
	# He fell away from the plate, his head toward the dugout side.
	_yaw_down = MatchScene._yaw_toward(Vector2(_down.x, _down.y), Vector2(_down.x + signf(bx) * 3.0, _down.y + 1.0))
	# The ambulance comes in by the outfield corner on his side and stops along the line near him.
	var side_sign := signf(bx) if bx != 0.0 else -1.0
	var az := 44.0 * (1.0 if side_sign > 0.0 else -1.0)
	_gate = StadiumBuilder.at_az(az, scene.park.collision.boundary_distance(az) - 2.0, 0.0)
	_stop = _down + Vector3(side_sign * 5.5, 4.0, 0.0)
	_add(side, man, _down, _down, 0.0, &"down", 0.0, _down)
	var trainer := _men_of_bench(side, hurt_id)
	if trainer != null:
		_add(side, trainer, scene._dugout(side), _down + Vector3(-side_sign * 0.7, 0.3, 0.0), 0.2, &"kneel", 6.5, _down)
	for i: int in 3:
		var medic := Player.new()
		medic.id = "medic%d" % i
		medic.name = ""
		plan.append({"side": side, "player": medic, "from": _stop, "slot": _down, "delay": 0.0, "role": &"medic", "speed": 4.5, "face": _down, "index": i,
			"style": UniformStyle.make(MEDIC_VEST, MEDIC_PANTS, MEDIC_PANTS, MEDIC_PANTS, "")})
	_prepare_figures()
	_make_props()


func _men_of_bench(side: int, skip: String) -> Player:
	var men := scene._men_of(side, 1, skip)
	return men[0] if not men.is_empty() else null


## Seconds into the scene: the ambulance at the gate, in the cut at its stop, the medics out
## with the stretcher, him lifted on, carried to the back, aboard, the ambulance away.
const AMB_IN := 2.0
const AMB_CUT := 4.0
const AMB_STOPPED := 5.0
const MEDICS_THERE := 6.4
const LIFTED := 7.6
const AT_DOORS := 10.0
const AMB_OFF := 10.6


func medical_shots() -> Array[Broadcast.Shot]:
	var d := _down
	var out := signf(d.x) if d.x != 0.0 else -1.0
	var to_gate := (_gate - _stop).normalized()
	return [
		# Close on him down, from his outside.
		Broadcast.Shot.make(0.0, d + Vector3(out * 3.2, 2.6, 1.3), d + Vector3(0.0, 0.0, 0.3), 34.0, d + Vector3(out * 2.8, 2.2, 1.2), d + Vector3(0.0, 0.0, 0.3), 31.0),
		# The ambulance through the outfield gate, lights going.
		Broadcast.Shot.make(AMB_IN, _gate - to_gate * 16.0 + Vector3(-out * 5.0, 0.0, 2.5), _gate - to_gate * 3.0 + Vector3(0.0, 0.0, 1.2), 34.0, _gate - to_gate * 14.0 + Vector3(-out * 5.0, 0.0, 2.3), _gate - to_gate * 8.0 + Vector3(0.0, 0.0, 1.2), 34.0),
		# By the plate: it pulls up, the medics run out.
		Broadcast.Shot.make(AMB_CUT, d + Vector3(-out * 6.0, -5.0, 2.6), (d + _stop) * 0.5 + Vector3(0.0, 0.0, 0.8), 40.0, d + Vector3(-out * 5.0, -4.5, 2.4), (d + _stop) * 0.5 + Vector3(0.0, 0.0, 0.8), 37.0),
		# Close as they lift him and carry him off.
		Broadcast.Shot.make(MEDICS_THERE, d + Vector3(out * 3.5, -3.0, 1.8), d + Vector3(0.0, 0.0, 0.6), 34.0, _stop + Vector3(out * 5.0, -4.5, 2.2), _stop + Vector3(0.0, 0.0, 1.0), 38.0),
		# Away it goes.
		Broadcast.Shot.make(AMB_OFF, _stop + Vector3(-out * 9.0, -9.0, 4.0), _stop + Vector3(0.0, 6.0, 1.0), 44.0, _stop + Vector3(-out * 8.0, -8.0, 4.0), _stop + Vector3(0.0, 14.0, 1.0), 46.0),
	]


func _make_props() -> void:
	if _stretcher == null:
		_stretcher = Node3D.new()
		var bed := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.56, 0.06, 1.95)
		bed.mesh = box
		bed.material_override = _mat(Color(0.95, 0.45, 0.1), 0.6)
		_stretcher.add_child(bed)
		for side: float in [-1.0, 1.0]:
			var pole := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.022
			cyl.bottom_radius = 0.022
			cyl.height = 2.35
			pole.mesh = cyl
			pole.material_override = _mat(Color(0.75, 0.76, 0.78), 0.3, 0.8)
			pole.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			pole.position = Vector3(side * 0.3, 0.0, 0.0)
			_stretcher.add_child(pole)
		scene.add_child(_stretcher)
	if _ambulance == null:
		_ambulance = _build_ambulance()
		scene.add_child(_ambulance)
	_stretcher.visible = false
	_ambulance.visible = false


func _mat(c: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


## A van ambulance: a white box with a red band and the word on its side, a cab in front, a
## bar of red and blue lights, four wheels. Length along its local -Z (its front).
func _build_ambulance() -> Node3D:
	var root := Node3D.new()
	var parts := [
		[Vector3(2.0, 2.05, 3.6), Vector3(0.0, 1.47, 0.55), Color(0.96, 0.96, 0.97)],
		[Vector3(2.0, 1.55, 1.5), Vector3(0.0, 1.22, -1.95), Color(0.96, 0.96, 0.97)],
		[Vector3(2.02, 0.22, 3.62), Vector3(0.0, 1.25, 0.55), Color(0.85, 0.1, 0.12)],
		[Vector3(2.02, 0.12, 1.52), Vector3(0.0, 1.05, -1.95), Color(0.85, 0.1, 0.12)],
		[Vector3(1.9, 0.6, 0.05), Vector3(0.0, 1.62, -2.71), Color(0.15, 0.2, 0.25)],
		[Vector3(2.0, 0.3, 5.1), Vector3(0.0, 0.42, -0.2), Color(0.2, 0.2, 0.22)],
	]
	for part: Array in parts:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = part[0]
		mi.mesh = b
		mi.position = part[1]
		mi.material_override = _mat(part[2], 0.35)
		root.add_child(mi)
	for x: float in [-0.9, 0.9]:
		for z: float in [-1.7, 1.5]:
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.38
			cyl.bottom_radius = 0.38
			cyl.height = 0.26
			wheel.mesh = cyl
			wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			wheel.position = Vector3(x, 0.38, z)
			wheel.material_override = _mat(Color(0.05, 0.05, 0.05), 0.8)
			root.add_child(wheel)
	_lights.clear()
	for i: int in 2:
		var light := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.7, 0.16, 0.3)
		light.mesh = b
		light.position = Vector3(-0.38 + 0.76 * i, 2.58, -0.9)
		var m := _mat(Color(0.95, 0.1, 0.1) if i == 0 else Color(0.15, 0.35, 1.0), 0.3)
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = 3.0
		light.material_override = m
		root.add_child(light)
		_lights.append(light)
	for side: float in [-1.0, 1.0]:
		var word := Label3D.new()
		word.text = "구급차"
		word.font = UiTheme.display(900)
		word.font_size = 160
		word.pixel_size = 0.004
		word.modulate = Color(0.85, 0.1, 0.12)
		word.outline_size = 0
		word.position = Vector3(side * 1.012, 1.8, 0.55)
		word.rotation_degrees = Vector3(0.0, 90.0 * side, 0.0)
		root.add_child(word)
	return root


## Where the ambulance is `t` seconds in (field), and the way it faces.
func _ambulance_at(t: float) -> Array:
	var to_stop := (_stop - _gate).normalized()
	if t < AMB_IN:
		return [_gate - to_stop * 3.0, to_stop, false]
	if t < AMB_CUT:
		# In through the gate (before the cut).
		var k := (t - AMB_IN) / (AMB_CUT - AMB_IN)
		return [_gate - to_stop * 3.0 + to_stop * 14.0 * k, to_stop, true]
	if t < AMB_OFF:
		# After the cut: pulling up the last stretch to its stop.
		var k2 := clampf((t - AMB_CUT) / (AMB_STOPPED - AMB_CUT), 0.0, 1.0)
		var ease := 1.0 - (1.0 - k2) * (1.0 - k2)
		return [_stop - to_stop * 9.0 * (1.0 - ease), to_stop, true]
	# Away: back toward the gate, turning.
	var k3 := t - AMB_OFF
	var back := -to_stop
	return [_stop + back * (2.0 * k3 * k3), to_stop.lerp(back, clampf(k3 / 1.2, 0.0, 1.0)).normalized(), true]


func _show_medical(t: float) -> void:
	# The ambulance, its lights turning.
	var amb: Array = _ambulance_at(t)
	var apos: Vector3 = amb[0]
	var adir: Vector3 = amb[1]
	_ambulance.visible = amb[2]
	_ambulance.position = Field.to_world(apos)
	var ahead := Field.to_world(apos + adir) - Field.to_world(apos)
	_ambulance.rotation = Vector3(0.0, atan2(-ahead.x, -ahead.z), 0.0)
	for i: int in _lights.size():
		_lights[i].visible = fmod(t * 3.0 + i * 0.5, 1.0) < 0.5
	var rear := _stop - adir * 3.2
	# The stretcher and the man on it.
	var carry_from := _down
	var carried := 0.0
	if t >= LIFTED:
		carried = clampf((t - LIFTED) / (AT_DOORS - LIFTED), 0.0, 1.0)
	var bed_at := carry_from.lerp(rear, carried)
	var on_bed := t >= LIFTED - 0.6
	var lift := clampf((t - (LIFTED - 0.6)) / 0.6, 0.0, 1.0)
	var bed_height := lerpf(0.12, 0.85, lift)
	var aboard := t >= AT_DOORS + 0.3
	_stretcher.visible = t >= AMB_STOPPED and not aboard
	var bed_yaw := _yaw_down if carried <= 0.0 else MatchScene._yaw_toward(Vector2(bed_at.x, bed_at.y), Vector2(rear.x, rear.y))
	var stretcher_at := bed_at if t >= MEDICS_THERE else _stop.lerp(_down, clampf((t - AMB_STOPPED) / (MEDICS_THERE - AMB_STOPPED), 0.0, 1.0))
	_stretcher.position = Field.to_world(Vector3(stretcher_at.x, stretcher_at.y, bed_height if t >= MEDICS_THERE else 0.85))
	_stretcher.rotation = Vector3(0.0, bed_yaw, 0.0)
	if t >= AT_DOORS and not _applauded:
		_applauded = true
		if scene.sound != null:
			scene.sound._crowd_one("crowd/clap", -4.0)
	for i: int in scene._rush.size():
		var fig := scene._rush[i]
		if i >= plan.size():
			fig.visible = false
			continue
		var e := plan[i]
		var role: StringName = e["role"]
		fig.visible = true
		match role:
			&"down":
				fig.visible = not aboard
				# On his back, a knee up, a hand on where it hit him; then on the stretcher.
				var at := bed_at if on_bed else _down
				var h := (bed_height + 0.04) if on_bed else 0.1
				# (The figure's feet are its origin: it lies along its own facing, head first.)
				var forward := Vector3(sin(bed_yaw if on_bed else _yaw_down), 0.0, cos(bed_yaw if on_bed else _yaw_down))
				var world := Field.to_world(Vector3(at.x, at.y, h))
				fig.position = world - forward * 0.0 - Basis(Vector3.UP, (bed_yaw if on_bed else _yaw_down)) * Vector3(0.0, 0.0, 0.9)
				fig.rotation = Vector3(PI / 2.0, bed_yaw if on_bed else _yaw_down, 0.0)
				fig.apply(PuppetClips.lying(t))
			&"kneel":
				var from: Vector3 = e["from"]
				var slot: Vector3 = e["slot"]
				var run := maxf(Vector2(slot.x - from.x, slot.y - from.y).length() / float(e["speed"]), 0.01)
				var u := clampf((t - float(e["delay"])) / run, 0.0, 1.0)
				# He steps back for the medics.
				var spot := from.lerp(slot, u) if t < MEDICS_THERE else slot + (slot - _down).normalized() * 1.0
				fig.position = Field.to_world(spot)
				fig.rotation = Vector3(0.0, MatchScene._yaw_toward(Vector2(spot.x, spot.y), Vector2(_down.x, _down.y) if u >= 1.0 else Vector2(slot.x, slot.y)), 0.0)
				_apply(fig, PuppetClips.run_at(t * 3.0, 0.8) if u < 1.0 else (PuppetClips.kneel() if t < MEDICS_THERE else PuppetClips.standing()), u < 1.0 and t < MEDICS_THERE)
				fig.visible = t < AT_DOORS + 0.5
			_:
				# The medics: out of the back with the stretcher, at its corners as they lift and
				# carry it, aboard after him.
				var idx := int(e["index"])
				fig.visible = t >= AMB_STOPPED and t < AT_DOORS + 0.6
				var ends := [Vector3(0.0, 0.0, 1.2), Vector3(0.0, 0.0, -1.2), Vector3(0.55, 0.0, 0.0)]
				var local: Vector3 = ends[idx]
				var basis := Basis(Vector3.UP, bed_yaw)
				var world_off := basis * local
				var spot_world := _stretcher.position + Vector3(world_off.x, 0.0, world_off.z)
				spot_world.y = Field.to_world(Vector3.ZERO).y
				fig.position = spot_world
				var walking := (t >= AMB_STOPPED and t < MEDICS_THERE) or (t >= LIFTED and t < AT_DOORS)
				var face := _stretcher.position
				fig.rotation = Vector3(0.0, atan2(-(face.x - spot_world.x), -(face.z - spot_world.z)) if idx == 2 or not walking else bed_yaw + (PI if idx == 1 else 0.0), 0.0)
				if walking:
					_apply(fig, PuppetClips.walk(t * 2.2 + idx), true)
				elif t < LIFTED and t >= MEDICS_THERE:
					fig.apply(PuppetClips.kneel())
				else:
					fig.apply(PuppetClips.hold(0.9, 0.5, 0.3))


# --- The title won: the pile at the mound and the manager tossed ---
# (the user, 2026-11-23: "the championship clinch — the pile, 헹가래"). As a KBO title is won:
# the last out, the pitcher's arms go up and the catcher runs out to leap on him; the fielders
# and both benches of the winners pour onto the mound and jump in a ring; then they lift their
# manager and toss him three times. The other side has gone.

## Where it all happens (field coordinates): the mound.
const MOUND := Vector3(0.0, Field.RUBBER_Y - 0.4, 0.0)
## When the tossing starts, how long each toss takes, how high he goes (m).
const TOSS_FROM := 6.6
const TOSS_EVERY := 1.55
const TOSS_HEIGHT := 1.35
## How high the manager lies on their hands between tosses.
const TOSS_REST := 1.9


func plan_champion(side: int) -> void:
	kind = &"champion"
	plan.clear()
	var g := scene.game
	var rng := Rng.new(hash("title:%d" % scene.seed_value))
	var team := g.teams[side]
	var taken: Dictionary[String, bool] = {}
	var fielding := g.fielding() == side
	# The battery and the fielders from where they stand (when the winners were in the field
	# for the last out; after a walk-off they come from the dugout like the rest).
	if fielding:
		var pitcher_id := g.pitcher_id()
		_add(side, team.player(pitcher_id), MOUND, MOUND, 0.0, &"pitcher", 2.0, MOUND + Vector3(0.0, -3.0, 0.0))
		taken[pitcher_id] = true
		for kind_on: Position.Kind in [Position.Kind.C, Position.Kind.B1, Position.Kind.B2, Position.Kind.B3, Position.Kind.SS, Position.Kind.LF, Position.Kind.CF, Position.Kind.RF]:
			var id := team.fielder_at(kind_on)
			if id == "" or taken.has(id):
				continue
			taken[id] = true
			var at: Vector3 = Field.to_field(scene.fielders[kind_on].position) if scene.fielders.has(kind_on) else (Vector3(0.0, -1.2, 0.0) if kind_on == Position.Kind.C else Vector3(0.0, 30.0, 0.0))
			var delay := 0.15 if kind_on == Position.Kind.C else 0.3 + rng.next_float() * 0.5
			_add(side, team.player(id), Vector3(at.x, at.y, 0.0), _round_mound(rng, 0.7, 1.6), delay, &"pile", 7.5, MOUND)
	# The bench pours out.
	var dugout := scene._dugout(side)
	var men := 0
	for id: String in team.players:
		if taken.has(id) or team.removed.has(id) or men >= 10:
			continue
		taken[id] = true
		men += 1
		var from := dugout + Vector3(rng.next_range(-2.5, 2.5), rng.next_range(-1.5, 1.5), 0.0)
		_add(side, team.players[id], from, _round_mound(rng, 1.2, 2.6), 0.6 + rng.next_float() * 1.6, &"pile", 7.0, MOUND)
	# The manager: in the club's jacket, out last, tossed in the middle.
	var style := UniformStyle.for_team(scene.club(side), side == 1)
	var boss := Player.new()
	boss.id = "manager_%s" % team.team_id
	boss.name = "감독"
	plan.append({"side": side, "player": boss, "from": dugout, "slot": MOUND + Vector3(0.0, -0.6, 0.0), "delay": 2.4, "role": &"manager", "speed": 4.0, "face": MOUND + Vector3(0.0, -3.0, 0.0),
		"style": UniformStyle.make(style.cap.darkened(0.2), Color(0.12, 0.13, 0.16), style.cap, style.cap, style.cap_letter)})
	_prepare_figures()


## A place round the mound, `inner` to `outer` from its middle, all the way round.
func _round_mound(rng: Rng, inner: float, outer: float) -> Vector3:
	var ang := rng.next_range(0.0, TAU)
	var r := rng.next_range(inner, outer)
	return MOUND + Vector3(cos(ang) * r, sin(ang) * r * 0.85, 0.0)


func champion_shots() -> Array[Broadcast.Shot]:
	var c := MOUND
	return [
		# On the mound from in front as the last out is made: the pitcher, arms up.
		Broadcast.Shot.make(0.0, c + Vector3(1.6, -7.0, 1.6), c + Vector3(0.0, 0.0, 1.6), 30.0, c + Vector3(1.0, -5.6, 1.6), c + Vector3(0.0, 0.0, 1.5), 32.0),
		# Wide and high from in front of the backstop (its net is not in the way): everyone
		# pours onto the field.
		Broadcast.Shot.make(2.6, Vector3(0.0, -11.5, 10.5), c + Vector3(0.0, 4.0, 0.0), 52.0, Vector3(0.0, -9.0, 8.5), c + Vector3(0.0, 1.0, 0.0), 46.0),
		# Close and low on the pile, from the first-base side.
		Broadcast.Shot.make(4.6, c + Vector3(7.0, -2.0, 1.4), c + Vector3(0.0, 0.0, 1.4), 34.0, c + Vector3(5.8, -0.6, 1.5), c + Vector3(0.0, 0.0, 1.6), 32.0),
		# The toss, from low in front, looking up.
		Broadcast.Shot.make(TOSS_FROM - 0.4, c + Vector3(-1.5, -7.5, 1.0), c + Vector3(0.0, -0.6, 2.4), 38.0, c + Vector3(-0.8, -6.2, 0.9), c + Vector3(0.0, -0.6, 2.7), 36.0),
	]


func _show_champion(t: float) -> void:
	var toss := t >= TOSS_FROM
	for i: int in scene._rush.size():
		var fig := scene._rush[i]
		if i >= plan.size():
			fig.visible = false
			continue
		var e := plan[i]
		var role: StringName = e["role"]
		var from: Vector3 = e["from"]
		var slot: Vector3 = e["slot"]
		# For the toss the men close in round the manager.
		if toss and role == &"pile":
			var off := Vector2(slot.x - MOUND.x, slot.y - MOUND.y)
			var ring := (MOUND + Vector3(0.0, -0.6, 0.0)) + Vector3(off.normalized().x, off.normalized().y, 0.0) * (0.75 if i % 2 == 0 else 1.25)
			slot = slot.lerp(ring, smoothstep(TOSS_FROM, TOSS_FROM + 0.6, t))
		var delay: float = e["delay"]
		var run_time := maxf(Vector2(slot.x - from.x, slot.y - from.y).length() / float(e["speed"]), 0.01)
		var u := clampf((t - delay) / run_time, 0.0, 1.0)
		var at := from.lerp(slot, u)
		var face: Vector3 = e["face"]
		var pose := PuppetClips.standing()
		var moving := false
		var height := 0.0
		if role == &"pitcher":
			# Arms up on the mound; the catcher reaches him and they jump together.
			pose = PuppetClips.hold(2.05, 0.5, 0.15)
			height = 0.3 * maxf(sin((t - 0.6) * 7.0), 0.0) if t > 0.6 and not toss else 0.0
			if toss:
				pose = PuppetClips.hold(1.95, 0.3, 0.25)
		elif role == &"manager":
			if t < delay:
				pose = PuppetClips.standing()
			elif u < 1.0:
				pose = PuppetClips.run_at((t - delay) * 2.6, 0.6)
				moving = true
				face = slot
			elif toss:
				# On his back on their hands, up and down three times, across the camera's view
				# (FieldScenes.champion_shots' last), arms and legs flung out.
				var k := fmod(t - TOSS_FROM, TOSS_EVERY) / TOSS_EVERY
				var lift := TOSS_HEIGHT * sin(k * PI) if t < TOSS_FROM + TOSS_EVERY * 3.0 else 0.0
				var yaw := MatchScene._yaw_toward(Vector2(at.x, at.y), Vector2(at.x + 1.0, at.y))
				fig.visible = true
				# (The figure's feet are its origin: lying, its middle is 0.9 m along its facing.)
				fig.position = Field.to_world(Vector3(at.x, at.y, Field.ground_height(at.x, at.y) + TOSS_REST + lift)) - Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, 0.9)
				fig.rotation = Vector3(PI / 2.0, yaw, 0.0)
				fig.apply(PuppetClips.tossed(t, k))
				continue
			else:
				pose = PuppetClips.wave(t)
		else:
			if t < delay:
				pose = PuppetClips.standing()
			elif u < 1.0:
				pose = PuppetClips.run_at((t - delay) * 3.2, 1.0)
				moving = true
				face = slot
			elif toss:
				# Hands up under him, rising and falling with each toss.
				var k := fmod(t - TOSS_FROM, TOSS_EVERY) / TOSS_EVERY
				pose = PuppetClips.hold(1.75 + 0.35 * sin(k * PI), 0.35, 0.3)
				face = MOUND + Vector3(0.0, -0.6, 0.0)
			else:
				# Jumping in the ring, arms up, a fist now and then.
				height = 0.28 * maxf(sin(t * 6.0 + i * 1.3), 0.0)
				pose = PuppetClips.hold(2.0, 0.45, 0.15) if fmod(t * 0.9 + i * 0.31, 1.6) < 1.1 else PuppetClips.fist_pump()
				face = MOUND
		fig.visible = true
		# (On the mound's slope, not in it: it stands ten inches high at the rubber.)
		fig.position = Field.to_world(Vector3(at.x, at.y, height + Field.ground_height(at.x, at.y)))
		var yaw := MatchScene._yaw_toward(Vector2(at.x, at.y), Vector2(face.x, face.y)) if Vector2(face.x - at.x, face.y - at.y).length() > 0.05 else fig.rotation.y
		fig.rotation = Vector3(0.0, yaw, 0.0)
		_apply(fig, pose, moving)
	# The umpires walk off.
	scene.umpire.visible = t < 2.0


# --- A pitching change (the user, 2026-12-04: "교체 씬도 없어서 너무 심심해") ---
# As a KBO broadcast shows one, and as the console games bring a reliever in: the manager walks
# out of his dugout to the mound, where his pitcher waits for him and then walks off; the
# reliever runs in from the bullpen, the camera behind him (his name and number on his back);
# and he comes up onto the mound to the manager and the catcher from in front, his card up as
# he gets there. Everyone on the move in recorded steps, standing in a recorded stance.

const CHANGE_LENGTH := 9.0
## When the cut goes to the reliever running in, and to the mound as he comes up to it.
const CHANGE_JOG_AT := 2.8
const CHANGE_MOUND_AT := 5.6
## When his card comes up (BroadcastHud).
const CHANGE_CARD_AT := 6.4
## The manager's walk out (m/s; from this far from the mound), the reliever's run, the pitcher
## going off.
const MANAGER_WALK := 1.35
const MANAGER_FROM := 4.6
const RELIEVER_RUN := 5.0
const OFF_WALK := 1.5
## The last stretch onto the mound after the cut: this long (m), over this long (s), slowing.
const APPROACH := 7.0
const APPROACH_TIME := 2.4
## When the pitcher sets off for the dugout, and when the manager goes back.
const OFF_AT := 3.1
const MANAGER_BACK_AT := 8.2
## Getting going and pulling up (s), as a man walks: setting off at full pace and stopping dead,
## each figure's steps turned into a stand in a frame (the user, 2026-12-05: "선수 교체에서
## 선수들 모션도 다 이상해").
const SET_OFF := 0.5
## How fast a man stood on the mound turns to look (rad/s); one walking turns as the scene's
## figures do (MatchScene.TURN_RATE).
const LOOK_TURN := 4.0
## A change of what a figure does (walking, standing) eased over this long (s).
const CHANGE_EASE := 0.3

var _change_gate := Vector2.ZERO
var _change_dir := Vector2.ZERO
var _change_to_dug := Vector2.ZERO
var _change_spot := Vector2.ZERO
var _change_doing: Dictionary[Puppet, StringName] = {}


func plan_change(side: int, out_id: String, in_id: String) -> void:
	var g := scene.game
	var team := g.teams[side]
	var reliever := team.player(in_id)
	if reliever == null or scene.park == null:
		kind = &""
		return
	kind = &"change"
	plan.clear()
	_applauded = false
	_change_doing.clear()
	_change_spot = Vector2(0.0, Field.RUBBER_Y - 0.5)
	var dug := scene._dugout(side)
	_change_to_dug = (Vector2(dug.x, dug.y) - _change_spot).normalized()
	var gate := _bullpen_gate(side)
	_change_gate = Vector2(gate.x, gate.y)
	_change_dir = (_change_spot - _change_gate).normalized()
	var spot := Vector3(_change_spot.x, _change_spot.y, 0.0)
	_add(side, reliever, gate, spot, 0.0, &"reliever", RELIEVER_RUN, spot)
	_add(side, team.player(out_id), spot, dug, 0.0, &"leaving", OFF_WALK, dug)
	var catcher_id := team.fielder_at(Position.Kind.C)
	_add(side, team.player(catcher_id), Vector3(0.0, 12.0, 0.0), spot + _flat(-_change_to_dug * 1.0 + Vector2(0.0, -0.35)), 0.0, &"catcher", 1.4, spot)
	# The manager in the club's jacket (as for a title won).
	var style := UniformStyle.for_team(scene.club(side), side == 1)
	var boss := Player.new()
	boss.id = "manager_%s" % team.team_id
	boss.name = "감독"
	plan.append({"side": side, "player": boss, "from": spot + _flat(_change_to_dug * MANAGER_FROM), "slot": spot + _flat(_change_to_dug * 0.95 + Vector2(0.0, -0.3)),
		"delay": 0.0, "role": &"manager", "speed": MANAGER_WALK, "face": spot,
		"style": UniformStyle.make(style.cap.darkened(0.2), Color(0.12, 0.13, 0.16), style.cap, style.cap, style.cap_letter)})
	_prepare_figures()
	for i: int in plan.size():
		var fig := scene._rush[i]
		var role: StringName = plan[i]["role"]
		var p: Player = plan[i]["player"]
		fig.show_glove = role != &"manager"
		fig.left_grip = Puppet.Grip.GLOVE if role != &"manager" else Puppet.Grip.RELAXED
		var model := fig as SkinnedPuppet
		if model != null and role != &"manager":
			model.glove_kind = &"mitt" if role == &"catcher" else &"glove"
		if role == &"catcher":
			# Out to the mound in his gear.
			fig.headgear = &"none"
			fig.gear = SkinnedPuppet.CATCHER_GEAR.duplicate()
		# A left-hander's glove is on his right hand: drawn as his mirror image, as on the mound.
		fig.scale.x = -1.0 if role in [&"reliever", &"leaving"] and p.throws == &"L" else 1.0


func _flat(v: Vector2) -> Vector3:
	return Vector3(v.x, v.y, 0.0)


## Where a side's reliever comes onto the field: the gate in the fence by its bullpen, or the
## bullpen's own mound when it is out in foul ground along the line.
func _bullpen_gate(side: int) -> Vector3:
	var spot := scene._bullpen_spot(side, 0)
	var az := 35.0 * (1.0 if side == GameState.HOME else -1.0)
	if not spot.is_empty():
		var c: Vector2 = spot[0]
		az = rad_to_deg(atan2(c.x, c.y))
		if c.length() < scene.park.collision.boundary_distance(az) - 1.0:
			return Vector3(c.x, c.y, 0.0)
	return StadiumBuilder.at_az(az, scene.park.collision.boundary_distance(az) - 2.0, 0.0)


## Where the reliever is at `t`: [at, moving, facing point].
func _reliever_at(t: float) -> Array:
	if t < CHANGE_MOUND_AT:
		var run := maxf(t - CHANGE_JOG_AT, 0.0)
		var at := _change_gate + _change_dir * RELIEVER_RUN * run
		return [at, t >= CHANGE_JOG_AT, at + _change_dir * 5.0]
	var from := _change_spot - _change_dir * APPROACH
	var u := clampf((t - CHANGE_MOUND_AT) / APPROACH_TIME, 0.0, 1.0)
	var at := from.lerp(_change_spot, 1.0 - (1.0 - u) * (1.0 - u))
	var facing := at + _change_dir * 5.0 if u < 1.0 else _change_spot + _change_to_dug + Vector2(0.0, -1.0)
	return [at, u < 1.0, facing]


func change_shots() -> Array[Broadcast.Shot]:
	var m := Vector3(_change_spot.x, _change_spot.y, 0.0)
	var dug := _flat(_change_to_dug)
	var r0: Vector2 = _reliever_at(CHANGE_JOG_AT)[0]
	var r1: Vector2 = _reliever_at(CHANGE_MOUND_AT - 0.01)[0]
	var back := _flat(-_change_dir)
	var ahead := _flat(_change_dir)
	var toward_plate := Vector3(_change_dir.x * 0.3, -1.0, 0.0).normalized()
	var side := Vector3(-toward_plate.y, toward_plate.x, 0.0) * (1.0 if _change_dir.x > 0.0 else -1.0)
	var behind := Vector3(-_change_to_dug.x * 0.25, 1.0, 0.0).normalized()
	return [
		# The manager on his way out and the catcher coming up, from behind the mound (the
		# second-base side, a little high): his pitcher's back to us, both of them coming at him.
		Broadcast.Shot.make(0.0, m + behind * 9.5 + Vector3(0.0, 0.0, 3.0), m + dug * 2.6 + Vector3(0.0, -2.0, 0.9), 40.0,
			m + behind * 8.5 + Vector3(0.0, 0.0, 2.8), m + dug * 1.2 + Vector3(0.0, -1.5, 1.0), 36.0),
		# The reliever running in, from behind him.
		Broadcast.Shot.make(CHANGE_JOG_AT, _flat(r0) + back * 5.0 + Vector3(0.0, 0.0, 2.0), _flat(r0) + ahead * 8.0 + Vector3(0.0, 0.0, 1.1), 36.0,
			_flat(r1) + back * 5.0 + Vector3(0.0, 0.0, 2.0), _flat(r1) + ahead * 8.0 + Vector3(0.0, 0.0, 1.1), 36.0),
		# Onto the mound, from in front of it toward the plate, a little to his side.
		Broadcast.Shot.make(CHANGE_MOUND_AT, m + toward_plate * 9.5 + side * 2.0 + Vector3(0.0, 0.0, 1.5), m + Vector3(0.0, 0.6, 1.3), 34.0,
			m + toward_plate * 8.0 + side * 1.6 + Vector3(0.0, 0.0, 1.5), m + Vector3(0.0, 0.2, 1.35), 30.0),
	]


## How far (m) a man has gone `t` s after setting off on a walk of `length` m at `speed` m/s,
## getting going over SET_OFF s and pulling up over the same at the end.
static func walked(t: float, length: float, speed: float) -> float:
	if t <= 0.0 or length <= 0.0:
		return 0.0
	var a := speed / SET_OFF
	var ramp := 0.5 * speed * SET_OFF
	if length < 2.0 * ramp:
		var top := sqrt(length * a)
		var half := top / a
		if t < half:
			return 0.5 * a * t * t
		var t2 := minf(t - half, half)
		return length * 0.5 + top * t2 - 0.5 * a * t2 * t2
	var cruise := (length - 2.0 * ramp) / speed
	if t < SET_OFF:
		return 0.5 * a * t * t
	if t < SET_OFF + cruise:
		return ramp + speed * (t - SET_OFF)
	var t3 := minf(t - SET_OFF - cruise, SET_OFF)
	return ramp + speed * cruise + speed * t3 - 0.5 * a * t3 * t3


## A point `d` m along a path of points, and the way it goes there.
static func along(points: Array[Vector2], d: float) -> Array:
	var left := d
	for i: int in points.size() - 1:
		var leg := points[i + 1] - points[i]
		if left <= leg.length() or i == points.size() - 2:
			var u := clampf(left / maxf(leg.length(), 0.001), 0.0, 1.0)
			return [points[i].lerp(points[i + 1], u), leg.normalized()]
		left -= leg.length()
	return [points[-1], Vector2(0.0, 1.0)]


static func path_length(points: Array[Vector2]) -> float:
	var total := 0.0
	for i: int in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	return total


func _show_change(t: float) -> void:
	var lib := GestureMotion.shared()
	var side := Vector2(-_change_to_dug.y, _change_to_dug.x)
	for i: int in scene._rush.size():
		var fig := scene._rush[i]
		if i >= plan.size():
			fig.visible = false
			continue
		var e := plan[i]
		var role: StringName = e["role"]
		var at := Vector2.ZERO
		var moving := false
		var face := Vector2.ZERO
		fig.visible = true
		match role:
			&"reliever":
				var r := _reliever_at(t)
				at = r[0]
				moving = r[1]
				face = r[2]
				# (Not seen till the cut to him.)
				fig.visible = t >= CHANGE_JOG_AT
			&"leaving":
				# Off round the manager's side to the dugout (he had stepped 0.7 m sideways in a
				# frame as he set off).
				var way: Array[Vector2] = [_change_spot, _change_spot + side * 0.8 + _change_to_dug * 1.2, _change_spot + side * 0.8 + _change_to_dug * 14.0]
				var gone := walked(t - OFF_AT, path_length(way), OFF_WALK)
				var spot: Array = along(way, gone)
				at = spot[0]
				moving = t > OFF_AT and gone < path_length(way) - 0.01
				face = at + (spot[1] as Vector2) * 3.0 if t > OFF_AT else _change_spot + _change_to_dug * 3.0
			&"manager":
				var from: Vector3 = e["from"]
				var slot: Vector3 = e["slot"]
				var out: Array[Vector2] = [Vector2(from.x, from.y), Vector2(slot.x, slot.y)]
				var gone := walked(t, path_length(out), MANAGER_WALK)
				var spot: Array = along(out, gone)
				at = spot[0]
				moving = gone < path_length(out) - 0.01
				face = at + (spot[1] as Vector2) * 3.0
				if not moving:
					# Looking out to where the reliever comes from, then at him.
					face = _change_spot - _change_dir * 6.0 if t < CHANGE_MOUND_AT + APPROACH_TIME * 0.7 else _reliever_at(t)[0]
				if t >= MANAGER_BACK_AT:
					var back: Array[Vector2] = [Vector2(slot.x, slot.y), Vector2(slot.x, slot.y) + _change_to_dug * 12.0]
					var off := walked(t - MANAGER_BACK_AT, 12.0, MANAGER_WALK)
					at = along(back, off)[0]
					moving = true
					face = at + _change_to_dug * 3.0
			_:
				var from: Vector3 = e["from"]
				var slot: Vector3 = e["slot"]
				var way: Array[Vector2] = [Vector2(from.x, from.y), Vector2(slot.x, slot.y)]
				var gone := walked(t, path_length(way), float(e["speed"]))
				var spot: Array = along(way, gone)
				at = spot[0]
				moving = gone < path_length(way) - 0.01
				face = at + (spot[1] as Vector2) * 3.0 if moving else _change_spot
		fig.position = Field.to_world(Vector3(at.x, at.y, Field.ground_height(at.x, at.y)))
		fig.frame_time = scene._frame_time
		if face.distance_to(at) > 0.05:
			var yaw := MatchScene._yaw_toward(at, face)
			if _change_doing.has(fig):
				scene._turn(fig, yaw, MatchScene.TURN_RATE if moving else LOOK_TURN)
			else:
				fig.rotation = Vector3(0.0, yaw, 0.0)
		var doing := &"stand"
		if moving and scene.move_recorded(fig, at):
			doing = &"walk"
		elif lib != null and lib.has(MatchScene.stand_clip()):
			fig.apply_joints(lib.frame(MatchScene.stand_clip(), t + float(i) * 0.37), lib.clips[MatchScene.stand_clip()])
		else:
			fig.apply(PuppetClips.standing())
		# (From his steps into his stance and back, eased: it was a jump between two poses.)
		if _change_doing.get(fig, &"") != doing:
			if _change_doing.has(fig):
				fig.ease_from_shown(CHANGE_EASE)
			_change_doing[fig] = doing
		fig.ease_step(scene._frame_time)
	if t >= OFF_AT and not _applauded:
		# The crowd for the man going off.
		_applauded = true
		if scene.sound != null:
			scene.sound._crowd_one("crowd/clap", -6.0)


# --- Shared ---


## A figure posed, or on the move with recorded steps (MatchScene.move_recorded: the user,
## 2026-12-01, "take out the made-up motions"); `pose` when the local pack has none.
func _apply(fig: Puppet, pose: PuppetPose, moving: bool) -> void:
	if moving:
		var at := Field.to_field(fig.position)
		if scene.move_recorded(fig, Vector2(at.x, at.y)):
			return
	fig.apply(pose)


## The scene's figures at `t` seconds (the game's own cast hidden), or all put back (t < 0).
func show(t: float) -> void:
	if t < 0.0:
		_restore()
		return
	if _hidden.is_empty():
		_hide_cast()
	if kind == &"brawl":
		_show_brawl(t)
	elif kind == &"medical":
		_show_medical(t)
	elif kind == &"champion":
		_show_champion(t)
	elif kind == &"farewell":
		_show_farewell(t)
	elif kind == &"change":
		_show_change(t)


## The game's own figures in the scene, posed after the duel has posed them for the frame (its
## crouches were put back over the scene's poses every frame: the plate umpire crouched in his
## stance inside the brawl, the catcher in his beside the man down; film, 2026-12-05).
func late(t: float) -> void:
	if t < 0.0:
		return
	if kind == &"brawl":
		# The plate umpire walks out between them and stands at the edge of it, facing it.
		var ump_from := Vector3(0.3 if scene.settings.bats_left else -0.3, -2.3, 0.0)
		var ump_to := Vector3(BRAWL_AT.x + 1.3, BRAWL_AT.y - 0.4, 0.0)
		_walk_and_stand(scene.umpire, ump_from, ump_to, Vector2(BRAWL_AT.x, BRAWL_AT.y), t - UMPIRE_OUT, 0.0, 3.2)
	elif kind == &"medical":
		# The catcher up out of his crouch (a half step: a full one had him over the man's legs)
		# and the umpire by him, watching (the trainer kneels at him).
		var toward := Vector2(_down.x, _down.y + 1.0).normalized()
		var c := Vector3(0.0, -1.0, 0.0)
		var u := Vector3(0.0, -2.0, 0.0)
		_walk_and_stand(scene.catcher, c, c + Vector3(toward.x, toward.y, 0.0) * 0.2, Vector2(_down.x, _down.y), t - 0.4, 0.0, 1.2)
		_walk_and_stand(scene.umpire, u, u + Vector3(toward.x, toward.y, 0.0) * 1.0, Vector2(_down.x, _down.y), t - 0.8, 0.9, 1.2)


## When the plate umpire sets off for the brawl (s into it).
const UMPIRE_OUT := 0.6


## A game figure on his way (recorded) from `from` to `to` (field) at up to `speed` m/s from
## `t` = 0, then standing there (recorded) facing `face`; `beat` shifts his standing recording
## off the others'.
func _walk_and_stand(fig: Puppet, from: Vector3, to: Vector3, face: Vector2, t: float, beat: float, speed: float) -> void:
	var length := Vector2(to.x - from.x, to.y - from.y).length()
	var gone := walked(t, length, speed)
	var at := from.lerp(to, gone / length) if length > 0.01 else to
	var walking := t > 0.0 and gone < length - 0.02
	fig.position = Field.to_world(Vector3(at.x, at.y, 0.0))
	var lib := GestureMotion.shared()
	if walking:
		fig.rotation = Vector3(0.0, MatchScene._yaw_toward(Vector2(from.x, from.y), Vector2(to.x, to.y)), 0.0)
		if scene.move_recorded(fig, Vector2(at.x, at.y)):
			return
		fig.apply(PuppetClips.walk(t * 2.0))
		return
	var yaw := MatchScene._yaw_toward(Vector2(at.x, at.y), face)
	if t <= 0.0:
		fig.rotation = Vector3(0.0, yaw, 0.0)
	else:
		fig.rotation.y += clampf(wrapf(yaw - fig.rotation.y, -PI, PI), -4.0 * scene._frame_time, 4.0 * scene._frame_time)
	if lib != null and lib.has(MatchScene.stand_clip()):
		fig.apply_joints(lib.frame(MatchScene.stand_clip(), t + beat), lib.clips[MatchScene.stand_clip()])
	else:
		fig.apply(PuppetClips.standing())


## The game's own figure `n` is stood aside for the scene now.
func hides(n: Node3D) -> bool:
	return _hidden.has(n)


func _hide_cast() -> void:
	var cast: Array[Node3D] = [scene.batter, scene.catcher, scene.pitcher]
	if kind == &"medical":
		cast = [scene.batter]
	elif kind == &"change":
		# (The batter waits by the plate, the fielders where they stand.)
		cast = [scene.catcher, scene.pitcher]
	else:
		for kind_on: Position.Kind in scene.fielders:
			cast.append(scene.fielders[kind_on])
		for r: Puppet in scene.runner_puppets:
			cast.append(r)
	for n: Node3D in cast:
		if n != null and n.visible and not _hidden.has(n):
			n.visible = false
			_hidden.append(n)


func _restore() -> void:
	for n: Node3D in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()
	for fig: Puppet in scene._rush:
		fig.visible = false
		# (As the other scenes have them: a pitching change's figures wore gloves, its
		# left-handers as their mirror images.)
		fig.scale.x = 1.0
		fig.show_glove = true
		fig.left_grip = Puppet.Grip.RELAXED
		fig.headgear = &"cap"
		fig.gear.clear()
	if scene.umpire != null:
		scene.umpire.visible = true
	if _stretcher != null:
		_stretcher.visible = false
	if _ambulance != null:
		_ambulance.visible = false
	if _banner != null:
		_banner.visible = false
	if kind == &"change":
		# The new man on the rubber and his catcher behind the plate for the pitch.
		scene._place_cast()
	kind = &""


# --- A retirement at his park (the user, 2026-11-23: "a ceremony at the real ballpark, as the
# KBO does it") ---
# As KBO clubs see a star off: his teammates line up along the baselines, he walks out of the
# dugout to the front of home plate, bows to the stands behind it and waves, his number goes up
# over centre field (retired, or a thank-you), and his teammates come together and toss him.

const FAREWELL_LENGTH := 23.0
## Where he stands: in front of home plate, toward the mound.
const FAREWELL_SPOT := Vector3(0.0, 4.5, 0.0)
const FAREWELL_WALK := 2.0
const FAREWELL_BOW := 8.4
const FAREWELL_WAVE := 10.2
const FAREWELL_REVEAL := 12.6
const FAREWELL_TOSS := 16.0


func plan_farewell(side: int, hero: Player, retired: bool) -> void:
	kind = &"farewell"
	plan.clear()
	var g := scene.game
	var team := g.teams[side]
	var dugout := scene._dugout(side)
	var rng := Rng.new(hash("farewell:%s" % hero.id))
	var men := 0
	for id: String in team.players:
		if id == hero.id or team.removed.has(id) or men >= 16:
			continue
		# Two lines from home plate down the baselines, facing where he will stand.
		var line := 1.0 if men % 2 == 0 else -1.0
		var d := 6.0 + float(men / 2) * 2.3
		var slot := Vector3(line * d * 0.7071, d * 0.7071, 0.0)
		var from := dugout + Vector3(rng.next_range(-2.5, 2.5), rng.next_range(-1.5, 1.5), 0.0)
		_add(side, team.players[id], from, slot, rng.next_float() * 1.2, &"line", 5.0, FAREWELL_SPOT)
		men += 1
	_add(side, hero, dugout, FAREWELL_SPOT, FAREWELL_WALK, &"hero", 3.0, FAREWELL_SPOT + Vector3(0.0, -20.0, 0.0))
	var style := UniformStyle.for_team(scene.club(side), side == 1)
	var boss := Player.new()
	boss.id = "manager_%s" % team.team_id
	boss.name = "감독"
	plan.append({"side": side, "player": boss, "from": dugout, "slot": FAREWELL_SPOT + Vector3(1.8, 0.8, 0.0), "delay": 0.4, "role": &"line", "speed": 4.0, "face": FAREWELL_SPOT,
		"style": UniformStyle.make(style.cap.darkened(0.2), Color(0.12, 0.13, 0.16), style.cap, style.cap, style.cap_letter)})
	_prepare_figures()
	# His number over centre field, beyond the wall.
	if _banner == null:
		_banner = Label3D.new()
		_banner.font = UiTheme.display(900)
		_banner.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		_banner.outline_size = 24
		_banner.outline_modulate = Color(0.05, 0.05, 0.08, 0.9)
		scene.add_child(_banner)
	var club := scene.club(side)
	# (The number alone in the sky, as a retired number hangs; the words are the broadcast's.)
	_banner.text = str(hero.number) if retired else "THANK YOU"
	_banner.font_size = 260 if retired else 150
	_banner.pixel_size = 0.06
	_banner.modulate = Color(1.0, 0.92, 0.7) if retired else Color.WHITE
	if club != null:
		_banner.outline_modulate = Color(club.primary.darkened(0.5), 0.95)
	var wall := scene.park.collision.boundary_distance(0.0) if scene.park != null else 120.0
	_banner.position = Field.to_world(Vector3(0.0, wall + 6.0, 24.0))
	_banner.visible = false


func farewell_shots() -> Array[Broadcast.Shot]:
	var spot := FAREWELL_SPOT
	var dugout := scene._dugout(GameState.HOME)
	var wall := scene.park.collision.boundary_distance(0.0) if scene.park != null else 120.0
	var banner := Vector3(0.0, wall + 6.0, 22.0)
	var walk_mid := (dugout + spot) * 0.5
	return [
		# The park from high over the first-base side, coming down: the lines forming.
		Broadcast.Shot.make(0.0, Vector3(55.0, 30.0, 42.0), Vector3(0.0, 8.0, 0.0), 50.0, Vector3(34.0, 14.0, 22.0), Vector3(0.0, 4.0, 0.0), 46.0),
		# Out of the dugout and down the line of his teammates.
		Broadcast.Shot.make(FAREWELL_WALK + 1.2, spot + Vector3(0.0, 9.0, 1.7), walk_mid + Vector3(0.0, 0.0, 1.4), 46.0, spot + Vector3(0.0, 7.0, 1.6), spot + Vector3(0.0, -1.0, 1.4), 40.0),
		# Close in front of him as he bows and waves to the stands.
		Broadcast.Shot.make(FAREWELL_BOW - 0.6, spot + Vector3(0.6, -4.6, 1.55), spot + Vector3(0.0, 0.0, 1.45), 32.0, spot + Vector3(0.3, -3.8, 1.55), spot + Vector3(0.0, 0.0, 1.5), 28.0),
		# Over his shoulder to centre field: his number goes up.
		Broadcast.Shot.make(FAREWELL_REVEAL - 0.3, spot + Vector3(1.2, -3.0, 2.1), banner, 44.0, spot + Vector3(0.6, -2.4, 2.2), banner, 26.0),
		# Tossed by his teammates, from low in front.
		Broadcast.Shot.make(FAREWELL_TOSS - 0.3, spot + Vector3(-1.5, -7.5, 1.0), spot + Vector3(0.0, 0.0, 2.4), 38.0, spot + Vector3(-0.8, -6.2, 0.9), spot + Vector3(0.0, 0.0, 2.7), 36.0),
		# From out by second base back to home plate and the full stands behind it.
		Broadcast.Shot.make(FAREWELL_LENGTH - 3.4, Vector3(0.0, 40.0, 9.0), spot + Vector3(0.0, -6.0, 3.0), 50.0, Vector3(0.0, 46.0, 12.0), spot + Vector3(0.0, -14.0, 6.0), 56.0),
	]


func _show_farewell(t: float) -> void:
	var toss := t >= FAREWELL_TOSS
	var hero_at := FAREWELL_SPOT
	for i: int in scene._rush.size():
		var fig := scene._rush[i]
		if i >= plan.size():
			fig.visible = false
			continue
		var e := plan[i]
		var role: StringName = e["role"]
		var from: Vector3 = e["from"]
		var slot: Vector3 = e["slot"]
		var delay: float = e["delay"]
		var speed: float = e["speed"]
		if toss and role == &"line":
			# The lines break and come round him.
			var off := Vector2(slot.x - FAREWELL_SPOT.x, slot.y - FAREWELL_SPOT.y).normalized()
			from = slot
			slot = FAREWELL_SPOT + Vector3(off.x, off.y, 0.0) * (0.75 if i % 2 == 0 else 1.25)
			delay = FAREWELL_TOSS - 0.8
			speed = 6.0
		var run_time := maxf(Vector2(slot.x - from.x, slot.y - from.y).length() / speed, 0.01)
		var u := clampf((t - delay) / run_time, 0.0, 1.0)
		var at := from.lerp(slot, u)
		var face: Vector3 = e["face"]
		var pose := PuppetClips.standing()
		var moving := false
		if role == &"hero":
			if t < delay:
				pose = PuppetClips.standing()
			elif u < 1.0:
				pose = PuppetClips.run_at((t - delay) * 1.8, 0.35)
				moving = true
				face = slot
			elif toss:
				# On his back on their hands, up and down three times.
				var k := fmod(t - FAREWELL_TOSS, TOSS_EVERY) / TOSS_EVERY
				var lift := TOSS_HEIGHT * sin(k * PI) if t < FAREWELL_TOSS + TOSS_EVERY * 3.0 else 0.0
				var yaw := MatchScene._yaw_toward(Vector2(at.x, at.y), Vector2(at.x + 1.0, at.y))
				fig.visible = true
				fig.position = Field.to_world(Vector3(at.x, at.y, Field.ground_height(at.x, at.y) + TOSS_REST + lift)) - Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, 0.9)
				fig.rotation = Vector3(PI / 2.0, yaw, 0.0)
				fig.apply(PuppetClips.tossed(t, k))
				continue
			elif t < FAREWELL_BOW:
				pose = PuppetClips.wave(t)
			elif t < FAREWELL_WAVE:
				# A deep bow to the stands, held.
				var k := smoothstep(FAREWELL_BOW, FAREWELL_BOW + 0.5, t) * (1.0 - smoothstep(FAREWELL_WAVE - 0.5, FAREWELL_WAVE, t))
				pose = PuppetClips.bow(k)
			elif t < FAREWELL_REVEAL:
				pose = PuppetClips.wave(t)
			else:
				# He turns to centre field to see his number go up, and raises his arms.
				face = Vector3(0.0, 100.0, 0.0)
				pose = PuppetClips.hold(1.95, 0.5, 0.15) if t > FAREWELL_REVEAL + 1.2 else PuppetClips.standing()
			hero_at = at
		else:
			if t < delay:
				pose = PuppetClips.standing()
			elif u < 1.0:
				pose = PuppetClips.run_at((t - delay) * 3.0, 0.8)
				moving = true
				face = slot
			elif toss:
				var k := fmod(t - FAREWELL_TOSS, TOSS_EVERY) / TOSS_EVERY
				pose = PuppetClips.hold(1.75 + 0.35 * sin(k * PI), 0.35, 0.3)
				face = FAREWELL_SPOT
			else:
				# Applauding him: hands together at the chest, again and again.
				pose = PuppetClips.hold(1.3, 0.06 + 0.1 * absf(sin(t * 8.0 + i)), 0.3)
				face = hero_at
		fig.visible = true
		fig.position = Field.to_world(Vector3(at.x, at.y, Field.ground_height(at.x, at.y)))
		var turn := MatchScene._yaw_toward(Vector2(at.x, at.y), Vector2(face.x, face.y)) if Vector2(face.x - at.x, face.y - at.y).length() > 0.05 else fig.rotation.y
		fig.rotation = Vector3(0.0, turn, 0.0)
		_apply(fig, pose, moving)
	scene.umpire.visible = false
	if _banner != null:
		var r := clampf((t - FAREWELL_REVEAL) / 0.8, 0.0, 1.0)
		_banner.visible = r > 0.0
		_banner.modulate.a = r
		_banner.scale = Vector3.ONE * lerpf(0.6, 1.0, 1.0 - pow(1.0 - r, 3.0))
