extends Node3D
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var h := HallScene.new(); add_child(h); h.build(a[0])
	h.set_light(float(a[1]), float(a[2]))
	var im := Image.load_from_file(a[3]) if a.size() > 3 and a[3] != "-" else Image.create(16,9,false,Image.FORMAT_RGB8)
	var g := im.duplicate(); g.resize(16, 9, Image.INTERPOLATE_LANCZOS)
	h.set_glow(ImageTexture.create_from_image(g))
	var sc: Dictionary = h.info.screen
	var q := MeshInstance3D.new(); var s := StereoScreen.new()
	q.mesh = s.call("_curve2", 1.0, 1.0) if s.has_method("_curve2") else null
	s.radius = sc.R; q.mesh = s._curve(sc.w, sc.h, 0.01); q.position = Vector3(sc.c[0], sc.c[1], sc.c[2])
	var m := StandardMaterial3D.new(); m.shading_mode = 0; m.albedo_texture = ImageTexture.create_from_image(im); q.material_override = m; add_child(q); s.free()
	var e := WorldEnvironment.new(); e.environment = Environment.new(); e.environment.background_mode = 1; e.environment.background_color = Color(0.01,0.012,0.02); add_child(e)
	var c := Camera3D.new(); c.fov = 75; add_child(c); c.current = true
	var eye = h.info.eye if h.info.has("eye") else [0,1.2,0]
	var views := [[Vector3(eye[0],eye[1],eye[2]), Vector3(sc.c[0],sc.c[1],sc.c[2])], [Vector3(eye[0],eye[1],eye[2]), Vector3(6,1.0,1)], [Vector3(eye[0],eye[1]+.5,eye[2]+1.5), Vector3(0,.3,-3)], [Vector3(sc.c[0]+2,sc.c[1],sc.c[2]+1.0), Vector3(0,1.0,3)]]
	if h.info.has("rows"): views[2] = [Vector3(-9,9,8), Vector3(3,1,-3)]
	for i in views.size():
		c.look_at_from_position(views[i][0], views[i][1])
		for k in 4: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("res://../build/shots/%s_%s_%d.jpg" % [a[0], a[4] if a.size() > 4 else "a", i])
	get_tree().quit()
