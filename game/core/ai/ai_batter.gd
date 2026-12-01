class_name AiBatter
extends RefCounted
## The computer batter (docs/02 section 8.2), built on how hitters decide (the user, 2026-11-29:
## "as a pitcher, the batters feel crude — research it and do it properly"; before, he swung at
## anything that looked like a strike and put the bat on four chases in five).
##
## 1. He commits before the pitch has broken, judging it by its first part and what he expects:
##    the break he does not see coming (most of a breaking ball's unless he reads its spin) is
##    where it goes from where he thinks — a slider that ends off the plate looked like a strike,
##    a curve that drops in looked like a ball. A better eye reads the spin more often.
## 2. He judges where it will cross by Statcast's swing/take regions — the heart of the zone, its
##    shadow (a ball's width either side of the edge), the chase band, waste — and swings by the
##    region and the count, as hitters do: about 73% of hearts, half the shadows, a quarter of the
##    chases, almost no waste; patient early (29% of first pitches), all but never at 3-0,
##    protecting with two strikes (3-2 the most swings of all). A good eye chases less; early in
##    the count he lets his cold spots go by.
## 3. He swings where he saw it: the unseen break is what he misses by — a whiff over a breaking
##    ball, or the top of it — and he times it for the speed he is geared for (the last pitch
##    pulls him), early on one slower, late on one quicker. A reach off the plate is weaker still.
##
## Measured with tools/contact_profile.gd (plate appearances alone, by pitch and batted ball),
## tools/batter_report.gd (computer against computer), tools/pitch_audit.gd (the player pitching)
## and sim_batch --physical (the league, by count), against the league's: swings at 65-69% of
## strikes and 26-31% of balls, contact on 77-82% of swings, a foul on 16-20% of pitches, 3.8-4.0
## pitches a plate appearance, launch 10-14°, 43-47% on the ground.

