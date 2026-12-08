class_name PhysicalResolver
extends Resolver
## Plays a game pitch by pitch with the physics (docs/02 section 7). Every pitch
## is flown and every swing met with the contact model; balls in play go through PlaySim. It
## sends the same events as the stat resolver, so GameFlow and the Scorer are shared.
##
## Headless (AI against AI) next_event() does everything. A scene with a person playing calls
## before_pitch(), new_duel(), plays the pitch out itself, then hands it to after_pitch().

const DT := 1.0 / 240.0
## A clean catch still gets by a catcher this rarely (a passed ball), at average hands.
const PASSED_CLEAN := 0.0018
## Spread of the time on a steal: the pitcher's delivery, the catcher's throw, the tag (s).
const STEAL_SPREAD := 0.13
## Rating points a batter gains at home (docs/09 8.1: the home side wins about 53 %).
const HOME_EDGE := 5.0
## How much of the computer batter's misread of the pitch becomes a bat-ball offset. A person's
## small aiming errors are forgiven (DuelSettings.aim_scale); the computer's are its whole skill.
const AI_AIM_SCALE := 0.14
## ...and how much of his misread across the plate moves the contact along the bat. (In full, with the
## bat slower toward the hands, the league hit the ball 6 km/h softer than Statcast, and nine
## balls in a hundred were over 160 km/h against a quarter in MLB, 2026-11-30.)
const AI_AIM_ACROSS := 0.38

var cfg: PhysicsConfig
var field: AnalyticField
var fence: FenceProfile
var motion: MotionModel
var alignment: FieldingAlignment
var catalog: Dictionary[StringName, PitchType]
var env: LeagueEnv
var manager: AiManager
var rng: Rng
## Who decides for the away team and the home team.
var controllers: Array[Controller] = []
## The side (0 away, 1 home) whose swing, and whose pitch, the person is making in this duel
## (−1: the computer's): his duel is set by his difficulty (Difficulty), the computer's as
## the computer's. The scene sets them before each duel.
var person_bats := -1
var person_pitches := -1
var difficulty: int = Difficulty.Level.PRO
## Each side's manager orders (Tactics): none unless a player gives them.
var tactics: Array[Tactics] = [Tactics.new(), Tactics.new()]

## The last pitch and play, for the scene and the checks.
var last_duel: PitchDuel
## The umpire's call on the last pitch for the screen ("헤드샷 퇴장", "경고: 위협구"), or "".
var last_call := ""
var last_play: PlayResult
## What the last ball in play was worked out from (the fielders where they stood).
var last_context: PlayContext
## How hard the wind blows out toward centre field (m/s; negative in), Weather.wind_out:
## the outfielders play that much deeper (WIND_DEPTH m per m/s).
var wind_out := 0.0
const WIND_DEPTH := 1.3
const WIND_DEPTH_MAX := 6.0
## Pitch-by-pitch counts for the calibration report (null: not kept).
var tally: PitchTally
## The random state as the last ball in play began, and whether it was a bunt: replay_ball
## plays it again from there.
var _ball_rng := PackedInt64Array()
var _ball_bunt := false
## The base the player's runner is stealing from on the pitch now being thrown (0 none): set
## by the scene when he lets go of the steal key, cleared with the next pitch.
var human_steal := 0
## The side whose runners go only when the person playing it says so (his steal key): the
## computer does not send them (-1: none). (The user, 2026-12-04: at bat, his runner stole
## without being told to.)
var held_team := -1

var _queue: Array[GameEvent] = []
## Which plate appearance is under way: inning, half and batter.
var _pa_key := ""
var _bunting := false
## How the coming strikeout ends: the batter out, or reaching on a dropped third strike.
var _third_strike: PaResult.Kind = PaResult.Kind.STRIKEOUT
var _third_fielders := "2"
## Steals planned for this plate appearance: base -> the pitch (0, 1, 2...) he goes on.
var _steal_plan: Dictionary[int, int] = {}
var _pitch_in_pa := 0
## A double steal is planned for this pitch (runners on first and second).
var _double_steal := false
## Orders already acted on in this plate appearance (offence, defence).
var _acted: Array[Tactics.Order] = [Tactics.Order.NONE, Tactics.Order.NONE]


