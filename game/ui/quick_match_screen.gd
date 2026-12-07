class_name QuickMatchScreen
extends Screen
## A quick game (docs/04 section 5), as the moment before it rather than a sheet about it
## (ui2.md, 2026-12-06, its author's third look: the park as a report's picture and the starters
## as values in a table read as "the game's details", not "the game I am about to play"; the
## career's home, its man large with the way back in beside him, read right). The chosen park,
## live, at the time chosen, seen from the first-base side; the player's club's starter large on
## the right in its uniform, set with the glove at his chest; the other club and its starter on
## the park's scoreboard out beyond; on the left the player's club large, its starter, the other
## club small and the ticket in; the broadcast's caption for the starters' match-up along the
## foot, and what is set on one line under it. Changing clubs or sides changes whose man and
## uniform the screen belongs to.

static var away_index := 0
static var home_index := 1
static var side := "home"
static var style := "action"
## The park ("" for the home club's own) and the time of day.
static var park := ""
static var time := "day"
## The game the match screens read when they start from here; cleared when read.
static var pending := false
## The roster pack the clubs come from: "" the game's own fictional league, or the path of one
## in the local content pack (a real season, RosterIO.local_packs).
static var roster := ""

var _clubs: Array[Team] = []
## The side whose club is being changed ("원정", "홈" or none): the card becomes the clubs to
## pick from.
static var _changing := ""
## The game's settings open over the card.
var _settings_open := false
## What the next visit opens on: "" the card, "settings", or a side's clubs ("원정", "홈") —
## for the capture tools.
static var open_on := ""
var _overlay: Control
var _strengths: Dictionary[String, Array] = {}

const MARGIN_SIDE := 72
const WHEN := {"day": "주간 경기", "dusk": "석양 경기", "night": "야간 경기"}
const SIDES := {"away": "원정 팀", "home": "홈 팀", "watch": "관전"}
const STYLES := {"action": "직접 조작", "manager": "감독 지휘"}


func setup() -> void:
	vantage = &"pregame"
	dock_id = "quick"
	show_top = false
	show_dock = false
	# (Each visit opens on the match-up, unless a capture asks for another view.)
	_changing = ""
	if open_on == "settings":
		_settings_open = true
	elif open_on in ["원정", "홈"]:
		_changing = open_on
	open_on = ""


func build() -> void:
	Settings.ensure_loaded()
	if _clubs.is_empty():
		if roster != "" and not FileAccess.file_exists(roster):
			roster = ""
		_clubs = RosterIO.load_pack(roster_path())
		away_index = clampi(away_index, 0, _clubs.size() - 1)
		home_index = clampi(home_index, 0, _clubs.size() - 1)
	if _overlay != null:
		_overlay.queue_free()
		_overlay = null
	for edge: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		_body.add_theme_constant_override(edge, 0)
	content.add_theme_constant_override("separation", 0)
	var page := MarginContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for edge: String in ["margin_left", "margin_right"]:
		page.add_theme_constant_override(edge, MARGIN_SIDE)
	content.add_child(page)
	var column := UiKit.vbox(0)
	page.add_child(column)
	column.add_child(_top())
	if _changing != "":
		ArtLook.ground(self, &"ink")
		column.add_child(_hairline(UiTheme.PRINT_PAPER, 0.22))
		var title := UiKit.heading("구단 선택", 72, UiTheme.PRINT_PAPER)
		title.custom_minimum_size.y = 150.0
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		column.add_child(title)
		column.add_child(_picker())
		column.add_child(UiKit.spacer(0.0, 24.0))
		column.add_child(_hairline(UiTheme.PRINT_PAPER, 0.22))
		column.add_child(_foot())
	else:
		_matchday(column)
	if _settings_open:
		_open_settings()


## Along the top: the game's mark; the part of the game on the right.
func _top() -> Control:
	var bar := UiKit.hbox(16)
	bar.custom_minimum_size.y = 100.0
	bar.add_child(UiKit.icon("baseball", 34.0, UiTheme.PRINT_PAPER))
	var mark := UiKit.latin("MONEYBALL", 50, UiTheme.PRINT_PAPER, true)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(mark)
	bar.add_child(UiKit.spacer(0.0, 0.0, true))
	var where := UiKit.label("친선 경기  ·  경기 준비", 25, UiTheme.PRINT_PAPER, 700)
	where.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(where)
	return bar


