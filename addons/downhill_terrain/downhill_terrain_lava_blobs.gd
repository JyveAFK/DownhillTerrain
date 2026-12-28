class_name DownhillTerrainLavaBlobs
extends Node3D
## Blobs of lava thrown up out of the rivers near a target: they rise, glowing, arc over and crash
## back down with a splash. Also drifting embers in the air round the camera.
##
## Add it anywhere and set `terrain`. For a game: get_blobs_near() says what could hit you,
## blob_landed when and where one comes down, and throw_blob() makes one on cue.

signal blob_thrown(position: Vector3)
## Where a blob came down (scene position), its size in metres, and true if it fell in lava.
signal blob_landed(position: Vector3, size: float, in_lava: bool)

@export var terrain: DownhillTerrain
## What they erupt around. Empty = the active camera.
@export var target: Node3D

@export_group("Blobs")
## Average seconds between blobs (0 = none).
@export var seconds_between: float = 0.7
## The most in the air at once.
@export_range(1, 32) var most_at_once: int = 9
## How far down (positive) and up the river from the target they erupt, in metres.
@export var furthest_ahead: float = 170.0
@export var furthest_behind: float = 30.0
## None this close to the target when they leave the lava (metres).
@export var clear_distance: float = 14.0
## Only near a river: none when its nearest point is further off than this (metres).
@export var river_reach: float = 140.0
## Size across, how high they rise, and how far they land from where they left (metres).
@export var size_min: float = 0.7
@export var size_max: float = 2.4
@export var rise_min: float = 7.0
@export var rise_max: float = 24.0
@export var throw_distance: float = 14.0
@export var gravity: float = 13.0
## Light from the blob nearest the target (one small light without shadows; 0 = none).
@export var light_energy: float = 6.0

@export_group("Air")
## Embers drifting in the air round the camera (0 = none).
@export_range(0, 2000) var air_embers: int = 220

const intSplashes: int = 6

var _dicBlobArray: Array[Dictionary] = [] # Each: node, trail, live, velocity, size, age, flight.
var _nodSplashArray: Array[GPUParticles3D] = []
var _intNextSplash: int = 0
var _nodAir: GPUParticles3D
var _nodLight: OmniLight3D
var _fltWait: float = 0.5
var _objRandom: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	var resBall: SphereMesh = SphereMesh.new()
	resBall.radius = 0.5
	resBall.height = 1.0
	resBall.radial_segments = 16
	resBall.rings = 10
	var resMaterial: ShaderMaterial = ShaderMaterial.new()
	resMaterial.shader = load("res://addons/downhill_terrain/shaders/lava_blob.gdshader")
	resBall.material = resMaterial
	for intBlob: int in most_at_once:
		var nodBlob: MeshInstance3D = MeshInstance3D.new()
		nodBlob.mesh = resBall
		nodBlob.visible = false
		nodBlob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(nodBlob)
		var nodTrail: GPUParticles3D = DownhillTerrainLavaEffects.make_droplets(26, 0.8, 0.5)
		var resTrail: ParticleProcessMaterial = nodTrail.process_material
		resTrail.initial_velocity_max = 1.5
		resTrail.spread = 180.0
		resTrail.gravity = Vector3(0.0, -6.0, 0.0)
		add_child(nodTrail)
		_dicBlobArray.append({"node": nodBlob, "trail": nodTrail, "live": false})
	for intSplash: int in intSplashes:
		var nodSplash: GPUParticles3D = DownhillTerrainLavaEffects.make_droplets(90, 1.5, 0.6)
		nodSplash.one_shot = true
		nodSplash.explosiveness = 0.92
		var resSplash: ParticleProcessMaterial = nodSplash.process_material
		resSplash.spread = 52.0
		resSplash.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		add_child(nodSplash)
		_nodSplashArray.append(nodSplash)
	if air_embers > 0:
		_nodAir = DownhillTerrainLavaEffects.make_embers(air_embers, 6.0, 0.09)
		var resAir: ParticleProcessMaterial = _nodAir.process_material
		resAir.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		resAir.emission_box_extents = Vector3(38.0, 12.0, 38.0)
		resAir.gravity = Vector3(0.6, 0.35, 0.2)
		resAir.initial_velocity_max = 1.6
		resAir.spread = 80.0
		_nodAir.preprocess = 4.0
		add_child(_nodAir)
	_nodLight = OmniLight3D.new()
	_nodLight.light_color = Color(1.0, 0.42, 0.12)
	_nodLight.omni_range = 26.0
	_nodLight.shadow_enabled = false
	_nodLight.visible = false
	add_child(_nodLight)
	if terrain != null:
		terrain.origin_shifted.connect(_on_origin_shifted)


