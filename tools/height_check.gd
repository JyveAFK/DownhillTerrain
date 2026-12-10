extends SceneTree
## Quick look at the height function: a profile down the fall line, pool counts, the cost of
## one height sample, and a shaded relief map (tools/out/relief.png).
## Run: godot --headless -s tools/height_check.gd [-- --wander=25 --tilt=10 --size=6000 --out=path.png]

func _init() -> void:
	var s := DownhillTerrainSettings.new()
	var size := 6000.0
	var out := "res://tools/out/relief.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wander="): s.wander_degrees = float(a.get_slice("=", 1))
		if a.begins_with("--tilt="): s.tilt_degrees = float(a.get_slice("=", 1))
		if a.begins_with("--size="): size = float(a.get_slice("=", 1))
		if a.begins_with("--out="): out = a.get_slice("=", 1)
	await s.prepare()
	print("slope %.1f degrees = %.3f m per m; wander %.0f degrees" % [s.tilt_degrees, s.get_slope(), s.wander_degrees])
	var line := ""
	for i in 21:
		var z := -float(i) * 500.0
		line += "%.0f " % s.height(0.0, z)
	print("height every 500 m downhill from the origin: ", line)
	var t0 := Time.get_ticks_usec()
	var acc := 0.0
	for i in 20000:
		acc += s.height(float(i % 200) * 13.7, float(i / 200) * 11.3)
	print("one height sample: %.1f us" % (float(Time.get_ticks_usec() - t0) / 20000.0))
	var found := s.pools_in(-20000.0, -20000.0, 40000.0)
	var tries := 0
	var g := s.pool_spacing
	tries = int(pow(40000.0 / g, 2.0) * s.pool_chance)
	print("pools in 40 x 40 km: %d of about %d tries" % [found.size(), tries])
	# Shaded relief of size x size metres centred downhill of the origin.
	var px := 600
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	var step := size / float(px)
	var h := PackedFloat32Array()
	h.resize(px * px)
	for j in px:
		for i in px:
			h[j * px + i] = s.height(-size * 0.5 + float(i) * step, -size + float(j) * step)
	var light := Vector3(-0.5, 0.7, -0.4).normalized()
	for j in px:
		for i in px:
			var hx := h[j * px + mini(i + 1, px - 1)] - h[j * px + maxi(i - 1, 0)]
			var hz := h[mini(j + 1, px - 1) * px + i] - h[maxi(j - 1, 0) * px + i]
			var n := Vector3(-hx, 2.0 * step, -hz).normalized()
			var shade := clampf(n.dot(light), 0.0, 1.0)
			var x := -size * 0.5 + float(i) * step
			var z := -size + float(j) * step
			var rel := s.relief(x, z)
			var col := Color(0.35, 0.55, 0.25).lerp(Color(0.9, 0.85, 0.7), clampf(rel / 400.0 + 0.4, 0.0, 1.0)) * (0.35 + 0.75 * shade)
			if s.water_level(x, z) > h[j * px + i]:
				col = Color(0.15, 0.35, 0.7)
			img.set_pixel(i, j, col)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tools/out"))
	img.save_png(out)
	print("saved ", out, " (", size, " m square, uphill at the bottom edge, downhill at the top)")
	quit()
