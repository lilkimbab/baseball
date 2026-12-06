class_name SettingsScreen
extends Screen
## Settings (docs/04 section 6): game, screen, sound and what the match screen
## shows, a group at a time. Saved as soon as they change; the screen ones take effect at once.

const GROUPS: Array[Array] = [["game", "게임", "baseball"], ["screen", "화면", "monitor"], ["sound", "소리", "speaker-high"], ["show", "표시", "eye"]]

static var group := "game"


func setup() -> void:
	heading = "환경 설정"
	heading_latin = "OPTIONS"
	heading_icon = "gear-six"
	vantage = &"stands"
	dock_id = "settings"


func build() -> void:
	# An opaque calm ground: the settings read by their spacing and the values lined up on the
	# right; the park shows only in the previews of what a setting does (ui2.md, 2026-12-06).
	ArtLook.ground(self, &"slate")
	Settings.ensure_loaded()
	var columns := UiKit.hbox(20)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(columns)
	var side := panel("분류", "list-bullets", columns, 300.0, "CATEGORY")
	for g: Array in GROUPS:
		var id := str(g[0])
		var b := GameButton.make(str(g[1]), func() -> void:
			group = id
			refresh(), str(g[2]), "segment")
		b.toggle_mode = true
		b.button_pressed = id == group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 56.0
		b.add_theme_font_size_override("font_size", 22)
		side.body.add_child(b)
	side.body.add_child(UiKit.rule())
	side.body.add_child(UiKit.label("변경 즉시 저장", 15, UiTheme.DIM, 500))
	# (Both panels as tall as what is in them: no half-empty plates, the user, 2026-11-23.)
	side.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var names := {"game": "게임", "screen": "화면", "sound": "소리", "show": "경기 화면 표시"}
	var icons := {"game": "baseball", "screen": "monitor", "sound": "speaker-high", "show": "eye"}
	var main := panel(str(names[group]), str(icons[group]), columns, 0.0, str({"game": "GAMEPLAY", "screen": "DISPLAY", "sound": "AUDIO", "show": "HUD"}[group]))
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	match group:
		"game":
			var levels: Array = []
			for id: String in Difficulty.IDS:
				levels.append(id)
			_pick(main, "난이도", "어려울수록 보상 증가", levels, Difficulty.NAMES, Settings.difficulty, func(v: String) -> void: Settings.difficulty = v)
			_pick(main, "기본 이닝", "친선 경기 기본값", ["3", "6", "9"], ["3이닝", "6이닝", "9이닝"], str(Settings.innings), func(v: String) -> void: Settings.innings = int(v))
			_switch(main, "투구 시간 제한", "시간 초과 시 볼 (KBO 2025)", Settings.pitch_clock, func(on: bool) -> void: Settings.pitch_clock = on)
			_switch(main, "우리 팀 자동 교체", "켜면 컴퓨터도 교체 결정", Settings.auto_changes, func(on: bool) -> void: Settings.auto_changes = on)
			_pick(main, "감독 지휘 중 직접 플레이 횟수", "결정적인 순간에 직접 나서는 횟수", ["0", "3", "5", "-1"], ["0", "3", "5", "무제한"], str(Settings.interventions), func(v: String) -> void: Settings.interventions = int(v))
			_pick(main, "수비 방식", "수동: WASD 이동 · Space 다이빙", ["0", "1"], ["자동", "수동"], "1" if Settings.manual_fielding else "0", func(v: String) -> void: Settings.manual_fielding = v == "1")
			_pick(main, "수비 카메라", "", ["eyes", "shoulder"], ["1인칭", "어깨 뒤"], Settings.fielding_view, func(v: String) -> void: Settings.fielding_view = v)
			_switch(main, "커리어 투수: 전 타자 상대", "끄면 중요한 장면만 직접 투구", Settings.pitch_all, func(on: bool) -> void: Settings.pitch_all = on)
		"screen":
			_switch(main, "전체 화면", "끄면 창 모드", Settings.fullscreen, func(on: bool) -> void: Settings.fullscreen = on)
			var res_ids: Array = []
			var res_names: Array = []
			for i: int in Settings.RESOLUTIONS.size():
				res_ids.append(str(i))
				res_names.append("%d×%d" % [Settings.RESOLUTIONS[i].x, Settings.RESOLUTIONS[i].y])
			_pick(main, "해상도", "창 모드의 크기", res_ids, res_names, str(Settings.resolution), func(v: String) -> void: Settings.resolution = int(v))
			_pick(main, "품질", "낮을수록 빠름", ["0", "1", "2"], ["낮음", "보통", "높음"], str(Settings.quality), func(v: String) -> void: Settings.quality = int(v))
			_pick(main, "FSR 2", "프레임 향상", ["0", "1", "2", "3"], ["끄기", "품질", "균형", "네이티브 해상도"], str(Settings.upscale), func(v: String) -> void: Settings.upscale = int(v))
			_pick(main, "동적 해상도", "FSR 2 품질·균형에서 해상도 자동 조절", ["1", "0"], ["켜기", "끄기"], "1" if Settings.dynamic_resolution else "0", func(v: String) -> void: Settings.dynamic_resolution = v == "1")
			_pick(main, "최대 프레임 속도", "", ["30", "60", "0"], ["30 FPS", "60 FPS", "제한 없음"], str(Settings.fps_limit), func(v: String) -> void: Settings.fps_limit = int(v))
			_pick(main, "메뉴 글꼴", "변경 시 화면 새로고침", ["nexon_lv2", "paperlogy", "football", "nanum_neo", "score", "dos_gothic", "dos_saemmul", "sam3"], ["넥슨 Lv.2", "페이퍼로지", "풋볼고딕", "나눔스퀘어", "에스코어", "도스고딕", "도스샘물", "삼국지3"], Settings.menu_font, func(v: String) -> void:
				Settings.menu_font = v
				UiTheme.set_menu_family(v)
				# Everything on screen was drawn in the old face.
				get_tree().reload_current_scene.call_deferred())
		"sound":
			var levels: Array[String] = ["0.0", "0.4", "0.7", "0.9", "1.0"]
			var level_names := ["끔", "작게", "조금 작게", "보통", "크게"]
			var near := func(v: float) -> String:
				var best: String = levels[0]
				for l: String in levels:
					if absf(float(l) - v) < absf(float(best) - v):
						best = l
				return best
			_pick(main, "전체 볼륨", "", levels, level_names, near.call(Settings.volume), func(v: String) -> void:
				Settings.volume = float(v)
				GameAudio.apply_volumes())
			_pick(main, "음악", "메뉴 음악과 팡파르", levels, level_names, near.call(Settings.music_volume), func(v: String) -> void:
				Settings.music_volume = float(v)
				GameAudio.apply_volumes())
			_pick(main, "관중", "관중 함성·응원가·북", levels, level_names, near.call(Settings.crowd_volume), func(v: String) -> void:
				Settings.crowd_volume = float(v)
				GameAudio.apply_volumes())
			_pick(main, "효과음", "타격·포구·발소리", levels, level_names, near.call(Settings.sfx_volume), func(v: String) -> void:
				Settings.sfx_volume = float(v)
				GameAudio.apply_volumes())
			_pick(main, "음성", "심판 콜과 캐스터", levels, level_names, near.call(Settings.voice_volume), func(v: String) -> void:
				Settings.voice_volume = float(v)
				GameAudio.apply_volumes())
			_switch(main, "심판 음성", "볼·스트라이크 등 판정 음성", Settings.voices, func(on: bool) -> void: Settings.voices = on)
		"show":
			_switch(main, "낙하 지점", "뜬공이 떨어질 자리", Settings.landing_spot, func(on: bool) -> void: Settings.landing_spot = on)
			_switch(main, "투구 도착 지점", "던진 공이 홈 플레이트를 지난 자리", Settings.pitch_marker, func(on: bool) -> void: Settings.pitch_marker = on)
			_switch(main, "명장면 슬로모션", "아슬아슬한 플레이 다시 보기", Settings.highlights, func(on: bool) -> void: Settings.highlights = on)
			_switch(main, "중계 연출", "경기 전 소개·이닝 교대·다시 보기", Settings.broadcast, func(on: bool) -> void: Settings.broadcast = on)
	_previews(columns)


