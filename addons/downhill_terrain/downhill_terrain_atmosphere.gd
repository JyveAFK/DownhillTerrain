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

@export_group("Lava")
## On a lava world (DownhillTerrainSettings.lava) the air is full of smoke and dust: the clouds are
## switched off, the sky is grey by day, and by night it is dark with the lava's glow all along
## the horizon. The sky overhead and at the horizon, by day and by night (the fog matches the
## horizon). ProceduralSkyMaterial only.
@export var lava_day_sky: Color = Color(0.3, 0.295, 0.29)
@export var lava_day_horizon: Color = Color(0.54, 0.485, 0.435)
@export var lava_night_sky: Color = Color(0.022, 0.014, 0.014)
@export var lava_night_horizon: Color = Color(0.46, 0.15, 0.05)
## How far up the sky the glow reaches (the sky material's sky_curve; lower hugs the horizon).
@export_range(0.01, 0.3) var lava_glow_height: float = 0.07
## Distance fog on a lava world (instead of distance_fog).
@export var lava_fog: float = 0.00028
## Turn on the Environment's glow (bloom) on a lava world, so lava and embers shine.
@export var lava_bloom: bool = true
## How much brighter the lava and the cracks glow at night (1 = the same as by day).
@export_range(1.0, 3.0) var lava_night_glow: float = 1.5
## The sun, to tell day from night (its height and light_energy). Empty = the clouds' sun.
@export var sun: DirectionalLight3D
## The sun's light_energy that counts as full daylight on a lava world.
@export var lava_daylight_energy: float = 0.7

var _slope_given := false
var _smoky := false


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
	var lava := terrain.settings != null and terrain.settings.lava
	if lava:
		if not _smoky:
			_smoky = true
			_start_smoke()
		if clouds != null:
			_hide_clouds()
		terrain.set_lava_night(1.0 - get_daylight(), lava_night_glow)
	if world_environment == null or world_environment.environment == null:
		return
	var env := world_environment.environment
	var camera := get_viewport().get_camera_3d()
	if depth_haze and camera != null and terrain.is_ready():
		var p := camera.global_position
		env.fog_enabled = true
		env.fog_height = terrain.get_trend(p.x, p.z) - haze_start_below
		env.fog_height_density = haze_density
		env.fog_density = lava_fog if lava else distance_fog
	if match_fog_to_sky and env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var sky := env.sky.sky_material as ProceduralSkyMaterial
		if lava:
			# In steps, as every change makes Godot work out the sky's lighting again.
			var day := snappedf(get_daylight(), 0.02)
			var top := lava_night_sky.lerp(lava_day_sky, day)
			var horizon := lava_night_horizon.lerp(lava_day_horizon, day)
			if sky.sky_top_color != top or sky.sky_horizon_color != horizon:
				sky.sky_top_color = top
				sky.sky_horizon_color = horizon
		env.fog_light_color = sky.sky_horizon_color
		# Only when they differ: any write to a sky material makes Godot work out the sky's
		# lighting again, which is slow, even if the colour is the same.
		if sky.ground_horizon_color != sky.sky_horizon_color:
			sky.ground_horizon_color = sky.sky_horizon_color
		var below := sky.sky_horizon_color.darkened(0.08)
		if sky.ground_bottom_color != below:
			sky.ground_bottom_color = below


## 0 (night) to 1 (day), from the sun's height and light_energy.
func get_daylight() -> float:
	var light := sun if sun != null else (clouds.get_sun_light() if clouds != null else null)
	if light == null:
		return 1.0
	if not light.is_visible_in_tree():
		return 0.0
	return smoothstep(-0.12, 0.1, light.global_transform.basis.z.normalized().y) * clampf(light.light_energy / maxf(lava_daylight_energy, 0.001), 0.0, 1.0)


## The smoky sky and bloom, once, as a lava world starts.
func _start_smoke() -> void:
	if world_environment != null and world_environment.environment != null:
		var sky := world_environment.environment.sky
		if sky != null and sky.sky_material is ProceduralSkyMaterial:
			(sky.sky_material as ProceduralSkyMaterial).sky_curve = lava_glow_height
	if lava_bloom and world_environment != null and world_environment.environment != null:
		var env := world_environment.environment
		env.glow_enabled = true
		env.glow_intensity = 0.7
		env.glow_bloom = 0.0
		env.glow_hdr_threshold = 1.0
	print("[DownhillTerrain] lava world: smoky sky, no clouds, bloom %s" % ("on" if lava_bloom else "off"))


## Stops the clouds and hides what they drew. They are drawn by children made once they are ready.
func _hide_clouds() -> void:
	if clouds.process_mode == Node.PROCESS_MODE_DISABLED or not clouds.bolReady:
		return
	clouds.process_mode = Node.PROCESS_MODE_DISABLED
	for child in clouds.get_children():
		if child is SubViewport:
			(child as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
		elif child is Node3D:
			(child as Node3D).visible = false