func _init(league: LeagueEnv, pitch_catalog: Dictionary[StringName, PitchType], ai: AiManager, random: Rng,
		park: FenceProfile = null, physics: PhysicsConfig = null) -> void:
	env = league
	catalog = pitch_catalog
	manager = ai
	rng = random
	fence = park if park != null else default_fence()
	cfg = physics if physics != null else PhysicsConfigIO.load_default()
	field = AnalyticField.create(fence)
	motion = MotionIO.load_default()
	alignment = MotionIO.alignment()
	controllers = [AiController.new(ai, pitch_catalog, random), AiController.new(ai, pitch_catalog, random)]
	for t: int in 2:
		(controllers[t] as AiController).tactics = tactics[t]


## A pitcher's feel for the seam-shifted wake (DuelSettings.ssw_scale): more with better
## movement ratings on his pitches, and his own besides (from his id, so the same man is the same every day):
## two sinkerballers of the same rating do not move the ball alike.
static func ssw_scale_for(pitcher: Player) -> float:
	var own := float(absi(hash(pitcher.id + ":seams")) % 1000) / 1000.0
	var rating := 50.0
	if pitcher.pitching != null and not pitcher.pitching.arsenal.is_empty():
		var total := 0.0
		for a: ArsenalPitch in pitcher.pitching.arsenal:
			total += a.movement
		rating = total / pitcher.pitching.arsenal.size()
	return clampf(lerpf(0.65, 1.35, RatingScale.norm(rating)) + (own - 0.5) * 0.3, 0.5, 1.5)


## Plays the game in this park: its fence and foul ground for every ball.
func use_park(def: StadiumDef) -> void:
	fence = def.fence()
	field = def.analytic()


## The practice park: 100 m lines, 116 m alleys, 122 m centre (StadiumDef.standard).
static func default_fence() -> FenceProfile:
	return FenceProfile.symmetric(100.0, 116.0, 122.0, 2.6)


func next_event(state: GameState) -> GameEvent:
	if not _queue.is_empty():
		return _queue.pop_front()
	var before := before_pitch(state)
	if before != null:
		return before
	var duel := new_duel(state)
	duel.throw_pitch(tire(state, controllers[state.fielding()].choose_pitch(state, duel)))
	if _bunting and controllers[state.batting()] is AiController:
		AiBatter.bunt(duel, rng)
	elif not batter_takes(state):
		controllers[state.batting()].react(state, duel)
	while duel.phase == PitchDuel.Phase.FLIGHT:
		duel.tick(DT)
	_queue.append_array(after_pitch(state, duel))
	return _queue.pop_front()


# --- Before the pitch ---


## The plate appearance a pitch settled (ball four, strike three), as before_pitch makes it
## next; null while it goes on. (MatchScene makes its line ready with it, after the lines of a
## steal or a wild pitch on the same pitch, which are said before it.)
func settled_event(state: GameState) -> GameEvent:
	if state.balls >= 4:
		return GameEvent.plate_appearance(PaResult.Kind.WALK, GameFlow.forced_moves(state), 0)
	if state.strikes >= 3:
		var moves: Array[RunnerMove] = []
		if _third_strike == PaResult.Kind.DROPPED_THIRD_STRIKE:
			moves = GameFlow.forced_moves(state)
		else:
			moves.append(RunnerMove.out_at_base(0, 1, RunnerMove.OutKind.STRIKEOUT))
		var e := GameEvent.plate_appearance(_third_strike, moves, 0)
		e.fielders = _third_fielders
		e.direction = 2
		return e
	return null