## At the foot of the park's window, small over the ground: its name (a click for the next
## park), the time of day, the distances down the lines and a wall that stands out (the review:
## no large words over the stands or the sky; the park's plan is with its choice in the
## settings).
func _park_line() -> Control:
	var row := UiKit.hbox(30)
	var def := _park_def()
	var words := UiKit.vbox(0)
	words.size_flags_vertical = Control.SIZE_SHRINK_END
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var parks: Array = [""]
	parks.append_array(Array(StadiumIO.ids()))
	var name := _link(def.name + "  ⇄", func() -> void:
		park = str(parks[(parks.find(park) + 1) % parks.size()])
		refresh(), UiTheme.PRINT_PAPER, 32)
	name.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	name.add_theme_color_override("font_outline_color", Color(UiTheme.PRINT_INK, 0.55))
	name.add_theme_constant_override("outline_size", 8)
	words.add_child(name)
	var fence := def.fence()
	var facts: Array[String] = [str(WHEN.get(time, ""))]
	if park == "":
		facts.append(_clubs[home_index].name + " 홈 구장")
	for pair: Array in [["좌측", -45.0], ["중앙", 0.0], ["우측", 45.0]]:
		facts.append("%s %d m" % [pair[0], roundi(fence.distance_at(float(pair[1])))])
	var line := UiKit.hbox(22)
	words.add_child(line)
	line.add_child(_over_picture(UiKit.label("   ·   ".join(facts), 21, Color(UiTheme.PRINT_PAPER, 0.85), 500)))
	var tallest := 0.0
	for p: Vector3 in def.fence_points:
		tallest = maxf(tallest, p.z)
	if tallest >= ParkOutline.HIGH_WALL:
		line.add_child(_over_picture(UiKit.label("높은 담장 %d m" % roundi(tallest), 21, ParkOutline.HIGH_COLOUR, 700)))
	var packs := RosterIO.local_packs()
	if not packs.is_empty():
		# A real season's clubs, when the local content pack has one: the league cycles.
		var ids: Array = [""]
		var league_name := "가상 리그"
		for pair: Array in packs:
			ids.append(str(pair[0]))
			if str(pair[0]) == roster:
				league_name = str(pair[1])
		var league := _link(league_name + "  ⇄", func() -> void:
			roster = str(ids[(ids.find(roster) + 1) % ids.size()])
			_clubs = []
			_strengths.clear()
			away_index = 0
			home_index = 1
			refresh(), UiTheme.PRINT_PAPER, 24, 0.75)
		league.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(league)
	return row


## The player's club and the other (indices into the clubs): the home club's when watching.
func _ours() -> int:
	return away_index if side == "away" else home_index


func _theirs() -> int:
	return home_index if side == "away" else away_index


