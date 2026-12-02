class_name DynamicResolution
extends Node
## Holds the frame rate through heavy shots as released games do (dynamic resolution): when the
## GPU's time a frame runs over its budget, the 3D picture is drawn at fewer pixels — FSR 2 brings
## it up to the screen — and back up when there is room again. A change of size makes the renderer
## build its buffers anew (a frame's hitch, FSR 2's history lost), so it is made at a camera cut,
## where neither shows; only if the frame rate stays down for two seconds without a cut is it
## made at once. Off when FSR 2 is (Settings.upscale 0) or the setting is. Steps down when the GPU
## has been over the budget (92% of a frame) for a second; back up when the time the bigger size
## would take (by its pixels) fits with a tenth to spare, for two seconds.

## Steps of the share of the screen's pixels drawn, and the fewest (FSR 2 "balanced").
const STEP := 0.06
const LOWEST := 0.67
## Frames the GPU's time is averaged over.
const WINDOW := 40
## A camera cut: the camera moved this far (m) or turned this much (radians) in one frame.
const CUT_MOVE := 2.5
const CUT_TURN := 0.35

var enabled := false
## The share set in the settings: never more than it.
var top := 0.88
## The GPU's time a frame allowed (ms): a little under the frame's time at the frame rate aimed at.
var budget_ms := 14.5
var _times := PackedFloat32Array()
var _want := 0.88
var _over := 0.0
var _room := 0.0
var _waiting := 0.0
var _camera: Camera3D
var _camera_at := Transform3D()


func _ready() -> void:
	var vp := get_viewport()
	enabled = Settings.dynamic_resolution and Settings.upscale in [1, 2] and vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2
	top = vp.scaling_3d_scale
	_want = top
	var fps := Settings.fps_limit if Settings.fps_limit > 0 else 60
	budget_ms = 1000.0 / fps * 0.92
	if enabled:
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)


func _process(delta: float) -> void:
	if not enabled:
		return
	var vp := get_viewport()
	var cut := _camera_cut()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	if gpu > 0.0:
		_times.append(gpu)
		if _times.size() > WINDOW:
			_times.remove_at(0)
	if _times.size() >= WINDOW:
		var sum := 0.0
		for t: float in _times:
			sum += t
		var avg := sum / _times.size()
		# Back up a step when the GPU's time at the bigger size — the pixels go as its square —
		# would still be well inside the budget (a step up that went straight back down was a
		# needless change, and the size went down to its least and stayed there: 2026-12-02).
		var up := minf(top, vp.scaling_3d_scale + STEP)
		var at_up := avg * pow(up / maxf(vp.scaling_3d_scale, 0.1), 2.0)
		_over = _over + delta if avg > budget_ms else 0.0
		_room = _room + delta if at_up < budget_ms * 0.9 else 0.0
		if _over > 1.0 and _want > LOWEST + 0.001:
			_want = maxf(LOWEST, _want - STEP)
			_over = 0.0
		elif _room > 2.0 and _want < top - 0.001:
			_want = minf(top, _want + STEP)
			_room = 0.0
	if is_equal_approx(_want, vp.scaling_3d_scale):
		_waiting = 0.0
		return
	_waiting += delta
	var urgent := _want < vp.scaling_3d_scale and _waiting > 3.0
	if cut or urgent:
		# (Reported to the measuring tools: tools/perf_probe.gd.)
		if FrameProbe.enabled:
			print("dynamic_resolution: %.2f -> %.2f (%s)" % [vp.scaling_3d_scale, _want, "cut" if cut else "held down"])
		vp.scaling_3d_scale = _want
		_waiting = 0.0
		# Timed afresh at the new size.
		_times.clear()


## Whether the picture cut to another shot this frame (the camera changed, or jumped).
func _camera_cut() -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var now := cam.global_transform
	var cut := cam != _camera
	if not cut:
		var moved := now.origin.distance_to(_camera_at.origin)
		var turned := now.basis.get_rotation_quaternion().angle_to(_camera_at.basis.get_rotation_quaternion())
		cut = moved > CUT_MOVE or turned > CUT_TURN
	_camera = cam
	_camera_at = now
	return cut
