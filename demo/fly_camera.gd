extends Camera3D
## Free-flight camera for the demo. Right mouse button (or Tab) to look, WASD to fly,
## Q/E down/up, Shift to go fast, mouse wheel to change speed.
## F: autopilot down the fall line (follows the downhill direction, keeps a height above the land).
## B: drop a boulder ahead (they slide and roll downhill on the low-friction ground).

@export var speed: float = 120.0
@export var boost: float = 8.0
@export var terrain: DownhillTerrain
@export var min_clearance: float = 3.0
## Autopilot height above the land.
@export var autopilot_height: float = 90.0

var autopilot := false
var boulders_dropped := 0

var _looking := false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_set_looking(event.pressed)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			speed *= 1.25
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			speed /= 1.25
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_TAB:
				_set_looking(not _looking)
			KEY_F:
				autopilot = not autopilot
			KEY_B:
				drop_boulder()
	elif event is InputEventMouseMotion and _looking:
		rotation.y -= event.relative.x * 0.0025
		rotation.x = clampf(rotation.x - event.relative.y * 0.0025, -1.5, 1.5)


func _set_looking(on: bool) -> void:
	_looking = on
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	# The Compatibility renderer has a less precise depth buffer: pull the near plane out
	# and the far plane in, or distant land and water flicker. Forward+ keeps the full range.
	# Anti-aliasing: under Forward+ MSAA stopped the clouds seeing the scene depth in testing,
	# so FXAA is used there; Compatibility has no FXAA but its MSAA works with the clouds.
	if DownhillTerrain.is_compatibility_renderer():
		near = maxf(near, 3.0)
		far = minf(far, 40000.0)
		get_viewport().msaa_3d = Viewport.MSAA_2X
	else:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA


func _process(delta: float) -> void:
	if terrain == null or not terrain.is_ready():
		return
	var rate := speed * (boost if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	if autopilot:
		var down := terrain.get_downhill_direction(global_position.x, global_position.z)
		var ahead := global_position + down * rate * delta
		var ground := _ground(ahead.x, ahead.z)
		# Look-ahead so the camera climbs before rises instead of after.
		var far_ground := _ground(ahead.x + down.x * rate * 2.0, ahead.z + down.z * rate * 2.0)
		var wanted := maxf(ground, far_ground) + autopilot_height
		ahead.y = lerpf(global_position.y, wanted, clampf(delta * 1.5, 0.0, 1.0))
		global_position = ahead
		# Turn smoothly to face down the fall line, looking a little down.
		var yaw := atan2(-down.x, -down.z)
		rotation.y = lerp_angle(rotation.y, yaw, clampf(delta * 1.2, 0.0, 1.0))
		if not _looking:
			rotation.x = lerpf(rotation.x, deg_to_rad(-12.0), clampf(delta, 0.0, 1.0))
	else:
		var move := Vector3.ZERO
		if Input.is_key_pressed(KEY_W): move.z -= 1.0
		if Input.is_key_pressed(KEY_S): move.z += 1.0
		if Input.is_key_pressed(KEY_A): move.x -= 1.0
		if Input.is_key_pressed(KEY_D): move.x += 1.0
		if Input.is_key_pressed(KEY_E): move.y += 1.0
		if Input.is_key_pressed(KEY_Q): move.y -= 1.0
		global_position += global_transform.basis * move.normalized() * rate * delta
	global_position.y = maxf(global_position.y, _ground(global_position.x, global_position.z) + min_clearance)


func _ground(x: float, z: float) -> float:
	return maxf(terrain.get_height(x, z), terrain.get_water_level(x, z))


## Drops a boulder 40 m ahead of the camera. Boulders join the terrain's shift group, so they
## move with the world on a floating-origin shift, and are freed once far behind.
func drop_boulder() -> void:
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD
	var spot := global_position + forward * 40.0
	spot.y = terrain.get_height(spot.x, spot.z) + 4.0
	var body := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	var mesh := MeshInstance3D.new()
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.45, 0.42, 0.4)
	rock.roughness = 0.9
	if boulders_dropped % 2 == 0:
		var sphere := SphereShape3D.new()
		sphere.radius = 2.5
		shape.shape = sphere
		var ball := SphereMesh.new()
		ball.radius = 2.5
		ball.height = 5.0
		ball.radial_segments = 10
		ball.rings = 6
		ball.material = rock
		mesh.mesh = ball
	else: # Boxes slide rather than roll.
		var box := BoxShape3D.new()
		box.size = Vector3(4.0, 2.5, 4.0)
		shape.shape = box
		var block := BoxMesh.new()
		block.size = box.size
		block.material = rock
		mesh.mesh = block
	body.mass = 800.0
	body.add_child(shape)
	body.add_child(mesh)
	body.add_to_group(terrain.shift_group)
	get_parent().add_child(body)
	body.global_position = spot
	boulders_dropped += 1
	_free_when_far(body) # Tidy up: free it once it is far from the camera.


func _free_when_far(body: RigidBody3D) -> void:
	while is_instance_valid(body):
		await get_tree().create_timer(2.0).timeout
		if is_instance_valid(body) and body.global_position.distance_to(global_position) > 3000.0:
			body.queue_free()
