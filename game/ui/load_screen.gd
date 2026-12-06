class_name LoadScreen
extends Screen
## Saved games (docs/06 section 7). The newest save takes the room (ui2.md, 2026-12-06): its
## mode's picture beside the club's emblem and name, where it stands (the season, the day, the
## record) and when it was saved, with load and delete (a second press confirms). The older
## saves follow as rows, and the empty slots fold into thin lines.

## Saves and empty slots shown together; past this the older saves scroll.
const SLOTS_SHOWN := 6
## The height of an older save's row and an empty slot's line.
const ROW_HEIGHT := 96.0
const EMPTY_HEIGHT := 42.0
## The newest save's card never shrinks below this.
const HERO_MIN := 300.0

## The slot whose delete button has been pressed once.
static var _armed := ""
## A save that would not open (shown beside it).
static var _failed := ""


func setup() -> void:
	heading = "불러오기"
	heading_latin = "LOAD GAME"
	heading_icon = "floppy-disk"
	vantage = &"stands"
	dock_id = "load"


func build() -> void:
	var list := SaveIO.slots()
	var p := panel("저장 목록  %d개" % list.size(), "floppy-disk", null, 0.0, "SAVE DATA")
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if list.is_empty():
		var empty := UiKit.vbox(10)
		empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
		empty.alignment = BoxContainer.ALIGNMENT_CENTER
		var mark := UiKit.icon("floppy-disk", 84.0, Color(1.0, 1.0, 1.0, 0.18))
		mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		empty.add_child(mark)
		var words := UiKit.label("저장된 게임 없음", 22, UiTheme.DIM, 600)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_child(words)
		p.body.add_child(empty)
		return
	var column := UiKit.vbox(10)
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.body.add_child(column)
	column.add_child(_hero(list[0]))
	var rest := UiKit.vbox(8)
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if list.size() > SLOTS_SHOWN:
		var scroll := UiKit.scroll()
		scroll.custom_minimum_size.y = ROW_HEIGHT * 4.0 + 24.0
		column.add_child(scroll)
		scroll.add_child(rest)
	else:
		column.add_child(rest)
	for i: int in range(1, list.size()):
		rest.add_child(_row(list[i]))
	for i: int in range(list.size(), SLOTS_SHOWN):
		rest.add_child(_empty_line())


## The newest save: the facts on a dark ground at the left, the mode's picture at the right
## fading into it.
func _hero(m: Dictionary) -> Control:
	var league := _is_league(m)
	var colour: Color = UiTheme.MODE_COLOURS["league" if league else "career"]
	var club := _club_of(m)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = HERO_MIN
	card.clip_contents = true
	card.add_theme_stylebox_override("panel", UiTheme.flat(Color(0.05, 0.055, 0.07, 0.96), 8, Color(1.0, 1.0, 1.0, 0.1), 1))
	var stack := Control.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(stack)
	var art := TextureRect.new()
	art.texture = load("res://ui/art/%s.jpg" % ("league" if league else "career"))
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.anchor_left = 0.4
	art.anchor_right = 1.0
	art.anchor_bottom = 1.0
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(art)
	var fade := Gradient.new()
	fade.set_color(0, Color(0.05, 0.055, 0.07, 1.0))
	fade.set_color(1, Color(0.05, 0.055, 0.07, 0.0))
	var fade_tex := GradientTexture2D.new()
	fade_tex.gradient = fade
	fade_tex.fill_to = Vector2(1.0, 0.0)
	var shade := TextureRect.new()
	shade.texture = fade_tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.anchor_left = 0.4
	shade.anchor_right = 0.62
	shade.anchor_bottom = 1.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(shade)
	var stripe := ColorRect.new()
	stripe.color = club.primary if club != null else colour
	stripe.custom_minimum_size = Vector2(8.0, 0.0)
	stripe.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(stripe)
	var pad := MarginContainer.new()
	pad.anchor_right = 0.5
	pad.anchor_bottom = 1.0
	for side: String in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 48)
	for side: String in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 36)
	stack.add_child(pad)
	var words := UiKit.vbox(8)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	pad.add_child(words)
	words.add_child(UiKit.label("최근 저장  " + _saved_at(m), 17, UiTheme.DIM, 500))
	var name_line := UiKit.hbox(20)
	words.add_child(name_line)
	if club != null:
		name_line.add_child(UiKit.club_mark(club, 112.0))
	var names := UiKit.vbox(0)
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_line.add_child(names)
	names.add_child(UiKit.latin("LEAGUE" if league else "CAREER", 22, colour, true))
	var title := UiKit.heading(_title_of(m), 60)
	title.clip_text = true
	names.add_child(title)
	var where := _where_of(m)
	if where != "":
		names.add_child(UiKit.label(where, 22, UiTheme.INK, 600))
	words.add_child(UiKit.spacer(0.0, 6.0))
	var line := UiKit.hbox(16)
	words.add_child(line)
	line.add_child(UiKit.label("%d 시즌" % int(m.get("year", 0)), 28, Color.WHITE, 700))
	line.add_child(UiKit.label("%d일차" % int(m.get("day", 0)), 28, UiTheme.INK, 600))
	var record := _record_of(m)
	if record != "":
		line.add_child(UiKit.label(record, 28, colour, 700))
	words.add_child(UiKit.spacer(0.0, 14.0))
	words.add_child(_buttons(m, 360.0))
	if _failed == str(m["slot"]):
		words.add_child(UiKit.label("불러오기 실패", 16, UiTheme.RED, 600))
	return card


