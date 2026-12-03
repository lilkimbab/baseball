extends SceneTree
## The running recordings played for a man running straight on at a steady speed, and round a
## curve: every jump of the playback to another moment of a recording (not where it had got to)
## is printed. A man running straight should not jump but to loop a recording that ends.
##
##   godot --headless --path game --script res://tools/stride_check.gd
func _initialize() -> void:
	var mm := MotionMatcher.shared()
	for speed: float in [4.0, 6.0, 7.5]:
		for curve: float in [0.0, 0.6]:
			var pb := MotionMatcher.Playback.new(mm)
			var last_clip := -1
			var last_t := 0.0
			var jumps := 0
			var lines: PackedStringArray = []
			for i: int in 360:
				var heading := curve * float(i) / 60.0
				var vel := Vector2(0.0, -speed)
				var p1 := Vector2(sin(curve * 0.2) * speed * 0.2, -cos(curve * 0.2) * speed * 0.2)
				var p2 := Vector2(sin(curve * 0.4) * speed * 0.4, -cos(curve * 0.4) * speed * 0.4)
				pb.step(1.0 / 60.0, vel, p1, p2)
				if pb.clip == last_clip and absf(pb.time - (last_t + pb.rate / 60.0)) > 0.05:
					jumps += 1
					lines.append("%.2f: %s %.3f -> %.3f" % [i / 60.0, mm.clips[pb.clip].source, last_t, pb.time])
				elif pb.clip != last_clip and last_clip >= 0:
					lines.append("%.2f: %s -> %s" % [i / 60.0, mm.clips[last_clip].source, mm.clips[pb.clip].source])
				last_clip = pb.clip
				last_t = pb.time
			print("stride_check: %.1f m/s curve %.1f: %d jumps in 6 s; %s" % [speed, curve, jumps, "; ".join(lines.slice(0, 8))])
	# Setting off: from a standstill to a sprint in 1.5 s, then on, as a runner out of the box.
	for top: float in [5.0, 7.5]:
		var pb := MotionMatcher.Playback.new(mm)
		var last_clip := -1
		var last_t := 0.0
		var jumps := 0
		var lines: PackedStringArray = []
		for i: int in 240:
			var speed := minf(float(i) / 60.0 / 1.5, 1.0) * top
			var ahead := minf(float(i + 12) / 60.0 / 1.5, 1.0) * top
			pb.step(1.0 / 60.0, Vector2(0.0, -speed), Vector2(0.0, -(speed + ahead) * 0.1), Vector2(0.0, -(speed + ahead) * 0.2))
			if pb.clip == last_clip and absf(pb.time - (last_t + pb.rate / 60.0)) > 0.05:
				jumps += 1
				lines.append("%.2f (%.1f m/s): %s %.3f -> %.3f" % [i / 60.0, speed, mm.clips[pb.clip].source, last_t, pb.time])
			elif pb.clip != last_clip and last_clip >= 0:
				lines.append("%.2f (%.1f m/s): %s -> %s" % [i / 60.0, speed, mm.clips[last_clip].source, mm.clips[pb.clip].source])
			last_clip = pb.clip
			last_t = pb.time
		print("stride_check: setting off to %.1f m/s: %d jumps in 4 s; %s" % [top, jumps, "; ".join(lines.slice(0, 10))])
	# A play's running: the speed rising and falling between 3.5 and 6.5 m/s and the way he runs
	# swinging, as men run at a ball and round a bag.
	var pb2 := MotionMatcher.Playback.new(mm)
	var lc := -1
	var lt := 0.0
	var n := 0
	var said: PackedStringArray = []
	for i: int in 600:
		var t := float(i) / 60.0
		var speed := 5.0 + 1.5 * sin(t * 1.7)
		var turn := 0.5 * sin(t * 0.9)
		var vel := Vector2(0.0, -speed)
		var p1 := Vector2(sin(turn * 0.2), -cos(turn * 0.2)) * speed * 0.2
		var p2 := Vector2(sin(turn * 0.4), -cos(turn * 0.4)) * speed * 0.4
		pb2.step(1.0 / 60.0, vel, p1, p2)
		if pb2.clip == lc and absf(pb2.time - (lt + pb2.rate / 60.0)) > 0.05:
			var rec: JointClip = mm.clips[pb2.clip]
			var a := rec.sample(minf(lt + pb2.rate / 60.0, rec.duration))
			var b := rec.sample(pb2.time)
			var moved := (a[&"LeftFoot"] - b[&"LeftFoot"]).length() + (a[&"RightFoot"] - b[&"RightFoot"]).length()
			if moved > 0.2:
				n += 1
				said.append("%.2f (%.1f m/s): %s %.3f -> %.3f feet %.2f" % [t, speed, rec.source, lt, pb2.time, moved])
		lc = pb2.clip
		lt = pb2.time
	print("stride_check: wavering run: %d pose-changing jumps in 10 s; %s" % [n, "; ".join(said.slice(0, 10))])
	quit(0)
