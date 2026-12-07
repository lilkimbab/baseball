class_name HubScreen
extends Screen
## Home (docs/04 section 5). Rebuilt 2026-12-07: the printed programme cover read "like a report,
## not a game" (the user) beside the homes of Pro Spirit, 컴프야 and 2K14, which all stand in the
## live park with dark plates, picture tiles for the modes and the season's state. One layout now,
## whatever is going, in the same top bar and foot as every menu: the live park behind; the club's
## man large on the right, held in his own moment, his name on a broadcast plate; on the left one
## card with the thing to do now — today's game of the league, the career's next step, the newest
## save to continue, or a quick game; along the foot the parts of the game as picture tiles.

var _clubs: Array[Team] = []
var _tiles: Array[ModeTile] = []
## What has the keyboard's focus when the home opens (the card's ticket).
var _first: Control
## A tile to give the focus instead (the capture tool's --tile), -1 for the card's ticket.
static var focus_tile := -1

## The parts of the game along the foot: id, word, Latin caption, picture.
const TILES: Array[Array] = [
	["quick", "친선 경기", "EXHIBITION", "exhibition"],
	["league", "리그", "LEAGUE", "league"],
	["career", "커리어", "CAREER", "career"],
	["practice", "연습", "PRACTICE", "practice"],
	["shop", "상점", "STORE", "shop"],
]
## The card on the left and the tiles' height (laid out for 1080 lines).
const CARD_WIDTH := 820.0
const TILE_HEIGHT := 200.0


func setup() -> void:
	vantage = &"home"
	back = TITLE
	dock_id = "hub"
	show_tabs = false
	hints = [["← → ↑ ↓", "이동"], ["ENTER", "선택"], ["ESC", "타이틀 화면"]]


func build() -> void:
	if _clubs.is_empty():
		_clubs = RosterIO.load_pack(LeagueSession.PACK)
	var pick := _featured()
	var team: Team = pick[0]
	var player: Player = pick[1]
	var season: Season = pick[2]
	var role: String = pick[3]
	var ground := ArtLook.ground(self, &"home")
	if team != null and player != null and ground.get_node_or_null(^"Star") == null:
		_stage(ground, team, player)
	_first = null
	var main := UiKit.hbox(0)
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(main)
	var left := UiKit.vbox(0)
	left.custom_minimum_size.x = CARD_WIDTH
	main.add_child(left)
	left.add_child(_card_now())
	main.add_child(UiKit.spacer(0.0, 0.0, true))
	if team != null and player != null:
		var right := UiKit.vbox(0)
		main.add_child(right)
		right.add_child(UiKit.spacer(0.0, 0.0, true))
		right.add_child(_name_plate(team, player, season, role))
		right.add_child(UiKit.spacer(0.0, 18.0))
	content.add_child(_tile_row())
	if focus_tile >= 0 and focus_tile < _tiles.size():
		_first = _tiles[focus_tile]
	if _first != null:
		_first.call_deferred(&"grab_focus")


# --- The club's man ---


## The club, its man on the home, the season he is in and what he is to the player: the club
## managed (on a game day the man who starts it), the career's player, the newest save's club or
## career man (read once), or the club of the last quick game set up.
func _featured() -> Array:
	var team: Team = null
	var player: Player = null
	var season: Season = null
	var role := "대표 선수"
	if CareerSession.career_season != null and LeagueSession.season == null:
		var cs := CareerSession.career_season
		season = cs.season
		team = cs.season.teams.get(cs.career.team_id)
		player = cs.career.player
		role = "내 선수"
	elif LeagueSession.season != null:
		season = LeagueSession.season
		team = season.teams[season.my_team]
		# On a game day the man who starts it (ui2.md, 2026-12-06: the poster says who the next
		# game's man is).
		var g := season.my_game_today()
		if g != null and not g.played:
			player = team.starter_ahead(0)
			role = "오늘 선발"
	else:
		var saves := SaveIO.slots()
		var peek := _peek_save(saves[0]) if not saves.is_empty() else []
		if not peek.is_empty():
			team = peek[0]
			player = peek[1]
			season = peek[2]
			if player != null:
				role = "내 선수"
		if team == null and not _clubs.is_empty():
			var mine := QuickMatchScreen.away_index if QuickMatchScreen.side == "away" else QuickMatchScreen.home_index
			team = _clubs[clampi(mine, 0, _clubs.size() - 1)]
	if team != null and player == null:
		var best := -1.0
		for p: Player in team.first_team():
			var value := p.batting.contact() + p.batting.power() if not p.is_pitcher() else 0.0
			if value > best:
				best = value
				player = p
	return [team, player, season, role]