## Whatever happens before the next pitch: the end of a plate appearance whose count is
## complete, substitutions, an intentional walk, a pickoff or a steal. Null when it is time
## to pitch.
func before_pitch(state: GameState) -> GameEvent:
	var settled := settled_event(state)
	if settled != null:
		_close_plate_appearance()
		return settled
	var key := "%d%s%s" % [state.inning, state.top, state.batter_id()]
	if key != _pa_key:
		var change := manager.next_change(state)
		if change != null:
			return change
		_pa_key = key
		_bunting = false
		var pickoff := _pickoff(state)
		if pickoff != null:
			return pickoff
		var defence := tactics[state.fielding()].order
		if defence == Tactics.Order.NONE and manager.wants_intentional_walk(state):
			return _intentional_walk(state)
		var offence := tactics[state.batting()].order
		_bunting = offence == Tactics.Order.NONE and controllers[state.batting()].wants_bunt(state)
		if offence == Tactics.Order.NONE or offence == Tactics.Order.SWING_AWAY or offence == Tactics.Order.TAKE:
			_plan_steals(state)
	var ordered := _follow_orders(state)
	if ordered != null:
		return ordered
	if _bunting and state.strikes == 2:
		# Two strikes: a foul bunt would be strike three, so he swings away.
		_bunting = false
	return _steal(state)


func _intentional_walk(state: GameState) -> GameEvent:
	_close_plate_appearance()
	return GameEvent.plate_appearance(PaResult.Kind.INTENTIONAL_WALK, GameFlow.forced_moves(state), 0 if state.rules.auto_intentional_walk else 4)


## Acts on orders given since the last pitch: an intentional walk at once, a bunt or squeeze
## for the rest of the plate appearance, a steal or double steal on this pitch.
func _follow_orders(state: GameState) -> GameEvent:
	var defence := tactics[state.fielding()]
	if defence.order != _acted[1]:
		_acted[1] = defence.order
		if defence.order == Tactics.Order.INTENTIONAL_WALK:
			defence.order = Tactics.Order.NONE
			return _intentional_walk(state)
	var offence := tactics[state.batting()]
	if offence.order == _acted[0]:
		return null
	_acted[0] = offence.order
	match offence.order:
		Tactics.Order.BUNT, Tactics.Order.SQUEEZE:
			_bunting = state.strikes < 2
		Tactics.Order.SWING_AWAY, Tactics.Order.TAKE:
			_bunting = false
		Tactics.Order.STEAL:
			_bunting = false
			_steal_plan.clear()
			var base := Tactics.lead_stealer(state)
			if base > 0:
				_steal_plan[base] = _pitch_in_pa
			offence.order = Tactics.Order.NONE
			_acted[0] = Tactics.Order.NONE
		Tactics.Order.DOUBLE_STEAL:
			_bunting = false
			_steal_plan.clear()
			_double_steal = Tactics.can_give(Tactics.Order.DOUBLE_STEAL, state)
			offence.order = Tactics.Order.NONE
			_acted[0] = Tactics.Order.NONE
	return null


## The batter has been told to take: he lets pitches go until he has a strike.
func batter_takes(state: GameState) -> bool:
	return tactics[state.batting()].order == Tactics.Order.TAKE and state.strikes == 0


## The batter is squared to bunt in this plate appearance.
func is_bunting() -> bool:
	return _bunting


func _close_plate_appearance() -> void:
	_pa_key = ""
	_bunting = false
	_steal_plan.clear()
	_double_steal = false
	# Orders are for one plate appearance.
	for t: Tactics in tactics:
		t.order = Tactics.Order.NONE
	_acted = [Tactics.Order.NONE, Tactics.Order.NONE]
	_pitch_in_pa = 0
	_third_strike = PaResult.Kind.STRIKEOUT
	_third_fielders = "2"


## A pickoff throw catches the runner on first (once per plate appearance at most).
func _pickoff(state: GameState) -> GameEvent:
	var lead := state.runner_on(1)
	if lead == null or not state.base_empty(2):
		return null
	# (Not for the person pitching: the computer threw over for him, before he had touched the
	# ball — the user, 2026-12-03.)
	if person_pitches == state.fielding() and not always_pickoff:
		return null
	var pitcher := state.fielding_team().player(state.pitcher_id())
	var runner := state.batting_team().player(lead.player_id)
	var speed := runner.batting.speed if runner != null else 50.0
	var hold := pitcher.pitching.hold if pitcher != null and pitcher.pitching != null else 50.0
	if always_pickoff or rng.chance(env.value("pickoff") * exp(0.2 * (hold - 50.0) / 15.0 + 0.15 * (speed - 50.0) / 15.0)):
		var m := RunnerMove.out_at_base(1, 1, RunnerMove.OutKind.TAG)
		var e := GameEvent.running(GameEvent.Kind.PICKOFF, [m] as Array[RunnerMove])
		e.fielders = "1-3"
		return e
	return null


