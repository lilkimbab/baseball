extends SceneTree
## What fills the video memory in a scene: the engine's own totals (textures, buffers, all), then
## every texture the scene's materials, sprites and screens use and every off-screen viewport,
## largest first, each with its size, format and an estimate of its bytes (with mipmaps).
##
##   godot --path game --script res://tools/vram_audit.gd -- --scene res://match/match.tscn [--frames 240] [--top 40]

var _frames := 0
var _wait := 240
var _top := 40


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	_wait = int(str(args.get("frames", "240")))
	_top = int(str(args.get("top", "40")))
	root.add_child((load(str(args.get("scene", "res://match/match.tscn"))) as PackedScene).instantiate())


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < _wait:
		return false
	var mb := 1048576.0
	print("vram_audit: video %.0f MB · textures %.0f MB · buffers %.0f MB" % [
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / mb,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / mb,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / mb])
	var seen := {}
	var rows: Array = []
	for node: Node in root.find_children("*", "", true, false):
		if node is SubViewport:
			var vp := node as SubViewport
			var bytes := vp.size.x * vp.size.y * 4.0 * (1.0 + float(vp.msaa_3d) + float(vp.msaa_2d))
			if not vp.disable_3d:
				bytes *= 3.0
			rows.append([bytes, "viewport %s %dx%d%s%s" % [_path(vp), vp.size.x, vp.size.y, " 3D" if not vp.disable_3d else "", " msaa" if vp.msaa_3d != 0 or vp.msaa_2d != 0 else ""]])
		for tex: Texture2D in _textures_of(node):
			if tex == null or seen.has(tex.get_instance_id()) or tex is ViewportTexture:
				continue
			seen[tex.get_instance_id()] = true
			rows.append(_row(tex))
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var total := 0.0
	for r: Array in rows:
		total += float(r[0])
	print("vram_audit: %d textures and viewports, %.0f MB estimated" % [rows.size(), total / mb])
	for r: Array in rows.slice(0, _top):
		print("vram_audit: %7.1f MB  %s" % [float(r[0]) / mb, r[1]])
	quit()
	return true


func _path(n: Node) -> String:
	var parts: Array[String] = []
	var up := n
	while up != null and up != root and parts.size() < 3:
		parts.push_front(str(up.name))
		up = up.get_parent()
	return "/".join(parts)


func _textures_of(node: Node) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	var materials: Array[Material] = []
	if node is GeometryInstance3D:
		var g := node as GeometryInstance3D
		materials.append(g.material_override)
		materials.append(g.material_overlay)
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mi := node as MeshInstance3D
			for s: int in mi.mesh.get_surface_count():
				materials.append(mi.get_surface_override_material(s))
				materials.append(mi.mesh.surface_get_material(s))
		if node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null and (node as MultiMeshInstance3D).multimesh.mesh != null:
			var mm := (node as MultiMeshInstance3D).multimesh.mesh
			for s: int in mm.get_surface_count():
				materials.append(mm.surface_get_material(s))
		if node is SpriteBase3D:
			out.append((node as Sprite3D).texture if node is Sprite3D else null)
	if node is TextureRect:
		out.append((node as TextureRect).texture)
	if node is WorldEnvironment and (node as WorldEnvironment).environment != null:
		var env := (node as WorldEnvironment).environment
		if env.sky != null:
			materials.append(env.sky.sky_material)
	var pending := materials.duplicate()
	while not pending.is_empty():
		var m: Material = pending.pop_back()
		if m == null:
			continue
		if m.next_pass != null:
			pending.append(m.next_pass)
		for prop: Dictionary in m.get_property_list():
			var value: Variant = m.get(prop["name"])
			if value is Texture2D:
				out.append(value)
		if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
			for u: Dictionary in (m as ShaderMaterial).shader.get_shader_uniform_list():
				var value: Variant = (m as ShaderMaterial).get_shader_parameter(u["name"])
				if value is Texture2D:
					out.append(value)
	return out


func _row(tex: Texture2D) -> Array:
	var w := tex.get_width()
	var h := tex.get_height()
	var bpp := 4.0
	var fmt := "?"
	var mips := false
	var img := tex.get_image() if not (tex is NoiseTexture2D) else null
	if img != null:
		fmt = "format %d" % img.get_format()
		mips = img.has_mipmaps()
		bpp = float(img.get_data_size()) / maxf(w * h, 1.0)
		if mips:
			bpp /= 1.3333
	var bytes := w * h * bpp * (1.3333 if mips else 1.0)
	var where := tex.resource_path if tex.resource_path != "" else tex.get_class()
	return [bytes, "%s %dx%d %s%s" % [where, w, h, fmt, " mips" if mips else ""]]
