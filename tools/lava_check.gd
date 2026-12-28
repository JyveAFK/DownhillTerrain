extends SceneTree
## Headless check of the lava rivers: the lava always runs downhill, is flat across, agrees with
## lava_amount(), gives the same answer whichever cell asks first, and how much it adds to the time
## height() takes. Also checks the pools are flat, solid lava.
## Run: godot --headless --path . -s tools/lava_check.gd [-- --wander=N]


func _init() -> void:
	_run()


func _run() -> void:
	var resSettings: DownhillTerrainSettings = DownhillTerrainSettings.new()
	resSettings.lava = true
	for strArg: String in OS.get_cmdline_user_args():
		if strArg.begins_with("--wander="):
			resSettings.wander_degrees = float(strArg.trim_prefix("--wander="))
	await resSettings.prepare()
	var intClimbs: int = 0
	var intSteps: int = 0
	var intOff: int = 0
	var fltWorstClimb: float = 0.0
	var fltWorstTilt: float = 0.0
	var fltDeepest: float = 0.0
	var fltSteepest: float = 0.0
	var fltWaveError: float = 0.0
	for intLane: int in 12:
		var fltAcross: float = (float(intLane) - 5.5) * resSettings.lava_river_spacing
		if resSettings._river_lane(floori(fltAcross / resSettings.lava_river_spacing))[0] >= resSettings.lava_river_chance:
			continue
		var fltLast: float = INF
		for intStep: int in 2000:
			var fltDown: float = intStep * 5.0
			var arrLayout: PackedFloat64Array = resSettings.river_layout(floori(fltAcross / resSettings.lava_river_spacing), fltDown)
			var fltMiddle: float = floorf(fltAcross / resSettings.lava_river_spacing) * resSettings.lava_river_spacing + arrLayout[0]
			var vc2Point: Vector2 = resSettings._from_slope(fltDown, fltMiddle)
			fltWaveError = maxf(fltWaveError, absf(resSettings.along(vc2Point.x, vc2Point.y) - fltDown))
			var fltHeight: float = resSettings.height(vc2Point.x, vc2Point.y)
			intSteps += 1
			if resSettings.lava_amount(vc2Point.x, vc2Point.y) < 0.99:
				intOff += 1
			if fltHeight > fltLast + 0.001:
				intClimbs += 1
				fltWorstClimb = maxf(fltWorstClimb, fltHeight - fltLast)
			if fltLast < INF:
				fltSteepest = maxf(fltSteepest, (fltLast - fltHeight) / 5.0)
			fltLast = fltHeight
			var vc2Edge: Vector2 = resSettings._from_slope(fltDown, fltMiddle + arrLayout[4] * 0.8)
			fltWorstTilt = maxf(fltWorstTilt, absf(resSettings.height(vc2Edge.x, vc2Edge.y) - fltHeight))
			fltDeepest = maxf(fltDeepest, resSettings._ground(vc2Point.x, vc2Point.y, fltDown) - fltHeight)
	print("rivers: %d steps, %d climb (worst %.3f m), %d not lava, level across to %.3f m, deepest cut %.0f m, steepest fall %.0f degrees, coordinate error %.4f m" % [
		intSteps, intClimbs, fltWorstClimb, intOff, fltWorstTilt, fltDeepest, rad_to_deg(atan(fltSteepest)), fltWaveError])
	# The same answers from a thread's own copy, asked in another order.
	var resCopy: DownhillTerrainSettings = resSettings.thread_copy()
	resCopy._lava_bed_cache = {}
	resCopy._lava_ground_cache = {}
	var intDifferent: int = 0
	for intSpot: int in range(3000, 0, -1):
		var fltX: float = sin(intSpot * 1.7) * 5000.0
		var fltZ: float = cos(intSpot * 2.3) * 5000.0
		if resCopy.height(fltX, fltZ) != resSettings.height(fltX, fltZ):
			intDifferent += 1
	print("asked in another order: %d of 3000 heights differ" % intDifferent)
	var arrPools: Array = resSettings.pools_in(-6000.0, -6000.0, 12000.0)
	var intFlat: int = 0
	for dicPool: Dictionary in arrPools:
		if absf(resSettings.height(dicPool.x, dicPool.z) - dicPool.level) < 0.01 and resSettings.lava_amount(dicPool.x, dicPool.z) > 0.99:
			intFlat += 1
	print("pools: %d, flat lava in the middle: %d" % [arrPools.size(), intFlat])
	var intLava: int = 0
	for intSpot: int in 20000:
		if resSettings.lava_amount(randf_range(-8000.0, 8000.0), randf_range(-8000.0, 8000.0)) > 0.5:
			intLava += 1
	print("share of the ground that is lava: %.1f%%" % (intLava / 200.0))
	for bolRivers: bool in [false, true]:
		resCopy.lava_rivers = bolRivers
		var fltSum: float = 0.0
		var intStart: int = 0
		for intPass: int in 2: # The first pass fills the caches.
			intStart = Time.get_ticks_usec()
			for intSpot: int in 20000:
				fltSum += resCopy.height(float(intSpot % 200) * 8.0, float(intSpot / 200) * 8.0)
		print("height() with rivers %s: %.2f us" % ["on" if bolRivers else "off", float(Time.get_ticks_usec() - intStart) / 20000.0])
	quit()