## The newest save read once for the home (its club, and a career's man, as saved; a save from
## before the club's id was kept, or of a club renamed since, has no other way to them): kept
## while it stays the newest. [club, career man or null, season], empty if it would not open.
static var _peek_key := ""
static var _peek: Array = []


static func _peek_save(m: Dictionary) -> Array:
	var key := "%s@%s" % [str(m.get("slot", "")), str(m.get("saved", 0))]
	if key == _peek_key:
		return _peek
	_peek_key = key
	_peek = []
	if str(m.get("mode", "")) == "career":
		var cs := SaveIO.load_career(str(m["slot"]))
		if cs != null and cs.season.teams.has(cs.career.team_id):
			_peek = [cs.season.teams[cs.career.team_id], cs.career.player, cs.season]
	else:
		var s := SaveIO.load_league(str(m["slot"]))
		if s != null and s.teams.has(s.my_team):
			_peek = [s.teams[s.my_team], null, s]
	return _peek


func _pack_club(id: String) -> Team:
	for t: Team in _clubs:
		if t.id == id:
			return t
	return null


## The man large on the right, held in his own moment (a batter's stance with the bat by his
## face, a pitcher's set), the park clear round him and his club's colour as a light behind.
func _stage(ground: Control, team: Team, player: Player) -> void:
	var glow := TextureRect.new()
	glow.name = "Glow"
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color(team.primary, 0.34), Color(team.primary, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.45)
	tex.fill_to = Vector2(1.0, 0.45)
	tex.width = 256
	tex.height = 256
	glow.texture = tex
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.anchor_left = 0.45
	glow.anchor_right = 1.0
	glow.anchor_top = 0.0
	glow.anchor_bottom = 0.85
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.add_child(glow)
	var stage := PlayerStage.make(0.0, 0.0, PlayerStage.Framing.POSTER)
	stage.name = "Star"
	stage.turning = false
	stage.rest_angle = 0.38
	stage.anchor_left = 0.42
	stage.anchor_right = 1.12
	stage.anchor_top = 0.04
	stage.anchor_bottom = 0.92
	stage.pose = &"glove" if player.is_pitcher() or player.primary_position() == Position.Kind.P else &"bat"
	stage.show_player(player, team)
	ground.add_child(stage)


## His name as a broadcast's lower third, kept thin (ui2.md, 2026-12-07: his face, his cap's
## mark and his hands on the bat are the picture; the plate only names him): his number on his
## club's colour, who he is on the dark plate, and a word to his card.
func _name_plate(team: Team, player: Player, season: Season, role: String) -> Control:
	var row := UiKit.hbox(0)
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	var block := PanelContainer.new()
	block.add_theme_stylebox_override("panel", UiTheme.flat(team.primary, 0, Color(0, 0, 0, 0), 0, 0.0))
	block.custom_minimum_size = Vector2(96.0, 0.0)
	var number := UiKit.latin("%d" % player.number, 54, Color.WHITE, true)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	block.add_child(number)
	row.add_child(block)
	var stripe := ColorRect.new()
	stripe.color = team.accent
	stripe.custom_minimum_size = Vector2(4.0, 0.0)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(stripe)
	var plate := PanelContainer.new()
	var face := UiTheme.flat(Color(0.03, 0.035, 0.05, 0.9), 0)
	face.content_margin_left = 20.0
	face.content_margin_right = 18.0
	face.content_margin_top = 9.0
	face.content_margin_bottom = 9.0
	plate.add_theme_stylebox_override("panel", face)
	row.add_child(plate)
	var line := UiKit.hbox(24)
	plate.add_child(line)
	var words := UiKit.vbox(-4)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(words)
	words.add_child(UiKit.label(role, 16, UiTheme.ACCENT, 700))
	words.add_child(UiKit.heading(player.name, 38))
	var ovr := ClubRules.overall_of(player, season)
	words.add_child(UiKit.label("%s  ·  %s  ·  OVR %s" % [team.name, Position.name_of(player.primary_position()), UiTheme.shown_text(ovr)], 17, UiTheme.DIM, 600))
	line.add_child(_link("선수 카드", func() -> void: PlayerCard.open_for(self, player, season)))
	return row


