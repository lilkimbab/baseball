class_name HubScreen
extends Screen
## Home (docs/04 section 5). A first visit: a programme's cover (ui2.md, 2026-12-06) — the modes
## set in type on paper, one picture of the chosen kind of baseball. A league or a career going:
## a match-day poster (the design review, 2026-12-01; chosen 12-02) — the club's player large
## on the right, the next game down the left, the modes along the foot.

var _clubs: Array[Team] = []
## No league and no career going (a first visit): the home is the programme's cover.
var _cover := false
## The mode chosen on the cover (kept between visits).
static var _pick := 0
var _rows: Array[Button] = []
var _photo_back: TextureRect
var _photo_front: TextureRect

## The four ways to play on the cover: word, Latin caption, what it is, picture, where it goes.
const MODES: Array[Array] = [
	["친선 경기", "EXHIBITION", "두 구단을 골라 바로 한 경기", "exhibition", "quick"],
	["리그 모드", "LEAGUE", "구단을 맡아 한 시즌 운영", "league", "league"],
	["커리어 모드", "CAREER", "선수 한 명으로 고교부터 은퇴까지", "career", "career"],
	["연습 모드", "PRACTICE", "타격 · 투구 연습", "practice", "practice"],
]


func setup() -> void:
	vantage = &"home"
	back = TITLE
	dock_id = "hub"
	hints = [["ESC", "타이틀 화면"], ["CLICK", "선택"]]
	_cover = LeagueSession.season == null and CareerSession.career_season == null
	if _cover:
		show_top = false
		show_dock = false


func build() -> void:
	if _clubs.is_empty():
		_clubs = RosterIO.load_pack(LeagueSession.PACK)
	if _cover:
		_build_cover()
	else:
		_build_poster()


# --- The first visit: a programme's cover (ui2.md, 2026-12-06) ---