## The person's own pickoff throw to `base` (the user, 2026-12-03: a key for it, twice a
## batter): whether it gets the runner. Most do not (about one throw in fifty at first in the
## major leagues before their limit; fewer at second and third, the runners closer): more with
## a pitcher good at holding runners on, more on a quicker man's longer lead.
const PICKOFF_TRY_OUT: Array[float] = [0.0, 0.02, 0.01, 0.005]


func pickoff_try(state: GameState, base: int) -> bool:
	var on := state.runner_on(base)
	if on == null:
		return false
	var pitcher := state.fielding_team().player(state.pitcher_id())
	var runner := state.batting_team().player(on.player_id)
	var speed := runner.batting.speed if runner != null else 50.0
	var hold := pitcher.pitching.hold if pitcher != null and pitcher.pitching != null else 50.0
	return rng.chance(PICKOFF_TRY_OUT[clampi(base, 1, 3)] * exp(0.2 * (hold - 50.0) / 15.0 + 0.15 * (speed - 50.0) / 15.0))


## The event for a runner picked off `base`.
static func picked_off(base: int) -> GameEvent:
	var m := RunnerMove.out_at_base(base, base, RunnerMove.OutKind.TAG)
	var e := GameEvent.running(GameEvent.Kind.PICKOFF, [m] as Array[RunnerMove])
	e.fielders = "1-%d" % (3 if base == 1 else (6 if base == 2 else 5))
	return e


## At the start of a plate appearance each runner with an open base ahead decides whether
## he will run in it, reading his jump and speed against the pitcher's time to the plate and
## the catcher's pop time, and on which pitch.
func _plan_steals(state: GameState) -> void:
	_steal_plan.clear()
	_pitch_in_pa = 0
	if state.batting() == held_team and not always_steal:
		return
	for base: int in [2, 1]:
		if not _can_steal(state, base):
			continue
		if always_steal or controllers[state.batting()].wants_steal(state, base, steal_margin(state, base)):
			_steal_plan[base] = rng.next_int(3)
			return


## A tool's switch: every runner who can steals (to see the plays at the bag).
var always_steal := false
## A tool's switch: a runner alone on first is picked off (to see the play at first).
var always_pickoff := false
## A tool's switch: every pitch not swung at gets by the catcher (to see it go to the backstop).
var always_wild := false


func _can_steal(state: GameState, base: int) -> bool:
	if state.base_empty(base) or not state.base_empty(base + 1):
		return false
	return not (base == 2 and state.outs == 2)


func _steal(state: GameState) -> GameEvent:
	if _double_steal:
		_double_steal = false
		if Tactics.can_give(Tactics.Order.DOUBLE_STEAL, state):
			return double_steal(state, steal_margin(state, 2) + rng.next_normal() * STEAL_SPREAD, rng.chance(motion.bad_throw * 2.0 * exp(-(_catcher(state).fielding.accuracy - 50.0) / 40.0)))
	if state.batting() == held_team and not always_steal:
		# (Planned before he took the side over, in a manager's game.)
		_steal_plan.clear()
		return null
	for base: int in [2, 1]:
		if not _steal_plan.has(base) or _steal_plan[base] > _pitch_in_pa:
			continue
		_steal_plan.erase(base)
		if not _can_steal(state, base):
			continue
		var margin := steal_margin(state, base)
		var actual := margin + rng.next_normal() * STEAL_SPREAD
		var catcher := _catcher(state)
		if rng.chance(motion.bad_throw * 2.0 * exp(-(catcher.fielding.accuracy - 50.0) / 40.0)):
			return stolen_on_wild_throw(state, base)
		var safe := actual > 0.0
		var m := RunnerMove.make(base, base + 1) if safe else RunnerMove.out_at_base(base, base + 1, RunnerMove.OutKind.TAG)
		var steal := GameEvent.running(GameEvent.Kind.STEAL, [m] as Array[RunnerMove])
		steal.fielders = "" if safe else ("2-6" if base == 1 else "2-5")
		return steal
	return null