## What the settings that change the picture look like, from a real game (the design review,
## 2026-12-01: the fielding camera and the markers are shown, not only named): the fielding
## camera as chosen, the same play from the other one beside it; the fly ball's landing spot
## and the pitch's crossing marker.
func _previews(columns: Control) -> void:
	var shots: Array = []
	match group:
		"game":
			var eyes := Settings.fielding_view == "eyes"
			shots = [["fielding_eyes" if eyes else "fielding_shoulder", "%s  ·  현재" % ("선수 눈" if eyes else "어깨 뒤")],
				["fielding_shoulder" if eyes else "fielding_eyes", "%s" % ("어깨 뒤" if eyes else "선수 눈")]]
		"show":
			shots = [["landing_spot", "낙하 지점 원  ·  %s" % ("켜짐" if Settings.landing_spot else "꺼짐")],
				["pitch_marker", "투구 도착 지점 고리  ·  %s" % ("켜짐" if Settings.pitch_marker else "꺼짐")]]
	if shots.is_empty():
		return
	var p := panel("미리보기", "eye", columns, 520.0, "PREVIEW")
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	for shot: Array in shots:
		var texture := load("res://ui/previews/%s.jpg" % shot[0]) as Texture2D
		if texture == null:
			continue
		var image := TextureRect.new()
		image.texture = texture
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.custom_minimum_size = Vector2(480.0, 480.0 * texture.get_height() / texture.get_width())
		p.body.add_child(image)
		var words := UiKit.label(str(shot[1]), 15, UiTheme.INK, 600)
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p.body.add_child(words)


## One setting: its name and a line about it on the left, the control on the right.
func _setting(main: GlassPanel, label: String, about: String, control: Control) -> void:
	var r := UiKit.hbox(16)
	r.custom_minimum_size.y = 64.0
	main.body.add_child(r)
	var words := UiKit.vbox(0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_child(UiKit.heading(label, 22))
	if about != "":
		words.add_child(UiKit.label(about, 15, UiTheme.DIM, 500))
	r.add_child(words)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(control)
	main.body.add_child(UiKit.rule())


func _pick(main: GlassPanel, label: String, about: String, ids: Array, labels: Array, current: String, setter: Callable) -> void:
	_setting(main, label, about, UiKit.segmented(ids, labels, current, func(v: String) -> void: _change(func() -> void: setter.call(v))))


func _switch(main: GlassPanel, label: String, about: String, on: bool, setter: Callable) -> void:
	_setting(main, label, about, Switch.make(on, func(now: bool) -> void: _change(func() -> void: setter.call(now))))


func _change(change: Callable) -> void:
	change.call()
	Settings.save_file()
	if is_inside_tree():
		Settings.apply(get_tree())
