extends SceneTree
## Renders test shots of the demo. Run with a display:
## godot --path . -s tools/screenshot.gd [-- options]
##   --out=DIR             where to save (default user://shots)
##   --only=start,uphill   pick shots by name
##   --quick               low-detail pass
##   --view=name:x:above:z:pitch:yaw   your own views (world x, z; height above the land), repeatable
##   --pool                adds a shot of the nearest pool to the start
##   --tilt=N --wander=N   change the slope before starting
##   --snow                the snowy-mountain look (snow, rock, snow-laden trees, ice)
##   --lava                the lava look (demo/lava_demo.tscn); add --night for the dark.
##   --tree=N              built-in tree (DownhillTerrain.TreePreset: 0 conifer, 1 palm, 2 broadleaf, 3 tall pine)
##   --impostors=N         DownhillTerrain.ImpostorLayout (0 = off, the flat cards)
##   --noclouds            remove the clouds
##   --sheared             clouds sheared along the slope instead of level

var shots := [
	["start", Vector3(0, 160, 0), Vector3(-14, 0, 0)],
	["uphill", Vector3(0, 160, -1500), Vector3(-6, 180, 0)],
	["side", Vector3(-1800, 260, -3000), Vector3(-10, -90, 0)],
	["high", Vector3(0, 1500, 2500), Vector3(-28, 0, 0)],
	["low", Vector3(300, 6, -2200), Vector3(-3, 10, 0)],
	["clouds", Vector3(0, 200, -6000), Vector3(14, 0, 0)],
	["far_down", Vector3(800, 220, -40000), Vector3(-14, 0, 0)],
]


func _init() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var scene: Node = load("res://demo/lava_demo.tscn" if args.has("--lava") else "res://demo/demo.tscn").instantiate()
	var terrain: DownhillTerrain = scene.get_node("DownhillTerrain")
	var out := "user://shots"
	for a in args:
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		if a.begins_with("--tilt="):
			terrain.settings.tilt_degrees = float(a.trim_prefix("--tilt="))
		if a.begins_with("--wander="):
			terrain.settings.wander_degrees = float(a.trim_prefix("--wander="))
	if args.has("--night"):
		scene.get_node("Sun").light_energy = 0.02
	if args.has("--snow"):
		terrain.settings.snowy = true
	for a in args:
		if a.begins_with("--tree="):
			terrain.tree_preset = int(a.trim_prefix("--tree=")) as DownhillTerrain.TreePreset
		if a.begins_with("--impostors="):
			terrain.impostor_layout = int(a.trim_prefix("--impostors=")) as DownhillTerrain.ImpostorLayout
	if args.has("--sheared"): # The old look: cloud bases tilt with the slope.
		scene.get_node("Clouds").bolLevelClouds = false
	if args.has("--noclouds"):
		var clouds := scene.get_node("Clouds")
		scene.remove_child(clouds)
		clouds.free()
	root.add_child(scene)
	var camera: Camera3D = scene.get_node("FlyCamera")
	camera.set_process(false)
	camera.set_process_unhandled_input(false)
	terrain.max_jobs = 2
	terrain.target_fps = 0 # Only the finished picture matters: load at full speed.
	terrain.main_thread_budget_ms = 30.0
	var custom := []
	for a in args:
		if a.begins_with("--view="):
			var v := a.trim_prefix("--view=").split(":")
			custom.append([v[0], Vector3(float(v[1]), float(v[2]), float(v[3])), Vector3(float(v[4]), float(v[5]), 0.0)])
	if not custom.is_empty():
		shots = custom
	for a in args:
		if a.begins_with("--only="):
			var wanted := a.trim_prefix("--only=").split(",")
			shots = shots.filter(func(shot: Array) -> bool: return shot[0] in wanted)
		if a == "--quick":
			terrain.view_cells = 2
			terrain.max_lod = 3
			terrain.tree_grid = 10
	DirAccess.make_dir_recursive_absolute(out)
	while not terrain.is_ready():
		await process_frame
	if args.has("--pool"):
		var found := terrain.settings.pools_in(-3000.0, -6000.0, 6000.0)
		if not found.is_empty():
			found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Vector2(a.x, a.z).length() < Vector2(b.x, b.z).length())
			var p: Dictionary = found[0]
			var d := terrain.settings.downhill_direction(p.x, p.z)
			# Stand uphill of it, looking down at it.
			shots.append(["pool", Vector3(p.x - d.x * 70.0, 28.0, p.z - d.y * 70.0), Vector3(-20.0, rad_to_deg(atan2(-d.x, -d.y)), 0.0)])
			print("pool at (%.0f, %.0f), radius %.0f m" % [p.x, p.z, p.radius])
	var clouds: DownhillCloudRenderer = scene.get_node_or_null("Clouds")
	if clouds != null:
		clouds.skip_fade()
	for shot in shots:
		var p: Vector3 = shot[1]
		# x, z are world positions and y is height above the land; convert for the floating origin.
		var o := terrain.get_origin()
		camera.global_position = Vector3(p.x - o.x, 0.0, p.z - o.z)
		camera.global_position.y = terrain.get_height(camera.global_position.x, camera.global_position.z) + p.y
		camera.rotation_degrees = shot[2]
		await process_frame
		# The origin may have shifted: place again in the new coordinates.
		o = terrain.get_origin()
		camera.global_position = Vector3(p.x - o.x, 0.0, p.z - o.z)
		camera.global_position.y = terrain.get_height(camera.global_position.x, camera.global_position.z) + p.y
		if clouds != null:
			clouds.reset_history()
		if args.has("--box"): # Depth test: an opaque box and a tree-like dithered one in front of the camera.
			var box := MeshInstance3D.new()
			var cube := BoxMesh.new()
			cube.size = Vector3(6.0, 6.0, 6.0)
			box.mesh = cube
			scene.add_child(box)
			box.global_position = camera.global_position - camera.global_transform.basis.z * 25.0 + camera.global_transform.basis.x * 6.0
		var t := Time.get_ticks_msec()
		for i in 4:
			await process_frame
		while terrain.is_loading():
			await process_frame
		for i in 12: # Let the clouds' frame blending settle.
			await process_frame
		var image := root.get_texture().get_image()
		image.save_png("%s/%s.png" % [out, shot[0]])
		var w := terrain.to_world(camera.global_position)
		print("shot %s: %d cells, loaded in %.1f s, world height %.0f m, origin %s" % [shot[0], terrain.get_cell_count(), (Time.get_ticks_msec() - t) / 1000.0, w.y, terrain.get_origin()])
	quit()