## The player's runner stealing from `base` on a pitch the catcher caught: `jump` (s) is how
## much better or worse his start was than a computer runner's, from when he let go of the
## key against the pitcher's first move (docs/04 2.4).
func human_steal_event(state: GameState, base: int, jump: float) -> GameEvent:
	if not _can_steal(state, base):
		return null
	var catcher := _catcher(state)
	if rng.chance(motion.bad_throw * 2.0 * exp(-(catcher.fielding.accuracy - 50.0) / 40.0)):
		return stolen_on_wild_throw(state, base)
	var safe := steal_margin(state, base) + jump + rng.next_normal() * STEAL_SPREAD > 0.0
	var m := RunnerMove.make(base, base + 1) if safe else RunnerMove.out_at_base(base, base + 1, RunnerMove.OutKind.TAG)
	var steal := GameEvent.running(GameEvent.Kind.STEAL, [m] as Array[RunnerMove])
	steal.fielders = "" if safe else ("2-6" if base == 1 else "2-5")
	return steal


## The catcher's throw on a steal gets away into the outfield: the runner goes on a base
## past the one he stole, and a runner ahead moves up too (both on the error).
static func stolen_on_wild_throw(state: GameState, base: int) -> GameEvent:
	# The stealer first (the scorer credits the steal to the first move).
	var moves: Array[RunnerMove] = [RunnerMove.make(base, mini(base + 2, 4), RunnerMove.OutKind.NONE, true)]
	for ahead: int in [3, 2]:
		if ahead > base and not state.base_empty(ahead):
			moves.append(RunnerMove.make(ahead, mini(ahead + 1, 4), RunnerMove.OutKind.NONE, true))
	var e := GameEvent.running(GameEvent.Kind.STEAL, moves)
	e.fielders = "E2"
	return e


## Runners on first and second go together. The catcher throws to third: the lead runner is
## safe if he beats the throw (`margin` > 0), the trailing runner takes second either way. A
## throw that gets away scores the lead runner and puts the other on third, on the error.
static func double_steal(state: GameState, margin: float, wild: bool) -> GameEvent:
	var moves: Array[RunnerMove] = []
	var e: GameEvent
	if wild:
		moves.append(RunnerMove.make(2, 4, RunnerMove.OutKind.NONE, true))
		moves.append(RunnerMove.make(1, 3, RunnerMove.OutKind.NONE, true))
		e = GameEvent.running(GameEvent.Kind.STEAL, moves)
		e.fielders = "E2"
		return e
	if margin > 0.0:
		moves.append(RunnerMove.make(2, 3))
	else:
		moves.append(RunnerMove.out_at_base(2, 3, RunnerMove.OutKind.TAG))
	moves.append(RunnerMove.make(1, 2))
	e = GameEvent.running(GameEvent.Kind.STEAL, moves)
	e.fielders = "" if margin > 0.0 else "2-5"
	return e


## Seconds by which the runner on `base` would beat the throw to the next base (negative: he
## would be out), on average.
func steal_margin(state: GameState, base: int) -> float:
	var on := state.runner_on(base)
	var runner := state.batting_team().player(on.player_id)
	var pitcher := state.fielding_team().player(state.pitcher_id())
	var catcher := _catcher(state)
	var speed := runner.batting.speed if runner != null else 50.0
	var reads := runner.batting.baserunning if runner != null else 50.0
	var hold := pitcher.pitching.hold if pitcher != null and pitcher.pitching != null else 50.0
	var lead := motion.leads[base - 1]
	var run := MotionModel.lerp_rating(motion.steal_jump, reads) \
		+ motion.time_to_cover(Field.BASE_DISTANCE - lead - motion.slide_gain, motion.top_speed_for(speed))
	var target := PlaySim.base_xy(base + 1)
	var arm := catcher.fielding.arm * _catcher_fit(catcher)
	var hands := catcher.fielding.hands * _catcher_fit(catcher)
	var battery := motion.delivery_for(hold) + motion.transfer_for(Position.Kind.C, hands) \
		+ motion.throw_time(target.length(), motion.throw_speed(Position.Kind.C, arm)) + motion.tag
	return battery - run


