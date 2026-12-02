class_name TicketButton
extends Button
## The way into the day's game on the home screen, as a ticket (ui.md, 2026-12-02: one light
## thing on the dark match-day poster says what to do first, and the line where a ticket is torn
## says it lets you into the park): paper (a CC0 scan, ambientCG Paper001) cut with a notch top
## and bottom where it tears, a dotted line between them, the stub to its right; dark words in
## the headline face. Under the pointer it lifts and brightens; pressed, it presses in; with
## the keyboard's focus a line goes round it.

const PAPER := preload("res://assets/materials/paper_color.jpg")
const STUB := 76.0
const NOTCH := 9.0
## The paper's colour over the scan (it is nearly white): a ticket's ivory.
const IVORY := Color(1.0, 0.95, 0.84)
const INK := Color(0.08, 0.09, 0.13)

var _face: Control
var _lift := 0.0
var _press := 0.0
## Drawn as if the pointer were on it (the capture tools never move the pointer).
var preview_lit := false


static func make(words: String, action: Callable, width: float = 340.0, stub_mark: String = "play") -> TicketButton:
	var b := TicketButton.new()
	b.text = words
	b.custom_minimum_size = Vector2(width, 78.0)
	b.set_meta(&"stub_mark", stub_mark)
	if action.is_valid():
		b.pressed.connect(action)
	return b


func _init() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	alignment = HORIZONTAL_ALIGNMENT_LEFT


func _ready() -> void:
	var margins := UiTheme.margins(30.0, 12.0, STUB + 22.0, 12.0)
	for state: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, margins)
	add_theme_font_override("font", UiTheme.display(800))
	if not has_theme_font_size_override("font_size"):
		add_theme_font_size_override("font_size", 30)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		add_theme_color_override(colour, INK)
	add_theme_color_override("font_disabled_color", Color(INK, 0.4))
	_face = Control.new()
	_face.show_behind_parent = true
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_ticket)
	add_child(_face)
	mouse_entered.connect(func() -> void:
		if not disabled:
			GameAudio.ui(Engine.get_main_loop() as SceneTree, "ui/move"))
	pressed.connect(func() -> void: GameAudio.ui(Engine.get_main_loop() as SceneTree, "ui/confirm"))
	resized.connect(func() -> void: pivot_offset = size * 0.5)


func _process(delta: float) -> void:
	var lit := not disabled and (is_hovered() or preview_lit)
	_lift = move_toward(_lift, 1.0 if lit else 0.0, delta / 0.12)
	_press = move_toward(_press, 1.0 if is_pressed() and not disabled else 0.0, delta / 0.06)
	scale = Vector2.ONE * (1.0 - 0.03 * _press)
	_face.queue_redraw()


## The ticket's outline: its rectangle with a half-round notch cut top and bottom at the tear.
func _outline(r: Rect2) -> PackedVector2Array:
	var tear := r.end.x - STUB
	var points := PackedVector2Array([r.position, Vector2(tear - NOTCH, r.position.y)])
	for i: int in 9:
		var a := PI - PI * i / 8.0
		points.append(Vector2(tear + cos(a) * NOTCH, r.position.y + sin(a) * NOTCH))
	points.append(Vector2(r.end.x, r.position.y))
	points.append(r.end)
	points.append(Vector2(tear + NOTCH, r.end.y))
	for i: int in 9:
		var a := PI * i / 8.0
		points.append(Vector2(tear + cos(a) * NOTCH, r.end.y - sin(a) * NOTCH))
	points.append(Vector2(r.position.x, r.end.y))
	return points


func _draw_ticket() -> void:
	var r := Rect2(Vector2(0.0, -3.0 * _lift), size)
	var shadow := _outline(Rect2(r.position + Vector2(0.0, 4.0 + 3.0 * _lift), r.size))
	_face.draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.35 + 0.15 * _lift))
	var shape := _outline(r)
	var uvs := PackedVector2Array()
	for p: Vector2 in shape:
		uvs.append((p + Vector2(37.0, 11.0)) / Vector2(PAPER.get_size()))
	var paper := IVORY.lerp(Color(1.0, 0.98, 0.92), _lift)
	if disabled:
		paper = Color(0.55, 0.53, 0.5)
	_face.draw_colored_polygon(shape, paper, uvs, PAPER)
	# The tear: a dotted line between the notches.
	var tear := r.end.x - STUB
	var y := r.position.y + NOTCH + 4.0
	while y < r.end.y - NOTCH - 6.0:
		_face.draw_line(Vector2(tear, y), Vector2(tear, y + 5.0), Color(INK, 0.35), 2.0)
		y += 10.0
	# The stub's mark.
	var mark := UiTheme.icon(str(get_meta(&"stub_mark", "play")))
	if mark != null:
		var s := 30.0
		_face.draw_texture_rect(mark, Rect2(Vector2(tear + (STUB - s) * 0.5, r.position.y + (r.size.y - s) * 0.5), Vector2(s, s)), false, Color(UiTheme.BRAND, 0.95 if not disabled else 0.4))
	if has_focus():
		_face.draw_rect(r.grow(5.0), Color(UiTheme.ACCENT, 0.9), false, 2.0)
