extends SceneTree
## Fits each catalogue pitch to how the real pitch moves (docs/03 section 5.4): for a target
## movement at the plate (MLB pitch tracking, 2024, right-handers' averages: induced vertical
## break and horizontal break in inches, from release to the plate, as the game measures its
## own movement), the spin direction and the share of the spin that bends the ball are searched
## with the game's own flight model, at the pitch's own speed and the real average spin rate.
## Pitches the seam-shifted wake moves (sinkers, changeups, splitters, forkballs, screwballs)
## keep the real share of active spin and the wake makes up the rest.
##
##   godot --headless --path game --script res://tools/pitch_calibrate.gd [-- --write]
##
## Prints each pitch: before and after, and the fitted values; --write puts them in
## data/pitch_types.json.

const RELEASE := Vector3(-0.55, 16.76, 1.80)
const PLATE := Vector3(0.0, Field.PLATE_FRONT_Y, 0.75)
const IN := 0.0254
## Spread between pitchers of a type (inches, one standard deviation): across the break and
## along it (MLB 2024 right-handers: 2.3-4.1 in IVB and HB by type).
const ACROSS := 3.0
const ALONG := 2.0

## id -> [spin rpm, active share (real, or the start of the search), IVB in, HB in toward first
## base (glove side for a right-hander; arm side negative), wake: true = the wake makes up the
## rest, the spin's share kept].
const TARGETS := {
	&"four_seam": [2280.0, 0.89, 15.8, -7.5, false],
	&"two_seam": [2200.0, 0.88, 10.5, -13.5, true],
	&"sinker": [2180.0, 0.86, 7.2, -14.9, true],
	&"cutter": [2370.0, 0.47, 8.4, 3.0, false],
	&"slider": [2410.0, 0.32, 1.7, 4.6, false],
	&"sweeper": [2550.0, 0.50, 1.2, 13.9, false],
	&"curve": [2500.0, 0.71, -10.1, 9.5, false],
	&"knuckle_curve": [2550.0, 0.75, -11.0, 7.0, false],
	&"slurve": [2460.0, 0.54, -5.0, 13.6, false],
	&"changeup": [1790.0, 0.90, 4.8, -14.2, true],
	&"splitter": [1340.0, 0.83, 2.5, -10.7, true],
	&"forkball": [1000.0, 0.70, 0.0, -7.0, true],
	&"screwball": [1900.0, 0.85, -4.0, -13.0, true],
	# Grown pitches (career): the better end of the real spread.
	&"rising_fastball": [2550.0, 0.95, 19.0, -6.5, false],
	&"hard_slider": [2450.0, 0.25, 3.0, 2.5, false],
	&"power_curve": [2750.0, 0.78, -14.5, 9.5, false],
	&"circle_change": [1800.0, 0.92, 3.5, -16.5, true],
}


