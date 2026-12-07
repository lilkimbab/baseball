class_name RunningPlay
extends RefCounted
## Steals and pickoffs laid out as plays to show. The game settles them between
## pitches (PhysicalResolver.before_pitch); this says who goes where and when, so the match
## scene can play them like a batted ball: the pitch or the pickoff throw, the catcher's throw,
## the man covering the bag, the runner's slide and the umpire's call.

## The play opens with the pitcher's arm on its way: the pickoff throw leaves his hand this
## long in, which leaves room for the throwing motion before it. On a steal the runner breaks
## with the pitcher's first move, STEAL_LEAD_IN before the pitch leaves his hand.
const LEAD_IN := 0.5
const STEAL_LEAD_IN := 1.0
## Seconds from the pitcher's hand to the catcher's mitt.
const PITCH_FLIGHT := 0.45
## Runners in full stride (m/s): about a 4.1 s runner from home to first.
const RUNNER_SPEED := 7.6
## A runner from a standing start gets up to speed over START_TAU s (his speed top·(1 − e^(−t/τ)):
## a pivot and a crossover, then lengthening strides), where he used to be at full stride from
## the first frame (the user, 2026-12-03). He leaves and arrives when he would at RUNNER_SPEED,
## so a steal comes out as before: his top speed makes up the start (about 8.9 m/s to second).
const START_TAU := 0.45
## The path is drawn through a point this often (s).
const RUN_KEY_STEP := 0.1
## The closest a shown play is: it never looks like a dead heat that went the other way.
const MIN_MARGIN := 0.05
## The catcher at his crouch, where he takes the pitch, and the pitcher's release point.
const CATCHER_AT := Vector2(0.0, -1.15)
const CATCH_AT := Vector3(0.0, -0.9, 0.8)
const RELEASE_AT := Vector3(0.0, Field.RUBBER_Y - 1.6, 1.8)
## A loose ball rolls this far behind the plate (m, the backstop) in LOOSE_ROLL s.
const BACKSTOP := 16.5
const LOOSE_ROLL := 1.6


## A steal of the base after `base` by `runner_id`. `margin` is by how much the runner was
## expected to beat the throw (s, PhysicalResolver.steal_margin); `safe` is how it came out.
## `cover_from` is where the fielder who takes the throw stood.
## `with_pitch` false starts at the catch, for a pitch already shown (the player's steal).
static func steal(base: int, runner_id: String, safe: bool, margin: float, cover: Position.Kind, cover_from: Vector2, motion: MotionModel, with_pitch: bool = true) -> PlayResult:
	var play := PlayResult.new()
	var tl := play.timeline
	var bag := PlaySim.base_xy(base + 1)
	var target := Vector3(bag.x, bag.y, 1.2)
	# The pitch.
	var caught := STEAL_LEAD_IN + PITCH_FLIGHT if with_pitch else 0.0
	tl.add("ball", 0.0, RELEASE_AT if with_pitch else CATCH_AT)
	if with_pitch:
		tl.add("ball", STEAL_LEAD_IN, RELEASE_AT)
		tl.add("ball", caught, CATCH_AT)
		tl.add_throw(STEAL_LEAD_IN, RELEASE_AT, caught, CATCH_AT)
	_stay(tl, "F:P", Vector2(0.0, Field.RUBBER_Y), maxf(caught, 0.1))
	# The catcher's throw to the bag.
	var release := caught + motion.transfer_for(Position.Kind.C, 50.0)
	var from := Vector3(CATCHER_AT.x, CATCHER_AT.y + 0.4, 1.8)
	var arrive := release + motion.throw_time(Vector2(from.x, from.y).distance_to(bag), motion.throw_speed(Position.Kind.C, 50.0))
	_stay(tl, "F:C", CATCHER_AT, release)
	tl.add("ball", release, from)
	tl.add("ball", arrive, target)
	tl.add_throw(release, from, arrive, target)
	# The cover man breaks for the bag as the runner goes and is there before the ball.
	var key := "F:%s" % Position.code(cover)
	var breaks := STEAL_LEAD_IN if with_pitch else 0.0
	tl.add(key, breaks, Vector3(cover_from.x, cover_from.y, 0.0))
	# Astride the back of the bag (its side away from the plate), not on it: the runner slides
	# into the bag's front, the tag goes down in front of it (the user, 2026-12-02: the runner
	# slid into the legs of a man standing on the bag).
	var stand := bag + bag.normalized() * BEHIND_BAG
	tl.add(key, maxf(arrive - 0.25, breaks + 0.3), Vector3(stand.x, stand.y, 0.0))
	# The runner, from his lead, at full stride, to the bag.
	var shown := maxf(absf(margin), MIN_MARGIN) * (1.0 if safe else -1.0)
	var need := arrive + motion.tag
	var reach := need - shown
	var call_at := maxf(need, reach)
	_runner(tl, runner_id, base, motion.leads[base - 1], base + 1, reach)
	tl.add("ball", call_at, Vector3(bag.x, bag.y, 0.4))
	play.calls.append(PlayCall.make(call_at, base + 1, not safe, absf(shown), true))
	play.fielders = "" if safe else "2-%d" % (int(cover) + 1)
	tl.duration = call_at + 0.2
	return play


