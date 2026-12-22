extends SceneTree
## Fingerprints built cells, to prove a change leaves the terrain alone: builds a spread of cells
## at every level on grass, on snow and with a course, and prints one hash per part (ground, trees,
## rocks, collision, water). Run it before and after a change and compare. Also checks that
## get_trees_near() reports the same trees the finest cells draw.
## Run: godot --headless --path . -s tools/cell_hash.gd


func _init() -> void:
	_run()


func _run() -> void:
	for kind: String in ["grass", "snowy", "course"]:
		var settings: DownhillTerrainSettings = (load("res://demo/terrain_settings.tres") as DownhillTerrainSettings).duplicate()
		settings.snowy = kind != "grass"
		settings.trails = kind == "snowy"
		settings.ramps = kind != "grass"
		settings.crevices = kind != "grass"
		settings.rocks = kind != "grass"
		settings.lifts = kind == "snowy"
		settings.course = kind == "course"
		var terrain: DownhillTerrain = DownhillTerrain.new()
		terrain.settings = settings
		var target: Node3D = Node3D.new() # Kept still and far off: the cells below are asked for by hand.
		root.add_child(target)
		terrain.target = target
		terrain.view_cells = 1
		terrain.max_lod = 5
		root.add_child(terrain)
		while not terrain.is_ready():
			await process_frame
		terrain.set_process(false)
		for task: int in terrain._tasks: # Let the builders finish, then forget what they built.
			WorkerThreadPool.wait_for_task_completion(task)
		terrain._tasks.clear()
		terrain._results.clear()
		var keys: Array[Vector3i] = []
		for lod: int in 6:
			for i: int in 12:
				keys.append(Vector3i(lod, (i * 7) % 11 - 5, -((i * 5) % 13) * (1 << maxi(lod - 2, 0))))
		var start: int = Time.get_ticks_usec()
		for key: Vector3i in keys:
			terrain._build(key)
		var spent: float = float(Time.get_ticks_usec() - start) / 1000.0
		var parts: Dictionary = {"ground": 0, "trees": 0, "rocks": 0, "collision": 0, "water": 0}
		var tree_total: int = 0
		var rock_total: int = 0
		var wrong: int = 0
		var checked: int = 0
		for r: Dictionary in terrain._results:
			var a: Array = r.mesh.surface_get_arrays(0)
			parts.ground = hash([parts.ground, r.base, a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_COLOR], a[Mesh.ARRAY_INDEX]])
			parts.trees = hash([parts.trees, r.tree_buffer])
			parts.rocks = hash([parts.rocks, r.rock_buffer])
			parts.collision = hash([parts.collision, r.faces])
			if r.water != null:
				parts.water = hash([parts.water, r.water.surface_get_arrays(0)])
			tree_total += r.tree_count
			rock_total += r.rock_count
			if r.key.x == terrain.max_lod:
				# The trees a game would bump into, against the ones drawn.
				var drawn: int = r.tree_count
				var told: int = 0
				for t: Vector3 in terrain.get_trees_near(r.x + r.size * 0.5, r.z + r.size * 0.5, r.size * 0.75):
					if t.x >= r.x and t.x < r.x + r.size and t.y >= r.z and t.y < r.z + r.size:
						told += 1
				checked += drawn
				wrong += absi(told - drawn)
		print("%s: %d cells, %d trees, %d rocks | ground %d, trees %d, rocks %d, collision %d, water %d" % [kind,
			terrain._results.size(), tree_total, rock_total, parts.ground, parts.trees, parts.rocks, parts.collision, parts.water])
		print("  %.1f ms per cell on this thread; get_trees_near() against the drawn trees: %d checked, %d wrong" % [spent / keys.size(), checked, wrong])
		terrain.queue_free()
		target.queue_free()
		await process_frame
	quit()