## The moment before the game: the park, our starter, the board, our club and the way in.
func _matchday(column: VBoxContainer) -> void:
	var team: Team = _clubs[_ours()]
	var other: Team = _clubs[_theirs()]
	var ours_home := _ours() == home_index
	var ground := ArtLook.ground(self, &"pregame")
	MenuBackdrop.show_park(_park_def(), StringName(time))
	MenuBackdrop.show_board(PregameBoard.make(other, other.starter_ahead(0), "원정" if ours_home else "홈"))
	var starter := team.starter_ahead(0)
	_star(ground, team, starter)
	column.add_child(UiKit.spacer(0.0, 0.0, true))
	var left := UiKit.vbox(0)
	left.custom_minimum_size.x = 860.0
	left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(left)
	# Our club: home or away, where it is from, then its emblem and nickname large.
	var parts := split_name(team.name)
	var head := UiKit.hbox(22)
	left.add_child(head)
	head.add_child(_over_picture(UiKit.label(("홈" if ours_home else "원정") + ("  ·  " + str(parts[0]) if str(parts[0]) != "" else ""), 26, Color(UiTheme.PRINT_PAPER, 0.85), 700)))
	head.add_child(_link("팀 변경", func() -> void:
		_changing = "홈" if ours_home else "원정"
		refresh(), UiTheme.PRINT_PAPER, 21, 0.7, true))
	var name_row := UiKit.hbox(26)
	left.add_child(name_row)
	var emblem := UiKit.club_mark(team, 132.0)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(emblem)
	# (Giants Regular, not Bold: at this size the bold's counters closed and "팰" and "일" read as
	# black blocks — ui2.md's comparison, 2026-12-06.)
	var nick := UiKit.heading(str(parts[1]), 1, UiTheme.PRINT_PAPER)
	nick.add_theme_font_override("font", NICK_FACE())
	nick.add_theme_font_size_override("font_size", _fit_size(str(parts[1]), 116, 600.0))
	nick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(_over_picture(nick))
	# His name next, a step down from the club's.
	var who := UiKit.hbox(16)
	left.add_child(who)
	var title := _over_picture(UiKit.label("선발", 26, Color(UiTheme.PRINT_PAPER, 0.7), 600))
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(title)
	who.add_child(_over_picture(UiKit.label(starter.name if starter != null else "—", 56, UiTheme.PRINT_PAPER, 700)))
	if starter != null:
		var number := _over_picture(UiKit.latin("NO.%d" % starter.number, 30, Color(UiTheme.PRINT_PAPER, 0.7), true))
		number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		who.add_child(number)
	left.add_child(UiKit.spacer(0.0, 30.0))
	# The other club small: the board out in the park introduces it and its man.
	var them := UiKit.hbox(14)
	left.add_child(them)
	var against := _over_picture(UiKit.label("상대", 22, Color(UiTheme.PRINT_PAPER, 0.6), 500))
	against.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	them.add_child(against)
	var mark := UiKit.club_mark(other, 54.0)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	them.add_child(mark)
	var other_name := _over_picture(UiKit.label(("원정" if ours_home else "홈") + "  " + other.name, 30, UiTheme.PRINT_PAPER, 700))
	other_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	them.add_child(other_name)
	them.add_child(_link("팀 변경", func() -> void:
		_changing = "원정" if ours_home else "홈"
		refresh(), UiTheme.PRINT_PAPER, 21, 0.7, true))
	left.add_child(UiKit.spacer(0.0, 44.0))
	var ticket := TicketButton.make("경기 시작", start, 440.0)
	ticket.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ticket.disabled = away_index == home_index
	left.add_child(ticket)
	left.add_child(UiKit.spacer(0.0, 30.0))
	left.add_child(_park_line())
	column.add_child(UiKit.spacer(0.0, 0.0, true))
	column.add_child(_lower_third(team, other))
	column.add_child(UiKit.spacer(0.0, 22.0))
	column.add_child(_hairline(UiTheme.PRINT_PAPER, 0.22))
	column.add_child(_foot_line())


## Our starter large on the right with his number behind him in the club's colour, as the
## home's poster shows its man: set, the glove gathered at his chest, looking in to the field.
## Kept while the same man is asked for (a setting changed rebuilds the words, not him).
func _star(ground: Control, team: Team, man: Player) -> void:
	var key := "%s|%s" % [team.id, man.id if man != null else ""]
	var standing := ground.get_node_or_null(^"Star")
	if standing != null and str(standing.get_meta(&"key", "")) == key:
		return
	for old_name: String in ["Star", "Number"]:
		var old := ground.get_node_or_null(NodePath(old_name))
		if old != null:
			ground.remove_child(old)
			old.queue_free()
	if man == null:
		return
	var number := UiKit.latin("%d" % man.number, 560, Color(team.primary.lightened(0.15), 0.3), true)
	number.name = "Number"
	number.anchor_left = 0.56
	number.anchor_right = 1.0
	number.anchor_top = 0.04
	number.anchor_bottom = 0.76
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.add_theme_constant_override("shadow_offset_y", 0)
	number.add_theme_constant_override("outline_size", 0)
	ground.add_child(number)
	ground.move_child(number, 0)
	var stage := PlayerStage.make(0.0, 0.0, PlayerStage.Framing.POSTER)
	stage.name = "Star"
	stage.set_meta(&"key", key)
	stage.turning = false
	stage.rest_angle = 0.38
	# (Held at the set with both hands in the glove his head comes to the right: 0.44–1.16 cut
	# his face at the screen's edge, 2026-12-07.)
	stage.anchor_left = 0.38
	stage.anchor_right = 1.08
	stage.anchor_top = 0.06
	stage.anchor_bottom = 1.0
	stage.pose = &"glove"
	stage.show_player(man, team)
	ground.add_child(stage)
	ground.move_child(stage, 1)