func _catcher(state: GameState) -> Player:
	var team := state.fielding_team()
	return team.player(team.fielder_at(Position.Kind.C))


func _catcher_fit(catcher: Player) -> float:
	var fit := catcher.aptitude(Position.Kind.C)
	return lerpf(0.5, 1.0, clampf(fit if fit > 0.0 else 0.3, 0.0, 1.0))


# --- The pitch ---


## A pitch ready to throw between the batter and pitcher now up.
func new_duel(state: GameState) -> PitchDuel:
	human_steal = 0
	var batter := state.batting_team().player(state.batter_id())
	var pitcher := state.fielding_team().player(state.pitcher_id())
	var s := DuelSettings.new()
	s.rules = state.rules
	var throws: StringName = pitcher.throws if pitcher != null else &"R"
	s.throws_left = throws == &"L"
	if batter != null:
		s.batter_height = batter.height_cm / 100.0
		s.bats_left = batter.batting_side(throws) == &"L"
		s.contact = batter.batting.contact_vs(throws)
		s.power = batter.batting.power_vs(throws)
		s.eye = batter.batting.eye
		if state.batting() == GameState.HOME:
			# At home a batter sees the ball a little better (the backdrop, the routine).
			s.contact += HOME_EDGE
			s.eye += HOME_EDGE
	if pitcher != null and pitcher.pitching != null:
		# A tired pitcher loses command.
		s.command = maxf(pitcher.pitching.control - 12.0 * _tiredness(state), 1.0)
		s.release_point.z = 1.80 * clampf(pitcher.height_cm / 185.0, 0.9, 1.1)
		s.ssw_scale = ssw_scale_for(pitcher)
	s.body_offset = motion.body_offset
	s.body_radius = motion.body_radius
	s.body_ankle = motion.body_ankle
	s.body_shoulder_share = motion.body_shoulder_share
	if state.batting() == person_bats:
		Difficulty.for_batter(s, difficulty)
	elif controllers[state.batting()] is AiController:
		s.dodge = motion.dodge_chance
		s.aim_scale = AI_AIM_SCALE
		s.aim_across = AI_AIM_ACROSS
		s.aim_forgiving = false
		s.yaw_spread = SwingModel.YAW_SPREAD_DEG
	if state.fielding() == person_pitches:
		Difficulty.for_pitcher(s, difficulty)
	last_duel = PitchDuel.new(cfg, field, s, rng)
	return last_duel


## The KBO's rules on pitches at batters (since 2014; rules 6.02(c)(9)): a fastball that hits
## a batter's head, or grazes it, sends the pitcher off whatever he meant; a fastball at the
## head that misses is a warning to both benches; a pitch thrown at a batter is a warning, and
## after a warning sends the pitcher off. A breaking ball to the head is a warning.
func _beanball_rules(state: GameState, duel: PitchDuel) -> void:
	last_call = ""
	if duel.decision == null:
		return
	var fastball := duel.decision.type.family == &"fastball"
	var hit := duel.result == PitchDuel.Result.HIT_BY_PITCH
	var pitcher := state.pitcher_id()
	if hit:
		state.heat += 1
	if hit and duel.head_hit:
		state.head_hits.append(state.batter_id())
	if hit and duel.head_hit and fastball:
		manager.ejected[pitcher] = true
		last_call = "헤드샷 퇴장"
	elif hit and duel.aimed_at_body:
		if state.warned:
			manager.ejected[pitcher] = true
			last_call = "빈볼 퇴장"
		else:
			state.warned = true
			last_call = "경고: 빈볼"
	elif (duel.near_head or duel.head_hit) and not state.warned:
		state.warned = true
		last_call = "경고: 위협구"


