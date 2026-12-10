extends SceneTree
## Checks that stepped (level) clouds keep flat bases on the slope: at random points inside
## clouds, how much the drop for the slope changes over 20 m sideways. Level clouds: about 0
## inside each cloud. Sheared clouds: the full slope (tan(tilt) x 20 m).
## Run: godot --headless --path . -s tools/cloud_step_test.gd

func _init() -> void:
	var data: DownhillCloudData = load("res://addons/downhill_terrain/clouds/baked/cloud_data.res")
	var settings: DownhillTerrainSettings = load("res://demo/terrain_settings.tres")
	await settings.prepare()
	var clouds := DownhillCloudRenderer.new()
	clouds.resCloudData = data
	clouds.set_slope(settings.get_slope(), Vector2(0.0, -1.0), settings.get_waves())
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for level in [true, false]:
		clouds.bolLevelClouds = level
		var total := 0.0
		var flat := 0
		var count := 0
		var tries := 0
		while count < 400 and tries < 200000:
			tries += 1
			var p := Vector3(rng.randf_range(-30000.0, 30000.0), 0.0, rng.randf_range(-30000.0, 30000.0))
			var lift := p.y - clouds.to_cloud_space(p).y # The drop applied at this spot.
			p.y = data.fltCumulusBase + 300.0 - lift # Put the point at cloud level in cloud space.
			if clouds.get_cloud_density(p) < 0.3:
				continue
			var q := p + Vector3(20.0, 0.0, -20.0).normalized() * 20.0
			var change := absf((p.y - clouds.to_cloud_space(p).y) - (q.y - clouds.to_cloud_space(q).y))
			total += change
			if change < 0.5:
				flat += 1
			count += 1
		print("%s clouds: %d points inside clouds; drop changes by %.2f m per 20 m on average (slope alone: %.2f m); %d%% of points level to 0.5 m" % [
			"level" if level else "sheared", count, total / maxf(count, 1), settings.get_slope() * 20.0, flat * 100 / maxi(count, 1)])
	clouds.free()
	quit()
