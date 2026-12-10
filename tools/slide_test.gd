extends SceneTree
## Drops boxes and balls on the ground near the start and watches them for 12 seconds of
## physics: how far each moved downhill, and whether any fell through the ground.
## Run: godot --headless --path . -s tools/slide_test.gd [-- --friction=0.05]

func _init() -> void:
	_run()


func _run() -> void:
	var terrain := DownhillTerrain.new()
	terrain.settings = load("res://demo/terrain_settings.tres")
	terrain.trees = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--friction="):
			terrain.ground_friction = float(a.get_slice("=", 1))
	var target := Node3D.new()
	terrain.target = target
	root.add_child(target)
	root.add_child(terrain)
	while not terrain.is_ready():
		await process_frame
	target.position = Vector3(0.0, terrain.get_height(0.0, -300.0) + 30.0, -300.0)
	await process_frame
	while terrain.is_loading():
		await process_frame
	var bodies: Array[RigidBody3D] = []
	var starts: Array[Vector3] = []
	for i in 6:
		var spot := Vector3(-150.0 + float(i) * 60.0, 0.0, -300.0)
		spot.y = terrain.get_height(spot.x, spot.z) + 3.0
		var body := RigidBody3D.new()
		var shape := CollisionShape3D.new()
		if i % 2 == 0:
			var box := BoxShape3D.new()
			box.size = Vector3(4.0, 2.5, 4.0)
			shape.shape = box
		else:
			var ball := SphereShape3D.new()
			ball.radius = 2.5
			shape.shape = ball
		body.add_child(shape)
		body.mass = 800.0
		root.add_child(body)
		body.global_position = spot
		bodies.append(body)
		starts.append(spot)
	var below := 0
	for frame in 12 * 60:
		await physics_frame
		for body in bodies:
			if body.global_position.y < terrain.get_height(body.global_position.x, body.global_position.z) - 1.0:
				below += 1
	print("ground friction %.2f, slope %.1f degrees (tan %.3f)" % [terrain.ground_friction, terrain.settings.tilt_degrees, terrain.settings.get_slope()])
	for i in bodies.size():
		var moved := bodies[i].global_position - starts[i]
		var down := terrain.get_downhill_direction(starts[i].x, starts[i].z)
		var flat := Vector3(moved.x, 0.0, moved.z)
		var along := flat.dot(down)
		print("%s %d: moved %.0f m downhill (%.0f m sideways, %.0f m down) in 12 s" % [
			"box" if i % 2 == 0 else "ball", i, along, (flat - down * along).length(), -moved.y])
	print("body-frames below the ground: %d" % below)
	quit()
