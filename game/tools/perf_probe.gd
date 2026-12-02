extends SceneTree
## Runs a scene for a fixed time and reports frame-rate statistics, then quits.
##
##   godot --path game --disable-vsync --script res://tools/perf_probe.gd -- --scene res://match/duel.tscn --seconds 5
##
## Options: --scene <res path>  --seconds <n, default 5>  --warmup <seconds, default 1>
## Run on the machine and GPU you care about (Windows for this project); software
## rendering under WSL says nothing about real performance.

var _seconds := 5.0
var _warmup := 1.0
var _elapsed := 0.0
var _frame_ms: PackedFloat32Array = PackedFloat32Array()
## Each frame's script time (process + physics) and the GPU's time, to tell which one stutters.
var _cpu_ms: PackedFloat32Array = PackedFloat32Array()
var _gpu_ms: PackedFloat32Array = PackedFloat32Array()
var _render_ms: PackedFloat32Array = PackedFloat32Array()
## --hide-hud: the drawn HUD layers kept hidden, to weigh what drawing them costs; --hide
## <Class,Class>: only those layers.
var _hide_hud := false
## Frames longer than this (s) are listed with what they were spent on (--slow <ms>).
var _slow := 0.04
var _slow_last := false
var _nodes_before := 0
## Frames, their time and the GPU's (ms) by what was on the screen.
var _parts: Dictionary = {}
## --off shadow,ssao,glow,fog,msaa,crowd,players,park,ui,scale: things switched off a second
## before the measuring starts, to weigh what each costs (GPU time especially).
var _off := PackedStringArray()
var _ab := PackedStringArray()
var _ab_on := false
var _ab_clock := 0.0
## [frames, frame ms, gpu ms] with the changes off (0) and on (1).
var _ab_sums := [[0, 0.0, 0.0], [0, 0.0, 0.0]]
var _ab_hidden: Array[Node3D] = []
## The GPU's time in each of the renderer's passes (its own timestamps), added up (ms).
var _pass_ms: Dictionary = {}
var _pass_frames := 0
var _process_ms := 0.0
var _physics_ms := 0.0
var _draw_calls := 0.0
var _primitives := 0.0
var _objects := 0.0
var _hide := PackedStringArray()


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	var scene_path: String = args.get("scene", "res://match/duel.tscn")
	_seconds = float(str(args.get("seconds", "5")))
	_warmup = float(str(args.get("warmup", "1")))
	_hide_hud = args.has("hide-hud")
	_slow = float(str(args.get("slow", "40"))) / 1000.0
	# --sections: where the script time goes (FrameProbe spans in the main loop).
	FrameProbe.enabled = args.has("sections")
	if args.has("off"):
		_off = str(args["off"]).split(",")
	# --ab <changes>: the same changes as --off, switched on and off every two seconds while
	# measuring, each state's frames counted apart (fair against the machine warming up).
	if args.has("ab"):
		_ab = str(args["ab"]).split(",")
	if args.has("hide"):
		_hide = str(args["hide"]).split(",")
	# --hud-look classic|game: the match's broadcast graphics in that look (HudCanvas.look).
	HudCanvas.look = StringName(str(args.get("hud-look", String(HudCanvas.look))))

	# --no-drs: the game without dynamic resolution (DynamicResolution), to weigh it.
	if args.has("no-drs"):
		Settings.ensure_loaded()
		Settings.dynamic_resolution = false
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("perf_probe: cannot load scene %s" % scene_path)
		quit(1)
		return
	root.add_child(packed.instantiate())
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)