## Where the first baseman holding a runner on stands (m): in front of the bag (toward the
## plate) and inside it (on the fair side).
const HOLD_IN_FRONT := 0.5
const HOLD_INSIDE := 0.25
## Where a runner going back to first stands when he gets there (m past the middle of the
## bag, on the side he came from).
const BACK_OF_BAG := 0.35

## How far behind the bag (m, away from the plate) the man covering it on a steal stands.
const BEHIND_BAG := 0.55
## A pickoff at second or third: how fast the man covering runs in (m/s), how long before the
## ball he is set at the bag (s), and how fast the runner gets back from his lead (m/s; a few
## quick steps and, when it is tight, a dive).
const COVER_RUN := 6.5
const COVER_SET := 0.25
const RETURN_SPEED := 6.0


## A pickoff at first: the pitcher throws over, the runner dives back and is tagged.
## `out` false: a throw-over he beats back by `margin` s (most are: the user, 2026-12-03,
## "a pickoff is hardly ever an out").
static func pickoff(runner_id: String, first_from: Vector2, motion: MotionModel, out: bool = true, margin: float = 0.1) -> PlayResult:
	return pickoff_at(1, runner_id, first_from, motion, out, margin)


## A pickoff throw to `base` (1 to the first baseman holding the runner on, 2 to the shortstop
## breaking to the bag, 3 to the third baseman) on the runner off it; `cover_from` is where the
## man taking it stood.
static func pickoff_at(base: int, runner_id: String, cover_from: Vector2, motion: MotionModel, out: bool = true, margin: float = 0.1) -> PlayResult:
	var play := PlayResult.new()
	var tl := play.timeline
	var bag := PlaySim.base_xy(base)
	var rubber := Vector2(0.0, Field.RUBBER_Y)
	# Let go a stride off the rubber toward the bag (to second after his turn, behind him).
	var hand_xy := rubber + (bag - rubber).normalized() * 0.6
	var hand := Vector3(hand_xy.x, hand_xy.y, 1.6)
	var cover := Position.Kind.B1 if base == 1 else (Position.Kind.SS if base == 2 else Position.Kind.B3)
	var cover_key := "F:%s" % Position.code(cover)
	var home := -bag.normalized()
	var next := PlaySim.base_xy(base + 1) if base < 3 else Vector2.ZERO
	var lead := bag + (next - bag).normalized() * motion.leads[base - 1]
	# Where the man taking it stands, and where the runner gets back to, apart (stood on the
	# middle of the bag, the runner came back into him: the user, 2026-12-03). At first and
	# third at the front corner of the bag on the fair side, facing the pitcher, the runner
	# back to its far side; at second behind the bag on the side the shortstop came in from,
	# the runner back to its front toward third.
	var holder := bag
	var touch := bag
	if base == 2:
		var third := (PlaySim.base_xy(3) - bag).normalized()
		holder = bag - home * BEHIND_BAG * 0.8 + third * 0.2
		touch = bag + third * BACK_OF_BAG + home * 0.15
	else:
		var fair := Vector2(-home.y, home.x)
		if fair.dot(PlaySim.base_xy(2) - bag) < 0.0:
			fair = -fair
		holder = bag + home * HOLD_IN_FRONT + fair * HOLD_INSIDE
		# (At first the outfield-side corner; at third the foul side, his lead down the line.)
		touch = bag - home * BACK_OF_BAG + (lead - bag).normalized() * 0.1 if base == 1 else bag - fair * BACK_OF_BAG
	# Thrown to his glove, held out toward the mound in front of him (thrown at the middle of
	# the bag, behind him, the glove reached back for it).
	var glove := holder + (hand_xy - holder).normalized() * 0.55
	var target := Vector3(glove.x, glove.y, 1.05)
	var flight := motion.throw_time(hand_xy.distance_to(glove), motion.throw_speed(Position.Kind.P, 50.0))
	# At second and third the man covering breaks for the bag first and the pitcher turns and
	# throws as he gets there (from where he plays, a dozen metres off second, the ball beat
	# him to the bag and he ran there at twelve metres a second: the audit, 2026-12-03).
	var run := cover_from.distance_to(holder)
	var there := run / COVER_RUN
	var release := maxf(LEAD_IN, there + COVER_SET - flight)
	var arrive := release + flight
	tl.add("ball", 0.0, hand)
	tl.add("ball", release, hand)
	tl.add("ball", arrive, target)
	tl.add_throw(release, hand, arrive, target)
	_stay(tl, "F:P", rubber, arrive)
	tl.add(cover_key, 0.0, Vector3(cover_from.x, cover_from.y, 0.0))
	tl.add(cover_key, maxf(there, minf(arrive - 0.2, run / 2.0)), Vector3(holder.x, holder.y, 0.0))
	# Back to the bag he left, at a man's pace from his lead: a little too late, or in time by
	# `margin` (one well back is back as soon as he can be).
	var need := arrive + motion.tag
	var key := "R:%s" % runner_id
	var takes := lead.distance_to(touch) / RETURN_SPEED
	var back := maxf(need + (0.1 if out else -absf(margin)), takes)
	tl.add(key, 0.0, Vector3(lead.x, lead.y, 0.0))
	tl.add(key, back - takes, Vector3(lead.x, lead.y, 0.0))
	tl.add(key, back, Vector3(touch.x, touch.y, 0.0))
	tl.add("ball", need, Vector3(touch.x, touch.y, 0.3))
	play.calls.append(PlayCall.make(need, base, out, 0.1 if out else need - back, true))
	play.fielders = ("1-%d" % (int(cover) + 1)) if out else ""
	tl.duration = need + 0.6
	return play


