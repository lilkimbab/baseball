class_name ShapeButton
extends Button
## A screen's main action drawn as one of Shapes' polygons (from the home's shape study, 2026-12-07):
## a slant, a home plate, a pill. Its words in the heading face, a mark at its end; under the
## pointer it lifts and brightens, pressed it sinks, with the focus a light line round it.

var kind: StringName = &"lean"
var k := 0.0
var top := Color(0.95, 0.19, 0.22)
var bottom := Color(0.72, 0.07, 0.11)
var ink := Color.WHITE
var mark := "play"
## The mark in a circle of the ink (the pill's), or bare.
var mark_round := false
## The mark's colour (the ink's when unset).
var mark_colour := Color(0, 0, 0, 0)
## The words' face (the heading face's heaviest when unset).
var face_font: Font
var _face: Control
var _lift := 0.0
var _press := 0.0


static func make(words: String, action: Callable, shape: StringName, measure: float, width: float, height: float = 78.0, font_size: int = 30) -> ShapeButton:
	var b := ShapeButton.new()
	b.text = words
	b.kind = shape
	b.k = measure
	b.custom_minimum_size = Vector2(width, height)
	b.add_theme_font_size_override("font_size", font_size)
	if action.is_valid():
		b.pressed.connect(action)
	return b


func _init() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _ready() -> void:
	# The words in the plate's body (a home plate's above its point), clear of the mark.
	var clear := StyleBoxEmpty.new()
	var has_mark := mark != ""
	clear.content_margin_left = 22.0 + (k * 0.5 if kind == &"lean" else 0.0)
	clear.content_margin_right = (62.0 if has_mark and kind != &"plate" else 22.0) + _end_lean()
	clear.content_margin_bottom = k if kind == &"plate" else 0.0
	for state: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, clear)
	add_theme_font_override("font", face_font if face_font != null else UiTheme.display(800))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		add_theme_color_override(state, ink)
	_face = Control.new()
	_face.show_behind_parent = true
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_face)
	add_child(_face)
	resized.connect(func() -> void: pivot_offset = size * 0.5)


func _process(delta: float) -> void:
	var lit := not disabled and (is_hovered() or has_focus())
	_lift = move_toward(_lift, 1.0 if lit else 0.0, delta / 0.12)
	_press = move_toward(_press, 1.0 if is_pressed() and not disabled else 0.0, delta / 0.06)
	scale = Vector2.ONE * (1.0 - 0.03 * _press)
	_face.queue_redraw()


func _draw_face() -> void:
	var r := Rect2(Vector2(0.0, -3.0 * _lift), size)
	var pts := Shapes.points(kind, r, k)
	Shapes.shadow(_face, pts, 0.45 + 0.15 * _lift, 6.0)
	var t := top.lightened(0.12 * _lift)
	var b := bottom.lightened(0.1 * _lift)
	if disabled:
		t = Color(0.35, 0.33, 0.33)
		b = Color(0.27, 0.25, 0.25)
	Shapes.fill(_face, pts, t, b)
	# A light line inside the top: the plate is glossed.
	var shine := Shapes.inside(pts, 2.0)
	var box := Shapes.bounds(shine)
	var colours := PackedColorArray()
	for p: Vector2 in shine:
		colours.append(Color(1.0, 1.0, 1.0, (0.35 + 0.25 * _lift) * (1.0 - smoothstep(0.0, 0.45, (p.y - box.position.y) / maxf(box.size.y, 1.0)))))
	shine.append(shine[0])
	colours.append(colours[0])
	_face.draw_polyline_colors(shine, colours, 1.5, true)
	if has_focus() or _lift > 0.01:
		var ring := PackedVector2Array()
		var c := r.get_center()
		for p: Vector2 in pts:
			ring.append(c + (p - c) * Vector2(1.0 + 10.0 / r.size.x, 1.0 + 10.0 / r.size.y))
		Shapes.edge(_face, ring, Color(1.0, 1.0, 1.0, 0.85 * maxf(_lift, 1.0 if has_focus() else 0.0)), 2.0)
	var icon := UiTheme.icon(mark) if mark != "" else null
	if icon != null:
		var s := 28.0
		var at := Vector2(r.end.x - s - 26.0 - _end_lean(), r.position.y + (r.size.y - s) * 0.5)
		if kind == &"plate":
			at = Vector2(r.get_center().x - s * 0.5, r.end.y - k - 2.0)
		if mark_round:
			_face.draw_circle(at + Vector2(s, s) * 0.5, s * 0.72, Color(ink, 0.95), true, -1.0, true)
			_face.draw_texture_rect(icon, Rect2(at + Vector2(3.0, 2.0), Vector2(s - 4.0, s - 4.0)), false, bottom)
		else:
			_face.draw_texture_rect(icon, Rect2(at, Vector2(s, s)), false, mark_colour if mark_colour.a > 0.0 else ink)


## How far in its right end leans at the middle of its height.
func _end_lean() -> float:
	return k * 0.5 if kind == &"lean" or kind == &"slant" else 0.0
