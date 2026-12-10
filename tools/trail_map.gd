extends SceneTree
## Draws a map of the trees and trails seen from above (snowy look, trails on), to check the
## trails wind through the forest and split and join. Downhill is up the page.
## Run: godot --headless --path . -s tools/trail_map.gd -- --out=path.png [--size=2400]


func _init() -> void:
	_run()


func _run() -> void:
	var out := "user://trail_map.png"
	var size := 2400.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		if a.begins_with("--size="):
			size = float(a.trim_prefix("--size="))
	var s := DownhillTerrainSettings.new()
	s.snowy = true
	s.trails = true
	s.forest_amount = 0.62
	var terrain := DownhillTerrain.new()
	terrain.settings = s
	terrain.view_cells = 1
	root.add_child(terrain)
	while not terrain.is_ready():
		await process_frame
	var fine := s.cell_size / float(1 << terrain.max_lod) / float(terrain.tree_grid)
	var n := int(size / fine)
	var image := Image.create(n, n, false, Image.FORMAT_RGB8)
	image.fill(Color(0.93, 0.95, 0.98))
	var trees := 0
	for j in n:
		for i in n:
			var wx := -size * 0.5 + (float(i) + 0.5) * fine
			var wz := -size + (float(j) + 0.5) * fine
			if s.on_trail(wx, wz):
				image.set_pixel(i, j, Color(0.85, 0.55, 0.45))
		for i in n:
			var fx := floori((-size * 0.5) / fine) + i
			var fz := floori(-size / fine) + j
			var t := terrain._tree_at(s, fx, fz, fine)
			if t != Vector3.ZERO:
				trees += 1
				image.set_pixel(i, j, Color(0.1, 0.3, 0.15))
	image.save_png(out)
	print("trail map: %d x %d m, %d trees, saved %s" % [int(size), int(size), trees, out])
	quit()