## The broadcast's caption for the match-up, on the HUD's own plate and in its face: the two
## starters, each by his club's emblem and colour.
func _lower_third(team: Team, other: Team) -> Control:
	var caption := Control.new()
	caption.custom_minimum_size = Vector2(1060.0, 92.0)
	caption.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ours := team.starter_ahead(0)
	var theirs := other.starter_ahead(0)
	caption.draw.connect(func() -> void:
		var h := caption.size.y
		var w := caption.size.x
		var face := HudCanvas.hud_face(700)
		var tag := 210.0
		caption.draw_rect(Rect2(0.0, 0.0, tag, h), UiTheme.PRINT_RED)
		caption.draw_string(face, Vector2(0.0, h * 0.5 + 11.0), "선발 맞대결", HORIZONTAL_ALIGNMENT_CENTER, tag, 30, Color.WHITE)
		caption.draw_rect(Rect2(tag, 0.0, w - tag, h), Color(UiTheme.PANEL_DARK, 0.94))
		caption.draw_rect(Rect2(tag, h - 6.0, (w - tag) * 0.5, 6.0), HudCanvas.club_colour(team))
		caption.draw_rect(Rect2(tag + (w - tag) * 0.5, h - 6.0, (w - tag) * 0.5, 6.0), HudCanvas.club_colour(other))
		Emblem.draw_emblem(caption, team, Rect2(Vector2(tag + 20.0, 12.0), Vector2(62.0, 62.0)))
		Emblem.draw_emblem(caption, other, Rect2(Vector2(w - 82.0, 12.0), Vector2(62.0, 62.0)))
		var half := (w - tag) * 0.5
		caption.draw_string(face, Vector2(tag + 100.0, h * 0.5 + 13.0), ours.name if ours != null else "—", HORIZONTAL_ALIGNMENT_LEFT, half - 150.0, 38, Color.WHITE)
		caption.draw_string(face, Vector2(tag + half + 50.0, h * 0.5 + 13.0), theirs.name if theirs != null else "—", HORIZONTAL_ALIGNMENT_RIGHT, half - 150.0, 38, Color.WHITE)
		caption.draw_string(UiTheme.numeric(true, true), Vector2(tag + half - 40.0, h * 0.5 + 14.0), "VS", HORIZONTAL_ALIGNMENT_CENTER, 80.0, 40, UiTheme.ACCENT))
	return caption


## Along the foot: back and the game's settings, then what is set, each value a click to the
## next.
func _foot_line() -> Control:
	var row := UiKit.hbox(18)
	row.custom_minimum_size.y = 96.0
	row.add_child(_link("뒤로", func() -> void: go(back), UiTheme.PRINT_PAPER, 25))
	row.add_child(_divider())
	row.add_child(_link("경기 설정", func() -> void:
		_settings_open = true
		refresh(), UiTheme.PRINT_PAPER, 25))
	row.add_child(UiKit.spacer(60.0))
	row.add_child(_settings_line())
	return row


## What the player has set, on one line: each value a click to the next.
func _settings_line() -> Control:
	var row := UiKit.hbox(0)
	row.add_child(_setting("조작할 팀", SIDES, side, func(v: String) -> void: side = v))
	row.add_child(UiKit.spacer(48.0))
	row.add_child(_setting("경기 방식", STYLES, style, func(v: String) -> void: style = v))
	row.add_child(UiKit.spacer(48.0))
	row.add_child(_setting("이닝", {"1": "1이닝", "3": "3이닝", "6": "6이닝", "9": "9이닝"}, str(Settings.innings), func(v: String) -> void: Settings.innings = int(v)))
	row.add_child(UiKit.spacer(48.0))
	row.add_child(_setting("시간", {"day": "주간", "dusk": "석양", "night": "야간"}, time, func(v: String) -> void: time = v))
	return row


