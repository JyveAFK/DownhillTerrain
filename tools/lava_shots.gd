extends SceneTree
## Pictures of the lava demo: the ride with its effects, a blob in the air, and views from above, by
## day and by night. Needs a display. Drawing is off while cells load, so it is quick without a GPU.
## Run: godot --path . -s tools/lava_shots.gd [-- --out=DIR --only=ride,blobs,near,wide --day --night --noclouds]


func _init() -> void:
	_run()


func _run() -> void:
	var strArgArray: PackedStringArray = OS.get_cmdline_user_args()
	var strOut: String = "user://shots"
	var strOnlyArray: PackedStringArray = ["ride", "blobs", "near", "wide"]
	for strArg: String in strArgArray:
		if strArg.begins_with("--out="):
			strOut = strArg.trim_prefix("--out=")
		elif strArg.begins_with("--only="):
			strOnlyArray = strArg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(strOut)
	var nodScene: Node = load("res://demo/lava_demo.tscn").instantiate()
	var nodTerrain: DownhillTerrain = nodScene.get_node("DownhillTerrain")
	nodTerrain.target_fps = 0
	nodTerrain.view_cells = 2
	nodTerrain.max_jobs = 2
	nodTerrain.main_thread_budget_ms = 30.0
	if strArgArray.has("--noclouds"):
		var nodClouds: Node = nodScene.get_node("Clouds")
		nodScene.remove_child(nodClouds)
		nodClouds.free()
	nodScene.get_node("HUD").visible = false
	root.add_child(nodScene)
	var nodCamera: Camera3D = nodScene.get_node("FlyCamera")
	nodCamera.set_process(false)
	var nodRider: Node3D = nodScene.get_node("Rider")
	var nodBlobs: DownhillTerrainLavaBlobs = nodScene.get_node("LavaBlobs")
	var nodSun: DirectionalLight3D = nodScene.get_node("Sun")
	while not nodTerrain.is_ready():
		await process_frame
	if nodScene.get_node_or_null("Clouds") != null:
		nodScene.get_node("Clouds").skip_fade()
	var fltDay: float = nodSun.light_energy
	for strShot: String in strOnlyArray:
		nodRider.stop()
		nodCamera.set_process(false)
		var vc3River: Vector3 = nodTerrain.get_river_point(0.0, 0.0, 300.0)
		var vc3Flow: Vector3 = nodTerrain.get_lava_flow(vc3River.x, vc3River.z)
		var fltYaw: float = atan2(-vc3Flow.x, -vc3Flow.z)
		match strShot:
			"ride":
				nodCamera.global_position = vc3River
				nodRider.bolByHand = true
				nodRider.start()
			"blobs":
				nodCamera.global_position = vc3River - vc3Flow * 26.0 + vc3Flow.cross(Vector3.UP) * 16.0
				nodCamera.global_position.y = nodTerrain.get_height(nodCamera.global_position.x, nodCamera.global_position.z) + 5.0
				nodCamera.look_at(vc3River + vc3Flow * 10.0 + Vector3.UP * 5.0)
			"near":
				nodCamera.global_position = vc3River - vc3Flow * 40.0 + vc3Flow.cross(Vector3.UP) * 34.0
				nodCamera.global_position.y = nodTerrain.get_height(nodCamera.global_position.x, nodCamera.global_position.z) + 14.0
				nodCamera.rotation = Vector3(-0.32, fltYaw + 0.25, 0.0)
			"wide":
				nodCamera.global_position = Vector3(0.0, nodTerrain.get_height(0.0, 0.0) + 160.0, 0.0)
				nodCamera.rotation = Vector3(-0.24, 0.0, 0.0)
		nodRider.set_process(false)
		RenderingServer.render_loop_enabled = false
		var intStart: int = Time.get_ticks_msec()
		for intFrame: int in 5:
			await process_frame
		while nodTerrain.is_loading():
			await process_frame
		RenderingServer.render_loop_enabled = true
		print("%s: %d cells loaded in %.1f s" % [strShot, nodTerrain.get_cell_count(), (Time.get_ticks_msec() - intStart) / 1000.0])
		for strLight: String in ["day", "night"]:
			if (strArgArray.has("--day") or strArgArray.has("--night")) and not strArgArray.has("--" + strLight):
				continue
			nodSun.light_energy = fltDay if strLight == "day" else 0.02
			if strShot == "ride": # Start again in the middle of the river.
				nodCamera.global_position = vc3River
				nodRider.start()
			nodRider.set_process(strShot == "ride")
			for intFrame: int in 45:
				if strShot == "ride": # Along the river, then a hard turn.
					nodRider.steer = 0.0 if intFrame < 30 else 1.0
				elif strShot == "blobs" and intFrame % 12 == 0:
					for intBlob: int in 2:
						nodBlobs._erupt(nodCamera.global_position)
				await process_frame
			nodRider.set_process(false)
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [strOut, strShot, strLight])
			var nodEffects: DownhillTerrainLavaRider = nodScene.get_node("LavaRiderEffects")
			print("  %s: on lava %.2f, speed %.0f, spray %.2f, blobs in the air %d" % [strLight, nodEffects.on_lava, nodEffects.speed, nodEffects.spray, nodBlobs.get_blobs_near(nodCamera.global_position, 1000.0).size()])
	quit()