# --- The card on the left: the thing to do now ---


func _card_now() -> Control:
	if LeagueSession.season != null:
		return _league_card(LeagueSession.season)
	if CareerSession.career_season != null:
		return _career_card(CareerSession.career_season)
	var saves := SaveIO.slots()
	if not saves.is_empty():
		return _continue_card(saves[0])
	return _quick_card()


## A dark plate: what it is along its top (and on the right where it stands), then what is in
## it. Returns the plate, the column to fill (inside its margins) and the plate's own column
## (for a board from edge to edge, after the heading).
func _card(kicker: String, aside: String = "") -> Array:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UiTheme.flat(Color(0.05, 0.058, 0.08, 0.94), 4, Color(1.0, 1.0, 1.0, 0.08), 1))
	var outer := UiKit.vbox(0)
	card.add_child(outer)
	var head_pad := _pad(36.0, 22.0, 36.0, 18.0)
	outer.add_child(head_pad)
	var head := UiKit.hbox(12)
	head_pad.add_child(head)
	head.add_child(UiKit.heading(kicker, 32))
	head.add_child(UiKit.spacer(0.0, 0.0, true))
	if aside != "":
		var side_words := UiKit.label(aside, 20, UiTheme.DIM, 600)
		side_words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(side_words)
	var body_pad := _pad(36.0, 0.0, 36.0, 26.0)
	outer.add_child(body_pad)
	var column := UiKit.vbox(10)
	body_pad.add_child(column)
	return [card, column, outer]


static func _pad(left: float, top: float, right: float, bottom: float) -> MarginContainer:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", int(left))
	pad.add_theme_constant_override("margin_top", int(top))
	pad.add_theme_constant_override("margin_right", int(right))
	pad.add_theme_constant_override("margin_bottom", int(bottom))
	return pad


## Two clubs' board across the card from edge to edge, under its heading.
func _board(parts: Array, away: Team, home: Team, away_facts: Array[String], home_facts: Array[String], height: float) -> void:
	var outer: VBoxContainer = parts[2]
	var board := MatchupBoard.make(away, home, away_facts, home_facts, height)
	outer.add_child(board)
	outer.move_child(board, 1)


## A club's record (and, on a game day, its starter) for the board.
func _facts(team: Team, s: Season, starters: bool) -> Array[String]:
	var facts: Array[String] = []
	var d := s.division_of(team.id)
	var standing := s.standings[d].row(team.id)
	if standing != null:
		facts.append("%d승 %d패%s  ·  %d위" % [standing.wins, standing.losses, (" %d무" % standing.ties) if standing.ties > 0 else "", s.standings[d].rank_of(team.id)])
	if starters:
		var man := team.starter_ahead(0)
		if man != null:
			facts.append("선발 " + man.name)
	return facts


## The card's one thing to do: the brightest thing on the home, a light plate its end cut on the
## board's slant, its arrow in the brand's red.
func _ticket(words: String, action: Callable) -> ShapeButton:
	var b := ShapeButton.make(words, action, &"slant", 18.0, 320.0, 70.0, 28)
	b.top = Color(0.97, 0.94, 0.86)
	b.bottom = Color(0.9, 0.85, 0.74)
	b.ink = Color(0.12, 0.1, 0.12)
	b.mark = "arrow-right"
	b.mark_colour = UiTheme.BRAND
	return b