## A setting: its name dim, its value a click to the next.
func _setting(name: String, values: Dictionary, current: String, pick: Callable) -> Control:
	var row := UiKit.hbox(16)
	var title := UiKit.label(name, 22, Color(UiTheme.PRINT_PAPER, 0.6), 500)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	var ids: Array = values.keys()
	var at := maxi(ids.find(current), 0)
	row.add_child(_link(str(values.get(current, values[ids[0]])), func() -> void:
		pick.call(str(ids[(at + 1) % ids.size()]))
		refresh(), UiTheme.PRINT_PAPER, 26, 1.0, true))
	return row


## The clubs to pick from, on the card: each one's mark and name; the club now on that side
## underlined, the other side's dimmed.
func _picker() -> Control:
	var card := PanelContainer.new()
	var face := StyleBoxFlat.new()
	face.bg_color = UiTheme.PRINT_PAPER
	face.content_margin_left = 36.0
	face.content_margin_right = 36.0
	face.content_margin_top = 26.0
	face.content_margin_bottom = 26.0
	card.add_theme_stylebox_override("panel", face)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var words := UiKit.vbox(14)
	card.add_child(words)
	var head := UiKit.hbox(12)
	words.add_child(head)
	var mine := away_index if _changing == "원정" else home_index
	var other := home_index if _changing == "원정" else away_index
	var which := UiKit.label(_changing + " 구단", 27, UiTheme.PRINT_RED, 700)
	which.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(which)
	head.add_child(_link("닫기  ×", func() -> void:
		_changing = ""
		refresh(), UiTheme.PRINT_INK, 23, 0.85))
	var scroll := UiKit.scroll()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	words.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = mini(10, _clubs.size())
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	for i: int in _clubs.size():
		grid.add_child(_club_tile(i, i == mine, i == other))
	return card


func _club_tile(i: int, current: bool, taken: bool) -> Button:
	var team := _clubs[i]
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0.0, 176.0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = taken
	b.set_meta(&"word", team.name)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(UiTheme.PRINT_INK, 0.06 if state.begins_with("hover") else 0.0)
		if current or state.begins_with("hover"):
			box.border_width_bottom = 4
			box.border_color = UiTheme.PRINT_RED if current else Color(UiTheme.PRINT_INK, 0.5)
		b.add_theme_stylebox_override(state, box)
	var stack := UiKit.vbox(4)
	stack.set_anchors_preset(Control.PRESET_FULL_RECT)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_child(stack)
	var mark := UiKit.club_mark(team, 92.0)
	stack.add_child(mark)
	var parts := split_name(team.name)
	for k: int in 2:
		var l := UiKit.label(str(parts[k]), 16 if k == 0 else 21, UiTheme.PRINT_INK if k == 1 else ink_of(team.primary), 700 if k == 1 else 600)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		stack.add_child(l)
	stack.modulate.a = 0.3 if taken else 1.0
	for n: Node in b.find_children("*", "Control", true, false):
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.pressed.connect(func() -> void:
		if _changing == "원정":
			away_index = i
		else:
			home_index = i
		_changing = ""
		refresh())
	return b


## Along the foot: back and the settings on the left, the ticket into the park on the right.
func _foot() -> Control:
	var row := UiKit.hbox(18)
	row.custom_minimum_size.y = 128.0
	row.add_child(_link("뒤로", func() -> void: go(back), UiTheme.PRINT_PAPER, 25))
	row.add_child(_divider())
	row.add_child(_link("경기 설정", func() -> void:
		_settings_open = true
		refresh(), UiTheme.PRINT_PAPER, 25))
	row.add_child(UiKit.spacer(0.0, 0.0, true))
	var ticket := TicketButton.make("경기 시작", start, 440.0)
	ticket.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ticket.disabled = away_index == home_index
	row.add_child(ticket)
	return row


