extends SceneTree
## Rides the lava demo's board down the river for a few minutes of game time, turning now and then,
## and checks it stays on the lava and out of the ground, that the effects follow it, that blobs go
## up and come down on the surface, and that all of it survives floating-origin shifts.
## Run: godot --headless --path . --fixed-fps 60 -s tools/lava_ride_test.gd [-- --seconds=N]

var _intThrown: int = 0
var _intLanded: int = 0
var _intInLava: int = 0
var _intShifts: int = 0
var _fltWorstLanding: float = 0.0


func _init() -> void:
	_run()


func _run() -> void:
	var fltSeconds: float = 180.0
	for strArg: String in OS.get_cmdline_user_args():
		if strArg.begins_with("--seconds="):
			fltSeconds = float(strArg.trim_prefix("--seconds="))
	var nodScene: Node = load("res://demo/lava_demo.tscn").instantiate()
	var nodClouds: Node = nodScene.get_node("Clouds")
	nodScene.remove_child(nodClouds)
	nodClouds.free()
	var nodTerrain: DownhillTerrain = nodScene.get_node("DownhillTerrain")
	nodTerrain.view_cells = 1
	nodTerrain.max_lod = 3
	nodTerrain.trees = false
	root.add_child(nodScene)
	while not nodTerrain.is_ready():
		await process_frame
	var nodRider: Node3D = nodScene.get_node("Rider")
	var nodEffects: DownhillTerrainLavaRider = nodScene.get_node("LavaRiderEffects")
	var nodBlobs: DownhillTerrainLavaBlobs = nodScene.get_node("LavaBlobs")
	nodTerrain.origin_shifted.connect(func(_vc3Offset: Vector3) -> void: _intShifts += 1)
	nodBlobs.blob_thrown.connect(func(_vc3Place: Vector3) -> void: _intThrown += 1)
	nodBlobs.blob_landed.connect(func(vc3Place: Vector3, _fltSize: float, bolLava: bool) -> void:
		_intLanded += 1
		_intInLava += int(bolLava)
		_fltWorstLanding = maxf(_fltWorstLanding, absf(vc3Place.y - nodTerrain.get_height(vc3Place.x, vc3Place.z))))
	nodRider.bolByHand = true
	nodRider.start()
	var vc3From: Vector3 = nodTerrain.to_world(nodRider.global_position)
	var intFrames: int = int(fltSeconds * 60.0)
	var intOnLava: int = 0
	var intSpray: int = 0
	var fltDeepest: float = 0.0
	var fltFastest: float = 0.0
	var fltWorstEffect: float = 0.0
	for intFrame: int in intFrames:
		nodRider.steer = 1.0 if intFrame % 600 > 570 else (-1.0 if intFrame % 600 > 270 and intFrame % 600 < 300 else 0.0)
		await process_frame
		var vc3Place: Vector3 = nodRider.global_position
		fltDeepest = maxf(fltDeepest, nodTerrain.get_height(vc3Place.x, vc3Place.z) - vc3Place.y)
		intOnLava += int(nodTerrain.get_lava(vc3Place.x, vc3Place.z) > 0.5)
		intSpray += int(nodEffects.spray > 0.3)
		fltFastest = maxf(fltFastest, nodEffects.speed)
		if nodEffects.spray > 0.3:
			fltWorstEffect = maxf(fltWorstEffect, nodEffects._nodSpray.global_position.distance_to(vc3Place))
		if intFrame % 1800 == 1799:
			print("ridden %.0f of %.0f s (%d%%)" % [intFrame / 60.0, fltSeconds, 100 * intFrame / intFrames])
	var vc3Way: Vector3 = nodTerrain.to_world(nodRider.global_position) - vc3From
	print("ride: %.0f m down the slope, dropped %.0f m, top speed %.0f m/s, on lava %.0f%% of the time, deepest in the ground %.2f m, origin shifts %d" % [
		-vc3Way.z, -vc3Way.y, fltFastest, 100.0 * intOnLava / intFrames, fltDeepest, _intShifts])
	print("spray: %.0f%% of the time, at most %.1f m from the board" % [100.0 * intSpray / intFrames, fltWorstEffect])
	print("blobs: %d thrown, %d landed (%d in lava), at most %.2f m off the surface" % [_intThrown, _intLanded, _intInLava, _fltWorstLanding])
	quit()