## A tired pitcher also loses a little speed (about 2.5 km/h at the end of his limit).
func tire(state: GameState, decision: PitchDecision) -> PitchDecision:
	decision.effort *= 1.0 - 0.017 * _tiredness(state)
	# Not yet warm: wilder (PitchDuel.COLD_SCATTER), and a little slower.
	decision.cold = state.cold(state.pitcher_id())
	decision.effort *= 1.0 - 0.02 * decision.cold
	return decision


func _tiredness(state: GameState) -> float:
	var team := state.fielding_team()
	var pitcher := team.player(state.pitcher_id())
	if pitcher == null or pitcher.pitching == null:
		return 0.0
	# (A cold reliever's wildness is in the pitch itself, PitchDecision.cold: not counted twice.)
	return StatResolver.fatigue(state, team, pitcher, false)


# --- After the pitch ---


## The events a finished pitch makes: the pitch itself, a wild pitch or passed ball, or the
## end of the plate appearance (hit by pitch, ball in play).
func after_pitch(state: GameState, duel: PitchDuel) -> Array[GameEvent]:
	if tally != null:
		tally.add(state, duel)
	_beanball_rules(state, duel)
	_pitch_in_pa += 1
	last_loose = 0
	var events: Array[GameEvent] = []
	var strike_three := state.strikes == 2
	var can_run := GameFlow.third_strike_can_run(state)
	var bunt := duel.swing != null and duel.swing.kind == SwingAttempt.Kind.BUNT
	match duel.result:
		PitchDuel.Result.BALL:
			events.append(GameEvent.pitch(GameEvent.Call.BALL))
			_loose_ball(state, duel, events)
		PitchDuel.Result.CALLED_STRIKE, PitchDuel.Result.SWINGING_STRIKE:
			var call := GameEvent.Call.CALLED_STRIKE if duel.result == PitchDuel.Result.CALLED_STRIKE else GameEvent.Call.SWINGING_STRIKE
			events.append(GameEvent.pitch(call))
			var loose := _loose_ball(state, duel, events)
			if strike_three:
				_third_strike = PaResult.Kind.STRIKEOUT
				_third_fielders = "2"
				if loose > 0 and can_run:
					if loose == 2:
						_third_strike = PaResult.Kind.DROPPED_THIRD_STRIKE
						_third_fielders = ""
					else:
						_third_fielders = "2-3"
		PitchDuel.Result.FOUL_TIP:
			events.append(GameEvent.pitch(GameEvent.Call.SWINGING_STRIKE))
			_third_strike = PaResult.Kind.STRIKEOUT
			_third_fielders = "2"
		PitchDuel.Result.HIT_BY_PITCH:
			var hbp := GameEvent.plate_appearance(PaResult.Kind.HIT_BY_PITCH, GameFlow.forced_moves(state), 1)
			events.append(hbp)
			_close_plate_appearance()
		_:
			_ball_rng = rng.get_state()
			_ball_bunt = bunt
			var play := play_ball(state, duel, bunt)
			last_play = play
			if tally != null:
				tally.add_play(duel, play)
			if play.foul:
				events.append(GameEvent.pitch(GameEvent.Call.FOUL_BUNT if bunt else GameEvent.Call.FOUL))
			else:
				var e := GameEvent.plate_appearance(play.result, play.moves, 1)
				e.fielders = play.fielders
				e.direction = play.direction
				events.append(e)
				_close_plate_appearance()
	return events


## The ball just put in play, played again from the same moment with the player's choices
## (docs/04 2.3, 2.4): where the fielder throws and how hard, whether the runners go. The
## random draws are the same up to the choice, so what has been shown so far still happened.
## The events replace those after_pitch gave for it.
func replay_ball(state: GameState, duel: PitchDuel, choice: PlayChoice) -> Array[GameEvent]:
	rng.set_state(_ball_rng)
	var play := play_ball(state, duel, _ball_bunt, choice)
	last_play = play
	var events: Array[GameEvent] = []
	if play.foul:
		events.append(GameEvent.pitch(GameEvent.Call.FOUL_BUNT if _ball_bunt else GameEvent.Call.FOUL))
	else:
		var e := GameEvent.plate_appearance(play.result, play.moves, 1)
		e.fielders = play.fielders
		e.direction = play.direction
		events.append(e)
	return events