## The game's settings over the card: each as ◀ value ▶.
func _open_settings() -> void:
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	var veil := ColorRect.new()
	veil.color = Color(0.02, 0.05, 0.07, 0.72)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_close_settings())
	_overlay.add_child(veil)
	var sheet := PanelContainer.new()
	var face := StyleBoxFlat.new()
	face.bg_color = UiTheme.PRINT_INK.lightened(0.06)
	face.border_color = Color(UiTheme.PRINT_PAPER, 0.25)
	face.border_width_top = 6
	face.border_color = UiTheme.PRINT_RED
	face.set_content_margin_all(40.0)
	sheet.add_theme_stylebox_override("panel", face)
	sheet.set_anchors_preset(Control.PRESET_CENTER)
	sheet.custom_minimum_size = Vector2(820.0, 0.0)
	sheet.grow_horizontal = Control.GROW_DIRECTION_BOTH
	sheet.grow_vertical = Control.GROW_DIRECTION_BOTH
	_overlay.add_child(sheet)
	var list := UiKit.vbox(14)
	sheet.add_child(list)
	var head := UiKit.hbox(12)
	list.add_child(head)
	var title := UiKit.heading("경기 설정", 44, UiTheme.PRINT_PAPER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UiKit.button("닫기", _close_settings, "x"))
	list.add_child(UiKit.spacer(0.0, 6.0))
	var packs := RosterIO.local_packs()
	if not packs.is_empty():
		var ids: Array = [""]
		var labels: Array = ["가상 리그"]
		for pair: Array in packs:
			ids.append(str(pair[0]))
			labels.append(str(pair[1]))
		list.add_child(UiKit.selector("로스터", ids, labels, roster, func(v: String) -> void:
			roster = v
			_clubs = []
			_strengths.clear()
			away_index = 0
			home_index = 1
			refresh()))
	list.add_child(UiKit.selector("이닝", ["1", "3", "6", "9"], ["1이닝", "3이닝", "6이닝", "9이닝"], str(Settings.innings), func(v: String) -> void:
		Settings.innings = int(v)
		refresh()))
	list.add_child(UiKit.selector("조작할 팀", SIDES.keys(), SIDES.values(), side, func(v: String) -> void:
		side = v
		refresh()))
	list.add_child(UiKit.selector("경기 방식", STYLES.keys(), STYLES.values(), style, func(v: String) -> void:
		style = v
		refresh()))
	var park_ids: Array = [""]
	var park_names: Array = ["홈 구장 (%s)" % MatchScene.home_def(_clubs[home_index]).name]
	for id: String in StadiumIO.ids():
		park_ids.append(id)
		park_names.append(StadiumIO.load_park(id).name)
	# The park with its plan from above (its walls; the high ones warm).
	var park_row := UiKit.hbox(20)
	list.add_child(park_row)
	var choose := UiKit.selector("구장", park_ids, park_names, park, func(v: String) -> void:
		park = v
		refresh())
	choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choose.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	park_row.add_child(choose)
	park_row.add_child(ParkOutline.make(_park_def(), 96.0))
	list.add_child(UiKit.selector("시간", WHEN.keys(), ["주간", "석양", "야간"], time, func(v: String) -> void:
		time = v
		refresh()))


func _close_settings() -> void:
	_settings_open = false
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_ESCAPE and (_settings_open or _changing != ""):
			get_viewport().set_input_as_handled()
			_settings_open = false
			_changing = ""
			refresh()
			return
		if (key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER) and not _settings_open and _changing == "":
			get_viewport().set_input_as_handled()
			start()
			return
	super(event)


# --- Small parts in the print's look ---


