class_name MatchScene
extends DuelScene
## Stage S5: a whole game. Each pitch is played out as in the duel, by the
## player or the computer; a ball in play is run by PlaySim and shown from its key frames;
## GameFlow and the Scorer keep the game. The player controls one team: he bats when it bats
## and pitches when it fields. Fielding and running are automatic for now (the throw and
## running controls of docs/04 2.3-2.4 come with stage S12's fielding motion).

## Seconds a finished play stays on screen before the result is applied.
const PLAY_TAIL := 0.9
## Pause between half-innings.
const TRANSITION := 2.0
## Puppet speed (m/s) above which the run cycle plays.
const RUN_POSE_SPEED := 0.8
## The catcher gives the sign for this long (s) before he sets up; his mitt goes for the
## ball over CATCHER_REACH_TIME s of its flight and CATCHER_REACH_PER_M s more for each metre
## the pitch misses his target, and is there CATCHER_SET_BEFORE s before the ball (it got
## there with the ball, still moving: a pitch half a metre off the target came in with the mitt
## 10-25 cm short of it, and the ball then jumped into it — the user, 2026-12-01: "sometimes
## the ball and his hand do not match"); a pitch arriving lower than BLOCK_BELOW (m) is
## blocked; framing draws a caught pitch at most FRAME_PULL (m) inward.
const SIGN_TIME := 1.2
const CATCHER_REACH_TIME := 0.08
const CATCHER_REACH_PER_M := 0.14
const CATCHER_SET_BEFORE := 0.04
const BLOCK_BELOW := 0.18
## How far in front of himself (m) the catcher holds his mitt in his crouch: his catching plane
## is 0.25 m ahead of where he is.
const CATCHER_MITT_AHEAD := 0.32
const FRAME_PULL := 0.04
## The catcher's target: shown over TARGET_SET_TIME s after the sign, at MITT_SHOWN (field: the
## middle of the zone on his catching plane); let down to MITT_REST (by his left knee, back off
## the plane the ball crosses, so that even a low pitch is reached for: resting on the plane, a
## pitch in the dirt arrived where it waited) from MITT_DROP_FROM s into the delivery over
## MITT_DROP_TIME s.
const TARGET_SET_TIME := 0.35
const MITT_SHOWN := Vector3(0.0, PitchDuel.CATCH_Y, 0.72)
const MITT_REST := Vector3(-0.18, PitchDuel.CATCH_Y - 0.22, 0.32)
const MITT_DROP_FROM := 0.15
const MITT_DROP_TIME := 0.45
## After this long (s) into a result the catcher is still, and is left as he is.
const CATCHER_SETTLED := 0.45
## The mitt's give as the ball goes in (m) and how long it takes to go and come back (s).
const CATCH_GIVE := 0.07
const CATCH_GIVE_TIME := 0.16
## Fielders drifting back slower than this (m/s) under a fly ball backpedal; faster, they turn
## and run. Running puppets turn at most TURN_RATE rad/s: a first step, not a snap.
## (Recorded: the CMU backward walks, which go no faster than this; quicker, he turns and runs.)
const BACKPEDAL_BELOW := 2.8
const TURN_RATE := 10.0


## Turns p toward `yaw` at `rate` rad/s at most: nobody faces about in a single frame.
func _turn(p: Puppet, yaw: float, rate: float = TURN_RATE) -> void:
	var gap := wrapf(yaw - p.rotation.y, -PI, PI)
	p.rotation.y += clampf(gap, -rate * _frame_time, rate * _frame_time)


## How fast (rad/s) a fielder squares up to a catch, a throw or a tag: half a turn in a
## seventh of a second. (These used to snap to the new facing in one frame: a fielder spun
## round 90 to 170 degrees between two frames 1.5 times a play.)
const QUICK_TURN := 22.0


## When a runner reaches the bag his slide is into (play seconds): the first moment his path is
## on it, kept for the moment.
var _bag_times: Dictionary = {}


func _at_bag(tl: PlayTimeline, key: String, m: PlayMoves.Moment) -> float:
	if _bag_times.has(m):
		return float(_bag_times[m])
	var bag := Vector2(m.at.x, m.at.y)
	var when := m.time
	while when < m.time + 1.5:
		var at := tl.position(key, when)
		if Vector2(at.x, at.y).distance_to(bag) < 0.25:
			break
		when += 0.02
	_bag_times[m] = when
	return when


## The recorded feet-first slide: seconds from its start to the lead foot on the bag, and how
## far (m) that foot is then in front of his hips.
func _slide_to_bag(lib: GestureMotion) -> float:
	return maxf(lib.seconds(&"slide_feet_first", &"start", &"bag"), 0.2)


func _slide_reach(lib: GestureMotion) -> float:
	var clip: JointClip = lib.clips[&"slide_feet_first"]
	var pose := clip.sample(clip.event(&"bag", 0.75))
	var hips: Vector3 = (pose[&"LeftUpperLeg"] + pose[&"RightUpperLeg"]) * 0.5
	var reach := 0.0
	for foot: StringName in [&"LeftFoot", &"RightFoot"]:
		reach = maxf(reach, -(pose[foot] as Vector3).z + hips.z)
	return clampf(reach, 0.0, 1.4)


## Recorded running by motion matching (approved proposal 4): the frame of the CMU runs that
## best fits where he is going — his speed and where the timeline has him in 0.2 and 0.4 s,
## in his own heading — played on and blended. False when the local pack has no recordings.
func _run_matched(p: Puppet, tl: PlayTimeline, key: String, t: float, here: Vector2, step: Vector2) -> bool:
	var soon := tl.position(key, t + 0.2)
	var later := tl.position(key, t + 0.4)
	return locomote(p, step / 0.1, Vector2(soon.x, soon.y) - here, Vector2(later.x, later.y) - here)


## Recorded locomotion for anyone on the move (the user, 2026-12-01: "take out the made-up
## motions and use real ones" — the walk to first after four balls, the home run's trot, the
## legs under a running catch, the scenes at the end of a game): the CMU frame that best fits a
## man moving at `vel` (m/s, field) who will have moved `soon` and `later` (m, field) in 0.2 and
## 0.4 s. False when the local pack has no recordings.
func locomote(p: Puppet, vel: Vector2, soon: Vector2, later: Vector2) -> bool:
	var frame := locomotion_frame(p, vel, soon, later)
	if frame.is_empty():
		return false
	p.apply_joints(frame, MotionMatcher.shared().clips[_playbacks[p].clip])
	return true


## Recordings nobody but a man trotting round after a home run runs with, and their indices
## once found.
const FIELDER_AVOID: Array[String] = ["141_02", "141_03"]
var _fielder_avoid := PackedInt32Array()
## And what a fielder does not run with either: the CMU runs and jogs, whose runners carry both
## hands up in front of the chest and turn as they go (an outfielder went after a ball on them
## at two to four metres a second, the user, 2026-12-08: "외야수 수비하러가는 어기적 모션").
## He runs on the runs recorded from video (vid_run, vid_sprint) and walks on the CMU walks.
const FIELDER_JOGS: Array[String] = ["09_01", "09_02", "09_03", "09_04", "09_05", "09_06", "09_07", "09_08", "09_09", "09_10", "09_11",
	"16_35", "16_36", "16_37", "16_38", "16_39", "16_40", "16_41", "16_42", "16_43", "16_44", "16_45", "16_46", "16_48", "16_49",
	"16_50", "16_51", "16_52", "16_53", "16_54", "16_55", "16_56"]
var _fielder_jogs := PackedInt32Array()


## The frame locomote() shows, without showing it (for the legs under a catch).
func locomotion_frame(p: Puppet, vel: Vector2, soon: Vector2, later: Vector2) -> Dictionary[StringName, Vector3]:
	var mm := MotionMatcher.shared()
	if mm == null:
		return {}
	var pb: MotionMatcher.Playback = _playbacks.get(p)
	if pb == null or _motion_clock - float(_playback_used.get(p, -9.0)) > 0.3:
		pb = MotionMatcher.Playback.new(mm)
		_playbacks[p] = pb
	# Nobody but a man trotting round after a home run runs with the trot's jogs: their arms
	# hardly swing, and a fielder ran after a fly, and a runner for the next base, with his
	# hands held in front of him (the user, 2026-12-04: "달려가는 모션이 어색해", "주자가 달릴 때도
	# 뭔가 이상하다").
	if _fielder_avoid.is_empty():
		_fielder_avoid = mm.clip_indices(FIELDER_AVOID)
		var jogs: Array[String] = FIELDER_AVOID.duplicate()
		jogs.append_array(FIELDER_JOGS)
		_fielder_jogs = mm.clip_indices(jogs)
	var fielding := fielders.values().has(p)
	pb.avoid = _fielder_jogs if fielding else (PackedInt32Array() if hr_trot_on() else _fielder_avoid)
	_playback_used[p] = _motion_clock
	var heading := Basis(Vector3.UP, p.rotation.y).inverse()
	var local := func(field: Vector2) -> Vector2:
		var w := heading * (Field.to_world(Vector3(field.x, field.y, 0.0)) - Field.to_world(Vector3.ZERO))
		return Vector2(w.x, w.z)
	return pb.step(_frame_time, local.call(vel), local.call(soon), local.call(later))


## A figure moved by a scene to `at` (field) this frame, shown on the move: his speed from
## where he was the last frame, his path ahead taken as straight on. Below a walk's pace he
## stands. False when the local pack has no recordings.
func move_recorded(p: Puppet, at: Vector2) -> bool:
	var was: Vector2 = _last_at.get(p, at)
	var since := _motion_clock - float(_last_at_clock.get(p, -9.0))
	_last_at[p] = at
	_last_at_clock[p] = _motion_clock
	var vel := (at - was) / _frame_time if since < 0.2 and _frame_time > 0.0 else Vector2.ZERO
	return locomote(p, vel, vel * 0.2, vel * 0.4)


var _last_at: Dictionary[Puppet, Vector2] = {}
var _last_at_clock: Dictionary[Puppet, float] = {}
## Seconds of everything shown, for telling a figure's last recorded frame from a stale one.
var _motion_clock := 0.0


## A sprint (m/s): running poses are drawn from a jog at 0 to a sprint at this speed.
const SPRINT := 8.0


## Advances a puppet's running stride by this frame at `speed` m/s and returns where in the
## stride he is: one step per unit, steps lengthening from about a metre at a jog to two at a
## sprint, so the feet keep pace with the ground (no foot sliding).
func _stride(p: Puppet, speed: float) -> float:
	var step := lerpf(1.0, 2.0, clampf(speed / SPRINT, 0.0, 1.0))
	_strides[p] = _strides.get(p, 0.0) + speed * _frame_time / step
	return _strides[p]


## Seconds the crowd cheers a hit or a run, and claps an out.
const CHEER_TIME := 3.0
const CLAP_TIME := 1.6
## The umpires hold up the infield fly call this long (s) into the play.
const INFIELD_FLY_SIGNAL := 1.6
## The plate umpire calls time for this long (s) when play stops for a substitution.
const TIME_SIGNAL := 1.6


## Rounds of moving the glove hand by how far its pocket is from the ball.
const CATCH_IK_PASSES := 5
## The most (m) a catch moves the body toward a ball out of the arm's reach.
const MAX_BODY_SHIFT := 0.6
## The most a catch lifts him off the ground (m): a jump at the wall (the play has balls
## caught up to 2.9 m high).
const MAX_LEAP := 0.6
## Fielders step in this far (m) over the last CREEP_LEAD seconds before the release.
const CREEP := 0.6
const CREEP_LEAD := 0.7
## Runners' secondary lead: SHUFFLES shuffle steps of SHUFFLE m, each SHUFFLE_TIME s.
const SHUFFLE := 0.55
const SHUFFLES := 2
const SHUFFLE_TIME := 0.3
const ROSTER_PACK := "res://data/rosters/fiction-2026.json"
## The pack this game's two clubs come from (a quick game may pick a real season's from the
## local content pack; `-- --pack <path>` on the command line).
var roster_pack := ROSTER_PACK

@export var innings := 3
## Which team the player controls: 0 away, 1 home, -1 watch.
@export var human_team := 1
## The park to play in; empty for the home club's own (home_park).
@export var stadium_id := ""
## Clubs from the roster pack (their order in it).
@export var away_index := 0
@export var home_index := 1

var game: GameState
var resolver: PhysicalResolver
var scorer: Scorer
var manager: AiManager
var scorebug: Scorebug
var bottom_bar: BottomBar
var pitch_track: PitchTrack
var play_overlay: PlayOverlay
var pause_menu: PauseMenu
var post_game: PostGame
## What the finished game paid the person playing ("승리 +150P"), for the screen after it.
var profile_lines := PackedStringArray()
var _profile_paid := false
## The pitch clock (KBO 2026: 18 s with the bases empty, 23 s with runners) runs only while
## the player chooses his pitch; seconds left, negative when not running.
var pitch_clock_on := true
## Started from the quick game menu: leaving goes back to the hub.
var from_menu := false
var pitch_clock := -1.0
## The computer also makes the player's team's pitching changes and pinch hits.
var auto_changes := true
## Where and when a ball in the air first comes down (for the landing ring).
var landing_known := false
var landing_point := Vector3.ZERO
var landing_time := 0.0
var commentary: Commentary
var _last_pitch_result: PitchDuel.Result = PitchDuel.Result.NONE
## The small second view.
var pip_viewport: SubViewport
var pip_camera: Camera3D
var pip_rect: TextureRect


## A pitch of this plate appearance, for the pitch track.
class TrackedPitch:
	extends RefCounted
	var x := 0.0
	var z := 0.0
	var family: StringName = &"fastball"

## This plate appearance's pitches, and each pitcher's pitches by cell (0..8, 9 = outside).
var pa_pitches: Array[TrackedPitch] = []
var pitcher_cells: Dictionary[String, PackedInt32Array] = {}
var _clear_track := false
var menu: SubstitutionPanel
## One line per event, for the play-by-play panel.
var log := PackedStringArray()
var last_text := ""
## What the last event did (runs, outs), for modes that judge it.
var last_outcome: FlowOutcome

var fielders: Dictionary[Position.Kind, Puppet] = {}
var runner_puppets: Array[Puppet] = []
var base_umpires: Array[Puppet] = []
var coaches: Array[Puppet] = []
var on_deck: Puppet

var _clubs: Array[Team] = []
var _club_cache: Array[Team] = []
## The broadcast's moments between pitches and their cards.
var broadcast := Broadcast.new()
var broadcast_cards: BroadcastCards
## The broadcast graphics of a look other than the classic one (null for it).
var broadcast_hud: BroadcastHud
var _seen_batter := ""
var _board_intro_done := false
var _seen_pitcher := PackedStringArray(["", ""])
## The batting side's runs, hits and men left on at the start of the half (for its summary).
var _half_start := Vector3i.ZERO
## The play kept for its replay, and the stretch of it replayed.
var _replay_play: PlayResult
var _replay_moves: PlayMoves
var _replay_window := Vector2.ZERO
var _end_shown := false
var _styles: Array[UniformStyle] = []
var _chosen_team := 1
var _arsenal: Array[AiPitcher.Option] = []
var _play: PlayResult
var _play_time := -1.0
## Who catches, throws and slides when in the play being shown (S12).
var _moves: PlayMoves
## Where each fielder stood and each runner led off when the pitch began, and how far into
## the creep and the secondary lead the last poses were.
var _stands: Dictionary[Position.Kind, Vector2] = {}
var _leads: Array[Vector2] = []
## Where the secondary lead was when the cast was last posed (_shuffle_time).
var _cast_shuffle := -1.0
var _cast_k := -1.0
var _cast_lead := -1.0
var _pending: Array[GameEvent] = []
## Who was on each base when the play started (their tracks are keyed by id).
var _runners_at_start: Array[String] = ["", "", ""]
var _batter_at_start := ""
var _between := 0.0
var _half_key := ""
var _dropped_bat: MeshInstance3D
## The batter lets go of the bat this long (s) into the play.
const BAT_DROPPED_AT := 0.2
## Seconds since the plate umpire called time (negative: he has not).
var _time_called := -1.0
var crowd: Crowd
## What the crowd last reacted to (runs and hits for each side, outs) and how long the
## reaction lasts yet.
var _crowd_seen := PackedInt32Array([0, 0, 0, 0, 0])
var _cheer_left := 0.0
var _clap_left := 0.0
var board_screen: ScoreboardScreen
var _board_clock := 0.0
var _board_shown := ""
## The play being shown is a steal or a pickoff (RunningPlay), not a ball in play; and it
## opens with its own pitch (a computer runner's steal) rather than at the catch.
var _running := false
var _running_pitch := false
## It is a pickoff throw (or a throw-over that gets nobody): shown from beside the bag at its
## own speed, the call made whether it is close or not (the user, 2026-12-03: "throw it and
## show first base, out or safe, and as in real pickoffs nearly always safe").
var _pickoff_play := false
## The pitch's clock when a steal shown from the catch began (its pitcher goes on through his
## follow-through from there), −1 for none.
var _steal_clock_at := -1.0
## A steal, a pickoff or a loose ball has just been shown: the ball is not drawn till the next
## pitch.
var _after_running := false
## The pitch's result was a play shown to its end (_end_play): no hold after it.
var _play_shown := false
## Each puppet's motion-matched running, and when it was last used.
var _playbacks: Dictionary[Puppet, MotionMatcher.Playback] = {}
var _playback_used: Dictionary[Puppet, float] = {}
## Where each running puppet is in his stride (steps).
var _strides: Dictionary[Puppet, float] = {}
## Where a right-handed batter stands in the box (field coordinates).
var _box := Vector3(-1.05, 0.25, 0.0)


func _ready() -> void:
	_read_arguments()
	_start_game()
	_warm_motions()
	if use_models and SkinnedPuppet.available():
		SkinnedPuppet.warm()
	super._ready()
	_apply_weather()
	_box = Field.to_field(batter.position)
	_box.x = -absf(_box.x)
	_build_officials()
	_build_dropped_bat()
	_build_dissolve()
	_build_bullpen()
	_half_key = _half_name()
	_dress_for_half()
	var layer := hud.get_parent()
	scorebug = Scorebug.new()
	scorebug.scene = self
	layer.add_child(scorebug)
	bottom_bar = BottomBar.new()
	bottom_bar.scene = self
	layer.add_child(bottom_bar)
	pitch_track = PitchTrack.new()
	pitch_track.scene = self
	layer.add_child(pitch_track)
	play_overlay = PlayOverlay.new()
	play_overlay.scene = self
	layer.add_child(play_overlay)
	# The broadcast graphics in the chosen look (HudCanvas.look); the classic one is the bug
	# and the bar above.
	broadcast_hud = BroadcastHud.make(HudCanvas.look)
	if broadcast_hud != null:
		broadcast_hud.scene = self
		layer.add_child(broadcast_hud)
	_build_crowd()
	# The park's scoreboard shows this game.
	if park.scoreboard != null:
		board_screen = ScoreboardScreen.new()
		board_screen.scene = self
		board_screen.size = Vector2(park.scoreboard.size)
		park.scoreboard.add_child(board_screen)
	post_game = PostGame.new()
	post_game.scene = self
	layer.add_child(post_game)
	pause_menu = PauseMenu.new()
	pause_menu.scene = self
	layer.add_child(pause_menu)
	pause_menu.wants_substitutions.connect(func() -> void: toggle_menu(true))
	pause_menu.quit_requested.connect(leave)
	commentary = CommentaryIO.load_default()
	broadcast_cards = BroadcastCards.new()
	broadcast_cards.scene = self
	layer.add_child(broadcast_cards)
	broadcast.enabled = Settings.broadcast and DisplayServer.get_name() != "headless"
	_build_pip(layer)
	# The duel's own count and help line give way to the scoreboard and the bottom bar.
	var duel_hud := hud as DuelHud
	duel_hud.show_count = false
	duel_hud.show_help = false
	duel_hud.bottom_reserved = BottomBar.HEIGHT + 20.0
	menu = SubstitutionPanel.new()
	menu.scene = self
	layer.add_child(menu)
	var _showing := _drain()
	_new_duel()
	_place_cast()
	_sync_mode()
	_seen_batter = game.batter_id()
	_seen_pitcher = PackedStringArray([game.teams[0].pitcher_id, game.teams[1].pitcher_id])
	_half_start = _half_numbers()
	_push_pregame()


## Command-line choices: -- --innings 3|6|9 --team home|away|watch --seed n
func _read_arguments() -> void:
	Settings.ensure_loaded()
	Settings.apply_rendering(get_tree())
	# The frame rate held through heavy shots (fewer pixels drawn at a camera cut).
	if DisplayServer.get_name() != "headless" and get_node_or_null("DynamicResolution") == null:
		var drs := DynamicResolution.new()
		drs.name = "DynamicResolution"
		add_child(drs)
	pitch_clock_on = Settings.pitch_clock
	auto_changes = Settings.auto_changes
	if QuickMatchScreen.pending:
		QuickMatchScreen.pending = false
		from_menu = true
		innings = Settings.innings
		human_team = QuickMatchScreen.side_index()
		away_index = QuickMatchScreen.away_index
		home_index = QuickMatchScreen.home_index
		roster_pack = QuickMatchScreen.roster_path()
		stadium_id = QuickMatchScreen.park
		time_of_day = StringName(QuickMatchScreen.time)
		return
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	if args.has("innings"):
		innings = int(str(args["innings"]))
	if args.has("team"):
		human_team = {"away": 0, "home": 1, "watch": -1}.get(str(args["team"]), human_team)
	if args.has("seed"):
		seed_value = int(str(args["seed"]))
	if args.has("park"):
		stadium_id = str(args["park"])
	if args.has("time"):
		time_of_day = StringName(str(args["time"]))
	if args.has("pack"):
		roster_pack = str(args["pack"])
	if args.has("away"):
		away_index = int(str(args["away"]))
	if args.has("home"):
		home_index = int(str(args["home"]))


## Every man's recorded motions read now, on a worker thread while the game loads, not when he
## first comes up (that stalled the game: the user, 2026-11-23).
func _warm_motions() -> void:
	if game == null:
		return
	var keys: Array = []
	for side: int in 2:
		for p: Player in game.teams[side].players.values():
			if p.is_pitcher():
				var pf := FormCatalog.pitch_form(p)
				if pf != "":
					keys.append([&"pitch", pf])
			for throws: StringName in [&"R", &"L"]:
				var sf := FormCatalog.swing_form(p, throws)
				if sf != "":
					keys.append([&"swing", sf])
					keys.append([&"swing", sf + "_high"])
					keys.append([&"swing", sf + "_low"])
	keys.append([&"pitch", &"default"])
	keys.append([&"swing", &"default"])
	# The fielders' and the umpires' recorded moves too (read the first time a ball was fielded,
	# they held that frame up).
	for kind: String in ["fielding", "gestures"]:
		var dir := MotionLibrary.pack_root().path_join("animations").path_join(kind)
		if DirAccess.dir_exists_absolute(dir):
			for file: String in DirAccess.get_files_at(dir):
				if file.ends_with(".json"):
					keys.append([StringName(kind), StringName(file.get_basename())])
	MotionLibrary.warm(keys)


func _start_game() -> void:
	var catalog_all := PitchCatalogIO.load_default()
	var env := LeagueEnvIO.load_default()
	var ovr := LeagueEnvIO.load_overall()
	_clubs = RosterIO.load_pack(roster_pack)
	_club_cache = []
	var away :=_clubs[clampi(away_index, 0, _clubs.size() - 1)]
	var home := _clubs[clampi(home_index, 0, _clubs.size() - 1)]
	var rules := RuleSet.kbo_2026() if innings >= 9 else RuleSet.short_game(innings)
	if innings <= 2:
		# A practice game (one inning: bat in the top, pitch in the bottom as the visitors)
		# ends when its innings do, tied or not.
		rules.extra_inning_limit = innings
	manager = AiManager.new(env, catalog_all, ovr)
	manager.use_bullpen_plan(away)
	manager.use_bullpen_plan(home)
	game = GameState.new()
	game.rules = rules
	game.teams = [manager.make_lineup(away, rules, away.next_starter().id), manager.make_lineup(home, rules, home.next_starter().id)]
	resolver = PhysicalResolver.new(env, catalog_all, manager, Rng.new(seed_value).fork(5))
	# The home club's park, drawn and played in alike.
	stadium = StadiumIO.load_park(stadium_id) if stadium_id != "" else home_def(home)
	resolver.use_park(stadium)
	scorer = Scorer.new()
	GameFlow.start(game)
	scorer.start(game)
	manager.start_game(game)
	_chosen_team = human_team if human_team >= 0 else 1
	balls = 0
	strikes = 0


## When a season's game is played: weekday games at 18:30 under the lights,
## Saturday's at 17:00, Sunday's at 14:00. The week runs Tuesday to Sunday, Monday off.
static func time_for(game_day: int) -> StringName:
	match Schedule.calendar_day(game_day) % 7:
		4:
			return &"dusk"
		5:
			return &"day"
	return &"night"


# --- The crowd ---


## How full the park is: night games on weekdays draw fewer than weekend ones.
func crowd_fill() -> float:
	return 0.6 if time_of_day == &"night" else 0.85


func _build_crowd() -> void:
	crowd = Crowd.new(park)
	crowd.fill = crowd_fill()
	crowd.density = [0.3, 0.6, 1.0][clampi(Settings.quality, 0, 2)]
	crowd.seed_value = seed_value
	for side: int in 2:
		var t := _club(side)
		if t == null:
			continue
		var jersey := UniformStyle.for_team(t, side == 1).jersey
		var colours: Array[Color] = [jersey, t.primary, t.primary, t.accent]
		if side == 1:
			crowd.home_colours = colours
		else:
			crowd.away_colours = colours
	add_child(crowd)


## The crowd follows the game: the batting side's cheering section is on its feet, cheers with
## its arms up when its team gets a hit or a run, and the fielding side's claps an out.
func _crowd_react(delta: float) -> void:
	if crowd == null or game == null:
		return
	crowd.tick(delta)
	var hits := scorer.book.hits
	var now := PackedInt32Array([game.score[0], game.score[1], hits[0], hits[1], game.outs])
	var batting := game.batting()
	if now[batting] > _crowd_seen[batting] or now[2 + batting] > _crowd_seen[2 + batting]:
		_cheer_left = CHEER_TIME
	if now[4] > _crowd_seen[4]:
		_clap_left = CLAP_TIME
	_crowd_seen = now
	_cheer_left = maxf(_cheer_left - delta, 0.0)
	_clap_left = maxf(_clap_left - delta, 0.0)
	var home_bats := batting == GameState.HOME and not game.over
	var away_bats := batting == GameState.AWAY and not game.over
	var up := Crowd.State.CHEERING if _cheer_left > 0.0 else Crowd.State.STANDING
	var fielding_mood := Crowd.State.CLAPPING if _clap_left > 0.0 else Crowd.State.SEATED
	crowd.set_zone(Crowd.Zone.HOME_CHEER, up if home_bats else fielding_mood)
	crowd.set_zone(Crowd.Zone.AWAY_CHEER, up if away_bats else fielding_mood)
	var side_cheer := _cheer_left > 0.0
	crowd.set_zone(Crowd.Zone.FIRST, Crowd.State.CHEERING if side_cheer and home_bats else Crowd.State.SEATED)
	crowd.set_zone(Crowd.Zone.THIRD, Crowd.State.CHEERING if side_cheer and away_bats else Crowd.State.SEATED)


## A season's game in the home club's park at its time of day.
func _play_at_home(home_club: String, game_day: int, club: Team = null) -> void:
	stadium = home_def(club) if club != null else StadiumIO.load_park(home_park(home_club))
	resolver.use_park(stadium)
	time_of_day = time_for(game_day)
	game_day_of_season = game_day


# --- The weather ---


## The day of the season this game is played on (a quick game: one drawn from its seed).
var game_day_of_season := -1
var weather: Weather


## Draws this game's weather and puts it into everything that feels it: the air and the wind
## the ball flies through (the resolver's and the scene's physics alike), the outfielders'
## depth, the flags, the light, and a line at the start of the game.
func _apply_weather() -> void:
	var day := game_day_of_season if game_day_of_season >= 0 else posmod(seed_value * 7, 180)
	var park_def := stadium if stadium != null else park.def
	weather = Weather.for_game(park_def, day, time_of_day, Rng.new(hash("%s:%d:%d" % [park_def.id, day, seed_value])))
	resolver.cfg = weather.physics(PhysicsConfigIO.load_default(), park_def.orientation_deg)
	resolver.wind_out = weather.wind_out(park_def.orientation_deg)
	cfg = resolver.cfg
	park.show_wind(resolver.cfg.wind)
	if lighting != null:
		lighting.set_cover(weather.cover)
	# The weather is told before the game (the match-up card), not in it (the user).
	last_text = ""


## A club's own park: one of the park models (home_park), standing in a setting of its own —
## one of the kinds of backdrop, laid out from the club's id — with seats and walls in the
## club's colours. Seventeen models by thirteen settings: no two clubs have the same home.
static func home_def(team: Team) -> StadiumDef:
	var def := StadiumIO.load_park(home_park(team.id))
	def.place_seed = team.id
	if def.roof != &"dome":
		var kinds: Array = Backdrop.KINDS.keys()
		def.backdrop = kinds[absi(hash(team.id + ":view")) % kinds.size()]
	var colour := team.primary if team.primary.get_luminance() < 0.6 else team.accent
	def.seat_color = colour.lerp(Color(0.3, 0.33, 0.4), 0.3)
	def.wall_color = colour.darkened(0.55)
	def.name = "%s %s" % [team.short_name, def.name]
	return def


## The park a club plays its home games in: each club has one of the parks, always the same.
static func home_park(club_id: String) -> String:
	var ids := StadiumIO.ids()
	if ids.is_empty():
		return StadiumIO.DEFAULT
	return ids[absi(hash(club_id)) % ids.size()]


# --- Who does what ---


func human_bats() -> bool:
	return game != null and human_team >= 0 and game.batting() == human_team and not game.over


func human_pitches() -> bool:
	return game != null and human_team >= 0 and game.fielding() == human_team and not game.over


func set_mode(new_mode: StringName) -> void:
	# F3 toggles watching; the player's side is fixed for the game.
	if new_mode == &"watch":
		human_team = -1 if human_team >= 0 else _chosen_team
		set_auto_changes(auto_changes)
		_sync_mode()
		_snap_camera()


## The pitch clock: it runs while the player chooses and times his pitch; running out is a
## ball (KBO 2026 rules; it can be turned off in the pause menu).
func _run_pitch_clock(delta: float) -> void:
	var choosing := human_pitches() and _play_time < 0.0 and _between <= 0.0 \
		and (state == State.PRE_PITCH or state == State.CHARGE or state == State.ACCURACY)
	if not pitch_clock_on or not choosing:
		pitch_clock = -1.0
		return
	if pitch_clock < 0.0:
		pitch_clock = float(game.rules.pitch_clock_runners if game.runners_on() > 0 else game.rules.pitch_clock_empty)
	pitch_clock -= delta
	if pitch_clock > 0.0:
		return
	pitch_clock = -1.0
	_apply(GameEvent.pitch(GameEvent.Call.BALL))
	banner = "투구 시간 초과 · 볼"
	banner_time = 2.0
	_enter(State.RESULT)


## The timing call shows for a moment after the swing, not through the whole play.
func swing_feedback_visible() -> bool:
	return (_play_time < 0.0 or _play_time < 0.9) and highlight() == null


func plate_marks_visible() -> bool:
	# (Not in the walk to first: the camera has gone from behind the plate.)
	return _play_time < 0.0 and not trot_showing()


## (Not under a broadcast moment's own camera: in the close-up of the batter coming up, with
## the person pitching, the zone's box, the target's ring and the aiming ball hung in front of
## him — game_film, 2026-12-05.)
func aim_marks_visible() -> bool:
	return plate_marks_visible() and (broadcast == null or broadcast.current == null or broadcast.camera().is_empty())


## The walk to first is on the screen (its own camera: after _trot_cut_at in the pitch's).
func trot_showing() -> bool:
	return state == State.RESULT and _trot != "" and _trot_begun and state_time >= _trot_cut_at()


## When the walk's own shot comes (s into the scene): TROT_HOLD after he sets off, after his
## flinch if the pitch hit him.
func _trot_cut_at() -> float:
	return (HURT_STILL if _trot != "walk" else 0.0) + TROT_GO + TROT_HOLD


func help_keys() -> String:
	if steal_base() > 0:
		return "Shift %s   Space 번트   F 작전·교체   Esc 일시정지" % ("도루 취소" if steal_reserved() > 0 else "도루 예약")
	# Pitching with a runner on: the pickoff keys for the bases with a runner, and how many are
	# left to this batter.
	if human_pitches() and game != null and not game.over and game.runners_on() > 0:
		var keys := PackedStringArray()
		for base: int in [1, 2, 3]:
			if game.runner_on(base) != null:
				keys.append(["", "D", "W", "A"][base])
		if pickoffs_left() > 0:
			return "Shift+%s 견제 (남은 %d)   F 작전·교체   Esc 일시정지" % ["·".join(keys), pickoffs_left()]
		return "견제 없음   F 작전·교체   Esc 일시정지"
	# (Esc opens the pause menu: "종료" had said it ended the game — text.md, 2026-12-02.)
	return "Space 번트   F 작전·교체   F3 관전   Esc 일시정지"


func selected_type() -> PitchType:
	if _arsenal.is_empty():
		return super.selected_type()
	return _arsenal[clampi(selected_pitch, 0, _arsenal.size() - 1)].type


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if skip_broadcast(event):
		return
	if key != null and key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.keycode == KEY_ENTER):
		_menu_key(key.keycode)
		get_viewport().set_input_as_handled()
		return
	# After the game Tab turns between the summary and the hitters' lines (PostGame.detail).
	if key != null and key.pressed and not key.echo and key.keycode == KEY_TAB and game != null and game.over:
		post_game.detail = not post_game.detail
		post_game.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if pause_menu.visible or menu.visible:
		return
	if key != null and not key.echo and choice_key(key.keycode, key.pressed):
		get_viewport().set_input_as_handled()
		return
	if key != null and not key.echo and manual_key(key.keycode, key.pressed):
		get_viewport().set_input_as_handled()
		return
	if key != null and not key.echo and key.keycode == KEY_SHIFT and steal_key(key.pressed):
		get_viewport().set_input_as_handled()
		return
	if key != null and key.pressed and not key.echo and key.shift_pressed and pickoff_key(key.keycode):
		get_viewport().set_input_as_handled()
		return
	# Space during a home run's trot: on to the next batter.
	if key != null and key.pressed and not key.echo and key.keycode == KEY_SPACE and hr_trot_on():
		_end_play()
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)
	if key != null and key.pressed and not key.echo and key.keycode == KEY_SPACE:
		bunt()
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F:
		toggle_menu()
	if key != null and key.keycode == KEY_TAB and not key.echo:
		bottom_bar.detail = key.pressed
	if key != null and key.pressed and not key.echo and key.keycode == KEY_C:
		pitch_track.show_spread = not pitch_track.show_spread


## Esc pauses (or closes what is open, or leaves a finished game); Enter replays one.
func _menu_key(code: Key) -> void:
	if game.over:
		if code == KEY_ENTER:
			if from_menu:
				QuickMatchScreen.pending = true
			get_tree().reload_current_scene()
		else:
			leave()
		return
	if code != KEY_ESCAPE:
		return
	if menu.visible:
		menu.close()
	elif pause_menu.visible:
		pause_menu.close()
	else:
		pause_menu.open()


# --- The player's throw and running during a play (docs/04 2.3, 2.4) ---


## Seconds to fill the throw gauge to the top of its green zone.
const THROW_CHARGE_TIME := 0.6
## The choice stays open this long (s) after the first fielder has the ball.
const DECIDE_GRACE := 0.2
const THROW_KEYS := {KEY_RIGHT: 1, KEY_UP: 2, KEY_LEFT: 3, KEY_DOWN: 4}

## What the player has chosen in this play, and whether he still can: until the first
## fielder has the ball (`_decide_at`), keys pressed early count (pre-input).
var _choice: PlayChoice
var _choice_open := false
var _decide_at := 0.0
## The throw gauge while an arrow key is held (−1 when none is), and the base it is for.
var _charge := -1.0
var _charge_base := 0


# --- Highlights and the player's own fielding (docs/04 2.3, 3.4) ---

## The slow-motion moments of the play being shown (PlayHighlight), the player's balls in play
## since the last one, real seconds the picture still stands, how fast the play ran in the
## last step, and whether the camera was on the highlight in the last frame.
var _highlights: Array[PlayHighlight] = []
var _rested := PlayHighlight.REST
var _freeze := 0.0
var _pace := 1.0
var _close := false
## The player's own fielder (null when the fielders field by themselves): his until
## `_manual_until`, when a team-mate has the ball instead. Once he has it the player has
## THROW_WAIT s to press a throw key (THROW_HOLD s to let go of one held).
var _manual: ManualFielding
var _manual_until := 0.0
const THROW_WAIT := 0.35
const THROW_HOLD := 0.8
## Where a test pushes the player's fielder (field x, y); NAN: the keys.
var manual_push := Vector2(NAN, NAN)


## The highlight the play is in now, or null.
func highlight() -> PlayHighlight:
	if _play == null or _play_time < 0.0:
		return null
	for h: PlayHighlight in _highlights:
		if h.showing(_play_time):
			return h
	return null


## The bat is still on the ball: the batter finishes his swing in the slow picture.
func _contact_shown() -> bool:
	var h := highlight()
	return h != null and h.kind == PlayHighlight.Kind.CONTACT


## Looks for the play's slow-motion moments: only for the player at bat, watching the other
## side field.
func _find_highlights() -> void:
	_highlights.clear()
	_freeze = 0.0
	_close = false
	if not _controls_running() or _play == null or _play.foul:
		return
	var exit := duel.contact.exit_speed_kmh() if duel.contact != null else 0.0
	if Settings.highlights:
		# (Not a doubtful catch or a dive: it plays at its own speed in the live picture. Cut to
		# a slow close-up of the fielder, the dive was shown at a fifth of its speed from a few
		# metres off — the user, 2026-12-04: "다이빙 캐치는 클로즈업도 문제".)
		for found: PlayHighlight in PlayHighlight.of(_play, exit, _rested):
			if found.kind != PlayHighlight.Kind.CHANCE:
				_highlights.append(found)
		var close := PlayHighlight.close_play(_play, _highlights) if _rested >= PlayHighlight.CLOSE_REST or not _highlights.is_empty() else null
		if close != null:
			_highlights.append(close)
	_rested = 0 if not _highlights.is_empty() else _rested + 1
	if not _highlights.is_empty() and _highlights[0].kind == PlayHighlight.Kind.CONTACT:
		_freeze = _highlights[0].freeze


## How fast the play runs in this step (1 its own speed, 0 while the picture stands still).
func _play_pace(delta: float) -> float:
	if _freeze > 0.0:
		_freeze -= delta
		return 0.0
	if hr_trot_on():
		return HR_TROT_PACE
	var h := highlight()
	return h.pace_at(_play_time) if h != null else 1.0


## The player's own fielder in this play, if he fields by hand: the one the ball is hit to.
## The play is worked out again as it goes if he never gets to it (a team-mate backs him up);
## that is what is shown until he does.
## The own fielder takes the ball without the catch key (tools that steer him).
var manual_auto_catch := false


func _open_manual() -> void:
	_manual = null
	if not Settings.manual_fielding or not _controls_fielding() or _play == null or _play.foul:
		return
	var kind := chasing_fielder()
	if kind == Position.Kind.DH or _play.result == PaResult.Kind.HOME_RUN or resolver.last_context == null:
		return
	if not manual_always and not own_to_field(_play, kind):
		return
	var ctx := resolver.last_context
	_manual = ManualFielding.make(ctx.fielders[kind], resolver.motion, ctx.field)
	_manual.auto_catch = manual_auto_catch
	_manual.write(_choice)
	_replay()
	# His until a team-mate has it, or the ball is dead.
	_manual_until = _play.timeline.duration
	var ball: PackedVector4Array = _play.timeline.tracks.get("ball", PackedVector4Array())
	if not _play.timeline.throws.is_empty():
		_manual_until = _play.timeline.throws[0][0].x
	elif not ball.is_empty():
		_manual_until = ball[ball.size() - 1].x
	for key: String in _moves.by_key:
		if not key.begins_with("F:"):
			continue
		for m: PlayMoves.Moment in _moves.by_key[key]:
			if m.kind == PlayMoves.Kind.CATCH:
				_manual_until = minf(_manual_until, m.time)
	_choice_open = true
	_decide_at = INF


## Tools and tests: every ball in play is the person's own to field.
var manual_always := false


## Is this ball the person's own to field (the user, 2026-11-23)? Not a routine ball in the air
## (the fielder gets under it by himself), and not a clean hit nobody had a chance at. His
## when it takes him: a ball far enough from the fielder that he has to run to his limit or
## leave his feet for it (the play's hard chance, in the air or on the ground), or a ground ball
## an infielder has to pick up and throw.
static func own_to_field(play: PlayResult, kind: Position.Kind) -> bool:
	if play.has_hard_chance() and play.hard_fielder == kind:
		return true
	var on_the_ground := is_inf(play.short_of_fence)
	return on_the_ground and kind <= Position.Kind.SS


## The person's own fielder is seen through his own eyes now (Settings.fielding_view).
func fielder_view_on() -> bool:
	return _manual != null and not _manual.got and Settings.fielding_view == "eyes" and highlight() == null


## The player's own fielder is still his to move (he has not got the ball, nor has anyone).
func manual_chasing() -> bool:
	return _manual != null and not _manual.got and _play_time < _manual_until


func manual_fielder() -> ManualFielding:
	return _manual


## Where the player pushes his fielder, in field x and y: W away from the camera, S toward
## it, A and D to its left and right.
func _manual_wish() -> Vector2:
	if not is_nan(manual_push.x):
		return manual_push
	var push := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		push.y += 1.0
	if Input.is_physical_key_pressed(KEY_S):
		push.y -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		push.x += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		push.x -= 1.0
	if push == Vector2.ZERO:
		return push
	var ahead := Field.to_field(camera.global_position - camera.global_basis.z) - Field.to_field(camera.global_position)
	var forward := Vector2(ahead.x, ahead.y).normalized()
	if forward == Vector2.ZERO:
		forward = Vector2(0.0, 1.0)
	return (forward * push.y + Vector2(forward.y, -forward.x) * push.x).normalized()


## Space: the player's fielder dives (or leaps) for the ball. True when the key was his.
func manual_key(code: Key, pressed: bool) -> bool:
	if _manual == null or (code != KEY_SPACE and code != KEY_C):
		return false
	if pressed and manual_chasing():
		if code == KEY_C:
			_manual.press_catch(_play_time)
		elif _manual.dive(_play_time, duel.path):
			# A dive can hurt him: a reckless one more often (Injuries).
			var id := ""
			for slot: LineupSlot in game.fielding_team().lineup:
				if slot.position == _manual.kind:
					id = slot.player_id
			if id != "":
				_maybe_hurt(id, "dive", Injuries.RECKLESS_DIVE if _manual.reckless else Injuries.DIVE)
	return true


func _tick_manual(dt: float) -> void:
	if _manual == null:
		return
	if not _choice_open:
		_manual.coast(dt)
		return
	if not _manual.got:
		if _play_time < _manual_until:
			if _manual.step(_play_time, dt, _manual_wish(), duel.path):
				# He has it: the throw goes where the player says (or already said).
				_decide_at = _play_time if _choice.throw_to > 0 else _play_time + THROW_WAIT
		else:
			# A team-mate has it: he pulls up, and the play goes on as it was going.
			_manual.coast(dt)
			if _decide_at == INF:
				_decide_at = _play_time + DECIDE_GRACE
		return
	# With the ball: he waits a moment for the throw key, longer while one is held.
	if _choice.throw_to > 0:
		_decide_at = minf(_decide_at, _play_time)
	elif _charge >= 0.0:
		_decide_at = maxf(_decide_at, minf(_manual.got_time + THROW_HOLD, _play_time + 0.05))


## Where everyone is shown now (track key to field position), for taking up a play worked
## out again without anyone jumping.
func _shown_places() -> Dictionary[String, Vector3]:
	var places: Dictionary[String, Vector3] = {}
	if _play == null or _play_time <= 0.0:
		return places
	for key: String in _play.timeline.tracks:
		if key != "ball":
			places[key] = _play.timeline.position(key, _play_time)
	if _manual != null:
		places["F:%s" % Position.code(_manual.kind)] = Vector3(_manual.pos.x, _manual.pos.y, 0.0)
	return places


## Works the play out again with what the player has chosen so far and goes on from there.
func _replay() -> void:
	var places := _shown_places()
	if _manual != null:
		_manual.write(_choice, _play_time)
	var events := resolver.replay_ball(game, duel, _choice)
	_play = resolver.last_play
	if not places.is_empty():
		# Runners the new play leaves on their bases go back to them.
		for i: int in 3:
			var key := "R:%s" % _runners_at_start[i]
			if _runners_at_start[i] != "" and places.has(key) and not _play.timeline.tracks.has(key):
				var bag := PlaySim.base_xy(i + 1)
				_play.timeline.add(key, 0.0, Vector3(bag.x, bag.y, 0.0))
		var length := _play.timeline.duration
		_play.timeline = PlayTimeline.stitched(_play.timeline, _play_time, places)
		_play.timeline.duration = length
	# (Read from the timeline as it will be shown, after the stitch.)
	_moves = PlayMoves.read(_play.timeline, _play.calls)
	_pending = events
	prefetch.append_array(forecast_lines(events, _last_pitch_result))


# --- The player's steal (docs/04 2.4) ---


## The player's runner goes on a steal he set before the pitch (Shift: set, Shift again: taken
## back) with the pitcher's first move, the same start a computer runner gets (the user,
## 2026-12-04: "도루 시도 버튼 — 누르면 도루 예약되고 공 던지면 시작"; holding the key and
## letting go against the delivery had been the way, and nobody found it). Set once the
## delivery is under way, he goes at once and the later the worse his jump.
const RESERVED_JUMP := 0.0
const LATE_COST := 0.5

var _steal_held := false
var _steal_from := 0
## The jump of the steal on this pitch (NAN when there is none), and the pitch clock when he
## went.
var _steal_jump := NAN
var _steal_go_at := 0.0
## The base of the player's runner set to steal on the next pitch (0: none).
var _steal_reserved := 0


## The base the player's runner could steal from now (0 when none can): first with second
## open, else second with third open and fewer than two out.
func steal_base() -> int:
	if not human_bats() or _play_time >= 0.0 or not (state == State.PRE_PITCH or state == State.WINDUP):
		return 0
	for base: int in [1, 2]:
		if game.runner_on(base) != null and game.base_empty(base + 1) and not (base == 2 and game.outs == 2):
			return base
	return 0


func steal_jump() -> float:
	return _steal_jump


## The base of the runner set to steal on the next pitch, while it still stands (0: none).
func steal_reserved() -> int:
	if _steal_reserved > 0 and steal_base() != _steal_reserved:
		return 0
	return _steal_reserved


## Shift: sets the steal for the next pitch, or takes it back. True when the key was taken.
func steal_key(pressed: bool) -> bool:
	if not pressed:
		return false
	if steal_reserved() > 0:
		_steal_reserved = 0
		banner = "도루 취소"
		banner_time = 1.0
		return true
	var base := steal_base()
	if base == 0 or not is_nan(_steal_jump):
		return false
	if state == State.WINDUP and _pitch_clock >= 0.0:
		# The delivery is under way: he goes now, late.
		if _pitch_clock >= release_time():
			return true
		_go_steal(base, RESERVED_JUMP - LATE_COST * _pitch_clock)
		return true
	_steal_reserved = base
	banner = "도루 예약"
	banner_time = 1.2
	return true


func _go_steal(base: int, jump: float) -> void:
	_steal_reserved = 0
	_steal_from = base
	_steal_jump = jump
	_steal_go_at = maxf(_pitch_clock, 0.0)
	resolver.human_steal = base
	banner = "도루 시도!"
	banner_time = 1.2
	_foresee_thrown_away()


## A steal's line when the catcher's throw gets away, made ready as the runner goes: it is
## said the moment the pitch is caught (_finish_steal), with no play shown to make it in. (The
## safe and the out are worked out there, while their play is shown.)
func _foresee_thrown_away() -> void:
	if game == null or game.runner_on(_steal_from) == null:
		return
	var away := PhysicalResolver.stolen_on_wild_throw(game, _steal_from)
	prefetch.append_array(forecast_lines([away] as Array[GameEvent], _last_pitch_result))


## The man on `base` is moved up by a walk: every base behind him is taken.
func _forced_on_walk(base: int) -> bool:
	for b: int in range(1, base + 1):
		if game.runner_on(b) == null:
			return false
	return true


## After a pitch the catcher held: the player's runner, already going, is thrown on.
func _finish_steal() -> bool:
	var jump := _steal_jump
	_steal_jump = NAN
	_steal_held = false
	if is_nan(jump) or game.over or game.runner_on(_steal_from) == null:
		return false
	# Nothing to throw on when the pitch settled it (its plate appearance comes before the next
	# pitch, after this; play_audit --steals, 2026-12-08): ball four puts a man going from first,
	# and anyone forced ahead of him, on the next base (he was thrown out at second on it, or
	# credited with a steal); strike three for the third out ends the inning (a man caught
	# stealing after it was the third out instead, and the strikeout was lost).
	if game.balls >= 4 and _forced_on_walk(_steal_from):
		return false
	if game.strikes >= 3 and game.outs == 2 and resolver.last_loose < 2:
		return false
	var e := resolver.human_steal_event(game, _steal_from, jump)
	if e == null:
		return false
	# Strike three or ball four on the pitch he went on: the plate appearance is said after the
	# steal's line, its wording picked by the lines before it (it was made ready as if said
	# first: play_audit --steals, 2026-12-08, "line late"). Its line, and the changes after it,
	# made ready here.
	var then := _settled_events if game.strikes >= 3 or game.balls >= 4 else Callable()
	if e.fielders == "E2":
		if then.is_valid():
			prefetch.append_array(forecast_lines([e] as Array[GameEvent], _last_pitch_result, then))
		_apply(e)
		show_play_line(2.2)
		return false
	var m := e.moves[0]
	var cover := Position.Kind.SS if _steal_from == 1 else Position.Kind.B3
	var margin := resolver.steal_margin(game, _steal_from) + jump
	var play := RunningPlay.steal(_steal_from, game.runner_on(_steal_from).player_id, not m.is_out(), margin, cover, _stands.get(cover, PlaySim.base_xy(_steal_from + 1)), resolver.motion, false)
	_steal_clock_at = _pitch_clock
	_play = play
	_moves = PlayMoves.read(play.timeline, play.calls, false)
	_running = true
	_running_pitch = false
	_pickoff_play = false
	_close_running_play()
	_play_time = 0.0
	_pending.clear()
	_pending.append(e)
	prefetch.append_array(forecast_lines([e] as Array[GameEvent], _last_pitch_result, then))
	_runners_at_start = [_id_on(1), _id_on(2), _id_on(3)]
	_batter_at_start = ""
	_enter(State.RESULT)
	return true


## A steal or a pickoff that is close at the bag: shown slowly (PlayHighlight.close_play),
## whichever side the player is on, or watching.
func _close_running_play() -> void:
	_highlights.clear()
	_freeze = 0.0
	_close = false
	# Into the play with a cut (the camera swept over from where the pitch was shown).
	_cut = true
	_release_from.clear()
	_pos_carry.clear()
	_take_loaded = false
	_take_relaxed = false
	# Played at its own speed, as other games show a steal; a close tag slows for a moment
	# in the same picture, the call drawn large (the user, 2026-12-03: slowed from the pitch
	# on and too slow; then a replay after the play was one scene twice).
	# (Not a pickoff: thrown and called at its own speed.)
	if Settings.highlights and not _pickoff_play:
		var close := PlayHighlight.close_play(_play, [], PlayHighlight.CLOSE_RUNNING)
		if close != null:
			var call := close.from + PlayHighlight.CLOSE_BEFORE
			close.from = call - TAG_SLOW_BEFORE
			close.until = call + TAG_SLOW_AFTER
			close.pace = TAG_SLOW_PACE
			_highlights.append(close)


## A steal's close tag in the live play: slowed from this long (play seconds) before the call
## to this long after, at this pace.
const TAG_SLOW_BEFORE := 0.25
const TAG_SLOW_AFTER := 0.35
const TAG_SLOW_PACE := 0.4


## The player's team is in the field / at bat in this play.
func _controls_fielding() -> bool:
	return human_team >= 0 and game.fielding() == human_team and not _running


func _controls_running() -> bool:
	return human_team >= 0 and game.batting() == human_team and not _running


func choice_open() -> bool:
	return _choice_open


func choice() -> PlayChoice:
	return _choice


## Where the throw gauge is (0 to PlayChoice.FULL), or −1 when no throw key is held.
func charge() -> float:
	return _charge


func charging_base() -> int:
	return _charge_base


func _open_choice() -> void:
	_choice = PlayChoice.new()
	_charge = -1.0
	_choice_open = false
	if not (_controls_fielding() or _controls_running()):
		return
	# Open until the first fielder has the ball, and a moment after.
	var first := INF
	for key: String in _moves.by_key:
		if not key.begins_with("F:"):
			continue
		for m: PlayMoves.Moment in _moves.by_key[key]:
			if m.kind == PlayMoves.Kind.CATCH:
				first = minf(first, m.time)
	if first == INF:
		return
	_decide_at = first + DECIDE_GRACE
	_choice_open = true


## A key during a play: an arrow held and let go to throw (fielding), E or Q for the runners
## (batting). True when it was taken.
func choice_key(code: Key, pressed: bool) -> bool:
	if not _choice_open:
		return false
	if _controls_fielding() and THROW_KEYS.has(code):
		var base: int = THROW_KEYS[code]
		if pressed:
			_charge = 0.0
			_charge_base = base
		elif _charge >= 0.0 and base == _charge_base:
			_choice.throw_to = base
			_choice.gauge = _charge
			_charge = -1.0
		return true
	if _controls_running() and (code == KEY_E or code == KEY_Q):
		if pressed:
			_choice.running = 1 if code == KEY_E else -1
		return true
	return false


func _tick_choice(delta: float) -> void:
	if not _choice_open:
		return
	if _charge >= 0.0:
		_charge = minf(_charge + delta * PlayChoice.GREEN.y / THROW_CHARGE_TIME, PlayChoice.FULL)
	if _play_time >= _decide_at:
		_lock_choice()


## The fielder has the ball: the play goes on with what the player chose. A key still held
## throws where it points, with the gauge where it is.
func _lock_choice() -> void:
	_choice_open = false
	if _charge >= 0.0:
		_choice.throw_to = _charge_base
		_choice.gauge = _charge
		_charge = -1.0
	if not _choice.has_any():
		return
	_replay()
	# From here the fielders play it out by themselves.
	_manual = null


## Opens or closes the manager's menu. It opens only between pitches (or from the pause
## menu); the game waits.
func toggle_menu(from_pause: bool = false) -> void:
	if menu.visible:
		menu.close()
		return
	if state == State.PRE_PITCH and _play_time < 0.0 and not game.over:
		menu.open()
	elif from_pause:
		banner = "교체는 투구 사이에만 가능"
		banner_time = 2.0
		pause_menu.open()


func set_auto_changes(on: bool) -> void:
	auto_changes = on
	manager.manual_team = -1 if on or own_team() < 0 else own_team()


## Out of the game: back to the hub when there is one to go back to, else the program ends.
func leave() -> void:
	if from_menu or ResourceLoader.exists(Screen.HUB) and get_tree().current_scene == self and OS.get_cmdline_user_args().is_empty():
		Loading.go(get_tree(), Screen.HUB, {"title": "로비로 이동 중"})
	else:
		get_tree().quit()


## What the screen after the game says the keys do (key, then what it does; PostGame shows
## them as key caps, and what the game paid above them).
func post_game_hint() -> String:
	return "Enter 다시 경기   Esc 홈으로" if from_menu else "Enter 다시 경기   Esc 끝내기"


## The game is over: points and experience for the person playing (Profile), once. Not when
## he only watched, and not without a display (tests leave the profile alone).
func _pay_profile() -> void:
	if _profile_paid or game == null or not game.over:
		return
	_profile_paid = true
	var mine := own_team()
	if mine < 0 or DisplayServer.get_name() == "headless" or Profile.tool_run():
		return
	var bat := scorer.book.team_batting(mine)
	var pit := scorer.book.team_pitching(mine)
	profile_lines = Profile.record_game(game.winner == mine, {"hits": bat.hits, "home_runs": bat.home_runs, "runs": game.score[mine], "strikeouts": pit.strikeouts}, profile_share(), played_level())
	profile_lines.append_array(Achievements.note_game(feats, game, scorer.book, played_level(), stadium.id if stadium != null else ""))


## A look away from the play (the cheering stage, the scoreboard): the small views give way.
func cutaway_showing() -> bool:
	if broadcast != null and broadcast.showing(Broadcast.Kind.PITCHER_CHANGE) and field_scenes != null and field_scenes.kind == &"change":
		return true
	return broadcast != null and broadcast.current != null and broadcast.current.kind in [Broadcast.Kind.BOARD, Broadcast.Kind.FANS, Broadcast.Kind.WALK_OFF, Broadcast.Kind.BENCH_CLEAR, Broadcast.Kind.INJURY, Broadcast.Kind.CHAMPION, Broadcast.Kind.FAREWELL]


## Frames left in which the game's graphics are drawn under the loading screen (pregame_showing).
var hud_warm_frames := 0


## The broadcast's introduction is on (the match-up, the line-ups): it has the screen alone.
## (Not for the first frames, behind the loading screen: every layer of the game's own graphics
## is drawn once there, so that its lettering is rendered before the show ends — drawn first as
## the show ended, it held that frame up 124 ms.)
func pregame_showing() -> bool:
	if hud_warm_frames > 0:
		return false
	return broadcast != null and broadcast.current != null and broadcast.current.kind == Broadcast.Kind.PREGAME


## The screen after the game is up (PostGame): it has the screen alone too.
func post_game_showing() -> bool:
	return game != null and game.over and broadcast != null and broadcast.current == null


## A man's season in four figures for the line-ups, each [label, value] (the season's book; in
## an exhibition, or before he has played, his rating and his tools): never today's line, which
## is for his turn at bat. The first is the one a list shows.
func season_figures(p: Player) -> Array:
	if p == null:
		return []
	var s := _season()
	if s != null:
		if p.is_pitcher():
			var q: PitchingLine = s.book.pitching.get(p.id)
			if q != null and q.outs > 0:
				return [["평균자책점", "%.2f" % q.era()], ["승-패", "%d-%d" % [q.wins, q.losses]], ["탈삼진", "%d" % q.strikeouts], ["이닝", q.innings_text()]]
		else:
			var b: BattingLine = s.book.batting.get(p.id)
			if b != null and b.pa > 0:
				return [["타율", BattingLine.rate_text(b.average())], ["홈런", "%d" % b.home_runs], ["타점", "%d" % b.rbi], ["OPS", BattingLine.rate_text(b.ops())]]
	var real := record_figures(p)
	if not real.is_empty():
		return real
	var o := ClubRules.player_ovr(p, LeagueEnvIO.load_overall(), catalog)
	if p.is_pitcher():
		return [["OVR", UiTheme.shown_text(o)], ["구위", UiTheme.shown_text(p.pitching.stuff(catalog))], ["제구", UiTheme.shown_text(p.pitching.control)], ["구속", "%d" % roundi(p.pitching.fastball_speed())]]
	return [["OVR", UiTheme.shown_text(o)], ["컨택트", UiTheme.shown_text(p.batting.contact())], ["파워", UiTheme.shown_text(p.batting.power())], ["주력", UiTheme.shown_text(p.batting.speed)]]


## His real season's line from the roster pack (Player.record) as four figures, or [].
static func record_figures(p: Player) -> Array:
	var r := p.record
	if r.is_empty():
		return []
	if r.has("era"):
		return [["평균자책점", "%.2f" % float(r["era"])], ["승-패", "%d-%d" % [int(r.get("w", 0)), int(r.get("l", 0))]], ["세이브" if int(r.get("sv", 0)) >= int(r.get("hld", 0)) else "홀드", str(maxi(int(r.get("sv", 0)), int(r.get("hld", 0))))], ["탈삼진", str(int(r.get("so", 0)))]]
	return [["타율", BattingLine.rate_text(float(r.get("avg", 0.0)))], ["홈런", str(int(r.get("hr", 0)))], ["타점", str(int(r.get("rbi", 0)))], ["OPS", BattingLine.rate_text(float(r.get("ops", 0.0)))]]


## A batter's season as the park's scoreboard shows it (the user, 2026-11-23: "a KBO board shows
## the season, not ratings"): the game's season when he has one, else his real one from the roster
## pack, else dashes. Strings by key: label, avg, ab, h, hr, rbi, sb, obp, slg.
func board_stats(p: Player) -> Dictionary:
	var s := _season()
	if s != null and s.book.batting.has(p.id) and (s.book.batting[p.id] as BattingLine).pa > 0:
		var b: BattingLine = s.book.batting[p.id]
		return {"label": "%d 시즌" % s.season_year, "avg": BattingLine.rate_text(b.average()), "ab": str(b.ab), "h": str(b.hits), "hr": str(b.home_runs),
			"rbi": str(b.rbi), "sb": str(b.stolen_bases), "obp": BattingLine.rate_text(b.on_base()), "slg": BattingLine.rate_text(b.slugging())}
	var r := p.record
	if not r.is_empty() and not r.has("era"):
		return {"label": "%d 시즌" % int(r.get("year", 0)), "avg": BattingLine.rate_text(float(r.get("avg", 0.0))), "ab": str(int(r.get("ab", r.get("pa", 0)))), "h": str(int(r.get("h", 0))),
			"hr": str(int(r.get("hr", 0))), "rbi": str(int(r.get("rbi", 0))), "sb": str(int(r.get("sb", 0))), "obp": BattingLine.rate_text(float(r.get("obp", 0.0))) if r.has("obp") else "-",
			"slg": BattingLine.rate_text(float(r.get("slg", 0.0))) if r.has("slg") else "-"}
	return {"label": "시즌 기록 없음"}


## A man may be hurt (Injuries): if he is, he is out of the game at once (AiManager.hurt) and
## on the injured list after it (GameState.injured).
func _maybe_hurt(player_id: String, cause: String, chance: float) -> void:
	var rng := Rng.new(hash("hurt:%d:%d:%s" % [seed_value, _pitch_count, player_id]))
	if not rng.chance(chance):
		return
	var days := Injuries.days_for(rng, cause)
	game.injured[player_id] = [days, cause]
	manager.hurt[player_id] = true
	var who := game.teams[0].player(player_id)
	if who == null:
		who = game.teams[1].player(player_id)
	banner = "부상: %s  (%s · %d일)" % [who.name if who != null else "", Injuries.CAUSES.get(cause, "부상"), days]
	banner_time = 3.0


## Reached on four balls or a pitch that hit him: a short scene and on to the next batter (the
## user, 2026-11-23: no long run to first for anything but a hit — he lets the bat go and
## starts for first, and the picture goes over to the next plate appearance). _trot: "walk",
## "hbp", "hurt" (hit and hurt: he does not go; a man runs for him), or "".
var _trot := ""
## The scene's length (s); a hit batter flinches for HURT_STILL first.
const TROT_TIME := 3.1
const HURT_STILL := 0.9
## The scene opens in the pitch's own picture, as a broadcast's does: the ball into the mitt
## (or into him, and his flinch), the batter letting his bat go and setting off, and only then
## the cut to the walk's own shot, this long (s) after he sets off, him already on his way in
## it (_trot_cut_at: 0.9 s into a walk). (Cut to it as the ball reached the mitt, the picture
## changed under the pitch — the user, 2026-12-06: "바로가 진짜 바로면 안돼 … 컷씬들이
## 자연스럽게"; cut to it with him standing in the box half a second, it came a beat late:
## "한박자 늦게 나오네".)
const TROT_HOLD := 0.4
## He stays in his stance watching ball four in, lets the bat go (s into the scene) and goes as
## he lets it go (s), then jogs (m/s).
const TROT_LET_GO := 0.4
const TROT_GO := 0.5
const TROT_SPEED := 4.4
## The bat's fall from his hand to the ground (s).
const BAT_FALL := 0.42
## The walk to first's shots, one picked each time (the user, 2026-12-02: "the shot of him
## going to first is always the same, monotonous"), each [the camera (field m), how much of the
## picture he fills (m either side of him)]: from the infield grass up the line, the broadcast's
## own; from beside the first-base dugout, low, as he comes up the line toward it; from behind
## the plate and above, the catcher and the umpire in the picture; from past first on the foul
## side, long, as the base coach sees him come; high over the third-base seats, the infield.
const TROT_SHOTS: Array = [
	[Vector3(7.0, 10.0, 1.55), 1.9],
	[Vector3(17.0, 4.5, 1.1), 1.7],
	[Vector3(-1.5, -9.0, 4.6), 3.2],
	# (On the foul side past the bag, so the first baseman, holding his place on the fair side,
	# is not between him and the camera.)
	[Vector3(27.0, 17.0, 2.4), 1.7],
	[Vector3(-16.0, -6.0, 10.0), 5.0],
]
var _trot_shot := 0
var _last_trot_shot := -1
## A tool's steal margin for every steal (s; < 0: as the game works it out), to make close plays.
static var steal_margin_only := -1.0
## A tool's choice of shot (−1: picked as in a game).
static var trot_shot_only := -1


## Another shot than last time, from the game's own state (the same game plays it the same way).
func _pick_trot_shot() -> int:
	if trot_shot_only >= 0:
		return trot_shot_only
	var n := TROT_SHOTS.size()
	var at := absi(hash("%s:%d:%d" % [_batter_at_start, game.inning, game.score[0] + game.score[1] * 7])) % n
	if at == _last_trot_shot:
		at = (at + 1 + absi(hash(game.inning)) % (n - 1)) % n
	_last_trot_shot = at
	return at


## The picture dissolves into the next plate appearance over this long (s).
const DISSOLVE := 0.45
var _trot_begun := false
var _bat_landed := false
var _trot_cut := false
var _trot_yaw := 0.0
var _bat_from := Vector3.ZERO
var _bat_to := Vector3.ZERO
var _bat_let_go := -1.0
var _dissolve: TextureRect


func result_already_shown() -> bool:
	return _play_shown


func result_hold() -> float:
	match _trot:
		"walk", "hurt":
			return TROT_TIME
		"hbp":
			return TROT_TIME + HURT_STILL
	return 0.0


## The batter each frame of that scene, after the duel has posed him in his stance (it does
## every frame: posed from the game's step instead, he slid to first in his stance).
func _pose_players() -> void:
	_motion_clock += _frame_time
	super._pose_players()
	if state == State.RESULT and _trot != "" and batter != null and _play_time < 0.0:
		_pose_trot()


func _pose_trot() -> void:
	var start := Vector3(_box.x * (-1.0 if settings.bats_left else 1.0), _box.y, 0.0)
	if not _trot_begun:
		_trot_begun = true
		_trot_cut = true
		_trot_shot = _pick_trot_shot()
		_trot_yaw = batter.rotation.y
		_bat_let_go = -1.0
		_bat_landed = false
		_strides.erase(batter)
		if _trot != "walk":
			batter.ease_from_shown(0.3)
	batter.frame_time = _frame_time
	var hit := _trot != "walk"
	# On ball four he is left in his stance as the duel poses him, the bat in his hands, until
	# he lets it go. (Up out of it into a recorded standing pose that has no bat, the bat had
	# gone from his hands before he let it go.)
	if not hit and state_time < TROT_LET_GO:
		return
	# The bat: let go (a hit batter drops it at once), it falls beside the box.
	var let_go := 0.1 if hit else TROT_LET_GO
	if state_time >= let_go and _bat_let_go < 0.0:
		if not hit:
			batter.ease_from_shown(0.35)
		_bat_let_go = state_time
		batter.show_bat = false
		_bat_from = batter.global_transform * batter.ball_spot(&"RightHand")
		var side := signf(start.x) if start.x != 0.0 else -1.0
		var land := Field.to_world(Vector3(start.x + side * (0.35 if hit else 0.9), start.y - (0.15 if hit else 0.55), 0.0))
		_bat_to = Vector3(land.x, 0.034, land.z)
		_dropped_bat.visible = true
	if _bat_let_go >= 0.0:
		var k := clampf((state_time - _bat_let_go) / BAT_FALL, 0.0, 1.0)
		# The bat on the dirt (sfx/bat_drop: a real recording where the local pack has it).
		if k >= 1.0 and not _bat_landed:
			_bat_landed = true
			if sound != null and GameAudio.variants("sfx/bat_drop").size() > 0:
				sound.play_at("sfx/bat_drop", Field.to_field(_bat_to), -4.0)
		var at_bat := _bat_from.lerp(_bat_to, k)
		at_bat.y = lerpf(_bat_from.y, _bat_to.y, k * k)
		var yaw := PI * 0.5 + (float(_pitch_count % 7) - 3.0) * 0.25
		_dropped_bat.transform = Transform3D(Basis(Vector3.UP, yaw * k) * Basis(Vector3.BACK, lerpf(0.3, PI * 0.5, k)), at_bat)
	# Hit by the pitch: he turns from it and bends over it a moment; hurt, he stays so.
	if hit and (state_time < HURT_STILL or _trot == "hurt"):
		batter.apply(PuppetClips.flinch())
		return
	var t := state_time - (HURT_STILL if hit else 0.0)
	var first := Vector2(Field.FIRST_BASE.x, Field.FIRST_BASE.y)
	var from := Vector2(start.x, start.y)
	var at := _trot_at(from, t)
	var ahead := _trot_at(from, t + 0.3)
	batter.position = Field.to_world(Vector3(at.x, at.y, 0.0))
	# He turns toward first as he straightens up, and with the line as he joins it.
	if t > 0.12:
		var toward := ahead if ahead.distance_to(at) > 0.2 else first
		_trot_yaw = lerp_angle(_trot_yaw, _yaw_toward(at, toward), clampf(_frame_time * 8.0, 0.0, 1.0))
	batter.rotation.y = _trot_yaw
	batter.look_at_world(Field.to_world(Vector3(first.x, first.y, 1.5)))
	# His jog is recorded (MotionMatcher), from the moment he has let the bat go: where he will
	# be shows the recording he is about to set off.
	var vel := (_trot_at(from, t + 0.05) - _trot_at(from, t - 0.05)) / 0.1
	if t > TROT_LET_GO and locomote(batter, vel, _trot_at(from, t + 0.2) - at, _trot_at(from, t + 0.4) - at):
		return
	if t - TROT_GO <= 0.0:
		# (Recorded: the made-up standing pose had been left here, stiff as a post.)
		var lib := GestureMotion.shared()
		if lib != null and lib.has(stand_clip()):
			batter.apply_joints(lib.frame(stand_clip(), t), lib.clips[stand_clip()])
		else:
			batter.apply(PuppetClips.standing())
	else:
		batter.apply(PuppetClips.run_at(_stride(batter, vel.length()), vel.length() / SPRINT))


## Where the batter is `t` s into his walk to first from `from` (field): still until TROT_GO,
## then up to TROT_SPEED over 0.6 s; he joins the line a few steps up it, on its foul side (the
## runner's lane), and goes on along it.
static func _trot_at(from: Vector2, t: float) -> Vector2:
	var first := Vector2(Field.FIRST_BASE.x, Field.FIRST_BASE.y)
	var join := Vector2(3.4, 3.0)
	var tau := t - TROT_GO
	var ran := 0.0
	if tau > 0.0:
		ran = TROT_SPEED * (tau * tau / 1.2 if tau < 0.6 else tau - 0.3)
	var leg := from.distance_to(join)
	return from.move_toward(join, ran) if ran <= leg else join.move_toward(first, ran - leg)


## The scene's camera: from the infield grass up the first-base line, on him from the front as
## he lets the bat go and comes up the line; never so near that he fills the picture.
func _trot_camera(delta: float) -> void:
	var him := Field.to_field(batter.global_position)
	var shot: Array = TROT_SHOTS[clampi(_trot_shot, 0, TROT_SHOTS.size() - 1)]
	var eye: Vector3 = shot[0]
	var away := Vector3(eye.x - him.x, eye.y - him.y, eye.z - 1.05).length()
	var look := Vector3(him.x, him.y, 1.05)
	# Framed by how much of the picture he is to fill: his half-height (m) at that distance.
	var fov := clampf(rad_to_deg(2.0 * atan(float(shot[1]) / maxf(away, 1.0))), 12.0, 50.0)
	_follow_target = look if _trot_cut else _follow_target.lerp(look, clampf(delta * 8.0, 0.0, 1.0))
	camera.fov = fov if _trot_cut else lerpf(camera.fov, fov, clampf(delta * 6.0, 0.0, 1.0))
	_trot_cut = false
	camera.position = Field.to_world(eye)
	camera.look_at(Field.to_world(_follow_target))
	catcher.visible = true
	umpire.visible = true


## The picture as it is now, laid over the next one and let go: a broadcast's dissolve from
## one shot to another.
func _begin_dissolve() -> void:
	if _dissolve == null or DisplayServer.get_name() == "headless":
		return
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return
	_dissolve.texture = ImageTexture.create_from_image(image)
	_dissolve.modulate.a = 1.0
	_dissolve.visible = true


func _build_dissolve() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_dissolve = TextureRect.new()
	_dissolve.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dissolve.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dissolve.stretch_mode = TextureRect.STRETCH_SCALE
	_dissolve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dissolve.visible = false
	layer.add_child(_dissolve)


## What the achievements count of this game (GameFeats), from its first event.
var feats: GameFeats
## The easiest difficulty the person played a pitch at in this game (−1: none yet).
var _person_level := -1


var _pa_keys: Dictionary = {}
var _person_pa_keys: Dictionary = {}


## The share of the game's plate appearances he played himself, at bat or on the mound (0 to 1).
func person_share() -> float:
	return float(_person_pa_keys.size()) / maxf(float(_pa_keys.size()), 1.0)


## Whose lines count for the achievements ("" his whole side; a career, the player's own).
func feats_player() -> String:
	return ""


## The difficulty this game pays at: the easiest he played a pitch at; a game he only watched
## or managed without stepping in pays 프로's at most (Difficulty.reward).
func played_level() -> int:
	if _person_level >= 0:
		return _person_level
	return mini(Difficulty.by_id(Settings.difficulty), Difficulty.Level.PRO)


## How much of a full game's points this one pays: the share of nine innings played (a
## three-inning game paid as much as nine, and was the quickest way to the shop).
func profile_share() -> float:
	return clampf(float(game.rules.innings) / 9.0, 0.3, 1.0) if game != null else 1.0


## The player's club (0 away, 1 home), or −1 when he only watches.
func own_team() -> int:
	return human_team


## A substitution the player chose in the menu.
## Men sent up to pinch-hit (their card says so in their first turn).
var pinch_hitters: Dictionary[String, bool] = {}


## The player's changes chosen during a plate appearance, made before the next one: the KBO
## (공식야구규칙 5.10) changes players while the ball is dead, and a pitcher who comes in faces
## his first batter to the end of his turn — no three-batter minimum in the first team, 2026
## (the user, 2026-12-04: "선수 교체할 때 다음 타석에 교체되게 해 KBO 규정대로"). A pitching
## or fielding change waiting when the side comes off the field is made as it goes back out.
var pending_subs: Array[GameEvent] = []
## The plate appearance they were chosen in (or last looked at).
var _pending_pa := ""


func _pa_key_now() -> String:
	return "%d%s%s" % [game.inning, game.top, game.batter_id()]


## A pitch has been thrown to the batter now up.
func pa_under_way() -> bool:
	return game != null and (not pa_pitches.is_empty() or game.balls > 0 or game.strikes > 0)


## The player's change: made now, with its scene, before the first pitch to a batter; else
## before the next plate appearance. What became of it, for the screen.
func substitute(event: GameEvent) -> String:
	if pa_under_way():
		pending_subs.append(event)
		_pending_pa = _pa_key_now()
		return "다음 타석 교체 예약"
	_make_change(event)
	return "교체 완료"


func cancel_pending(event: GameEvent) -> void:
	pending_subs.erase(event)


func _make_change(event: GameEvent) -> void:
	_apply(event)
	_dress_for_half()
	_new_duel()
	_place_cast()
	_push_people(false)


## The changes waiting for a new plate appearance, made as it starts (each made again from the
## game as it stands: the man may have gone, the side may be batting).
func _make_pending_changes() -> void:
	if pending_subs.is_empty() or game.over or _pa_key_now() == _pending_pa:
		return
	_pending_pa = _pa_key_now()
	var left: Array[GameEvent] = []
	var redress := false
	for e: GameEvent in pending_subs:
		var team := game.teams[e.team]
		var now: GameEvent = null
		var waits := false
		match e.change:
			GameEvent.Change.PITCHER:
				waits = game.fielding() != e.team and team.pitcher_id == e.out_id
				if game.fielding() == e.team and team.pitcher_id == e.out_id:
					now = SubstitutionOptions.pitcher_change(game, e.team, e.in_id)
			GameEvent.Change.DEFENSE, GameEvent.Change.POSITION:
				waits = game.fielding() != e.team and team.slot_of(e.out_id) >= 0
				if game.fielding() == e.team and team.slot_of(e.out_id) >= 0:
					now = e
			GameEvent.Change.PINCH_HITTER:
				if game.batting() == e.team and game.batter_id() == e.out_id:
					now = e
				else:
					waits = team.slot_of(e.out_id) >= 0
			GameEvent.Change.PINCH_RUNNER:
				for base: int in [1, 2, 3]:
					if game.batting() == e.team and _id_on(base) == e.out_id:
						now = e
		if now == null:
			if waits:
				left.append(e)
			continue
		if not SubstitutionOptions.check(game, now).is_empty():
			continue
		_apply(now)
		_time_called = 0.0
		redress = redress or now.change != GameEvent.Change.PINCH_RUNNER
	pending_subs = left
	if redress:
		_dress_for_half()


## Squares to bunt at the pitch on its way (the player's Space key, docs/04 2.2).
func bunt() -> void:
	if not human_bats() or state != State.LIVE or duel.phase != PitchDuel.Phase.FLIGHT:
		return
	if duel.swing_at(duel.ideal_contact_time, SwingAttempt.Kind.BUNT, Vector2(aim_point.x, aim_point.z), true):
		duel.swing.bunt_angle = 20.0 if aim_point.x > 0.0 else -20.0
		_begin_swing_pose()
		_foresee_bunt_strikeout()


# --- The pitch, through the resolver ---


func _new_duel() -> void:
	if game == null:
		return
	_after_running = false
	_play_shown = false
	# (A replay over in the step before this, its putting back not yet done by the picture's
	# frame: done there afterwards, it emptied the box for the new man's whole first pitch, the
	# aiming bat hanging over the plate under his card — match_shots --hr-finish, 2026-12-06.)
	if _replay_shown:
		_replay_over()
	if _box_empty:
		_box_empty = false
		batter.visible = true
	# (The last batter's dropped bat goes with him: shown again by a replay of his play, it lay
	# by the plate through the next man's turn, the user 2026-12-04: "바닥에 있는 배트는 또 뭐야".)
	if _dropped_bat != null:
		_dropped_bat.visible = false
	_apply_forms()
	# A new man up stands in his stance from the first frame (SwingMotion.stand).
	if game.batter_id() != _stance_for:
		_stance_for = game.batter_id()
		if swing_motion != null:
			swing_motion.stand()
			batter.reset_motion()
			batter.ease_stop()
	_pitch_count += 1
	if _clear_track:
		pa_pitches.clear()
		_clear_track = false
	var release_point := settings.release_point
	_person_flags()
	duel = resolver.new_duel(game)
	duel.settings.release_point = release_point
	settings = duel.settings
	_carry_way_back()
	_pitch_clock = -1.0
	_swing_clock = -1.0
	_load_started = false
	_swing_shown = false
	var pitcher_player := game.fielding_team().player(game.pitcher_id())
	_arsenal = AiPitcher.options_for(pitcher_player, catalog)
	pitch_ids.clear()
	for o: AiPitcher.Option in _arsenal:
		pitch_ids.append(o.type.id)
	selected_pitch = clampi(selected_pitch, 0, maxi(pitch_ids.size() - 1, 0))
	target = duel.zone.center()
	aim_point = duel.zone.center()
	_foresee_count()


var _form_key := ""
var _people_key := ""


## A figure takes the player's height and build.
## True when the figure took another model for the build (and painted it).
func _set_body(puppet: Puppet, p: Player, kind: Position.Kind) -> bool:
	var model := puppet as SkinnedPuppet
	if model == null or p == null:
		return false
	var changed := model.set_body(p.height_cm / 100.0, SkinnedPuppet.build_for(p.height_cm, p.weight_kg, kind))
	model.helmet_flaps = &"both" if p.bats == &"S" else &"left"
	var team: Team = null
	for side: int in 2:
		if club(side) != null and club(side).player(p.id) != null:
			team = club(side)
	PlayerLooks.dress(model, p, (_season().season_year if _season() != null else 2026) - p.born, {}, team)
	return changed


## The club's letter on the cap and helmet (the first letter of its nickname in English).
func _logo(puppet: Puppet, team: int) -> void:
	var model := puppet as SkinnedPuppet
	if model == null or _styles.is_empty():
		return
	model.set_logo(_styles[team].cap_letter, _styles[team].cap_ink())


## Hair colour: nearly black for the local players; the foreign players' run from black to
## brown to fair (A).
static func hair_color_of(p: Player) -> Color:
	if p.origin != &"foreign":
		return Color(0.06, 0.05, 0.045)
	var shades: Array[Color] = [Color(0.06, 0.05, 0.045), Color(0.18, 0.11, 0.06), Color(0.32, 0.22, 0.12), Color(0.55, 0.42, 0.24)]
	return shades[absi(hash(p.id + ":hair")) % shades.size()]


## The pitcher's and the batter's own forms: recorded deliveries and swings
## from the local pack, chosen per player (FormCatalog). With runners on, the delivery is from
## the set position.
func _apply_forms() -> void:
	if game.over:
		return
	var pitcher_player := game.fielding_team().player(game.pitcher_id())
	var batter_player := game.batting_team().player(game.batter_id())
	var people := "%s/%s" % [game.pitcher_id(), game.batter_id()]
	if people != _people_key:
		# A new batter or pitcher: his body, and his name and number on his back.
		_people_key = people
		# (A pitcher who came in during a half had worn the number and name of the man he
		# relieved: the fielders are dressed at the change of sides.)
		if pitcher_player != null and pitcher_player.id != _dressed_pitcher and not _styles.is_empty():
			_dressed_pitcher = pitcher_player.id
			_dress(pitcher, _style_for(game.fielding()), pitcher_player.number, pitcher_player.name, false, false)
			_logo(pitcher, game.fielding())
			if not _set_body(pitcher, pitcher_player, Position.Kind.P) and pitcher is SkinnedPuppet:
				(pitcher as SkinnedPuppet).repaint()
		else:
			_set_body(pitcher, pitcher_player, Position.Kind.P)
		_set_body(batter, batter_player, Position.Kind.DH)
		if batter_player != null and not _styles.is_empty():
			_dress(batter, _style_for(game.batting()), batter_player.number, batter_player.name, true)
	if not use_motion:
		return
	var pf := FormCatalog.pitch_form(pitcher_player)
	var sf := FormCatalog.swing_form(batter_player, pitcher_player.throws if pitcher_player != null else &"R")
	var key := "%s/%s" % [pf, sf]
	if key != _form_key and (pf != "" or sf != ""):
		_form_key = key
		var p_clip := MotionLibrary.find(&"pitch", StringName(pf) if pf != "" else &"default")
		var s_clip := MotionLibrary.find(&"swing", StringName(sf) if sf != "" else &"default")
		var high := MotionLibrary.find(&"swing", StringName(sf + "_high")) if sf != "" else null
		var low := MotionLibrary.find(&"swing", StringName(sf + "_low")) if sf != "" else null
		set_motion(p_clip, s_clip, high, low)
		_box = Field.to_field(batter.position)
		_box.x = -absf(_box.x)
	if pitch_motion != null:
		pitch_motion.use_stretch(game.runners_on() > 0)


func _ai_pitch_decision() -> PitchDecision:
	return resolver.tire(game, resolver.controllers[game.fielding()].choose_pitch(game, duel))


## As the pitch leaves the hand: the count's lines made ready again if anything was said since,
## and a pitch on its way into the batter has its line made ready (it is said a moment later,
## when it reaches him).
func _release() -> void:
	super._release()
	# (Again now the pitch is thrown: a throw-over since the count's lines were made ready had
	# put its own line in the log, and the strikeout said was another of its lines — play_audit
	# --bat --throwovers, 2026-12-08.)
	_foresee_count()
	_foresee_hit_batter()


func _foresee_hit_batter() -> void:
	if commentary == null or game == null or game.over or duel == null or not duel.heading_at_batter():
		return
	var hbp := GameEvent.plate_appearance(PaResult.Kind.HIT_BY_PITCH, GameFlow.forced_moves(game), 1)
	prefetch.append_array(forecast_lines([hbp] as Array[GameEvent], PitchDuel.Result.HIT_BY_PITCH))


func _ai_react() -> void:
	if resolver.is_bunting():
		AiBatter.bunt(duel, _ai_rng)
	elif not resolver.batter_takes(game):
		resolver.controllers[game.batting()].react(game, duel)


func _finish_on_contact() -> bool:
	return true


func _umpire_busy() -> bool:
	return _time_called >= 0.0


func _finish_pitch() -> void:
	if swing_motion != null:
		swing_motion.relax()
	_track_pitch()
	_last_pitch_result = duel.result
	_note_landing()
	resolver.last_play = null
	var events := resolver.after_pitch(game, duel)
	var play := resolver.last_play
	if play != null:
		# Hit (or fouled off): the runner's start went into the play, or he goes back.
		_steal_jump = NAN
		_steal_held = false
	banner = _pitch_banner(events)
	if duel.pitch != null and duel.decision != null:
		var swung := human_bats() and duel.swing != null and duel.swing.resolved and swing_feedback_visible()
		last_pitch = {"at": hud_clock, "speed": duel.pitch.release_speed_kmh(), "label": duel.decision.type.label,
			"family": duel.decision.type.family, "call": "" if play != null and not play.foul else banner,
			"timing": duel.swing.judgment if swung else &""}
	if play != null and not play.foul:
		# How a ball in play turns out is seen, not told beforehand (the line comes when the
		# play is over); only what the umpire declares while the ball is in the air is.
		banner = "인필드 플라이" if play.infield_fly else ""
	banner_time = 2.4
	# The plate umpire's warning or sending off for a pitch at a batter (KBO rules on the
	# beanball): said over the screen with the pitch's call, and in the commentary line.
	if resolver.last_call != "":
		var who := game.fielding_team().player(game.pitcher_id())
		var said := resolver.last_call
		if said.ends_with("퇴장") and who != null:
			said = "%s %s" % [who.name, said]
		banner = said if banner == "" else "%s · %s" % [banner, said]
		banner_time = 3.4
		last_text = "주심 %s" % said
		# A pitch at a man's head, a pitcher sent off for a beanball, sometimes a warning:
		# both benches empty (the user, 2026-11-23: "bench-clearing after a hit by pitch").
		var tempers := resolver.last_call.ends_with("퇴장") or (resolver.last_call == "경고: 빈볼" and Rng.new(hash("clear:%d:%d" % [seed_value, _pitch_count])).chance(0.5))
		if tempers and broadcast.enabled and park != null:
			_plan_bench_clear()
			var clear := Broadcast.segment(Broadcast.Kind.BENCH_CLEAR)
			clear.shots = bench_clear_shots()
			broadcast.push(clear)
	if play != null and not play.foul:
		_play = play
		_moves = PlayMoves.read(play.timeline, play.calls)
		_play_time = 0.0
		_pending = events
		# Its line made ready while it is shown.
		prefetch.append_array(forecast_lines(events, _last_pitch_result))
		_runners_at_start = [_id_on(1), _id_on(2), _id_on(3)]
		_batter_at_start = game.batter_id()
		_contact_swing = {}
		if swing_motion != null:
			_contact_swing = {"motion": swing_motion, "kept": swing_motion.keep(), "reach": _reach, "left": settings.bats_left,
				"speed": float(last_pitch.get("speed", 140.0))}
		# Everyone eases from how he stood at contact into the play (the pitcher's follow-
		# through, the infielders' ready crouch, the batter's swing).
		_doing.clear()
		_pos_carry.clear()
		for p: Puppet in _cast():
			_doing[p] = &"between"
		_box_left = -1.0
		_open_choice()
		_open_manual()
		_find_highlights()
		# The picture cuts to the play's camera at contact, as a broadcast does (it swooped in
		# from the pitching camera out in centre field, ten metres a frame).
		_cut = true
		_drop_bat()
		_enter(State.RESULT)
		return
	if play != null and play.foul:
		# Show the foul's flight briefly.
		_play = play
		_moves = PlayMoves.read(play.timeline, play.calls)
		_play_time = 0.0
		_pending = events
		_runners_at_start = [_id_on(1), _id_on(2), _id_on(3)]
		_batter_at_start = game.batter_id()
		_enter(State.RESULT)
		return
	# A pitch that got by the catcher is shown before the runners move up.
	var loose: GameEvent = null
	for e: GameEvent in events:
		if e.kind == GameEvent.Kind.WILD_PITCH or e.kind == GameEvent.Kind.PASSED_BALL:
			loose = e
			continue
		if loose == null:
			_apply(e)
	if loose != null and shows_running_plays() and _show_loose_ball(events, loose):
		return
	# One that got away with nobody on (no event for it): the catcher after it all the same,
	# unless the plate appearance is over with it (the walk to first is shown).
	if loose == null and resolver.last_loose == 2 and shows_running_plays() and _pitch_gets_away(events):
		return
	if loose != null and not shows_running_plays():
		var after := false
		for e: GameEvent in events:
			after = after or e == loose
			if after:
				_apply(e)
	if _finish_steal():
		return
	_take_walk()
	_enter(State.RESULT)


## Ball four: the walk counts at once, so the batter's walk to first is this pitch's scene. (The
## resolver hands it over before the next pitch; taken there, the scene came after the next
## batter's first pitch, him setting off for first in the walker's place — the user, 2026-12-08:
## "볼넷 출루나 등등이 다 판정이 이상해".)
func _take_walk() -> void:
	if game.over or game.balls < 4:
		return
	var walk := resolver.before_pitch(game)
	if walk == null:
		return
	_apply(walk)
	if not game.over:
		show_play_line(2.2)


## Steals, pickoffs and wild pitches are shown on the field (not only reported) when the game
## is being watched pitch by pitch; a manager's summary only reports them.
func shows_running_plays() -> bool:
	return true


## A pitch that got away with nobody on is being shown (_pitch_gets_away).
var _loose_alone := false
## A pitch that got away is being shown, with runners on or not.
var _loose_play := false
## Where the picture of it is taken from: up in front of the plate, looking back at the
## backstop, the catcher going after the ball in it (from the usual camera high behind the
## plate the ball rolled away under it and the picture was of an empty infield).
const LOOSE_EYE := Vector3(0.0, 9.0, 3.0)


func _loose_camera(delta: float) -> void:
	var ball := shown_ball(_play_time)
	var look := Vector3(ball.x * 0.7, minf(ball.y, -1.0), 0.6)
	var follow := clampf(delta * 6.0, 0.0, 1.0)
	_follow_target = look if _cut else _follow_target.lerp(look, follow)
	_cut = false
	camera.fov = 44.0
	camera.position = Field.to_world(LOOSE_EYE)
	camera.look_at(Field.to_world(_follow_target))


## A pitch that got away with runners on: the ball and the catcher going after it as with
## nobody on (_loose_camera), then, a moment after he has it, one cut to beside the bag the lead
## runner is going to, him coming into it (from third he comes home in the first picture). (It
## was the picture from high behind the plate, looking out over the infield: the ball, the
## catcher and the runners all out of it, the mound alone for four seconds — the user,
## 2026-12-08, "폭투 컷씬도 이상하고".)
func _loose_runners_camera(delta: float) -> void:
	var lead := -1
	for i: int in 3:
		if _runners_at_start[i] != "":
			lead = i
	var tl := _play.timeline
	var cut_at := (tl.pickups[0].x if not tl.pickups.is_empty() else RunningPlay.LOOSE_ROLL + 0.9) + LOOSE_BAG_AFTER
	if lead < 0 or lead == 2 or _play_time < cut_at:
		_loose_camera(delta)
		return
	if not _loose_at_bag:
		_loose_at_bag = true
		_cut = true
	var view := _bag_view(lead + 2, "R:%s" % _runners_at_start[lead])
	var follow := clampf(delta * 6.0, 0.0, 1.0)
	_follow_target = view[1] if _cut else _follow_target.lerp(view[1], follow)
	_cut = false
	_close = false
	camera.fov = view[2]
	camera.position = Field.to_world(view[0])
	camera.look_at(Field.to_world(_follow_target))


## The cut to the lead runner's bag comes this long (s) after the catcher has the ball.
const LOOSE_BAG_AFTER := 0.2
var _loose_at_bag := false


## Shows a wild pitch or passed ball: the events from `loose` on wait until it is over.
func _show_loose_ball(events: Array[GameEvent], loose: GameEvent) -> bool:
	# The runners the pitch moves up (on ball four not those the walk moves: PhysicalResolver).
	var runners: Array[String] = ["", "", ""]
	for m: RunnerMove in loose.moves:
		if m.from >= 1 and m.from <= 3:
			runners[m.from - 1] = _id_on(m.from)
	var side := -1.0 if duel.ball.pos.x < 0.0 else 1.0
	_play = RunningPlay.loose_ball(runners, duel.ball.pos, side, resolver.motion)
	_moves = PlayMoves.read(_play.timeline, _play.calls, false)
	_running = true
	_loose_play = true
	_loose_at_bag = false
	_running_pitch = false
	_pickoff_play = false
	_cut = true
	_play_time = 0.0
	_pending.clear()
	var after := false
	for e: GameEvent in events:
		after = after or e == loose
		if after:
			_pending.append(e)
	# (Strike three or ball four with it: the plate appearance is said after the wild pitch.)
	prefetch.append_array(forecast_lines(_pending, _last_pitch_result, _settled_events if game.strikes >= 3 or game.balls >= 4 else Callable()))
	_runners_at_start = runners
	_batter_at_start = ""
	_steal_jump = NAN
	_enter(State.RESULT)
	return true


## A pitch that got by the catcher with the bases empty: the ball to the backstop and him after
## it (RunningPlay.loose_ball with nobody to run). False when the plate appearance ended on it.
func _pitch_gets_away(events: Array[GameEvent]) -> bool:
	# (Its camera: _loose_camera.) Not on ball four or strike three: the walk, or the strikeout
	# or the run to first on it, is what is shown (their events come before the next pitch, not
	# with this one: they were not caught here, and the catcher ran after a ball four before
	# the walk).
	if game.balls >= 4 or game.strikes >= 3:
		return false
	for e: GameEvent in events:
		if e.kind == GameEvent.Kind.PLATE_APPEARANCE:
			return false
	var side := -1.0 if duel.ball.pos.x < 0.0 else 1.0
	var nobody: Array[String] = ["", "", ""]
	# (How far it goes, from the game's own state: the same game plays it the same way.)
	var near := float(absi(hash("%d:%d:%d" % [_pitch_count, game.inning, game.outs])) % 1000) / 999.0
	_play = RunningPlay.loose_ball(nobody, duel.ball.pos, side, resolver.motion, near)
	_moves = PlayMoves.read(_play.timeline, _play.calls, false)
	_running = true
	_loose_alone = true
	_loose_play = true
	_running_pitch = false
	_pickoff_play = false
	_cut = true
	_play_time = 0.0
	_pending.clear()
	_runners_at_start = nobody
	_batter_at_start = ""
	_steal_jump = NAN
	_enter(State.RESULT)
	return true


func _id_on(base: int) -> String:
	var r := game.runner_on(base)
	return r.player_id if r != null else ""


## How a play went, over the field in big letters: only with the commentary line off, as the
## line at the foot of the screen (and the caster) already tell it (the user, 2026-11-23).
func show_play_line(seconds: float) -> void:
	if Settings.commentary:
		return
	banner = last_text
	banner_time = seconds


func _pitch_banner(events: Array[GameEvent]) -> String:
	for e: GameEvent in events:
		if e.kind == GameEvent.Kind.PLATE_APPEARANCE:
			return PaResult.text(e.result)
	match duel.result:
		PitchDuel.Result.BALL:
			return "볼넷" if balls >= 3 else "볼"
		PitchDuel.Result.CALLED_STRIKE:
			return "삼진" if strikes >= 2 else "스트라이크"
		PitchDuel.Result.SWINGING_STRIKE, PitchDuel.Result.FOUL_TIP:
			return "삼진" if strikes >= 2 else "헛스윙"
		PitchDuel.Result.FOUL:
			return "파울"
	return ""


func step(delta: float) -> void:
	if menu != null and menu.visible:
		return
	if pause_menu != null and pause_menu.visible:
		return
	hud_clock += delta
	if broadcast.holding():
		# (Not while the loading screen still covers the game: the line-ups' faces are drawn
		# behind it, and the show starts as it lifts.)
		if not Loading.covering():
			broadcast.step(delta)
		return
	_run_pitch_clock(delta)
	if game.over and broadcast.enabled and not _end_shown:
		_end_shown = true
		# The game that wins the title: the pile at the mound and the manager tossed, the
		# caster's call (FieldScenes.plan_champion), before the end card.
		var won := _title_side()
		if won >= 0 and park != null:
			_rush_plan.clear()
			_field_scenes().plan_champion(won)
			var party := Broadcast.segment(Broadcast.Kind.CHAMPION)
			party.shots = _field_scenes().champion_shots()
			var s := _season()
			party.data = {"side": won, "round": _final_round, "year": s.season_year if s != null else 2026}
			broadcast.push(party)
			var line := "우승! %s, %d 시즌 챔피언입니다!" % [club(won).name if club(won) != null else game.teams[won].short_name, s.season_year if s != null else 2026]
			log.append(line)
			last_text = line
			last_mood = &"hot"
		var seg := Broadcast.segment(Broadcast.Kind.GAME_END)
		# (Pulled back only as far as inside the park: past the stands the ground outside is bare;
		# pulled back to 16 m behind the plate and 20 up, the dugouts' roofs came up into the
		# picture's lower corners — game_film, 2026-12-05.)
		seg.shots = [Broadcast.Shot.make(0.0, Vector3(0.0, -12.0, 12.0), Vector3(0.0, 20.0, 1.0), 50.0, Vector3(0.0, -13.0, 15.0), Vector3(0.0, 28.0, 0.0), 50.0)]
		broadcast.push(seg)
		return
	if game.over:
		state_time += delta
		banner_time = maxf(banner_time - delta, 0.0)
		return
	if _between > 0.0:
		_between -= delta
		banner_time = maxf(banner_time - delta, 0.0)
		return
	if _play_time >= 0.0:
		_pace = _play_pace(delta)
		var dt := delta * _pace
		_play_time += dt
		if hr_trot_on():
			_trot_next_piece()
		if _contact_shown():
			# The swing goes on through the ball, as slowly as the picture.
			_swing_clock += dt
			if swing_motion != null:
				swing_motion.advance(dt)
		_tick_manual(dt)
		_tick_choice(delta)
		state_time = 0.0
		banner_time = maxf(banner_time - delta, 0.0)
		if _play_time >= maxf(_play.timeline.duration, _hr_finish_end()) + PLAY_TAIL:
			_end_play()
		return
	super.step(delta)


func _end_play() -> void:
	_leave_fielder_view()
	_play_time = -1.0
	_doing.clear()
	_manual = null
	_highlights.clear()
	_pace = 1.0
	_release_from.clear()
	_pos_carry.clear()
	_stretch_over.clear()
	_deck_back()
	_finish.clear()
	if on_deck != null:
		on_deck.show_bat = true
	_dropped_bat.visible = false
	_after_running = _running
	_running = false
	_loose_alone = false
	_loose_play = false
	_running_pitch = false
	_pickoff_play = false
	_steal_clock_at = -1.0
	_choice_open = false
	_charge = -1.0
	var counted := not _pending.is_empty()
	# A ball hit (fair or foul) has been shown to its end, the play's camera held on its last
	# moment (PLAY_TAIL): what comes next comes now. (After it the result had stood another
	# 1.5 s, 2.6 after a home run's replay, on a wide of the empty plate — game_film 2026-12-06,
	# the user: "모든 컷씬들의 핵심은 구도와 타이밍이 자연스러워야 해".)
	_play_shown = _play != null and not _after_running
	for e: GameEvent in _pending:
		_apply(e)
	_pending.clear()
	# (Ball four that got away, or the player's steal on it: the walk after it.)
	_take_walk()
	# (A throw-over counts for nothing: no line for it.)
	if _play != null and not _play.foul and counted:
		show_play_line(2.6)
	if last_outcome != null and last_outcome.walk_off and broadcast.enabled and park != null and _title_side() < 0:
		# A walk-off: his side pours out to mob him at the plate (one that wins the title goes
		# straight to the title's celebration).
		_plan_walk_off(last_outcome.batter_id)
		var mob := Broadcast.segment(Broadcast.Kind.WALK_OFF)
		mob.shots = [Broadcast.Shot.make(0.0, Vector3(9.0, -5.0, 2.6), Vector3(0.0, 0.8, 1.1), 36.0, Vector3(7.0, -4.0, 2.2), Vector3(0.0, 0.8, 1.2), 30.0)]
		broadcast.push(mob)
	if _play != null and broadcast.enabled and _replay_wanted():
		if _play.result == PaResult.Kind.HOME_RUN:
			# The batting side's stand on its feet, then the ball again.
			if not game.over and park != null:
				var fans := Broadcast.segment(Broadcast.Kind.FANS)
				fans.shots = [stage_shot(game.batting())]
				broadcast.push(fans)
			_push_replay(_play, &"home_run")
		elif _play.hard_made and _play.hard_odds <= PlayHighlight.DOUBTFUL_CATCH:
			_push_replay(_play, &"catch")
	_play = null
	_enter(State.RESULT)


## Applies an event to the game and the books.
func _apply(e: GameEvent) -> void:
	_note_final()
	var batter := game.batter_id()
	var inning_before := game.inning
	var out := GameFlow.apply(game, e)
	last_outcome = out
	if feats == null and own_team() >= 0:
		feats = GameFeats.for_side(own_team(), feats_player())
	if feats != null:
		feats.note(game, e, out)
	scorer.record(game, e, out)
	manager.note_change(game, e)
	if e.kind == GameEvent.Kind.SUBSTITUTION and e.change == GameEvent.Change.PINCH_HITTER:
		pinch_hitters[e.in_id] = true
	if e.kind == GameEvent.Kind.PLATE_APPEARANCE:
		_clear_track = true
		if not pa_results.has(batter):
			pa_results[batter] = PackedStringArray()
		pa_results[batter].append(short_result(e.result))
		# Reached on four balls or a pitch: he walks to first (the trot), and a hit batter may
		# be hurt — replaced by a pinch runner at once, out of the game.
		_trot = ""
		if e.result in [PaResult.Kind.WALK, PaResult.Kind.INTENTIONAL_WALK, PaResult.Kind.HIT_BY_PITCH]:
			_trot = "hbp" if e.result == PaResult.Kind.HIT_BY_PITCH else "walk"
		if e.result == PaResult.Kind.HIT_BY_PITCH:
			game.scene_rolls = true
			var head := game.head_hits.has(batter)
			_maybe_hurt(batter, "head" if head else "hbp", Injuries.HEAD if head else Injuries.HBP)
			if game.injured.has(batter):
				_trot = "hurt"
				# The trainer and a teammate come out and help him off (the user, 2026-11-23:
				# "injury: replaced, helped off").
				if broadcast.enabled and park != null:
					_trot = ""
					_plan_injury(batter, out.batting_before)
					var help := Broadcast.segment(Broadcast.Kind.INJURY)
					help.shots = injury_shots()
					broadcast.push(help)
	var text := _describe(e, out, batter)
	_note_result(e, out, batter, inning_before)
	if text != "":
		last_text = text
		log.append(text)
	balls = game.balls
	strikes = game.strikes
	if game.over:
		scorer.finish(game)
		banner = "경기 종료  %s %d : %d %s" % [game.teams[0].short_name, game.score[0], game.score[1], game.teams[1].short_name]
		banner_time = 1e9


## The play as the broadcast graphics put it in a few words (last_result, pa_lines).
func _note_result(e: GameEvent, out: FlowOutcome, batter_id: String, inning: int) -> void:
	var words := ""
	var kind := -1
	match e.kind:
		GameEvent.Kind.PLATE_APPEARANCE:
			kind = e.result
			words = GameSim.play_text(e, out)
			if e.result == PaResult.Kind.HOME_RUN:
				words = ["솔로 홈런", "투런 홈런", "스리런 홈런", "만루 홈런"][clampi(out.scored.size(), 1, 4) - 1]
			elif PaResult.is_hit(e.result) and out.scored.size() > 0 and not words.begins_with("내야"):
				words = words.replace("안타", "적시타") if words.ends_with("안타") else words
			if not pa_lines.has(batter_id):
				pa_lines[batter_id] = PackedStringArray()
			pa_lines[batter_id].append("%d회 %s" % [inning, GameSim.play_text(e, out)])
		GameEvent.Kind.STEAL:
			words = "도루 실패" if not e.moves.is_empty() and e.moves[0].is_out() else "도루 성공"
		GameEvent.Kind.PICKOFF:
			words = "견제사" if not e.moves.is_empty() and e.moves[0].is_out() else ""
		GameEvent.Kind.WILD_PITCH:
			words = "폭투"
		GameEvent.Kind.PASSED_BALL:
			words = "포일"
	if words != "":
		last_result = {"at": hud_clock, "text": words, "runs": out.scored.size(), "kind": kind, "side": out.batting_before}


## Lines the play-by-play will say soon, worked out ahead for the caster's voice server to make
## while the play is shown (MatchSound passes them on, then empties this): a line made only when
## it was said came seconds late, after the next pitch, or was dropped for a newer one (the
## user, 2026-12-03: "해설이 안 나오거나 이상한 타이밍에 나와").
var prefetch := PackedStringArray()
var _forecasting := false
var _foreseen_count := ""


## The lines these events will put in the log, worked out now on a copy of the game, as if the
## last pitch was `last_pitch`; `then`, given the copy after them, may add more (a strikeout's
## event, made from the count the strike leaves).
func forecast_lines(events: Array[GameEvent], last_pitch: PitchDuel.Result, then: Callable = Callable()) -> PackedStringArray:
	var lines := PackedStringArray()
	if commentary == null or game == null or game.over:
		return lines
	var real := game
	var real_mood := last_mood
	var real_last := _last_pitch_result
	var size := log.size()
	game = real.duplicate_state()
	_last_pitch_result = last_pitch
	_forecasting = true
	var todo: Array[GameEvent] = events.duplicate()
	var i := 0
	var ended := false
	var changes := 0
	while i < todo.size():
		var e := todo[i]
		var batter := game.batter_id()
		var flow := GameFlow.apply(game, e)
		# (A runner put out for the third out ends the half as a plate appearance does: the
		# change for the next half came late after a pickoff or a man caught stealing, play_audit
		# --steals, 2026-12-08.)
		ended = ended or e.kind == GameEvent.Kind.PLATE_APPEARANCE or flow.half_over
		var text := _describe(e, flow, batter)
		if text != "":
			lines.append(text)
			# (The next line's wording is picked by how many came before it.)
			log.append(text)
		i += 1
		if i == todo.size() and then.is_valid():
			todo.append_array(then.call(game) as Array[GameEvent])
			then = Callable()
		# The plate appearance over: the changes the computer's manager makes before the next
		# man's first pitch (a pitching change, a pinch hitter), decided from the game as these
		# events leave it, as he will decide them then (their lines came late: the user,
		# 2026-12-08, "해설 늦음").
		if i == todo.size() and ended and changes < MAX_FORESEEN_CHANGES and not game.over:
			var change := _foresee_change()
			if change != null:
				todo.append(change)
				changes += 1
	log.resize(size)
	_forecasting = false
	game = real
	last_mood = real_mood
	_last_pitch_result = real_last
	return lines


## At most this many of the manager's changes in a row are foreseen.
const MAX_FORESEEN_CHANGES := 3


## The change the computer's manager would make now in the game being forecast (a copy), or
## null. He decides from the game alone, with no chance in it; his lists of the hurt and the
## sent-off, which deciding empties, are kept as they were.
func _foresee_change() -> GameEvent:
	if manager == null:
		return null
	var hurt := manager.hurt.duplicate()
	var ejected := manager.ejected.duplicate()
	var change := manager.next_change(game)
	manager.hurt = hurt
	manager.ejected = ejected
	return change if change != null and change.kind == GameEvent.Kind.SUBSTITUTION else null


## With two strikes or three balls, the strikeout's and the walk's lines made ready.
func _foresee_count() -> void:
	if commentary == null or game == null or game.over or duel == null:
		return
	var key := "%d %d %d%s%s %d" % [game.balls, game.strikes, game.inning, game.top, game.batter_id(), log.size()]
	if key == _foreseen_count:
		return
	_foreseen_count = key
	if game.strikes == 2:
		for result: PitchDuel.Result in [PitchDuel.Result.CALLED_STRIKE, PitchDuel.Result.SWINGING_STRIKE, PitchDuel.Result.FOUL_TIP]:
			var call := GameEvent.Call.CALLED_STRIKE if result == PitchDuel.Result.CALLED_STRIKE else GameEvent.Call.SWINGING_STRIKE
			prefetch.append_array(forecast_lines([GameEvent.pitch(call)] as Array[GameEvent], result, _strikeout_events))
	if game.balls == 3:
		prefetch.append_array(forecast_lines([GameEvent.pitch(GameEvent.Call.BALL)] as Array[GameEvent], PitchDuel.Result.BALL, func(s: GameState) -> Array[GameEvent]:
			return [GameEvent.plate_appearance(PaResult.Kind.WALK, GameFlow.forced_moves(s), 0)] as Array[GameEvent]))


## The plate appearance a third strike ends (forecast_lines' `then`).
func _strikeout_events(_s: GameState) -> Array[GameEvent]:
	var moves: Array[RunnerMove] = [RunnerMove.out_at_base(0, 1, RunnerMove.OutKind.STRIKEOUT)]
	var k := GameEvent.plate_appearance(PaResult.Kind.STRIKEOUT, moves, 0)
	k.fielders = "2"
	k.direction = 2
	return [k] as Array[GameEvent]


## The plate appearance the last pitch settled, in the game being forecast (forecast_lines'
## `then`): what PhysicalResolver.before_pitch will make of it.
func _settled_events(s: GameState) -> Array[GameEvent]:
	var e := resolver.settled_event(s) if resolver != null else null
	return [e] as Array[GameEvent] if e != null else [] as Array[GameEvent]


## The player squared to bunt with two strikes: a foul bunt is strike three, its line made
## ready now.
func _foresee_bunt_strikeout() -> void:
	if commentary == null or game == null or game.over or game.strikes < 2:
		return
	prefetch.append_array(forecast_lines([GameEvent.pitch(GameEvent.Call.FOUL_BUNT)] as Array[GameEvent], PitchDuel.Result.FOUL, _strikeout_events))


func _describe(e: GameEvent, out: FlowOutcome, batter_id: String) -> String:
	var team := game.teams[out.batting_before]
	var pick := log.size()
	last_mood = &"warm" if e.kind == GameEvent.Kind.STEAL or e.kind == GameEvent.Kind.PICKOFF else &"calm"
	match e.kind:
		GameEvent.Kind.PLATE_APPEARANCE:
			var p := team.player(batter_id)
			var key := Commentary.key_for(e.result, _last_pitch_result)
			# The wind is part of the story of a long fly: carried out by it, or
			# held up by it at the wall.
			var wind: float = resolver.wind_out if resolver != null else 0.0
			var deep: bool = duel != null and duel.contact != null and duel.contact.exit_speed_kmh() > 150.0
			# The situation picks the line: a walk-off, a lead taken or a game tied, runs driven
			# in, a jam escaped (Commentary.best_key).
			var side := out.batting_before
			var lead_before := out.score_before[side] - out.score_before[1 - side]
			var lead_after := game.score[side] - game.score[1 - side]
			var runs := out.scored.size()
			var scoreless := out.score_before[0] == 0 and out.score_before[1] == 0
			key = commentary.best_key(key, runs, out.walk_off, lead_before <= 0 and lead_after > 0, lead_before < 0 and lead_after == 0, out.half_over and out.left_on_base >= 2,
				lead_before < 0 and lead_after > 0, scoreless)
			var play := _play if _play != null and _play.result == e.result else null
			if key == "home_run" and wind > 2.5:
				key = "home_run_wind"
			elif key == "fly_out" and wind < -2.5 and deep:
				key = "fly_out_wind"
			elif play != null and play.hard_made and play.hard_air and (key.begins_with("fly_out") or key.begins_with("line_out")):
				# A ball a fielder got to with no time to spare and held: in the air a great
				# catch, on the ground a diving stop (before a jam escaped: the catch is the story).
				key = "great_catch"
			elif play != null and play.hard_made and not play.hard_air and key.begins_with("ground_out"):
				key = "great_stop"
			elif key == "fly_out" and play != null and play.short_of_fence < 12.0:
				key = "fly_out_deep"
			elif key == "single" and e.direction >= 1 and e.direction <= 6:
				key = "single_infield"
			last_mood = Commentary.mood_of(key)
			return commentary.line(key, pick, p.name if p != null else batter_id, GameSim.play_text(e, out), e.fielders, runs, "", 0, _line_slots(e, out, p, key))
		GameEvent.Kind.STEAL, GameEvent.Kind.PICKOFF:
			var m := e.moves[0]
			var runner := team.player(out.runner_ids[0]) if not out.runner_ids.is_empty() else null
			var who := runner.name if runner != null else ""
			var base := m.out_at if m.is_out() else m.to
			var slots := _line_slots(e, out, null, "")
			if e.kind == GameEvent.Kind.PICKOFF:
				return commentary.line("pickoff", pick, "", "", "", 0, who, base, slots)
			return commentary.line("caught_stealing" if m.is_out() else "steal", pick, "", "", "", out.scored.size(), who, mini(base, 4), slots)
		GameEvent.Kind.WILD_PITCH:
			return commentary.line("wild_pitch", pick, "", "", "", out.scored.size(), "", 0, _line_slots(e, out, null, ""))
		GameEvent.Kind.PASSED_BALL:
			return commentary.line("passed_ball", pick, "", "", "", out.scored.size(), "", 0, _line_slots(e, out, null, ""))
		GameEvent.Kind.SUBSTITUTION:
			var t := game.teams[e.team]
			var who := t.player(e.in_id)
			var gone := t.player(e.out_id)
			var slots := {"team": t.short_name, "out": gone.name if gone != null else ""}
			var key := "substitution"
			match e.change:
				GameEvent.Change.PITCHER:
					key = "pitching_change"
				GameEvent.Change.PINCH_HITTER:
					key = "pinch_hitter"
				GameEvent.Change.PINCH_RUNNER:
					key = "pinch_runner"
			var line := commentary.line(key, pick, who.name if who != null else e.in_id, "", "", 0, "", 0, slots)
			if e.change == GameEvent.Change.PITCHER:
				# (The event is applied by now: how warm he came in is known.)
				var warm := float(game.entered_warmth.get(e.in_id, 1.0))
				# (How warm he is: always when he is not, when he is only on a short line.)
				if warm < 0.6:
					line += ". 몸이 덜 풀린 채 올라옵니다"
				elif warm >= 0.95 and line.length() <= 20:
					line += ". 충분히 몸을 풀었습니다"
			return line
	return ""


## What a line of play-by-play may tell beyond the play (Commentary.SLOTS): where the ball went
## and how it was hit, the pitch of the at-bat that ended it, the score with the batting side
## first, the club, the inning, the pitcher, his strikeouts today (from three), and on a home
## run the man's count for the season (in a league or a career).
func _line_slots(e: GameEvent, out: FlowOutcome, batter: Player, key: String) -> Dictionary:
	var side := out.batting_before
	var team := game.teams[side]
	var slots := {}
	if batter != null:
		var hand := game.teams[1 - side].player(out.pitcher_id)
		slots = Commentary.direction_slots(e.direction, batter.batting_side(hand.throws if hand != null else &"R") == &"L")
	slots["pitch"] = Commentary.pitch_word(e.pitches if e.kind == GameEvent.Kind.PLATE_APPEARANCE else 0)
	# (The leading side's runs first, as a caster says the score.)
	slots["score"] = "%d대 %d" % [maxi(game.score[0], game.score[1]), mini(game.score[0], game.score[1])]
	slots["team"] = team.short_name
	slots["inning"] = "%d회%s" % [out.inning_before, "초" if out.top_before else "말"]
	var pitcher := game.teams[1 - side].player(out.pitcher_id)
	slots["pitcher"] = pitcher.name if pitcher != null else ""
	if key.begins_with("strikeout") and scorer != null:
		# (Worked out ahead, this strikeout is not in the book yet.)
		var k := scorer.book.pitch(out.pitcher_id).strikeouts + (1 if _forecasting else 0)
		slots["k"] = str(k) if k >= 3 else ""
	if key.begins_with("home_run"):
		slots["homer"] = ["솔로", "투런", "쓰리런", "만루"][clampi(out.scored.size(), 1, 4) - 1]
	if key.begins_with("home_run") and batter != null:
		var s := _season()
		if s != null and scorer != null:
			var before: BattingLine = s.book.batting.get(batter.id)
			slots["hr"] = str((before.home_runs if before != null else 0) + scorer.book.bat(batter.id).home_runs + (1 if _forecasting else 0))
	return slots


## The duel HUD's mode follows the player's role this half-inning.
func _sync_mode() -> void:
	mode = &"bat" if human_bats() else (&"pitch" if human_pitches() else &"watch")
	# Taken over in the middle of a plate appearance (an intervention): this pitch is his too.
	if duel != null and duel.phase == PitchDuel.Phase.READY:
		if human_bats() and resolver.person_bats != game.batting():
			duel.settings.dodge = 0.0
			Difficulty.for_batter(duel.settings, resolver.difficulty)
		if human_pitches() and resolver.person_pitches != game.fielding():
			Difficulty.for_pitcher(duel.settings, resolver.difficulty)
	_person_flags()


## A tired arm's ring closes quicker, and a cold reliever's (DuelScene._roll_gauge): up to a
## quarter at the end of his limit. With a runner in scoring position the pressure tells too,
## the more the less composed he is (위기관리, PitchingRatings.composure): up to an eighth quicker.
func gauge_pace() -> float:
	if game == null:
		return 1.0
	var team := game.fielding_team()
	var pitcher := team.player(game.pitcher_id())
	if pitcher == null or pitcher.pitching == null:
		return 1.0
	var pace := 1.0 + 0.25 * clampf(StatResolver.fatigue(game, team, pitcher, true), 0.0, 1.0)
	if game.runner_on(2) != null or game.runner_on(3) != null:
		pace += 0.125 * (1.0 - clampf(pitcher.pitching.composure / 99.0, 0.0, 1.0))
	return pace


## The command of the pitch picked on the wheel (each pitch of his arsenal has its own).
func pitch_command() -> float:
	if selected_pitch >= 0 and selected_pitch < _arsenal.size():
		return _arsenal[selected_pitch].command
	return settings.command


## Tells the resolver which of the coming duel the person makes (his swing, his pitch), and
## at what difficulty (Difficulty, from the settings).
func _person_flags() -> void:
	if resolver == null or game == null:
		return
	resolver.difficulty = Difficulty.by_id(Settings.difficulty)
	resolver.person_bats = game.batting() if human_bats() else -1
	resolver.held_team = human_team
	resolver.person_pitches = game.fielding() if human_pitches() else -1
	# Plate appearances of the game, and those he played (his share of it: rewards).
	var key := "%d%s%s" % [game.inning, game.top, game.batter_id()]
	_pa_keys[key] = true
	if human_bats() or human_pitches():
		_person_level = resolver.difficulty if _person_level < 0 else mini(_person_level, resolver.difficulty)
		_person_pa_keys[key] = true


func _after_result() -> void:
	if _trot != "":
		# The walk to first is over: the picture dissolves into what comes next.
		_begin_dissolve()
		_trot = ""
		_trot_begun = false
		_dropped_bat.visible = false
		batter.show_bat = true
	if _drain():
		return
	if game.over:
		return
	var half := _half_name()
	var new_half := half != _half_key
	if new_half:
		_half_key = half
		_dress_for_half()
		if _broadcast_between():
			_push_half()
		else:
			banner = half
			banner_time = TRANSITION
			_between = TRANSITION
	_new_duel()
	_enter(State.PRE_PITCH)
	_place_cast()
	_sync_mode()
	_snap_camera()
	_push_people(new_half)


## Everything before the next pitch: the end of a plate appearance on a full count,
## substitutions, an intentional walk, a pickoff or a steal. True when a steal or a pickoff is
## being shown as a play: the rest waits until it is over.
func _drain() -> bool:
	resolver.held_team = human_team
	_make_pending_changes()
	for i: int in 40:
		if game.over:
			return false
		var e := resolver.before_pitch(game)
		if e == null:
			return _throw_over()
		if _arm_steal(e):
			continue
		if _show_running(e):
			return true
		_apply(e)
		if e.kind == GameEvent.Kind.PLATE_APPEARANCE and _trot != "" and not game.over:
			# An intentional walk: his walk to first is shown now, before the next batter (it
			# came after the next batter's first pitch: _take_walk).
			show_play_line(2.2)
			_enter(State.RESULT)
			return true
		if e.kind == GameEvent.Kind.SUBSTITUTION:
			_time_called = 0.0
			# (A fielder sent in during a half wore the number of the man he replaced.)
			if e.change == GameEvent.Change.DEFENSE or e.change == GameEvent.Change.POSITION:
				_dress_for_half()
		elif not game.over:
			show_play_line(2.2)
	return false


## Shows a steal or a pickoff as a play before it counts: the pitch or the
## pickoff throw, the catcher's throw, the cover man, the slide and the call. A double steal
## and a throw that gets away are only reported.
func _show_running(e: GameEvent) -> bool:
	if not shows_running_plays():
		return false
	var play: PlayResult = null
	if e.kind == GameEvent.Kind.PICKOFF and e.moves.size() == 1 and game.runner_on(e.moves[0].from) != null:
		var base := e.moves[0].from
		play = RunningPlay.pickoff_at(base, game.runner_on(base).player_id, _stands.get(_pickoff_cover(base), PlaySim.base_xy(base)), resolver.motion)
	elif e.kind == GameEvent.Kind.STEAL and e.moves.size() == 1 and e.fielders != "E2":
		var m := e.moves[0]
		if m.from < 1 or m.from > 2 or game.runner_on(m.from) == null:
			return false
		var cover := Position.Kind.SS if m.from == 1 else Position.Kind.B3
		var margin := resolver.steal_margin(game, m.from) if steal_margin_only < 0.0 else steal_margin_only * (1.0 if not m.is_out() else -1.0)
		play = RunningPlay.steal(m.from, game.runner_on(m.from).player_id, not m.is_out(), margin, cover, _stands.get(cover, PlaySim.base_xy(m.from + 1)), resolver.motion)
	if play == null:
		return false
	_start_running_play(play, e)
	return true


## Puts a steal or a pickoff (or a throw-over, `e` null: nothing to count) on the field.
func _start_running_play(play: PlayResult, e: GameEvent) -> void:
	# Everyone where they stand for the pitch, the new batter in the box.
	var hitter := game.batting_team().player(game.batter_id())
	var pitcher_player := game.fielding_team().player(game.pitcher_id())
	var throws := pitcher_player.throws if pitcher_player != null else &"R"
	settings.bats_left = hitter != null and hitter.batting_side(throws) == &"L"
	settings.throws_left = throws == &"L"
	_apply_forms()
	_place_cast()
	_play = play
	_moves = PlayMoves.read(play.timeline, play.calls, false)
	_running = true
	# (A pitch only in a steal shown from it: a pickoff or a throw-over has none.)
	_running_pitch = e != null and e.kind == GameEvent.Kind.STEAL
	_pickoff_play = e == null or e.kind == GameEvent.Kind.PICKOFF
	_close_running_play()
	_play_time = 0.0
	_pending.clear()
	if e != null:
		_pending.append(e)
		prefetch.append_array(forecast_lines([e] as Array[GameEvent], _last_pitch_result))
	_runners_at_start = [_id_on(1), _id_on(2), _id_on(3)]
	_batter_at_start = ""
	_enter(State.RESULT)


## The person pitching throws over himself (the user, 2026-12-03): Shift + D, W or A to first,
## second or third (docs/04), before he starts his delivery, PICKOFFS_A_BATTER times a batter
## at most. Most come to nothing; now and then the runner is caught
## (PhysicalResolver.pickoff_try). True when the key was taken.
const PICKOFFS_A_BATTER := 2
var _pickoffs_batter := ""
var _pickoffs_made := 0


## How long before he lets a pickoff throw go the pitcher comes out of his set (s).
const PICKOFF_TURN := 0.45


## A pickoff throw is being shown (PlayOverlay draws its call however clear).
func pickoff_on() -> bool:
	return _running and _pickoff_play and _play != null


func pickoff_key(code: int) -> bool:
	var base: int = {KEY_D: 1, KEY_W: 2, KEY_A: 3}.get(code, 0)
	if base == 0 or not human_pitches() or game == null or game.over or _play_time >= 0.0:
		return false
	if state != State.PRE_PITCH:
		return false
	if game.runner_on(base) == null or pickoffs_left() <= 0:
		return false
	_pickoffs_made += 1
	var out := resolver.pickoff_try(game, base)
	var runner := game.runner_on(base).player_id
	var margin := randf_range(0.05, 0.14) if randf() < 0.2 else randf_range(0.3, 0.8)
	var play := RunningPlay.pickoff_at(base, runner, _stands.get(_pickoff_cover(base), PlaySim.base_xy(base)), resolver.motion, out, margin)
	_start_running_play(play, PhysicalResolver.picked_off(base) if out else null)
	return true


## Pickoff throws the person pitching has left to this batter.
func pickoffs_left() -> int:
	var batter := "%d%s%s" % [game.inning, game.top, game.batter_id()]
	if batter != _pickoffs_batter:
		_pickoffs_batter = batter
		_pickoffs_made = 0
	return PICKOFFS_A_BATTER - _pickoffs_made


## Who takes a pickoff throw at `base`.
static func _pickoff_cover(base: int) -> Position.Kind:
	return Position.Kind.B1 if base == 1 else (Position.Kind.SS if base == 2 else Position.Kind.B3)


## Throw-overs to first (the user, 2026-12-03: pickoffs were always outs, "look into it
## properly"). With nobody limiting them in the KBO (no disengagement limit with the pitch
## clock, 2025), a pitcher throws over before a pitch now and then, more to a faster man —
## about six a game in the major leagues before their limit, 1.5 % of them outs. The outs are
## the resolver's (its pickoff rate, unchanged); these are the others, shown and not counted:
## the runner back on his feet, or diving when it is tight. Only when the computer pitches.
const THROW_OVERS_A_BATTER := 2
## A throw-over before a pitch (the user, 2026-12-05: "상황에 따라서 견제를 적당히 해야 하는데
## 너무 많이 하고 있어" — it went by the runner's speed alone, a fast man drawing one before one
## pitch in four): to a man who might go, as the bench reads his start and speed against the
## pitcher's and catcher's time (PhysicalResolver.steal_margin, the steal the computer itself
## tries when it reads +0.05 s), from almost none at THREAT_NONE s to THROW_OVER_MOST at
## THREAT_FULL; hardly ever with the game out of reach (the runner is let go), less with three
## balls (a ball walks the batter), more late in a close game, and a second to the same batter
## less likely than the first.
const THROW_OVER_MOST := 0.14
const THROW_OVER_LEAST := 0.008
const THREAT_NONE := -0.3
const THREAT_FULL := 0.1


func throw_over_chance() -> float:
	var margin := resolver.steal_margin(game, 1)
	var threat := smoothstep(THREAT_NONE, THREAT_FULL, margin)
	var chance := lerpf(THROW_OVER_LEAST, THROW_OVER_MOST, threat)
	var lead := absi(game.lead_of(game.batting()))
	if lead >= 4:
		chance *= 0.2
	elif game.inning >= game.rules.innings - 2 and lead <= 2:
		chance *= 1.3
	if game.balls >= 3:
		chance *= 0.4
	if _throw_overs >= 1:
		chance *= 0.5
	return chance
## A tool's switch: a throw-over before every pitch it may come before.
static var throw_over_always := false
var _throw_over_pitch := ""
## Pitches a throw-over could have come before, and those it did (tools count them).
static var throw_over_chances := 0
static var throw_over_count := 0
static var throw_over_expected := 0.0
var _throw_overs := 0
var _throw_over_batter := ""


func _throw_over() -> bool:
	if not shows_running_plays() or game.over or human_pitches() or game.runner_on(1) == null or not game.base_empty(2):
		return false
	var batter := "%d%s%s" % [game.inning, game.top, game.batter_id()]
	if batter != _throw_over_batter:
		_throw_over_batter = batter
		_throw_overs = 0
	var pitch := "%s%d%d" % [batter, game.balls, game.strikes]
	if pitch == _throw_over_pitch or _throw_overs >= THROW_OVERS_A_BATTER:
		return false
	_throw_over_pitch = pitch
	throw_over_chances += 1
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(pitch)
	var chance := throw_over_chance()
	throw_over_expected += chance
	if dice.randf() >= chance and not throw_over_always:
		return false
	_throw_overs += 1
	throw_over_count += 1
	# Mostly back with time to spare; now and then close.
	var margin := dice.randf_range(0.05, 0.14) if dice.randf() < 0.2 else dice.randf_range(0.3, 0.8)
	_start_running_play(RunningPlay.pickoff(game.runner_on(1).player_id, _stands.get(Position.Kind.B1, PlaySim.base_xy(1)), resolver.motion, false, margin), null)
	return true


func _half_name() -> String:
	return "%d회%s" % [game.inning, "초" if game.top else "말"]


# --- Cast ---


func _build_fielders() -> void:
	var colors := Color(0.93, 0.93, 0.95)
	for kind: Position.Kind in [Position.Kind.B1, Position.Kind.B2, Position.Kind.B3, Position.Kind.SS, Position.Kind.LF, Position.Kind.CF, Position.Kind.RF]:
		var f := _add_puppet(Vector3.ZERO, 0.0, colors, Color(0.1, 0.15, 0.35), use_models)
		f.left_grip = Puppet.Grip.GLOVE
		f.apply(PuppetClips.fielder_ready())
		fielders[kind] = f
	for i: int in 3:
		var r := _add_puppet(Vector3.ZERO, 0.0, colors, Color(0.1, 0.15, 0.35), use_models)
		r.headgear = &"helmet"
		r.show_glove = false
		r.visible = false
		runner_puppets.append(r)


# --- The bullpens ---

## The player's own pitch is made as tired, and as cold, as his pitcher is (the computer's
## pitches are, in _ai_pitch_decision).
func _begin_windup() -> void:
	super._begin_windup()
	if human_pitches() and decision != null and resolver != null:
		resolver.tire(game, decision)
	# The player's runner set to steal goes with the pitcher's first move (steal_key).
	if steal_reserved() > 0 and is_nan(_steal_jump):
		_go_steal(_steal_reserved, RESERVED_JUMP)
	_steal_reserved = 0
	# A computer runner set to steal goes with this pitch, as the player's own does.
	if _ai_steal > 0 and game.runner_on(_ai_steal) != null and is_nan(_steal_jump):
		_steal_from = _ai_steal
		_steal_jump = 0.0
		_steal_go_at = 0.0
		resolver.human_steal = _steal_from
		_foresee_thrown_away()
	_ai_steal = 0


## A computer runner's steal, on the next pitch (0 for none).
var _ai_steal := 0


## A computer runner's steal of one base goes on the next real pitch, not as a play of its own
## before it (the user, 2026-12-03: a lob of a pitch was shown for it, then the throw out, though
## the pitch had been thrown already): he breaks with the delivery, a ball hit carries him on,
## one taken is thrown on from the catcher's mitt (_finish_steal); the event is settled there,
## not now. True when it is set (a double steal is reported as before).
## One drawn as thrown away goes on the pitch too, settled there like any other (with its own
## chance of the throw getting away): reported here, the runner was moved two bases before the
## pitch with nothing shown, its line said with none made ready, and the throw that gets away
## was drawn twice, here and again when the pitch was caught (the user, 2026-12-08, "해설 늦음").
func _arm_steal(e: GameEvent) -> bool:
	if e.kind != GameEvent.Kind.STEAL or e.moves.is_empty() or not shows_running_plays():
		return false
	var m := e.moves[0]
	# (A double steal: the man behind goes too. One thrown away moves only those ahead of him.)
	for other: RunnerMove in e.moves.slice(1):
		if e.fielders != "E2" or other.from < m.from:
			return false
	if m.from < 1 or m.from > 2 or game.runner_on(m.from) == null:
		return false
	_ai_steal = m.from
	return true


## A pitcher for each bullpen mound, throwing while his manager has him warming up: the away
## side's in left field, the home side's in right. Posed thirty times a second, and only
## when the camera can see him.
var _bullpen_puppets: Array[Puppet] = []
var _bullpen_who: PackedStringArray = PackedStringArray()
var _bullpen_clock := 0.0
var _bullpen_due := 0.0
const BULLPEN_RATE := 1.0 / 30.0
## A delivery, then a breath and the ball back from the catcher.
const BULLPEN_CYCLE := PuppetClips.PITCH_LENGTH + 2.2


func _build_bullpen() -> void:
	for i: int in 4:
		var p := _add_puppet(Vector3.ZERO, 0.0, Color(0.93, 0.93, 0.95), Color(0.1, 0.15, 0.35), use_models)
		p.visible = false
		_bullpen_puppets.append(p)
		_bullpen_who.append("")


## The mound for team t's lane-th man: [centre, facing], or [] when the park has none.
func _bullpen_spot(t: int, lane: int) -> Array:
	var side := 1.0 if t == GameState.HOME else -1.0
	for spot: Array in park.bullpen_spots:
		if float(spot[0]) == side and int(spot[1]) == lane:
			return [spot[2], spot[3]]
	return []


func _show_bullpen(delta: float) -> void:
	if _bullpen_puppets.is_empty() or game == null:
		return
	_bullpen_clock += delta
	_bullpen_due -= delta
	var pose_now := _bullpen_due <= 0.0
	if pose_now:
		_bullpen_due = BULLPEN_RATE
	for t: int in 2:
		for lane: int in 2:
			var i := t * 2 + lane
			var p := _bullpen_puppets[i]
			var id := game.warming[t][lane] if lane < game.warming[t].size() else ""
			var spot := _bullpen_spot(t, lane) if id != "" else []
			if id == "" or spot.is_empty() or game.over:
				p.visible = false
				_bullpen_who[i] = ""
				continue
			if _bullpen_who[i] != id:
				_bullpen_who[i] = id
				var who := game.teams[t].player(id)
				_dress(p, _style_for(t), who.number if who != null else 0, who.name if who != null else "", false)
				_set_body(p, who, Position.Kind.P)
				_logo(p, t)
				var centre: Vector2 = spot[0]
				var facing: float = spot[1]
				p.position = Field.to_world(Vector3(centre.x, centre.y, Field.MOUND_HEIGHT))
				p.rotation.y = -atan2(sin(facing), cos(facing))
				p.left_grip = Puppet.Grip.GLOVE
				# Standing ready from the first frame, seen or not (never the model's own pose).
				p.apply(PuppetClips.standing())
			p.visible = true
			# Only posed while the camera that is drawing can see him.
			var view := get_viewport().get_camera_3d()
			if not pose_now or view == null or not view.is_position_in_frustum(p.global_position + Vector3.UP):
				continue
			var phase := fmod(_bullpen_clock + lane * 1.7 + t * 0.9, BULLPEN_CYCLE)
			p.frame_time = BULLPEN_RATE
			p.apply(PuppetClips.pitch(phase) if phase < PuppetClips.PITCH_LENGTH else PuppetClips.standing())


## The bat the batter lets go of when he runs, left lying by the plate during the play.
func _build_dropped_bat() -> void:
	_dropped_bat = MeshInstance3D.new()
	_dropped_bat.mesh = BatWood.mesh()
	_dropped_bat.material_override = BatWood.material()
	_dropped_bat.visible = false
	add_child(_dropped_bat)


## Lays the bat down where the batter stood, pointing roughly back toward the dugout he
## came from, at a slant that changes from play to play.
func _drop_bat() -> void:
	var at := batter.position + Field.to_world(Vector3(0.35, 0.3, 0.0)) - Field.to_world(Vector3.ZERO)
	var yaw := PI * 0.5 + (float(_pitch_count % 7) - 3.0) * 0.25
	_dropped_bat.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI * 0.5), Vector3(at.x, 0.034, at.z))


func _build_officials() -> void:
	fielders[Position.Kind.P] = pitcher
	fielders[Position.Kind.C] = catcher
	# Each man in the field keeps the model of the man at his place in the other side.
	for figure: Puppet in fielders.values():
		if figure is SkinnedPuppet:
			(figure as SkinnedPuppet).keep_worn = true
			(figure as SkinnedPuppet).worn_limit = 1
	# Base umpires stand behind first and third, outside the line; the second-base umpire
	# behind the bag, or inside the infield with runners on. Each crew member has his number.
	var crew: Array[int] = [14, 36, 52]
	for spot: Vector3 in [Vector3(23.6, 19.4, 0.0), Vector3(-3.0, 44.0, 0.0), Vector3(-23.6, 19.4, 0.0)]:
		var u := _add_puppet(spot, 0.0, Color(0.08, 0.08, 0.09), Color(0.05, 0.05, 0.06), use_models)
		dress_umpire(u, crew[base_umpires.size()], false)
		u.apply(PuppetClips.umpire())
		u.rotation.y = _yaw_toward(Vector2(spot.x, spot.y), Vector2.ZERO)
		base_umpires.append(u)
	# Coaches in their boxes beside first and third.
	for spot: Vector3 in [Vector3(25.0, 13.0, 0.0), Vector3(-25.0, 13.0, 0.0)]:
		var c := _add_puppet(spot, 0.0, Color(0.9, 0.9, 0.9), Color(0.1, 0.1, 0.1), use_models)
		c.show_glove = false
		c.apply(PuppetClips.stance())
		c.rotation.y = _yaw_toward(Vector2(spot.x, spot.y), Vector2.ZERO)
		coaches.append(c)
	on_deck = _add_puppet(Vector3(-11.0, -1.5, 0.0), 0.0, Color(0.9, 0.9, 0.9), Color(0.1, 0.1, 0.1), use_models)
	on_deck.show_bat = true
	on_deck.headgear = &"helmet"
	on_deck.show_glove = false
	on_deck.apply(PuppetClips.stance())


## Home in white with navy, visitors in black with orange: the fielding side on the field,
## the batting side at bat, on the bases and in the coaching boxes.
## The man whose number and name the pitcher's figure wears.
var _dressed_pitcher := ""


func _dress_for_half() -> void:
	# Each club in its own uniform: the home side in white, the visitors in their road
	# uniform. Without the clubs (a test game) the plain pair.
	var away := _club(0)
	var home := _club(1)
	if away != null and home != null:
		_styles = [UniformStyle.for_team(away, false), UniformStyle.for_team(home, true)]
	else:
		_styles = [
			UniformStyle.make(Color(0.08, 0.08, 0.09), Color(0.9, 0.9, 0.91), Color(0.95, 0.45, 0.08), Color(0.95, 0.45, 0.08), "Comets"),
			UniformStyle.make(Color(0.94, 0.94, 0.96), Color(0.92, 0.92, 0.94), Color(0.1, 0.15, 0.35), Color(0.1, 0.15, 0.35), "Harbor"),
		]
		_styles[0].cap = Color(0.07, 0.07, 0.08)
		_styles[0].pants_pinstripes = true
	var field_team := game.fielding_team()
	# Each man in his body, then painted once: dressed first and given another model after, he
	# was painted twice (2026-11-29).
	for kind: Position.Kind in fielders:
		var p := field_team.player(field_team.fielder_at(kind))
		var figure := fielders[kind]
		_dress(figure, _style_for(game.fielding()), p.number if p != null else 0, p.name if p != null else "", false, false)
		if not _set_body(figure, p, kind) and figure is SkinnedPuppet:
			(figure as SkinnedPuppet).repaint()
		_logo(figure, game.fielding())
		var model := figure as SkinnedPuppet
		if model != null:
			# (The catcher in his mitt: given an infielder's glove here at every change of sides,
			# he caught in it all game, 2026-11-29.)
			model.glove_kind = &"outfield" if Position.OUTFIELD.has(kind) else (&"first_base" if kind == Position.Kind.B1 \
				else (&"mitt" if kind == Position.Kind.C else &"glove"))
	_dressed_pitcher = field_team.fielder_at(Position.Kind.P)
	var bat_team := game.batting_team()
	var b := bat_team.player(game.batter_id())
	_dress(batter, _style_for(game.batting()), b.number if b != null else 0, b.name if b != null else "", true)
	_logo(batter, game.batting())
	_people_key = ""
	for r: Puppet in runner_puppets:
		_dress(r, _style_for(game.batting()), 0, "", true)
	for c: Puppet in coaches:
		_dress(c, _style_for(game.batting()), 70, "", false)
	_dress(on_deck, _style_for(game.batting()), 0, "", true)


func _style_for(team: int) -> UniformStyle:
	return _styles[team].copy()


## The club playing as away (0) or home (1): from the roster pack, the league or the career.
## The club playing as a side (its colours and emblem for the HUD), looked up once.
func club(side: int) -> Team:
	if _club_cache.size() != 2:
		_club_cache = [_club(0), _club(1)]
	return _club_cache[side]


func _club(side: int) -> Team:
	var id := game.teams[side].team_id
	for t: Team in _clubs:
		if t.id == id:
			return t
	if LeagueSession.season != null and LeagueSession.season.teams.has(id):
		return LeagueSession.season.teams[id]
	if CareerSession.season != null and CareerSession.season.teams.has(id):
		return CareerSession.season.teams[id]
	return null


## Fielders' and runners' part in each pitch: as the pitcher delivers, the
## fielders take two steps in and drop into their crouch, and the runners shuffle out to a
## secondary lead. Poses change only while they move.
func _pose_cast() -> void:
	if _pitch_clock < 0.0 or game.over:
		return
	var release := release_time()
	var k := smoothstep(release - CREEP_LEAD, release, _pitch_clock)
	var lead := clampf((_pitch_clock - release) / SHUFFLE_TIME, 0.0, float(SHUFFLES))
	var shuffled := _shuffle_time(release)
	var stealing := not is_nan(_steal_jump)
	if absf(k - _cast_k) < 0.02 and absf(lead - _cast_lead) < 0.02 and absf(shuffled - _cast_shuffle) < 0.01 and not stealing:
		return
	_cast_k = k
	_cast_lead = lead
	_cast_shuffle = shuffled
	for kind: Position.Kind in _stands:
		var f := fielders[kind]
		var p := _stands[kind]
		var at := p + (Vector2(0.0, 0.5) - p).normalized() * (creep_distance(f) * k)
		f.position = Field.to_world(Vector3(at.x, at.y, 0.0))
		f.frame_time = _frame_time
		f.look_at_world(Field.to_world(Vector3(0.0, 0.0, 1.0)))
		fielder_stance(f, k)
	for i: int in 3:
		var r := runner_puppets[i]
		if not r.visible or i >= _leads.size():
			continue
		var toward := (PlaySim.base_xy(i + 2) - PlaySim.base_xy(i + 1)).normalized()
		if stealing and i + 1 == _steal_from:
			# The player's runner is off with the pitcher's first move, up to speed from his
			# lead as in a play (RunningPlay.run_distance), his first steps recorded.
			var off := maxf(_pitch_clock - _steal_go_at, 0.0)
			var top := RunningPlay.top_speed(_leads[i].distance_to(PlaySim.base_xy(i + 2)))
			var ran := minf(RunningPlay.run_distance(off, top), Field.BASE_DISTANCE * 0.7)
			var going := _leads[i] + toward * ran
			r.position = Field.to_world(Vector3(going.x, going.y, 0.0))
			r.frame_time = _frame_time
			var doing := &"steal_start"
			if not _steal_start(r, off, toward):
				doing = &"steal_run"
				_turn(r, _yaw_toward(Vector2.ZERO, toward))
				var speed_now := RunningPlay.run_speed(off, top) if ran < Field.BASE_DISTANCE * 0.7 else 0.0
				if not locomote(r, toward * speed_now, toward * speed_now * 0.2, toward * speed_now * 0.4):
					r.apply(PuppetClips.run_at(_stride(r, speed_now), 1.0))
			# Eased from his lead stance into the break, and from it into his strides (the
			# frame's ease step follows, for everyone).
			if _doing.get(r, &"") != doing:
				r.ease_from_shown(STEAL_START_EASE if doing == &"steal_run" else POSE_EASE)
				_doing[r] = doing
			continue
		if _recorded_shuffle(r, i, toward, shuffled):
			continue
		var at := _leads[i] + toward * (SHUFFLE * lead)
		r.position = Field.to_world(Vector3(at.x, at.y, 0.0))
		var side := signf(r.to_local(r.position + Field.to_world(Vector3(toward.x, toward.y, 0.0)) - Field.to_world(Vector3.ZERO)).x)
		var step := lead - floorf(lead) if lead < float(SHUFFLES) else 1.0
		r.frame_time = _frame_time
		if lead > 0.0:
			r.apply(PuppetClips.shuffle(step, SHUFFLE, side))
		else:
			_lead_stance(r)


## The runners' secondary lead, recorded from video (GestureMotion runner_shuffle: from his
## lead stance a step out with the near foot, the other drawn to it, a step out again and set,
## hands out), in place of the key-pose shuffle: begun so he is set as the pitch reaches the
## plate. Seconds into it (as played), −1 before it starts or without the recording.
func _shuffle_time(release: float) -> float:
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"runner_shuffle"):
		return -1.0
	var start := release + RunningPlay.PITCH_FLIGHT - lib.seconds(&"runner_shuffle", &"start", &"set")
	return _pitch_clock - start if _pitch_clock >= start else -1.0


## Poses runner i in his secondary lead `dt` s in (his lead stance before it), square to the
## base path with it going off to his right, carried as far along it as the plays have him at
## contact (MotionModel.secondary_lead: the recording's own 0.7 m a little stretched, so he
## does not jump on when the ball is hit). False without the recording.
func _recorded_shuffle(r: Puppet, i: int, toward: Vector2, dt: float) -> bool:
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"runner_shuffle"):
		return false
	r.rotation.y = _yaw_toward(Vector2.ZERO, toward.rotated(PI / 2.0))
	r.frame_time = _frame_time
	# Eased from his stance into the shuffle and back for the next pitch (two recordings: he
	# jumped from the one to the other). The frame's ease step follows, for everyone.
	var doing := &"lead" if dt < 0.0 else &"shuffle"
	var was: StringName = _doing.get(r, &"")
	_doing[r] = doing
	if dt < 0.0:
		r.position = Field.to_world(Vector3(_leads[i].x, _leads[i].y, 0.0))
		_lead_stance(r)
		if was != doing:
			r.ease_from_shown(POSE_EASE * 2.0)
		return true
	var clip := lib.clips[&"runner_shuffle"]
	var frame := lib.frame(&"runner_shuffle", dt)
	var from: float = clip.sample(clip.event(&"start")).get(&"Root", Vector3.ZERO).x
	var whole: float = clip.sample(clip.duration).get(&"Root", Vector3.ZERO).x - from
	var went := clampf((float(frame.get(&"Root", Vector3.ZERO).x) - from) / maxf(whole, 0.05), 0.0, 1.0)
	var at := _leads[i] + toward * (resolver.motion.secondary_lead * went)
	r.position = Field.to_world(Vector3(at.x, at.y, 0.0))
	r.apply_joints(frame, clip)
	if was != doing:
		r.ease_from_shown(POSE_EASE)
	return true


## A runner off his base, set: recorded from video (GestureMotion runner_lead: feet wide, knees
## bent, hands at the knees, a little sway), each man at his own point of it; the key pose
## without the pack. The runner on third stands (stand_wait, CMU), his weight on his feet.
func _lead_stance(p: Puppet) -> void:
	var lib := GestureMotion.shared()
	if p == runner_puppets[2] and lib != null and lib.has(&"stand_wait"):
		# The runner on third stands, no crouched lead made to dive back from (the user,
		# 2026-12-03: "서서 있어야지"). (Its first moment: further on he wanders a metre and
		# turns half round. Recorded facing the other way from the lead stance: he stood with
		# his back to the plate.)
		p.frame_time = _frame_time
		p.apply_joints(turned_round(lib.frame(&"stand_wait", 0.0)), lib.clips[&"stand_wait"])
		return
	if lib != null and lib.has(&"runner_lead"):
		p.frame_time = _frame_time
		p.apply_joints(lib.frame(&"runner_lead", _motion_clock + float(p.get_instance_id() % 97) * 0.07), lib.clips[&"runner_lead"])
	else:
		p.apply(PuppetClips.lead_off())


## A recorded frame turned half round about the upright.
static func turned_round(frame: Dictionary[StringName, Vector3]) -> Dictionary[StringName, Vector3]:
	var out: Dictionary[StringName, Vector3] = {}
	for joint: StringName in frame:
		var v := frame[joint]
		out[joint] = Vector3(-v.x, v.y, -v.z)
	return out


## A fielder's stance, k of the way through his creep in as the pitch comes (0 standing easy,
## 1 set for the ball): recorded from video (GestureMotion fielder_creep, its "set" the end)
## when the pack has it, the key poses otherwise. Waiting in a play he is set (k 1).
static func fielder_stance(f: Puppet, k: float) -> void:
	var lib := GestureMotion.shared()
	if lib != null and lib.has(&"fielder_creep"):
		var clip := lib.clips[&"fielder_creep"]
		f.apply_joints(clip.sample(clip.event(&"set") * clampf(k, 0.0, 1.0)), clip)
	elif k >= 1.0:
		f.apply(PuppetClips.fielder_ready())
	else:
		f.apply(PuppetClips.creep(k, CREEP))


## How far (m) a fielder creeps in: the ground the recording covers, so his feet stay where
## they step (moved CREEP over a recording that steps a tenth of it, they slid), else CREEP.
static func creep_distance(f: Puppet) -> float:
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"fielder_creep"):
		return CREEP
	var clip := lib.clips[&"fielder_creep"]
	var from: Vector3 = clip.sample(0.0).get(&"Root", Vector3.ZERO)
	var to: Vector3 = clip.sample(clip.event(&"set")).get(&"Root", Vector3.ZERO)
	return Vector2(to.x - from.x, to.z - from.z).length() * (f.upper_leg + f.lower_leg) / clip.leg_length


## Puts everyone where they stand before a pitch.
func _place_cast() -> void:
	var bats_left := settings.bats_left
	var at := resolver.alignment.positions(game, resolver.fence, bats_left, resolver.is_bunting(), resolver.tactics[game.fielding()])
	for kind: Position.Kind in fielders:
		if kind == Position.Kind.P or kind == Position.Kind.C:
			continue
		var f := fielders[kind]
		var p: Vector2 = at.get(kind, Vector2.ZERO)
		f.position = Field.to_world(Vector3(p.x, p.y, 0.0))
		f.rotation.y = _yaw_toward(p, Vector2(0.0, 0.5))
		f.look_at_world(Field.to_world(Vector3(0.0, 0.0, 1.0)))
		fielder_stance(f, 0.0)
		f.visible = true
		_stands[kind] = p
	_cast_k = 0.0
	_cast_lead = 0.0
	_cast_shuffle = -1.0
	_leads.clear()
	if _dropped_bat != null:
		_dropped_bat.visible = false
	pitcher.position = Field.to_world(Vector3(0.0, Field.RUBBER_Y - (0.06 if pitch_motion != null else 0.0), Field.MOUND_HEIGHT))
	pitcher.rotation.y = PI
	pitcher.scale.x = -1.0 if settings.throws_left else 1.0
	catcher.position = Field.to_world(Vector3(0.0, -1.15, 0.0))
	catcher.rotation.y = 0.0
	catcher.apply(PuppetClips.catcher())
	# The plate umpire looks over the catcher's shoulder from the slot between catcher and
	# batter: behind the catcher's left shoulder for a right-handed batter.
	umpire.position = Field.to_world(Vector3(0.3 if bats_left else -0.3, -2.3, 0.0))
	# (Facing the field again: a home run's finish walks him off and turns him to watch it.)
	umpire.rotation.y = 0.0
	# The batter stands in the box on his side; a left-hander is the mirror image.
	var side := -1.0 if bats_left else 1.0
	batter.scale.x = side
	batter.position = Field.to_world(Vector3(_box.x * side, _box.y, 0.0))
	batter.rotation.y = -PI / 2.0 if not bats_left else PI / 2.0
	for i: int in 3:
		var r := runner_puppets[i]
		var on := game.runner_on(i + 1)
		r.visible = on != null
		if on == null:
			continue
		var base := PlaySim.base_xy(i + 1)
		var toward := (PlaySim.base_xy(i + 2) - base).normalized()
		var lead := base + toward * resolver.motion.leads[i]
		while _leads.size() <= i:
			_leads.append(Vector2.ZERO)
		_leads[i] = lead
		r.position = Field.to_world(Vector3(lead.x, lead.y, 0.0))
		# Square to the base path, facing in, as in his secondary lead (faced to the plate,
		# the man on third swung a right angle round as the pitcher began).
		r.rotation.y = _yaw_toward(Vector2.ZERO, toward.rotated(PI / 2.0))
		_lead_stance(r)
	var next_up := game.batting_team()
	on_deck.position = Field.to_world(Vector3(11.0 if game.batting() == GameState.HOME else -11.0, -1.5, 0.0))
	on_deck.visible = next_up.lineup.size() > 0


## The catcher's part in each pitch. He puts down the sign and shows his target, lets his mitt
## down as the pitcher delivers, and as the ball comes in reaches it up to where it really
## arrives; once it is in he draws it a little toward the zone (framing). A pitch in the dirt he
## drops to his knees to block.
func _show_target() -> void:
	if _play_time >= 0.0 or game.over:
		return
	# He stays where he is and takes the ball where it comes (not giving the target away by
	# moving to it).
	catcher.position = Field.to_world(Vector3(0.0, -1.15, 0.0))
	catcher.frame_time = _frame_time
	var signing := state == State.PRE_PITCH and not human_pitches() and state_time < SIGN_TIME
	var pose := catcher_stance(signing)
	if state == State.RESULT and state_time > CATCHER_SETTLED:
		return
	# His target shown in the middle of the zone (not where the pitch is meant: it followed the
	# person's aim as he moved it, and held there through the delivery it was where a pitch
	# thrown well arrives, as if he knew — the user, 2026-12-05: "포수 손이 따라가는 거 고쳤다며
	# 여전히 투수가 던질 때 이미 그 위치에 손이 가 있는데"). As the pitcher starts his delivery
	# he lets the mitt down to rest by his knee, as catchers do, and takes the ball with one quick
	# reach up to it at the end.
	var shown := MITT_SHOWN
	var relaxed := 0.0
	if state == State.WINDUP:
		relaxed = smoothstep(MITT_DROP_FROM, MITT_DROP_FROM + MITT_DROP_TIME, _pitch_clock)
	elif state == State.LIVE or state == State.RESULT:
		relaxed = 1.0
	var target_at := shown.lerp(MITT_REST, relaxed)
	var presenting := 1.0
	if state == State.PRE_PITCH and not human_pitches():
		presenting = smoothstep(SIGN_TIME, SIGN_TIME + TARGET_SET_TIME, state_time)
	var ball := _catcher_ball()
	if not ball.is_finite():
		catch_at(catcher, pose, catcher.to_local(Field.to_world(target_at)), presenting)
		return
	if _in_the_dirt() or ball.z < BLOCK_BELOW:
		pose = PuppetClips.catcher_block()
	var coming := (duel.ball.pos.y - PitchDuel.CATCH_Y) / maxf(-duel.ball.vel.y, 1.0) if state == State.LIVE else 0.0
	# One short quick move, late (a mitt drifting to the ball from far off gave the pitch away and
	# looked limp): longer the further it has to go.
	var off_target := Vector2(target_at.x - ball.x, target_at.z - ball.z).length()
	var reach := 1.0 - smoothstep(CATCHER_SET_BEFORE, CATCHER_SET_BEFORE + CATCHER_REACH_TIME + CATCHER_REACH_PER_M * off_target, coming)
	reach = reach * reach * (3.0 - 2.0 * reach)
	var local := catcher.to_local(Field.to_world(target_at.lerp(ball, reach)))
	reach = maxf(reach, presenting)
	if state == State.RESULT and not _in_the_dirt():
		# The ball's weight in the mitt: it gives a few centimetres toward him and the
		# shoulders with it, then is held (and framed, _catcher_ball).
		var give := sin(clampf(state_time / CATCH_GIVE_TIME, 0.0, 1.0) * PI) * CATCH_GIVE
		# (The figure's forward is -Z: toward him is +Z.)
		local += Vector3(0.0, -0.25, 1.0).normalized() * give
		pose.hips += Vector3(0.0, 0.0, 0.35) * give
	catch_at(catcher, pose, local, reach)


## A pitch that bounced, or reached him along the ground: he blocks it, and it is shown where
## it is (drawn up into his mitt from the dirt it jumped 16 cm).
func _in_the_dirt() -> bool:
	return duel.bounced or (duel.phase != PitchDuel.Phase.FLIGHT and duel.ball.pos.z < IN_THE_DIRT)


## The highest (m, the ball's centre) a pitch that reaches the catcher is along the ground.
const IN_THE_DIRT := 0.12


## The catcher's crouch: recorded from video (GestureMotion catcher_set, held back and forth)
## when the pack has it, the key pose otherwise. Putting down the sign, his throwing hand goes
## down between his thighs where PuppetClips.catcher_sign has it, from his own hips.
func catcher_stance(sign: bool) -> PuppetPose:
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"catcher_set"):
		return PuppetClips.catcher_sign() if sign else PuppetClips.catcher()
	var pose := PuppetPose.from_joints(lib.frame(&"catcher_set", _umpire_clock))
	# Set back so his mitt is held CATCHER_MITT_AHEAD in front of him, near where he takes the
	# pitch (as recorded it was 0.64 m out: drawn back 0.4 m to the ball, the arm could not fold
	# that far and he was stood up out of his crouch to make it up).
	var back := Vector3(0.0, 0.0, maxf(-pose.l_hand.z - CATCHER_MITT_AHEAD, 0.0))
	pose.hips += back
	pose.l_hand += back
	pose.r_hand += back
	pose.l_foot += back
	pose.r_foot += back
	if sign:
		var key := PuppetClips.catcher_sign()
		pose.r_hand = pose.hips + (key.r_hand - key.hips)
	return pose


## Where the catcher means to take the pitch, in field coordinates: where it will cross his
## catching plane while it is on its way, where it is (drawn toward the zone) once he has it,
## or nowhere (INF) when it was hit or hit the batter.
func _catcher_ball() -> Vector3:
	var hit := duel.contact != null and duel.contact.made_contact
	if hit or duel.result == PitchDuel.Result.HIT_BY_PITCH:
		return Vector3.INF
	if state == State.LIVE and duel.phase == PitchDuel.Phase.FLIGHT:
		var at := duel.catch_point()
		at.z = maxf(at.z, 0.05)
		return at
	if state == State.RESULT:
		var held := duel.ball.pos
		if _in_the_dirt():
			return held
		# In his mitt where it crossed his plane (stopped a step past it, the ball was up to 13 cm
		# nearer his body than his arm folds, and the mitt jumped 12-27 cm off it).
		held = duel.caught_at()
		# Framing: a short pull toward the middle of the zone just after the catch.
		var middle := Vector3(0.0, held.y, (duel.zone.bottom + duel.zone.top) * 0.5)
		var pull := (middle - held).limit_length(FRAME_PULL) * smoothstep(0.05, 0.3, state_time)
		return held + pull
	return Vector3.INF


## The fielder going after the ball in the current play (DH when none).
func chasing_fielder() -> Position.Kind:
	if _play == null or _play.direction < 1 or _play.direction > 9:
		return Position.Kind.DH
	return (_play.direction - 1) as Position.Kind


## The runners (and the batter) in the current play.
func runner_ids_in_play() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _runners_at_start:
		if id != "":
			ids.append(id)
	if _batter_at_start != "":
		ids.append(_batter_at_start)
	return ids


## His place in the batting order (1..9) for the team at bat.
func order_of(id: String) -> int:
	return game.batting_team().slot_of(id) + 1


func ball_position(t: float) -> Vector3:
	return _ball_at(_play.timeline, t) if _play != null else Vector3.ZERO


## Where the batted ball first comes down, when it goes up in the air.
func _note_landing() -> void:
	landing_known = false
	if duel.path == null or duel.path.events.is_empty() or duel.contact == null:
		return
	if duel.contact.launch_deg() < 10.0:
		return
	var first := duel.path.events[0]
	if first.kind != BallEvent.Kind.BOUNCE:
		return
	landing_known = true
	landing_point = first.pos
	landing_time = first.time


static func _yaw_toward(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return -atan2(d.x, d.y)


# --- Showing the play ---


func refresh(delta: float) -> void:
	if hud_warm_frames > 0:
		hud_warm_frames -= 1
	var t := FrameProbe.now()
	MotionLibrary.warm_step()
	FrameProbe.add(&"motion_warm", t)
	if _dissolve != null and _dissolve.visible:
		_dissolve.modulate.a = maxf(_dissolve.modulate.a - delta / DISSOLVE, 0.0)
		if _dissolve.modulate.a <= 0.0:
			_dissolve.visible = false
			_dissolve.texture = null
	t = FrameProbe.now()
	if broadcast.current != null and not broadcast.holding():
		broadcast.step(delta)
	broadcast_cards.queue_redraw()
	var rushing := broadcast.showing(Broadcast.Kind.WALK_OFF) or broadcast.showing(Broadcast.Kind.BENCH_CLEAR) or broadcast.showing(Broadcast.Kind.INJURY) or broadcast.showing(Broadcast.Kind.CHAMPION) or broadcast.showing(Broadcast.Kind.FAREWELL) \
		or (broadcast.showing(Broadcast.Kind.PITCHER_CHANGE) and field_scenes != null and field_scenes.kind == &"change")
	# (Between plays the figures move in real time: the last play's pace, slowed for a close
	# call, had stayed on, and a scene's recorded steps were read at that pace.)
	if _play_time < 0.0:
		_frame_time = delta
	if rushing or _rush_shown:
		_show_rush(broadcast.time if rushing else -1.0)
	FrameProbe.add(&"broadcast", t)
	if broadcast.showing(Broadcast.Kind.REPLAY) and _replay_play != null:
		_show_replay()
		_crowd_react(delta)
		_redraw_overlays()
		return
	if _replay_shown and state == State.RESULT and _play_shown and (broadcast.current == null or broadcast.camera().is_empty()):
		# The replay's last picture held for the moment before the next man is up (_new_duel
		# puts everyone back): put back here, under the replay's camera, the pitcher swung round
		# to the plate in a frame (play_audit pitcher away, 2026-12-06).
		_crowd_react(delta)
		_redraw_overlays()
		return
	if _replay_shown:
		_replay_over()
		# The box empty till the next man comes up (the one whose play it was had stood in it
		# under the next batter's card for the rest of the result).
		batter.visible = false
		_box_empty = true
	t = FrameProbe.now()
	_show_target()
	FrameProbe.add(&"target", t)
	t = FrameProbe.now()
	_crowd_react(delta)
	FrameProbe.add(&"crowd", t)
	# The scoreboard redraws when what it shows changes (about once a pitch).
	_board_clock -= delta
	if board_screen != null and _board_clock <= 0.0:
		_board_clock = 0.25
		var now := board_screen.signature()
		if now != _board_shown:
			_board_shown = now
			board_screen.queue_redraw()
			park.scoreboard.render_target_update_mode = SubViewport.UPDATE_ONCE
	t = FrameProbe.now()
	_show_bullpen(delta)
	FrameProbe.add(&"bullpen", t)
	if _play_time >= 0.0 and _play != null:
		_frame_time = delta * _pace
		_motion_clock += _frame_time
		_umpire_clock += _frame_time
		_show_aim_props()
		t = FrameProbe.now()
		_show_play(_play_time)
		FrameProbe.add(&"play", t)
		t = FrameProbe.now()
		_move_camera_play(delta)
		FrameProbe.add(&"camera", t)
		hud.queue_redraw()
		t = FrameProbe.now()
		_redraw_overlays()
		FrameProbe.add(&"overlays", t)
		return
	t = FrameProbe.now()
	super.refresh(delta)
	FrameProbe.add(&"duel_refresh", t)
	t = FrameProbe.now()
	_pose_cast()
	FrameProbe.add(&"pose_cast", t)
	t = FrameProbe.now()
	# What everyone looks like now, for easing into the next play.
	for p: Puppet in _cast():
		p.ease_step(delta)
	FrameProbe.add(&"ease", t)
	t = FrameProbe.now()
	_umpire_clock += delta
	for u: Puppet in base_umpires:
		signal_call(u, &"")
	if _time_called >= 0.0:
		_time_called += delta
		signal_call(umpire, &"time" if _time_called < TIME_SIGNAL else &"", _time_called)
		if _time_called >= TIME_SIGNAL:
			_time_called = -1.0
	_late_scene_poses()
	FrameProbe.add(&"umpires", t)
	t = FrameProbe.now()
	_redraw_overlays()
	FrameProbe.add(&"overlays", t)


func _redraw_overlays() -> void:
	_pay_profile()
	# After the game only the scoreboard and the summary remain.
	hud.visible = not game.over
	pitch_track.visible = not game.over
	scorebug.queue_redraw()
	bottom_bar.queue_redraw()
	if broadcast_hud != null:
		broadcast_hud.visible = not game.over
		broadcast_hud.queue_redraw()
	pitch_track.queue_redraw()
	play_overlay.queue_redraw()
	post_game.queue_redraw()
	_update_pip()


## Notes where the pitch was called, for the pitch track (StrikeZone.judged_point).
func _track_pitch() -> void:
	if duel.pitch == null:
		return
	var t := TrackedPitch.new()
	var at := duel.zone.judged_point(duel.pitch)
	t.x = at.x
	t.z = at.y
	t.family = duel.decision.type.family
	pa_pitches.append(t)
	var id := game.pitcher_id()
	if not pitcher_cells.has(id):
		var fresh := PackedInt32Array()
		fresh.resize(10)
		pitcher_cells[id] = fresh
	var cell := AiPitcher.cell_of(duel.zone, Vector3(t.x, Field.PLATE_FRONT_Y, t.z))
	var cells := pitcher_cells[id]
	cells[cell if cell >= 0 else 9] += 1
	pitcher_cells[id] = cells


# --- Picture in picture ---


const PIP_SIZE := Vector2(384.0, 216.0)
var _pip_frame := 0


func _build_pip(layer: Node) -> void:
	pip_viewport = SubViewport.new()
	pip_viewport.size = Vector2i(400, 225)
	pip_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(pip_viewport)
	pip_camera = Camera3D.new()
	pip_camera.fov = 24.0
	pip_camera.far = 400.0
	pip_viewport.add_child(pip_camera)
	pip_camera.current = true
	pip_rect = TextureRect.new()
	pip_rect.texture = pip_viewport.get_texture()
	pip_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pip_rect.stretch_mode = TextureRect.STRETCH_SCALE
	pip_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(pip_rect)


## While a pitch is being set up and thrown with a runner on: the lead runner taking his lead.
## With the bases empty there is none (it showed the pitcher from the side, the man the main
## camera already has, and its coming up is now the sign that a runner may go: the design
## review, 2026-12-01; not drawing it then also saves the GPU a second view).
func _update_pip() -> void:
	var runner := not (game.base_empty(1) and game.base_empty(2) and game.base_empty(3))
	var showing := runner and _play_time < 0.0 and not game.over and (state == State.PRE_PITCH or state == State.WINDUP or state == State.LIVE) and not pregame_showing() and not cutaway_showing()
	pip_rect.visible = showing
	# Drawn every other frame: half the cost, and a small view does not need more.
	_pip_frame += 1
	pip_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if showing and _pip_frame % 2 == 0 else SubViewport.UPDATE_DISABLED
	if not showing:
		return
	var k := UiTheme.scale_for(get_viewport().get_visible_rect().size.y)
	var screen := get_viewport().get_visible_rect().size
	pip_rect.size = PIP_SIZE * k
	pip_rect.position = Vector2(screen.x - (PIP_SIZE.x + 16.0) * k, 16.0 * k)
	var from := Vector3(-15.0, 13.0, 2.2)
	var look := Vector3(0.0, Field.RUBBER_Y, 1.3)
	for base: int in [3, 2, 1]:
		if game.base_empty(base):
			continue
		var bag := PlaySim.base_xy(base)
		var lead := bag + (PlaySim.base_xy(base + 1) - bag).normalized() * resolver.motion.leads[base - 1]
		look = Vector3(lead.x, lead.y, 1.0)
		# From foul ground behind the runner's base, a little up.
		var out := Vector2(bag.x, bag.y).normalized() * 12.0 + Vector2(signf(bag.x) * 4.0, -3.0)
		from = Vector3(bag.x + out.x, bag.y + out.y, 3.0)
		break
	pip_camera.look_at_from_position(Field.to_world(from), Field.to_world(look))


func _show_play(t: float) -> void:
	var tl := _play.timeline
	var swinging := _contact_shown()
	_dropped_bat.visible = not swinging and not _running and _batter_at_start != "" and not _play.foul and t > BAT_DROPPED_AT
	for kind: Position.Kind in fielders:
		var key := "F:%s" % Position.code(kind)
		if _manual != null and kind == _manual.kind:
			_show_own(fielders[kind], t)
		elif kind == Position.Kind.C and _hr_finish_catcher(t):
			pass
		elif tl.tracks.has(key):
			_move_puppet(fielders[kind], tl, key, t)
	_keep_fielders_apart(tl, t)
	ball_actor.show_at(shown_ball(t))
	for i: int in 3:
		var id := _runners_at_start[i]
		if id != "" and tl.tracks.has("R:%s" % id):
			runner_puppets[i].visible = true
			if not _hr_finish_greeter(runner_puppets[i], "R:%s" % id, t):
				_move_puppet(runner_puppets[i], tl, "R:%s" % id, t)
	_hr_finish_on_deck(t)
	var batter_key := "R:%s" % _batter_at_start
	if swinging:
		_box_left = -1.0
		_show_swing(t)
	elif _hr_finish_batter(t):
		pass
	elif tl.tracks.has(batter_key):
		# (A left-hander stays his mirror image as he runs: drawn as a right-hander from his
		# first stride, his follow-through and helmet turned round in a frame.)
		_move_puppet(batter, tl, batter_key, t)
		# He runs from where he stood in the box, not from the middle of the plate (he jumped
		# a metre and more to it at contact), from the moment he is first shown running (after
		# a slow-motion swing the play has gone on without him).
		# (Not before he sets off: a batter who stands and watches his home run was slid out of
		# the box while he stood.)
		var setting_off := tl.position(batter_key, t + 0.1).distance_to(tl.position(batter_key, t)) / 0.1 > RUN_POSE_SPEED
		if _box_left < 0.0 and setting_off:
			_box_left = t
		var box := Vector3(_box.x * (-1.0 if settings.bats_left else 1.0), _box.y, 0.0)
		var start := tl.position(batter_key, _box_left if _box_left >= 0.0 else t)
		var off := (box - Vector3(start.x, start.y, 0.0)) * (1.0 - smoothstep(_box_left, _box_left + BOX_LEAVING, t) if _box_left >= 0.0 else 1.0)
		batter.position += Field.to_world(off) - Field.to_world(Vector3.ZERO)
	elif _running:
		_batter_takes(t)
	_umpire_signals(t)


## The batter in the box through a steal's or a pickoff's play: in his recorded stance, loading
## as the pitch comes and letting it go by, watching the ball (he stood frozen in whatever pose
## he was left in, the user 2026-12-03).
func _batter_takes(t: float) -> void:
	batter.frame_time = _frame_time
	if swing_motion == null:
		batter.apply(PuppetClips.stance())
		return
	var pitched := _running_pitch and _play.calls[0].base != 1
	var release := RunningPlay.STEAL_LEAD_IN
	if pitched and not _take_loaded and t >= release - swing_motion.load_lead():
		swing_motion.begin_load()
		_take_loaded = true
	if _take_loaded and not _take_relaxed and t >= release + RunningPlay.PITCH_FLIGHT + 0.15:
		swing_motion.relax()
		_take_relaxed = true
	swing_motion.advance(_frame_time)
	batter.look_at_world(Field.to_world(shown_ball(t)))
	batter.apply_joints(swing_motion.frame(), swing_motion.clip)


## Where the batter is in letting a steal's pitch go by (_batter_takes).
var _take_loaded := false
var _take_relaxed := false


## Seconds over which the batter's path out of the box joins his run to first, and the play
## time he was first shown leaving it (−1 until then).
const BOX_LEAVING := 0.9
var _box_left := -1.0


## The batter in the box, finishing his swing (the contact highlight).
func _show_swing(t: float) -> void:
	batter.frame_time = _frame_time
	batter.look_at_world(Field.to_world(_ball_at(_play.timeline, t)))
	if swing_motion != null:
		batter.apply_joints(swing_motion.frame(), swing_motion.clip, _reach * swing_motion.reach_weight())
	elif _swing_clock >= 0.0:
		batter.apply(PuppetClips.swing(_swing_clock - _swing_lead, _swing_lead, _swing_height))
	_ease_change(batter, &"swing")


## The figures whose poses ease from one thing to the next: the fielders, runners and batter.
func _cast() -> Array[Puppet]:
	var all: Array[Puppet] = []
	for kind: Position.Kind in fielders:
		all.append(fielders[kind])
	all.append_array(runner_puppets)
	all.append(batter)
	return all


## Where the ball is shown: in the player's own fielder's glove once he has it, until the
## play goes on from there.
func shown_ball(t: float) -> Vector3:
	if _play == null:
		return Vector3.ZERO
	if _manual != null and _manual.got:
		var p: Puppet = fielders[_manual.kind]
		return Field.to_field(p.global_transform * p.glove_pocket())
	var flying := _ball_at(_play.timeline, t)
	if _moves == null:
		return flying
	if _running:
		var thrown := _throw_down_ball(t)
		if thrown.is_finite():
			return thrown
		# A steal's pitch: in the pitcher's hand until he lets it go, then out of it.
		if _running_pitch and _play.calls[0].base != 1 and t < RunningPlay.STEAL_LEAD_IN + RunningPlay.PITCH_FLIGHT:
			var held := Field.to_field(pitcher.global_transform * pitcher.ball_spot(_throwing_hand))
			if t < RunningPlay.STEAL_LEAD_IN:
				return held
			return _from_the_hand(RunningPlay.STEAL_LEAD_IN, RunningPlay.STEAL_LEAD_IN + RunningPlay.PITCH_FLIGHT, held, t)
		# A pickoff throw: in the pitcher's hand until he lets it go, then out of it.
		if _pickoff_play and not _play.timeline.throws.is_empty():
			var first: PackedVector4Array = _play.timeline.throws[0]
			if t < first[1].x:
				var in_hand := Field.to_field(pitcher.global_transform * pitcher.ball_spot(_throwing_hand))
				return in_hand if t < first[0].x else _from_the_hand(first[0].x, first[1].x, in_hand, t)
		# Otherwise as in any play: in the glove of whoever took it (the man covering the bag
		# holds it through the tag; it hung over the bag, the user 2026-12-03).
	# Who has the ball: the last fielder to take it, until he lets it go. It is in his glove,
	# and in his throwing hand from the start of the throw. (It used to float on a straight
	# line from where he caught it to where he would let it go, a metre and more from him.)
	var holder := ""
	var since := -INF
	var taken: PlayMoves.Moment = null
	for key: String in _moves.by_key:
		if not key.begins_with("F:"):
			continue
		for m: PlayMoves.Moment in _moves.by_key[key]:
			if (m.kind == PlayMoves.Kind.CATCH or m.kind == PlayMoves.Kind.TAG or m.kind == PlayMoves.Kind.DROP) and m.time <= t and m.time > since:
				since = m.time
				holder = key
				taken = m
	# (Out of his glove: loose until someone picks it up.)
	if holder == "" or taken.kind == PlayMoves.Kind.DROP:
		return flying
	# Since when it has been his: a tag by the man who already has it is not a new catch (the
	# ball went from his glove, down at the bag for the tag, up to where the play's own ball was
	# and back in a frame: play_audit 2026-12-06, a third baseman's catch and tag).
	var held_from := since
	if taken.kind == PlayMoves.Kind.TAG:
		var own := -INF
		var others := -INF
		for key: String in _moves.by_key:
			for m: PlayMoves.Moment in _moves.by_key[key]:
				if m.time >= since or not (m.kind == PlayMoves.Kind.CATCH or m.kind == PlayMoves.Kind.TAG or m.kind == PlayMoves.Kind.DROP):
					continue
				if key == holder and m.kind != PlayMoves.Kind.DROP:
					own = maxf(own, m.time)
				else:
					others = maxf(others, m.time)
		if own > others:
			held_from = own
	# The next throw after he took it (from the play's own throws: who is shown throwing it
	# is a guess, PlayMoves._nearest).
	var release := INF
	var arrive := INF
	var from := Vector3.ZERO
	for th: PackedVector4Array in _play.timeline.throws:
		if th[0].x >= since - 0.001 and th[0].x < release:
			release = th[0].x
			arrive = th[1].x
			from = Vector3(th[0].y, th[0].z, th[0].w)
	var p: Puppet = fielders[Position.from_code(holder.substr(2))]
	var at := Field.to_field(p.global_position)
	var throws_it := release < INF and Vector2(at.x - from.x, at.y - from.y).length() < 2.5
	# (Fielded and thrown in one recorded motion: when his hands come together.)
	var to_hand := release - _hand_lead(holder, release)
	if _field_throws.has(taken) and _field_throws[taken]["throws"]:
		to_hand = clampf(float(_field_throws[taken]["hand_from"]), since + CATCH_JOINS, release)
	if t < to_hand or (t < release and not throws_it):
		var glove := Field.to_field(p.global_transform * p.glove_pocket())
		# Into the glove over a moment, from where it was flying (a glove not quite at the
		# ball took it from a metre off in one frame).
		return flying.lerp(glove, smoothstep(held_from, held_from + CATCH_JOINS, t)) if t < held_from + CATCH_JOINS else glove
	if t < release:
		var in_hand := Field.to_field(p.global_transform * p.ball_spot(&"RightHand"))
		if t < to_hand + HAND_JOINS:
			var in_glove := Field.to_field(p.global_transform * p.glove_pocket())
			return in_glove.lerp(in_hand, smoothstep(to_hand, to_hand + HAND_JOINS, t))
		return in_hand
	if not throws_it:
		return flying
	# Just let go: out of the hand onto the throw's line.
	var hand := Field.to_field(p.global_transform * p.ball_spot(&"RightHand"))
	return _from_the_hand(release, arrive, hand, t)


## Through a recorded throw-down (_throw_down) the ball is in the catcher's mitt and then his
## throwing hand, at the recording's own moment for the change; not a finite point outside it.
func _throw_down_ball(t: float) -> Vector3:
	var fit := _throw_down()
	if fit.is_empty():
		return Vector3(NAN, NAN, NAN)
	var m: PlayMoves.Moment = fit["m"]
	var arrive := _throw_arrives(m.time)
	if t < float(fit["caught"]) or t > arrive:
		return Vector3(NAN, NAN, NAN)
	if t < float(fit["hand"]):
		return Field.to_field(catcher.global_transform * catcher.glove_pocket())
	var hand := Field.to_field(catcher.global_transform * catcher.ball_spot(&"RightHand"))
	return hand if t < m.time else _from_the_hand(m.time, arrive, hand, t)


## When the play's throw let go at `release` gets there (play seconds; the release itself if
## there is none).
func _throw_arrives(release: float) -> float:
	for th: PackedVector4Array in _play.timeline.throws:
		if absf(th[0].x - release) < 0.001:
			return th[1].x
	return release


## The ball just let go: out of the hand where it was at the release (the play's throw starts
## from a set point, a metre and two from the recorded hand: the ball jumped there), joining
## the throw's own line by the time it gets there.
var _release_from: Dictionary = {}


func _from_the_hand(release: float, arrive: float, hand: Vector3, t: float) -> Vector3:
	var line := _ball_at(_play.timeline, t)
	if not _release_from.has(release):
		_release_from[release] = hand - _ball_at(_play.timeline, release)
	var off: Vector3 = _release_from[release]
	return line + off * (1.0 - smoothstep(release, maxf(arrive, release + 0.05), t))


## How long before his release (s) the ball goes from a thrower's glove to his hand: in the
## part of his recorded throw that is shown (_throw_clip), when its hands were last together, or
## nearest each other if they never were in it; THROW_HAND_FROM without a recording. (At
## THROW_HAND_FROM the crow hop's hands are a metre apart: the ball jumped from one to the other,
## first in a crow hop shown whole, then in a long throw shown from LONG_THROW_LEAD — 2026-12-08.)
func _hand_lead(key: String, release: float) -> float:
	var throw: PlayMoves.Moment = null
	for m: PlayMoves.Moment in _moves.by_key.get(key, []):
		if m.kind == PlayMoves.Kind.THROW and absf(m.time - release) < 0.05:
			throw = m
	if throw == null or not key.begins_with("F:"):
		return THROW_HAND_FROM
	var here := _play.timeline.position(key, release)
	var shown := _throw_clip(Vector2(here.x, here.y), throw)
	if shown.is_empty():
		return THROW_HAND_FROM
	var clip: JointClip = shown[0]
	var at: float = shown[1]
	var from: float = shown[2]
	var cache := "%d|%.3f" % [clip.get_instance_id(), from]
	if not _hand_leads.has(cache):
		var t := at
		var nearest := at
		var least := INF
		while t >= from:
			var f := clip.sample(t)
			var apart := (f[&"LeftHand"] as Vector3).distance_to(f[&"RightHand"])
			if apart < HANDS_TOGETHER:
				nearest = t
				break
			if apart < least and t <= at - HAND_JOINS:
				least = apart
				nearest = t
			t -= 1.0 / 60.0
		_hand_leads[cache] = maxf(at - nearest, HAND_JOINS)
	return float(_hand_leads[cache])


var _hand_leads := {}
const HANDS_TOGETHER := 0.2
## The ball goes from the glove to the throwing hand over this long (s): the hand comes for it.
const HAND_JOINS := 0.08


## Seconds before a release the ball is in the throwing hand, and after it until it is on the
## throw's own line.
const THROW_HAND_FROM := 0.3
const THROW_JOINS := 0.1
const CATCH_JOINS := 0.06


## The player's own fielder: where the player has taken him, running, set, diving, or with
## the ball.
func _show_own(p: Puppet, t: float) -> void:
	_ease_change(p, _pose_own(p, t))


func _pose_own(p: Puppet, t: float) -> StringName:
	var mf := _manual
	p.position = Field.to_world(Vector3(mf.pos.x, mf.pos.y, 0.0))
	p.frame_time = _frame_time
	var ball := duel.path.position_at(t)
	var speed := mf.velocity.length()
	# His dive, recorded, through to his getting up (with the ball, if he got it).
	if mf.diving(t) and _manual_dive(p, mf, t, ball):
		return &"dive"
	if mf.got:
		catch(p, mf.got_at, minf(t - mf.got_time, 0.08))
		return &"got"
	if mf.diving(t):
		# Laid out the way he went, side on to it; up for one over his head.
		var across := Vector2(-mf.dive_toward.y, mf.dive_toward.x)
		if across.dot(-mf.pos) < 0.0:
			across = -across
		_turn(p, _yaw_toward(Vector2.ZERO, across), QUICK_TURN)
		var local := p.to_local(Field.to_world(ball))
		var reach := smoothstep(0.0, ManualFielding.DIVE_FROM + 0.08, t - mf.dive_time)
		var side := p.to_local(Field.to_world(Vector3(mf.pos.x + mf.dive_toward.x, mf.pos.y + mf.dive_toward.y, 0.0))).x
		catch_at(p, PuppetClips.overhead_catch() if ball.z > 1.6 else PuppetClips.dive(signf(side)), local, reach if local.length() < 2.6 else 0.0)
		return &"dive"
	if speed > RUN_POSE_SPEED:
		var to_ball := Vector2(ball.x, ball.y) - mf.pos
		if ball.z > 3.0 and speed < BACKPEDAL_BELOW and mf.velocity.dot(to_ball) < -0.5 * speed * to_ball.length():
			_turn(p, _yaw_toward(mf.pos, Vector2(ball.x, ball.y)))
			if not locomote(p, mf.velocity, mf.velocity * 0.2, mf.velocity * 0.4):
				p.apply(PuppetClips.backpedal(-_stride(p, speed)))
			return &"backpedal"
		_turn(p, _yaw_toward(Vector2.ZERO, mf.velocity))
		if not locomote(p, mf.velocity, mf.velocity * 0.2, mf.velocity * 0.4):
			p.apply(PuppetClips.run_at(_stride(p, speed), speed / SPRINT))
		return &"run"
	_turn(p, _yaw_toward(mf.pos, Vector2(ball.x, ball.y)), QUICK_TURN)
	fielder_stance(p, 1.0)
	return &"ready"


## The umpires' calls during a play: the base umpire nearest a close play signals safe or out,
## the plate umpire signals a foul ball, a base umpire circles his hand for a home run.
func _umpire_signals(t: float) -> void:
	var calls: Dictionary[Puppet, Array] = {}
	for c: PlayCall in _play.calls:
		if t < c.time or t > c.time + 1.6:
			continue
		# (A pickoff is called however clear; a steal or a loose ball he is in easily, not.)
		var base := PlaySim.base_xy(c.base)
		var nearest := -1
		var best := INF
		for i: int in base_umpires.size():
			var u := Field.to_field(base_umpires[i].position)
			var d := Vector2(u.x - base.x, u.y - base.y).length()
			if d < best:
				best = d
				nearest = i
		if nearest >= 0:
			# At the plate the plate umpire makes the call.
			var who := umpire if c.base == 4 else base_umpires[nearest]
			calls[who] = [&"out" if c.out else &"safe", t - c.time]
	if _play.result == PaResult.Kind.HOME_RUN and t > 1.0:
		calls[base_umpires[0]] = [&"home_run", t - 1.0]
		# The ball gone, the others stand easy for the trot (the plate umpire stayed down in
		# his crouch behind a crouching catcher as the batter came home).
		if t > _ball_out_time():
			for u: Puppet in [umpire] + base_umpires.slice(1):
				calls[u] = [&"stand", 0.0]
	if _play.foul:
		calls[umpire] = [&"foul", t]
	# A pitch that got away: the plate umpire stands up out of his crouch as the catcher goes
	# after it (he stayed down behind no one all through it: the user, 2026-12-08).
	if _loose_play and t > 0.35 and not calls.has(umpire):
		calls[umpire] = [&"stand", 0.0]
	if _play.infield_fly and t < INFIELD_FLY_SIGNAL:
		# Declared while the ball is up, by all of them.
		for u: Puppet in base_umpires:
			calls[u] = [&"infield_fly", t]
		calls[umpire] = [&"infield_fly", t]
	var everyone: Array[Puppet] = [umpire]
	everyone.append_array(base_umpires)
	for u: Puppet in everyone:
		if u == umpire and _hr_finish_umpire(t):
			continue
		var call: Array = calls.get(u, [&"", 0.0])
		signal_call(u, call[0], call[1])


## No two fielders inside each other: closer than FIELDER_APART m, both give way along the line
## between them, the one going for the ball not at all in the last second before he takes it
## (a second baseman ran after a pop-up straight through the first baseman stood by his bag:
## game_film, 2026-12-05). Worked out afresh each frame from where their tracks put them, so it
## comes and goes as smoothly as they near and pass each other.
const FIELDER_APART := 0.75


func _keep_fielders_apart(tl: PlayTimeline, t: float) -> void:
	var kinds := fielders.keys()
	for i: int in kinds.size():
		for j: int in range(i + 1, kinds.size()):
			var a: Puppet = fielders[kinds[i]]
			var b: Puppet = fielders[kinds[j]]
			if not a.visible or not b.visible:
				continue
			var pa := Field.to_field(a.position)
			var pb := Field.to_field(b.position)
			var gap := Vector2(pb.x - pa.x, pb.y - pa.y)
			var d := gap.length()
			if d >= FIELDER_APART:
				continue
			var away := gap / d if d > 0.01 else Vector2(1.0, 0.0)
			var push := FIELDER_APART - d
			var share_a := 0.5
			var taking := t > tl.fielded_time - 1.0 and t < tl.fielded_time + 0.5
			if taking and "F:%s" % Position.code(kinds[i]) == tl.fielded_key:
				share_a = 0.0
			elif taking and "F:%s" % Position.code(kinds[j]) == tl.fielded_key:
				share_a = 1.0
			a.position += Field.to_world(Vector3(-away.x, -away.y, 0.0) * push * share_a) - Field.to_world(Vector3.ZERO)
			b.position += Field.to_world(Vector3(away.x, away.y, 0.0) * push * (1.0 - share_a)) - Field.to_world(Vector3.ZERO)


## Moves a puppet along its track: throwing, catching or sliding at its moments (
## S12), otherwise running at its pace facing the way it goes, or ready facing the ball.
func _move_puppet(p: Puppet, tl: PlayTimeline, key: String, t: float) -> void:
	var before := p.position
	if key.begins_with("F:"):
		_fielder_look(p, tl, t)
	elif key.begins_with("R:"):
		_runner_look(p, tl, key, t)
	var doing := _pose_on_track(p, tl, key, t)
	# Where he is eased too, when what he is doing changes: some of them place him off his path
	# (a slide short of the bag by its reach, a stretch over toward the ball), and he jumped
	# back onto it in a frame as he got up (the user, 2026-12-03: "the teleporting"). (Not the
	# batter, whose start out of the box is eased on its own.)
	var was: StringName = _doing.get(p, &"")
	# (Gone by the time he takes the ball, and not begun as he takes it: his glove is put on the
	# ball where his track has him, and carried off that place with him it was half a metre from
	# the ball as it came in — the user, 2026-12-08, the last of "포구 간격".)
	var catch_in := _catch_in(key, t)
	if was != &"" and was != &"between" and was != doing and key != "R:%s" % _batter_at_start and catch_in > 0.0:
		var gap := before - p.position
		gap.y = 0.0
		if gap.length() > POS_EASE_FROM and gap.length() < POS_EASE_MOST:
			_pos_carry[p] = gap
	var carry: Vector3 = _pos_carry.get(p, Vector3.ZERO)
	if carry != Vector3.ZERO:
		p.position += carry
		var speed := POS_EASE_SPEED
		if catch_in < INF:
			speed = maxf(speed, carry.length() / maxf(catch_in, _frame_time))
		_pos_carry[p] = carry.move_toward(Vector3.ZERO, speed * _frame_time)
	_ease_change(p, doing, catch_in)


## Seconds till this man's next catch, 0 just after one (for CATCH_HELD s), INF with none to
## come in the next CATCH_CARRY_WINDOW s.
func _catch_in(key: String, t: float) -> float:
	if _moves == null:
		return INF
	var soonest := INF
	for m: PlayMoves.Moment in _moves.by_key.get(key, []):
		if m.kind == PlayMoves.Kind.CATCH and m.time > t - CATCH_HELD and m.time - t < CATCH_CARRY_WINDOW:
			soonest = minf(soonest, maxf(m.time - t, 0.0))
	return soonest


const CATCH_CARRY_WINDOW := 0.4
const CATCH_HELD := 0.15
## An easing into a catch ends this long (s) before the ball is in.
const CATCH_EASE_SPARE := 0.02


## A fielder's eyes are on the ball wherever it is (the user, 2026-12-04: "수비수들 시선이
## 다 공이 날아오는 쪽으로 봐야지"); the man with it in his hand looks where his throw's own
## motion has him look.
const HOLDING_WITHIN := 1.5


func _fielder_look(p: Puppet, tl: PlayTimeline, t: float) -> void:
	var ball := _ball_at(tl, t)
	var here := Field.to_field(p.global_position)
	if Vector2(ball.x - here.x, ball.y - here.y).length() < HOLDING_WITHIN:
		p.has_look_target = false
		return
	p.look_at_world(Field.to_world(ball))


## A runner looks where he is running, a few strides on at his own height, and at the ball when
## he is stood still (the batter kept the look he had for the pitch, a point fixed to his own
## body, and ran to first with his head bowed: the user, 2026-12-04, "주자가 달릴 때도 뭔가
## 이상하다").
func _runner_look(p: Puppet, tl: PlayTimeline, key: String, t: float) -> void:
	var now := tl.position(key, t)
	var on := tl.position(key, t + 0.5)
	var way := Vector2(on.x - now.x, on.y - now.y)
	if way.length() > 0.5:
		var ahead := Vector2(now.x, now.y) + way.normalized() * 12.0
		p.look_at_world(Field.to_world(Vector3(ahead.x, ahead.y, 1.4)))
	else:
		p.look_at_world(Field.to_world(_ball_at(tl, t)))


## A jump in where someone is at a change of what he does, eased out at POS_EASE_SPEED m/s:
## from POS_EASE_FROM m (less is a step) to POS_EASE_MOST m (more is a cut).
var _pos_carry: Dictionary[Puppet, Vector3] = {}
const POS_EASE_FROM := 0.12
const POS_EASE_MOST := 2.0
const POS_EASE_SPEED := 1.6


## What each figure was doing in the last frame (the kind of pose it was given), and how long
## a change from one to another is eased over (s). A change of what someone is doing used to
## be a jump between two poses in one frame: into a dive, up from a slide, out of a catch.
var _doing: Dictionary[Puppet, StringName] = {}
const POSE_EASE := 0.16
const OFF_THE_DELIVERY_EASE := 0.4
const SET_AGAIN_EASE := 0.6
const CATCH_TO_THROW_EASE := 0.0


## Eases p from the pose it was in when what it is doing changes, and moves its easing on.
## Within one thing a pose can still jump (a catch on the run whose glove has to go a long way
## down at once): a jump of the hips that size in one frame is eased too.
func _ease_change(p: Puppet, doing: StringName, catch_in: float = INF) -> void:
	var was: StringName = _doing.get(p, &"")
	var hips := p.shown_hips_height()
	if was != &"" and was != doing:
		var ease := STEAL_START_EASE if was == &"steal_start" else POSE_EASE
		# (Up off the ground from a dive takes a man a moment.)
		if was == &"dive":
			ease = DIVE_GET_UP
		# (The catcher from his crouch taking the pitch into his recorded throw-down, itself out
		# of a crouch, the mitt on the ball in both: not eased. Eased, the blend started now and
		# then from his pose of a frame or two before the catch, the mitt still reaching out for
		# the pitch, and swung a metre wide of the ball in it.)
		if was == &"steal_catch" and doing == &"throw_down":
			ease = CATCH_TO_THROW_EASE
		# (The pitcher from his pickoff throw back into his set: a man finding his feet again.)
		if doing == &"set_again":
			ease = SET_AGAIN_EASE
		# (The pitcher out of his follow-through after a ball hit back at him: in POSE_EASE he
		# went from one leg, his arm across him, to a fielder's crouch between two frames — the
		# user, 2026-12-06: "투수 정면으로 날아오는 공 잡아서 1루 던질때도" it looked wrong.)
		if p == pitcher and was == &"between":
			ease = OFF_THE_DELIVERY_EASE
		# (Into a catch, over by the time the ball is in: eased past it, the glove was still on
		# its way from the running arms as the ball came in, 0.3-0.6 m off — 2026-12-08.)
		if catch_in < INF and String(doing).begins_with("catch_"):
			ease = minf(ease, maxf(catch_in - CATCH_EASE_SPARE, 0.0))
		p.ease_from_shown(ease)
	elif was != &"" and _frame_time > 0.0 and absf(hips - float(_hips_shown.get(p, hips))) > HIP_JUMP:
		var ease := POSE_EASE * 0.6
		if catch_in < INF and String(doing).begins_with("catch_"):
			ease = minf(ease, maxf(catch_in - CATCH_EASE_SPARE, 0.0))
		p.ease_from_shown(ease)
	_doing[p] = doing
	_hips_shown[p] = p.shown_hips_height()
	p.ease_step(_frame_time)


## The height of each figure's hips in the last frame, and the most they may move in one
## frame before it is eased (m).
var _hips_shown: Dictionary[Puppet, float] = {}
const HIP_JUMP := 0.14


## Poses p as the play's timeline has him at t and says what kind of pose it is.
func _pose_on_track(p: Puppet, tl: PlayTimeline, key: String, t: float) -> StringName:
	if p == pitcher:
		_pitcher_in_play = true
	var now := tl.position(key, t)
	var ahead := tl.position(key, t + 0.1)
	# On the ground where he is: up on the mound there (on the field's level, a pitcher fielding
	# on the mound sank into it to the knees).
	p.position = Field.to_world(Vector3(now.x, now.y, Field.ground_height(now.x, now.y)))
	var step := Vector2(ahead.x - now.x, ahead.y - now.y)
	var speed := step.length() / 0.1
	p.frame_time = _frame_time
	var here := Vector2(now.x, now.y)
	var m: PlayMoves.Moment = _moves.now(key, t) if _moves != null else null
	# A pickoff: the pitcher in his set until he turns and throws (stood like an infielder,
	# crouched, while the shortstop broke for second), and back into it once he has thrown.
	# (Between the set and his throw he took an infielder's crouch facing the ball in his own
	# hand, which turned his back to the bag, and after it he crouched on the mound like an
	# infielder till the next pitch put him back in his set at once: the user, 2026-12-04,
	# "견제 이후 투수가 돌아가고 이상해".)
	if _pickoff_play and key == "F:P" and pitch_motion != null and not tl.throws.is_empty():
		var let_go: float = tl.throws[0][0].x
		var throwing := m != null and m.kind == PlayMoves.Kind.THROW
		if t < let_go - PICKOFF_TURN or (not throwing and t < let_go):
			p.rotation.y = PI
			pose_delivery(p, 0.0)
			return &"set"
		if not throwing:
			_turn(p, PI, QUICK_TURN)
			pose_delivery(p, 0.0)
			return &"set_again"
	# On a steal the pitcher delivers and the catcher waits in his crouch for the pitch.
	# (Through his follow-through and back into his set as after any pitch: 0.4 s after the
	# release he went into an infielder's crouch, the user 2026-12-04: "도루 성공 이후 투수
	# 모션이 이상해". A pickoff's pitcher is not delivering.)
	# (And kept there, facing the plate, his eyes on the throw, to the end: once his delivery was
	# over he took an infielder's ready stance and turned round to face second, his back to the
	# plate through the rest of the play and after it, then faced the plate in a frame for the
	# next pitch — a left-hander seen from behind is a right-hander's picture, the user
	# 2026-12-04: "견제 뒤, 내가 타석에 있고 우리 팀이 도루할 때 투수 좌우가 바뀐다".)
	var delivering := _running_pitch and _play.calls[0].base != 1
	var after_steal := _steal_clock_at >= 0.0 and not _pickoff_play
	if key == "F:P" and pitch_motion != null and (delivering or after_steal):
		var clock := t - RunningPlay.STEAL_LEAD_IN + release_time() if delivering else _steal_clock_at + t
		p.rotation.y = PI
		p.frame_time = _frame_time
		p.apply_joints(pitch_motion.frame(minf(clock, pitch_motion.length())), pitch_motion.clip)
		return &"steal_pitch"
	if _running_pitch and key == "F:P" and t < RunningPlay.STEAL_LEAD_IN + 0.4 and _play.calls[0].base != 1:
		p.rotation.y = PI
		p.apply(PuppetClips.pitch(t - RunningPlay.STEAL_LEAD_IN + PuppetClips.PITCH_RELEASE))
		return &"steal_pitch"
	# (Up to the moment his throw-down takes over, to the same instant: between the pitch's
	# arrival and the catch the play has, a frame fell to a fielder's catch.)
	if _running_pitch and key == "F:C" and t < _pitch_caught():
		p.rotation.y = 0.0
		catch_at(p, catcher_stance(false), p.to_local(Field.to_world(_ball_at(tl, t))), smoothstep(-0.3, -0.05, t - RunningPlay.STEAL_LEAD_IN - RunningPlay.PITCH_FLIGHT))
		return &"steal_catch"
	if key == "F:C":
		var thrown := _throw_down_at(p, tl, t)
		if thrown != &"":
			return thrown
	if _running and key.begins_with("R:"):
		var left := _left_at(tl, key)
		if left >= 0.0:
			var track := tl.tracks[key]
			var last := track[track.size() - 1]
			var path := Vector2(last.y - track[0].y, last.z - track[0].z)
			# (Off for the next base: not one diving back on a pickoff.)
			if path.length() > 10.0 and _steal_start(p, t - left, path):
				return &"steal_start"
	var dove := _recorded_dive(p, tl, key, t, here)
	if dove != &"":
		return dove
	if _recorded_fielding(p, tl, key, t):
		return &"recorded_fielding"
	if key.begins_with("F:") and _tag_at_bag(p, tl, key, t):
		return &"tag"
	if m != null:
		match m.kind:
			PlayMoves.Kind.THROW:
				if _recorded_throw(p, here, t, m):
					return &"throw"
				_turn(p, _yaw_toward(here, Vector2(m.at.x, m.at.y)), QUICK_TURN)
				p.apply(PuppetClips.throw_styled(t - m.time, m.style))
				return &"throw"
			PlayMoves.Kind.TAG:
				# Down to the bag with the ball in the glove, where the runner's foot comes.
				if here.distance_to(Vector2(m.at.x, m.at.y)) > 0.3:
					_turn(p, _yaw_toward(here, Vector2(m.at.x, m.at.y)), QUICK_TURN)
				var dt := t - m.time
				# (The recorded tag is _tag_at_bag; the key poses without the pack.)
				catch_at(p, PuppetClips.ground_catch(), p.to_local(Field.to_world(m.at)), smoothstep(-0.25, -0.05, dt) * (1.0 - smoothstep(0.2, 0.4, dt)))
				return &"tag"
			PlayMoves.Kind.SLIDE:
				if here.distance_to(Vector2(m.at.x, m.at.y)) > 0.3:
					_turn(p, _yaw_toward(here, Vector2(m.at.x, m.at.y)), QUICK_TURN)
				var lib := GestureMotion.shared()
				var feet := not m.head_first and lib != null and lib.has(&"slide_feet_first")
				# Feet first, recorded (GestureMotion slide_feet_first, from video: the bent-leg
				# slide, the lead foot to the bag): timed so his foot reaches the bag as the play
				# has him there (the user, 2026-12-02: slides from real footage).
				var from := m.time - (0.3 if m.head_first else 0.15)
				if feet:
					from = _at_bag(tl, key, m) - _slide_to_bag(lib)
				if t >= from:
					_show_slide(p, tl, key, t, m, from)
					return &"slide"
				# Put out a stride short of the bag and eased up (never on it to slide into):
				# not running on where he stands (his legs ran on the spot after a force at second).
				if t > m.time and speed < RUN_POSE_SPEED:
					var ball_now := _ball_at(tl, t)
					_turn(p, _yaw_toward(here, Vector2(ball_now.x, ball_now.y)), QUICK_TURN)
					p.apply(PuppetClips.standing())
					return &"stopped"
				# Running in to it: recorded strides.
				if not _run_matched(p, tl, key, t, here, step):
					p.apply(PuppetClips.run_at(_stride(p, speed), 1.0))
				return &"run"
			PlayMoves.Kind.DROP:
				# It came out of his glove: the glove still where he had it, easing off as he
				# looks down after the ball.
				var loose := _ball_at(tl, t)
				_turn(p, _yaw_toward(here, Vector2(loose.x, loose.y)), QUICK_TURN)
				var where := p.to_local(Field.to_world(m.at))
				var reach := PuppetClips.ground_catch() if m.at.z < 0.6 else (PuppetClips.overhead_catch() if m.at.z > 1.6 else PuppetClips.chest_catch())
				catch_at(p, reach, where, 1.0 - smoothstep(0.1, 0.45, t - m.time))
				return &"drop"
			PlayMoves.Kind.MISS:
				# A dive at a ball that goes by: laid out toward it, the glove short of it.
				var by := Vector2(m.at.x, m.at.y)
				var across := Vector2(-(by - here).y, (by - here).x)
				if across.dot(-here) < 0.0:
					across = -across
				if across.length() > 0.05:
					_turn(p, _yaw_toward(Vector2.ZERO, across), QUICK_TURN)
				var local := p.to_local(Field.to_world(m.at))
				# (A dive is _recorded_dive's; this is a reach that comes up short or off the glove.)
				var down := PuppetClips.overhead_catch() if m.at.z > 1.6 else (PuppetClips.chest_catch() if m.at.z > 0.6 else PuppetClips.ground_catch(clampf(local.x / 0.6, -1.0, 1.0)))
				if tl.dives_at(key, m.time) and m.at.z <= 1.6:
					down = PuppetClips.dive(signf(local.x))
				catch_at(p, down, local, smoothstep(-0.3, -0.05, t - m.time) * 0.7)
				return &"miss"
			PlayMoves.Kind.CATCH:
				# Square to where the ball comes from; it may be off to one side of him.
				var coming := m.at - _ball_at(tl, m.time - 0.1)
				var from := Vector2(-coming.x, -coming.y)
				if from.length() < 0.05:
					from = Vector2(m.at.x - now.x, m.at.y - now.y)
				if from.length() > 0.05:
					_turn(p, _yaw_toward(Vector2.ZERO, from), QUICK_TURN)
				# The first baseman takes a throw on the bag with a stretch toward it.
				if key == "F:1B" and Vector2(m.at.x, m.at.y).distance_to(PlaySim.base_xy(1)) < PlaySim.STRETCH_REACH + 0.4 and m.at.z > 0.6:
					var reach := smoothstep(-0.3, -0.05, t - m.time) * (1.0 - smoothstep(0.1, 0.25, t - m.time))
					if _recorded_stretch(p, t - m.time, _yaw_toward(Vector2.ZERO, from), _ball_at(tl, t), m.at, reach):
						return &"stretch"
					catch_at(p, PuppetClips.first_base_stretch(), p.to_local(Field.to_world(_ball_at(tl, t))), reach)
					return &"stretch"
				# On the run his legs keep running under the catch. His glove goes to where the ball
				# is taken and stays there through the catch (reaching up the ball's path, a
				# fielder was lifted off his feet after a fly ball still metres over his head; the
				# ball is then in the glove, shown_ball).
				# (Recorded legs: the running frame his path calls for, its hips and feet.)
				var legs: PuppetPose = null
				var run_frame: Dictionary[StringName, Vector3] = {}
				# (Running into it, he stays so through the catch: set down on his feet in the frame
				# he took it, eased from there, his glove was left where it had been as the ball
				# came in — 2026-12-08. Only about the catch itself: held from any time before it, a
				# man who had run there and stopped to wait for a ball off the wall ran on the spot.)
				var was_running := str(_doing.get(p, &"")).ends_with("_on_the_run") and absf(t - m.time) < CATCH_HELD
				if speed > RUN_POSE_SPEED or was_running:
					var soon := tl.position(key, t + 0.2)
					var later := tl.position(key, t + 0.4)
					run_frame = locomotion_frame(p, step / 0.1, Vector2(soon.x, soon.y) - here, Vector2(later.x, later.y) - here)
					legs = PuppetPose.from_joints(run_frame) if not run_frame.is_empty() else PuppetClips.run_at(_stride(p, speed), speed / SPRINT)
				if _recorded_chest_catch(p, m, t, run_frame):
					return &"catch_chest_on_the_run" if not run_frame.is_empty() else &"catch_chest"
				var aim := m.at
				var dives := tl.dives_at(key, m.time)
				catch(p, aim, t - m.time, legs, dives)
				# (Which catch it is: he may go from one to another as the ball comes.)
				# (Running into it or set for it: his legs differ, so that is a change too.)
				# (A ball wide of a man who does not lay out for it is reached for on his feet, as
				# catch poses it: called a dive, it was a change, and eased, when it came within
				# DIVE_WIDTH of him, a moment before he took it.)
				var kind := PuppetClips.catch_kind(p.to_local(Field.to_world(aim)), aim.z)
				if kind == &"dive" and not dives:
					kind = &"ground" if aim.z < 0.5 else &"chest"
				return StringName("catch_%s%s" % [kind, "_on_the_run" if legs != null else ""])
	if _held_after_slide(p, tl, key, t):
		return &"slide"
	if speed > RUN_POSE_SPEED:
		# Drifting back under a fly ball a fielder faces it and backpedals; otherwise he turns
		# and runs.
		var ball := _ball_at(tl, t)
		var to_ball := Vector2(ball.x - now.x, ball.y - now.y)
		if key.begins_with("F:") and ball.z > 3.0 and speed < BACKPEDAL_BELOW and step.dot(to_ball) < -0.5 * step.length() * to_ball.length():
			_turn(p, _yaw_toward(here, Vector2(ball.x, ball.y)))
			if not _run_matched(p, tl, key, t, here, step):
				p.apply(PuppetClips.backpedal(-_stride(p, speed)))
			return &"backpedal"
		# A runner faces where his path takes him a moment on, so he leans into a bag's turn
		# before he gets there (facing where he was going this instant, he turned square on
		# the bag).
		var facing := step
		if key.begins_with("R:"):
			var on := tl.position(key, t + 0.3)
			if Vector2(on.x - now.x, on.y - now.y).length() > 0.5:
				facing = Vector2(on.x - now.x, on.y - now.y)
		_turn(p, _yaw_toward(Vector2.ZERO, facing))
		if _run_matched(p, tl, key, t, here, step):
			return &"matched"
		p.apply(PuppetClips.run_at(_stride(p, speed), speed / SPRINT))
		return &"run"
	var ball := _ball_at(tl, t)
	_turn(p, _yaw_toward(here, Vector2(ball.x, ball.y)), QUICK_TURN)
	if key.begins_with("R:"):
		_lead_stance(p)
	elif _play.result == PaResult.Kind.HOME_RUN and t > _ball_out_time():
		# Gone: they straighten up and watch him round (the catcher sat on in his crouch).
		fielder_stance(p, 0.0)
		return &"stand"
	else:
		fielder_stance(p, 1.0)
	return &"ready"


## Poses p from a recorded frame with his glove brought `weight` of the way to `target` (a
## point in the field): the recording's glove was where its own ball was, a metre and more
## from where the play's ball is taken or the tag is made (the ball jumped into it). Both hands
## go together, as a two-handed catch does.
func _apply_to_glove(p: Puppet, frame: Dictionary[StringName, Vector3], clip: JointClip, target: Vector3, weight: float) -> void:
	p.apply_joints(frame, clip)
	if weight <= 0.0:
		return
	# (A few passes: the hands are placed by the wrist, and the arm's bend and the glove's
	# pocket off the wrist leave part of the way after one.)
	var offset := Vector3.ZERO
	var goal := p.to_local(Field.to_world(target))
	# (No further than an arm goes naturally from where the recording had it: to a point in
	# front of him as far as GLOVE_MOST, the arm bending in or reaching out;
	# to a point behind it only GLOVE_BEHIND: drawn a metre there the arm twisted round. A
	# catcher's recorded mitt reached a metre out in front of a pitch taken at his chest, and
	# was held short of it at 0.85 m.)
	# (In front of his hips: a man leaning in to take it has his shoulders out past a ball
	# coming in under them, and it counted as behind him.)
	var hips: Vector3 = p.joints.get(&"Hips", Vector3.ZERO)
	var most := GLOVE_MOST if goal.z < hips.z + 0.1 else GLOVE_BEHIND
	for i: int in GLOVE_PASSES:
		offset += (goal - p.target_glove_pocket()) * clampf(weight, 0.0, 1.0)
		offset = offset.limit_length(most)
		p.apply_joints(frame, clip, offset)


const GLOVE_PASSES := 4
const GLOVE_MOST := 1.3
const GLOVE_BEHIND := 0.35


## A dive for the ball, recorded (the user, 2026-12-03: "다이빙 캐치는 사람이 아닌거 같고" — one
## stiff laid-out pose blended in and out within half a second, up again at once): the take-off
## and the lay-out from video (GestureMotion dive_catch: a crossover step and a full-length
## dive), into the landing on his chest with his arms out (slide_head_first, recorded), the
## glove drawn to the ball as it is taken; down a moment, sliding on as the play carries him,
## then up (eased, DIVE_GET_UP). Along the line from where he set off to the ball. "" when he
## is not diving now.
## (From its lean and push off, not its first frames: those are a crouch stood still, and a
## man running at the ball dropped into it and slid along in it before he dived, the user
## 2026-12-04: "다이빙 캐치 모션이 아직도 기괴해".) Onto his chest after the recording has him
## land (blended in before the catch, he was half lying down as he took the ball).
const DIVE_LEAD := 0.28
const DIVE_LAND_FROM := 0.06
const DIVE_LAND := 0.3
const DIVE_DOWN := 0.7
const DIVE_GET_UP := 0.55


func _recorded_dive(p: Puppet, tl: PlayTimeline, key: String, t: float, here: Vector2) -> StringName:
	if not key.begins_with("F:") or _moves == null:
		return &""
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"dive_catch") or not lib.has(&"slide_head_first"):
		return &""
	# (Up for his throw: the throw's own pose takes over.)
	var now := _moves.now(key, t)
	if now != null and now.kind == PlayMoves.Kind.THROW:
		return &""
	var dive: PlayMoves.Moment = null
	for m: PlayMoves.Moment in _moves.by_key.get(key, []):
		if m.kind != PlayMoves.Kind.CATCH and m.kind != PlayMoves.Kind.MISS:
			continue
		if t < m.time - DIVE_LEAD or t > m.time + DIVE_DOWN:
			continue
		# (Only where the play has him lay out for it: a ball he could not get to on his feet.)
		if tl.dives_at(key, m.time) and m.at.z < 1.6:
			dive = m
	if dive == null:
		return &""
	var dt := t - dive.time
	var set_off := tl.position(key, dive.time - DIVE_LEAD)
	var toward := Vector2(dive.at.x - set_off.x, dive.at.y - set_off.y)
	if toward.length() < 0.1:
		toward = Vector2(dive.at.x, dive.at.y) - here
	_turn(p, _yaw_toward(Vector2.ZERO, toward), QUICK_TURN)
	var air: JointClip = lib.clips[&"dive_catch"]
	var lie: JointClip = lib.clips[&"slide_head_first"]
	var flying := air.sample(clampf(air.event(&"catch") + dt, 0.0, air.duration))
	var down := lie.sample(clampf(maxf(dt, 0.0) * 0.6, 0.0, lie.duration))
	var frame := JointClip.blend(flying, down, smoothstep(DIVE_LAND_FROM, DIVE_LAND, dt))
	frame[&"Root"] = Vector3.ZERO
	p.frame_time = _frame_time
	if dive.kind == PlayMoves.Kind.CATCH:
		# The glove on the ball as it is taken, and holding it on the way down.
		_apply_to_glove(p, frame, air, dive.at, smoothstep(-0.25, -0.03, dt) * (1.0 - smoothstep(0.1, 0.3, dt)))
	else:
		p.apply_joints(frame, air)
	return &"dive"


## The player's own fielder's dive (his key), recorded as the other fielders' are
## (_recorded_dive): off his feet as the key has him, laid out the way he went, the glove to
## the ball while he can reach it, down on his chest, then up. False without the recordings.
func _manual_dive(p: Puppet, mf: ManualFielding, t: float, ball: Vector3) -> bool:
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"dive_catch") or not lib.has(&"slide_head_first"):
		return false
	_turn(p, _yaw_toward(Vector2.ZERO, mf.dive_toward), QUICK_TURN)
	var air: JointClip = lib.clips[&"dive_catch"]
	var lie: JointClip = lib.clips[&"slide_head_first"]
	var since := t - mf.dive_time
	var flying := air.sample(clampf(air.event(&"launch") - ManualFielding.DIVE_FROM + since, 0.0, air.duration))
	var down := lie.sample(clampf(maxf(since - ManualFielding.DIVE_UNTIL, 0.0) * 0.6, 0.0, lie.duration))
	var frame := JointClip.blend(flying, down, smoothstep(ManualFielding.DIVE_UNTIL - 0.15, ManualFielding.DIVE_UNTIL + 0.15, since))
	frame[&"Root"] = Vector3.ZERO
	p.frame_time = _frame_time
	var reach := 0.0
	if not mf.got and p.to_local(Field.to_world(ball)).length() < 2.6:
		reach = smoothstep(ManualFielding.DIVE_FROM, ManualFielding.DIVE_FROM + 0.1, since) * (1.0 - smoothstep(ManualFielding.DIVE_UNTIL, ManualFielding.DIVE_UNTIL + 0.1, since))
	_apply_to_glove(p, frame, air, ball, reach)
	return true


## A catch at about chest height (a liner, a fly taken in front of him, a throw to a bag),
## recorded from video (GestureMotion catch_chest: the glove up in front of the chest, the bare
## hand beside it, both hands on it as it is in, knees a little bent) in place of the key poses
## (the user, 2026-12-03: the fielding close-ups looked stiff); the recording's catch on the
## play's, the glove drawn to the ball, his running legs under it on the run. False out of its
## heights or without the recording.
const CHEST_CATCH := Vector2(0.6, 1.65)


func _recorded_chest_catch(p: Puppet, m: PlayMoves.Moment, t: float, run_frame: Dictionary[StringName, Vector3]) -> bool:
	if m.at.z < CHEST_CATCH.x or m.at.z > CHEST_CATCH.y:
		return false
	# (Not the catcher taking the pitch in a steal: he is in his crouch, then his throw-down; for
	# a frame between the two he stood up for a fielder's chest catch, and his mitt swung wide.)
	if p == catcher and _running:
		return false
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"catch_chest"):
		return false
	var clip: JointClip = lib.clips[&"catch_chest"]
	var dt := t - m.time
	var frame := clip.sample(clip.event(&"catch") + dt)
	frame[&"Root"] = Vector3.ZERO
	if not run_frame.is_empty():
		frame = legs_under(frame, run_frame)
	p.frame_time = _frame_time
	_apply_to_glove(p, frame, clip, m.at, smoothstep(-0.3, -0.05, dt) * (1.0 - smoothstep(0.12, 0.3, dt)))
	return true


## A tag at a bag, recorded from video (the base's own, tag_clip; at second: set just behind
## the bag, the throw taken in front of his face in the middle of his body, the glove put
## straight down in front of the bag where the runner comes, and held there: the standard tag;
## the user, 2026-12-03: "that is not how a KBO infielder takes the throw"). From TAG_LEAD s before the
## catch to TAG_HOLD s after the tag: the recording's catch on the play's catch and its tag on
## the play's tag, as recorded before and after; turned so the recorded glove goes down where
## the play has the tag. False when he has no catch and tag together, or without the recording.
const TAG_LEAD := 0.3
const TAG_HOLD := 0.6
const TAG_WITHIN := 1.6
## How high the glove's pocket is over the ground at the tag (m).
const TAG_GLOVE_HEIGHT := 0.12


## Which recorded tag a tag at `at` is made with, by its base (the user, 2026-12-03: "the tag
## should differ by base"): at first the first baseman's on a pickoff (set at the bag facing
## the pitcher, the throw taken and the glove swept down on the side the runner dives back
## to, GestureMotion tag_first); at home the catcher's (arms up in front of the plate, the
## throw taken and down with the mitt in front of it, tag_home); at second and third the
## infielder's (tag_bag). &"" without one with a catch and a tag marked.
static func tag_clip(lib: GestureMotion, at: Vector2) -> StringName:
	var base := 2
	var nearest := INF
	for b: int in [1, 2, 3, 4]:
		var d := at.distance_to(PlaySim.base_xy(b))
		if d < nearest:
			nearest = d
			base = b
	var name: StringName = {1: &"tag_first", 4: &"tag_home"}.get(base, &"tag_bag")
	if not lib.has(name):
		name = &"tag_bag"
	if not lib.has(name) or not lib.clips[name].events.has(&"catch") or not lib.clips[name].events.has(&"tag"):
		return &""
	return name


func _tag_at_bag(p: Puppet, tl: PlayTimeline, key: String, t: float) -> bool:
	if _moves == null or not _moves.by_key.has(key):
		return false
	var lib := GestureMotion.shared()
	if lib == null:
		return false
	var caught: PlayMoves.Moment = null
	var tag: PlayMoves.Moment = null
	for m: PlayMoves.Moment in _moves.by_key[key]:
		if m.kind == PlayMoves.Kind.CATCH:
			caught = m
		elif m.kind == PlayMoves.Kind.TAG and caught != null and m.time - caught.time <= TAG_WITHIN and t >= caught.time - TAG_LEAD and t <= m.time + TAG_HOLD:
			tag = m
			break
	if tag == null:
		return false
	var name := tag_clip(lib, Vector2(tag.at.x, tag.at.y))
	if name == &"":
		return false
	var clip: JointClip = lib.clips[name]
	var c_ev := clip.event(&"catch")
	var t_ev := clip.event(&"tag")
	var at := t_ev + (t - tag.time)
	if t < caught.time:
		at = c_ev + (t - caught.time)
	elif t <= tag.time:
		at = c_ev + (t - caught.time) / maxf(tag.time - caught.time, 0.05) * (t_ev - c_ev)
	# A runner back on his feet is tagged with a short sweep of the glove down to his foot: the
	# recordings lunge across the bag for a hand diving in, and on a man stood on the bag that
	# looked wrong (the user, 2026-12-04: "견제할 때 공을 갖다 대는 모션이 살짝 이상해").
	if not _dove_back(tag):
		at = minf(at, lerpf(c_ev, t_ev, STANDING_TAG_SHARE))
	var down := clip.sample(t_ev)
	var hips: Vector3 = down[&"LeftUpperLeg"].lerp(down[&"RightUpperLeg"], 0.5)
	var aim := FieldingMotion.heading(down[&"LeftHand"] - hips)
	var here := tl.position(key, t)
	# Square to the throw as he takes it (the recording faces its thrower), round to the tag
	# after (turned for the tag from the start, a first baseman took a pickoff throw with his
	# glove behind his shoulder: the user, 2026-12-03, "his arm is twisted").
	var held := clip.sample(c_ev)
	var hips_c: Vector3 = held[&"LeftUpperLeg"].lerp(held[&"RightUpperLeg"], 0.5)
	var catch_aim := FieldingMotion.heading(held[&"LeftHand"] - hips_c)
	var coming := caught.at - _ball_at(tl, caught.time - 0.15)
	var to_throw := _yaw_toward(Vector2.ZERO, Vector2(-coming.x, -coming.y)) - catch_aim if Vector2(coming.x, coming.y).length() > 0.05 else _yaw_toward(Vector2(here.x, here.y), Vector2(caught.at.x, caught.at.y)) - catch_aim
	var to_tag := _yaw_toward(Vector2(here.x, here.y), Vector2(tag.at.x, tag.at.y)) - aim
	_turn(p, lerp_angle(to_throw, to_tag, smoothstep(caught.time, tag.time, t)), QUICK_TURN)
	p.frame_time = _frame_time
	# The glove to the ball as it comes in, then down to where the play has the tag.
	var spot := Vector3(tag.at.x, tag.at.y, TAG_GLOVE_HEIGHT)
	var target := caught.at.lerp(spot, smoothstep(caught.time, tag.time, t))
	var weight := smoothstep(caught.time - TAG_LEAD, caught.time, t)
	_apply_to_glove(p, clip.sample(at), clip, target, weight)
	return true


## How far into its lunge a tag on a runner back on his feet goes (0 the catch, 1 the tag).
const STANDING_TAG_SHARE := 0.4


## Whether a runner slid or dived into the bag of a tag about when it is made.
func _dove_back(tag: PlayMoves.Moment) -> bool:
	for key: String in _moves.by_key:
		if not key.begins_with("R:"):
			continue
		for m: PlayMoves.Moment in _moves.by_key[key]:
			if m.kind == PlayMoves.Kind.SLIDE and absf(m.time - tag.time) < 1.0 and Vector2(m.at.x - tag.at.x, m.at.y - tag.at.y).length() < 1.5:
				return true
	return false


## A runner's slide into the bag of moment m from play time `from`: the recorded slide feet
## first (GestureMotion slide_feet_first, its lead foot to the bag as the play has him there,
## his hips held short of it by as far as the foot reaches past them) or head first
## (slide_head_first), else the key poses; the recording's last frame once it is over.
func _show_slide(p: Puppet, tl: PlayTimeline, key: String, t: float, m: PlayMoves.Moment, from: float) -> void:
	var lib := GestureMotion.shared()
	p.frame_time = _frame_time
	if m.head_first and lib != null and lib.has(&"slide_head_first"):
		p.apply_joints(lib.frame(&"slide_head_first", t - from), lib.clips[&"slide_head_first"])
		return
	if m.head_first or lib == null or not lib.has(&"slide_feet_first"):
		p.apply(PuppetClips.head_first() if m.head_first else PuppetClips.slide())
		return
	p.apply_joints(lib.frame(&"slide_feet_first", t - from), lib.clips[&"slide_feet_first"])
	# Along the way he came in (from where he was a moment before he got to the bag): taken from
	# where he was each frame, it turned about once he was on the bag and threw him a metre
	# and more the other way (the user, 2026-12-03: "he teleports once he touches").
	var bag := Vector2(m.at.x, m.at.y)
	var came := tl.position(key, _at_bag(tl, key, m) - 0.6)
	var going := bag - Vector2(came.x, came.y)
	going = going.normalized() if going.length() > 0.3 else Vector2(0.0, 1.0)
	var back := going * _slide_reach(lib) * smoothstep(from, from + _slide_to_bag(lib), t)
	var here := tl.position(key, t)
	p.position = Field.to_world(Vector3(here.x - back.x, here.y - back.y, Field.ground_height(here.x, here.y)))


## After his slide a runner stays down where it left him, his foot on the bag, until the play
## is over (once the slide's moment had passed he stood up on the bag in a frame, a metre on).
## False for a runner without a slide behind him, or one who has gone on from it.
func _held_after_slide(p: Puppet, tl: PlayTimeline, key: String, t: float) -> bool:
	if _moves == null or not key.begins_with("R:"):
		return false
	var last: PlayMoves.Moment = null
	for m: PlayMoves.Moment in _moves.by_key.get(key, []):
		if m.kind == PlayMoves.Kind.SLIDE and m.time <= t:
			last = m
	if last == null:
		return false
	# On the bag, or put out short of it and going no further (tagged out a stride short at the
	# plate, he got up from his slide and jumped back the length of it).
	var here := tl.position(key, t)
	var track: PackedVector4Array = tl.tracks.get(key, PackedVector4Array())
	var rest := Vector2(track[-1].y, track[-1].z) if not track.is_empty() else Vector2(here.x, here.y)
	var bag := Vector2(last.at.x, last.at.y)
	if Vector2(here.x, here.y).distance_to(bag) > PlayMoves.SLIDE_FROM + 0.5 or rest.distance_to(bag) > PlayMoves.SLIDE_FROM + 0.5:
		return false
	var from := last.time - (0.3 if last.head_first else 0.15)
	var lib := GestureMotion.shared()
	if not last.head_first and lib != null and lib.has(&"slide_feet_first"):
		from = _at_bag(tl, key, last) - _slide_to_bag(lib)
	# (Only after a slide begun: one put out short of the bag before he went down stands.)
	if t < from:
		return false
	_show_slide(p, tl, key, t, last, from)
	return true


## Fielding recorded from video (FieldingMotion), in place of the key poses (the user,
## 2026-12-01: "take all the key poses out and use real motion"): an infielder (or the
## pitcher) who fields a ground ball and throws it on does both in one recorded motion, timed
## so the recorded catch falls on the ball's arrival and the recorded release on the play's;
## a fly ball is taken over the head with both hands and brought down (on the run, his
## recorded running legs under it). False when there is no such recording or this is not such a moment.
func _recorded_fielding(p: Puppet, tl: PlayTimeline, key: String, t: float) -> bool:
	if _moves == null or key == "F:C" or not _moves.by_key.has(key):
		return false
	var lib := FieldingMotion.shared()
	if lib == null:
		return false
	var moments: Array = _moves.by_key[key]
	for i: int in moments.size():
		var c: PlayMoves.Moment = moments[i]
		if c.kind != PlayMoves.Kind.CATCH or t < c.time - FIELDING_BEFORE or t > c.time + FIELDING_LONGEST:
			continue
		var r: PlayMoves.Moment = moments[i + 1] if i + 1 < moments.size() else null
		var fit := {}
		if c.at.z <= FIELD_THROW_LOW and FIELD_THROW_KEYS.has(key) and r != null and r.kind == PlayMoves.Kind.THROW \
				and r.time - c.time >= FIELD_THROW_GAP.x and r.time - c.time <= FIELD_THROW_GAP.y and not lib.field_throws.is_empty():
			fit = _fielding_fit(p, tl, key, c, r, lib)
		elif c.at.z >= FLY_CATCH_HIGH and c.at.z <= FLY_CATCH_TOP and not lib.fly_catches.is_empty():
			fit = _fielding_fit(p, tl, key, c, r if r != null and r.kind == PlayMoves.Kind.THROW else null, lib)
		if fit.is_empty() or t < float(fit["start"]) or t > float(fit["end"]):
			continue
		_show_fielding(p, tl, key, t, c, r if fit["throws"] else null, fit)
		return true
	return false


## The first baseman's stretch for a throw, recorded from video (GestureMotion
## first_base_stretch: one foot on the bag, the other lunging, the glove low and out), held at
## its deepest at the catch and turned so the lunge goes toward the throw; the glove is then
## drawn to the ball as in catch_at. dt is seconds from the catch, facing the heading toward the
## thrower, ball where the ball is now and taken where it is caught. False when there is no
## such recording.
func _recorded_stretch(p: Puppet, dt: float, facing: float, ball: Vector3, taken: Vector3, reach: float) -> bool:
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"first_base_stretch"):
		return false
	var clip := lib.clips[&"first_base_stretch"]
	var at := clip.event(&"catch")
	var deepest := clip.sample(at)
	var lunge := FieldingMotion.heading(deepest[&"LeftFoot"] - deepest[&"RightFoot"])
	_turn(p, facing - lunge, QUICK_TURN)
	p.frame_time = _frame_time
	var frame := clip.sample(clampf(at + dt, 0.0, at + STRETCH_HOLD))
	p.apply_joints(frame, clip)
	# (None before he reaches: the shift left from the last play's stretch was taken up at once
	# on the first frame he reached, and he went 0.3 m over in it.)
	if reach <= 0.0:
		_stretch_over[p] = Vector3.ZERO
	if reach > 0.0:
		var size := (p.upper_arm + p.lower_arm) / clip.arm_length
		var target := p.to_local(Field.to_world(ball))
		var moved := Vector3.ZERO
		for pass_i: int in 2:
			var miss := (target - p.glove_pocket()) / size
			moved += miss
			frame[&"LeftHand"] += miss
			p.apply_joints(frame, clip)
		# What the arm cannot make up the body does, over toward the ball on the ground (as
		# catch_at: recorded low, the stretch's glove fell 0.6 m short of a chest-high throw).
		# (Toward where it is taken, not the ball in flight: following that, the body swung 0.4 m
		# in a frame as the ball came past.)
		var left := Field.to_world(taken) - p.global_transform * p.glove_pocket()
		var want := Vector3(left.x, 0.0, left.z).limit_length(STRETCH_SHIFT) * reach
		# (At a man's pace: the glove's miss changes as he turns and as the ball comes in, and
		# the body went 0.4 m over in a frame.)
		var was: Vector3 = _stretch_over.get(p, Vector3.ZERO) if _doing.get(p, &"") == &"stretch" else Vector3.ZERO
		var over := was.move_toward(want, STRETCH_OVER_SPEED * _frame_time)
		_stretch_over[p] = over
		if over.length() > 0.01:
			p.position += over
			for pass_i: int in 2:
				var miss := (p.to_local(Field.to_world(ball)) - p.glove_pocket()) / size
				moved += miss
				frame[&"LeftHand"] += miss
				p.apply_joints(frame, clip)
		frame[&"LeftHand"] -= moved * (1.0 - reach)
		p.apply_joints(frame, clip)
	return true


## The body's shift over toward the ball in a stretch, as it was last frame, and the fastest it
## moves (m/s).
var _stretch_over: Dictionary[Puppet, Vector3] = {}
const STRETCH_OVER_SPEED := 2.5

## How long (s) past its deepest point the recorded stretch goes on before it is held (after it
## the man in the video came off the bag to throw), and the most (m) the body goes over toward
## the ball.
const STRETCH_HOLD := 0.08
const STRETCH_SHIFT := 0.7


## An outfielder's long throw with a crow hop, recorded from video (GestureMotion
## throw_crow_hop): the hop, the arm back and the throw, its release on the play's, turned so
## the stride at the release points at the target. Played where he stands (the 1.4 m the
## recording hops forward would have to be given back after it, a slide back). False when there
## is no such recording or this is another kind of throw.
## Every throw but an underhand flip is a recorded one (the user, 2026-12-04: an infielder's
## throw across the diamond was a key pose, "멀리 던지면 멀리 던지는 모션이 나와야 하는데
## 그냥 대충 던지는 느낌"): over LONG_THROW_FROM m the outfielder's full throw (its stride,
## the arm all the way back, the body through; the hop before it only for an outfielder's crow
## hop), shorter the throw out of a fielded ground ball (a quick step and throw), each shown
## from LONG_THROW_LEAD / SHORT_THROW_LEAD s before its release. Turned so the stride goes at
## the target (for a pitcher drawn as his own mirror image, the other way about).
const LONG_THROW_FROM := 24.0
const LONG_THROW_LEAD := 0.55
const SHORT_THROW_LEAD := 0.45


func _recorded_throw(p: Puppet, here: Vector2, t: float, m: PlayMoves.Moment) -> bool:
	if m.style == &"toss":
		return _recorded_toss(p, here, t, m)
	var shown := _throw_clip(here, m)
	if shown.is_empty():
		return false
	var clip: JointClip = shown[0]
	var release: float = shown[1]
	var stride: float = shown[3]
	_turn(p, _yaw_toward(here, Vector2(m.at.x, m.at.y)) - stride * signf(p.scale.x), QUICK_TURN)
	p.frame_time = _frame_time
	p.apply_joints(clip.sample(clampf(release + t - m.time, float(shown[2]), clip.duration)), clip)
	return true


## The recording a man at `here` makes throw `m` with: [clip, its release (s), where in it he
## is shown from (s), the turn of its stride at the release] — the crow hop for a long throw,
## the quickest pickup-and-throw for a short one, the underhand toss — or [] without them.
func _throw_clip(here: Vector2, m: PlayMoves.Moment) -> Array:
	if m.style == &"toss":
		var gestures := GestureMotion.shared()
		if gestures == null or not gestures.has(&"throw_toss"):
			return []
		var toss: JointClip = gestures.clips[&"throw_toss"]
		var let_go := toss.event(&"release")
		return [toss, let_go, maxf(let_go - TOSS_LEAD, 0.0), 0.0]
	if m.style == &"crow_hop" or here.distance_to(Vector2(m.at.x, m.at.y)) >= LONG_THROW_FROM:
		var lib := GestureMotion.shared()
		if lib == null or not lib.has(&"throw_crow_hop"):
			return []
		var clip: JointClip = lib.clips[&"throw_crow_hop"]
		var release := clip.event(&"release")
		var at_release := clip.sample(release)
		var from := 0.0 if m.style == &"crow_hop" else maxf(release - LONG_THROW_LEAD, 0.0)
		return [clip, release, from, FieldingMotion.heading(at_release[&"LeftFoot"] - at_release[&"RightFoot"])]
	var fielding := FieldingMotion.shared()
	if fielding == null or fielding.field_throws.is_empty():
		return []
	# (The quickest of them from the ball taken to the ball let go.)
	var quick: FieldingMotion.FieldThrow = fielding.field_throws[0]
	for f: FieldingMotion.FieldThrow in fielding.field_throws:
		if f.release - f.catch_at < quick.release - quick.catch_at:
			quick = f
	return [quick.clip, quick.release, maxf(quick.release - SHORT_THROW_LEAD, 0.0), quick.throw_yaw]


## An underhand toss (under TOSS_WITHIN m: the feed to second, the first baseman to the pitcher
## covering), recorded from a drill video (GestureMotion throw_toss: the ball out of the glove,
## the throwing arm swung low out to the target and held up after it; the user, 2026-12-04:
## "언더핸드 토스도 녹화로"), from TOSS_LEAD s before its release, turned so the hand's swing at
## the release goes at the target.
const TOSS_LEAD := 0.4


func _recorded_toss(p: Puppet, here: Vector2, t: float, m: PlayMoves.Moment) -> bool:
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"throw_toss"):
		return false
	var clip: JointClip = lib.clips[&"throw_toss"]
	var release := clip.event(&"release")
	var swing := clip.sample(release)[&"RightHand"] - clip.sample(release - 0.1)[&"RightHand"]
	var heading := FieldingMotion.heading(swing)
	_turn(p, _yaw_toward(here, Vector2(m.at.x, m.at.y)) - heading * signf(p.scale.x), QUICK_TURN)
	p.frame_time = _frame_time
	p.apply_joints(clip.sample(clampf(release + t - m.time, maxf(release - TOSS_LEAD, 0.0), clip.duration)), clip)
	return true


## When a runner standing off his base sets off in a play (its seconds), or −1 for one who
## does not, or is already on his way when it opens.
static func _left_at(tl: PlayTimeline, key: String) -> float:
	var track: PackedVector4Array = tl.tracks.get(key, PackedVector4Array())
	if track.size() < 3:
		return -1.0
	var a := track[0]
	var b := track[1]
	if Vector3(a.y, a.z, a.w).distance_to(Vector3(b.y, b.z, b.w)) > 0.01:
		return -1.0
	return b.x


## A runner's break off his lead, recorded from video (GestureMotion steal_start: the pivot on
## his near foot and the crossover step, then the first push), for its first STEAL_START_SHOWN s
## after he sets off; the recording runs off to his right, so he is turned square to his path
## (his chest to the infield) and it carries him along it (the user, 2026-12-03: he went from
## his lead to a full sprint in one frame). Then the running strides take over. False after it
## or without the recording.
const STEAL_START_SHOWN := 0.26
## From the break into his strides over this long (s): from the drive's crouch to a runner's
## height (in POSE_EASE he popped up between two strides).
const STEAL_START_EASE := 0.3


func _steal_start(p: Puppet, dt: float, path: Vector2) -> bool:
	if dt < 0.0 or dt >= STEAL_START_SHOWN:
		return false
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"steal_start"):
		return false
	_turn(p, _yaw_toward(Vector2.ZERO, path.rotated(PI / 2.0)), QUICK_TURN)
	p.frame_time = _frame_time
	p.apply_joints(lib.frame(&"steal_start", dt), lib.clips[&"steal_start"])
	return true


## When the catcher has a steal's pitch (play seconds): his throw-down's catch, else the pitch's
## arrival.
func _pitch_caught() -> float:
	var fit := _throw_down()
	var arrives := RunningPlay.STEAL_LEAD_IN + RunningPlay.PITCH_FLIGHT
	return maxf(arrives, float(fit["caught"])) if not fit.is_empty() else arrives


## The catcher's throw on a steal, recorded from video (GestureMotion catcher_throw: up out of
## his crouch, the ball to his ear, a step at the bag and the throw) in place of a fielder's
## standing throw. {} when the play has none (thrown from where he crouches) or there is no
## recording; else its THROW moment "m", the catch "caught" (play seconds; 0 for a play that
## starts with the ball in his mitt) and when the ball goes into his throwing hand, "hand".
func _throw_down() -> Dictionary:
	if not _running or _moves == null or not _moves.by_key.has("F:C"):
		return {}
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"catcher_throw"):
		return {}
	var caught := 0.0
	var thrown: PlayMoves.Moment = null
	for m: PlayMoves.Moment in _moves.by_key["F:C"]:
		if thrown != null:
			break
		if m.kind == PlayMoves.Kind.CATCH:
			caught = m.time
		elif m.kind == PlayMoves.Kind.THROW:
			thrown = m
	if thrown == null:
		return {}
	var from := _play.timeline.position("F:C", thrown.time)
	if Vector2(from.x, from.y).distance_to(RunningPlay.CATCHER_AT) > 0.8:
		return {}
	var clip: JointClip = lib.clips[&"catcher_throw"]
	var hand := caught + (clip.event(&"hand") - clip.event(&"catch")) / throw_down_rate(clip, caught, thrown.time)
	return {"m": thrown, "caught": caught, "hand": hand}


## How many times faster than recorded the throw-down plays up to the release: from the catch to
## the release over the play's own transfer time (MotionModel.catcher_transfer; the recording, a
## catcher's throw at game speed, takes 0.79 s).
static func throw_down_rate(clip: JointClip, caught: float, release: float) -> float:
	return (clip.event(&"release") - clip.event(&"catch")) / maxf(release - caught, 0.2)


## The recording's time at play time t: the catch on the catch, the release on the release,
## after it as recorded.
static func throw_down_time(clip: JointClip, caught: float, release: float, t: float) -> float:
	if t <= release:
		return clip.event(&"catch") + (t - caught) * throw_down_rate(clip, caught, release)
	return clip.event(&"release") + (t - release) * THROW_DOWN_AFTER


const THROW_DOWN_AFTER := 1.0


## Poses the catcher in his recorded throw-down, turning him from the pitcher to the bag over
## the transfer (the recorded stride at the release along the throw) and moving him over the
## ground it covers (a step at the mound: in place, his arm went back over the umpire's head).
## After the recording he stands where it left him, watching the ball. &"" outside it.
func _throw_down_at(p: Puppet, tl: PlayTimeline, t: float) -> StringName:
	var fit := _throw_down()
	if fit.is_empty():
		return &""
	var m: PlayMoves.Moment = fit["m"]
	var caught: float = fit["caught"]
	if t < caught:
		return &""
	var clip: JointClip = GestureMotion.shared().clips[&"catcher_throw"]
	var at_release := clip.sample(clip.event(&"release"))
	var stride := FieldingMotion.heading(at_release[&"LeftFoot"] - at_release[&"RightFoot"])
	var here := tl.position("F:C", t)
	var to_bag := _yaw_toward(Vector2(here.x, here.y), Vector2(m.at.x, m.at.y)) - stride
	var at := throw_down_time(clip, caught, m.time, t)
	var frame := clip.sample(at)
	var size := (p.upper_leg + p.lower_leg) / clip.leg_length
	var root: Vector3 = frame.get(&"Root", Vector3.ZERO) - clip.sample(clip.event(&"catch")).get(&"Root", Vector3.ZERO)
	var travel := Basis(Vector3.UP, to_bag) * (root * size)
	p.position = Field.to_world(Vector3(here.x, here.y, 0.0)) + Vector3(travel.x, 0.0, travel.z)
	p.frame_time = _frame_time
	if at > clip.duration:
		var ball := _ball_at(tl, t)
		_turn(p, _yaw_toward(Vector2(here.x, here.y), Vector2(ball.x, ball.y)))
		fielder_stance(p, 0.0)
		return &"throw_down_after"
	p.rotation.y = lerp_angle(0.0, to_bag, smoothstep(caught, m.time - 0.1, t))
	# His mitt where the pitch is taken, let go as the ball goes to his throwing hand.
	_apply_to_glove(p, frame, clip, _ball_at(tl, caught), 1.0 - smoothstep(caught, float(fit["hand"]), t))
	return &"throw_down"


## Who fields ground balls with the recording, the highest (m) a ball may be taken with it,
## the time from catch to release (s) it can be fitted to; the lowest (m) a fly ball is taken
## over the head, and the highest (on the run, the running legs go under it);
## how much of a recording (s) is shown before the catch and after the release (or the catch),
## and the most (m) the figure is moved over to bring the recorded glove to the ball (the arm
## reaches the rest).
const FIELD_THROW_KEYS: Array[String] = ["F:P", "F:1B", "F:2B", "F:3B", "F:SS"]
const FIELD_THROW_LOW := 0.75
const FIELD_THROW_GAP := Vector2(0.3, 2.2)
const FLY_CATCH_HIGH := 1.5
## (Higher than the recorded glove reaches standing, 1.95 m and the arm: he leaps for it,
## PuppetClips.overhead_catch.)
const FLY_CATCH_TOP := 2.2
const FIELDING_BEFORE := 0.8
const FIELDING_AFTER := 0.45
const FIELDING_LONGEST := 2.8
const FIELDING_SHIFT := 0.9

## The recording fitted to each catch (its PlayMoves.Moment): which one, the headings it is
## played at square to the ball and to the throw, how far it is moved over, when it is shown
## and when the ball goes from the glove to the throwing hand.
var _field_throws: Dictionary[Object, Dictionary] = {}


## A recorded frame's arms and trunk over another's legs (a catch made on the run: the
## running legs of the locomotion recordings under it), the trunk carried to where those
## legs put the hips.
static func legs_under(upper: Dictionary[StringName, Vector3], legs: Dictionary[StringName, Vector3]) -> Dictionary[StringName, Vector3]:
	var out := upper.duplicate()
	var lift := legs[&"LeftUpperLeg"].lerp(legs[&"RightUpperLeg"], 0.5) - upper[&"LeftUpperLeg"].lerp(upper[&"RightUpperLeg"], 0.5)
	for joint: StringName in upper:
		if joint != &"Root":
			out[joint] = upper[joint] + lift
	for joint: StringName in LEG_JOINTS:
		if legs.has(joint):
			out[joint] = legs[joint]
	return out


const LEG_JOINTS: Array[StringName] = [&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"RightUpperLeg", &"RightLowerLeg", &"RightFoot"]


func _fielding_fit(p: Puppet, tl: PlayTimeline, key: String, c: PlayMoves.Moment, r: PlayMoves.Moment, lib: FieldingMotion) -> Dictionary:
	if _field_throws.has(c):
		return _field_throws[c]
	if _field_throws.size() > 64:
		_field_throws.clear()
	var at := tl.position(key, c.time)
	var here := Vector2(at.x, at.y)
	# Square to where the ball comes from (as for a catch), and the throw where it goes.
	var coming := c.at - _ball_at(tl, c.time - 0.1)
	var from := Vector2(-coming.x, -coming.y)
	if from.length() < 0.05:
		from = Vector2(c.at.x - here.x, c.at.y - here.y)
	var face := _yaw_toward(Vector2.ZERO, from) if from.length() > 0.05 else p.rotation.y
	var throws := c.at.z <= FIELD_THROW_LOW
	var aim := _yaw_toward(here, Vector2(r.at.x, r.at.y)) if r != null else face
	var f := lib.field_throw_for(wrapf(aim - face, -PI, PI)) if throws else lib.fly_catches[absi(hash(c.time)) % lib.fly_catches.size()]
	var fit := {"motion": f, "throws": throws, "face": face - f.catch_yaw, "aim": aim - f.throw_yaw if throws else face - f.catch_yaw,
		"shift": Vector3.ZERO, "key": key, "catch_time": c.time,
		"start": c.time - minf(f.catch_at, FIELDING_BEFORE),
		"root": f.clip.sample(f.catch_at).get(&"Root", Vector3.ZERO), "hand_from": INF}
	if throws:
		fit["release_time"] = r.time
		fit["end"] = r.time + minf(f.clip.duration - f.release, FIELDING_AFTER)
		fit["hand_from"] = c.time + (f.hands_join - f.catch_at) / maxf(f.release - f.catch_at, 0.01) * (r.time - c.time)
	else:
		# Over the head and down to the chest; a throw after it is the throw's own (from its
		# wind-up).
		fit["end"] = c.time + minf(f.clip.duration - f.catch_at, FIELDING_LONGEST)
		if r != null:
			fit["end"] = minf(float(fit["end"]), r.time + float((PlayMoves.WINDOW[PlayMoves.Kind.THROW] as Vector2).x))
		fit["release_time"] = fit["end"]
	# Where the recorded glove is at the catch with the figure square to the ball where the
	# play has him: he is moved over the rest of the way on the ground.
	var was_at := p.position
	var was_yaw := p.rotation.y
	p.position = Field.to_world(Vector3(here.x, here.y, Field.ground_height(here.x, here.y)))
	p.rotation.y = fit["face"]
	p.apply_joints(f.clip.sample(f.catch_at), f.clip)
	var glove := p.global_transform * p.glove_pocket()
	var ball := Field.to_world(c.at)
	fit["shift"] = Vector3(ball.x - glove.x, 0.0, ball.z - glove.z).limit_length(FIELDING_SHIFT)
	p.position = was_at
	p.rotation.y = was_yaw
	_field_throws[c] = fit
	return fit


## Shows the recording fitted to catch c (and throw r, or null) at time t.
func _show_fielding(p: Puppet, tl: PlayTimeline, key: String, t: float, c: PlayMoves.Moment, r: PlayMoves.Moment, fit: Dictionary) -> void:
	var f: FieldingMotion.FieldThrow = fit["motion"]
	var clip := f.clip
	var end: float = fit["end"]
	# The recording's clock: as recorded up to the catch and after the release, the take-out
	# and throw between them drawn out or hurried to the play's own time for them.
	var tau := f.catch_at + (t - c.time)
	if r != null and t >= r.time:
		tau = f.release + (t - r.time)
	elif r != null and t > c.time:
		tau = lerpf(f.catch_at, f.release, (t - c.time) / (r.time - c.time))
	# Turned from square to the ball round to the throw over the take-out. (From the heading he
	# ran in it is turned to at QUICK_TURN: set at once, a fielder spun 90 degrees in a frame as
	# the recording began.)
	var turn_by := lerpf(c.time, r.time, 0.85) if r != null else c.time + 1.0
	_turn(p, lerp_angle(float(fit["face"]), float(fit["aim"]), smoothstep(c.time, turn_by, t)), QUICK_TURN)
	var frame := clip.sample(tau)
	# The ground the recording covers (its planted feet stay put), from where he takes the ball.
	# (A fly ball's recording is shown where the play has him: it hardly moves, and on the run
	# the running legs carry him.)
	var travel := Vector3.ZERO
	if frame.has(&"Root") and fit["throws"]:
		var size := (p.upper_leg + p.lower_leg) / clip.leg_length
		travel = Basis(Vector3.UP, p.rotation.y) * ((frame[&"Root"] - (fit["root"] as Vector3)) * size)
	# Moved over to the ball for the catch; that is given back to where the play has him while
	# his feet move round to throw (or after the catch), and the ground the recording covers by
	# the end (both dropped at the end at once, a fielder jumped 0.4-0.7 m).
	var back_by := r.time if r != null else end
	var shift: Vector3 = fit["shift"] * smoothstep(float(fit["start"]), c.time - 0.05, t) * (1.0 - smoothstep(c.time + 0.15, back_by, t))
	travel *= 1.0 - smoothstep(r.time if r != null else c.time + 0.15, end, t)
	var now := tl.position(key, t)
	p.position = Field.to_world(Vector3(now.x, now.y, Field.ground_height(now.x, now.y))) + shift + Vector3(travel.x, 0.0, travel.z)
	p.frame_time = _frame_time
	# Running in under a fly ball: running legs, the recording's arms and trunk over them (its own
	# legs stand, and slid over the grass at a run).
	var ahead := tl.position(key, t + 0.1)
	var step := Vector2(ahead.x - now.x, ahead.y - now.y)
	if not fit["throws"] and step.length() / 0.1 > RUN_POSE_SPEED:
		var here := Vector2(now.x, now.y)
		var soon := tl.position(key, t + 0.2)
		var later := tl.position(key, t + 0.4)
		var legs := locomotion_frame(p, step / 0.1, Vector2(soon.x, soon.y) - here, Vector2(later.x, later.y) - here)
		if not legs.is_empty():
			frame = legs_under(frame, legs)
	p.apply_joints(frame, clip)
	# The glove's pocket onto the ball as it arrives (as catch_at): the recorded glove hand is
	# moved, in the recording's own measure, by what is left between them.
	var reach := smoothstep(-0.3, -0.05, t - c.time) * (1.0 - smoothstep(0.1, 0.25, t - c.time))
	if reach > 0.0:
		var size := (p.upper_arm + p.lower_arm) / clip.arm_length
		var target := p.to_local(Field.to_world(c.at))
		var moved := Vector3.ZERO
		for pass_i: int in 2:
			var miss := (target - p.glove_pocket()) / size
			moved += miss
			frame[&"LeftHand"] += miss
			p.apply_joints(frame, clip)
		frame[&"LeftHand"] -= moved * (1.0 - reach)
		if frame.has(&"LeftHandTip"):
			frame[&"LeftHandTip"] += moved * reach
		p.apply_joints(frame, clip)


## Poses a fielder catching the ball at `ball` (field coordinates), dt seconds from the
## moment it arrives: a ground ball, a chest-high or an overhead catch, or a dive for one wide
## of him. The glove hand is then drawn to the ball itself (catch IK): from just
## before the ball arrives till just after, the glove's pocket is where the ball is.
static func catch(p: Puppet, ball: Vector3, dt: float, legs: PuppetPose = null, may_dive: bool = true) -> void:
	var local := p.to_local(Field.to_world(ball))
	var pose := PuppetClips.catch_for(local, ball.z)
	# (Wide of him but not laid out for: reached for on his feet.)
	if not may_dive and PuppetClips.catch_kind(local, ball.z) == &"dive":
		pose = PuppetClips.ground_catch(clampf(local.x / 0.6, -1.0, 1.0)) if ball.z < 0.5 else PuppetClips.chest_catch()
	if legs != null and absf(local.x) <= PuppetClips.DIVE_WIDTH:
		pose.hips = legs.hips
		pose.hips_yaw = legs.hips_yaw
		pose.r_foot = legs.r_foot
		pose.l_foot = legs.l_foot
	catch_at(p, pose, local, smoothstep(-0.3, -0.05, dt) * (1.0 - smoothstep(0.1, 0.25, dt)))


## Poses p as `pose` with the glove's pocket drawn to `local` (in p's space) by `reach` (0 the
## pose as it is, 1 the pocket on the point).
static func catch_at(p: Puppet, pose: PuppetPose, local: Vector3, reach: float) -> void:
	# (Measured on the pose being given, not on the one shown part way through an easing into it:
	# each pass made up for a miss the easing makes up itself, and just after a catch the glove
	# was sent a metre and a half off, behind him — 2026-12-08, as _apply_to_glove was 12-03.)
	p.apply(pose)
	if reach <= 0.0:
		return
	var base := pose.blend(pose, 0.0)
	var arm := (p.upper_arm + p.lower_arm) * 0.97
	# How far the body has gone toward the ball over all the passes: no more than
	# MAX_BODY_SHIFT, and no higher off the ground than a jump (MAX_LEAP). (Each pass could move
	# it MAX_BODY_SHIFT, so five of them lifted a fielder three metres into the air.)
	var moved := Vector3.ZERO
	for i: int in CATCH_IK_PASSES:
		pose.l_hand += local - p.target_glove_pocket()
		# Out of the arm's reach the body goes to the ball: lower for a grounder, up off the
		# ground for one over his head, over toward one wide of him.
		# (Out of reach of the ball itself, not of the hand's target: that runs on past the ball
		# with each pass, and on a ball across his body at the shoulder the body went after it
		# until the shoulder was on the ball, the mitt 24 cm off it — 2026-11-29.)
		var shoulder: Vector3 = p.joints[&"LeftUpperArm"]
		var over := shoulder.distance_to(local) - arm
		if over > 0.0:
			var want := (moved + (local - shoulder).normalized() * over).limit_length(MAX_BODY_SHIFT)
			want.y = minf(want.y, MAX_LEAP)
			var shift := want - moved
			moved = want
			pose.hips += shift
			pose.hips.y = maxf(pose.hips.y, 0.4)
			pose.r_hand += shift
		p.apply(pose)
	# A ball across his body (a backhand) the hand turns to: the pocket swings round with it, and
	# a few more passes bring it on. (Without them the body was sent after the ball below, and on
	# a pitch at the catcher's right shoulder it went until the shoulder was on it, the mitt 24 cm
	# off: 2026-11-29.)
	for i: int in CATCH_IK_PASSES:
		if (local - p.target_glove_pocket()).length() <= 0.01:
			break
		pose.l_hand += local - p.target_glove_pocket()
		p.apply(pose)
	# What the arm still cannot make up — a ball too close to fold it back to (a low pitch at the
	# catcher's knees) — the body does: he sits back with the mitt.
	var left := local - p.target_glove_pocket()
	if left.length() > 0.03:
		var want := (moved + left).limit_length(MAX_BODY_SHIFT)
		want.y = minf(want.y, MAX_LEAP)
		var shift := want - moved
		pose.hips += shift
		pose.hips.y = maxf(pose.hips.y, 0.4)
		pose.r_hand += shift
		pose.l_hand += shift
		p.apply(pose)
		pose.l_hand += local - p.target_glove_pocket()
		p.apply(pose)
	if reach < 1.0:
		p.apply(base.blend(pose, reach))


## Gravity (m/s²) for the arc of a thrown ball.
const THROW_GRAVITY := 9.8


## The ball's position from the key frames, with throws drawn as arcs.
func _ball_at(tl: PlayTimeline, t: float) -> Vector3:
	var p := tl.position("ball", t)
	for th: PackedVector4Array in tl.throws:
		var a := th[0]
		var b := th[1]
		if t > a.x and t < b.x:
			# As thrown: risen as high as gravity takes back over its flight (a metre and a
			# third over a pickoff's 19 m, made in two thirds of a second, it looked lobbed).
			var f := (t - a.x) / (b.x - a.x)
			var flight := b.x - a.x
			p.z += 4.0 * (THROW_GRAVITY * flight * flight / 8.0) * f * (1.0 - f)
	return p


func _move_camera_play(delta: float) -> void:
	var ball := shown_ball(_play_time)
	catcher.visible = true
	umpire.visible = true
	var h := highlight()
	# (A steal's slow tag stays in the steal's own picture.)
	if h != null and not _running:
		_leave_fielder_view()
		_close_camera(h, ball, delta)
		return
	if hr_trot_on():
		if not _hr_finish_camera(delta):
			_hr_trot_camera(delta)
		return
	if _loose_alone:
		_loose_camera(delta)
		return
	if _loose_play:
		_loose_runners_camera(delta)
		return
	# A steal or a pickoff as other games show one (the user, 2026-12-03, after the view cut
	# about and the tag at second was a speck beyond the plate): the pitch from behind the
	# pitcher; from the catch high behind the plate, the picture going with the throw to the
	# bag and closing in on it for the tag. One cut. (A close tag slows down in it.)
	var shot := _running_bag_shot()
	if not shot.is_empty() and _pickoff_play:
		# A pickoff: from beside the bag from the start, the runner getting back and the tag
		# in the picture, the throw coming into it.
		var view := _bag_view(int(shot["base"]), str(shot["key"]))
		var follow := clampf(delta * 6.0, 0.0, 1.0)
		_follow_target = view[1] if _cut else _follow_target.lerp(view[1], follow)
		_cut = false
		_close = false
		camera.fov = view[2]
		camera.position = Field.to_world(view[0])
		camera.look_at(Field.to_world(_follow_target))
		return
	if not shot.is_empty():
		_close = false
		if _play_time < float(shot["caught"]):
			camera.fov = PITCH_CAMERA[2]
			camera.look_at_from_position(Field.to_world(PITCH_CAMERA[0]), Field.to_world(PITCH_CAMERA[1]))
			_cut = true
			return
		var bag := PlaySim.base_xy(int(shot["base"]))
		var from_xy: Vector2 = shot["from_xy"]
		var k := smoothstep(float(shot["thrown"]) - 0.1, float(shot["arrive"]), _play_time)
		var look := Vector3(from_xy.x, from_xy.y + 2.0, 0.8).lerp(Vector3(bag.x, bag.y - 1.0, 0.8), k)
		var fov := lerpf(TRACK_FOV_WIDE, TRACK_FOV_TIGHT, k)
		var follow := clampf(delta * 8.0, 0.0, 1.0)
		_follow_target = look if _cut else _follow_target.lerp(look, follow)
		camera.fov = fov if _cut else lerpf(camera.fov, fov, follow)
		_cut = false
		camera.position = Field.to_world(TRACK_EYE)
		camera.look_at(Field.to_world(_follow_target))
		return
	# High behind home plate, inside the backstop, turning to keep the ball in view.
	var from := Vector3(clampf(ball.x * 0.1, -5.0, 5.0), -14.0, 16.0)
	# (A pop-up over the plate is looked up at further, or it goes out of the top.)
	var target := Vector3(ball.x, maxf(ball.y, 12.0), maxf(ball.z * (0.85 if ball.y < 20.0 else 0.7), 0.0))
	# A ball in the air to the outfield: on where it comes down, the ground and the man going
	# for it in the picture, not the ball up in the sky (the user, 2026-12-03: is each scene the
	# one meant? — every fly and home run was four or five seconds of sky). The ball above the
	# picture is marked at its edge (PlayOverlay).
	var comes_down := _ball_comes_down()
	# A pop-up coming down by the plate or behind it: from up in front of the plate, looking
	# back at where it comes down, the catcher going after it toward the backstop in the
	# picture. (From high behind the plate the picture looked out over the infield, at least
	# 12 m out, and the ball and the catcher were under and behind it: play_audit --steals,
	# 2026-12-08, "lost ball".)
	var by_plate := comes_down.x >= 0.0 and comes_down.z < POP_BY_PLATE and _manual == null
	if by_plate:
		from = Vector3(clampf(comes_down.y * 0.5, -8.0, 8.0), POP_EYE.x, POP_EYE.y)
		target = Vector3(comes_down.y, comes_down.z, clampf(ball.z * 0.3, 1.5, 5.0))
	elif comes_down.x >= 0.0 and _play_time < comes_down.x:
		# (A pop-up near the plate: looked up at a little further, the ground still in the
		# picture.)
		var down := Vector3(comes_down.y, comes_down.z, 0.0)
		var going := smoothstep(0.0, 0.6, _play_time)
		var most := FLY_LOOK_UP if ball.y >= 20.0 else POP_LOOK_UP
		target = target.lerp(Vector3(lerpf(ball.x, down.x, 0.6), lerpf(maxf(ball.y, 12.0), maxf(down.y, 12.0), 0.6), minf(target.z, most)), going)
	elif ball.y >= 20.0:
		# One going out of the park: the stands it goes into in the picture.
		target.z = minf(target.z, FLY_LOOK_OUT)
	if _manual == null or _manual.got:
		_leave_fielder_view()
	if _manual != null and _manual.got:
		# He has it: back to the whole field, for the throw.
		pass
	elif _manual != null:
		# The player's own fielder: seen as he sees it (the user, 2026-11-23: "when I field,
		# the view should be the fielder's own").
		_fielder_view(ball, delta)
		return
	# A ball kept in the infield (a ground ball, a double play): the same camera drawn in on the
	# infield and on the ball, the throws to the bags and the outs there in the picture (the
	# whole field, the men at the bags were specks: the user, 2026-12-03, a double play that
	# read as one out and a skip).
	var fov := 48.0
	if by_plate:
		pass
	elif _infield_play():
		# (Drawn back out for one still by the plate: a dribbler down the line left the picture.)
		fov = lerpf(46.0, INFIELD_FOV, clampf((ball.y - 2.0) / 14.0, 0.0, 1.0))
		target = Vector3(ball.x, maxf(ball.y, INFIELD_LOOK_FROM), 0.0)
	else:
		# A ball to the outfield: drawn in on where the picture looks, the further off the
		# tighter, so that the man going for it is OUTFIELD_FRAME m of ground from the middle of
		# the picture to its top wherever he is, and back out as the ball comes in again (the
		# whole field from behind the plate left the outfielders specks under half a screen of
		# stands, every fly and every hit past the infield: game_film, 2026-12-05).
		var reach := Field.to_world(from).distance_to(Field.to_world(target))
		fov = clampf(rad_to_deg(2.0 * atan(OUTFIELD_FRAME / maxf(reach, 1.0))), OUTFIELD_FOV_TIGHT, 48.0)
	# Back from a close-up the picture cuts, as a broadcast does.
	var cut := _close or _cut
	_close = false
	_cut = false
	_follow_target = target if cut else _follow_target.lerp(target, clampf(delta * 4.0, 0.0, 1.0))
	camera.position = Field.to_world(from) if cut else camera.position.lerp(Field.to_world(from), clampf(delta * 2.5, 0.0, 1.0))
	camera.fov = fov if cut else lerpf(camera.fov, fov, clampf(delta * 2.5, 0.0, 1.0))
	camera.look_at(Field.to_world(_follow_target))


## The play camera's field of view (degrees) on a ball that stays in the infield, and the
## nearest to the plate (m) it looks.
const INFIELD_FOV := 32.0
## On a ball to the outfield: the ground from the middle of the picture to its top (m) where it
## looks, and the tightest it draws in (degrees).
const OUTFIELD_FRAME := 7.5
const OUTFIELD_FOV_TIGHT := 13.0
const INFIELD_LOOK_FROM := 8.0
const INFIELD_REACH := 40.0
var _infield_of: PlayResult
var _infield_was := false


## The ball stays on the infield all play long: on the ground, or no higher than a throw, and
## never past the infield's edge.
func _infield_play() -> bool:
	if _play == null or _running:
		return false
	if _play == _infield_of:
		return _infield_was
	_infield_of = _play
	_infield_was = true
	var track: PackedVector4Array = _play.timeline.tracks.get("ball", PackedVector4Array())
	for k: Vector4 in track:
		if k.x > PlayMoves.LEAVES_BAT and (Vector2(k.y, k.z).length() > INFIELD_REACH or k.w > 4.0):
			_infield_was = false
	if track.is_empty() or _play.result == PaResult.Kind.HOME_RUN:
		_infield_was = false
	return _infield_was


## When and where (play seconds; field x, y) the ball in the air first comes down to a
## fielder's reach or the ground, from the play's own path; x −1 for none (a ball out of the
## park, one on the ground).
func _ball_comes_down() -> Vector3:
	if _play == null:
		return Vector3(-1.0, 0.0, 0.0)
	var track: PackedVector4Array = _play.timeline.tracks.get("ball", PackedVector4Array())
	var up := false
	for k: Vector4 in track:
		if k.w > 6.0:
			up = true
		elif up and k.w < 2.6:
			return Vector3(k.x, k.y, k.z)
	return Vector3(-1.0, 0.0, 0.0)


## The next camera move is a cut, not a follow.
var _cut := false
## How high (m) the play's camera looks while a fly is up.
const FLY_LOOK_UP := 6.0
const FLY_LOOK_OUT := 11.0
const POP_LOOK_UP := 9.0
## A pop-up coming down nearer the plate than this (m, field y; behind it below 0) is seen from
## POP_EYE (field y, height): up in front of the plate, short of the mound.
const POP_BY_PLATE := 6.0
const POP_EYE := Vector2(15.0, 8.0)


## A home run's trot (2026-11-23: "a short scene of him going round, close on
## him, just touching the bases"): once the ball is out, the jog round the bases at its own
## pace with the camera beside him a few metres off the base paths, a fist pumped as he comes
## home. Shown in pieces, as a broadcast cuts it (_trot_windows): it was played whole at 2.6
## times its speed and his legs flew (the user, 2026-12-03). Space skips it.
const HR_TROT_PACE := 1.0
const HR_TROT_AFTER := 0.8
## Cuts from one piece of the trot to the next so far (tools tell a cut from a jump by it).
var trot_cuts := 0


## A home run's finish (the user, 2026-12-03: "he touches the plate and goes straight to the
## dugout", "high fives with his team-mates as he comes in"): over the plate he turns at once
## toward his own dugout (round in front of it, clear of the catcher) and walks on (recorded:
## GestureMotion high_five_walk, a walking high five at its own pace, one loop of it a
## team-mate), past the men waiting for him on the stands' side of his way — those who scored
## ahead of him, then the next batter from the on-deck circle — each a hand up to his on the
## recording's moment (the left hand's version when they are on his left), standing as they
## wait (stand_wait). (He used to jog on behind the plate into the catcher and the umpire.)
## He carries on FINISH_CARRY m past the plate before he turns (m of his way), and the first of
## them waits there, so the first high five comes face to face off the plate, then the two turn
## for the dugout. (Turned 0.4 m past it, he went back along the line he came in on to a man
## waiting beside it: he ran past him to the plate, turned round and came back to him — the
## user, 2026-12-06: "홈런치고 세레모니도 살짝 이상해".)
const FINISH_CARRY := 3.0
const FINISH_TURN := 1.2
const FINISH_EASE := 0.35
## How far to the side of his way (m) and ahead of his high five the men waiting stand.
const GREET_SIDE := 0.8
const GREET_AHEAD := 0.45
## The next batter is at his place this long (s) before his high five (there before the batter
## comes down the line: 1.2 s before, he walked across in front of him), and the men waiting
## clap for him (cheer_clap) from GREET_CLAP s before it until they put a hand up.
const GREET_WAITS := 3.0
const GREET_CLAP := 2.2
var _finish := {}


## The finish worked out once a play: {} when there is none (not a home run, no recording).
func _finish_plan() -> Dictionary:
	if not _finish.is_empty() or _play == null or _play.foul or _play.result != PaResult.Kind.HOME_RUN or _running or _batter_at_start == "":
		return _finish
	var lib := GestureMotion.shared()
	if lib == null or not lib.has(&"high_five_walk") or not lib.has(&"high_five_walk_left") or not lib.has(stand_clip()):
		return _finish
	var tl := _play.timeline
	var key := "R:%s" % _batter_at_start
	var home := _arrival(tl, key, 4)
	if home < 0.0:
		return _finish
	var clip: JointClip = lib.clips[&"high_five_walk"]
	var before := tl.position(key, home - 0.4)
	var carry := (Vector2.ZERO - Vector2(before.x, before.y)).normalized()
	var dug := _dugout(game.batting())
	var toward := Vector2(dug.x, dug.y).normalized()
	# The shorter way round, unless that is a turn of more than a right angle toward the
	# backstop: then round on the field's side, away from the man he has just met there (back
	# toward a dugout on the side he came in from, the short way took him behind the plate, half
	# a metre from the umpire). (Before the long carry it went round in front of the plate
	# always, and toward a dugout ahead of him that was a loop of three-quarters of a circle.)
	var turn := wrapf(toward.angle() - carry.angle(), -PI, PI)
	# (How far toward the field the turn's arc takes him goes as (cos a - cos(a + turn)) / turn.)
	if absf(turn) > deg_to_rad(90.0) and (cos(carry.angle()) - cos(carry.angle() + turn)) / turn < 0.0:
		turn -= signf(turn) * TAU
	_finish = {"home": home, "carry": carry, "turn": turn, "toward": toward, "loop": clip.duration - 0.05,
		"five": clip.event(&"five")}
	# When he is round the turn and off for the dugout (play seconds).
	var turned := home
	while _finish_gone(turned) < FINISH_CARRY + FINISH_TURN and turned < home + 10.0:
		turned += 0.02
	_finish["turned"] = turned
	var greeters: Array = []
	for i: int in 3:
		var id := _runners_at_start[i]
		if id != "" and _arrival(tl, "R:%s" % id, 4) >= 0.0:
			greeters.append({"key": "R:%s" % id, "in": _arrival(tl, "R:%s" % id, 4), "from": Vector2.ZERO})
	greeters.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["in"]) < float(b["in"]))
	var circle := Field.to_field(on_deck.position) if on_deck != null else Vector3.ZERO
	greeters.append({"key": "", "in": -1.0, "from": Vector2(circle.x, circle.y)})
	if on_deck != null:
		_finish["deck_yaw"] = on_deck.rotation.y
	for k: int in greeters.size():
		var g: Dictionary = greeters[k]
		g["index"] = k
		var at := home + k * float(_finish["loop"]) + float(_finish["five"])
		var walk := _finish_path(at)
		var ahead: Vector2 = walk[1]
		# On the stands' side of his way where they meet: the first beside the line he carries on
		# past the plate on, the rest along his way back (the other way, so their side is too).
		var side := Vector2(ahead.y, -ahead.x)
		g["on_right"] = side.y < 0.0
		if side.y > 0.0:
			side = -side
		g["clip"] = &"high_five_walk" if bool(g["on_right"]) else &"high_five_walk_left"
		g["spot"] = (walk[0] as Vector2) + ahead * GREET_AHEAD + side * GREET_SIDE
		g["five"] = at
		# When the batter is level with him (GREET_AHEAD on from the five).
		var level := at
		while _finish_gone(level) < _finish_gone(at) + GREET_AHEAD and level < at + 2.0:
			level += 0.02
		g["level"] = level
		# Facing him as he comes up.
		g["face"] = ((walk[0] as Vector2) - ahead * 1.0 - (g["spot"] as Vector2)).normalized()
		# The next batter sets off from his circle in time to be there.
		if g["key"] == "":
			g["in"] = at - (g["spot"] as Vector2).distance_to(g["from"]) / GREET_WALK - GREET_WAITS
	_finish["greeters"] = greeters
	_finish["end"] = home + greeters.size() * float(_finish["loop"]) + 0.6
	return _finish


## When a runner's track first reaches `base` (play seconds), or -1. (Once he has been away
## from it: the batter's track starts at the plate, and he was "home" at the start.)
func _arrival(tl: PlayTimeline, key: String, base: int) -> float:
	var track: PackedVector4Array = tl.tracks.get(key, PackedVector4Array())
	var bag := PlaySim.base_xy(base)
	var away := false
	for k: Vector4 in track:
		var d := Vector2(k.y, k.z).distance_to(bag)
		if away and d < 0.05:
			return k.x
		away = away or d > 3.0
	return -1.0


## Where the batter is (and which way he goes) at play time t of the finish: a little on over
## the plate the way he came, easing from his jog, turning toward his dugout over FINISH_TURN m
## and on; the distance the recording's own steps cover (its Root), looped.
func _finish_path(t: float) -> Array:
	var gone := _finish_gone(t)
	var carry: Vector2 = _finish["carry"]
	if gone <= FINISH_CARRY:
		return [carry * gone, carry]
	# Round the turn in small steps, then straight on.
	var at := carry * FINISH_CARRY
	var turn: float = _finish["turn"]
	var into := minf(gone - FINISH_CARRY, FINISH_TURN)
	var steps := 8
	for i: int in steps:
		var u := (float(i) + 0.5) / steps * into / FINISH_TURN
		at += carry.rotated(turn * u) * (into / steps)
	var ahead := carry.rotated(turn * clampf(into / FINISH_TURN, 0.0, 1.0))
	if gone > FINISH_CARRY + FINISH_TURN:
		at += ahead * (gone - FINISH_CARRY - FINISH_TURN)
	return [at, ahead]


## How far (m) he has gone from the plate at play time t: the walk's recording, and the jog he
## crossed it at run off over the first moment.
func _finish_gone(t: float) -> float:
	var lib := GestureMotion.shared()
	var clip: JointClip = lib.clips[&"high_five_walk"]
	var after := maxf(t - float(_finish["home"]), 0.0)
	var loop: float = _finish["loop"]
	var end: Vector3 = clip.sample(loop).get(&"Root", Vector3.ZERO)
	var whole := Vector2(end.x, end.z).length()
	var part: Vector3 = clip.sample(fmod(after, loop)).get(&"Root", Vector3.ZERO)
	var gone := floorf(after / loop) * whole + Vector2(part.x, part.z).length()
	return gone + 2.5 * FINISH_EASE * (1.0 - exp(-after / FINISH_EASE))


## The batter from the plate on, through the finish. False before he gets there or without one.
func _hr_finish_batter(t: float) -> bool:
	var plan := _finish_plan()
	if plan.is_empty() or t < float(plan["home"]):
		return false
	var lib := GestureMotion.shared()
	var loop: float = plan["loop"]
	var after := t - float(plan["home"])
	# Each loop of the walk the hand of the man it meets on (the first beside his carry past the
	# plate, the rest on the other side of his way back).
	var meets: Array = plan["greeters"]
	var clip: JointClip = lib.clips[(meets[mini(int(after / loop), meets.size() - 1)] as Dictionary)["clip"]]
	var walk := _finish_path(t)
	var at: Vector2 = walk[0]
	var ahead: Vector2 = walk[1]
	batter.scale.x = 1.0
	batter.position = Field.to_world(Vector3(at.x, at.y, 0.0))
	# (Turned at a man's pace: his trot had him facing on past the plate, and he swung round
	# three-quarters of a right angle in a frame as he got there.)
	_turn(batter, _yaw_toward(Vector2.ZERO, ahead), QUICK_TURN)
	batter.frame_time = _frame_time
	var frame := clip.sample(fmod(after, loop))
	# (Run in place: the path carries him.)
	frame[&"Root"] = Vector3.ZERO
	batter.apply_joints(frame, clip)
	for g: Dictionary in plan["greeters"]:
		var w := _five_weight(g, t)
		if w > 0.0:
			_five_meet(batter, frame, clip, _five_hand(g), _five_point(g, t), w)
	var doing := StringName("finish_%d" % int(after / loop))
	if _doing.get(batter, &"") != doing:
		batter.ease_from_shown(FINISH_EASE if after < loop else 0.2)
		_doing[batter] = doing
	batter.ease_step(_frame_time)
	return true


## The high five: the two hands up to one point between the two men, over their heads, for
## FIVE_HOLD s either side of its moment (each recording's hand went up toward a partner of
## its own and the two hands passed each other in the air; the walking recording also faced
## the wrong way, so that he went along crabwise — the user, 2026-12-05: "홈런 치고 선수들과
## 하는 세레모니도 아예 이상해").
const FIVE_HOLD := 0.3
const FIVE_HEIGHT := 1.8
const FIVE_PASSES := 4


func _five_weight(g: Dictionary, t: float) -> float:
	var off := absf(t - float(g["five"]))
	if off >= FIVE_HOLD:
		return 0.0
	return smoothstep(0.0, 1.0, 1.0 - off / FIVE_HOLD)


## The hand both raise: the one on the side they pass each other on.
func _five_hand(g: Dictionary) -> StringName:
	return &"RightHand" if bool(g.get("on_right", true)) else &"LeftHand"


## Where the two hands meet (world): halfway between the batter now and the man at g's place.
func _five_point(g: Dictionary, t: float) -> Vector3:
	var b: Vector2 = _finish_path(t)[0]
	var m := b.lerp(g["spot"], 0.5)
	return Field.to_world(Vector3(m.x, m.y, FIVE_HEIGHT))


## Takes `hand` of a figure posed from `frame` to `meet` (world), weight 0..1 of the way.
static func _five_meet(p: Puppet, frame: Dictionary[StringName, Vector3], clip: JointClip, hand: StringName, meet: Vector3, weight: float) -> void:
	var model := p as SkinnedPuppet
	if model == null or weight <= 0.0:
		return
	var moved := frame.duplicate()
	var tip := StringName(String(hand) + "Tip")
	var elbow := StringName(String(hand).replace("Hand", "LowerArm"))
	for i: int in FIVE_PASSES:
		var miss := (p.to_local(meet) - model.ball_spot(hand)) * weight
		if miss.length() < 0.01:
			break
		moved[hand] = (moved[hand] as Vector3) + miss
		if moved.has(tip):
			moved[tip] = (moved[tip] as Vector3) + miss
		if moved.has(elbow):
			moved[elbow] = (moved[elbow] as Vector3) + miss * 0.5
		p.apply_joints(moved, clip)


## A man who scored ahead of him: once in, to his place along the way and waiting there, his
## hand up for the batter's. False until he is in, or without a finish.
func _hr_finish_greeter(p: Puppet, key: String, t: float) -> bool:
	var plan := _finish_plan()
	if plan.is_empty():
		return false
	for g: Dictionary in plan["greeters"]:
		if g["key"] == key and t >= float(g["in"]):
			_greet(p, g, t)
			return true
	return false


## The next batter, from the on-deck circle to wait by the plate (his bat put down).
func _hr_finish_on_deck(t: float) -> void:
	var plan := _finish_plan()
	if plan.is_empty() or on_deck == null:
		return
	var g: Dictionary = (plan["greeters"] as Array)[-1]
	if t < float(g["in"]):
		return
	on_deck.show_bat = false
	_greet(on_deck, g, t)


## The next batter back in his circle once the finish is over (left by the plate where it had
## taken him, he stood beside the batter through the replay of the swing: game_film, 2026-12-05).
func _deck_back() -> void:
	if on_deck == null or not _finish.has("greeters"):
		return
	var g: Dictionary = (_finish["greeters"] as Array)[-1]
	var from: Vector2 = g["from"]
	on_deck.position = Field.to_world(Vector3(from.x, from.y, 0.0))
	on_deck.rotation.y = float(_finish.get("deck_yaw", on_deck.rotation.y))
	on_deck.show_bat = true
	on_deck.reset_motion()
	on_deck.apply(PuppetClips.stance())
	_doing.erase(on_deck)
	# And the catcher behind the plate again (walked off out of the finish's way).
	if _finish.has("catcher_from") and fielders.has(Position.Kind.C):
		var c := fielders[Position.Kind.C]
		c.position = Field.to_world(Vector3(0.0, -1.15, 0.0))
		c.rotation.y = 0.0
		c.reset_motion()
		c.apply(catcher_stance(false))
		_doing.erase(c)


## A man waiting for the batter at g's spot: walking there from g's "from" (from g's "in"), then
## standing, his hand up to the batter's at g's moment.
const GREET_WALK := 1.6
## How far behind the batter (s of his way) a man who has given him a high five follows, and how
## long he takes to fall in.
const FOLLOW_LAG := 0.9
const FOLLOW_GAP := 0.6
## How far to the side of the batter's way they follow (m): nearer it than the men still waiting
## for him stand (GREET_SIDE), so as not to walk through them.
const FOLLOW_SIDE := 0.3
const FOLLOW_EASE := 0.8


func _greet(p: Puppet, g: Dictionary, t: float) -> void:
	var lib := GestureMotion.shared()
	var spot: Vector2 = g["spot"]
	var from: Vector2 = g["from"]
	var face: Vector2 = g["face"]
	p.frame_time = _frame_time
	var walk_time := spot.distance_to(from) / GREET_WALK
	var came: float = g["in"]
	if t < came + walk_time:
		var at := from.lerp(spot, clampf((t - came) / maxf(walk_time, 0.01), 0.0, 1.0))
		p.position = Field.to_world(Vector3(at.x, at.y, 0.0))
		_turn(p, _yaw_toward(from, spot))
		if not move_recorded(p, at):
			p.apply(PuppetClips.run_at(_stride(p, GREET_WALK), 0.3))
		if _doing.get(p, &"") != &"walk_in":
			p.ease_from_shown(POSE_EASE)
			_doing[p] = &"walk_in"
		p.ease_step(_frame_time)
		return
	var five: float = g["five"]
	# Once his hand has met the batter's, he goes along with him toward the dugout, a step
	# behind and to the side (he had stood where he was to the end).
	var follow_from := five + FIVE_HOLD + 0.1
	if t > follow_from:
		# (The last he met nearest him, the first furthest back, each FOLLOW_GAP behind the next,
		# in the order he passed them: the first met, nearest, had walked through the second, and
		# both through the next batter waiting further on — game view, 2026-12-06.)
		var later := (_finish["greeters"] as Array).size() - 1 - int(g.get("index", 0))
		var lag := FOLLOW_LAG + FOLLOW_GAP * float(later)
		# (Not where the batter was before they were level, nor on his way round the turn:
		# following that, a man met on the way back first walked back the way the batter had
		# come, and the man who met him past the plate shuffled back and forth after him. He
		# waits till the batter is that far on from him.)
		var behind := maxf(t - lag, maxf(float(g.get("level", five)), float(_finish["turned"])))
		var ahead_now: Vector2 = _finish_path(behind)[1]
		# (On the stands' side of his way.)
		var beside := Vector2(ahead_now.y, -ahead_now.x)
		if beside.y > 0.0:
			beside = -beside
		var with_him: Vector2 = (_finish_path(behind)[0] as Vector2) + beside * FOLLOW_SIDE
		var at := spot.lerp(with_him, smoothstep(follow_from, follow_from + FOLLOW_EASE, t))
		p.position = Field.to_world(Vector3(at.x, at.y, 0.0))
		_turn(p, _yaw_toward(Vector2.ZERO, ahead_now))
		if not move_recorded(p, at):
			p.apply(PuppetClips.run_at(_stride(p, GREET_WALK), 0.3))
		if _doing.get(p, &"") != &"follow":
			p.ease_from_shown(POSE_EASE)
			_doing[p] = &"follow"
		p.ease_step(_frame_time)
		return
	p.position = Field.to_world(Vector3(spot.x, spot.y, 0.0))
	_turn(p, _yaw_toward(Vector2.ZERO, face))
	var stand := lib.frame(stand_clip(), t + float(absi(p.get_instance_id()) % 97) * 0.05)
	var clip: JointClip = lib.clips[g["clip"]]
	var mark := clip.event(&"five")
	var doing := &"wait"
	if t > five - GREET_CLAP and t <= five - 0.55 and lib.has(&"cheer_clap"):
		# Clapping as he comes in: the recording's arms and trunk over his standing legs.
		var clap: JointClip = lib.clips[&"cheer_clap"]
		var hands := clap.sample(fmod(t - (five - GREET_CLAP), clap.duration))
		hands[&"Root"] = Vector3.ZERO
		p.apply_joints(legs_under(hands, stand), clap)
		doing = &"clap"
	elif absf(t - five) < 0.55:
		# His hand up to the batter's: the recording's arms and trunk over his standing legs,
		# the hand taken to where the batter's meets it.
		var upper := clip.sample(mark + (t - five))
		upper[&"Root"] = Vector3.ZERO
		var both := legs_under(upper, stand)
		p.apply_joints(both, clip)
		_five_meet(p, both, clip, _five_hand(g), _five_point(g, t), _five_weight(g, t))
		doing = &"five"
	else:
		p.apply_joints(stand, lib.clips[stand_clip()])
	if _doing.get(p, &"") != doing:
		p.ease_from_shown(0.25)
		_doing[p] = doing
	p.ease_step(_frame_time)


## A man standing and waiting: CMU 124_12's still stretch (stand_still: his feet planted, his
## weight and arms easing), else 141_20 (stand_wait), in which he shifted his feet up to 30-47 cm
## and lifted them, so that a man waiting on the mound or for a high five stepped about on the
## spot (the user, 2026-12-05: "선수 교체에서 선수들 모션도 다 이상해", "홈런 치고 선수들과
## 하는 세레모니도 아예 이상해").
static func stand_clip() -> StringName:
	var lib := GestureMotion.shared()
	return &"stand_still" if lib != null and lib.has(&"stand_still") else &"stand_wait"


## The catcher out of the way of the men at the plate: off toward the mound as the batter comes
## home, then stood watching the field (he stood by the plate in the middle of them). False when
## it is not time.
const CATCHER_OFF_BEFORE := 1.6
const CATCHER_OFF_TO := Vector2(-1.8, -4.0)
## With men scoring ahead of the batter, this long (s) before the first of them is in: they walk
## from the plate to their places behind it, and one went through the catcher still crouched
## there (play_audit overlap, 2026-12-06).
const OFF_BEFORE_RUNNER := 1.0


## When the catcher and the umpire set off out of the way (play seconds).
func _off_from(plan: Dictionary) -> float:
	var from_t := float(plan["home"]) - CATCHER_OFF_BEFORE
	for g: Dictionary in plan["greeters"]:
		if g["key"] != "":
			from_t = minf(from_t, float(g["in"]) - OFF_BEFORE_RUNNER)
	return from_t


func _hr_finish_catcher(t: float) -> bool:
	var plan := _finish_plan()
	if plan.is_empty() or not fielders.has(Position.Kind.C):
		return false
	var from_t := _off_from(plan)
	if t < from_t:
		return false
	var c := fielders[Position.Kind.C]
	if not _finish.has("catcher_from"):
		var was := Field.to_field(c.global_position)
		_finish["catcher_from"] = Vector2(was.x, was.y)
	var from: Vector2 = _finish["catcher_from"]
	# Back behind the plate on the third-base side, by the backstop: the batter's carry past the
	# plate and the man who meets him there are on the first-base side behind it, his way to
	# either dugout in front of the spot. (Toward the mound he walked into the finish's camera, in
	# front of the plate; 3.2 m to the side of it he stood among the batter and the man meeting
	# him.)
	var off_to := CATCHER_OFF_TO
	var length := from.distance_to(off_to)
	var gone := FieldScenes.walked(t - from_t, length, 1.2)
	var at: Vector2 = FieldScenes.along([from, off_to] as Array[Vector2], gone)[0]
	var moving := gone < length - 0.01
	c.position = Field.to_world(Vector3(at.x, at.y, 0.0))
	_turn(c, _yaw_toward(at, off_to if moving else Vector2(0.0, Field.RUBBER_Y)), TURN_RATE if moving else FieldScenes.LOOK_TURN)
	c.frame_time = _frame_time
	var doing := &"walk_off"
	if not (moving and move_recorded(c, at)):
		var lib := GestureMotion.shared()
		if lib != null and lib.has(stand_clip()):
			c.apply_joints(lib.frame(stand_clip(), t), lib.clips[stand_clip()])
		else:
			c.apply(PuppetClips.standing())
		doing = &"stand_off"
	if _doing.get(c, &"") != doing:
		c.ease_from_shown(POSE_EASE)
		_doing[c] = doing
	c.ease_step(_frame_time)
	return true


## The plate umpire out of the way of the men at the plate as the catcher is (he stood behind
## it while the batter's team-mates met him and went by him to the dugout, one of them waiting
## half a metre from him: the user, 2026-12-06, "홈런치고 세레모니도 살짝 이상해"): back toward
## the backstop on the first-base side, clear of the man who meets the batter past the plate.
## False when it is not time.
const UMPIRE_OFF_TO := Vector2(1.4, -5.4)


func _hr_finish_umpire(t: float) -> bool:
	var plan := _finish_plan()
	if plan.is_empty() or umpire == null:
		return false
	var from_t := _off_from(plan)
	if t < from_t:
		return false
	if not _finish.has("umpire_from"):
		var was := Field.to_field(umpire.global_position)
		_finish["umpire_from"] = Vector2(was.x, was.y)
	var from: Vector2 = _finish["umpire_from"]
	var length := from.distance_to(UMPIRE_OFF_TO)
	var gone := FieldScenes.walked(t - from_t, length, 1.2)
	var at: Vector2 = FieldScenes.along([from, UMPIRE_OFF_TO] as Array[Vector2], gone)[0]
	var moving := gone < length - 0.01
	umpire.position = Field.to_world(Vector3(at.x, at.y, 0.0))
	# Walking off, then turned to watch them at the plate.
	_turn(umpire, _yaw_toward(at, UMPIRE_OFF_TO if moving else Vector2(1.0, -1.0)), TURN_RATE if moving else FieldScenes.LOOK_TURN)
	umpire.frame_time = _frame_time
	var doing := &"walk_off"
	if not (moving and move_recorded(umpire, at)):
		var lib := GestureMotion.shared()
		if lib != null and lib.has(stand_clip()):
			umpire.apply_joints(lib.frame(stand_clip(), t + 0.7), lib.clips[stand_clip()])
		else:
			umpire.apply(PuppetClips.standing())
		doing = &"stand_off"
	if _doing.get(umpire, &"") != doing:
		umpire.ease_from_shown(POSE_EASE)
		_doing[umpire] = doing
	umpire.ease_step(_frame_time)
	return true


## When the finish is over (play seconds), or -1 without one.
func _hr_finish_end() -> float:
	var plan := _finish_plan()
	return float(plan["end"]) if not plan.is_empty() else -1.0


## The picture through the finish, from the last piece of the trot on: from the field side of
## his way off, far enough back for the plate and the men waiting, going with him. False
## before then.
func _hr_finish_camera(delta: float) -> bool:
	var plan := _finish_plan()
	if plan.is_empty() or _play_time < float(plan["home"]) - FINISH_SHOWN_BEFORE:
		return false
	var walk := _finish_path(_play_time)
	var at: Vector2 = walk[0]
	var toward: Vector2 = plan["toward"]
	# On him and the next man waiting for him, close enough for the hands.
	var next: Vector2 = at + toward * 1.5
	for g: Dictionary in plan["greeters"]:
		if float(g["five"]) >= _play_time - 0.3:
			next = g["spot"]
			break
	var middle := at.lerp(next, 0.5)
	# From in front of the plate on the first-base side: he comes in from third on the far side
	# of the picture (from the field side of his way he ran past the lens).
	var eye := middle + FINISH_EYE.normalized() * 6.0
	var look := Vector3(middle.x, middle.y, 1.1)
	var first := not _close or not _finish.has("seen")
	_finish["seen"] = true
	_close = true
	_follow_target = look if first else _follow_target.lerp(look, clampf(delta * 4.0, 0.0, 1.0))
	# (A little above them: from 1.7 m the boards along the backstop ran behind their chests and
	# shoulders; from here the men are on the dirt round the plate — ui2.md, 2026-12-06.)
	var want := Field.to_world(Vector3(eye.x, eye.y, FINISH_EYE_HEIGHT))
	camera.position = want if first else camera.position.lerp(want, clampf(delta * 3.0, 0.0, 1.0))
	camera.fov = 40.0
	camera.look_at(Field.to_world(_follow_target))
	return true


## The finish's picture comes on this long (s) before he reaches the plate, from this way off
## the men in it.
const FINISH_SHOWN_BEFORE := 2.2
const FINISH_EYE := Vector2(0.55, 0.83)
const FINISH_EYE_HEIGHT := 2.9


## The pieces of the trot shown (play seconds): on from the ball going out until just past
## first, then into and round second, round third, and home.
func _trot_windows() -> Array[Vector2]:
	var key := "R:%s" % _batter_at_start
	var at: Array[float] = [0.0, -1.0, -1.0, -1.0, -1.0]
	for b: int in [1, 2, 3, 4]:
		at[b] = _arrival(_play.timeline, key, b)
	var start := _ball_out_time() + HR_TROT_AFTER
	var wanted: Array[Vector2] = [Vector2(start, at[1] + 1.2), Vector2(at[2] - 1.5, at[2] + 1.0), Vector2(at[3] - 1.5, at[3] + 1.2), Vector2(at[4] - 2.5, INF)]
	var out: Array[Vector2] = []
	for w: Vector2 in wanted:
		if w.x < 0.0 and w.y < INF:
			continue
		var from := maxf(w.x, start if out.is_empty() else out[-1].y)
		if from >= w.y:
			continue
		if not out.is_empty() and from <= out[-1].y + 0.3:
			out[-1].y = w.y
		else:
			out.append(Vector2(from, w.y))
	return out


## Play time on to the next piece of the trot when this one is over: a cut.
func _trot_next_piece() -> void:
	for w: Vector2 in _trot_windows():
		if _play_time < w.x:
			_play_time = w.x
			_close = false
			trot_cuts += 1
			return
		if _play_time <= w.y:
			return


## The ball is out and he is on his way round (the play still showing).
func hr_trot_on() -> bool:
	if _play == null or _play.foul or _play.result != PaResult.Kind.HOME_RUN or _play_time < 0.0 or _running:
		return false
	return _play_time > _ball_out_time() + HR_TROT_AFTER and _batter_at_start != ""


func _ball_out_time() -> float:
	var ball: PackedVector4Array = _play.timeline.tracks.get("ball", PackedVector4Array())
	return ball[ball.size() - 1].x if not ball.is_empty() else 4.0


## Beside him on the outside of the diamond, 7 m off and a little above, looking at him.
func _hr_trot_camera(delta: float) -> void:
	var key := "R:%s" % _batter_at_start
	var him := _play.timeline.position(key, _play_time)
	var flat := Vector2(him.x, him.y)
	var middle := Vector2(0.0, Field.BASE_DISTANCE * 0.7071)
	var out := (flat - middle).normalized() if flat.distance_to(middle) > 1.0 else Vector2(0.0, -1.0)
	var ahead := _play.timeline.position(key, _play_time + 0.4)
	var going := Vector2(ahead.x, ahead.y) - flat
	# From inside the diamond, looking out at him with the stands behind him: from outside the
	# base path the camera stood in foul ground where the base umpire and the coach stand, and
	# the umpire at third filled the front of the picture as he went by (game_film, 2026-12-05).
	var side := -out * 7.0 + (going.normalized() * 3.0 if going.length() > 0.05 else Vector2.ZERO)
	var eye := Vector3(flat.x + side.x, flat.y + side.y, 2.2)
	var look := Vector3(him.x, him.y, 1.15)
	var first := not _close
	_close = true
	_follow_target = look if first else _follow_target.lerp(look, clampf(delta * 6.0, 0.0, 1.0))
	camera.position = Field.to_world(eye) if first else camera.position.lerp(Field.to_world(eye), clampf(delta * 4.0, 0.0, 1.0))
	camera.fov = 40.0
	camera.look_at(Field.to_world(_follow_target))


## The person's own fielder's view: through his eyes ("eyes": he himself is not drawn, the
## glove's marks are on the screen), or from just behind his shoulder ("shoulder"). He looks
## at the ball, and a little toward where it is coming down while that is far off, so that the
## ground he has to cover is in the picture. W A S D move him as the picture lies.
const EYE_HEIGHT := 1.66
var _view_dir := Vector3.ZERO
var _view_height := EYE_HEIGHT
var _view_of: Puppet


func _fielder_view(ball: Vector3, delta: float) -> void:
	var eyes := Settings.fielding_view == "eyes"
	var own := Vector2(_manual.pos.x, _manual.pos.y)
	var going := landing_point if landing_known and _play_time < landing_time else Vector3(ball.x, ball.y, 0.0)
	var down := _manual.diving(_play_time)
	_view_height = lerpf(_view_height, 0.7 if down else EYE_HEIGHT, clampf(delta * 9.0, 0.0, 1.0))
	var head := Vector3(own.x, own.y, _view_height)
	# Mostly where it comes down, a little toward the ball: the ground he has to cover stays in
	# the picture (looking up after a high fly, it was all sky and stands); a ball above the
	# picture is shown by its marker at the edge (PlayOverlay).
	var look := Vector3(going.x, going.y, 0.0).lerp(ball, 0.35)
	var to := look - head
	var flat := Vector2(to.x, to.y)
	# Right at him (or straight overhead) there is no telling which way to face: he keeps
	# looking the way he was.
	var want := _view_dir
	if flat.length() > 0.6 or _view_dir == Vector3.ZERO:
		var tilt := clampf(atan2(to.z, maxf(flat.length(), 0.6)), deg_to_rad(-40.0), deg_to_rad(20.0))
		var ahead := flat.normalized() if flat.length() > 0.01 else Vector2(0.0, -1.0)
		want = Vector3(ahead.x * cos(tilt), ahead.y * cos(tilt), sin(tilt))
	var first := not _close or _cut or _view_dir == Vector3.ZERO
	_view_dir = want if first else _view_dir.slerp(want, clampf(delta * 7.0, 0.0, 1.0)).normalized()
	_close = true
	_cut = false
	var ahead_flat := Vector2(_view_dir.x, _view_dir.y).normalized()
	var eye := head + Vector3(ahead_flat.x, ahead_flat.y, 0.0) * 0.12
	if not eyes:
		eye = head - Vector3(ahead_flat.x, ahead_flat.y, 0.0) * 2.4 + Vector3(0.0, 0.0, 0.45)
	# Through his eyes he is not drawn himself (the camera is inside his head).
	var figure: Puppet = fielders.get(_manual.kind)
	if _view_of != null and _view_of != figure:
		_view_of.visible = true
	_view_of = figure if eyes else null
	if figure != null:
		figure.visible = not eyes
	camera.position = Field.to_world(eye)
	camera.fov = 72.0 if eyes else 60.0
	camera.look_at(Field.to_world(eye + _view_dir * 10.0))


## Out of the fielder's view: he is drawn again.
func _leave_fielder_view() -> void:
	if _view_of != null:
		_view_of.visible = true
		_view_of = null
	_view_dir = Vector3.ZERO
	_view_height = EYE_HEIGHT


## The close camera on a chance stands this far (m) from the spot.
const CHANCE_CAMERA_DISTANCE := 9.5


func ctx_field() -> AnalyticField:
	return resolver.field if resolver != null else null


## The camera stands at least this far (m) behind the middle of a play the player fields
## himself (further when he is far from the ball).
const MANUAL_CAMERA_BACK := 18.0


## The camera of a highlight: beside the plate, on the bat and the ball, turning after the
## ball as it leaves; or a few metres in from the fielder going for the ball, on him.
## Beside a bag, square to the runner's path on its outer side and a little back toward where
## he comes from, low: the glove taking the ball on the bag and his foot (or hand) coming in,
## both in the picture, as a broadcast's shot of a play at a base. [eye, look, fov] in field
## coordinates; `key` the runner's track ("" for none).
func _bag_view(base: int, key: String) -> Array:
	var bag := PlaySim.base_xy(base)
	var before := PlaySim.base_xy(base - 1) if base > 1 else Vector2.ZERO
	var path := (bag - before).normalized()
	var side := Vector2(-path.y, path.x)
	var middle := Vector2(0.0, Field.BASE_DIAGONAL)
	if side.dot(bag - middle) < 0.0:
		side = -side
	var stand := bag + side * 5.2 - path * 2.2
	var runner := _play.timeline.position(key, _play_time) if key != "" and _play.timeline.tracks.has(key) else Vector3(bag.x, bag.y, 0.0)
	# On the bag, leaning toward him while he is still on his way.
	var toward := clampf(Vector2(runner.x, runner.y).distance_to(bag) / 8.0, 0.0, 1.0) * 0.35
	# (Aimed a little over the bag, so the play is in the lower part of the picture and the call
	# drawn over the middle leaves it clear.)
	return [Vector3(stand.x, stand.y, 1.25), Vector3(bag.x, bag.y, 1.05).lerp(Vector3(runner.x, runner.y, 1.2), toward), 38.0]


## A steal's or a pickoff's play at its bag: the bag ("base"), the runner's track ("key"), the
## throw to it (leaving the hand "thrown" from "from_xy", there "arrive") and when the thrower
## caught the ball ("caught": the pitch in the catcher's mitt; 0 for a play that opens with it
## there, or a pickoff). {} for none (a loose ball).
func _running_bag_shot() -> Dictionary:
	if not _running or _play == null or _play.calls.is_empty():
		return {}
	var call: PlayCall = _play.calls[0]
	var bag := PlaySim.base_xy(call.base)
	var throw_to: PackedVector4Array = PackedVector4Array()
	for th: PackedVector4Array in _play.timeline.throws:
		if Vector2(th[1].y, th[1].z).distance_to(bag) < 3.0 and th[0].x <= call.time and (throw_to.is_empty() or th[0].x > throw_to[0].x):
			throw_to = th
	if throw_to.is_empty():
		return {}
	var from_xy := Vector2(throw_to[0].y, throw_to[0].z)
	var caught := 0.0
	for th: PackedVector4Array in _play.timeline.throws:
		if th[1].x <= throw_to[0].x and Vector2(th[1].y, th[1].z).distance_to(from_xy) < 2.5:
			caught = maxf(caught, th[1].x)
	var key := ""
	var nearest := INF
	for k: String in _play.timeline.tracks:
		if k.begins_with("R:"):
			var at := _play.timeline.position(k, call.time)
			var d := Vector2(at.x, at.y).distance_to(bag)
			if d < nearest:
				nearest = d
				key = k
	return {"base": call.base, "key": key, "thrown": throw_to[0].x, "arrive": throw_to[1].x, "from_xy": from_xy, "caught": caught}


## The contact cut's camera height (m): heads below the backstop's boards from here.
const CONTACT_EYE_HEIGHT := 2.5


## The picture of a steal's or a pickoff's throw: high behind the plate, from wide on the
## thrower to close on the bag as the ball gets there.
const TRACK_EYE := Vector3(0.0, -16.0, 9.0)
const TRACK_FOV_WIDE := 24.0
const TRACK_FOV_TIGHT := 8.0


func _close_camera(h: PlayHighlight, ball: Vector3, delta: float) -> void:
	var cut := not _close or _cut
	_close = true
	_cut = false
	var eye := Vector3.ZERO
	var look := Vector3.ZERO
	var fov := 26.0
	if h.kind == PlayHighlight.Kind.CLOSE_PLAY:
		var view := _bag_view(h.base, h.key)
		eye = view[0]
		look = view[1]
		fov = view[2]
	elif h.kind == PlayHighlight.Kind.CONTACT:
		# From the open side, in front of the batter: his chest, the bat and the ball.
		var hit := _play.timeline.position("ball", 0.0)
		var side := -signf(Field.to_field(batter.global_position).x)
		if side == 0.0:
			side = 1.0
		# (Above the boards along the backstop, 0.15 to 1.1 m: from 1.35 m the sponsors' letters ran
		# behind the batter's chin, the catcher's mask and the umpire's head (ui2.md, 2026-12-06).
		# From here every head is below them, on the dirt round the plate.)
		eye = Vector3(side * 2.9, 3.3, CONTACT_EYE_HEIGHT)
		# On him through the swing: the ball leaves the picture on its own (the camera went
		# after it into the sky and he was gone from the shot). The play's camera picks the
		# ball up when the slow part ends.
		var after := smoothstep(0.02, h.until, _play_time)
		var at_contact := Vector3(hit.x - side * 0.25, hit.y, hit.z + 0.1)
		look = at_contact.lerp(Vector3(ball.x, ball.y, minf(ball.z, at_contact.z + 0.6)), after * 0.25)
		fov = lerpf(27.0, 31.0, after)
	else:
		# From the side of the ball's path, a little toward the plate, at about his height,
		# on the spot where he gets to it (or does not): he comes into it and the ball comes
		# across it. (Between him and the plate, the ball came at the camera, through it, and
		# the camera turned after it away from him.)
		var spot := Vector2(h.at.x, h.at.y)
		var before := _play.timeline.position("ball", maxf(h.until - PlayHighlight.CHANCE_AFTER - 0.25, 0.0))
		var coming := spot - Vector2(before.x, before.y)
		if coming.length() < 0.5:
			coming = spot
		coming = coming.normalized()
		var side := Vector2(-coming.y, coming.x)
		var home := -spot.normalized() if spot.length() > 1.0 else Vector2(0.0, -1.0)
		if side.dot(home) < 0.0:
			side = -side
		var from_dir := (side * 0.85 + home * 0.45).normalized()
		# Further off when he comes from far away, so that he is in it from the start.
		var man_then := _play.timeline.position(h.key, h.from)
		var away := maxf(CHANCE_CAMERA_DISTANCE, spot.distance_to(Vector2(man_then.x, man_then.y)) * 1.4 + 4.0)
		var stand := spot + from_dir * away
		if ctx_field() != null and stand.length() > 1.0:
			var edge := ctx_field().boundary_distance(rad_to_deg(atan2(stand.x, stand.y))) - 1.5
			if stand.length() > edge:
				stand = stand.normalized() * edge
		eye = Vector3(stand.x, stand.y, 1.6)
		var man := _play.timeline.position(h.key, _play_time)
		var aim := Vector3(spot.x, spot.y, clampf(h.at.z, 0.6, 1.8))
		# Between him and the spot: both are in the picture as he comes into it.
		look = aim.lerp(Vector3(man.x, man.y, 1.0), 0.5)
		fov = 34.0
	_follow_target = look if cut else _follow_target.lerp(look, clampf(delta * 9.0, 0.0, 1.0))
	camera.position = Field.to_world(eye)
	camera.fov = fov
	camera.look_at(Field.to_world(_follow_target))


func _show_ball() -> void:
	if _play_time >= 0.0 and _play != null:
		return
	# After a steal or a pickoff the ball is with the man who took the throw, off in the field,
	# until the next pitch (it was drawn hanging in the air in front of the batter, where the
	# catcher's mitt is in the batting camera's picture with the catcher left out of it).
	if _after_running and state == State.RESULT:
		ball_actor.visible = false
		return
	# A scene on the field has stood the pitcher aside (a pitching change): the ball was drawn
	# where his hidden figure's hand was, hanging over the mound.
	if not pitcher.visible and state in [State.PRE_PITCH, State.WINDUP]:
		ball_actor.visible = false
		return
	super._show_ball()
	# Once the catcher has it the ball is in his mitt, wherever he takes it; not drawn when he is
	# not (the batting camera stands where he crouches).
	if state == State.RESULT and _catcher_ball().is_finite() and not _in_the_dirt():
		if not catcher.visible:
			ball_actor.visible = false
			return
		ball_actor.show_at(Field.to_field(catcher.global_transform * catcher.glove_pocket()))


## (The batting camera is straight behind the plate for a batter of either hand.)
func _camera_preset() -> Array:
	return PITCH_CAMERA if human_pitches() else bat_camera()


# --- The broadcast's moments ---


## A broadcast moment that holds the game is skipped with Space, Enter or a click (before the
## keys mean anything else: in the manager's game Space pauses and Enter takes the at-bat).
## True when the event was used for that.
func skip_broadcast(event: InputEvent) -> bool:
	if not broadcast.holding() or pause_menu.visible or menu.visible:
		return false
	var key := event as InputEventKey
	var click := event as InputEventMouseButton
	if (key != null and key.pressed and not key.echo and key.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]) or (click != null and click.pressed):
		broadcast.skip()
		get_viewport().set_input_as_handled()
		return true
	return false


## The cards between plays (the inning, the batter, a new pitcher) are shown: not in the
## manager's quick game, whose board says all of it.
func _broadcast_between() -> bool:
	return broadcast.enabled


## A replay is shown after this play.
func _replay_wanted() -> bool:
	return true


## The batting side's runs, hits and men left on base so far.
func _half_numbers() -> Vector3i:
	var t := game.batting()
	return Vector3i(game.score[t], scorer.book.hits[t], scorer.book.left_on_base[t])


## Behind the loading screen: what the game would otherwise make the first time it needs it — the
## database of recorded running, the lettering of the broadcast's cards and of every man's name
## and number on his back — so that none of it holds a frame up (as released games warm their
## caches while loading).
func _warm_lettering() -> void:
	if DisplayServer.get_name() == "headless":
		return
	hud_warm_frames = 3
	var t0 := Time.get_ticks_msec()
	# The database of recorded running the fielders and runners are matched against: built the
	# first time a ball was put in play, it held that frame for two seconds.
	MotionMatcher.shared()
	print("match: motion matching ready in %d ms" % (Time.get_ticks_msec() - t0))
	# The clubs' emblems (their mascots read from disk the first time one was drawn: 65 ms).
	for side: int in 2:
		Emblem.mascot(club(side))
	BroadcastCards.warm_for(game)
	ScoreboardScreen.warm_for(game)
	for side: int in 2:
		var men: Array[Player] = []
		men.assign(game.teams[side].players.values())
		UniformArt.prewarm(_style_for(side), men, SkinnedPuppet.JERSEY_PPM)
	print("match: lettering warmed in %d ms" % (Time.get_ticks_msec() - t0))


## Before the first pitch: the park from the air with the match-up, the home starter on the
## mound, the visitors' order.
func _push_pregame() -> void:
	if not broadcast.enabled:
		return
	var data := {"park": stadium.name if stadium != null else "", "starter": game.teams[1].pitcher_id}
	if weather != null:
		data["weather"] = weather.describe((stadium if stadium != null else park.def).orientation_deg)
	for side: int in 2:
		data["record%d" % side] = _record_text(side)
	_warm_lettering()
	var seg := Broadcast.segment(Broadcast.Kind.PREGAME, data)
	var centre := Vector3(0.0, 45.0, 0.0)
	seg.shots = [
		# (Across the park from above the seats behind the plate, inside it: from the air outside,
		# the bare ground beyond the park showed — the user, 2026-12-04.)
		Broadcast.Shot.make(0.0, Vector3(-30.0, -16.0, 26.0), centre, 56.0, Vector3(28.0, -16.0, 26.0), centre, 52.0),
		Broadcast.Shot.make(4.5, Vector3(2.8, 12.6, 2.2), Vector3(0.0, Field.RUBBER_Y, 1.6), 28.0, Vector3(2.2, 13.4, 2.0), Vector3(0.0, Field.RUBBER_Y, 1.6), 22.0),
		Broadcast.Shot.make(7.5, Vector3(0.0, -34.0, 13.0), Vector3(0.0, 30.0, 2.0), 50.0, Vector3(0.0, -28.0, 11.0), Vector3(0.0, 30.0, 2.0), 46.0),
		Broadcast.Shot.make(14.5, Vector3(26.0, -26.0, 12.0), Vector3(0.0, 30.0, 2.0), 48.0, Vector3(20.0, -30.0, 11.0), Vector3(0.0, 30.0, 2.0), 46.0),
	]
	# Their faces drawn now, for the line-ups on the field (BroadcastCards._order).
	for side: int in 2:
		for slot: LineupSlot in game.teams[side].lineup:
			PortraitStudio.request(self, game.teams[side].player(slot.player_id), club(side), func(_t: Texture2D) -> void: pass)
		PortraitStudio.request(self, game.teams[side].player(game.teams[side].pitcher_id), club(side), func(_t: Texture2D) -> void: pass)
	broadcast.push(seg)


## The side whose win this was the title's last (the postseason's final round, the win its
## series needed), or −1: in a league's or a career's game, not an exhibition. Read from the
## series as the game began (_note_final): a league game's result goes to the season the
## moment it ends.
func _title_side() -> int:
	if game == null or not game.over or game.winner < 0 or _final_series.is_empty():
		return -1
	return game.winner if int(_final_series[game.winner]) + 1 >= int(_final_series[2]) else -1


## The final series as this game began: each side's wins and the wins needed, or [] outside a
## final. Taken at the game's first play, before anything of it reaches the season.
var _final_series: Array = []
var _final_round := ""
var _final_noted := false


func _note_final() -> void:
	if _final_noted or game == null:
		return
	_final_noted = true
	var s := _season()
	var g := _scheduled_game()
	if s == null or g == null:
		return
	var post := s.postseason_of(g)
	if post == null or post.current < post.format.size() - 1:
		return
	var series := post.series()
	if series == null:
		return
	var out: Array = []
	for side: int in 2:
		var id := game.teams[side].team_id
		out.append(series.high_wins if id == series.high else (series.low_wins if id == series.low else -99))
	out.append(series.wins_needed)
	_final_series = out
	_final_round = post.format[post.current].name


## Today's game of the league or the career this is, or null.
func _scheduled_game() -> ScheduledGame:
	if get("league_game") != null:
		return get("league_game") as ScheduledGame
	if self is CareerMatch and CareerSession.career_season != null:
		return CareerSession.career_season.club_game()
	return null


## A club's record this season ("12승 8패 1무"), or "" outside a season.
func _record_text(side: int) -> String:
	var s := _season()
	if s == null:
		return ""
	var d := s.division_of(game.teams[side].team_id)
	if d < 0:
		return ""
	var r := s.standings[d].row(game.teams[side].team_id)
	return "%d승 %d패 %d무" % [r.wins, r.losses, r.ties]


## The season this game belongs to (a league or career game), or null.
func _season() -> Season:
	if get("league_game") != null and LeagueSession.season != null:
		return LeagueSession.season
	if self is CareerMatch and CareerSession.season != null:
		return CareerSession.season
	return null


## The inning's card, with the half just over.
func _push_half() -> void:
	var data := {}
	var now := _half_numbers()
	if game.inning > 1 or not game.top:
		# The half just over was the other side's.
		var t := 1 - game.batting()
		var end := Vector3i(game.score[t], scorer.book.hits[t], scorer.book.left_on_base[t])
		var d := end - _half_start
		data["summary"] = "%d회%s  %s  ·  %d득점 · %d안타 · 잔루 %d" % [game.inning if not game.top else game.inning - 1, "초" if not game.top else "말", game.teams[t].short_name, d.x, d.y, d.z]
	_half_start = now
	# The last play's line has had its time; the card takes the screen.
	banner_time = 0.0
	var seg := Broadcast.segment(Broadcast.Kind.HALF, data)
	_halves_shown += 1
	if _halves_shown % 2 == 0 and park != null:
		# Every other change of sides, the cheering stage of the side coming in to bat (a KBO
		# broadcast's look at the cheerleaders between halves).
		seg.shots = [stage_shot(game.batting())]
	else:
		# The whole field from high inside the park behind the plate, drawing in (it started out
		# beyond the stands, over the empty ground outside the park: the user, 2026-12-04).
		seg.shots = [Broadcast.Shot.make(0.0, Vector3(0.0, -15.0, 21.0), Vector3(0.0, 45.0, 0.0), 54.0, Vector3(0.0, -10.0, 17.0), Vector3(0.0, 45.0, 0.0), 50.0)]
	broadcast.push(seg)


var _halves_shown := 0


## The park's scoreboard from high behind the plate (over the batter), closing in on it.
func board_shot() -> Broadcast.Shot:
	var board := park.scoreboard_at
	return Broadcast.Shot.make(0.0, Vector3(2.0, -12.0, 16.0), board, 12.0, Vector3(1.8, -11.0, 16.0), board, 9.0)


## A side's cheering stage from the field (field coordinates): the cheer leader and the
## cheerleaders on it, the fans in the club's colours behind them, the camera easing in.
func stage_shot(side: int) -> Broadcast.Shot:
	var at := Field.to_field(park.stage_spot(1.0 if side == GameState.HOME else -1.0))
	var home := -Vector2(at.x, at.y).normalized()
	var across := Vector2(home.y, -home.x)
	# (A little above the deck: the squad on its riser behind the leader shows over him.)
	var from := Vector3(at.x + home.x * 10.0 + across.x * 2.0, at.y + home.y * 10.0 + across.y * 2.0, at.z + 2.3)
	var to := Vector3(at.x - home.x * 1.2, at.y - home.y * 1.2, at.z + 1.7)
	var closer := Vector3(at.x + home.x * 8.0 + across.x * 1.6, at.y + home.y * 8.0 + across.y * 1.6, at.z + 2.2)
	return Broadcast.Shot.make(0.0, from, to, 34.0, closer, to, 31.0)


## The batter coming up and a new pitcher: their cards (a close-up that holds the game unless
## the player is the one batting). Not in the manager's quick games (_broadcast_between).
func _push_people(new_half: bool) -> void:
	if not _broadcast_between():
		return
	var f := game.fielding()
	if game.teams[f].pitcher_id != _seen_pitcher[f] and _seen_pitcher[f] != "" and not new_half:
		var seg := Broadcast.segment(Broadcast.Kind.PITCHER_CHANGE, {"id": game.teams[f].pitcher_id})
		# The manager out to the mound, the reliever in from the bullpen (FieldScenes.plan_change).
		if park != null and use_models:
			_rush_plan.clear()
			_field_scenes().plan_change(f, _seen_pitcher[f], game.teams[f].pitcher_id)
		if field_scenes != null and field_scenes.kind == &"change":
			seg.duration = FieldScenes.CHANGE_LENGTH
			seg.shots = field_scenes.change_shots()
		else:
			seg.shots = [Broadcast.Shot.make(0.0, Vector3(4.0, 12.5, 2.0), Vector3(0.0, Field.RUBBER_Y, 1.6), 28.0, Vector3(3.4, 13.2, 1.9), Vector3(0.0, Field.RUBBER_Y, 1.6), 24.0)]
		broadcast.push(seg)
	_seen_pitcher[f] = game.teams[f].pitcher_id
	if game.batter_id() != _seen_batter:
		var holds := not human_bats()
		if holds:
			banner_time = 0.0
		# The player's own man's first time up: the park's scoreboard introduces him, his song
		# starting (a KBO park's board between batters), before the duel's camera.
		if game.batter_id() == featured_batter() and not _board_intro_done and park != null and park.scoreboard != null:
			_board_intro_done = true
			var intro := Broadcast.segment(Broadcast.Kind.BOARD, {"id": game.batter_id()})
			intro.shots = [board_shot()]
			broadcast.push(intro)
		var seg := Broadcast.segment(Broadcast.Kind.BATTER, {"id": game.batter_id()}, holds)
		if holds:
			var bx := _box.x * (-1.0 if settings.bats_left else 1.0)
			seg.shots = [Broadcast.Shot.make(0.0, Vector3(bx + 1.4, 5.2, 1.6), Vector3(bx, 0.0, 1.4), 26.0, Vector3(bx + 1.2, 4.8, 1.6), Vector3(bx, 0.0, 1.45), 22.0)]
		broadcast.push(seg)
	_seen_batter = game.batter_id()


# --- Men coming out: a walk-off's mob at the plate, the benches clearing ---


## The extra figures for these (made the first time they are wanted, hidden otherwise).
var _rush: Array[Puppet] = []
## Each figure's part: [side, from, to (field), delay (s), role: &"hero", &"mob"].
var _rush_plan: Array = []
var _rush_shown := false
## Men out of a dugout for a walk-off; a side's for a bench-clearing.
const RUSH_MOB := 9
const RUSH_CLEAR := 7
## How fast they run out (m/s).
const RUSH_SPEED := 7.0


func _rush_figures(n: int) -> void:
	while _rush.size() < n:
		var p := _add_puppet(Vector3.ZERO, 0.0, Color.WHITE, Color.WHITE, true)
		p.visible = false
		_rush.append(p)


## A side's dugout (field coordinates): the home side's on the first-base side (KBO).
func _dugout(side: int) -> Vector3:
	var dug := park.dugout_span()
	var az := (dug.x + dug.y) * 0.5 * (1.0 if side == GameState.HOME else -1.0)
	return StadiumBuilder.at_az(az, park.collision.boundary_distance(az) - 1.5, 0.0)


## The men of a side who come out (his lineup and bench, their numbers on their backs).
func _men_of(side: int, n: int, skip: String) -> Array[Player]:
	var out: Array[Player] = []
	var t := game.teams[side]
	for id: String in t.players:
		if id != skip and out.size() < n and not t.removed.has(id):
			out.append(t.players[id])
	return out


func _dress_rush(fig: Puppet, side: int, p: Player) -> void:
	_dress(fig, _style_for(side), p.number, p.name, false)
	_set_body(fig, p, p.primary_position())
	_logo(fig, side)


## A walk-off: the hero at the plate, his side's men pouring out of the dugout around him.
func _plan_walk_off(hero_id: String) -> void:
	var side := GameState.HOME
	var men := _men_of(side, RUSH_MOB, hero_id)
	_rush_figures(men.size() + 1)
	_rush_plan.clear()
	var rng := Rng.new(hash("walkoff:%d" % seed_value))
	var plate := Vector3(0.0, 0.8, 0.0)
	var hero := game.teams[side].player(hero_id)
	if hero != null:
		_dress_rush(_rush[0], side, hero)
		_rush[0].show_glove = false
		_rush_plan.append([side, plate, plate, 0.0, &"hero"])
	var from := _dugout(side)
	# Round him but for the side the camera looks from (WALK_OFF's shot, from behind the plate
	# on the first-base side): ringed all round, the near ones' backs hid him.
	var open := (Vector2(9.0, -5.0) - Vector2(plate.x, plate.y)).angle()
	for i: int in men.size():
		var fig := _rush[_rush_plan.size()]
		_dress_rush(fig, side, men[i])
		# (Out of the dugout with their hands bare.)
		fig.show_glove = false
		var ang := open + WALK_OFF_GAP * 0.5 + (TAU - WALK_OFF_GAP) * (float(i) + rng.next_float() * 0.6) / men.size()
		var r := rng.next_range(0.9, 1.7)
		_rush_plan.append([side, from + Vector3(rng.next_range(-2.0, 2.0), rng.next_range(-1.5, 1.5), 0.0), plate + Vector3(cos(ang) * r, sin(ang) * r, 0.0), rng.next_range(0.0, 0.7), &"mob"])


## How excited the caster is for the last line (Commentary.mood_of).
var last_mood := &"calm"


## What each batter has done today, plate appearance by plate appearance, in the board's short
## words ("안타", "삼진", "볼넷").
var pa_results: Dictionary[String, PackedStringArray] = {}
## Each batter's plate appearances today as a broadcast lists them ("1회 삼진", "3회 우전 안타").
var pa_lines: Dictionary[String, PackedStringArray] = {}

## What the broadcast graphics (BroadcastHud) show of the last pitch and the last play, each
## stamped with `hud_clock` (game seconds, stopped while the game is paused) when it was made:
##   last_pitch   {at, speed (km/h), label, family, call ("볼", "스트라이크", "파울", "" in play),
##                 timing (a swing's judgment when the player swung, else &"")}
##   last_result  {at, text ("우전 안타"), runs, kind (PaResult.Kind, -1 for a steal …), side}
var hud_clock := 0.0
var last_pitch := {}
var last_result := {}


static func short_result(kind: PaResult.Kind) -> String:
	match kind:
		PaResult.Kind.SINGLE:
			return "안타"
		PaResult.Kind.DOUBLE:
			return "2루타"
		PaResult.Kind.TRIPLE:
			return "3루타"
		PaResult.Kind.HOME_RUN:
			return "홈런"
		PaResult.Kind.WALK:
			return "볼넷"
		PaResult.Kind.INTENTIONAL_WALK:
			return "고의4구"
		PaResult.Kind.HIT_BY_PITCH:
			return "사구"
		PaResult.Kind.STRIKEOUT:
			return "삼진"
		PaResult.Kind.DROPPED_THIRD_STRIKE:
			return "낫아웃"
		PaResult.Kind.GROUND_OUT:
			return "땅볼"
		PaResult.Kind.FLY_OUT, PaResult.Kind.POP_OUT:
			return "뜬공"
		PaResult.Kind.LINE_OUT:
			return "직선타"
		PaResult.Kind.DOUBLE_PLAY:
			return "병살"
		PaResult.Kind.TRIPLE_PLAY:
			return "삼중살"
		PaResult.Kind.SAC_FLY:
			return "희비"
		PaResult.Kind.SAC_BUNT:
			return "희번"
		PaResult.Kind.FIELDERS_CHOICE:
			return "야선"
		PaResult.Kind.REACHED_ON_ERROR:
			return "실책"
	return "-"


## The staged cutscenes on the field: the benches clearing, a man carried off (FieldScenes).
var field_scenes: FieldScenes


func _field_scenes() -> FieldScenes:
	if field_scenes == null:
		field_scenes = FieldScenes.new(self)
	return field_scenes


## The benches clear (FieldScenes.plan_brawl).
func _plan_bench_clear() -> void:
	_rush_plan.clear()
	_field_scenes().plan_brawl()


## A man hurt at the plate is carried off on a stretcher to an ambulance (FieldScenes).
func _plan_injury(hurt_id: String, side: int) -> void:
	_rush_plan.clear()
	_field_scenes().plan_medical(hurt_id, side)


func injury_shots() -> Array[Broadcast.Shot]:
	return _field_scenes().medical_shots()


func bench_clear_shots() -> Array[Broadcast.Shot]:
	return _field_scenes().brawl_shots()


## The figures at `t` seconds into their scene (or all hidden, t < 0).
func _show_rush(t: float) -> void:
	_rush_shown = t >= 0.0
	if field_scenes != null and field_scenes.kind != &"":
		field_scenes.show(t)
		return
	# The hero is one of the figures: the batter's own figure steps aside meanwhile.
	var hero_out: bool = t >= 0.0 and not _rush_plan.is_empty() and (_rush_plan[0] as Array)[4] == &"hero"
	batter.visible = not hero_out
	# The beaten catcher has walked off; the plate is theirs. (The plate umpire and the man on
	# deck, who had stood among them, the umpire crouched in his stance: walk-off film,
	# 2026-12-05; _late_scene_poses.)
	catcher.visible = not hero_out
	var lib := GestureMotion.shared()
	var recorded := lib != null and lib.has(&"cheer_big_jump") and lib.has(&"cheer_jump") and lib.has(&"cheer_clap") and lib.has(&"cheer_wave")
	for i: int in _rush.size():
		var fig := _rush[i]
		if t < 0.0 or i >= _rush_plan.size():
			fig.visible = false
			_rush_doing.erase(fig)
			continue
		var plan: Array = _rush_plan[i]
		var from: Vector3 = plan[1]
		var to: Vector3 = plan[2]
		var delay: float = plan[3]
		var role: StringName = plan[4]
		var flat := Vector2(to.x - from.x, to.y - from.y)
		var length := flat.length()
		# Out of the dugout at a run, slowing as he gets to them (FieldScenes.walked: he had come
		# in at a sprint and stopped dead).
		var gone := FieldScenes.walked(t - delay, length, RUSH_SPEED)
		var at := from.lerp(to, gone / length) if length > 0.01 else to
		var running := t >= delay and gone < length - 0.02
		var look := Vector2(to.x, to.y) + flat.normalized()
		var doing := &"stand"
		fig.visible = true
		if role == &"hero":
			look = Vector2(9.0, -5.0)
			doing = &"hero"
		elif running:
			doing = &"run"
		elif t >= delay:
			doing = MOB_CHEERS[i % MOB_CHEERS.size()]
			look = Vector2(0.0, 0.8)
		var lift := 0.0
		fig.position = Field.to_world(Vector3(at.x, at.y, 0.0))
		var yaw := _yaw_toward(Vector2(at.x, at.y), look)
		if doing == &"run" or not _rush_doing.has(fig):
			fig.rotation.y = yaw
		else:
			_turn(fig, yaw, 6.0)
		if doing == &"run" and move_recorded(fig, Vector2(at.x, at.y)):
			pass
		elif recorded:
			# Recorded: the hero's big jumps with his arms flung out (CMU 13_39), his mates hopping,
			# clapping and waving their arms (16_01, 80_43, 79_69), each on his own beat.
			var clip: StringName = &"cheer_big_jump" if doing == &"hero" else (doing if doing != &"run" and doing != &"stand" else stand_clip())
			fig.apply_joints(lib.frame(clip, t + float(i) * 0.83), lib.clips[clip])
		else:
			var pose := PuppetClips.standing()
			if doing == &"hero":
				lift = 0.22 * maxf(sin(t * 7.0), 0.0)
				pose = PuppetClips.fist_pump() if fmod(t, 0.9) < 0.5 else PuppetClips.hold(2.0, 0.5, 0.1)
			elif doing == &"run":
				pose = PuppetClips.run_at((t - delay) * 3.2, 1.0)
			elif doing != &"stand":
				var phase := t * 6.0 + float(i) * 1.3
				lift = 0.18 * maxf(sin(phase), 0.0)
				pose = PuppetClips.hold(1.95, 0.45, 0.15) if sin(phase * 0.5) > 0.0 else PuppetClips.fist_pump()
			fig.position = Field.to_world(Vector3(at.x, at.y, lift))
			fig.apply(pose)
		if _rush_doing.get(fig, &"") != doing:
			if _rush_doing.has(fig):
				fig.ease_from_shown(0.3)
			_rush_doing[fig] = doing
		fig.ease_step(_frame_time)


## The scenes' own poses for the game's figures, over the duel's posing of them this frame (the
## catcher's and the umpire's crouches, the man on deck).
func _late_scene_poses() -> void:
	if not _rush_shown:
		return
	if field_scenes != null and field_scenes.kind != &"":
		field_scenes.late(broadcast.time)
	elif broadcast.showing(Broadcast.Kind.WALK_OFF):
		umpire.visible = false
		on_deck.visible = false


## The walk-off mob's celebrations, recorded (tools/mocap/fix_gestures.py): most of them
## jumping.
const MOB_CHEERS: Array[StringName] = [&"cheer_jump", &"cheer_wave", &"cheer_big_jump", &"cheer_clap", &"cheer_jump"]
## The side of the hero the mob leaves open to the camera (radians).
const WALK_OFF_GAP := 1.9
## What each of the scene's figures is doing, for easing from one to the next.
var _rush_doing: Dictionary[Puppet, StringName] = {}


## The man the game is about (the career's own player): his first at-bat is introduced on the
## park's scoreboard. None in other games.
func featured_batter() -> String:
	return ""


## What a man's card says under his name: today, and his season when there is one.
func broadcast_lines(p: Player) -> PackedStringArray:
	var out := PackedStringArray()
	var s := _season()
	if p.is_pitcher() and game.teams[game.fielding()].player(p.id) != null and game.pitcher_id() == p.id:
		var today := scorer.book.pitch(p.id)
		out.append("오늘 %s이닝 %d실점" % [today.innings_text(), today.runs] if today.outs > 0 else (String(p.role()) + " · " + ("좌투" if p.throws == &"L" else "우투")))
		if s != null and s.book.pitching.has(p.id):
			var l: PitchingLine = s.book.pitching[p.id]
			out.append("시즌 %d승 %d패 · 평균자책점 %.2f" % [l.wins, l.losses, l.era()])
		return out
	out.append("오늘 " + BottomBar.today_batting(scorer.book.bat(p.id)))
	if s != null and s.book.batting.has(p.id):
		var b: BattingLine = s.book.batting[p.id]
		out.append("시즌 타율 %s · %d홈런 · %d타점" % [BattingLine.rate_text(b.average()), b.home_runs, b.rbi])
	return out


## A home run again, slower, from the side of the field it went to; a catch that could have
## gone either way, close by the fielder.
func _push_replay(play: PlayResult, kind: StringName) -> void:
	_replay_play = play
	_replay_moves = _moves
	_replay_kind = kind
	_replay_finish = {}
	var tl := play.timeline
	var seg := Broadcast.segment(Broadcast.Kind.REPLAY, {"kind": kind})
	if kind == &"catch":
		_replay_window = Vector2(maxf(play.hard_time - 1.8, 0.0), minf(play.hard_time + 1.2, tl.duration))
	else:
		# A home run: the swing again, slowly, from in front of him, then the ball all the way out
		# (it was the live picture over again from behind him, and from his shoulder most of it
		# was sky: game_film, 2026-12-05).
		var ball: PackedVector4Array = tl.tracks.get("ball", PackedVector4Array())
		var out_at := ball[ball.size() - 1].x if not ball.is_empty() else 4.0
		_replay_window = Vector2(-HR_REPLAY_LEAD, minf(tl.duration, out_at + 0.3))
		seg.duration = (HR_REPLAY_SWING + HR_REPLAY_LEAD) / HR_REPLAY_SWING_PACE + maxf(_replay_window.y - HR_REPLAY_SWING, 0.0) / HR_REPLAY_FLIGHT_PACE
	broadcast.push(seg)


## The swing that met the ball, kept at contact for a home run's replay (by then the batter's
## own swing has gone back to his stance, or on to the next man's): its SwingMotion, keep(),
## the hands' reach to the ball, which side he batted from, the pitch's speed (km/h).
var _contact_swing := {}


## The batter in a home run's replay, `t` s from contact, his recorded swing again in the box
## with the bat in his hands, and the ball coming in to it before contact; where the ball is.
func _replay_swing(t: float, ball: Vector3) -> Vector3:
	var motion: SwingMotion = _contact_swing.get("motion")
	if motion == null or t >= HR_REPLAY_SWING:
		batter.show_bat = false
		return ball
	if t < 0.0:
		# Down and in from the mound at the pitch's speed, coming down at four metres a second.
		var speed := float(_contact_swing["speed"]) / 3.6
		ball += Vector3(0.0, -t * speed, -t * 4.0)
		ball_actor.show_at(ball)
		# (Not until it is past the camera, in front of the plate: going by the lens it filled
		# a corner of the picture.)
		ball_actor.visible = ball.y < HR_REPLAY_CAMERA_Y - 3.5
	var left: bool = _contact_swing["left"]
	var side := -1.0 if left else 1.0
	batter.visible = true
	batter.scale.x = side
	batter.position = Field.to_world(Vector3(_box.x * side, _box.y, 0.0))
	batter.rotation.y = -PI / 2.0 if not left else PI / 2.0
	batter.show_bat = true
	_dropped_bat.visible = false
	batter.ease_stop()
	batter.look_at_world(Field.to_world(ball))
	batter.apply_joints(motion.replay_frame(_contact_swing["kept"], t), motion.clip, (_contact_swing["reach"] as Vector3) * motion.replay_reach_weight(t))
	return ball


## Whether the batter had his bat in his hands before the replay took it up and dropped it.
var _bat_before_replay := true


## Everyone put back from the replay's picture for the next pitch.
func _replay_over() -> void:
	_replay_shown = false
	_replay_play = null
	batter.show_bat = _bat_before_replay
	# (The replay's own dropped bat: it lay by the plate through the next man's close-up.)
	_dropped_bat.visible = false
	_place_cast()


var _replay_kind := &"home_run"
## The replay's own home run finish (MatchScene._finish_plan): made by the replay and left
## behind, the next play's batter-runner was taken onto it the moment the play reached the
## time the home run's batter had reached the plate (a jump of 20-40 m, play_audit 2026-12-04).
var _replay_finish := {}
## A replay has been on: once it has gone, everyone is put back for the next pitch. (Put back in
## its own last frame, they were drawn for a frame in the replay's picture standing for the
## pitch: the pitcher swung round to the plate, a left-handed batter turned right-handed.)
var _replay_shown := false
var _box_empty := false
## The batter the stance was last set for (_new_duel).
var _stance_for := ""


## The replay is shown at this pace.
const REPLAY_PACE := 0.7


## A home run's replay: the swing from HR_REPLAY_LEAD s before contact to HR_REPLAY_SWING s
## after it (the bat coming through and the ball off it) at HR_REPLAY_SWING_PACE, the ball's
## flight after it at HR_REPLAY_FLIGHT_PACE. (The play starts at contact: from there alone the
## swing was over, and the replay of it showed him dropping his bat and looking up: game_film,
## 2026-12-06.)
const HR_REPLAY_LEAD := 0.3
const HR_REPLAY_SWING := 0.4
## How far in front of the plate (m) the replay's camera on the swing stands.
const HR_REPLAY_CAMERA_Y := 7.5
const HR_REPLAY_EYE_HEIGHT := 3.0
const HR_REPLAY_SWING_PACE := 0.4
const HR_REPLAY_FLIGHT_PACE := 1.15


func _show_replay() -> void:
	if not _replay_shown:
		_bat_before_replay = batter.show_bat
	var t := _replay_window.x + broadcast.time * REPLAY_PACE
	var pace := REPLAY_PACE
	if _replay_kind != &"catch":
		var swing_for := (HR_REPLAY_SWING + HR_REPLAY_LEAD) / HR_REPLAY_SWING_PACE
		pace = HR_REPLAY_SWING_PACE if broadcast.time < swing_for else HR_REPLAY_FLIGHT_PACE
		t = -HR_REPLAY_LEAD + broadcast.time * HR_REPLAY_SWING_PACE if broadcast.time < swing_for else HR_REPLAY_SWING + (broadcast.time - swing_for) * HR_REPLAY_FLIGHT_PACE
	if t > _replay_window.y:
		t = _replay_window.y
	var keep_play := _play
	var keep_moves := _moves
	var keep_finish := _finish
	_play = _replay_play
	_moves = _replay_moves
	_finish = _replay_finish
	_frame_time = 1.0 / 60.0 * pace
	_show_play(maxf(t, 0.0))
	var ball := _ball_at(_play.timeline, maxf(t, 0.0))
	if _replay_kind != &"catch":
		ball = _replay_swing(t, ball)
	_replay_finish = _finish
	_finish = keep_finish
	_play = keep_play
	_moves = keep_moves
	if _replay_kind == &"catch":
		# Close by the catch, from the plate's side and a little off, the ball coming in.
		var spot := _replay_play.hard_at
		var flat := Vector2(spot.x, spot.y)
		var back := flat.normalized() if flat.length() > 1.0 else Vector2(0.0, 1.0)
		var off := Vector2(-back.y, back.x) * 4.0
		var stand := flat - back * 10.0 + off
		camera.fov = 34.0
		camera.look_at_from_position(Field.to_world(Vector3(stand.x, stand.y, 2.6)), Field.to_world(Vector3(spot.x, spot.y, 1.0).lerp(ball, 0.35)))
	elif t < HR_REPLAY_SWING:
		# The swing from in front of him, low, a little to his open side: his face and the bat
		# coming through, the catcher and the umpire behind him.
		var bx := Field.to_field(batter.global_position).x
		var open := -signf(bx) if absf(bx) > 0.1 else 1.0
		camera.fov = 24.0
		# (From 3 m up: his face, the catcher's and the umpire's on the dirt behind the plate, not
		# on the sponsors' boards along the backstop — ui2.md, 2026-12-06.)
		camera.look_at_from_position(Field.to_world(Vector3(open * 1.1, HR_REPLAY_CAMERA_Y, HR_REPLAY_EYE_HEIGHT)), Field.to_world(Vector3(bx * 0.6, 0.2, 1.1)))
	else:
		# The ball out: from high behind the plate, drawn in on the ground under it and the
		# stands it goes into, the ball high in the picture (on the ball itself the picture was
		# all sky for two seconds: hr_trot capture, 2026-12-05).
		var from := Vector3(clampf(ball.x * 0.1, -5.0, 5.0), -14.0, 16.0)
		var look := Vector3(ball.x, ball.y, clampf(ball.z * 0.35, 0.0, FLY_LOOK_OUT))
		var reach := Field.to_world(from).distance_to(Field.to_world(look))
		camera.fov = clampf(rad_to_deg(2.0 * atan(maxf(OUTFIELD_FRAME, ball.z - look.z + 4.0) / maxf(reach, 1.0))), 20.0, 48.0)
		camera.look_at_from_position(Field.to_world(from), Field.to_world(look))
	catcher.visible = true
	umpire.visible = true
	_replay_shown = true


## The broadcast's camera when one of its moments has a shot; the game's own otherwise.
func _move_camera(delta: float) -> void:
	var cam := broadcast.camera()
	if park != null:
		park.show_flags(not broadcast.showing(Broadcast.Kind.BOARD))
	if not cam.is_empty() and not broadcast.showing(Broadcast.Kind.REPLAY):
		camera.fov = float(cam[2])
		camera.look_at_from_position(Field.to_world(cam[0]), Field.to_world(cam[1]))
		# (At a walk-off the beaten catcher has walked off: the plate is the winners'. A scene that
		# has stood him aside has its own figure of him: at a pitching change he crouched behind
		# the plate as well as walking out to the mound.)
		catcher.visible = not broadcast.showing(Broadcast.Kind.WALK_OFF) and (field_scenes == null or not field_scenes.hides(catcher))
		umpire.visible = true
		return
	if trot_showing() and _play_time < 0.0:
		_trot_camera(delta)
		return
	# (Where the play left it, for the frame before what comes next: the duel's camera swung to
	# its own ball, a wide of the empty plate.)
	if _play_shown and state == State.RESULT:
		return
	super._move_camera(delta)