## The ball in play, fielded and run out; `choice` is the player's, if he made one.
func play_ball(state: GameState, duel: PitchDuel, bunt: bool = false, choice: PlayChoice = null) -> PlayResult:
	var orders := tactics[state.fielding()]
	var positions := alignment.positions(state, fence, duel.settings.bats_left, bunt, orders)
	if wind_out != 0.0:
		var deeper := clampf(wind_out * WIND_DEPTH, -WIND_DEPTH_MAX, WIND_DEPTH_MAX)
		for kind: Position.Kind in Position.OUTFIELD:
			if positions.has(kind):
				var at: Vector2 = positions[kind]
				var room := fence.distance_at(rad_to_deg(atan2(at.x, at.y))) - 8.0 if fence != null else INF
				positions[kind] = at.normalized() * minf(at.length() + deeper, maxf(room, at.length()))
	var ctx := PlayContext.from_state(state, duel.path, field, positions, motion, bunt)
	if orders.defence != Tactics.Defence.AUTO:
		ctx.infield_in = orders.defence == Tactics.Defence.INFIELD_IN and not state.base_empty(3)
	var offence := tactics[state.batting()]
	ctx.running_shift = offence.running_shift()
	ctx.squeeze = bunt and offence.order == Tactics.Order.SQUEEZE
	ctx.stealing = human_steal
	if choice != null:
		choice.apply(ctx)
	last_context = ctx
	return PlaySim.run(ctx, rng)


## Whether the catcher held the pitch: 0 caught, 1 blocked in front of him, 2 got away (a
## wild pitch, or a passed ball if he should have had it). Runners move up when it gets away.
## (Noted in last_loose for the scene: with nobody on, a pitch that got away was shown caught,
## as there was no event to show it by — the user, 2026-12-06: "아예 잘못 던지면 공이 빠져야하는데
## 포수가 잡고있네".)
func _loose_ball(state: GameState, duel: PitchDuel, events: Array[GameEvent]) -> int:
	last_loose = _held(state, duel, events)
	return last_loose


## How the last pitch ended at the catcher (_loose_ball): 0 caught, 1 blocked, 2 got away.
var last_loose := 0


func _held(state: GameState, duel: PitchDuel, events: Array[GameEvent]) -> int:
	if always_wild:
		if state.runners_on() > 0:
			events.append(GameEvent.running(GameEvent.Kind.WILD_PITCH, GameFlow.everyone_advances(state)))
		return 2
	var catcher := _catcher(state)
	var hands := catcher.fielding.hands * _catcher_fit(catcher) if catcher != null else 40.0
	var p := duel.ball.pos
	var target := duel.decision.target
	var excess := maxf(absf(p.x - target.x) - motion.catcher_side, 0.0) \
		+ maxf(motion.catcher_low - p.z, 0.0) + maxf(p.z - motion.catcher_high, 0.0)
	var clean := not duel.bounced and excess <= 0.0
	var kind := GameEvent.Kind.WILD_PITCH
	if clean:
		if not rng.chance(PASSED_CLEAN * exp(-(hands - 50.0) / 25.0)):
			return 0
		kind = GameEvent.Kind.PASSED_BALL
	else:
		var keep := MotionModel.lerp_rating(motion.block, hands) * exp(-excess / 0.6)
		if rng.chance(keep):
			return 1
	if state.runners_on() > 0:
		var moves := GameFlow.everyone_advances(state)
		if duel.result == PitchDuel.Result.BALL and state.balls == 3:
			# Ball four: a runner the walk moves up anyway is not moved by the pitch getting
			# away (no wild pitch for him, as the scorers have it): with the bases full, or a man
			# on first alone, it is the walk alone. (It was scored a wild pitch too, and the
			# scene showed the man on first running on the ball that got away.)
			var forced := {}
			for m: RunnerMove in GameFlow.forced_moves(state):
				forced[m.from] = true
			var free: Array[RunnerMove] = []
			for m: RunnerMove in moves:
				if not forced.has(m.from):
					free.append(m)
			moves = free
		if not moves.is_empty():
			events.append(GameEvent.running(kind, moves))
	return 2