## An older save as one row: the club's colour and emblem, its name, where it stands, when it
## was saved, and its buttons.
func _row(m: Dictionary) -> Control:
	var league := _is_league(m)
	var colour: Color = UiTheme.MODE_COLOURS["league" if league else "career"]
	var club := _club_of(m)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = ROW_HEIGHT
	card.add_theme_stylebox_override("panel", UiTheme.flat(Color(0.05, 0.055, 0.07, 0.94), 6, Color(1.0, 1.0, 1.0, 0.1), 1))
	var row := UiKit.hbox(18)
	card.add_child(row)
	var stripe := ColorRect.new()
	stripe.color = club.primary if club != null else colour
	stripe.custom_minimum_size = Vector2(6.0, 0.0)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(stripe)
	if club != null:
		var mark := UiKit.club_mark(club, 64.0)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(mark)
	var names := UiKit.vbox(-2)
	names.custom_minimum_size.x = 320.0
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(names)
	names.add_child(UiKit.latin("LEAGUE" if league else "CAREER", 16, colour, true))
	var title := UiKit.heading(_title_of(m), 28)
	title.clip_text = true
	names.add_child(title)
	var facts := UiKit.vbox(2)
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(facts)
	var line := UiKit.hbox(10)
	facts.add_child(line)
	line.add_child(UiKit.label("%d 시즌" % int(m.get("year", 0)), 19, Color.WHITE, 700))
	line.add_child(UiKit.label("%d일차" % int(m.get("day", 0)), 19, UiTheme.INK, 600))
	var record := _record_of(m)
	if record != "":
		line.add_child(UiKit.label(record, 19, colour, 700))
	var where := _where_of(m)
	if where != "":
		facts.add_child(UiKit.label(where, 16, UiTheme.INK, 600))
	var when := UiKit.label(("불러오기 실패" if _failed == str(m["slot"]) else "저장  " + _saved_at(m)), 15, UiTheme.RED if _failed == str(m["slot"]) else UiTheme.DIM, 500)
	when.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(when)
	var buttons := _buttons(m, 220.0)
	buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(buttons)
	row.add_child(UiKit.spacer(4.0))
	return card


## Load and delete (the delete asks again before it deletes).
func _buttons(m: Dictionary, width: float) -> Control:
	var buttons := UiKit.hbox(8)
	var slot := str(m["slot"])
	# (A save that would not open had said nothing: text.md, 2026-12-02.)
	buttons.add_child(UiKit.button("불러오기", func() -> void:
		if not HubScreen.load_slot(self, slot, str(m.get("mode", ""))):
			_failed = slot
			refresh(), "play", "primary", width))
	buttons.add_child(UiKit.button("삭제 확정" if _armed == slot else "삭제", func() -> void:
		if _armed != slot:
			_armed = slot
			refresh()
			return
		_armed = ""
		SaveIO.delete_slot(slot)
		refresh(), "trash", "danger"))
	return buttons


## A slot with nothing saved in it, as a thin line.
func _empty_line() -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = EMPTY_HEIGHT
	card.add_theme_stylebox_override("panel", UiTheme.flat(Color(1.0, 1.0, 1.0, 0.02), 6, Color(1.0, 1.0, 1.0, 0.07), 1))
	var row := UiKit.hbox(10)
	card.add_child(row)
	row.add_child(UiKit.spacer(18.0))
	var mark := UiKit.icon("floppy-disk", 18.0, Color(1.0, 1.0, 1.0, 0.18))
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mark)
	var words := UiKit.label("빈 슬롯", 15, Color(1.0, 1.0, 1.0, 0.3), 600)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	return card


static func _is_league(m: Dictionary) -> bool:
	return str(m.get("mode", "")) == "league"


## The club for a league, the player for a career.
static func _title_of(m: Dictionary) -> String:
	return str(m.get("club", m.get("team", ""))) if _is_league(m) else str(m.get("team", ""))


## A career's club and squad ("KC 소서러스 · 1군"); nothing for a league.
static func _where_of(m: Dictionary) -> String:
	if _is_league(m):
		return ""
	var where := str(m.get("club", ""))
	if m.has("first_team"):
		where += ("  ·  1군" if bool(m["first_team"]) else "  ·  2군")
	return where.strip_edges().trim_prefix("·").strip_edges()


static func _record_of(m: Dictionary) -> String:
	var record: Array = m.get("record", [])
	if record.size() != 3:
		return ""
	return "%d승 %d패" % [int(record[0]), int(record[1])] + (" %d무" % int(record[2]) if int(record[2]) > 0 else "")


static func _saved_at(m: Dictionary) -> String:
	return Time.get_datetime_string_from_unix_time(int(m.get("saved", 0)), true).substr(0, 16)


## The club of a save, enough of it to draw its emblem (older saves did not keep it).
static func _club_of(m: Dictionary) -> Team:
	if not m.has("primary"):
		return null
	var t := Team.new()
	t.id = str(m.get("club_id", ""))
	t.name = str(m.get("club", ""))
	t.primary = Color.html(str(m["primary"]))
	t.accent = Color.html(str(m.get("accent", "ffffff")))
	return t
