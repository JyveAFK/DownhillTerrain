extends SceneTree
## Quick headless check of the snowy option: frozen pools are flat ice, ice_amount agrees,
## get_trees_near finds trees in forest, and no trees stand on the trails.
## Run: godot --headless --path . -s tools/snow_check.gd


func _init() -> void:
	_run()


func _run() -> void:
	var s := DownhillTerrainSettings.new()
	s.snowy = true
	await s.prepare()
	var found := s.pools_in(-6000.0, -6000.0, 12000.0)
	print("pools: %d" % found.size())
	var flat := 0
	for p in found.slice(0, 50):
		var h := s.height(p.x, p.z)
		if absf(h - p.level) < 0.01 and s.ice_amount(p.x, p.z) > 0.99:
			flat += 1
	print("frozen flat at the middle with full ice: %d of %d" % [flat, mini(found.size(), 50)])
	var terrain := DownhillTerrain.new()
	terrain.settings = s
	terrain.view_cells = 1
	terrain.max_lod = 5
	root.add_child(terrain)
	while not terrain.is_ready():
		await process_frame
	var trees := 0
	var spots := 0
	for i in 400:
		var x := randf_range(-4000.0, 4000.0)
		var z := randf_range(-4000.0, 4000.0)
		var near := terrain.get_trees_near(x, z, 12.0)
		if not near.is_empty():
			spots += 1
			trees += near.size()
	print("tree query: %d of 400 random spots have trees within 12 m (%d trees)" % [spots, trees])
	# Trails: walk down one lane's paths and count trees in the way.
	s.trails = true
	await s.prepare()
	var on := 0
	var blocked := 0
	for i in 4000:
		var x := randf_range(-4000.0, 4000.0)
		var z := randf_range(-4000.0, 4000.0)
		if s.on_trail(x, z):
			on += 1
			if not terrain.get_trees_near(x - terrain.get_origin().x, z - terrain.get_origin().z, 0.5).is_empty():
				blocked += 1
	print("trails: %.1f%% of the ground is trail; trees standing on a trail spot: %d of %d" % [100.0 * on / 4000.0, blocked, on])
	quit()