## The home before anything is going, as the cover of a programme picked up at the gate: the
## paper, the modes set in type on the left — the chosen one large with what it is and a red
## stroke under it, the others a step smaller, no boxes — and on the right one picture of that
## kind of baseball at its own brightness. Load and settings across the top, the shop and the
## achievements along the foot. The title already showed a player large; this is the scene
## changing to "what will you play today".
func _build_cover() -> void:
	ArtLook.ground(self, &"paper")
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		_body.add_theme_constant_override(side, 0)
	content.add_theme_constant_override("separation", 0)
	var page := MarginContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["margin_left", "margin_right"]:
		page.add_theme_constant_override(side, COVER_MARGIN)
	content.add_child(page)
	var column := UiKit.vbox(0)
	page.add_child(column)
	column.add_child(_cover_top())
	var rule := ColorRect.new()
	rule.color = UiTheme.PRINT_INK
	rule.custom_minimum_size.y = 3.0
	column.add_child(rule)
	var main := UiKit.hbox(74)
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(main)
	var left := UiKit.vbox(0)
	left.custom_minimum_size.x = 666.0
	main.add_child(left)
	left.add_child(UiKit.spacer(0.0, 64.0))
	left.add_child(UiKit.label("모드 선택", 27, Color(UiTheme.PRINT_INK, 0.72), 700))
	left.add_child(UiKit.spacer(0.0, 14.0))
	_rows.clear()
	for i: int in MODES.size():
		var row := _cover_row(i)
		_rows.append(row)
		left.add_child(row)
	var right := UiKit.vbox(0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(right)
	right.add_child(UiKit.spacer(0.0, 46.0))
	var frame := Control.new()
	frame.clip_contents = true
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(frame)
	_photo_back = _cover_photo()
	frame.add_child(_photo_back)
	_photo_front = _cover_photo()
	frame.add_child(_photo_front)
	right.add_child(UiKit.spacer(0.0, 14.0))
	right.add_child(PrintRule.make(UiTheme.PRINT_INK, 34.0, 1))
	right.add_child(UiKit.spacer(0.0, 52.0))
	content.add_child(_cover_foot())
	_choose(clampi(_pick, 0, MODES.size() - 1), false)


const COVER_MARGIN := 72


## Along the top: the game's mark and season; load, settings and quit on the right.
func _cover_top() -> Control:
	var bar := UiKit.hbox(18)
	bar.custom_minimum_size.y = 108.0
	bar.add_child(UiKit.icon("baseball", 38.0, UiTheme.PRINT_INK))
	var mark := UiKit.latin("MONEYBALL", 54, UiTheme.PRINT_INK, true)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(mark)
	bar.add_child(_cover_divider(UiTheme.PRINT_INK))
	var year := UiKit.latin("2026", 32, UiTheme.PRINT_INK, false)
	year.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(year)
	var season := UiKit.label("시즌", 22, Color(UiTheme.PRINT_INK, 0.7), 600)
	season.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(season)
	bar.add_child(UiKit.spacer(0.0, 0.0, true))
	bar.add_child(_cover_link("불러오기", func() -> void: go(LOAD), UiTheme.PRINT_INK))
	bar.add_child(_cover_divider(UiTheme.PRINT_INK))
	bar.add_child(_cover_link("환경 설정", func() -> void: go(SETTINGS), UiTheme.PRINT_INK))
	bar.add_child(_cover_divider(UiTheme.PRINT_INK))
	bar.add_child(_cover_link("게임 종료", func() -> void: get_tree().quit(), UiTheme.PRINT_INK))
	return bar


## Along the foot, a band of the ink: the shop with the points to spend there, the
## achievements; the keys on the right.
func _cover_foot() -> Control:
	var band := PanelContainer.new()
	var face := StyleBoxFlat.new()
	face.bg_color = UiTheme.PRINT_INK
	face.content_margin_left = COVER_MARGIN
	face.content_margin_right = COVER_MARGIN
	band.add_theme_stylebox_override("panel", face)
	band.custom_minimum_size.y = 112.0
	var row := UiKit.hbox(18)
	band.add_child(row)
	row.add_child(_cover_link("상점", func() -> void: go(SHOP), UiTheme.PRINT_PAPER))
	var coin := GradeCoin.make("P", 26.0)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(coin)
	var points := UiKit.number(_points_text(), 30, UiTheme.ACCENT)
	points.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(points)
	row.add_child(_cover_divider(UiTheme.PRINT_PAPER))
	row.add_child(_cover_link("업적", func() -> void: go(ACHIEVEMENTS), UiTheme.PRINT_PAPER))
	row.add_child(UiKit.spacer(0.0, 0.0, true))
	for hint: Array in [["↑ ↓", "이동"], ["ENTER", "선택"], ["ESC", "타이틀"]]:
		row.add_child(_cover_key(str(hint[0])))
		var what := UiKit.label(str(hint[1]), 22, UiTheme.PRINT_PAPER, 700)
		what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(what)
		row.add_child(UiKit.spacer(10.0))
	return band


## A key as printed: its name in an outlined box.
func _cover_key(word: String) -> Control:
	var cap := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.border_color = Color(UiTheme.PRINT_PAPER, 0.7)
	box.set_border_width_all(2)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 2.0
	box.content_margin_bottom = 2.0
	cap.add_theme_stylebox_override("panel", box)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.add_child(UiKit.latin(word, 26, UiTheme.PRINT_PAPER))
	return cap


func _cover_divider(colour: Color) -> Control:
	var d := ColorRect.new()
	d.color = Color(colour, 0.3)
	d.custom_minimum_size = Vector2(2.0, 30.0)
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return d


## Words that are a way somewhere, in the ink; under the pointer a red stroke under them.
func _cover_link(word: String, action: Callable, colour: Color) -> Button:
	return UiKit.text_link(word, action, colour, 25)


## A picture filling its frame, at its own brightness.
func _cover_photo() -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A mode's line: large with its caption, what it is and the double line when chosen; a step
## smaller over a hairline when not. Every line keeps its place: the chosen one is always the
## same height and the others another, so choosing never moves the picture or the list's foot
## (and the pointer stays on the line it chose).
func _cover_row(i: int) -> Button:
	var spec: Array = MODES[i]
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.set_meta(&"word", str(spec[0]))
	var empty := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(state, empty)
	var chosen := UiKit.vbox(0)
	chosen.name = "Chosen"
	chosen.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(chosen)
	chosen.add_child(UiKit.spacer(0.0, 10.0))
	chosen.add_child(UiKit.latin(str(spec[1]), 24, UiTheme.PRINT_RED, true))
	var line := UiKit.hbox(0)
	chosen.add_child(line)
	var big := UiKit.heading(str(spec[0]), 112, UiTheme.PRINT_INK)
	big.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	big.add_theme_constant_override("line_spacing", -18)
	line.add_child(big)
	var arrow := UiKit.icon("arrow-right", 58.0, UiTheme.PRINT_RED)
	line.add_child(arrow)
	chosen.add_child(UiKit.label(str(spec[2]), 28, Color(UiTheme.PRINT_INK, 0.78), 500))
	chosen.add_child(UiKit.spacer(0.0, 0.0, true))
	var rule := PrintRule.make(UiTheme.PRINT_INK, 84.0, -1)
	rule.name = "Rule"
	chosen.add_child(rule)
	var plain := UiKit.vbox(0)
	plain.name = "Plain"
	plain.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(plain)
	plain.add_child(UiKit.spacer(0.0, 0.0, true))
	var small := UiKit.heading(str(spec[0]), 50, UiTheme.PRINT_INK)
	plain.add_child(small)
	plain.add_child(UiKit.spacer(0.0, 0.0, true))
	var hair := ColorRect.new()
	hair.color = Color(UiTheme.PRINT_INK, 0.2)
	hair.custom_minimum_size.y = 2.0
	plain.add_child(hair)
	for n: Node in b.find_children("*", "Control", true, false):
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.mouse_entered.connect(func() -> void: _choose(i))
	b.pressed.connect(func() -> void: _enter(i))
	return b


const CHOSEN_HEIGHT := 296.0
const PLAIN_HEIGHT := 124.0


## Makes a mode the chosen one: its line large, its picture in.
func _choose(i: int, animate: bool = true) -> void:
	var changed := i != _pick or not animate
	_pick = i
	for k: int in _rows.size():
		var on := k == i
		var row := _rows[k]
		row.custom_minimum_size.y = CHOSEN_HEIGHT if on else PLAIN_HEIGHT
		(row.get_node(^"Chosen") as Control).visible = on
		(row.get_node(^"Plain") as Control).visible = not on
	if not changed:
		return
	if animate:
		GameAudio.ui(get_tree(), "ui/move")
		(_rows[i].get_node(^"Chosen/Rule") as PrintRule).sweep()
	var picture := load("res://ui/art/%s.jpg" % str(MODES[i][3])) as Texture2D
	if _photo_front.texture != null and animate:
		_photo_back.texture = _photo_front.texture
		_photo_front.modulate.a = 0.0
		_photo_front.texture = picture
		var tween := create_tween()
		tween.tween_property(_photo_front, "modulate:a", 1.0, 0.22)
	else:
		_photo_front.texture = picture


## Opens a mode.
func _enter(i: int) -> void:
	go(dock_path(str(MODES[i][4])))


func _unhandled_input(event: InputEvent) -> void:
	if _cover and not _rows.is_empty() and event.is_pressed() and not event.is_echo():
		if event.is_action("ui_down"):
			_choose((_pick + 1) % MODES.size())
			get_viewport().set_input_as_handled()
			return
		if event.is_action("ui_up"):
			_choose((_pick + MODES.size() - 1) % MODES.size())
			get_viewport().set_input_as_handled()
			return
		if event.is_action("ui_accept"):
			get_viewport().set_input_as_handled()
			_enter(_pick)
			return
	super(event)


## The club (the one managed, the career's, or the first of the league's) and its best hitter.
func _featured() -> Array:
	var team: Team = null
	var player: Player = null
	var season: Season = null
	if CareerSession.career_season != null and LeagueSession.season == null:
		var cs := CareerSession.career_season
		season = cs.season
		team = cs.season.teams.get(cs.career.team_id)
		player = cs.career.player
	elif LeagueSession.season != null:
		season = LeagueSession.season
		team = season.teams[season.my_team]
		# On a game day the man who starts it (ui2.md, 2026-12-06: the poster says who the next
		# game's man is).
		var g := season.my_game_today()
		if g != null and not g.played:
			player = team.starter_ahead(0)
	else:
		team = _clubs[0] if not _clubs.is_empty() else null
	if team != null and player == null:
		var best := -1.0
		for p: Player in team.first_team():
			var value := p.batting.contact() + p.batting.power() if not p.is_pitcher() else 0.0
			if value > best:
				best = value
				player = p
	return [team, player, season]


# --- The match-day poster ---


## The home with a league or a career going, as a match-day poster (coach.md): the park wide, the
## club's player large on the right with his shoulders cut by the frame and his number behind
## him in the club's colour; on the left, on one line down the page, the two clubs, where and
## when, the way into the game, and the man's name; the modes a short row along the foot.
func _build_poster() -> void:
	var pick := _featured()
	var team: Team = pick[0]
	var player: Player = pick[1]
	var season: Season = pick[2]
	var ground := ArtLook.ground(self, &"poster")
	if player != null and ground.get_node_or_null(^"Star") == null:
		var number := UiKit.latin("%d" % player.number, 600, Color(team.primary.lightened(0.15), 0.3), true)
		number.name = "Number"
		number.anchor_left = 0.5
		number.anchor_right = 1.0
		number.anchor_top = 0.02
		number.anchor_bottom = 0.75
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		number.add_theme_constant_override("shadow_offset_y", 0)
		number.add_theme_constant_override("outline_size", 0)
		ground.add_child(number)
		ground.move_child(number, 0)
		var stage := PlayerStage.make(0.0, 0.0, PlayerStage.Framing.POSTER)
		stage.name = "Star"
		stage.turning = false
		stage.rest_angle = 0.38
		stage.anchor_left = 0.4
		stage.anchor_right = 1.16
		stage.anchor_top = 0.05
		stage.anchor_bottom = 1.0
		# Held in his own moment, not standing (ui2.md, 2026-12-06: every club's man stood the
		# same way): a pitcher's set with the glove at his chest, a batter's stance with his
		# hands and the bat by his face.
		stage.pose = &"glove" if player.is_pitcher() or player.primary_position() == Position.Kind.P else &"bat"
		stage.show_player(player, team)
		ground.add_child(stage)
		ground.move_child(stage, 1)
	var row := UiKit.hbox(0)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)
	var left := UiKit.vbox(10)
	left.custom_minimum_size.x = 860.0
	row.add_child(left)
	row.add_child(UiKit.spacer(0.0, 0.0, true))
	# (A career alone in progress: the way back to it first, the modes after — ui.md, 2026-12-02:
	# the home had shown a first visit's four modes beside the career's man.)
	var career_only := LeagueSession.season == null and CareerSession.career_season != null
	if LeagueSession.season != null:
		_poster_match(left, LeagueSession.season)
	else:
		_poster_career(left, CareerSession.career_season)
	left.add_child(UiKit.spacer(0.0, 0.0, true))
	if player != null and not career_only:
		_poster_name(left, team, player, season)
	_poster_nav(left)


