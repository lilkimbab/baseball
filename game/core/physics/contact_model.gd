class_name ContactModel
extends RefCounted
## Bat-ball collision as a closed-form model (docs/03, section 7). The bat is not a physics
## object: the swing is reduced to where and how the barrel meets the ball.


## ball_vel, ball_spin : the pitch at contact.
## bat_speed          : barrel speed at the contact point (m/s).
## attack_rad         : upward angle of the swing path.
## yaw_rad            : how far the bat has rotated past square. Positive = contact out in
##                      front = pulled (toward third base for a right-handed batter).
## offset_up          : height of the ball's centre above the bat's axis (m). Positive = the
##                      bat gets under the ball.
## along_bat          : distance from the tip of the bat to the contact point (m).
static func resolve(cfg: PhysicsConfig, ball_vel: Vector3, ball_spin: Vector3, bat_speed: float,
		attack_rad: float, yaw_rad: float, offset_up: float, along_bat: float, bats_left: bool = false) -> ContactResult:
	var result := ContactResult.new()
	var radius := cfg.ball_radius
	var sin_t := offset_up / (radius + cfg.bat_radius)
	if absf(sin_t) >= 1.0:
		return result

	# The bat turns about a point near the knob: met nearer the hands, the ball meets a slower part of
	# it (2026-11-30: at one speed all along the barrel, a ball off the handle still left at 150 km/h).
	# Toward the tip it is faster, but the efficiency there was set for the ball's speed as a whole.
	if cfg.swing_radius > 0.0 and along_bat > cfg.sweet_spot_from_tip:
		bat_speed *= maxf(cfg.swing_radius - (along_bat - cfg.sweet_spot_from_tip), 0.0) / cfg.swing_radius
	var yaw := -yaw_rad if bats_left else yaw_rad
	var axis := Vector3(cos(yaw), sin(yaw), 0.0)
	var forward := Vector3(0.0, 0.0, 1.0).cross(axis).normalized()
	var bat_vel := forward * (bat_speed * cos(attack_rad)) + Vector3(0.0, 0.0, bat_speed * sin(attack_rad))
	var n := (forward * sqrt(1.0 - sin_t * sin_t) + Vector3(0.0, 0.0, sin_t)).normalized()

	var rel := ball_vel - bat_vel
	var vn := rel.dot(n)
	if vn >= 0.0:
		return result
	var rel_t := rel - n * vn
	var slip := rel_t + ball_spin.cross(n * -radius) * cfg.spin_memory
	var grip := cfg.friction_transfer
	var out_rel := n * (-cfg.bat_efficiency(along_bat) * vn) + rel_t - slip * (2.0 / 7.0 * grip)

	result.made_contact = true
	result.velocity = bat_vel + out_rel
	result.spin = ball_spin * cfg.spin_memory + n.cross(slip) * (5.0 / 7.0 * grip / radius)
	# The ball slides along the barrel when the bat meets it at an angle; that slide grips less than
	# the roll up or down the barrel does (side_spin_share): in full, a ball pulled or pushed 34°
	# had 1300 rpm of hook or slice against 1100 of backspin, and a line drive curved 5-10° on its
	# way, into the corners (2026-11-29; measured batted balls tilt their spin 20-30°). At 0.3 a line
	# drive pulled 33° has about 520 rpm of hook against 1300 of backspin: a tilt of 22°.
	result.spin.z *= cfg.side_spin_share
	return result


## Barrel speed (m/s) at the sweet spot from the power rating (1-99), docs/03 section 7.2.
static func bat_speed_from_power(power: float) -> float:
	return lerpf(104.5, 128.5, clampf(power / 100.0, 0.0, 1.0)) / 3.6