## A word that goes somewhere, a caret after it (the card's other ways, lighter than its ticket).
func _link(words: String, action: Callable) -> Button:
	var b := UiKit.text_link(words, action, UiTheme.INK, 23, true)
	b.icon = UiTheme.icon("caret-right")
	b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.add_theme_constant_override("icon_max_width", 18)
	b.add_theme_constant_override("h_separation", 6)
	for state: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(state, UiTheme.INK)
	return b


## A park's name after a small home plate.
func _park_line(park: String) -> Control:
	var row := UiKit.hbox(12)
	var mark := Control.new()
	mark.custom_minimum_size = Vector2(18.0, 20.0)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.draw.connect(func() -> void:
		mark.draw_colored_polygon(Shapes.points(&"plate", Rect2(1.0, 1.0, 16.0, 18.0), 7.0), UiTheme.INK))
	row.add_child(mark)
	var words := UiKit.label(park, 24, UiTheme.INK, 700)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	return row


## The card's foot: on the left what it is about (a park), on the right the ticket and the
## other ways (with nothing to lead, the ticket first).
func _foot(column: VBoxContainer, lead: Control, ticket: ShapeButton, links: Array[Control]) -> void:
	column.add_child(UiKit.spacer(0.0, 22.0 if lead != null else 14.0))
	var row := UiKit.hbox(26)
	column.add_child(row)
	if lead != null:
		lead.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(lead)
		row.add_child(UiKit.spacer(0.0, 0.0, true))
	row.add_child(ticket)
	_first = ticket
	for l: Control in links:
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)


## The league: today's game (or the next), the two clubs on the board, where, and the way in.
func _league_card(s: Season) -> Control:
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
	# (In Korean: whether there is a game to play today comes first — text.md, 2026-12-02.)
	var kicker := "오늘 경기" if today else ("다음 경기" if g != null else "시즌 종료")
	var day := (s.day if today else (g.day if g != null else s.day)) + 1
	var parts := _card(kicker, "%s  ·  %d일차" % [LeagueScreen.league_name(s, d), day])
	var column: VBoxContainer = parts[1]
	var lineup := _link("라인업", func() -> void:
		LeagueScreen.open_tab = "lineup"
		go(LeagueSession.SCREEN))
	var ticket := _ticket("경기 준비" if today else "리그로 이동", func() -> void: go(LeagueSession.SCREEN))
	if g == null:
		column.add_child(_club_line(mine, s))
		_foot(column, null, ticket, [lineup])
		return parts[0]
	var home: Team = s.teams[g.home]
	var away: Team = s.teams[g.opponent_of(home.id)]
	_board(parts, away, home, _facts(away, s, today), _facts(home, s, today), 232.0 if today else 204.0)
	_foot(column, _park_line(MatchScene.home_def(home).name), ticket, [lineup])
	return parts[0]


## One club alone (the season over): its emblem, name and record.
func _club_line(team: Team, s: Season) -> Control:
	var box := UiKit.hbox(22)
	box.add_child(UiKit.club_mark(team, 112.0))
	var words := UiKit.vbox(-2)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(words)
	words.add_child(UiKit.heading(team.name, 52))
	var d := s.division_of(team.id)
	var standing := s.standings[d].row(team.id)
	if standing != null:
		words.add_child(UiKit.label("%d승 %d패  ·  %d위" % [standing.wins, standing.losses, s.standings[d].rank_of(team.id)], 20, UiTheme.DIM, 600))
	return box


## A career alone: the man, his club and where he stands, and the way back in.
func _career_card(cs: CareerSeason) -> Control:
	var c := cs.career
	var team: Team = cs.season.teams.get(c.team_id)
	var parts := _card("커리어", "%d 시즌" % cs.season.season_year)
	var column: VBoxContainer = parts[1]
	var line := UiKit.hbox(24)
	column.add_child(line)
	if team != null:
		line.add_child(UiKit.club_mark(team, 128.0))
	var words := UiKit.vbox(-2)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(words)
	words.add_child(UiKit.heading(c.player.name, 64))
	words.add_child(UiKit.label("%s  ·  %s  ·  OVR %s" % [team.name if team != null else "", Position.name_of(c.player.primary_position()), UiTheme.shown_text(ClubRules.overall_of(c.player, cs.season))], 21, UiTheme.INK, 600))
	_foot(column, null, _ticket("커리어 계속", func() -> void: go(dock_path("career"))),
		[_link("선수 카드", func() -> void: PlayerCard.open_for(self, c.player, cs.season))])
	return parts[0]