## Words that do something: in the ink, a red stroke under them under the pointer (or a faint
## line always, `underlined`, for a value that changes on a click).
func _link(word: String, action: Callable, colour: Color, font_size: int = 24, strength: float = 1.0, underlined: bool = false) -> Button:
	var b := Button.new()
	b.text = word
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", UiTheme.font(700))
	b.add_theme_font_size_override("font_size", font_size)
	for state: String in ["font_color", "font_focus_color"]:
		b.add_theme_color_override(state, Color(colour, strength))
	for state: String in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, colour)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0, 0, 0, 0)
		box.content_margin_left = 2.0
		box.content_margin_right = 2.0
		box.content_margin_top = 4.0
		box.content_margin_bottom = 6.0
		if state.begins_with("hover") or state == "pressed":
			box.border_width_bottom = 3
			box.border_color = UiTheme.PRINT_RED
		elif underlined and state == "normal":
			box.border_width_bottom = 1
			box.border_color = Color(colour, 0.3)
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(action)
	b.mouse_entered.connect(func() -> void: GameAudio.ui(get_tree(), "ui/move"))
	return b


func _caption(word: String, colour: Color) -> Label:
	var l := UiKit.label(word, 22, Color(colour, 0.6), 500)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _hairline(colour: Color, strength: float) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(colour, strength)
	r.custom_minimum_size.y = 2.0
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _divider() -> ColorRect:
	var d := ColorRect.new()
	d.color = Color(UiTheme.PRINT_PAPER, 0.3)
	d.custom_minimum_size = Vector2(2.0, 28.0)
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return d


## Words over the live picture: a soft dark edge so they read on grass or stands.
static func _over_picture(l: Label) -> Label:
	l.add_theme_color_override("font_shadow_color", Color(UiTheme.PRINT_INK, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 8)
	return l


## The face of the clubs' nicknames on the band.
static func NICK_FACE() -> Font:
	return UiTheme.face(&"broadcast", 500)


## The park the game will be played in.
func _park_def() -> StadiumDef:
	return StadiumIO.load_park(park) if park != "" else MatchScene.home_def(_clubs[home_index])


## The largest size up to `largest` at which the words fit the width.
static func _fit_size(words: String, largest: int, width: float) -> int:
	var font := NICK_FACE()
	var size := largest
	while size > 56 and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		size -= 4
	return size


## A club's name as where it is from and its nickname ("다솜 팰컨스" → 다솜, 팰컨스).
static func split_name(full: String) -> Array:
	var at := full.find(" ")
	if at < 0:
		return ["", full]
	return [full.substr(0, at), full.substr(at + 1)]


## A club's colour as ink on the paper: a light colour darkened until it reads.
static func ink_of(colour: Color) -> Color:
	var light := colour.get_luminance()
	return colour.darkened(clampf((light - 0.3) * 1.4, 0.0, 0.7)) if light > 0.3 else colour


## A club's strengths from its first team: contact, power, pitching, fielding (0..99).
func strengths(team: Team) -> Array:
	if _strengths.has(team.id):
		return _strengths[team.id]
	var contact := 0.0
	var power := 0.0
	var fielding := 0.0
	var pitching := 0.0
	var hitters := 0
	var pitchers := 0
	for p: Player in team.first_team():
		if p.is_pitcher():
			pitching += (p.pitching.control + p.pitching.composure) * 0.5
			pitchers += 1
		else:
			contact += p.batting.contact()
			power += p.batting.power()
			fielding += p.fielding.overall()
			hitters += 1
	var out := [contact / maxf(hitters, 1.0), power / maxf(hitters, 1.0), pitching / maxf(pitchers, 1.0), fielding / maxf(hitters, 1.0)]
	_strengths[team.id] = out
	return out


func start() -> void:
	if away_index == home_index:
		return
	pending = true
	var where := StadiumIO.load_park(park).name if park != "" else MatchScene.home_def(_clubs[home_index]).name
	var when: String = {"day": "주간 경기", "dusk": "석양 경기", "night": "야간 경기"}.get(time, "")
	go("res://match/manager_match.tscn" if style == "manager" else "res://match/match.tscn",
		{"away": _clubs[away_index], "home": _clubs[home_index], "title": "친선 경기", "line": "%s · %s · %d이닝" % [where, when, Settings.innings]})


## The match screens' side for the player: 0 away, 1 home, −1 watching.
static func side_index() -> int:
	return {"away": 0, "home": 1, "watch": -1}.get(side, 1)


## The pack the clubs are read from.
static func roster_path() -> String:
	return roster if roster != "" else LeagueSession.PACK
