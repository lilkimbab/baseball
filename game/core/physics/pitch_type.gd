class_name PitchType
extends RefCounted
## Reference definition of a pitch type (data/pitch_types.json). Values describe a
## right-handed, over-the-top delivery; a pitcher's own pitches scale them.

var id: StringName = &""
var label := ""
var family: StringName = &""
var speed_kmh := 0.0
var spin_rpm := 0.0
## Share of the spin that is perpendicular to the flight path and so bends the ball, 0..1.
var efficiency := 1.0
## Direction of the Magnus force seen by the catcher: 0 = up, +90 = toward first base.
var tilt_deg := 0.0
## Seam-shifted wake (Smith & Smith 2021): a push (m/s²) the spin does not explain, from
## where the seams sit in the airflow, and its direction measured like tilt_deg. Sinkers,
## changeups and splitters have it; the pitcher's own feel for it scales it.
var ssw_accel := 0.0
var ssw_deg := 0.0
## A knuckleball's flutter (m/s²): thrown with almost no spin, the ball is pushed this hard one
## way and another as the seams turn into the air, never the same twice (PitchDuel).
var knuckle := 0.0
## How far one pitcher's pitch of this kind differs from another's (MLB pitch tracking, 2024:
## about 3 inches either way across the break and 2 along it, whatever the pitch): the spread of
## the spin direction (degrees) and of the active share (a fraction of it), one standard
## deviation each. AiPitcher.options_for draws each pitcher's own from his id.
var tilt_sd := 0.0
var efficiency_sd := 0.0
