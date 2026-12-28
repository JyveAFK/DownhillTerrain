class_name DownhillTerrainLavaRider
extends Node3D
## Effects for something riding on a lava world (a board, a vehicle): embers blasting out behind it,
## molten lava sprayed up when it digs into a turn, and a glow from below that lights the rider.
##
## Add it anywhere, set `terrain` and `rider`, and it works out the rest from how the rider moves:
## it never moves or changes the rider, so it fits any controller. The node's own position is not
## used. For your own carving or braking, set extra_spray (0 to 1).

@export var terrain: DownhillTerrain
## The thing riding. Its position should be where it touches the ground.
@export var rider: Node3D
## How high above the ground (metres) still counts as riding on it.
@export var contact_height: float = 1.2

@export_group("Embers")
## Speed (metres a second) for the full blast of embers.
@export var ember_speed: float = 30.0
@export_range(0, 1000) var ember_count: int = 260
@export var ember_size: float = 0.08

@export_group("Spray")
## How hard a turn has to be for the full spray: sideways push in metres per second squared.
@export var spray_turn: float = 16.0
@export_range(0, 2000) var spray_count: int = 800
@export var spray_size: float = 0.12
## Speed the spray leaves at, as a share of the rider's speed.
@export_range(0.0, 1.0) var spray_throw: float = 0.45

@export_group("Glow from below")
## A light under the rider, bright over lava and dim over hot, cracked basalt. One small light
## without shadows. 0 = none.
@export var glow_energy: float = 6.0
@export var glow_range: float = 7.0
@export var glow_color: Color = Color(1.0, 0.4, 0.1)
## How far below the rider's contact point the light sits, so it only lights from underneath.
@export var glow_below: float = 0.7
## How far towards the camera the light is moved (metres). Straight below, it would only catch the
## undersides, and the side of the rider you see would stay dark.
@export var glow_toward_camera: float = 1.7
## Which visual layers the light reaches (all of them, as it comes).
@export_flags_3d_render var glow_layers: int = 0xFFFFF

## 0 to 1: added to the spray from turning, for a game's own hard carve, brake or landing.
var extra_spray: float = 0.0
## What it worked out last frame, for sounds, camera shake or scoring: metres a second; 0 to 1 on
## lava; 0 to 1 heat of the ground below; 0 to 1 spray; and which side it goes (-1 left, 1 right).
var speed: float = 0.0
var on_lava: float = 0.0
var heat: float = 0.0
var spray: float = 0.0
var spray_side: float = 0.0

var _nodEmbers: GPUParticles3D
var _nodSpray: GPUParticles3D
var _nodGlow: OmniLight3D
var _vc3LastPlace: Vector3 = Vector3.INF
var _vc3LastVelocity: Vector3 = Vector3.ZERO
var _fltFlicker: float = 0.0


func _ready() -> void:
	top_level = true
	_nodEmbers = DownhillTerrainLavaEffects.make_embers(maxi(ember_count, 1), 1.3, ember_size)
	_nodSpray = DownhillTerrainLavaEffects.make_droplets(maxi(spray_count, 1), 1.0, spray_size)
	add_child(_nodEmbers)
	add_child(_nodSpray)
	_nodGlow = OmniLight3D.new()
	_nodGlow.light_color = glow_color
	_nodGlow.omni_range = glow_range
	_nodGlow.omni_attenuation = 1.2
	_nodGlow.light_specular = 0.6
	_nodGlow.light_cull_mask = glow_layers
	_nodGlow.shadow_enabled = false
	_nodGlow.visible = false
	add_child(_nodGlow)
	if terrain != null:
		terrain.origin_shifted.connect(_on_origin_shifted)


func _on_origin_shifted(vc3Offset: Vector3) -> void:
	_vc3LastPlace -= vc3Offset
	# Particles in flight would be left behind by the move, so start them afresh.
	_nodEmbers.restart()
	_nodSpray.restart()


