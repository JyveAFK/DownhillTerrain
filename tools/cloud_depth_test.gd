extends SceneTree
## Checks that the clouds hide behind near meshes: a box 25 m in front of the camera against a
## cloudy sky. Prints the colour at the box's middle with and without clouds (they should
## match), and saves tools/out/cloud_depth.png. Run with a display, in either renderer.

func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	var world := WorldEnvironment.new()
	world.environment = env
	scene.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	scene.add_child(sun)
	var camera := Camera3D.new()
	camera.far = 80000.0
	camera.near = 0.5
	scene.add_child(camera)
	camera.position = Vector3(0, 1500, 0)
	camera.rotation_degrees = Vector3(12, 0, 0)
	camera.current = true
	var box := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3(8, 8, 8)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.8, 0.1, 0.1)
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cube.material = red
	box.mesh = cube
	scene.add_child(box)
	box.global_position = camera.global_position - camera.global_transform.basis.z * 25.0
	var clouds := DownhillCloudRenderer.new()
	clouds.resCloudData = load("res://addons/downhill_terrain/clouds/baked/cloud_data.res")
	clouds.nodCamera = camera
	clouds.fltFadeInSeconds = 0.0
	for a in OS.get_cmdline_user_args():
		if a == "--nomsaa":
			root.msaa_3d = Viewport.MSAA_DISABLED
		if a.begins_with("--debug="):
			clouds.set_meta("debug_view", int(a.get_slice("=", 1)))
	scene.add_child(clouds)
	for i in 20:
		await process_frame
	if clouds.has_meta("debug_view"):
		clouds._resCompositeMaterial.set_shader_parameter("intDebugView", clouds.get_meta("debug_view"))
		for i in 4:
			await process_frame
	var image := root.get_texture().get_image()
	var mid := image.get_size() / 2
	var with_clouds := image.get_pixelv(mid)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tools/out"))
	image.save_png("res://tools/out/cloud_depth.png")
	clouds.fade_to(0.0, 0.0)
	for i in 6:
		await process_frame
	var without := root.get_texture().get_image().get_pixelv(mid)
	var diff := absf(with_clouds.r - without.r) + absf(with_clouds.g - without.g) + absf(with_clouds.b - without.b)
	print("msaa %d, renderer %s: box middle with clouds %s, without %s -> %s" % [root.msaa_3d,
		RenderingServer.get_current_rendering_method(), with_clouds, without, "clouds hidden behind the box (good)" if diff < 0.03 else "CLOUDS DRAWN OVER THE BOX"])
	quit()
