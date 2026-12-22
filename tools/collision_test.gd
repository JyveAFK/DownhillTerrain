extends SceneTree
## Rides down the slope near the ground at 120 m/s for 25 seconds and checks collision follows what is drawn:
##  - no hidden cell is solid where a solid cell is shown (their shapes differ a little, so
##    both together leave invisible bumps);
##  - there is always something solid under the target once the ground there is in.
## Run: godot --headless --path . -s tools/collision_test.gd


func _init() -> void:
	_run()


func _run() -> void:
	var terrain: DownhillTerrain = DownhillTerrain.new()
	terrain.settings = load("res://demo/terrain_settings.tres")
	terrain.trees = false
	var target: Node3D = Node3D.new()
	root.add_child(target)
	terrain.target = target
	root.add_child(terrain)
	while not terrain.is_ready():
		await process_frame
	target.position = Vector3(0.0, terrain.get_height(0.0, 0.0) + 5.0, 0.0)
	await process_frame
	while terrain.is_loading():
		await process_frame
	Engine.max_fps = 60
	var frames: int = 1500
	var doubled: int = 0
	var bare: int = 0
	for f: int in frames:
		target.position += Vector3(1.0, 0.0, -1.7)
		target.position.y = terrain.get_height(target.position.x, target.position.z) + 5.0
		await process_frame
		var shown: Dictionary = {}
		var hidden: Array[Vector3i] = []
		for key: Vector3i in terrain._nodes:
			var cell: MeshInstance3D = terrain._nodes[key]
			for child: Node in cell.get_children():
				if child is StaticBody3D and child.process_mode != Node.PROCESS_MODE_DISABLED:
					if cell.visible:
						shown[key] = true
					else:
						hidden.append(key)
		var overlap: bool = false
		for a: Vector3i in hidden:
			for b: Vector3i in shown:
				overlap = overlap or _inside(a, b) or _inside(b, a)
		doubled += 1 if overlap else 0
		var here: Vector3 = terrain.to_world(target.position)
		var solid: bool = false
		for key: Vector3i in shown.keys() + hidden:
			var size: float = terrain.settings.cell_size / float(1 << key.x)
			solid = solid or (floori(here.x / size) == key.y and floori(here.z / size) == key.z)
		bare += 0 if solid else 1
	print("frames with a hidden cell solid under or over a shown one: %d of %d" % [doubled, frames])
	print("frames with nothing solid under the target: %d of %d" % [bare, frames])
	print("COLLISION TEST %s" % ("PASSED" if doubled == 0 and bare == 0 else "FAILED"))
	quit(0 if doubled == 0 and bare == 0 else 1)


## True when cell a lies inside the bigger cell b.
func _inside(a: Vector3i, b: Vector3i) -> bool:
	var up: int = a.x - b.x
	return up > 0 and (a.y >> up) == b.y and (a.z >> up) == b.z
