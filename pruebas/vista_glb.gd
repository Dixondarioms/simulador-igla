extends SceneTree
# Carga un .glb en tiempo de ejecucion y guarda una captura para revisarlo.
#   godot --path . --script res://pruebas/vista_glb.gd -- ruta.glb salida.png

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var ruta: String = args[0] if args.size() > 0 else "res://assets/terreno/observatorio_cagigal_hi.glb"
	var salida: String = args[1] if args.size() > 1 else "user://vista_glb.png"
	var t0 := Time.get_ticks_msec()
	var doc := GLTFDocument.new()
	var estado := GLTFState.new()
	var err := doc.append_from_file(ruta, estado)
	if err != OK:
		printerr("append_from_file fallo: ", err); quit(1); return
	var nodo := doc.generate_scene(estado)
	print("Carga: %d ms" % (Time.get_ticks_msec() - t0))
	root.add_child(nodo)
	await process_frame
	var v := 0; var tri := 0; var meshes := 0
	var aabb := AABB(); var primero := true
	for m: MeshInstance3D in nodo.find_children("*", "MeshInstance3D", true, false):
		meshes += 1
		var a := m.global_transform * m.get_aabb()
		aabb = a if primero else aabb.merge(a); primero = false
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			v += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			if arr[Mesh.ARRAY_INDEX]: tri += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	print("MeshInstance3D=%d vertices=%d triangulos=%d" % [meshes, v, tri])
	print("AABB pos=%s tam=%s" % [aabb.position, aabb.size])
	var c := aabb.get_center()
	var sol := DirectionalLight3D.new(); sol.rotation_degrees = Vector3(-50, 35, 0); sol.light_energy = 1.3
	sol.shadow_enabled = true; sol.directional_shadow_max_distance = 3000
	root.add_child(sol)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.6, 0.75, 0.95); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.85); env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var cam := Camera3D.new(); cam.far = 20000; cam.fov = 60
	root.add_child(cam)
	cam.global_position = c + Vector3(150, aabb.size.y * 0.5 + 260, 450)
	cam.look_at(c + Vector3(0, 0, 0))
	for i in 8: await process_frame
	root.get_texture().get_image().save_png(salida)
	print("Captura: ", ProjectSettings.globalize_path(salida))
	quit()