## Nothing going but a save: the newest, to carry on where it was left.
func _continue_card(m: Dictionary) -> Control:
	var league := str(m.get("mode", "")) == "league"
	var colour: Color = UiTheme.MODE_COLOURS["league" if league else "career"]
	var peek := _peek_save(m)
	var club: Team = peek[0] if not peek.is_empty() else _pack_club(str(m.get("club_id", "")))
	var parts := _card("최근 저장", Time.get_datetime_string_from_unix_time(int(m.get("saved", 0)), true).substr(0, 16))
	var column: VBoxContainer = parts[1]
	var line := UiKit.hbox(24)
	column.add_child(line)
	if club != null:
		line.add_child(UiKit.club_mark(club, 128.0))
	var words := UiKit.vbox(-2)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(words)
	words.add_child(UiKit.latin("LEAGUE" if league else "CAREER", 24, colour, true))
	var title := UiKit.heading(str(m.get("club", m.get("team", ""))) if league else str(m.get("team", "")), 60)
	title.clip_text = true
	words.add_child(title)
	var facts: Array[String] = ["%d 시즌" % int(m.get("year", 0)), "%d일차" % int(m.get("day", 0))]
	var record: Array = m.get("record", [])
	if record.size() == 3:
		facts.append("%d승 %d패" % [int(record[0]), int(record[1])])
	if not league and club != null:
		facts.push_front(club.name)
	words.add_child(UiKit.label("  ·  ".join(facts), 22, UiTheme.INK, 600))
	var slot := str(m["slot"])
	var mode := str(m.get("mode", ""))
	_foot(column, null, _ticket("이어하기", func() -> void:
		if not load_slot(self, slot, mode):
			go(LOAD)),
		[_link("저장 목록", func() -> void: go(LOAD))])
	return parts[0]


## Nothing going and nothing saved: the quick game as last set up, ready to go.
func _quick_card() -> Control:
	if _clubs.size() < 2:
		var bare := _card("친선 경기")
		_foot(bare[1], null, _ticket("경기 준비", func() -> void: go(QUICK)), [])
		return bare[0]
	var away := _clubs[clampi(QuickMatchScreen.away_index, 0, _clubs.size() - 1)]
	var home := _clubs[clampi(QuickMatchScreen.home_index, 0, _clubs.size() - 1)]
	var parts := _card("바로 경기", "친선 경기")
	var none: Array[String] = []
	_board(parts, away, home, none, none, 180.0)
	_foot(parts[1], _park_line(MatchScene.home_def(home).name), _ticket("경기 준비", func() -> void: go(QUICK)), [])
	return parts[0]


# --- The parts of the game, along the foot ---


func _tile_row() -> Control:
	var row := UiKit.hbox(16)
	row.custom_minimum_size.y = TILE_HEIGHT
	_tiles.clear()
	for spec: Array in TILES:
		var id := str(spec[0])
		var tile := ModeTile.make(str(spec[1]), _tile_line(id), "", func() -> void: go(dock_path(id)), UiTheme.MODE_COLOURS[id], str(spec[2]), str(spec[3]))
		tile.status = _tile_status(id)
		tile.custom_minimum_size = Vector2(0.0, TILE_HEIGHT)
		row.add_child(tile)
		_tiles.append(tile)
	return row


## A short fact under a tile's name (where it stands, not what it is).
func _tile_line(id: String) -> String:
	match id:
		"league":
			var s := LeagueSession.season
			if s != null:
				return "%s  ·  %d일차" % [(s.teams[s.my_team] as Team).name, s.day + 1]
		"career":
			var cs := CareerSession.career_season
			if cs != null:
				return cs.career.player.name
		"shop":
			return "보유 %s P" % _points_text()
	return ""


func _tile_status(id: String) -> String:
	match id:
		"league":
			return "진행 중" if LeagueSession.season != null else ""
		"career":
			return "진행 중" if CareerSession.career_season != null else ""
	return ""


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