func _initialize() -> void:
	var cfg := PhysicsConfigIO.load_default()
	var catalog := PitchCatalogIO.load_default()
	var write := OS.get_cmdline_user_args().has("--write")
	var fitted := {}
	for id: StringName in TARGETS:
		var t: Array = TARGETS[id]
		var type: PitchType = catalog[id]
		var before := PitchModel.throw_type(cfg, type, RELEASE, PLATE).movement / IN
		var want := Vector2(float(t[3]), float(t[2])) * IN
		var fit := PitchType.new()
		fit.speed_kmh = type.speed_kmh
		fit.spin_rpm = float(t[0])
		fit.efficiency = float(t[1])
		fit.tilt_deg = rad_to_deg(atan2(want.x, want.y))
		if bool(t[4]):
			fit.tilt_deg = type.tilt_deg
			fit.ssw_deg = type.ssw_deg
			_fit_wake(cfg, fit, want)
		else:
			_fit_spin(cfg, fit, want)
		var after := PitchModel.throw_type(cfg, fit, RELEASE, PLATE).movement / IN
		print("pitch_calibrate: %-16s before IVB %+5.1f HB %+5.1f  ->  IVB %+5.1f HB %+5.1f (want %+5.1f %+5.1f)  spin %4.0f eff %.2f tilt %+6.1f ssw %.2f @ %+6.1f" % [id, before.y, before.x, after.y, after.x, float(t[2]), float(t[3]), fit.spin_rpm, fit.efficiency, fit.tilt_deg, fit.ssw_accel, fit.ssw_deg])
		# One pitcher's from another's: about ACROSS inches across the break and ALONG along it
		# (pitch tracking's spread for every type), as spin direction and active share. The spin's
		# part of the movement is what they bend (the wake is the type's).
		var spun := PitchType.new()
		spun.speed_kmh = fit.speed_kmh
		spun.spin_rpm = fit.spin_rpm
		spun.efficiency = fit.efficiency
		spun.tilt_deg = fit.tilt_deg
		var spin_move := PitchModel.throw_type(cfg, spun, RELEASE, PLATE).movement.length() / IN
		var tilt_sd := minf(rad_to_deg(atan(ACROSS / maxf(spin_move, 0.5))), 35.0)
		var efficiency_sd := minf(ALONG / maxf(spin_move, 0.5), 0.6)
		fitted[String(id)] = {"spin_rpm": roundf(fit.spin_rpm), "efficiency": snappedf(fit.efficiency, 0.001), "tilt_deg": snappedf(fit.tilt_deg, 0.1), "ssw_accel": snappedf(fit.ssw_accel, 0.01), "ssw_deg": snappedf(fit.ssw_deg, 0.1), "tilt_sd": snappedf(tilt_sd, 0.1), "efficiency_sd": snappedf(efficiency_sd, 0.01)}
	if write:
		var path := "res://data/pitch_types.json"
		var data := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
		for entry: Dictionary in data["types"]:
			if fitted.has(entry["id"]):
				var f: Dictionary = fitted[entry["id"]]
				for key: String in f:
					if key.begins_with("ssw") and float(f["ssw_accel"]) == 0.0:
						entry.erase(key)
						continue
					entry[key] = f[key]
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(_whole(data), "  ", false) + "\n")
		print("pitch_calibrate: wrote ", path)
	quit()


## Spin direction and active share for a pitch the spin alone moves.
func _fit_spin(cfg: PhysicsConfig, fit: PitchType, want: Vector2) -> void:
	for i: int in 30:
		var m := PitchModel.throw_type(cfg, fit, RELEASE, PLATE).movement
		var turn := rad_to_deg(want.angle() - m.angle())
		fit.tilt_deg -= turn
		if m.length() > 1e-4:
			fit.efficiency = clampf(fit.efficiency * want.length() / m.length(), 0.03, 1.0)


## The wake for a pitch whose spin share is kept: the push that makes up what the spin leaves.
func _fit_wake(cfg: PhysicsConfig, fit: PitchType, want: Vector2) -> void:
	fit.ssw_accel = 0.0
	var spin_only := PitchModel.throw_type(cfg, fit, RELEASE, PLATE).movement
	var rest := want - spin_only
	# The wake's direction as tilt measures it (0 up, +90 toward first base).
	fit.ssw_deg = rad_to_deg(atan2(rest.x, rest.y))
	fit.ssw_accel = 1.0
	for i: int in 30:
		var m := PitchModel.throw_type(cfg, fit, RELEASE, PLATE).movement
		var gave := m - spin_only
		var need := want - spin_only
		if gave.length() < 1e-5:
			break
		var turn := rad_to_deg(Vector2(need.y, need.x).angle() - Vector2(gave.y, gave.x).angle())
		fit.ssw_deg += turn
		fit.ssw_accel = maxf(fit.ssw_accel * need.length() / gave.length(), 0.0)


## Numbers with nothing after the point written as whole numbers (the file's own style: JSON
## reads every number back as a float).
static func _whole(value: Variant) -> Variant:
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _whole(value[key])
		return out
	if value is Array:
		return (value as Array).map(func(v: Variant) -> Variant: return _whole(v))
	if value is float and is_equal_approx(value, roundf(value)):
		return int(value)
	return value