## The next game of the club managed: the two clubs, one above the other, their records, where,
## and the way in.
func _poster_match(parent: Control, s: Season) -> void:
	var mine: Team = s.teams[s.my_team]
	var g := s.my_game_today()
	var today := g != null and not g.played
	if not today:
		g = null
		for sched: Schedule in s.schedules:
			for each: ScheduledGame in sched.games:
				if not each.played and each.involves(mine.id) and (g == null or each.day < g.day):
					g = each
	var d := s.division_of(s.my_team)
	var colour: Color = UiTheme.MODE_COLOURS["league"]
	# (In Korean: whether there is a game to play today comes first — text.md, 2026-12-02.)
	var caption := UiKit.label("오늘 경기 · 시즌 %d일차" % (s.day + 1) if today else ("다음 경기 · 시즌 %d일차" % (g.day + 1) if g != null else "시즌 종료"), 22, colour, 700)
	parent.add_child(caption)
	parent.add_child(UiKit.label("%s · %d년 시즌" % [LeagueScreen.league_name(s, d), s.season_year], 18, UiTheme.DIM, 600))
	parent.add_child(UiKit.spacer(0.0, 18.0))
	if g == null:
		parent.add_child(_poster_club(mine, s))
	else:
		var other: Team = s.teams[g.opponent_of(mine.id)]
		parent.add_child(_poster_club(mine, s))
		var vs := UiKit.latin("VS", 40, Color(1, 1, 1, 0.55), true)
		vs.custom_minimum_size.x = 124.0
		vs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		parent.add_child(vs)
		parent.add_child(_poster_club(other, s))
		parent.add_child(UiKit.spacer(0.0, 6.0))
		parent.add_child(UiKit.label("%s  ·  %s" % ["홈 경기" if g.home == mine.id else "원정 경기", MatchScene.home_def(s.teams[g.home]).name], 20, UiTheme.INK, 600))
	parent.add_child(UiKit.spacer(0.0, 14.0))
	var actions := UiKit.hbox(14)
	parent.add_child(actions)
	# On a game day the one thing to do, as a ticket into the park; on a day off, the league's
	# menu, an ordinary button (ui.md, 2026-12-02: the glossy red "리그로 이동" was the loudest
	# thing on the screen and only opened a menu).
	if today:
		actions.add_child(TicketButton.make("경기 준비", func() -> void: go(LeagueSession.SCREEN), 340.0))
	else:
		actions.add_child(UiKit.button("리그로 이동", func() -> void: go(LeagueSession.SCREEN), "caret-right"))
	actions.add_child(UiKit.button("라인업", func() -> void:
		LeagueScreen.open_tab = "lineup"
		go(LeagueSession.SCREEN), "list-numbers"))


