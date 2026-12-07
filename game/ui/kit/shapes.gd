class_name Shapes
extends RefCounted
## Plates as polygons (from the home's shape study, 2026-12-07): a parallelogram as broadcast
## graphics lean, corners cut, a home plate pointing down, a diamond, a plate with pointed ends,
## a rounded card and a pill. Each is a point list in a rectangle; fill() lays a top-to-bottom
## gradient in it, edge() traces it smooth.


## The shape named in rectangle r. `k` is its one measure: the lean of a slant (px, the top to the
## right of the bottom; negative the other way), the cut of the corners, the depth of a home
## plate's point or a plate's ends, the radius of a rounded card.
static func points(kind: StringName, r: Rect2, k: float = 0.0) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	match kind:
		&"slant":
			# The left edge upright, the right one leaning (a plate set against the screen's edge).
			return PackedVector2Array([a, Vector2(b.x, a.y), Vector2(b.x - k, b.y), Vector2(a.x, b.y)])
		&"lean":
			# Both edges leaning.
			var h := absf(k)
			if k >= 0.0:
				return PackedVector2Array([Vector2(a.x + h, a.y), Vector2(b.x, a.y), Vector2(b.x - h, b.y), Vector2(a.x, b.y)])
			return PackedVector2Array([a, Vector2(b.x - h, a.y), b, Vector2(a.x + h, b.y)])
		&"cut":
			return PackedVector2Array([Vector2(a.x + k, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y - k), Vector2(b.x - k, b.y), Vector2(a.x, b.y), Vector2(a.x, a.y + k)])
		&"plate":
			# Home plate, its point down.
			var mid := (a.x + b.x) * 0.5
			return PackedVector2Array([a, Vector2(b.x, a.y), Vector2(b.x, b.y - k), Vector2(mid, b.y), Vector2(a.x, b.y - k)])
		&"diamond":
			var c := r.get_center()
			return PackedVector2Array([Vector2(c.x, a.y), Vector2(b.x, c.y), Vector2(c.x, b.y), Vector2(a.x, c.y)])
		&"pointed":
			# Pointed at both ends (a base path's marker).
			var y := (a.y + b.y) * 0.5
			return PackedVector2Array([Vector2(a.x + k, a.y), Vector2(b.x - k, a.y), Vector2(b.x, y), Vector2(b.x - k, b.y), Vector2(a.x + k, b.y), Vector2(a.x, y)])
		&"round", &"pill":
			var rad := minf(r.size.y * 0.5, r.size.x * 0.5) if kind == &"pill" else minf(k, minf(r.size.x, r.size.y) * 0.5)
			return _rounded(r, rad)
	return PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])


static func _rounded(r: Rect2, rad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if rad <= 0.5:
		return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var steps := 8
	var centres := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad), Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	var starts := [-PI * 0.5, 0.0, PI * 0.5, PI]
	for i: int in 4:
		for s: int in steps + 1:
			var ang: float = starts[i] + PI * 0.5 * s / steps
			out.append((centres[i] as Vector2) + Vector2(cos(ang), sin(ang)) * rad)
	return out


## The shape filled, `top` at its top running to `bottom` at its foot.
static func fill(ci: CanvasItem, pts: PackedVector2Array, top: Color, bottom: Color) -> void:
	if pts.size() < 3:
		return
	var y0 := INF
	var y1 := -INF
	for p: Vector2 in pts:
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	var colours := PackedColorArray()
	for p: Vector2 in pts:
		colours.append(top.lerp(bottom, clampf((p.y - y0) / maxf(y1 - y0, 1.0), 0.0, 1.0)))
	ci.draw_polygon(pts, colours)
	# (A polygon's own edge is not smoothed: a thin smoothed line of its colour round it.)
	var ring := pts.duplicate()
	ring.append(pts[0])
	var ring_colours := colours.duplicate()
	ring_colours.append(colours[0])
	ci.draw_polyline_colors(ring, ring_colours, 1.2, true)


## Its outline, smoothed.
static func edge(ci: CanvasItem, pts: PackedVector2Array, colour: Color, width: float = 1.5) -> void:
	if pts.size() < 2 or colour.a <= 0.0:
		return
	var ring := pts.duplicate()
	ring.append(pts[0])
	ci.draw_polyline(ring, colour, width, true)


## A soft shadow under it (the shape again, dark, a little down and wider, in a few layers).
static func shadow(ci: CanvasItem, pts: PackedVector2Array, strength: float = 0.4, drop: float = 6.0) -> void:
	if strength <= 0.0:
		return
	var c := _centre(pts)
	for i: int in 3:
		var grow := 1.0 + 0.012 * (i + 1)
		var moved := PackedVector2Array()
		for p: Vector2 in pts:
			moved.append(c + (p - c) * grow + Vector2(0.0, drop * (i + 1) / 3.0))
		ci.draw_colored_polygon(moved, Color(0.0, 0.0, 0.0, strength * 0.22))






## The shape drawn `by` px inside itself (a light line inside its edge).
static func inside(pts: PackedVector2Array, by: float) -> PackedVector2Array:
	var c := _centre(pts)
	var box := bounds(pts)
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		var d := p - c
		out.append(c + Vector2(d.x * (1.0 - by * 2.0 / maxf(box.size.x, 1.0)), d.y * (1.0 - by * 2.0 / maxf(box.size.y, 1.0))))
	return out


static func bounds(pts: PackedVector2Array) -> Rect2:
	var box := Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		box = box.expand(p)
	return box


static func _centre(pts: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p: Vector2 in pts:
		c += p
	return c / maxf(pts.size(), 1.0)