enum Region { HEART, SHADOW, CHASE, WASTE }
## Inside the zone this close to its edge is shadow; outside, shadow up to SHADOW_OUT, chase to
## CHASE_OUT, waste beyond; nothing at all is swung at past NEVER (a ball at his head).
const SHADOW_IN := 0.05
const SHADOW_OUT := 0.05
const CHASE_OUT := 0.20
const NEVER := 0.45
## However it looked, a ball that ends this far off is let go (a hitter's whole swing would not
## reach it: swings at balls 30 cm off near the league's 1%).
const NEVER_ACTUAL := 0.30
## Chance of swinging by region, then strikes (0..2), then balls (0..3).
const SWING := [
	# heart
	[[0.63, 0.81, 0.87, 0.08], [0.89, 0.90, 0.92, 0.82], [0.97, 0.98, 0.98, 0.98]],
	# shadow
	[[0.35, 0.48, 0.55, 0.03], [0.60, 0.62, 0.66, 0.52], [0.75, 0.76, 0.77, 0.77]],
	# chase
	[[0.12, 0.17, 0.15, 0.01], [0.23, 0.24, 0.22, 0.15], [0.28, 0.28, 0.26, 0.25]],
	# waste
	[[0.01, 0.02, 0.01, 0.00], [0.03, 0.03, 0.03, 0.02], [0.05, 0.05, 0.04, 0.04]],
]
## How his eye changes his chases and wastes (poor .. good) and his swings at strikes.
const CHASE_BY_EYE := Vector2(0.95, 0.40)
const STRIKE_BY_EYE := Vector2(1.04, 1.14)
## Early in the count (fewer than two strikes) he lets a pitch in one of his cold spots go by this
## much more often.
const COLD_SPOT_TAKE := 0.7
## How much of a pitch's break he does not see coming when he commits: hitters judge a pitch from
## its first part and what they expect of it, so a breaking ball or a change-up whose spin he does
## not read breaks away from where he swings by up to twice UNSEEN_UNREAD of its movement (poor
## eye .. good; any share up to that, evenly), one whose spin he reads (SPIN_READ, poor .. good)
## by up to twice UNSEEN_READ, and a fastball by up to twice UNSEEN_FASTBALL of how it differs
## from the four-seamer he expects (a two-seamer's sink). (Carrying its path on from a point
## 0.15-0.2 s out, as at first, left too little of a slider unseen: the batters put the bat on 85%
## of their chases.)
## (0.42-0.30 before the pitches were fitted to the real ones, 2026-12-01: then a slider broke
## twice as far as a real one and a changeup had no wake; with the real breaks those shares had
## the league hitting .248 with 21% strikeouts, against .262 and 19.8%.)
const UNSEEN_UNREAD := Vector2(0.32, 0.23)
const UNSEEN_READ := 0.05
const UNSEEN_FASTBALL := 0.3
const SPIN_READ := Vector2(0.2, 0.55)
## A big break is easier to pick up (a curve's hump out of the hand): the chance of reading the spin
## grows by this much for each metre the pitch falls under a fastball's line. (Without it the curve
## was missed on 42% of swings, the slider on 19%, the change-up on 11%; MLB about 30-35% each.)
const READ_PER_DROP := 0.5
## A change-up comes out of the hand with a fastball's arm action: its spin is read this much less
## often (it was missed on 16% of swings; MLB 30%).
const OFFSPEED_READ := 0.5
## The movement is against a ball without spin; what he expects is a fastball's, which holds up
## this much (m, the league's four-seamer in this physics). Measured from no spin, a change-up's
## lesser ride looked like more of a drop than it had, he swung under it, and the batted balls
## went up (17-20 degrees, a third on the ground; 2026-11-29): a change-up or a slider dies under
## a fastball's line, and is topped or missed over.
## (0.40 since the pitches were fitted to the real ones, 2026-12-01: the four-seamer's 15.8 in.)
const FASTBALL_RIDE := 0.40
## The break he did not see moves the bat off the ball as a person's aiming error does
## (SwingModel.error_scale): a few centimetres hardly (he tops it), a pitch that dives out of his
## swing in full (he misses over it). Scaled like the rest of his misread, the breaking balls were
## hardly ever missed (curve 16%, slider 12% of swings; MLB 30-35%) and the curves were topped.
const UNSEEN_FORGIVEN := 0.06

## Timing error (standard deviation) as a fraction of the timing window, centred: with the
## swings early on average (0.15 and a heavy fooling) two contacts in three went foul (the user,
## 2026-11-24, "only fouls").
const TIMING_SPREAD := 0.46
## A quicker pitch is harder to time: the spread grows from 0.9 times at 135 km/h to 1.3 times at
## 160 (the hard throwers' whiffs, in the zone too: contact on strikes near the league's 82%).
const SPEED_SPREAD := Vector2(0.95, 1.2)
const SPEED_SPREAD_KMH := Vector2(135.0, 160.0)
## A pitch slower than the speed he is geared for makes him early by this share of the window for
## every 10 km/h of difference, and a quicker one late; less with a good eye.
const FOOLED_PER_10KMH := 0.18
## What he is geared for: the pitcher's fastball, pulled toward the last pitch he saw in this plate
## appearance by this share (a fastball after a curve looks quicker).
const LAST_PITCH_PULL := 0.4
## Batters lead the ball a little on average: they pull more balls than they push, and foul more off
## (at 0.07 the batted balls went 36% to the pull side, the league 40%, and with fewer fouls the
## plate appearances ended before the walks came: 2026-11-29).
const EARLY := 0.16
## Weak spots: worse read and timing there.
const WEAK_READ := 1.5
const WEAK_TIMING := 1.3
## His read of where it will cross besides the break: SwingModel.read_sigma times this.
const READ_SHARE := 0.7
## The bat does not go quite where he reads it: a further error of this share of read_sigma, on its
## own. (The read alone at 0.85, his swings took too many balls for strikes, the walks a sixth
## under the league's; sharpened to 0.7, the batted balls got better with it: 2026-11-29.)
const BAT_SHARE := 0.5
## He aims this far over the middle of the ball (m): hitters stay on top of it. (A small part of the
## batted balls flying at 18-20° with a third on the ground after the batter was redone; most of it
## was the break measured from a ball without spin, FASTBALL_RIDE.)
const AIM_ABOVE := 0.012
## A swing at a ball off the plate is a reach: timing and aim this much worse.
const REACH_TIMING := 1.15
const REACH_AIM := 0.045


