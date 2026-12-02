class_name FrameProbe
extends RefCounted
## Where a frame's script time goes: named spans of the main loop, added up over a run and
## reported per frame (tools/perf_probe.gd --sections). Off unless a tool turns it on; then
## each span costs two clock reads.
##
##   var t := FrameProbe.now()
##   ...work...
##   FrameProbe.add(&"crowd", t)

static var enabled := false
static var _usec: Dictionary[StringName, int] = {}
static var _calls: Dictionary[StringName, int] = {}
## This frame's spans alone (for the slow frames: what they were spent on).
static var _frame: Dictionary[StringName, int] = {}


static func now() -> int:
	return Time.get_ticks_usec() if enabled else 0


static func add(section: StringName, since: int) -> void:
	if not enabled:
		return
	var spent := Time.get_ticks_usec() - since
	_usec[section] = int(_usec.get(section, 0)) + spent
	_calls[section] = int(_calls.get(section, 0)) + 1
	_frame[section] = int(_frame.get(section, 0)) + spent


## The last frame's spans over a millisecond, the costliest first, and a new frame begun.
static func last_frame() -> String:
	var names := _frame.keys()
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return _frame[a] > _frame[b])
	var parts := PackedStringArray()
	for n: StringName in names:
		if _frame[n] >= 1000:
			parts.append("%s %.0fms" % [n, _frame[n] / 1000.0])
	_frame.clear()
	return ", ".join(parts)


static func reset() -> void:
	_usec.clear()
	_calls.clear()


## Each span's average time a frame (ms), the costliest first.
static func report(frames: int) -> String:
	var names := _usec.keys()
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return _usec[a] > _usec[b])
	var lines := PackedStringArray()
	for n: StringName in names:
		lines.append("frame_probe: %-22s %6.2f ms/frame  (%d calls)" % [n, _usec[n] / 1000.0 / maxf(frames, 1.0), _calls[n]])
	return "\n".join(lines)