func _on_origin_shifted(vc3Offset: Vector3) -> void:
	for dicBlob: Dictionary in _dicBlobArray:
		dicBlob.node.global_position -= vc3Offset
		dicBlob.trail.restart() # Particles in flight would be left behind by the move.
		dicBlob.trail.emitting = dicBlob.live
	for nodSplash: GPUParticles3D in _nodSplashArray:
		nodSplash.global_position -= vc3Offset
	if _nodAir != null:
		_nodAir.restart()


func _process(fltDelta: float) -> void:
	if terrain == null or not terrain.is_ready() or not terrain.settings.lava:
		return
	var nodCamera: Camera3D = get_viewport().get_camera_3d()
	var nodCentre: Node3D = target if target != null else nodCamera
	if nodCentre == null:
		return
	if _nodAir != null and nodCamera != null:
		# Only where there is hot ground about, below the camera.
		var vc3Eye: Vector3 = nodCamera.global_position
		_nodAir.emitting = vc3Eye.y - terrain.get_height(vc3Eye.x, vc3Eye.z) < 60.0
		_nodAir.global_position = vc3Eye - nodCamera.global_transform.basis.z * 26.0
	_move_blobs(fltDelta, nodCentre.global_position)
	if seconds_between <= 0.0:
		return
	_fltWait -= fltDelta
	if _fltWait <= 0.0:
		_fltWait = seconds_between * _objRandom.randf_range(0.4, 1.6)
		_erupt(nodCentre.global_position)


## Throws one from the nearest river, if there is one close enough.
func _erupt(vc3Centre: Vector3) -> void:
	var vc3From: Vector3 = terrain.get_river_point(vc3Centre.x, vc3Centre.z, _objRandom.randf_range(-furthest_behind, furthest_ahead), _objRandom.randf() < 0.5)
	if not vc3From.is_finite():
		return
	var fltAway: float = vc3From.distance_to(vc3Centre)
	if fltAway < clear_distance or fltAway > furthest_ahead + river_reach:
		return
	var fltTurn: float = _objRandom.randf() * TAU
	var fltFar: float = throw_distance * sqrt(_objRandom.randf())
	# Mostly along the river, so most of them fall back in it.
	var vc3To: Vector3 = vc3From + terrain.get_lava_flow(vc3From.x, vc3From.z) * cos(fltTurn) * fltFar * 1.6 + Vector3(cos(fltTurn), 0.0, sin(fltTurn)) * fltFar * 0.6
	throw_blob(vc3From, vc3To, _objRandom.randf_range(rise_min, rise_max), lerpf(size_min, size_max, pow(_objRandom.randf(), 1.7)))


## Throws a blob from one scene position to come down at another (its height is worked out), rising
## `rise` metres. False if there are already most_at_once in the air.
func throw_blob(vc3From: Vector3, vc3To: Vector3, rise: float, size: float) -> bool:
	for dicBlob: Dictionary in _dicBlobArray:
		if dicBlob.live:
			continue
		vc3To.y = terrain.get_height(vc3To.x, vc3To.z)
		var fltTop: float = maxf(rise, vc3To.y - vc3From.y + 2.0)
		var fltUp: float = sqrt(2.0 * gravity * fltTop)
		var fltFlight: float = fltUp / gravity + sqrt(2.0 * maxf(fltTop - (vc3To.y - vc3From.y), 0.0) / gravity)
		dicBlob.velocity = Vector3((vc3To.x - vc3From.x) / fltFlight, fltUp, (vc3To.z - vc3From.z) / fltFlight)
		dicBlob.live = true
		dicBlob.size = size
		dicBlob.age = 0.0
		dicBlob.flight = fltFlight
		var nodBlob: MeshInstance3D = dicBlob.node
		nodBlob.global_position = vc3From
		nodBlob.scale = Vector3.ONE * size
		nodBlob.set_instance_shader_parameter("cooling", 0.0)
		nodBlob.set_instance_shader_parameter("blob_seed", _objRandom.randf())
		nodBlob.visible = true
		dicBlob.trail.global_position = vc3From
		dicBlob.trail.process_material.scale_max = size * 0.35
		dicBlob.trail.emitting = true
		_splash(vc3From, size * 0.7)
		blob_thrown.emit(vc3From)
		return true
	return false


