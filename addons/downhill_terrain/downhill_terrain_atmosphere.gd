class_name DownhillTerrainAtmosphere
extends Node
## Ties the scene's air to the downhill terrain:
##  - Clouds: gives the DownhillCloudRenderer the terrain's slope, so the cloud layers fall with
##    the ground, and passes on every floating-origin shift so they stay in place.
##  - Depth haze: keeps the WorldEnvironment's height fog a set distance below the slope under
##    the camera, so the land far down the slope fades into haze instead of showing the end of
##    the generated cells.
##  - Sky: matches the fog colour to the sky's horizon, and the sky below the horizon to the
##    fog, so looking far downhill reads as haze.
##
## It only changes the fog and sky values named here; everything else in your Environment
## stays as you set it.

@export var terrain: DownhillTerrain
## Optional: the clouds. Leave empty for no clouds.
@export var clouds: DownhillCloudRenderer
## Your WorldEnvironment node.
@export var world_environment: WorldEnvironment

@export_group("Depth haze")
## Keep the height fog following the slope. Off = the fog is left exactly as you set it.
@export var depth_haze: bool = true
## The haze starts this many metres below the slope under the camera.
@export var haze_start_below: float = 120.0
## How quickly the haze thickens with depth below that (the Environment's fog_height_density).
@export var haze_density: float = 0.0016
## Ordinary distance fog (the Environment's fog_density), for the far edge of the land.
@export var distance_fog: float = 0.00005

@export_group("Sky")
## Copy the sky's horizon colour into the fog, and the fog colour into the sky below the
## horizon (ProceduralSkyMaterial only).
@export var match_fog_to_sky: bool = true

var _slope_given := false


func _ready() -> void:
	# After the clouds (1000), which set the sky colours each frame.
	process_priority = 1001
	if terrain != null:
		terrain.origin_shifted.connect(_on_origin_shifted)
	if clouds != null and world_environment != null and world_environment.environment != null:
		var env := world_environment.environment
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial and clouds.resSkyMaterial == null:
			clouds.resSkyMaterial = env.sky.sky_material
	print("[DownhillTerrain] atmosphere: clouds %s, depth haze %s" % ["on" if clouds != null else "off", "on" if depth_haze else "off"])


func _on_origin_shifted(offset: Vector3) -> void:
	if clouds != null:
		clouds.shift_origin(offset)


func _process(_delta: float) -> void:
	if terrain == null:
		return
	if not _slope_given and terrain.is_ready():
		_slope_given = true
		if clouds != null:
			var s := terrain.settings
			var heading := deg_to_rad(s.downhill_heading)
			clouds.set_slope(s.get_slope(), Vector2(sin(heading), -cos(heading)), s.get_waves())
			# The clouds' own origin offset must match the terrain's (it may have shifted already).
			var missing := terrain.get_origin() - clouds.vc3WorldOffset
			if not missing.is_zero_approx():
				clouds.shift_origin(missing)
			print("[DownhillTerrain] clouds follow the slope: %.1f degrees, %d wander waves" % [s.tilt_degrees, s.get_waves().size()])
	if world_environment == null or world_environment.environment == null:
		return
	var env := world_environment.environment
	var camera := get_viewport().get_camera_3d()
	if depth_haze and camera != null and terrain.is_ready():
		var p := camera.global_position
		env.fog_enabled = true
		env.fog_height = terrain.get_trend(p.x, p.z) - haze_start_below
		env.fog_height_density = haze_density
		env.fog_density = distance_fog
	if match_fog_to_sky and env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var sky := env.sky.sky_material as ProceduralSkyMaterial
		env.fog_light_color = sky.sky_horizon_color
		# Only when they differ: any write to a sky material makes Godot work out the sky's
		# lighting again, which is slow, even if the colour is the same.
		if sky.ground_horizon_color != sky.sky_horizon_color:
			sky.ground_horizon_color = sky.sky_horizon_color
		var below := sky.sky_horizon_color.darkened(0.08)
		if sky.ground_bottom_color != below:
			sky.ground_bottom_color = below
