extends SceneTree
## Draws a race course from above (the Course group of DownhillTerrainSettings): the piste,
## the forest bands, the run-out and the lift cut. Prints the slope along the course and
## checks for trees on the piste. Downhill is up the page.
## Run: godot --headless --path . -s tools/course_map.gd -- --out=course.png [--length=1500] [--swing=30] [--tilt=19]


func _init() -> void:
	_run()


func _run() -> void:
	var out := "user://course_map.png"
	var s := DownhillTerrainSettings.new()
	s.snowy = true
	s.trails = true
	s.course = true
	s.tilt_degrees = 19.0
	s.wander_degrees = 18.0
	s.forest_amount = 0.45
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		if a.begins_with("--length="):
			s.course_length = float(a.trim_prefix("--length="))
		if a.begins_with("--swing="):
			s.course_swing = float(a.trim_prefix("--swing="))
		if a.begins_with("--tilt="):
			s.tilt_degrees = float(a.trim_prefix("--tilt="))
		if a.begins_with("--seed="):
			s.seed = int(a.trim_prefix("--seed="))
	var terrain := DownhillTerrain.new()
	terrain.settings = s
	terrain.view_cells = 1
	root.add_child(terrain)
	while not terrain.is_ready():
		await process_frame
	var pts := s.get_course_points()
	var box := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		box = box.expand(p)
	box = box.grow(260.0)
	var fine := s.cell_size / float(1 << terrain.max_lod) / float(terrain.tree_grid)
	var w := int(box.size.x / fine)
	var h := int(box.size.y / fine)
	var image := Image.create(w, h, false, Image.FORMAT_RGB8)
	image.fill(Color(0.93, 0.95, 0.98))
	var on_piste := 0
	for j in h:
		for i in w:
			var fx := floori(box.position.x / fine) + i
			var fz := floori(box.position.y / fine) + j
			var wx := (float(fx) + 0.5) * fine
			var wz := (float(fz) + 0.5) * fine
			var col := Color(0.93, 0.95, 0.98)
			if s.course_distance(wx, wz) < s.course_width * 0.5:
				col = Color(0.7, 0.82, 0.98)
			elif s.lift_distance(wx, wz) < s.course_lift_width * 0.5 or s.lift_clear(wx, wz):
				col = Color(0.75, 0.6, 0.85)
			elif s.course_clear(wx, wz):
				col = Color(0.98, 0.9, 0.7)
			elif s.on_trail(wx, wz):
				col = Color(0.85, 0.55, 0.45)
			var t := terrain._tree_at(s, fx, fz, fine)
			if t != Vector3.ZERO:
				col = Color(0.1, 0.3, 0.15)
				if s.course_distance(t.x, t.y) < s.course_width * 0.5:
					on_piste += 1
			# Downhill (-z) up the page.
			image.set_pixel(i, h - 1 - j, col)
	image.save_png(out)
	# The slope along the course, every 8 m.
	var steepest := 0.0
	var uphill := 0
	var fin := s.get_course_finish_index()
	for k in range(1, pts.size()):
		var drop := s.height(pts[k - 1].x, pts[k - 1].y) - s.height(pts[k].x, pts[k].y)
		var deg := rad_to_deg(atan2(drop, pts[k].distance_to(pts[k - 1])))
		if k <= fin:
			steepest = maxf(steepest, deg)
			if deg < 0.0:
				uphill += 1
	var start_h := s.height(pts[0].x, pts[0].y)
	var fin_h := s.height(pts[fin].x, pts[fin].y)
	var end_h := s.height(pts[pts.size() - 1].x, pts[pts.size() - 1].y)
	print("course map: %d x %d m, saved %s" % [int(box.size.x), int(box.size.y), out])
	print("course: drop to the finish %.0f m (%.1f degrees on average), steepest %.0f degrees, %d uphill bits of 8 m, run-out drops %.1f m, trees on the piste %d" % [
		start_h - fin_h, rad_to_deg(atan2(start_h - fin_h, s.course_length)), steepest, uphill, fin_h - end_h, on_piste])
	quit()
