class_name Growth
extends RefCounted
## Growth points: earned in four fields — batting, fielding, running,
## pitching — only by playing in that field, and spent only on that field's ratings. The next
## point of a rating costs base × (1 + (value − 40) / 20)², a fifth less for the type's
## strengths.


## Points from a game's lines: what the player did at bat, on the bases, in the field (balls he
## handled and errors) and on the mound. Returns field → points.
static func from_game(bat: BattingLine, pitch: PitchingLine, chances: int, errors: int, rules: CareerRules) -> Dictionary[String, float]:
	var out: Dictionary[String, float] = {"batting": 0.0, "fielding": 0.0, "running": 0.0, "pitching": 0.0}
	if bat != null and bat.pa > 0:
		var b: Dictionary = rules.gp["batting"]
		out["batting"] = bat.singles() * float(b.get("single", 0)) + bat.doubles * float(b.get("double", 0)) \
			+ bat.triples * float(b.get("triple", 0)) + bat.home_runs * float(b.get("home_run", 0)) \
			+ (bat.walks + bat.hit_by_pitch) * float(b.get("walk", 0)) + bat.rbi * float(b.get("rbi", 0)) \
			+ bat.pa * float(b.get("plate_appearance", 0))
		var r: Dictionary = rules.gp["running"]
		var on_base := bat.hits + bat.walks + bat.intentional_walks + bat.hit_by_pitch
		out["running"] = bat.stolen_bases * float(r.get("stolen_base", 0)) + bat.runs * float(r.get("run", 0)) + on_base * float(r.get("times_on_base", 0))
	var f: Dictionary = rules.gp["fielding"]
	# Capped: a first baseman's routine putouts would otherwise grow his fielding three times
	# as fast as anyone's.
	out["fielding"] = minf(chances * float(f.get("chance", 0)) + errors * float(f.get("error", 0)), float(f.get("max_per_game", INF)))
	if pitch != null and pitch.outs > 0:
		var p: Dictionary = rules.gp["pitching"]
		var innings := pitch.outs / 3
		var scoreless := maxi(innings - pitch.runs, 0)
		out["pitching"] = pitch.outs * float(p.get("out", 0)) + pitch.strikeouts * float(p.get("strikeout", 0)) \
			+ scoreless * float(p.get("scoreless_inning", 0)) + pitch.wins * float(p.get("win", 0)) \
			+ pitch.saves * float(p.get("save", 0)) + pitch.holds * float(p.get("hold", 0))
	return out


static func add(c: CareerPlayer, points: Dictionary[String, float]) -> void:
	for field: String in points:
		c.gp[field] = float(c.gp.get(field, 0.0)) + points[field]


## Current value of a rating as growth sees it (a pitcher's velocity on the same scale: 140
## km/h is 40 and 162 km/h, about the fastest a man's fastball averages, is 99 — the user,
## 2026-11-23: "even within 99 the velocity must get quite fast").
const VELOCITY_ZERO := 140.0
const VELOCITY_TOP := 162.0
static func value(p: Player, rating: String) -> float:
	match rating:
		"contact":
			return p.batting.contact()
		"power":
			return p.batting.power()
		"eye":
			return p.batting.eye
		"speed":
			return p.batting.speed
		"baserunning":
			return p.batting.baserunning
		"range":
			return p.fielding.range
		"hands":
			return p.fielding.hands
		"arm":
			return p.fielding.arm
		"accuracy":
			return p.fielding.accuracy
		"control":
			return p.pitching.control if p.pitching != null else 0.0
		"stamina":
			return p.pitching.stamina if p.pitching != null else 0.0
		"velocity":
			return 40.0 + (p.pitching.fastball_speed() - VELOCITY_ZERO) * 59.0 / (VELOCITY_TOP - VELOCITY_ZERO) if p.pitching != null else 0.0
		"movement":
			return p.pitching.arsenal[0].movement if p.pitching != null and not p.pitching.arsenal.is_empty() else 0.0
		"command":
			return p.pitching.arsenal[0].command if p.pitching != null and not p.pitching.arsenal.is_empty() else 0.0
	return 0.0