## A pitch that gets past the catcher (a wild pitch or a passed ball): it rolls to the
## backstop, the catcher turns and chases it, and each runner moves up a base. `runners` are
## the ids on first, second and third ("" where empty); `side` (−1 or 1) which way it kicks.
## `near` (0 to 1) is for one with nobody on: it stops a few metres behind the plate (NEAR_ROLL,
## nearer to farther) and he jogs after it (it went to the backstop every time, at a sprint, and
## the scene read as a wild pitch each time: the user, 2026-12-08, "폭투도 많이 나오고").
static func loose_ball(runners: Array[String], from: Vector3, side: float, motion: MotionModel, near: float = -1.0) -> PlayResult:
	var play := PlayResult.new()
	var tl := play.timeline
	var rest := Vector2(side * 5.0, -BACKSTOP + 1.0)
	var roll := LOOSE_ROLL
	if near >= 0.0:
		var k := clampf(near, 0.0, 1.0)
		rest = Vector2(side * lerpf(NEAR_SIDE.x, NEAR_SIDE.y, k), -lerpf(NEAR_ROLL.x, NEAR_ROLL.y, k))
		roll = lerpf(NEAR_TIME.x, NEAR_TIME.y, k)
	tl.add("ball", 0.0, from)
	tl.add("ball", roll * 0.31, Vector3(lerpf(from.x, rest.x, 0.4), lerpf(from.y, rest.y, 0.4), 0.05))
	tl.add("ball", roll, Vector3(rest.x, rest.y, 0.04))
	# The catcher turns, runs after it from a standing start and picks it up off the ground (the
	# fielders' recorded pick-up) a moment after it stops. (The ball rose off the ground by
	# itself toward him and he slid there at one speed, and stood with it after: the user,
	# 2026-12-08, "폭투 컷씬도 이상하고".) He goes out round the plate umpire on the ball's side
	# first (straight back he went through him), and comes to it from where he ran.
	var aside := Vector2(side * CATCHER_ROUND.x, CATCHER_ROUND.y)
	var picked := roll + (1.0 if near >= 0.0 else 0.9)
	var reach_to := rest - (rest - aside).normalized() * 0.8
	tl.add("F:C", 0.0, Vector3(CATCHER_AT.x, CATCHER_AT.y, 0.0))
	_run_through(tl, "F:C", [CATCHER_AT, aside, reach_to] as Array[Vector2], 0.4, picked)
	tl.add("ball", picked, Vector3(rest.x, rest.y, 0.04))
	tl.add_pickup("F:C", picked, Vector3(rest.x, rest.y, 0.04))
	var last := picked
	for i: int in 3:
		if runners[i] == "":
			continue
		var start := PlaySim.base_xy(i + 1)
		var bag := PlaySim.base_xy(i + 2)
		var spot := start + (bag - start).normalized() * motion.leads[i]
		var reach := 0.6 + spot.distance_to(bag) / RUNNER_SPEED
		var key := "R:%s" % runners[i]
		tl.add(key, 0.0, Vector3(spot.x, spot.y, 0.0))
		_run_from_standing(tl, key, spot, bag, 0.6, reach)
		last = maxf(last, reach)
	tl.duration = last + 0.3
	return play