## Practice mode: no count, no weak spots.
static func react(duel: PitchDuel, rng: Rng) -> void:
	decide(duel, 1, 1, PackedInt32Array(), duel.decision.type.speed_kmh, rng)


## The speed a batter is geared for: the pitcher's fastball, moved toward the last pitch of this
## plate appearance (none yet: negative).
static func expected_speed(fastball_kmh: float, last_kmh: float) -> float:
	if last_kmh <= 0.0:
		return fastball_kmh
	return lerpf(fastball_kmh, last_kmh, LAST_PITCH_PULL)


## The region a crossing at (x, z) is in.
static func region(zone: StrikeZone, x: float, z: float) -> Region:
	var out := zone.distance_outside(x, z)
	if out > CHASE_OUT:
		return Region.WASTE
	if out > SHADOW_OUT:
		return Region.CHASE
	if out > 0.0:
		return Region.SHADOW
	var inside := minf(zone.half_width - absf(x), minf(z - zone.bottom, zone.top - z))
	return Region.SHADOW if inside < SHADOW_IN else Region.HEART


## The break he does not see coming (UNSEEN_*): where the pitch ends up against where he swings.
static func unseen_break(duel: PitchDuel, eye: float, rng: Rng) -> Vector2:
	var p := duel.pitch
	if p == null:
		return Vector2.ZERO
	var e := RatingScale.norm(eye)
	var share := UNSEEN_FASTBALL
	var off := Vector2(0.0, p.movement.y - FASTBALL_RIDE)
	if duel.decision.type.family != &"fastball":
		var reads := lerpf(SPIN_READ.x, SPIN_READ.y, e) * (OFFSPEED_READ if duel.decision.type.family == &"offspeed" else 1.0) \
			+ READ_PER_DROP * maxf(-off.y, 0.0)
		share = UNSEEN_READ if rng.chance(reads) else lerpf(UNSEEN_UNREAD.x, UNSEEN_UNREAD.y, e)
		off.x = p.movement.x
	return off * share * rng.next_range(0.0, 2.0)


