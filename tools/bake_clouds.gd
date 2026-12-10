extends SceneTree
## Bakes the cloud volume to addons/downhill_terrain/clouds/baked/cloud_data.res, with progress.
## Run: godot --headless -s tools/bake_clouds.gd [-- --seed=N]

func _init() -> void:
	var data := DownhillCloudData.new()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			data.intSeed = int(a.get_slice("=", 1))
	var baker := DownhillCloudBaker.new()
	await baker.bake(data)
	var path := "res://addons/downhill_terrain/clouds/baked/cloud_data.res"
	print("save: ", ResourceSaver.save(data, path, ResourceSaver.FLAG_COMPRESS), " -> ", path)
	quit()
