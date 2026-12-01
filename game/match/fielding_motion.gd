class_name FieldingMotion
extends RefCounted
## Fielding recorded from video (tools/mocap/extract_video.py into
## content-local/animations/fielding): a ground ball fielded and thrown on in one motion, in
## place of the key poses (the user, 2026-12-01: "take all the key poses out and use real
## motion"). MatchScene plays one between a fielder's catch and his throw, timed so the
## recorded catch falls on the ball's arrival and the recorded release on the play's.

const DIR := "animations/fielding"


## One recorded ground ball and throw, with what MatchScene needs to fit it to a play.
class FieldThrow:
	var clip: JointClip
	## Seconds into the clip: the ball taken, the hands together (the ball out of the glove
	## into the throwing hand) and let go.
	var catch_at := 0.0
	var hands_join := 0.0
	var release := 0.0
	## Headings (radians about +Y, positive to the figure's left, from the clip's -Z) of the
	## glove at the catch, seen from the hips, and of the throw: the stride from the back foot
	## to the front one at the release.
	var catch_yaw := 0.0
	var throw_yaw := 0.0


var field_throws: Array[FieldThrow] = []
## Fly balls taken over the head with both hands and brought down (no throw: its release is
## the end of the recording, its throw heading the catch's).
var fly_catches: Array[FieldThrow] = []

static var _shared: FieldingMotion
static var _tried := false


## The shared library, or null when the local content pack has no recorded fielding.
static func shared() -> FieldingMotion:
	if not _tried:
		_tried = true
		var lib := FieldingMotion.new()
		if lib._load():
			_shared = lib
	return _shared


func _load() -> bool:
	var dir := MotionLibrary.pack_root().path_join(DIR)
	if not DirAccess.dir_exists_absolute(dir):
		return false
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".json"):
			continue
		var clip := JointClip.load_file(dir.path_join(file))
		if clip == null or not clip.events.has(&"catch"):
			continue
		if clip.kind == &"field_throw" and clip.events.has(&"release"):
			field_throws.append(read_field_throw(clip))
		elif clip.kind == &"catch_fly":
			var f := FieldThrow.new()
			f.clip = clip
			f.catch_at = clip.event(&"catch")
			f.release = clip.duration
			f.hands_join = INF
			var at_catch := clip.sample(f.catch_at)
			# Square to the ball: the way the hips face as he takes it (across them, turned a
			# quarter to the left).
			f.catch_yaw = heading((at_catch[&"RightUpperLeg"] - at_catch[&"LeftUpperLeg"]).rotated(Vector3.UP, PI * 0.5))
			f.throw_yaw = f.catch_yaw
			fly_catches.append(f)
	return not field_throws.is_empty() or not fly_catches.is_empty()


static func read_field_throw(clip: JointClip) -> FieldThrow:
	var f := FieldThrow.new()
	f.clip = clip
	f.catch_at = clip.event(&"catch")
	f.release = clip.event(&"release")
	var at_catch := clip.sample(f.catch_at)
	var hips := at_catch[&"LeftUpperLeg"].lerp(at_catch[&"RightUpperLeg"], 0.5)
	f.catch_yaw = heading(at_catch[&"LeftHand"] - hips)
	var at_release := clip.sample(f.release)
	f.throw_yaw = heading(at_release[&"LeftFoot"] - at_release[&"RightFoot"])
	# The hands closest together between the catch and the release.
	f.hands_join = clip.event(&"hands_join", -1.0)
	if f.hands_join < 0.0:
		var nearest := INF
		var t := f.catch_at
		while t < f.release:
			var frame := clip.sample(t)
			var gap := frame[&"LeftHand"].distance_to(frame[&"RightHand"])
			if gap < nearest:
				nearest = gap
				f.hands_join = t
			t += 0.02
	return f


## Heading of a direction in the figure's space: 0 straight ahead (-Z), positive to its left.
static func heading(d: Vector3) -> float:
	return atan2(-d.x, -d.z)


## The recording whose own turn from catch to throw is nearest `turn` (radians, positive to the
## left), so the least of the turn has to be made up by turning the whole figure.
func field_throw_for(turn: float) -> FieldThrow:
	var best: FieldThrow = null
	var best_gap := INF
	for f: FieldThrow in field_throws:
		var gap := absf(wrapf(turn - (f.throw_yaw - f.catch_yaw), -PI, PI))
		if gap < best_gap:
			best_gap = gap
			best = f
	return best