## Call right after the pitch is released. Schedules a swing on the duel, or leaves it alone.
## `expect_kmh` is the speed he is geared for (expected_speed).
static func decide(duel: PitchDuel, balls: int, strikes: int, weak: PackedInt32Array, expect_kmh: float, rng: Rng) -> void:
	var settings := duel.settings
	var crossing := Vector3(duel.pitch.plate_pos.x, Field.PLATE_FRONT_Y, duel.pitch.plate_pos.z)
	var in_weak := weak.has(AiPitcher.cell_of(duel.zone, crossing))
	# Where he thinks it will cross: the break he did not see taken off, and his eye's error.
	var unseen := unseen_break(duel, settings.eye, rng)
	var read := SwingModel.read_sigma(settings, duel.decision.type.family) * READ_SHARE * (WEAK_READ if in_weak else 1.0)
	var misread := Vector2(rng.next_normal(), rng.next_normal()) * read - unseen
	var seen := Vector2(crossing.x, crossing.z) + misread
	var b := mini(balls, 3)
	var s := mini(strikes, 2)
	if duel.zone.distance_outside(seen.x, seen.y) > NEVER or duel.zone.distance_outside(crossing.x, crossing.z) > NEVER_ACTUAL:
		return
	var where := region(duel.zone, seen.x, seen.y)
	var e := RatingScale.norm(settings.eye)
	var chance: float = SWING[where][s][b]
	if where == Region.CHASE or where == Region.WASTE:
		chance *= lerpf(CHASE_BY_EYE.x, CHASE_BY_EYE.y, e)
	else:
		chance = minf(chance * lerpf(STRIKE_BY_EYE.x, STRIKE_BY_EYE.y, e), 0.99)
	if s < 2 and weak.has(AiPitcher.cell_of(duel.zone, Vector3(seen.x, Field.PLATE_FRONT_Y, seen.y))):
		chance *= COLD_SPOT_TAKE
	if not rng.chance(chance):
		return
	# (A full swing for power less often than at first: doubles and home runs ran half again over
	# the league's.)
	var power_share := 0.10 if s == 2 else (0.38 if b > s else 0.26)
	power_share *= lerpf(0.6, 1.4, RatingScale.norm(settings.power))
	var kind := SwingAttempt.Kind.POWER if rng.chance(power_share) else SwingAttempt.Kind.CONTACT
	var window := SwingModel.timing_window(settings, kind)
	# Positive: slower than he expected, so he is early; negative: quicker, so he is late.
	var fooled := (expect_kmh - duel.decision.type.speed_kmh * duel.decision.effort) / 10.0 \
		* FOOLED_PER_10KMH * lerpf(1.3, 0.6, e)
	var reach := not duel.zone.contains(crossing.x, crossing.z, 0.0)
	var kmh := duel.decision.type.speed_kmh * duel.decision.effort
	var quick := lerpf(SPEED_SPREAD.x, SPEED_SPREAD.y, clampf((kmh - SPEED_SPREAD_KMH.x) / (SPEED_SPREAD_KMH.y - SPEED_SPREAD_KMH.x), 0.0, 1.0))
	var spread := TIMING_SPREAD * quick * (WEAK_TIMING if in_weak else 1.0) * (REACH_TIMING if reach else 1.0)
	var contact_time := duel.ideal_contact_time + (rng.next_normal() * spread - fooled - EARLY) * window
	# He swings where he saw it: the unseen break is what he misses by.
	var aim := Vector2(duel.ideal_contact_pos.x, duel.ideal_contact_pos.z + AIM_ABOVE) + misread \
		+ Vector2(rng.next_normal(), rng.next_normal()) * (read / READ_SHARE * BAT_SHARE)
	if reach:
		aim += Vector2(rng.next_normal(), rng.next_normal()) * REACH_AIM
	if not duel.swing_at(contact_time, kind, aim, true):
		return
	# (The duel takes aim_scale of the vertical miss; the rest of a large one is added here.)
	var under := -unseen.y
	var scale := duel.settings.aim_scale
	duel.swing.offset_bias = -under * (SwingModel.error_scale(under, scale, UNSEEN_FORGIVEN) - scale)


## Squares to bunt: only at something near the zone, the bat angled down a line.
static func bunt(duel: PitchDuel, rng: Rng) -> void:
	var seen := Vector2(duel.pitch.plate_pos.x, duel.pitch.plate_pos.z) \
		+ Vector2(rng.next_normal(), rng.next_normal()) * SwingModel.read_sigma(duel.settings, duel.decision.type.family)
	if duel.zone.distance_outside(seen.x, seen.y) > 0.08:
		return
	if not duel.swing_at(duel.ideal_contact_time, SwingAttempt.Kind.BUNT, Vector2(duel.ideal_contact_pos.x, duel.ideal_contact_pos.z), true):
		return
	duel.swing.bunt_angle = rng.next_range(14.0, 26.0) * (1.0 if rng.chance(0.5) else -1.0)


## Two or three of the nine cells of the zone where a batter hits worse, fixed per player.
static func weak_cells(player_id: String) -> PackedInt32Array:
	var rng := Rng.new(hash(player_id) & 0x7fffffff, 17)
	var cells := PackedInt32Array()
	var count := 2 + rng.next_int(2)
	while cells.size() < count:
		var c := rng.next_int(9)
		if not cells.has(c):
			cells.append(c)
	return cells