## Blobs in the air within `radius` metres of a scene position: an Array of Vector4(x, y, z, size).
func get_blobs_near(position_near: Vector3, radius: float) -> Array[Vector4]:
	var vc4FoundArray: Array[Vector4] = []
	for dicBlob: Dictionary in _dicBlobArray:
		if dicBlob.live:
			var vc3Place: Vector3 = dicBlob.node.global_position
			if vc3Place.distance_to(position_near) <= radius + dicBlob.size * 0.5:
				vc4FoundArray.append(Vector4(vc3Place.x, vc3Place.y, vc3Place.z, dicBlob.size))
	return vc4FoundArray


func _move_blobs(fltDelta: float, vc3Centre: Vector3) -> void:
	var fltNearest: float = INF
	var vc3Lit: Vector3 = Vector3.ZERO
	var fltLitSize: float = 0.0
	for dicBlob: Dictionary in _dicBlobArray:
		if not dicBlob.live:
			continue
		var nodBlob: MeshInstance3D = dicBlob.node
		dicBlob.age += fltDelta
		# Both halves of the fall for this frame, so the arc is the same at any frame rate.
		nodBlob.global_position += dicBlob.velocity * fltDelta + Vector3.DOWN * gravity * 0.5 * fltDelta * fltDelta
		dicBlob.velocity.y -= gravity * fltDelta
		var vc3Place: Vector3 = nodBlob.global_position
		# Stretched along its flight while it is fast, round at the top.
		var fltStretch: float = clampf(dicBlob.velocity.length() / 45.0, 0.0, 0.4)
		var vc3Way: Vector3 = dicBlob.velocity.normalized()
		var vc3Side: Vector3 = vc3Way.cross(Vector3(0.12, 0.05, 0.99)).normalized()
		nodBlob.global_transform.basis = Basis(vc3Side * dicBlob.size * (1.0 - fltStretch * 0.4), vc3Way * dicBlob.size * (1.0 + fltStretch), vc3Side.cross(vc3Way) * dicBlob.size * (1.0 - fltStretch * 0.4))
		nodBlob.set_instance_shader_parameter("cooling", clampf(dicBlob.age / dicBlob.flight, 0.0, 1.0) * 0.7)
		dicBlob.trail.global_position = vc3Place
		var fltGround: float = terrain.get_height(vc3Place.x, vc3Place.z)
		if dicBlob.velocity.y < 0.0 and vc3Place.y <= fltGround + dicBlob.size * 0.15:
			dicBlob.live = false
			nodBlob.visible = false
			dicBlob.trail.emitting = false
			vc3Place.y = fltGround
			_splash(vc3Place, dicBlob.size * 1.35)
			blob_landed.emit(vc3Place, dicBlob.size, terrain.get_lava(vc3Place.x, vc3Place.z) > 0.5)
			continue
		if vc3Place.distance_to(vc3Centre) < fltNearest:
			fltNearest = vc3Place.distance_to(vc3Centre)
			vc3Lit = vc3Place
			fltLitSize = dicBlob.size
	_nodLight.visible = light_energy > 0.0 and fltNearest < 120.0
	if _nodLight.visible:
		_nodLight.global_position = vc3Lit
		_nodLight.light_energy = light_energy * clampf(fltLitSize / size_max, 0.2, 1.0) * smoothstep(120.0, 70.0, fltNearest)


func _splash(vc3Place: Vector3, fltSize: float) -> void:
	var nodSplash: GPUParticles3D = _nodSplashArray[_intNextSplash]
	_intNextSplash = (_intNextSplash + 1) % intSplashes
	var resSplash: ParticleProcessMaterial = nodSplash.process_material
	resSplash.emission_sphere_radius = fltSize * 0.4
	resSplash.scale_max = clampf(fltSize * 0.22, 0.15, 0.6)
	resSplash.initial_velocity_min = 2.0 + fltSize * 1.2
	resSplash.initial_velocity_max = 5.0 + fltSize * 3.6
	nodSplash.global_position = vc3Place + Vector3.UP * 0.1
	nodSplash.restart()
	nodSplash.emitting = true