func _process(delta: float) -> bool:
	_elapsed += delta
	if _hide_hud or not _hide.is_empty():
		for n: Node in root.find_children("*", "Control", true, false):
			if n is HudCanvas and (_hide_hud or _hide.has((n.get_script() as Script).get_global_name())):
				(n as Control).visible = false
	if _elapsed < _warmup:
		FrameProbe.reset()
		if not _off.is_empty() and _elapsed > _warmup - 1.0:
			_switch_off()
		return false
	_frame_ms.append(delta * 1000.0)
	if not _ab.is_empty():
		_ab_step(delta)
	# Frames by what was on the screen: the broadcast's segment, or the plain game.
	var scene_now := root.get_child(root.get_child_count() - 1)
	var part := "game"
	if scene_now is MatchScene:
		var mm := scene_now as MatchScene
		if mm.broadcast.current != null:
			part = Broadcast.Kind.keys()[mm.broadcast.current.kind]
		elif mm._play_time >= 0.0:
			part = "PLAY"
	var acc: Array = _parts.get(part, [0, 0.0, 0.0])
	_parts[part] = [int(acc[0]) + 1, float(acc[1]) + delta * 1000.0, float(acc[2]) + RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())]
	_gpu_passes()
	# The frame after a slow one: what the engine says that one took (its monitors lag a frame).
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	if _slow_last:
		print("  after: process %.0fms physics %.0fms nodes %+d objects %d orphans %d" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, nodes - _nodes_before, Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	_slow_last = delta > _slow
	_nodes_before = nodes
	# (Every viewport timed from the start, so a slow frame can say which drew what.)
	if _frame_ms.size() == 1:
		_viewport_times()
	if delta <= _slow and FrameProbe.enabled:
		FrameProbe.last_frame()
	if delta > _slow:
		var what := ""
		var scene := root.get_child(root.get_child_count() - 1)
		if scene is MatchScene:
			var m := scene as MatchScene
			what = "log %d '%s' seg %s play %s" % [m.log.size(), str(m.log[-1]) if not m.log.is_empty() else "", Broadcast.Kind.keys()[m.broadcast.current.kind] if m.broadcast.current != null else "-", m._play_time >= 0.0]
		print("frame %.0fms at %.1fs %s | %s%s" % [delta * 1000.0, _elapsed, what, FrameProbe.last_frame(), _viewport_times()])
	_cpu_ms.append((Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
	_process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_physics_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_draw_calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_objects += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	_render_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu())
	if _elapsed < _warmup + _seconds:
		return false

	var sorted := _frame_ms.duplicate()
	sorted.sort()
	var total := 0.0
	for ms: float in sorted:
		total += ms
	var count := sorted.size()
	var avg_ms := total / maxf(float(count), 1.0)
	var p99_ms: float = sorted[mini(count - 1, int(float(count) * 0.99))]
	var size := DisplayServer.window_get_size()
	print("perf_probe: frames=%d avg=%.2fms (%.0f fps) p99=%.2fms (%.0f fps) window=%dx%d renderer=%s adapter=%s" % [
		count, avg_ms, 1000.0 / avg_ms, p99_ms, 1000.0 / p99_ms, size.x, size.y,
		RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name(),
	])
	# The hitches (the user, 2026-11-23: "it stutters a little"): the longest frames and when.
	var over25 := 0
	var over50 := 0
	var worst: Array = []
	var t := _warmup
	for i: int in _frame_ms.size():
		var ms: float = _frame_ms[i]
		t += ms / 1000.0
		if ms > 25.0:
			over25 += 1
		if ms > 50.0:
			over50 += 1
		worst.append([ms, t, _cpu_ms[i], _gpu_ms[i], _render_ms[i]])
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var top := PackedStringArray()
	for w: Array in worst.slice(0, 8):
		top.append("%.0fms@%.1fs(cpu %.0f render %.0f gpu %.0f)" % [w[0], w[1], w[2], w[4], w[3]])
	print("perf_probe: max=%.1fms over25=%d over50=%d worst: %s" % [sorted[-1], over25, over50, ", ".join(top)])
	var cpu := 0.0
	var gpu := 0.0
	for i: int in _cpu_ms.size():
		cpu += _cpu_ms[i]
		gpu += _gpu_ms[i]
	print("perf_probe: script avg %.1fms · gpu avg %.1fms" % [cpu / maxf(_cpu_ms.size(), 1.0), gpu / maxf(_gpu_ms.size(), 1.0)])
	var n := maxf(_frame_ms.size(), 1.0)
	print("perf_probe: process %.1fms · physics %.1fms (%d ticks/s) · draw calls %.0f · primitives %.0fk · objects %.0f · video memory %.0f MB" % [
		_process_ms / n, _physics_ms / n, Engine.physics_ticks_per_second, _draw_calls / n, _primitives / n / 1000.0, _objects / n,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	if not _ab.is_empty():
		var base: Array = _ab_sums[0]
		var with: Array = _ab_sums[1]
		var gpu_base := float(base[2]) / maxi(int(base[0]), 1)
		var gpu_with := float(with[2]) / maxi(int(with[0]), 1)
		print("perf_probe: ab %s  base gpu %.2fms frame %.2fms (%d) · with gpu %.2fms frame %.2fms (%d) · gpu %+.2fms" % [",".join(_ab),
			gpu_base, float(base[1]) / maxi(int(base[0]), 1), base[0], gpu_with, float(with[1]) / maxi(int(with[0]), 1), with[0], gpu_with - gpu_base])
	for shown: String in _parts:
		var sums: Array = _parts[shown]
		print("perf_probe: %-12s %5d frames  avg %.1fms (%.0f fps)  gpu %.1fms" % [shown, sums[0], float(sums[1]) / int(sums[0]), 1000.0 * int(sums[0]) / float(sums[1]), float(sums[2]) / int(sums[0])])
	var names := _pass_ms.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return float(_pass_ms[a]) > float(_pass_ms[b]))
	for pass_name: String in names.slice(0, 24):
		print("perf_probe: gpu pass %-40s %.2f ms" % [pass_name, float(_pass_ms[pass_name]) / maxf(_pass_frames, 1.0)])
	if FrameProbe.enabled:
		print("perf_probe: sections\n" + FrameProbe.report(_frame_ms.size()))
	return true


func _gpu_passes() -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return
	var count := rd.get_captured_timestamps_count()
	if count < 2:
		return
	_pass_frames += 1
	for i: int in count - 1:
		var span := (rd.get_captured_timestamp_gpu_time(i + 1) - rd.get_captured_timestamp_gpu_time(i)) / 1000.0
		var label := rd.get_captured_timestamp_name(i)
		_pass_ms[label] = float(_pass_ms.get(label, 0.0)) + span


func _switch_off() -> void:
	for node: Node in root.find_children("*", "", true, false):
		if _off.has("shadow") and node is DirectionalLight3D:
			(node as DirectionalLight3D).shadow_enabled = false
		if node is WorldEnvironment and (node as WorldEnvironment).environment != null:
			var env := (node as WorldEnvironment).environment
			env.ssao_enabled = env.ssao_enabled and not _off.has("ssao")
			env.glow_enabled = env.glow_enabled and not _off.has("glow")
			env.fog_enabled = env.fog_enabled and not _off.has("fog")
		if _off.has("crowd") and node is Crowd:
			(node as Node3D).visible = false
		if _off.has("players") and node is Puppet:
			(node as Node3D).visible = false
		if _off.has("ui") and node is CanvasLayer:
			(node as CanvasLayer).visible = false
	if _off.has("msaa"):
		root.msaa_3d = Viewport.MSAA_DISABLED
	if _off.has("scale"):
		root.scaling_3d_scale = 0.7
	# Settings tried in place of the game's: ssao0..4 (the quality), shadow0..5 (the soft
	# filter's quality), atlas1024/2048/4096, splits2/4, scale<percent>, msaa2.
	for k: String in _off:
		if k.begins_with("ssao") and k.length() == 5:
			RenderingServer.environment_set_ssao_quality(int(k.substr(4)) as RenderingServer.EnvironmentSSAOQuality, true, 0.5, 2, 50.0, 300.0)
		elif k.begins_with("shadow") and k.length() == 7:
			RenderingServer.directional_soft_shadow_filter_set_quality(int(k.substr(6)) as RenderingServer.ShadowQuality)
		elif k.begins_with("atlas"):
			RenderingServer.directional_shadow_atlas_set_size(int(k.substr(5)), true)
		elif k.begins_with("splits"):
			for node: Node in root.find_children("*", "DirectionalLight3D", true, false):
				(node as DirectionalLight3D).directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if k == "splits2" else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		elif k.begins_with("scale") and k.length() > 5:
			root.scaling_3d_scale = int(k.substr(5)) / 100.0
		elif k == "native":
			root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			root.scaling_3d_scale = 1.0
			root.msaa_3d = Viewport.MSAA_2X
	if _off.has("park"):
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var hidden_by_player := false
			var up := node.get_parent()
			while up != null:
				if up is Puppet or up is Crowd:
					hidden_by_player = true
					break
				up = up.get_parent()
			if not hidden_by_player:
				(node as MeshInstance3D).visible = false
	_off.clear()


func _ab_step(delta: float) -> void:
	_ab_clock += delta
	if _ab_clock >= 2.0:
		_ab_clock = 0.0
		_ab_on = not _ab_on
		_ab_apply(_ab_on)
	# (Half a second after each change is let pass: buffers made anew, shaders settling.)
	if _ab_clock < 0.5:
		return
	var sums: Array = _ab_sums[1 if _ab_on else 0]
	sums[0] = int(sums[0]) + 1
	sums[1] = float(sums[1]) + delta * 1000.0
	sums[2] = float(sums[2]) + RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())


func _ab_apply(on: bool) -> void:
	var base_shadow := int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2))
	var base_ssao := int(ProjectSettings.get_setting("rendering/environment/ssao/quality", 2))
	for k: String in _ab:
		if k == "ssao" or k == "glow" or k == "fog":
			for node: Node in root.find_children("*", "WorldEnvironment", true, false):
				var env := (node as WorldEnvironment).environment
				if k == "ssao":
					env.ssao_enabled = not on
				elif k == "glow":
					env.glow_enabled = not on
				else:
					env.fog_enabled = not on
		elif k == "shadow":
			for node: Node in root.find_children("*", "DirectionalLight3D", true, false):
				if node.get_meta(&"casts", (node as DirectionalLight3D).shadow_enabled):
					node.set_meta(&"casts", true)
					(node as DirectionalLight3D).shadow_enabled = not on
		elif k.begins_with("ssao"):
			RenderingServer.environment_set_ssao_quality((int(k.substr(4)) if on else base_ssao) as RenderingServer.EnvironmentSSAOQuality, true, 0.5, 2, 50.0, 300.0)
		elif k.begins_with("shadow"):
			RenderingServer.directional_soft_shadow_filter_set_quality((int(k.substr(6)) if on else base_shadow) as RenderingServer.ShadowQuality)
		elif k.begins_with("atlas"):
			RenderingServer.directional_shadow_atlas_set_size(int(k.substr(5)) if on else [1024, 2048, 4096][Settings.quality], true)
		elif k.begins_with("splits"):
			for node: Node in root.find_children("*", "DirectionalLight3D", true, false):
				(node as DirectionalLight3D).directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if on else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		elif k.begins_with("scale"):
			root.scaling_3d_scale = int(k.substr(5)) / 100.0 if on else [1.0, 0.88, 0.67, 1.0][Settings.upscale]
		elif k.begins_with("lod"):
			# Meshes switched to their simpler levels sooner (pixels of error allowed).
			root.mesh_lod_threshold = float(k.substr(3)) if on else 1.0
		elif k == "seatshadow":
			for node: Node in root.find_children("Seats", "GeometryInstance3D", true, false):
				(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		elif k == "smallshadow":
			for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
				if String(node.name) in ["Eyes", "Buckle", "CapButton", "Collar", "PantsStripe", "Piping", "Shoes"] or node is Label3D:
					(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		elif k == "playershadow":
			for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
				var up := node.get_parent()
				while up != null and not (up is Puppet):
					up = up.get_parent()
				if up != null:
					(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		elif k == "players" or k == "crowd" or k == "park":
			if _ab_hidden.is_empty():
				for node: Node in root.find_children("*", "", true, false):
					var hit := (k == "players" and node is Puppet) or (k == "crowd" and node is Crowd)
					if k == "park" and node is MeshInstance3D:
						hit = true
						var up := node.get_parent()
						while up != null:
							if up is Puppet or up is Crowd:
								hit = false
								break
							up = up.get_parent()
					if hit and (node as Node3D).visible:
						_ab_hidden.append(node as Node3D)
			for node: Node3D in _ab_hidden:
				node.visible = not on


## The off-screen viewports' own GPU time last frame (ms), the largest (theirs is not in the
## window's): " | views name 12.3, ...".
func _viewport_times() -> String:
	var rows: Array = []
	for node: Node in root.find_children("*", "SubViewport", true, false):
		var vp := node as SubViewport
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
		var cpu := RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
		if gpu + cpu >= 1.0:
			rows.append([gpu + cpu, "%s/%s %.0f+%.0f" % [vp.get_parent().name, vp.name, cpu, gpu]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var parts := PackedStringArray()
	for r: Array in rows.slice(0, 5):
		parts.append(str(r[1]))
	return "" if parts.is_empty() else " | views " + ", ".join(parts)
