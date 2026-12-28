extends Node3D
## A simple board rider for the lava demo, to show the lava effects (not part of the addon).
## G: ride or fly. A/D: turn (hard turns dig in and spray). W: tuck, S: brake. Space: jump.
## With no steering it follows the river. N: day or night.

@export var terrain: DownhillTerrain
@export var camera: Camera3D
@export var sun: DirectionalLight3D
@export var effects: DownhillTerrainLavaRider

var riding: bool = false
## Steering, -1 to 1, from the keys; a tool can set it by hand with bolByHand.
var steer: float = 0.0
var bolByHand: bool = false

var _fltHeading: float = 0.0
var _fltSpeed: float = 0.0
var _fltFall: float = 0.0
var _fltLean: float = 0.0
var _fltDayEnergy: float = 0.7
var _nodBody: Node3D


func _ready() -> void:
	visible = false
	_fltDayEnergy = sun.light_energy
	_nodBody = Node3D.new()
	add_child(_nodBody)
	var resDark: StandardMaterial3D = StandardMaterial3D.new()
	resDark.albedo_color = Color(0.16, 0.17, 0.2)
	resDark.roughness = 0.6
	var resSuit: StandardMaterial3D = StandardMaterial3D.new()
	resSuit.albedo_color = Color(0.5, 0.52, 0.56)
	resSuit.roughness = 0.7
	_part(BoxMesh.new(), resDark, Vector3(0.0, 0.12, 0.0), Vector3(0.42, 0.07, 1.9), Vector3.ZERO)
	for fltSide: float in [-1.0, 1.0]:
		_part(CapsuleMesh.new(), resSuit, Vector3(0.05, 0.5, fltSide * 0.27), Vector3(0.22, 0.42, 0.22), Vector3(fltSide * -14.0, 0.0, 0.0))
		_part(CapsuleMesh.new(), resSuit, Vector3(0.0, 1.22, fltSide * 0.48), Vector3(0.15, 0.36, 0.15), Vector3(fltSide * 68.0, 0.0, 0.0))
	_part(CapsuleMesh.new(), resSuit, Vector3(0.0, 1.05, 0.0), Vector3(0.4, 0.4, 0.4), Vector3.ZERO)
	_part(SphereMesh.new(), resDark, Vector3(0.0, 1.62, 0.0), Vector3(0.3, 0.32, 0.3), Vector3.ZERO)
	terrain.origin_shifted.connect(func(vc3Offset: Vector3) -> void: global_position -= vc3Offset)


func _part(resMesh: Mesh, resMaterial: Material, vc3Place: Vector3, vc3Size: Vector3, vc3Turn: Vector3) -> void:
	var nodPart: MeshInstance3D = MeshInstance3D.new()
	nodPart.mesh = resMesh
	nodPart.material_override = resMaterial
	nodPart.position = vc3Place
	nodPart.rotation_degrees = vc3Turn
	nodPart.scale = vc3Size
	_nodBody.add_child(nodPart)


func _unhandled_key_input(objEvent: InputEvent) -> void:
	if not objEvent.pressed or objEvent.echo:
		return
	match objEvent.keycode:
		KEY_G:
			if riding:
				stop()
			else:
				start()
		KEY_N:
			var bolDay: bool = sun.light_energy > _fltDayEnergy * 0.5
			create_tween().tween_property(sun, "light_energy", 0.02 if bolDay else _fltDayEnergy, 3.0)


## Puts the rider on the river nearest the camera and takes the camera over.
func start() -> void:
	if not terrain.is_ready():
		return
	var vc3Place: Vector3 = terrain.get_river_point(camera.global_position.x, camera.global_position.z, 0.0)
	if not vc3Place.is_finite():
		vc3Place = camera.global_position
	global_position = Vector3(vc3Place.x, terrain.get_height(vc3Place.x, vc3Place.z), vc3Place.z)
	var vc3Flow: Vector3 = terrain.get_lava_flow(global_position.x, global_position.z)
	_fltHeading = atan2(-vc3Flow.x, -vc3Flow.z)
	_fltSpeed = 18.0
	_fltFall = 0.0
	riding = true
	visible = true
	camera.set_process(false)
	_follow(1.0)