func _process(fltDelta: float) -> void:
	if terrain == null or rider == null or not terrain.is_ready() or fltDelta <= 0.0 or not rider.is_visible_in_tree():
		_quiet()
		return
	var vc3Place: Vector3 = rider.global_position
	if not _vc3LastPlace.is_finite() or _vc3LastPlace.distance_to(vc3Place) > maxf(speed, 60.0) * fltDelta * 4.0 + 5.0:
		_vc3LastPlace = vc3Place # Just started, or put somewhere else.
		_vc3LastVelocity = Vector3.ZERO
	var fltEase: float = 1.0 - exp(-fltDelta * 12.0)
	var vc3Velocity: Vector3 = _vc3LastVelocity.lerp((vc3Place - _vc3LastPlace) / fltDelta, fltEase)
	var vc3Push: Vector3 = (vc3Velocity - _vc3LastVelocity) / fltDelta
	_vc3LastPlace = vc3Place
	_vc3LastVelocity = vc3Velocity
	speed = vc3Velocity.length()
	var fltGround: float = terrain.get_height(vc3Place.x, vc3Place.z)
	var fltAbove: float = vc3Place.y - fltGround
	var bolRiding: bool = fltAbove < contact_height
	on_lava = terrain.get_lava(vc3Place.x, vc3Place.z)
	heat = terrain.get_lava_heat(vc3Place.x, vc3Place.z)
	var vc3Forward: Vector3 = vc3Velocity / speed if speed > 0.5 else -rider.global_transform.basis.z.normalized()
	var vc3Right: Vector3 = vc3Forward.cross(Vector3.UP).normalized()

	# Embers: off the back of the board, some on hot rock, the full blast on lava.
	var fltBlast: float = clampf(speed / maxf(ember_speed, 0.1), 0.0, 1.0) * maxf(on_lava, heat * 0.35) if bolRiding else 0.0
	_drive(_nodEmbers, fltBlast)
	if fltBlast > 0.01:
		var resEmbers: ParticleProcessMaterial = _nodEmbers.process_material
		_nodEmbers.global_position = vc3Place + Vector3.UP * 0.15
		resEmbers.direction = (vc3Forward * 0.55 + Vector3.UP * 0.6).normalized() # Dragged along, then left behind.
		resEmbers.spread = 48.0
		resEmbers.initial_velocity_min = speed * 0.1
		resEmbers.initial_velocity_max = speed * 0.45 + 2.0

	# Spray: thrown to the outside of the turn, the harder the higher.
	var fltTurn: float = vc3Push.dot(vc3Right)
	var fltDig: float = smoothstep(0.12, 1.0, absf(fltTurn) / maxf(spray_turn, 0.1)) if speed > 2.0 else 0.0
	var fltWanted: float = clampf(fltDig + extra_spray, 0.0, 1.0) * on_lava if bolRiding else 0.0
	spray = lerpf(spray, fltWanted, 1.0 - exp(-fltDelta * 14.0))
	if absf(fltTurn) > 0.5:
		spray_side = -signf(fltTurn)
	_drive(_nodSpray, spray)
	if spray > 0.01:
		var resSpray: ParticleProcessMaterial = _nodSpray.process_material
		var fltThrow: float = maxf(speed * spray_throw, 4.0) * (0.5 + 0.5 * spray)
		_nodSpray.global_position = vc3Place + vc3Right * spray_side * 0.3 + Vector3.UP * 0.05
		resSpray.direction = (vc3Right * spray_side + vc3Forward * 0.7 + Vector3.UP * (0.45 + 0.4 * spray)).normalized()
		resSpray.spread = 17.0
		resSpray.initial_velocity_min = fltThrow * 0.35
		resSpray.initial_velocity_max = fltThrow

	# The glow from below: fades with height, so it drops away in a jump and comes back on landing.
	_fltFlicker += fltDelta
	var fltNear: float = clampf(1.0 - maxf(fltAbove, 0.0) / maxf(glow_range, 0.1), 0.0, 1.0)
	var fltGlow: float = maxf(on_lava, heat * 0.4) * fltNear * fltNear * glow_energy
	fltGlow *= 0.88 + 0.08 * sin(_fltFlicker * 9.0) + 0.06 * sin(_fltFlicker * 23.0) + 0.5 * spray
	_nodGlow.visible = fltGlow > 0.02
	_nodGlow.light_energy = lerpf(_nodGlow.light_energy, fltGlow, fltEase)
	var vc3Shift: Vector3 = Vector3.ZERO
	var nodCamera: Camera3D = get_viewport().get_camera_3d()
	if nodCamera != null:
		vc3Shift = nodCamera.global_position - vc3Place
		vc3Shift.y = 0.0
		vc3Shift = vc3Shift.limit_length(glow_toward_camera)
	_nodGlow.global_position = Vector3(vc3Place.x, maxf(vc3Place.y, fltGround) - glow_below, vc3Place.z) + vc3Shift


func _drive(nodParticles: GPUParticles3D, fltShare: float) -> void:
	nodParticles.emitting = fltShare > 0.01
	nodParticles.amount_ratio = clampf(fltShare, 0.01, 1.0)


func _quiet() -> void:
	_vc3LastPlace = Vector3.INF
	speed = 0.0
	spray = 0.0
	_nodEmbers.emitting = false
	_nodSpray.emitting = false
	_nodGlow.visible = false
