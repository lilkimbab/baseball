class_name PitchPathView
extends Control
## Two pitches' flights drawn on the same strike zone, from the game's own flight model: from
## behind the plate as the catcher sees them (the far end small, as perspective draws it) and
## from the side, the drop from the hand to the plate. For choosing a pitch to learn: one's own
## fastball beside the new pitch, where it goes and how far it bends from it (the design review,
## 2026-12-01; the pitches themselves fitted to how real ones move, docs/03 5.3).

## Each: {"points": PackedVector3Array (field coordinates, the hand to the plate), "colour":
## Color, "label": String}.
var paths: Array[Dictionary] = []
## The movement chart's dots, each {"movement": Vector2 (cm from the spin: toward first base,
## up; PitchFlight.movement × 100), "colour": Color, "label": String, "picked": bool}.
var marks: Array[Dictionary] = []
## The movement chart's reach (cm each way from the middle).
const CHART_CM := 60.0
## The strike zone's bottom and top (m).
var zone := Vector2(0.48, 1.0)

## Where the view is from: behind the plate, at a crouching catcher's eye.
const EYE := Vector3(0.0, -2.2, 0.95)


## A pitcher's flight: `type` thrown at `height_m` over the middle of the plate from his side
## of the rubber.
static func flight(type: PitchType, throws_left: bool, height_m: float = 0.75) -> PitchFlight:
	var cfg := PhysicsConfigIO.load_default()
	var release := Vector3(0.55 if throws_left else -0.55, 16.76, 1.80)
	return PitchModel.throw_type(cfg, type, release, Vector3(0.0, Field.PLATE_FRONT_Y, height_m), throws_left)


static func points(f: PitchFlight) -> PackedVector3Array:
	return PitchModel.path(PhysicsConfigIO.load_default(), f, 0.02)


## Where a flight is when it is `metres` in front of the plate (the batter makes up his mind
## some seven metres out): its height and side.
static func at_distance(path: PackedVector3Array, metres: float) -> Vector3:
	var y := Field.PLATE_FRONT_Y + metres
	for i: int in range(1, path.size()):
		if path[i].y <= y:
			var a := path[i - 1]
			var b := path[i]
			return a.lerp(b, clampf((a.y - y) / maxf(a.y - b.y, 1e-6), 0.0, 1.0))
	return path[path.size() - 1] if not path.is_empty() else Vector3.ZERO


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.06, 0.065, 0.08, 0.9))
	var catcher := Rect2(r.position + Vector2(12.0, 12.0), Vector2(r.size.x * 0.56 - 18.0, r.size.y - 24.0))
	var side := Rect2(Vector2(catcher.end.x + 12.0, r.position.y + 12.0), Vector2(r.end.x - catcher.end.x - 24.0, r.size.y - 24.0))
	if marks.is_empty():
		_catcher_view(catcher)
	else:
		_movement_chart(catcher)
	_side_view(side)


