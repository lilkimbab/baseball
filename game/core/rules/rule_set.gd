class_name RuleSet
extends RefCounted
## Rules a game is played under. Defaults are the KBO's for 2026 (docs/09 section 5).

var innings := 9
## Last inning played before a tie is called. 0 = play until someone wins.
var extra_inning_limit := 11
var designated_hitter := true
## An intentional walk is given without pitches.
var auto_intentional_walk := true
## Automatic strike zone: top and bottom as a share of the batter's height, and how far it
## reaches past each side of the plate (m).
var zone_top_ratio := 0.5575
var zone_bottom_ratio := 0.2704
var zone_side_margin := 0.02
## Seconds: pitch clock with the bases empty and with runners on, between batters, by which
## the batter must be ready, and between innings or for a pitching change.
var pitch_clock_empty := 18
var pitch_clock_runners := 23
var between_batters := 33
var batter_ready := 8
var inning_break := 130
var batter_timeouts := 2
## Players dressed for a game and registered for the club.
var active_roster := 28
var registered_roster := 29
## Foreign players a club may register, and Asia-quota players besides them (KBO 2026).
var foreign_players := 3
var asia_quota := 1
## The table's percentage counts a tie as a loss (wins over games: the KBO of 2009) instead of
## leaving ties out (wins over wins and losses).
var ties_as_losses := false
## Called games by the margin (the mercy rule), each [inning, runs]: from the end of that inning
## on (or as soon as the home side holds the lead in its half), a lead of so many runs ends the
## game. The KBO's first and second teams have none (only weather calls a game); the high
## schools': a weekend league's games at seven runs after seven innings, a national tournament's
## (the 왕중왕전) ten after five and seven after seven (the user, 2026-12-02: "called by the
## rules when the margin is large enough"). In the postseason `mercy_postseason` if given.
var mercy: Array = []
var mercy_postseason: Array = []


static func kbo_2026() -> RuleSet:
	return RuleSet.new()


## High school baseball (the KBSA's): the weekend league's mercy rule, the national
## tournament's for its playoff.
static func high_school() -> RuleSet:
	var rules := RuleSet.new()
	rules.mercy = [[7, 7]]
	rules.mercy_postseason = [[5, 10], [7, 7]]
	return rules


## Whether a lead of `lead` runs (either side's) ends the game now, at the end of `inning`'s
## half (`top`) or after it.
func mercy_called(inning: int, lead: int) -> bool:
	for rule: Array in mercy:
		if inning >= int(rule[0]) and absi(lead) >= int(rule[1]):
			return true
	return false


## A shortened game (3 or 6 innings) under otherwise the same rules. Extra innings stay two
## beyond the regulation length, as in the full game.
static func short_game(innings_count: int) -> RuleSet:
	var rules := RuleSet.new()
	rules.innings = innings_count
	rules.extra_inning_limit = innings_count + 2
	return rules


## Innings a starting pitcher must pitch to be the winning pitcher: five in a nine-inning
## game, in proportion in a shorter one.
func starter_win_innings() -> int:
	return maxi(roundi(innings * 5.0 / 9.0), 1)