## With nobody on, a loose ball stops this far behind the plate (m, nearer to farther), this far
## to its side (m), and takes this long (s) to get there.
const NEAR_ROLL := Vector2(4.5, 8.0)
const NEAR_SIDE := Vector2(2.2, 3.6)
const NEAR_TIME := Vector2(0.9, 1.2)
## The catcher's first steps after a loose ball: out to this side of the plate (m, on the ball's
## side) and back, clear of the plate umpire (0.3 m off the middle, 2.3 m back).
const CATCHER_ROUND := Vector2(1.1, -1.9)


static func _stay(tl: PlayTimeline, key: String, at: Vector2, until: float) -> void:
	tl.add(key, 0.0, Vector3(at.x, at.y, 0.0))
	tl.add(key, until, Vector3(at.x, at.y, 0.0))


## A runner from his lead off `from` to `to`, getting there at `reach` at full stride.
static func _runner(tl: PlayTimeline, id: String, from: int, lead: float, to: int, reach: float) -> void:
	var start := PlaySim.base_xy(from)
	var bag := PlaySim.base_xy(to)
	var spot := start + (bag - start).normalized() * lead
	var leave := reach - spot.distance_to(bag) / RUNNER_SPEED
	var key := "R:%s" % id
	if leave < 0.1:
		# Already on his way when the play opens.
		var on := bag + (spot - bag).normalized() * minf(spot.distance_to(bag), reach * RUNNER_SPEED)
		tl.add(key, 0.0, Vector3(on.x, on.y, 0.0))
		tl.add(key, reach, Vector3(bag.x, bag.y, 0.0))
		return
	tl.add(key, 0.0, Vector3(spot.x, spot.y, 0.0))
	_run_from_standing(tl, key, spot, bag, leave, reach)


## A standing runner's path from `spot` (where he waits until `leave`) to `bag` at `reach`, up to
## speed as run_distance has it.
static func _run_from_standing(tl: PlayTimeline, key: String, spot: Vector2, bag: Vector2, leave: float, reach: float) -> void:
	tl.add(key, leave, Vector3(spot.x, spot.y, 0.0))
	var dist := spot.distance_to(bag)
	var top := top_speed(dist, reach - leave)
	var along := (bag - spot).normalized()
	var k := RUN_KEY_STEP
	while leave + k < reach - RUN_KEY_STEP * 0.5:
		var at := spot + along * run_distance(k, top)
		tl.add(key, leave + k, Vector3(at.x, at.y, 0.0))
		k += RUN_KEY_STEP
	tl.add(key, reach, Vector3(bag.x, bag.y, 0.0))


## A standing start along a path of points, up to speed as run_distance has it, at the last
## point at `reach`.
static func _run_through(tl: PlayTimeline, key: String, points: Array[Vector2], leave: float, reach: float) -> void:
	tl.add(key, leave, Vector3(points[0].x, points[0].y, 0.0))
	var length := 0.0
	for i: int in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
	var top := top_speed(length, reach - leave)
	var k := RUN_KEY_STEP
	while leave + k < reach - RUN_KEY_STEP * 0.5:
		var at := _along(points, run_distance(k, top))
		tl.add(key, leave + k, Vector3(at.x, at.y, 0.0))
		k += RUN_KEY_STEP
	var end := points[points.size() - 1]
	tl.add(key, reach, Vector3(end.x, end.y, 0.0))


## The point `dist` m along a path of points (its end past it).
static func _along(points: Array[Vector2], dist: float) -> Vector2:
	var left := dist
	for i: int in range(1, points.size()):
		var leg := points[i - 1].distance_to(points[i])
		if left <= leg:
			return points[i - 1].move_toward(points[i], left)
		left -= leg
	return points[points.size() - 1]


## Metres covered t s after a standing start, at top speed `top`.
static func run_distance(t: float, top: float) -> float:
	if t <= 0.0:
		return 0.0
	return top * (t - START_TAU * (1.0 - exp(-t / START_TAU)))


## His speed (m/s) t s after a standing start.
static func run_speed(t: float, top: float) -> float:
	return top * (1.0 - exp(-maxf(t, 0.0) / START_TAU))


## The top speed at which a standing start covers `dist` m in `time` s (by default the time
## RUNNER_SPEED takes over it).
static func top_speed(dist: float, time: float = -1.0) -> float:
	if time <= 0.0:
		time = dist / RUNNER_SPEED
	return dist / maxf(time - START_TAU * (1.0 - exp(-time / START_TAU)), 0.01)
