class_name HubScreen
extends Screen
## Home (docs/04 section 5): a match-day poster (the design review, 2026-12-01; chosen 12-02):
## the club's player large on the right, the next game down the left, the modes along the foot;
## a first visit's left side the four modes with how each starts.

var _clubs: Array[Team] = []


func setup() -> void:
	vantage = &"home"
	back = TITLE
	dock_id = "hub"
	hints = [["ESC", "타이틀 화면"], ["CLICK", "선택"]]


func build() -> void:
	if _clubs.is_empty():
		_clubs = RosterIO.load_pack(LeagueSession.PACK)
	_build_poster()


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


## The home as a match-day poster (coach.md): the park wide, the club's player large on the
## right with his shoulders cut by the frame and his number behind him in the club's colour; on
## the left, on one line down the page, the two clubs, where and when, the way into the game,
## and the man's name; the modes a short row along the foot. With no league going (a first
## visit), the left side is the modes themselves, each with how it starts.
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
	if LeagueSession.season != null:
		_poster_match(left, LeagueSession.season)
	else:
		_poster_modes(left)
	left.add_child(UiKit.spacer(0.0, 0.0, true))
	if player != null:
		_poster_name(left, team, player, season)
	if LeagueSession.season != null:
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
	var caption := UiKit.latin(("MATCH DAY · DAY %d" % (s.day + 1)) if today else ("NEXT GAME · DAY %d" % (g.day + 1) if g != null else "SEASON OVER"), 22, colour, true)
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
	var actions := UiKit.hbox(12)
	parent.add_child(actions)
	var play := UiKit.button("경기 준비" if today else "리그로 이동", func() -> void: go(LeagueSession.SCREEN), "play", "primary", 320.0)
	play.add_theme_font_size_override("font_size", 28)
	actions.add_child(play)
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


## A first visit: the four ways to play, each with what it is and how it starts.
func _poster_modes(parent: Control) -> void:
	parent.add_child(UiKit.latin("PRO BASEBALL MONEYBALL", 22, UiTheme.BRAND, true))
	parent.add_child(UiKit.heading("플레이 모드", 52))
	parent.add_child(UiKit.spacer(0.0, 12.0))
	var colours := UiTheme.MODE_COLOURS
	for spec: Array in [
		["친선 경기", "EXHIBITION", "두 구단을 골라 바로 한 경기", "quick", QUICK],
		["리그 모드", "LEAGUE", "구단을 맡아 한 시즌 운영", "league", dock_path("league")],
		["전설의 시작", "CAREER", "선수 한 명으로 고교부터 은퇴까지", "career", dock_path("career")],
		["연습 모드", "PRACTICE", "타격 · 투구 연습", "practice", PRACTICE]]:
		var path := str(spec[4])
		var colour: Color = colours[str(spec[3])]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0.0, 92.0)
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color(colour, 0.16) if state.begins_with("hover") else Color(0.03, 0.035, 0.05, 0.55)
			box.border_width_left = 6
			box.border_color = colour
			if state == "focus":
				box.bg_color = Color(0, 0, 0, 0)
				box.border_width_left = 0
			b.add_theme_stylebox_override(state, box)
		b.pressed.connect(func() -> void: go(path))
		b.set_meta(&"word", str(spec[0]))
		var line := UiKit.hbox(16)
		line.set_anchors_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 26.0
		line.offset_right = -22.0
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(line)
		var words := UiKit.vbox(-2)
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(words)
		words.add_child(UiKit.latin(str(spec[1]), 16, colour, true))
		words.add_child(UiKit.heading(str(spec[0]), 34))
		var about := UiKit.label(str(spec[2]), 17, UiTheme.DIM, 600)
		about.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(about)
		var go_mark := UiKit.icon("caret-right", 28.0, colour)
		go_mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(go_mark)
		for n: Node in line.find_children("*", "Control", true, false):
			(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(b)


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
	words.add_child(UiKit.latin("FRANCHISE PLAYER", 17, UiTheme.ACCENT, true))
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
		["전설의 시작", "career", dock_path("career"), CareerSession.career_season != null], ["연습", "practice", PRACTICE, false]]:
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