## A club on the poster: its emblem, its name large, its record under it.
func _poster_club(team: Team, s: Season) -> Control:
	var box := UiKit.hbox(18)
	box.add_child(UiKit.club_mark(team, 108.0))
	var words := UiKit.vbox(-4)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(words)
	words.add_child(UiKit.heading(team.name, 58))
	var d := s.division_of(team.id)
	var standing := s.standings[d].row(team.id)
	if standing != null:
		words.add_child(UiKit.label("%d승 %d패 %d무  ·  %d위" % [standing.wins, standing.losses, standing.ties, s.standings[d].rank_of(team.id)], 18, UiTheme.DIM, 600))
	return box


## A career alone in progress: where it is, and the way back into it.
func _poster_career(parent: Control, cs: CareerSeason) -> void:
	var colour: Color = UiTheme.MODE_COLOURS["career"]
	var c := cs.career
	parent.add_child(UiKit.latin("CAREER · %d" % cs.season.season_year, 22, colour, true))
	parent.add_child(UiKit.heading(c.player.name, 64))
	var team: Team = cs.season.teams.get(c.team_id)
	var where := team.name if team != null else ""
	parent.add_child(UiKit.label("%s  ·  %s  ·  OVR %s" % [where, Position.name_of(c.player.primary_position()), UiTheme.shown_text(ClubRules.overall_of(c.player, cs.season))], 20, UiTheme.INK, 600))
	parent.add_child(UiKit.spacer(0.0, 18.0))
	var actions := UiKit.hbox(14)
	parent.add_child(actions)
	actions.add_child(TicketButton.make("커리어 계속", func() -> void: go(dock_path("career")), 360.0))
	actions.add_child(UiKit.button("선수 카드", func() -> void: PlayerCard.open_for(self, c.player, cs.season), "identification-card"))


