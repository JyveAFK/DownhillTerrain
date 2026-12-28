extends SceneTree
## Checks that the lava rivers the shader draws are the ones the recipe lays out (what lava_amount()
## tells a game): draws them from above and compares every pixel, near the start and very far down,
## with and without wander. Needs a display.
## Run: godot --path . -s tools/lava_match.gd

const intPixels: int = 512
const fltMetres: float = 1600.0


func _init() -> void:
	_run()


func _run() -> void:
	var resShader: Shader = Shader.new()
	resShader.code = "shader_type canvas_item;\n#include \"res://addons/downhill_terrain/shaders/lava_river.gdshaderinc\"\nvoid fragment() { vec2 xz = (UV - 0.5) * %.1f; COLOR = vec4(vec3(river_at(xz).x < 0.0 ? 1.0 : 0.0), 1.0); }\n" % fltMetres
	var nodView: SubViewport = SubViewport.new()
	nodView.size = Vector2i(intPixels, intPixels)
	nodView.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(nodView)
	var nodRect: ColorRect = ColorRect.new()
	nodRect.size = Vector2(intPixels, intPixels)
	var resMaterial: ShaderMaterial = ShaderMaterial.new()
	resMaterial.shader = resShader
	nodRect.material = resMaterial
	nodView.add_child(nodRect)
	for fltWander: float in [0.0, 25.0]:
		var resSettings: DownhillTerrainSettings = DownhillTerrainSettings.new()
		resSettings.lava = true
		resSettings.wander_degrees = fltWander
		resSettings.downhill_heading = fltWander * 2.0
		await resSettings.prepare()
		for vc2Origin: Vector2 in [Vector2.ZERO, Vector2(-5321.0, -40210.0), Vector2(71234.0, -900321.0)]:
			var dicValues: Dictionary = resSettings.river_shader_values(vc2Origin.x, vc2Origin.y)
			for strName: String in dicValues:
				resMaterial.set_shader_parameter(strName, dicValues[strName])
			for intFrame: int in 4:
				await process_frame
			var resImage: Image = nodView.get_texture().get_image()
			var intLava: int = 0
			var intWrong: int = 0
			var fltWorst: float = 0.0
			for intY: int in intPixels:
				for intX: int in intPixels:
					var vc2Place: Vector2 = vc2Origin + (Vector2(intX + 0.5, intY + 0.5) / intPixels - Vector2(0.5, 0.5)) * fltMetres
					var fltEdge: float = resSettings.river_distance(vc2Place.x, vc2Place.y)
					intLava += int(fltEdge < 0.0)
					if (resImage.get_pixel(intX, intY).r > 0.5) != (fltEdge < 0.0):
						intWrong += 1
						fltWorst = maxf(fltWorst, absf(fltEdge))
			print("wander %.0f, origin %s: %d pixels of lava, %d differ, by %.2f m at most" % [fltWander, vc2Origin, intLava, intWrong, fltWorst])
	quit()