## High up a point is dearer (the user, 2026-11-23: "the top stays 130 for what comes later; for
## now 99 must be very hard to pass, and 90 hard too"; a soak's pitcher had reached 130 at 35).
## Harder by degrees the higher he goes (the user: "gradually harder as it rises — look at other
## games"; The Show's Road to the Show asks more tokens each level up, NBA 2K's MyCAREER more VC
## for each point near the top): from SOFT_WALL — 65 on the engine's scale, 83 as the screens show
## it (RatingScale.shown), where the shown scale begins to squeeze — each point costs twice as
## much again every SOFT_DOUBLING points, so that a shown point costs about 4 at 80, 20 at 85,
## 76 at 90, 247 at 95 and 690 at 99 (in cost_base): from 85 to 90 twice the whole way from 63
## to 85, from 90 to 99 some twenty-five times it. Past 99 (RatingScale.NATURAL) twice again
## every BEYOND_DOUBLING (for later: TOP keeps a career at 99 for now).
const SOFT_WALL := 65.0
const SOFT_DOUBLING := 8.0
const BEYOND_DOUBLING := 1.0
## The highest a career's own work takes a rating, for now: 99 (the user, 2026-11-23: "every
## rating to 99 for now; past it later, with a balance patch"). RatingScale.MAX stays 130 for
## that, and the price past 99 above is kept for it.
const TOP := RatingScale.NATURAL
## A pitcher's points all go to a handful of ratings that make up his overall, a hitter's are
## spread over batting, running and fielding: a pitcher's point costs this much more, so that the
## two reach about the same heights (soaks, 2026-11-23: a starter at 90 by 25 and 94 at his peak
## against a hitter's 85 with points as dear; at 1.5 times still 90 by 26).
const PITCHING_SHARE := 2.2


static func steepness(v: float) -> float:
	var k := 1.0
	if v >= SOFT_WALL:
		k *= pow(2.0, (minf(v, RatingScale.NATURAL) - SOFT_WALL + 1.0) / SOFT_DOUBLING)
	if v >= RatingScale.NATURAL:
		k *= pow(2.0, (v - RatingScale.NATURAL + 1.0) / BEYOND_DOUBLING)
	return k


static func cost(c: CareerPlayer, rating: String, rules: CareerRules) -> float:
	var v := value(c.player, rating)
	var price := rules.cost_base * pow(1.0 + (v - 40.0) / 20.0, 2.0)
	price *= steepness(v)
	if rules.field_of(rating) == "pitching":
		price *= PITCHING_SHARE
	var type := rules.type_by_id(c.type_id)
	if type != null and (type.strengths.has(rating) or (rating == "movement" and type.strengths.has("stuff"))):
		price *= 1.0 - rules.type_discount
	return maxf(price, 1.0)


## What a raise is charged: the cost rounded up to whole points, as the growth screen shows it
## beside the points he has rounded down (shown rounded both ways, 60.6 against 60.8 read "61"
## and "61" while the button stayed off: the design review, 2026-12-01).
static func price(c: CareerPlayer, rating: String, rules: CareerRules) -> int:
	return ceili(cost(c, rating, rules) - 1e-6)


## Points he can spend in a field, as shown: whole points, rounded down.
static func spendable(c: CareerPlayer, field: String) -> int:
	return floori(float(c.gp.get(field, 0.0)) + 1e-6)


## What one more raise makes the rating (km/h for velocity), worked out on a copy of him.
static func after_raise(c: CareerPlayer, rating: String) -> float:
	var copy := c.player.with_form(1.0)
	_step(copy, rating)
	return copy.pitching.fastball_speed() if rating == "velocity" else value(copy, rating)


## Spends the field's points on one point of the rating. False if he has too few points, the
## rating is not his (a hitter's pitching) or it is at the top.
static func raise(c: CareerPlayer, rating: String, rules: CareerRules) -> bool:
	var field := rules.field_of(rating)
	if field == "" or (field == "pitching") != c.is_pitcher():
		return false
	if value(c.player, rating) >= TOP:
		return false
	var charge := price(c, rating, rules)
	if spendable(c, field) < charge:
		return false
	c.gp[field] = float(c.gp[field]) - charge
	_step(c.player, rating)
	return true


## One raise of a rating on a player.
static func _step(player: Player, rating: String) -> void:
	if rating == "stamina":
		player.pitching.stamina = minf(player.pitching.stamina + 1.0, TOP)
	elif rating == "velocity":
		Training.grow(player, PackedStringArray(["velocity"]), 2.5, TOP)
		# (No faster than VELOCITY_TOP.)
		var over := player.pitching.fastball_speed() - VELOCITY_TOP
		if over > 0.0:
			for a: ArsenalPitch in player.pitching.arsenal:
				a.velo_avg -= over
				a.velo_max -= over
	else:
		# The person raises one rating where the engine keeps two (the user: "not too many
		# ratings"): 주력 is speed and base-running sense, 제구 the control of every pitch.
		var keys := PackedStringArray([rating])
		if rating == "speed":
			keys.append("baserunning")
		elif rating == "control":
			keys.append("command")
		Training.grow(player, keys, 1.0, TOP)
