class_name DownhillTerrainLavaEffects
extends RefCounted
## Makes the particles the lava rider and lava blobs share: glowing embers that drift and rise, and
## molten droplets that fly and fall. Built in code, so the addon needs no particle scenes.

const strShaders: String = "res://addons/downhill_terrain/shaders/"


## Embers: small lights that rise and wander on the hot air, cooling as they go.
static func make_embers(intCount: int, fltSeconds: float, fltSize: float) -> GPUParticles3D:
	var resProcess: ParticleProcessMaterial = _process(fltSize)
	resProcess.gravity = Vector3(0.0, 1.6, 0.0)
	resProcess.damping_min = 1.0
	resProcess.damping_max = 3.0
	resProcess.turbulence_enabled = true
	resProcess.turbulence_noise_strength = 2.0
	resProcess.turbulence_noise_scale = 4.0
	resProcess.turbulence_influence_min = 0.05
	resProcess.turbulence_influence_max = 0.2
	return _particles(resProcess, intCount, fltSeconds, 3.0, 3.5, 0.0)


## Droplets: molten lava thrown through the air, falling under gravity.
static func make_droplets(intCount: int, fltSeconds: float, fltSize: float) -> GPUParticles3D:
	var resProcess: ParticleProcessMaterial = _process(fltSize)
	resProcess.gravity = Vector3(0.0, -14.0, 0.0)
	return _particles(resProcess, intCount, fltSeconds, 4.0, 2.0, 0.95)


static func _process(fltSize: float) -> ParticleProcessMaterial:
	var resProcess: ParticleProcessMaterial = ParticleProcessMaterial.new()
	resProcess.particle_flag_align_y = true
	resProcess.direction = Vector3.UP
	resProcess.spread = 25.0
	resProcess.scale_min = fltSize * 0.4
	resProcess.scale_max = fltSize
	var resShrink: Curve = Curve.new()
	resShrink.add_point(Vector2(0.0, 1.0))
	resShrink.add_point(Vector2(0.6, 0.8))
	resShrink.add_point(Vector2(1.0, 0.0))
	var resShrinkTexture: CurveTexture = CurveTexture.new()
	resShrinkTexture.curve = resShrink
	resProcess.scale_curve = resShrinkTexture
	var resHeat: Gradient = Gradient.new()
	resHeat.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	resHeat.colors = PackedColorArray([Color(1.0, 0.5, 0.1), Color(1.0, 0.25, 0.025), Color(0.6, 0.07, 0.01), Color(0.2, 0.01, 0.0, 0.0)])
	var resHeatTexture: GradientTexture1D = GradientTexture1D.new()
	resHeatTexture.gradient = resHeat
	resProcess.color_ramp = resHeatTexture
	return resProcess


static func _particles(resProcess: ParticleProcessMaterial, intCount: int, fltSeconds: float, fltStreak: float, fltStrength: float, fltSolid: float) -> GPUParticles3D:
	var resMaterial: ShaderMaterial = ShaderMaterial.new()
	resMaterial.shader = load(strShaders + "lava_spark.gdshader")
	resMaterial.set_shader_parameter("streak", fltStreak)
	resMaterial.set_shader_parameter("strength", fltStrength)
	resMaterial.set_shader_parameter("solid", fltSolid)
	var resQuad: QuadMesh = QuadMesh.new()
	resQuad.material = resMaterial
	var nodParticles: GPUParticles3D = GPUParticles3D.new()
	nodParticles.amount = intCount
	nodParticles.lifetime = fltSeconds
	nodParticles.process_material = resProcess
	nodParticles.draw_pass_1 = resQuad
	nodParticles.local_coords = false
	nodParticles.emitting = false
	nodParticles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nodParticles.visibility_aabb = AABB(Vector3(-60.0, -40.0, -60.0), Vector3(120.0, 80.0, 120.0))
	return nodParticles
