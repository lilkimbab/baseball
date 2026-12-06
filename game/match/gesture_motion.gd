class_name GestureMotion
extends RefCounted
## Gestures recorded from video (tools/mocap/extract_video.py into
## content-local/animations/gestures): the umpires' set stance and their calls, in place of
## the key poses (the user, 2026-12-01: "change the rest of the key poses to video too").
## A clip is named for what it shows (umpire_out, umpire_safe ...); a "start" event marks the
## moment the gesture begins, and a clip of kind gesture_loop (a stance held) is played back
## and forth for as long as it is wanted.

const DIR := "animations/gestures"

var clips: Dictionary[StringName, JointClip] = {}

static var _shared: GestureMotion
static var _tried := false


## The shared library, or null when the local content pack has no recorded gestures.
static func shared() -> GestureMotion:
	if not _tried:
		_tried = true
		var lib := GestureMotion.new()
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
		if clip != null:
			clips[StringName(file.get_basename())] = clip
	return not clips.is_empty()


func has(name: StringName) -> bool:
	return clips.has(name)


## How much faster than recorded a gesture is played: the drills it was taken from are shown at
## a teaching pace, slower than in a game (the user, 2026-12-02: "match them to the real game's
## speed — they are demonstrations"). Measured against a game broadcast at 60 frames a second:
## a slide from the drop to the bag about 0.45–0.55 s; a runner's pivot and crossover off his
## lead about 0.3 s. (The tag at a bag is fitted to the play's own catch and tag.)
const RATE := {&"slide_feet_first": 1.25, &"steal_start": 1.45}

## Seconds of a gesture_cycle's end blended into its start.
const CYCLE_BLEND := 0.4


static func rate_of(name: StringName) -> float:
	return float(RATE.get(name, 1.0))


## Seconds (as played) between two of a gesture's events.
func seconds(name: StringName, from_event: StringName, to_event: StringName) -> float:
	var clip := clips[name]
	return (clip.event(to_event) - clip.event(from_event)) / rate_of(name)


## The gesture's frame `t` seconds after it starts (its "start" event; a held stance at any t,
## going back and forth through its recording so it never jumps back to the beginning).
func frame(name: StringName, t: float) -> Dictionary[StringName, Vector3]:
	var clip := clips[name]
	if clip.kind == &"gesture_loop":
		return clip.sample(pingpong(t, clip.duration))
	# (A jump played forward again and again: played back and forth, he would come down out of
	# the air backwards.) Its last CYCLE_BLEND s are blended into its first, the arms of the
	# recorded hops ending up to 0.67 m from where they began.
	if clip.kind == &"gesture_cycle":
		var span := clip.duration - CYCLE_BLEND
		var u := fposmod(t, span)
		if u >= CYCLE_BLEND:
			return clip.sample(u)
		var from := clip.sample(u + span)
		var to := clip.sample(u)
		var w := smoothstep(0.0, 1.0, u / CYCLE_BLEND)
		for j: StringName in to:
			to[j] = from[j].lerp(to[j], w)
		return to
	return clip.sample(clip.event(&"start") + t * rate_of(name))