func stop() -> void:
	riding = false
	visible = false
	camera.rotation.z = 0.0
	camera.set_process(true)


func _process(fltDelta: float) -> void:
	if not riding:
		return
	fltDelta = minf(fltDelta, 0.05)
	if not bolByHand:
		steer = float(Input.is_key_pressed(KEY_A)) - float(Input.is_key_pressed(KEY_D))
	var vc3Forward: Vector3 = Vector3(-sin(_fltHeading), 0.0, -cos(_fltHeading))
	var fltTurn: float = steer * 1.15
	if is_zero_approx(steer):
		# Follow the river: steer for a point on it a second or so ahead.
		var vc3Aim: Vector3 = terrain.get_river_point(global_position.x, global_position.z, _fltSpeed * 1.1 + 8.0)
		if vc3Aim.is_finite():
			fltTurn = clampf(wrapf(atan2(global_position.x - vc3Aim.x, global_position.z - vc3Aim.z) - _fltHeading, -PI, PI) * 1.8, -0.9, 0.9)
	_fltHeading += fltTurn * fltDelta
	# Speed: pulled down the slope, held back by drag (less when tucked), and by a hard turn.
	var fltHere: float = terrain.get_height(global_position.x, global_position.z)
	var fltAhead: float = terrain.get_height(global_position.x + vc3Forward.x * 3.0, global_position.z + vc3Forward.z * 3.0)
	var fltDrag: float = 0.05 if Input.is_key_pressed(KEY_W) else 0.075
	if Input.is_key_pressed(KEY_S):
		fltDrag += 0.6
	_fltSpeed += (clampf((fltHere - fltAhead) / 3.0, -0.6, 1.0) * 14.0 - _fltSpeed * fltDrag - absf(fltTurn) * 1.5) * fltDelta
	_fltSpeed = clampf(_fltSpeed, 6.0, 60.0)
	var vc3Next: Vector3 = global_position + vc3Forward * _fltSpeed * fltDelta
	var fltGround: float = terrain.get_height(vc3Next.x, vc3Next.z)
	var bolGrounded: bool = global_position.y <= fltHere + 0.15
	if bolGrounded and Input.is_key_pressed(KEY_SPACE):
		_fltFall = 7.0
	_fltFall -= 14.0 * fltDelta
	vc3Next.y = global_position.y + _fltFall * fltDelta
	if vc3Next.y <= fltGround:
		_fltFall = maxf((fltGround - global_position.y) / fltDelta, -30.0) if bolGrounded else 0.0 # Follow the ground; fly off a drop.
		vc3Next.y = fltGround
	global_position = vc3Next
	_fltLean = lerpf(_fltLean, fltTurn * clampf(_fltSpeed / 30.0, 0.0, 1.0) * 0.65, 1.0 - exp(-fltDelta * 8.0))
	rotation = Vector3(atan2(fltAhead - fltHere, 3.0) if bolGrounded else rotation.x * 0.98, _fltHeading, 0.0)
	_nodBody.rotation.z = _fltLean
	_follow(1.0 - exp(-fltDelta * 6.0))


func _follow(fltShare: float) -> void:
	var vc3Back: Vector3 = Vector3(sin(_fltHeading), 0.0, cos(_fltHeading))
	var vc3Eye: Vector3 = global_position + vc3Back * 7.5 + Vector3.UP * 3.0
	vc3Eye.y = maxf(vc3Eye.y, terrain.get_height(vc3Eye.x, vc3Eye.z) + 1.6)
	camera.global_position = camera.global_position.lerp(vc3Eye, fltShare) if fltShare < 1.0 else vc3Eye
	camera.look_at(global_position + Vector3.UP * 1.0 - vc3Back * 5.0)
