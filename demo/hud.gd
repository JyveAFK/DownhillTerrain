extends Label
## On-screen read-out: frame rate, position, how far you have come down, cells and streaming.

@export var terrain: DownhillTerrain
@export var camera: Camera3D

var _done := 0
var _total := 0
var _start_height := INF


func _ready() -> void:
	if terrain != null:
		terrain.progress.connect(func(done: int, total: int) -> void:
			_done = done
			_total = total)


func _process(_delta: float) -> void:
	if terrain == null or camera == null or not terrain.is_ready():
		return
	var w := terrain.to_world(camera.global_position)
	var ground := terrain.get_height(camera.global_position.x, camera.global_position.z)
	if _start_height == INF:
		_start_height = w.y
	var state := "ready"
	if terrain.is_loading():
		state = "building cells %d / %d (%d%%)" % [_done, _total, floori(100.0 * _done / maxi(_total, 1))]
	var pilot: String = "on" if camera.get("autopilot") else "off"
	text = "%d fps   %s\nposition %.0f, %.0f   height %.0f m (%.0f m above the land)   come down %.0f m   speed %.0f m/s\nslope %.1f degrees   cells on screen %d   waiting %d   kept %d (%.0f MB)   built %d\nbuilding %d of %d at once (target %s)   late frames %d\nRight mouse or Tab: look   WASD QE: fly   Shift: fast   Wheel: speed   F: autopilot downhill (%s)   B: drop a boulder" % [
		Engine.get_frames_per_second(), state, w.x, w.z, w.y, camera.global_position.y - ground, _start_height - w.y, camera.speed,
		terrain.settings.tilt_degrees, terrain.get_cell_count(), terrain.get_pending_count(), terrain.get_cached_count(), terrain.get_cache_mb(), terrain.get_build_count(),
		terrain.get_builder_count(), terrain.get_max_builders(),
		"%d fps" % terrain.target_fps if terrain.target_fps > 0 else "off", terrain.get_late_frame_count(), pilot]