## The man on the poster: his number and name as on his back, his place, the way to his card.
func _poster_name(parent: Control, team: Team, player: Player, season: Season) -> void:
	var row := UiKit.hbox(18)
	parent.add_child(row)
	var number := UiKit.latin("%d" % player.number, 92, team.primary.lightened(0.35), true)
	number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(number)
	var words := UiKit.vbox(-4)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	var today := season != null and season == LeagueSession.season and player.is_pitcher() and season.my_game_today() != null and not season.my_game_today().played
	words.add_child(UiKit.label("오늘 선발" if today else "대표 선수", 17, UiTheme.ACCENT, 700))
	words.add_child(UiKit.heading(player.name, 50))
	var ovr := ClubRules.overall_of(player, season)
	words.add_child(UiKit.label("%s  ·  %s  ·  OVR %s" % [team.name, Position.name_of(player.primary_position()), UiTheme.shown_text(ovr)], 18, UiTheme.DIM, 600))
	var card := UiKit.button("선수 카드", func() -> void: PlayerCard.open_for(self, player, season), "identification-card")
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(card)


## The modes as a short row along the foot (a first visit has them large above).
func _poster_nav(parent: Control) -> void:
	parent.add_child(UiKit.spacer(0.0, 10.0))
	var row := UiKit.hbox(26)
	parent.add_child(row)
	var colours := UiTheme.MODE_COLOURS
	for spec: Array in [["친선 경기", "quick", QUICK, false], ["리그", "league", dock_path("league"), LeagueSession.season != null],
		["커리어", "career", dock_path("career"), CareerSession.career_season != null], ["연습", "practice", PRACTICE, false]]:
		var path := str(spec[2])
		var words := str(spec[0]) + ("  ●" if bool(spec[3]) else "")
		row.add_child(ArtLook.text_button(words, colours[str(spec[1])], func() -> void: go(path), 20))


## Loads a save and opens its screen.
static func load_slot(from: Node, slot: String, mode: String) -> bool:
	if mode == "career":
		var cs := SaveIO.load_career(slot)
		if cs == null:
			return false
		CareerSession.career_season = cs
		CareerSession.career = cs.career
		CareerSession.season = cs.season
		CareerSession.slot = slot
		if from.is_inside_tree():
			Loading.go(from.get_tree(), CareerSession.HUB)
		return true
	var s := SaveIO.load_league(slot)
	if s == null:
		return false
	# A league saved before the second teams had their own league gets one from here on.
	if s.farm == null and s.history == null and s.phase == Season.Phase.REGULAR:
		s.farm = FarmLeague.for_season(s)
	LeagueSession.season = s
	LeagueSession.slot = slot
	if from.is_inside_tree():
		Loading.go(from.get_tree(), LeagueSession.SCREEN)
	return true
