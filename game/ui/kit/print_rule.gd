class_name PrintRule
extends Control
## The scoresheet's double line (ui2.md, 2026-12-06): a heavy line over a thin one in the ink,
## and at one end a short red stroke with a slanted tip — the one mark of what is chosen. It is
## the same line under the first home's chosen mode, under its picture and across the fixture
## card. sweep() draws the red stroke out from its end, as the eye moves to a new choice.

var ink := UiTheme.PRINT_INK
var accent := UiTheme.PRINT_RED
## How long the red stroke is (0 for none), and which end it is at (-1 left, 1 right).
var accent_length := 84.0
var accent_side := -1
## How far the red stroke is drawn out (0..1).
var reach := 1.0


static func make(ink_colour: Color = UiTheme.PRINT_INK, length: float = 84.0, side: int = -1) -> PrintRule:
	var r := PrintRule.new()
	r.ink = ink_colour
	r.accent_length = length
	r.accent_side = side
	return r


func _init() -> void:
	custom_minimum_size = Vector2(0.0, 10.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Draws the red stroke out from its end.
func sweep(seconds: float = 0.22) -> void:
	reach = 0.0
	queue_redraw()
	var tween := create_tween()
	tween.tween_method(func(k: float) -> void:
		reach = k
		queue_redraw(), 0.0, 1.0, seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var w := size.x
	draw_rect(Rect2(0.0, 0.0, w, 3.0), ink)
	draw_rect(Rect2(0.0, 7.0, w, 1.5), Color(ink, ink.a * 0.75))
	if accent_length <= 0.0 or reach <= 0.0:
		return
	var long := accent_length * reach
	var slant := 6.0
	var top := -2.0
	var bottom := 5.0
	var points: PackedVector2Array
	if accent_side < 0:
		points = PackedVector2Array([Vector2(0.0, top), Vector2(long, top), Vector2(long - slant, bottom), Vector2(0.0, bottom)])
	else:
		points = PackedVector2Array([Vector2(w - long + slant, top), Vector2(w, top), Vector2(w, bottom), Vector2(w - long, bottom)])
	draw_colored_polygon(points, accent)
