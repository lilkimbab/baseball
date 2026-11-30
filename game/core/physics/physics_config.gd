class_name PhysicsConfig
extends RefCounted
## Physical constants for the ball, air, bat contact and playing surfaces.
## Values live in data/physics.json; PhysicsConfigIO fills this object.

var ball_mass := 0.0
var ball_radius := 0.0
var air_density := 0.0
var gravity := 0.0

var cd0 := 0.0
var cd_per_1000_rpm := 0.0
var cl0 := 0.0
var cl1 := 0.0
var cl2 := 0.0
var spin_decay_tau := 0.0
## Batted balls (docs/03 section 4.2): Nathan's fit to Statcast.
var bat_cd0 := 0.0
var bat_cd_per_mph := 0.0
var bat_cd_spin := 0.0
var bat_cl_a := 0.0
var bat_cl_b := 0.0

var bat_radius := 0.0
var efficiency_max := 0.0
var efficiency_min := 0.0
var sweet_spot_from_tip := 0.0
var sweet_spot_width := 0.0
var friction_transfer := 0.0
var spin_memory := 0.0
## Share of the spin about the upright axis (hook and slice) the collision gives that the ball keeps.
var side_spin_share := 1.0
## Distance (m) from the point the bat turns about at contact (near the knob) to its sweet spot; a
## ball met nearer the hands meets a slower part of the bat. 0 = the whole barrel at the sweet
## spot's speed.
var swing_radius := 0.0

var surfaces: Dictionary[StringName, SurfaceParams] = {}

## rho * A / (2 m): multiplies Cd |v| v and Cl |v|^2. Set by finalize().
var aero_k := 0.0

var _fallback_surface := SurfaceParams.new()
## The flight constants in the order the native physics takes them (NativePhysics), set by
## finalize().
var native := PackedFloat64Array()
## The wind over the field (m/s, field coordinates: x toward first base, y toward centre
## field), the same everywhere and at every height (docs/03: v − v_wind in the air terms).
## It carries batted balls; a pitch is aimed and thrown as if the air were still (over 18 m
## the wind moves it a centimetre or two). Weather.physics sets it for a game.
var wind := Vector3.ZERO


## A separate copy (for a different day's air, say).
func duplicate_config() -> PhysicsConfig:
	var c := PhysicsConfig.new()
	for prop: Dictionary in get_property_list():
		var name: String = prop["name"]
		if (int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
			c.set(name, get(name))
	return c


## Computes derived values. Call once after the fields are filled.
func finalize() -> void:
	aero_k = air_density * PI * ball_radius * ball_radius / (2.0 * ball_mass)
	native = PackedFloat64Array([aero_k, cd0, cd_per_1000_rpm, ball_radius, cl0, cl1, cl2, gravity, spin_decay_tau,
		bat_cd_spin, bat_cl_a, bat_cl_b])


func surface(surface_name: StringName) -> SurfaceParams:
	var found: SurfaceParams = surfaces.get(surface_name)
	if found == null:
		push_error("PhysicsConfig: unknown surface '%s'" % surface_name)
		return _fallback_surface
	return found


## Collision efficiency of the bat at a point `along_bat` metres from the tip (docs/03, 7.2).
func bat_efficiency(along_bat: float) -> float:
	var off := (along_bat - sweet_spot_from_tip) / sweet_spot_width
	return clampf(efficiency_max * (1.0 - off * off), efficiency_min, efficiency_max)
