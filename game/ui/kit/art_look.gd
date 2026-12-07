class_name ArtLook
extends RefCounted
## The art direction of the design review (coach.md, 2026-12-01: "the same league seen from
## different seats"; the four chosen 2026-12-02): the home as a match-day poster, the shop as a
## catalogue on a matte showroom, the lineup as the manager's card, the career as one player's
## season. Their grounds and their plain underlined buttons.

const NAME := "ArtGround"


## A ground over the whole screen under its content, in place of (or over) the live park:
## &"matte" the shop's showroom (warm charcoal, a soft light from above on the middle, the
## corners falling off), &"slate" the lineup card's one calm colour, &"poster" the home's park
## left clear on the right and darkened behind the words on the left and along the foot.
## Returns it, for the screen to put more on it (the home's player).
static func ground(screen: Control, kind: StringName) -> Control:
	var old := screen.get_node_or_null(NAME)
	if old != null and str(old.get_meta(&"kind", "")) == String(kind):
		return old
	if old != null:
		screen.remove_child(old)
		old.queue_free()
	var root := Control.new()
	root.name = NAME
	root.set_meta(&"kind", String(kind))
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(root)
	screen.move_child(root, 0)
	# (An opaque ground hides the live park: it stops drawing behind it.)
	MenuBackdrop.cover(kind in [&"matte", &"slate", &"paper", &"ink"])
	match kind:
		&"matte":
			root.add_child(_fill(Color(0.075, 0.074, 0.078)))
			root.add_child(_radial(Vector2(0.56, 0.34), 0.62, Color(0.36, 0.34, 0.32, 0.5)))
			root.add_child(_linear(Vector2(0.0, 0.0), Vector2(0.0, 1.0), [0.0, 0.62, 1.0], [Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.45)]))
		&"slate":
			root.add_child(_fill(Color(0.105, 0.118, 0.125)))
			root.add_child(_linear(Vector2(0.0, 0.0), Vector2(0.0, 1.0), [0.0, 1.0], [Color(1, 1, 1, 0.025), Color(0, 0, 0, 0.18)]))
		&"paper":
			root.add_child(_fill(UiTheme.PRINT_PAPER))
		&"ink":
			root.add_child(_fill(UiTheme.PRINT_INK))
		&"park_window":
			# The live park through the top half, the ink darkening it under the top bar and toward
			# the window's foot (for the park's name), solid below it.
			var ink := UiTheme.PRINT_INK
			root.add_child(_linear(Vector2(0.0, 0.0), Vector2(0.0, 1.0), [0.0, 0.11, 0.44, 0.525, 0.535, 1.0], [Color(ink, 0.8), Color(ink, 0.0), Color(ink, 0.0), Color(ink, 0.55), ink, ink]))
			root.add_child(_radial(Vector2(0.0, 0.52), 0.5, Color(ink, 0.6)))
		&"pregame":
			# Before a quick game: dark under the words on the left and along the foot (the
			# broadcast's caption, the settings), the park clear in the middle where the scoreboard
			# stands.
			var deep := Color(0.015, 0.018, 0.026)
			root.add_child(_linear(Vector2(0.0, 0.0), Vector2(1.0, 0.0), [0.0, 0.3, 0.42, 0.52], [Color(deep, 0.9), Color(deep, 0.72), Color(deep, 0.3), Color(deep, 0.0)]))
			root.add_child(_linear(Vector2(0.0, 0.0), Vector2(0.0, 1.0), [0.0, 0.1, 0.66, 1.0], [Color(deep, 0.55), Color(deep, 0.0), Color(deep, 0.0), Color(deep, 0.9)]))
		&"home":
			# The home (2026-12-07): the park clear on the right where the club's man stands, dark
			# under the card on the left, under the top bar, and along the foot under the tiles.
			var deep := Color(0.015, 0.018, 0.026)
			# (The card carries its own plate: the park under and below it stays a park, not a dark
			# empty panel.)
			root.add_child(_linear(Vector2(0.0, 0.0), Vector2(1.0, 0.0), [0.0, 0.3, 0.5], [Color(deep, 0.5), Color(deep, 0.3), Color(deep, 0.0)]))
			root.add_child(_linear(Vector2(0.0, 0.0), Vector2(0.0, 1.0), [0.0, 0.13, 0.6, 0.78, 1.0], [Color(deep, 0.55), Color(deep, 0.0), Color(deep, 0.0), Color(deep, 0.7), Color(deep, 0.92)]))
		&"poster":
			root.add_child(_linear(Vector2(0.0, 0.0), Vector2(1.0, 0.0), [0.0, 0.3, 0.55, 0.8], [Color(0.015, 0.018, 0.026, 0.94), Color(0.015, 0.018, 0.026, 0.8), Color(0.015, 0.018, 0.026, 0.25), Color(0.015, 0.018, 0.026, 0.0)]))
			root.add_child(_linear(Vector2(0.0, 0.0), Vector2(0.0, 1.0), [0.0, 0.7, 1.0], [Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0.01, 0.012, 0.02, 0.85)]))
	return root


static func _fill(colour: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = colour
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _linear(from: Vector2, to: Vector2, offsets: Array, colours: Array) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colours)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = from
	tex.fill_to = to
	tex.width = 256
	tex.height = 256
	return _sheet(tex)


static func _radial(centre: Vector2, reach: float, colour: Color) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([colour, Color(colour, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = centre
	tex.fill_to = centre + Vector2(reach, 0.0)
	tex.width = 512
	tex.height = 288
	return _sheet(tex)


static func _sheet(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A flat button with a coloured rule under it (the poster's row of modes, the lineup card's
## view switch): no plate, the words and the rule only.
static func text_button(text: String, colour: Color, action: Callable, size: int = 22, on: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.flat = false
	b.add_theme_font_override("font", UiTheme.display(700))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color.WHITE if on else Color(1, 1, 1, 0.78))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(1, 1, 1, 0.06 if state.begins_with("hover") else 0.0)
		box.border_width_bottom = 4 if on or state.begins_with("hover") else 2
		box.border_color = colour if on or state.begins_with("hover") else Color(colour, 0.55)
		box.content_margin_left = 4.0
		box.content_margin_right = 4.0
		box.content_margin_top = 6.0
		box.content_margin_bottom = 8.0
		if state == "focus":
			box.border_width_bottom = 0
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(action)
	return b
