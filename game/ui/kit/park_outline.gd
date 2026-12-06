class_name ParkOutline
extends Control
## A ballpark seen from above, drawn from its own fence (ui2.md, 2026-12-06, as Super Mega
## Baseball 4 shows a field's size before the game): the fair ground out to the fence, home at
## the foot, the diamond, and the fence line — the stretches 4 m and higher in a warm colour, so a
## park with a tall short wall on one side reads as that park at a glance.

## Walls this high (m) or higher are drawn as high.
const HIGH_WALL := 4.0
## The bases (m): 90 feet.
const BASE := 27.43

var park: StadiumDef
var grass := Color("#2C5352")
var line := Color(UiTheme.PRINT_PAPER, 0.85)
## The colour of the high stretches (also the screens' "높은 담장").
const HIGH_COLOUR := Color("#E9A27A")

var high := HIGH_COLOUR
var dirt := Color("#C3AE86")


static func make(def: StadiumDef, side: float = 180.0) -> ParkOutline:
	var o := ParkOutline.new()
	o.park = def
	o.custom_minimum_size = Vector2(side, side)
	return o


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## A point on the field (azimuth in degrees, 0 to centre field and + toward right; metres from
## home) in field metres across and up.
static func _at(az: float, dist: float) -> Vector2:
	var a := deg_to_rad(az)
	return Vector2(sin(a), -cos(a)) * dist


func _draw() -> void:
	if park == null or park.fence_points.is_empty():
		return
	var fence := park.fence()
	var wall: Array[Vector2] = []
	var heights: Array[float] = []
	var steps := 48
	for i: int in steps + 1:
		var az := -45.0 + 90.0 * i / steps
		wall.append(_at(az, fence.distance_at(az)))
		heights.append(fence.height_at(az))
	# Fitted to the control, home at the foot.
	var lo := Vector2.ZERO
	var hi := Vector2.ZERO
	for p: Vector2 in wall:
		lo = lo.min(p)
		hi = hi.max(p)
	var pad := 6.0
	var k := minf((size.x - pad * 2.0) / (hi.x - lo.x), (size.y - pad * 2.0) / (hi.y - lo.y))
	var origin := Vector2((size.x - (hi.x - lo.x) * k) * 0.5 - lo.x * k, size.y - pad - hi.y * k)
	var to_screen := func(p: Vector2) -> Vector2: return origin + p * k
	var fair := PackedVector2Array([to_screen.call(Vector2.ZERO)])
	for p: Vector2 in wall:
		fair.append(to_screen.call(p))
	draw_colored_polygon(fair, grass)
	# The edge of the infield grass (95 ft from the pitcher's rubber) and the diamond.
	var rubber := Vector2(0.0, -18.44)
	var arc := PackedVector2Array()
	for i: int in 25:
		var a := deg_to_rad(-62.0 + 124.0 * i / 24.0)
		arc.append(to_screen.call(rubber + Vector2(sin(a), -cos(a)) * 29.0))
	draw_polyline(arc, Color(1.0, 1.0, 1.0, 0.2), 1.5, true)
	var reach := BASE + 3.0
	var diamond := PackedVector2Array([to_screen.call(Vector2(0.0, 2.0)), to_screen.call(_at(45.0, reach)), to_screen.call(_at(0.0, BASE * sqrt(2.0) + 3.0)), to_screen.call(_at(-45.0, reach))])
	draw_colored_polygon(diamond, dirt)
	# The fence, then its high stretches over it; the foul lines.
	var outline := PackedVector2Array()
	for p: Vector2 in wall:
		outline.append(to_screen.call(p))
	draw_polyline(outline, line, 2.0, true)
	for i: int in steps:
		if heights[i] >= HIGH_WALL and heights[i + 1] >= HIGH_WALL:
			draw_line(outline[i], outline[i + 1], high, 5.0, true)
	var home: Vector2 = to_screen.call(Vector2.ZERO)
	draw_line(home, outline[0], line, 1.5, true)
	draw_line(home, outline[outline.size() - 1], line, 1.5, true)