## The movement chart pitch designers read (as TrackMan and Rapsodo draw it, seen from the
## catcher): how far the spin moves each pitch, across and up or down, every pitch of his a
## dot, the one picked large. Shapes that look alike from behind the plate are far apart here.
func _movement_chart(r: Rect2) -> void:
	draw_rect(r, Color(1, 1, 1, 0.03))
	var font := get_theme_default_font()
	draw_string(font, r.position + Vector2(8.0, 20.0), "무브먼트 (회전이 만든 움직임, 포수 시점)", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.55))
	var area := Rect2(r.position + Vector2(10.0, 30.0), r.size - Vector2(20.0, 40.0))
	var side := minf(area.size.x, area.size.y)
	var box := Rect2(area.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))
	var c := box.get_center()
	var k := side * 0.5 / CHART_CM
	for cm: float in [-40.0, -20.0, 20.0, 40.0]:
		draw_line(Vector2(c.x + cm * k, box.position.y), Vector2(c.x + cm * k, box.end.y), Color(1, 1, 1, 0.06), 1.0)
		draw_line(Vector2(box.position.x, c.y - cm * k), Vector2(box.end.x, c.y - cm * k), Color(1, 1, 1, 0.06), 1.0)
	draw_line(Vector2(c.x, box.position.y), Vector2(c.x, box.end.y), Color(1, 1, 1, 0.25), 1.0)
	draw_line(Vector2(box.position.x, c.y), Vector2(box.end.x, c.y), Color(1, 1, 1, 0.25), 1.0)
	draw_string(font, Vector2(c.x + 4.0, box.position.y + 14.0), "위로", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.4))
	draw_string(font, Vector2(c.x + 4.0, box.end.y - 4.0), "아래로", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.4))
	draw_string(font, Vector2(box.position.x + 2.0, c.y - 4.0), "3루 쪽", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.4))
	draw_string(font, Vector2(box.end.x - 44.0, c.y - 4.0), "1루 쪽", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.4))
	for m: Dictionary in marks:
		var at := Vector2(clampf((m["movement"] as Vector2).x, -CHART_CM, CHART_CM), clampf((m["movement"] as Vector2).y, -CHART_CM, CHART_CM))
		var p := Vector2(c.x + at.x * k, c.y - at.y * k)
		var colour: Color = m["colour"]
		var picked := bool(m.get("picked", false))
		draw_circle(p, 9.0 if picked else 6.0, colour)
		if picked:
			draw_arc(p, 13.0, 0.0, TAU, 24, Color.WHITE, 2.0)
		draw_string(font, p + Vector2(12.0, 5.0), str(m["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13 if picked else 12, Color(colour, 1.0) if picked else Color(1, 1, 1, 0.7))


## From behind the plate: the zone, and each flight in perspective from the hand to the plate.
func _catcher_view(r: Rect2) -> void:
	draw_rect(r, Color(1, 1, 1, 0.03))
	var font := get_theme_default_font()
	draw_string(font, r.position + Vector2(8.0, 20.0), "포수 시점", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.55))
	# Seen from the eye behind the plate: the farther, the nearer the eye's own height (the
	# hand high and small up the middle, the plate large below).
	var scale := r.size.y * 0.62 / (EYE.z - zone.x + 0.05)
	var horizon := r.position.y + r.size.y * 0.3
	var cx := r.get_center().x
	var project := func(p: Vector3) -> Vector2:
		var k := (Field.PLATE_FRONT_Y - EYE.y) / maxf(p.y - EYE.y, 0.3)
		return Vector2(cx + p.x * scale * k, horizon - (p.z - EYE.z) * scale * k)
	# The zone at the plate.
	var w := Field.PLATE_WIDTH * 0.5
	var corners := [Vector3(-w, Field.PLATE_FRONT_Y, zone.x), Vector3(w, Field.PLATE_FRONT_Y, zone.x), Vector3(w, Field.PLATE_FRONT_Y, zone.y), Vector3(-w, Field.PLATE_FRONT_Y, zone.y)]
	var pts := PackedVector2Array()
	for c: Vector3 in corners:
		pts.append(project.call(c))
	pts.append(pts[0])
	draw_polyline(pts, Color(1, 1, 1, 0.5), 2.0)
	for path: Dictionary in paths:
		var line := PackedVector2Array()
		for p: Vector3 in path["points"]:
			line.append(project.call(p))
		var colour: Color = path["colour"]
		draw_polyline(line, Color(colour, 0.9), 3.0, true)
		if not line.is_empty():
			draw_circle(line[line.size() - 1], 7.0, colour)
			draw_circle(line[0], 3.0, Color(colour, 0.7))


## From the first-base side: height against distance, the hand on the left, the plate on the right.
func _side_view(r: Rect2) -> void:
	draw_rect(r, Color(1, 1, 1, 0.03))
	var font := get_theme_default_font()
	draw_string(font, r.position + Vector2(8.0, 20.0), "옆에서 본 낙차", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.55))
	var top := 2.1
	var to_screen := func(p: Vector3) -> Vector2:
		var x := r.position.x + 10.0 + (16.9 - p.y) / 16.6 * (r.size.x - 20.0)
		var y := r.end.y - 10.0 - p.z / top * (r.size.y - 40.0)
		return Vector2(x, y)
	var a: Vector2 = to_screen.call(Vector3(0.0, Field.PLATE_FRONT_Y, zone.x))
	var b: Vector2 = to_screen.call(Vector3(0.0, Field.PLATE_FRONT_Y, zone.y))
	draw_line(a, b, Color(1, 1, 1, 0.5), 6.0)
	draw_line(to_screen.call(Vector3(0.0, 16.9, 0.0)), to_screen.call(Vector3(0.0, 0.3, 0.0)), Color(1, 1, 1, 0.15), 1.0)
	for path: Dictionary in paths:
		var line := PackedVector2Array()
		for p: Vector3 in path["points"]:
			line.append(to_screen.call(p))
		var colour: Color = path["colour"]
		draw_polyline(line, Color(colour, 0.9), 3.0, true)
		if not line.is_empty():
			draw_circle(line[line.size() - 1], 5.0, colour)
