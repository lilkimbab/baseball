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


## The gesture's frame `t` seconds after it starts (its "start" event; a held stance at any t,
## going back and forth through its recording so it never jumps back to the beginning).
func frame(name: StringName, t: float) -> Dictionary[StringName, Vector3]:
	var clip := clips[name]
	if clip.kind == &"gesture_loop":
		return clip.sample(pingpong(t, clip.duration))
	return clip.sample(clip.event(&"start") + t)
