class_name DownhillTerrain
extends Node3D
## Endless height-based terrain that always runs downhill, streamed in cells around a target.
##
## The heights come from DownhillTerrainSettings: a steady slope with ledges, rises, hills and
## pools on it. Hills point straight up and trees stay upright; only the trend is tilted.
##
## The world is a grid of big cells (settings.cell_size). Each cell splits into four smaller
## cells as the target gets close, again and again up to max_lod, so detail arrives where you
## are and far land stays cheap. Every cell uses the same number of triangles whatever its size.
## Cells are built on worker threads and swapped in only when their replacements are ready,
## so there are no holes. Trees are placed per cell: models up close, flat cards further out.

## Sent after a floating-origin shift: everything in the world moved by -offset (the shift
## is vertical as well as sideways, since the ground keeps falling).
signal origin_shifted(offset: Vector3)
## Sent as cells finish building: done and total for the current batch.
signal progress(done: int, total: int)
## Sent as each start-up stage begins (1 to 3 of 3), with a short name for a loading screen:
## preparing the terrain, preparing the trees, then building the world (streaming cells).
## A frame is drawn after each, so a loading screen can show it before the work starts.
signal stage_started(step: int, total: int, title: String)

@export var settings: DownhillTerrainSettings
## The node the terrain follows. Leave empty to follow the current camera.
@export var target: Node3D
## Start building as soon as the node is ready. Turn off when a game keeps the terrain in its
## scene (so it can be set up in the inspector) but fills in the settings and target from code
## first: it then starts when the game calls start().
@export var start_on_ready: bool = true

@export_group("Detail")
## How many big cells are drawn in each direction (view distance = this x cell_size).
@export_range(1, 12) var view_cells: int = 5
## How many times a cell can split. Smallest cell = cell_size / 2^max_lod.
@export_range(0, 7) var max_lod: int = 5
## A cell splits when the target is nearer than this many cell widths. Higher = more detail further out.
@export_range(0.8, 4.0) var lod_distance: float = 1.7
## Only cells within this many metres of the target are split into finer ones; beyond it
## they stay as they are, coarse (0 = no limit). For a quick, close view, such as a title
## screen in haze: far fewer cells to build. Change it at run time with set_view_radius().
@export var view_radius: float = 0.0
## Squares along one side of every cell.
@export_range(8, 128) var cell_resolution: int = 48

@export_group("Platform")
## FULL = everything exactly as set on this node. LIGHT = the lighter values below.
## AUTO = FULL everywhere except web builds, which get LIGHT. Forward+ on desktop is never reduced.
@export var profile: Profile = Profile.AUTO
## LIGHT profile: upper limits applied to view_cells, cell_resolution and tree_grid.
@export_range(1, 12) var light_view_cells: int = 3
@export_range(8, 128) var light_cell_resolution: int = 32
@export_range(4, 64) var light_tree_grid: int = 14
## Build cells on worker threads. Switched off by itself where threads are not available
## (web exports without thread support); cells are then built on the main thread within the budget below.
@export var use_threads: bool = true
## Milliseconds per frame spent adding finished cells to the scene (at least one goes in, however
## long it takes) and, without threads, the same again building them. Lower = smoother, slower to fill in.
@export_range(1.0, 30.0) var main_thread_budget_ms: float = 5.0

@export_group("Streaming")
## The frame rate to protect while cells build. When frames come late, fewer cells are built at
## once and finished ones are added less often; it speeds up again when there is room. The big
## cells always come first, so only detail arrives later. OFF = always build at full speed.
## This does not cap the frame rate: for a steady 30, also set Engine.max_fps to 30.
@export_enum("Off:0", "30 fps:30", "60 fps:60") var target_fps: int = 60
## Most cells built at the same time. 0 = pick from the processor count.
@export var max_jobs: int = 0
## Most finished cells added to the scene per frame (fewer once main_thread_budget_ms is spent).
@export_range(1, 32) var cells_per_frame: int = 6
## Print a progress line for every streaming batch, not only the big ones.
@export var log_all_batches: bool = false
## A cell merges back into its bigger parent only once you are this many times further than
## the distance it split at, so hovering near the boundary does not flicker. 1 = no margin.
@export_range(1.0, 2.0) var merge_margin: float = 1.15
## Cells you move away from are kept, hidden, instead of being thrown away, so coming back
## shows them at once with no rebuild. A cell is only dropped once you are this many times
## further than where it stops being shown (its parent's merge distance), so it scales with
## cell size. 1 = drop as soon as it stops being shown.
@export_range(1.0, 10.0) var keep_distance_factor: float = 3.0
## Upper limit on the kept (hidden) cells, in megabytes of mesh and tree data (an estimate).
## Past it, the furthest kept cells are dropped first.
@export var cache_memory_mb: float = 100.0
## Re-centre the world when the target is this far from the origin sideways, or half this
## far up or down (0 = never).
@export var shift_distance: float = 8192.0
## Move the target back with the world when the origin shifts.
@export var move_target_on_shift: bool = true
## Node3D nodes in this group are moved back with the world when the origin shifts (boulders,
## props, anything placed in the world that is not a child of the terrain).
@export var shift_group: StringName = &"downhill_shift"
## Build cells in front of the camera first. Once the big safety-net cells are done, a cell
## straight ahead counts as this many times closer than it is, one beside the view as its
## true distance, and one behind as view_priority times further. 1 = distance only.
@export_range(1.0, 8.0) var view_priority: float = 3.0
## Re-order the waiting cells when the camera turns this many degrees, even standing still.
@export_range(5.0, 90.0) var view_resort_degrees: float = 15.0
## Stand-in cells for a first build. A big cell only switches over to its smaller cells
## once every one of them is ready (so there are never gaps), and on a first build (start-up,
## or a big cell you have not been near) that means waiting for the whole big cell. So it
## first builds a middle-sized stand-in this many levels above the finest cells (a few of
## them, quickly), after the big cells; the ground under and ahead of you then sharpens
## stand-in by stand-in, nearest first, and works outwards. 0 = no stand-ins.
@export_range(0, 4) var stand_in_levels: int = 1

@export_group("Pools")
## Draw the water in pools (the hollows are cut into the ground either way).
@export var pool_water: bool = true
## Cells this size or smaller draw their pools' water (bigger cells are too coarse to show them).
@export var pool_cell_size: float = 512.0

@export_group("Collision")
## Give the ground collision. Things placed on it slide downhill unless their own friction holds them.
@export var collision: bool = true
## Cells this size or smaller get collision (the ground near the target).
@export var collision_cell_size: float = 256.0
## Friction of the ground. Low = things slide down the slope. Godot Physics uses the lower
## of the two bodies' frictions, so this sets the grip for everything on the ground.
@export_range(0.0, 1.0) var ground_friction: float = 0.05
@export_range(0.0, 1.0) var ground_bounce: float = 0.0
@export_flags_3d_physics var collision_layer: int = 1

@export_group("Trees")
@export var trees: bool = true
@export var tree_height: float = 16.0
## Tree positions tried along one side of every cell (so trees thin out with distance).
@export_range(4, 64) var tree_grid: int = 32
## Cells this size or smaller get trees.
@export var tree_max_cell_size: float = 1024.0
## Cells this size or smaller get tree models; larger ones get flat cards.
@export var tree_model_cell_size: float = 256.0
## Which built-in tree to use when tree_mesh is empty (the same trees as NoisyTerrain's). On a
## snowy mountain each gets snow on its upward faces (the conifer has its own snow-laden model).
@export var tree_preset: TreePreset = TreePreset.CONIFER
## How trees are drawn. MODELS_THEN_CARDS: models up close, dissolving into cards (impostors, see
## the Tree impostors group) further out. MODELS_ONLY: models at every distance (costly far out).
## CARDS_ONLY: cards everywhere, even up close.
@export var tree_draw: TreeDraw = TreeDraw.MODELS_THEN_CARDS
## Optional replacement for the built-in tree model: about 1 unit tall, base at the origin.
## Its materials are used (StandardMaterial3D colour, texture, vertex colours, roughness,
## UV scale, alpha scissor), and distant cards are baked from it at start-up.
@export var tree_mesh: Mesh
## Bake the distant tree cards from the tree model (needs a display). Off = drawn conifer shape.
@export var bake_tree_cards: bool = true
## Pushes the tree thinning further out: mid-distance cells hold the trees of cells this
## many levels finer. 1 = twice as far before trees thin (about 4x the trees in mid-range
## cells, more building work); 0 = thin as soon as the cells allow. The LIGHT profile uses 0.
@export_range(0, 2) var tree_detail_boost: int = 1
## Ground colour under trees, also the colour trees start from as they fade in. Left fully
## transparent (the default) it is read from the tree in use: darker green under green trees,
## brown under bare ones. Set a solid colour to choose your own.
@export var forest_floor_color: Color = Color(0.0, 0.0, 0.0, 0.0)
## The same on a snowy mountain (DownhillTerrainSettings.snowy): shaded snow under the trees.
@export var snow_forest_floor_color: Color = Color(0.66, 0.72, 0.8)
## How much distant trees grow to make up for being fewer (0 = all the same size).
@export_range(0.0, 1.0) var tree_grow_rate: float = 0.25

@export_group("Tree impostors")
## Distant trees as octahedral impostors baked from the tree model at start-up (from
## NoisyTerrain): views x views views over the upper hemisphere, each drawn on a card cut to
## that view's silhouette. They turn with each tree and show it from above. OFF = the single
## side-view card. Needs a display; headless runs use the card.
@export var impostor_layout: ImpostorLayout = ImpostorLayout.BANDS
## Views along each side of the impostor atlas. 8 = 64 views about 18 degrees apart.
@export_range(4, 16) var impostor_views: int = 8
## Pixels per view (the atlas is impostor_views x this, square).
@export_range(32, 512) var impostor_tile_size: int = 128
## Bands for the BANDS layout.
@export_range(1, 16) var impostor_slices: int = 8
## Triangles for the TRIANGLES layout (1 suits cone-shaped trees).
@export_range(1, 6) var impostor_triangles: int = 4
## Bands with nothing in them in a view take no space (zero-area triangles, never drawn).
@export var impostor_collapse_empty: bool = true
## Blend the three nearest views (smooth turning; 3 texture reads). Off = nearest view only.
@export var impostor_blend: bool = true
## Bake a normal map with the impostor so distant trees are lit leaf by leaf, like the models,
## instead of as one flat card. Doubles the atlas memory and adds three texture reads.
@export var impostor_normal_map: bool = true

@export_group("Rocks")
## Rocks are drawn in cells up to this size (metres); bigger, further cells leave them out.
## Where they go is set in the settings (Rocks group).
@export var rock_cell_size: float = 256.0
## Your own rock mesh (about 1 unit across, its middle at the origin). Empty = a lumpy
## built-in one.
@export var rock_mesh: Mesh

@export_group("Materials")
@export var terrain_material: ShaderMaterial
@export var rock_material: Material
@export var water_material: ShaderMaterial

enum Profile { AUTO, FULL, LIGHT }
enum ImpostorLayout { OFF, FULL_QUAD, TIGHT_QUAD, BANDS, TRIANGLES }
enum TreePreset { CONIFER, PALM, BROADLEAF, TALL_PINE }
enum TreeDraw { MODELS_THEN_CARDS, MODELS_ONLY, CARDS_ONLY }

const _MAX_EDGE_DROP := 4 # Edges are stitched to neighbours up to this many levels coarser.
const _SHADERS := "res://addons/downhill_terrain/shaders/"

var _nodes := {} # Vector3i(lod, x, z) -> MeshInstance3D, built and in the scene
var _desired := {} # Vector3i -> distance, the cells we want on screen
var _base := {} # Every big cell in range. These are always built and kept as a safety net.
var _stand_ins := {} # Vector3i -> distance: middle-sized cells covering a first build (stand_in_levels).
var _stand_in_roots := {} # The big cells those are in.
var _active := {} # Big cells currently shown as a stand-in because finer cells are late.
var _cache := {} # Vector3i -> MeshInstance3D: built cells no longer wanted, kept hidden for reuse.
var _cache_bytes := 0
var _was_split := {} # Cells split on the last selection (for the merge margin).
var _build_count := 0
var _select_at := Vector3.ZERO # World x, z and altitude term of the last selection.
var _queue: Array[Vector3i] = []
var _view_at: Array = [Vector3.ZERO, Vector3.ZERO] # Camera position and direction at the last sort.
var _running := {} # Cells handed to the builders and not collected yet.
var _handoff: Array[Vector3i] = [] # The ones no builder has picked up yet, most urgent first (_mutex).
var _tasks: Array[int] = [] # WorkerThreadPool ids of the builders at work.
var _builders := 0 # Builders at work and how many may be: the extra ones stop after their cell (_mutex).
var _builders_allowed := 1
var _pacer := DownhillTerrainPacer.new()
var _frame_at := 0 # When the last frame started, in microseconds.
var _was_building := false
var _outline_built := false # Every big cell of the first build is in: pacing starts.
var _display_fps := 0.0
var _round_wait := 0 # Frames until finished cells are added again.
var _results: Array = []
var _mutex := Mutex.new()
var _mesh_mutex := Mutex.new() # See _new_mesh().
var _indices := PackedInt32Array()
var _origin_x := 0.0
var _origin_y := 0.0
var _origin_z := 0.0
var _last_select := Vector3(INF, INF, INF)
var _started := false
var _starting := false
var _batch_total := 0
var _batch_done := 0
var _batch_start := 0
var _batch_logged := -1
var _tree_model: Mesh
var _tree_card: Mesh
var _tree_stride := 16 # Floats per tree in the tree buffer: transform, then custom data.
var _tree_ground := {} # Ground colours read from the tree (ImpostorTestTrees.ground_colours()).
var _tree_card_material: ShaderMaterial
var _tree_impostor: TreeImpostor
var _tree_materials: Array[ShaderMaterial] = [] # Card and every model surface: all get the fade values.
var _physics_material: PhysicsMaterial
var _rock_model: Mesh
var _tree_top_lod := 0 # The coarsest cell level that gets trees.
var _tree_top_level := 0 # The tree level those cells hold (_tree_top_lod + boost).
var _tree_fade := {} # Distances shared with the tree shaders; see _setup_tree_fades().
var _lod_altitude := 0.0
var _clock := 0.0 # Seconds, shared with the tree shaders for fade-ins.
var _closing := false
## The start-up stage under way (1 to 3, as in stage_started; 0 before it starts) and its
## name, for a loading screen that connects after it was sent.
var start_stage := 0
var start_stage_title := ""


func _ready() -> void:
	if start_on_ready:
		start()


## Prepares the settings, materials and trees, then starts streaming cells. Called by _ready
## unless start_on_ready is off; call it once yourself then (await it if you need it done).
func start() -> void:
	if _starting:
		return
	_starting = true
	if settings == null:
		settings = DownhillTerrainSettings.new()
	var light := profile == Profile.LIGHT or (profile == Profile.AUTO and OS.has_feature("web"))
	if light:
		view_cells = mini(view_cells, light_view_cells)
		cell_resolution = mini(cell_resolution, light_cell_resolution)
		tree_grid = mini(tree_grid, light_tree_grid)
		tree_detail_boost = 0
	if use_threads and (OS.has_feature("nothreads") or (OS.has_feature("web") and not OS.has_feature("threads"))):
		use_threads = false
	if is_compatibility_renderer():
		# Godot 4.8's Compatibility renderer leaves stray data in the instance colours of a MultiMesh
		# that has custom data but no colours, and multiplies vertex colours by it (rainbow trees).
		# So each tree gets a white colour there, between its transform and custom data.
		_tree_stride = 20
	print("[DownhillTerrain] renderer: %s, profile: %s, cell building: %s" % [
		"Compatibility" if is_compatibility_renderer() else "Forward+ / Mobile",
		"light" if light else "full",
		"worker threads" if use_threads else "main thread, %.0f ms per frame" % main_thread_budget_ms])
	print("[DownhillTerrain] stage 1/3: preparing noise, curves and override cells")
	await _begin_stage(1, "Preparing the terrain")
	await settings.prepare()
	print("[DownhillTerrain] stage 2/3: materials and tree meshes")
	await _begin_stage(2, "Preparing the trees")
	_make_materials()
	_indices = _make_indices(cell_resolution)
	var source := tree_mesh if tree_mesh != null else ImpostorTestTrees.preset(int(tree_preset), settings.is_snowy(), settings.lava)
	_tree_model = _prepare_tree_model(source)
	_tree_ground = ImpostorTestTrees.ground_colours(source)
	_tree_card = _make_tree_card()
	await _bake_tree_card(source)
	await _bake_tree_impostor(source)
	_setup_tree_fades()
	if settings.rocks:
		_rock_model = rock_mesh if rock_mesh != null else _make_rock_mesh()
		if rock_material == null:
			var rm := ShaderMaterial.new()
			rm.shader = load(_SHADERS + "rock.gdshader")
			rm.set_shader_parameter("snow_cover", 0.75 if settings.is_snowy() else 0.0)
			if settings.lava: # Black basalt.
				rm.set_shader_parameter("rock_color", Color(0.2, 0.185, 0.18))
				rm.set_shader_parameter("rock_dark_color", Color(0.055, 0.05, 0.05))
			rock_material = rm
	_physics_material = PhysicsMaterial.new()
	_physics_material.friction = ground_friction
	_physics_material.bounce = ground_bounce
	print("[DownhillTerrain] stage 3/3: streaming cells (smallest cell %.0f m, view %.1f km, slope %.1f degrees%s)" % [
		settings.cell_size / float(1 << max_lod), view_cells * settings.cell_size / 1000.0, settings.tilt_degrees,
		", wander %.0f degrees" % settings.wander_degrees if settings.wander_degrees > 0.0 else ""])
	await _begin_stage(3, "Building the world")
	_started = true


## Tells a loading screen which stage is next, then waits a frame so it is drawn before the
## (blocking) work of that stage starts.
func _begin_stage(step: int, title: String) -> void:
	start_stage = step
	start_stage_title = title
	stage_started.emit(step, 3, title)
	if is_inside_tree():
		# Two, so a whole frame (with its drawing) comes between, wherever this started.
		await get_tree().process_frame
		await get_tree().process_frame


func _exit_tree() -> void:
	_closing = true
	_queue.clear()
	_mutex.lock()
	_handoff.clear()
	_mutex.unlock()
	for task in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()
	_running.clear()


# ---------------------------------------------------------------- public helpers

## True when the game is running on the Compatibility (OpenGL / WebGL) renderer.
static func is_compatibility_renderer() -> bool:
	if RenderingServer.has_method("get_current_rendering_method"):
		return RenderingServer.call("get_current_rendering_method") == "gl_compatibility"
	return str(ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method")) == "gl_compatibility"


## Ground height at a scene position (the position your nodes use), in scene coordinates.
func get_height(scene_x: float, scene_z: float) -> float:
	return settings.height(scene_x + _origin_x, scene_z + _origin_z) - _origin_y


## Trees standing within `radius` of a scene position (for bumping into them): an Array of
## Vector3(scene x, scene z, tree height in metres). The same trees the cells draw close up.
## Safe to call from the main thread once is_ready().
func get_trees_near(scene_x: float, scene_z: float, radius: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if not trees or not _started:
		return out
	var s := settings
	var fine_size := s.cell_size / float(1 << max_lod) / float(tree_grid)
	var wx0 := scene_x + _origin_x
	var wz0 := scene_z + _origin_z
	for fz in range(floori((wz0 - radius) / fine_size), floori((wz0 + radius) / fine_size) + 1):
		for fx in range(floori((wx0 - radius) / fine_size), floori((wx0 + radius) / fine_size) + 1):
			var t := _tree_at(s, fx, fz, fine_size)
			if t == Vector3.ZERO:
				continue
			var dx := t.x - wx0
			var dz := t.y - wz0
			if dx * dx + dz * dz <= radius * radius:
				out.append(Vector3(t.x - _origin_x, t.y - _origin_z, t.z))
	return out


## The tree in one square of the finest tree grid, as Vector3(world x, world z, height), or
## Vector3.ZERO for none. Mirrors the placement in _build (finest level), so it agrees with
## the trees drawn close up.
func _tree_at(s: DownhillTerrainSettings, fx: int, fz: int, fine_size: float) -> Vector3:
	var wet := forest_threshold(s)
	var wx := (float(fx) + _hash(fx, fz, 11)) * fine_size
	var wz := (float(fz) + _hash(fx, fz, 12)) * fine_size
	var moist := s.moisture(wx, wz)
	var band := s.course_forest(wx, wz) if s.course else 0.0
	if moist <= wet and band <= 0.0:
		return Vector3.ZERO
	var ht := s.height(wx, wz)
	var slope_x := s.height(wx + 15.0, wz) - ht
	var slope_z := s.height(wx, wz + 15.0) - ht
	var cover := ground_cover(s, moist, s.rock_patch(wx, wz), 15.0 / sqrt(slope_x * slope_x + slope_z * slope_z + 225.0)).x
	cover = maxf(cover, band)
	if cover <= 0.02 or _hash(fx, fz, 13) > pow(cover, 0.6):
		return Vector3.ZERO
	if ht < s.water_level(wx, wz) + 0.5:
		return Vector3.ZERO
	if s.keep_clear(wx, wz):
		return Vector3.ZERO
	return Vector3(wx, wz, tree_height * (0.7 + 0.6 * _hash(fx, fz, 15)))


## Rocks within `radius` of a scene position (for bumping into them): an Array of
## Vector4(scene x, scene z, size, height). Size is about half the rock's width; it stands
## about 0.6 of its height out of the snow. The same rocks the cells draw.
func get_rocks_near(scene_x: float, scene_z: float, radius: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	if not _started:
		return out
	for r in settings.rocks_near(scene_x + _origin_x, scene_z + _origin_z, radius):
		out.append(Vector4(r.x - _origin_x, r.y - _origin_z, r.z, r.w))
	return out


## 0 to 1: how much a scene position is on a snow ramp (1 = on its face).
func get_ramp(scene_x: float, scene_z: float) -> float:
	return settings.features(scene_x + _origin_x, scene_z + _origin_z).y


## 0 to 1: how much a scene position is over a crevice (1 = over the slot).
func get_crevice(scene_x: float, scene_z: float) -> float:
	return settings.crevice_amount(scene_x + _origin_x, scene_z + _origin_z)


## How much of the ground at a scene position is ice, 0 to 1 (frozen pools on a snowy
## mountain; always 0 otherwise).
func get_ice(scene_x: float, scene_z: float) -> float:
	return settings.ice_amount(scene_x + _origin_x, scene_z + _origin_z)


## 0 to 1: how much of the ground at a scene position is molten lava to ride on (rivers and pools).
func get_lava(scene_x: float, scene_z: float) -> float:
	return settings.lava_amount(scene_x + _origin_x, scene_z + _origin_z)


## 0 to 1: how hot the ground is: 1 on lava or over a crevice, fading out away from a river.
func get_lava_heat(scene_x: float, scene_z: float) -> float:
	return settings.lava_heat(scene_x + _origin_x, scene_z + _origin_z)


## How dark it is (0 day, 1 night) for the lava's glow, and how many times brighter it is at night.
## DownhillTerrainAtmosphere calls it each frame; it only does anything when the light has changed.
func set_lava_night(night: float, brighter := 1.5) -> void:
	var boost := lerpf(1.0, brighter, clampf(night, 0.0, 1.0))
	if terrain_material != null and absf(boost - _lava_boost) > 0.002:
		_lava_boost = boost
		terrain_material.set_shader_parameter("night_boost", boost)


## Which way the nearest lava river flows: a horizontal unit vector (downhill where there is none).
func get_lava_flow(scene_x: float, scene_z: float) -> Vector3:
	var d := settings.lava_flow(scene_x + _origin_x, scene_z + _origin_z)
	return Vector3(d.x, 0.0, d.y)


## A point on the lava in the middle of the nearest river, `ahead` metres further down the slope
## (negative = uphill), in scene coordinates; Vector3.INF where there is no river nearby. Something
## to steer for, or to throw blobs from. `second` picks the river's other channel.
func get_river_point(scene_x: float, scene_z: float, ahead: float, second := false) -> Vector3:
	var p := settings.river_point(scene_x + _origin_x, scene_z + _origin_z, ahead, second)
	if not p.is_finite():
		return Vector3.INF
	return Vector3(p.x - _origin_x, settings.height(p.x, p.y) - _origin_y, p.y - _origin_z)


## The pool water surface over a scene position, in scene coordinates (-INF = no pool there).
func get_water_level(scene_x: float, scene_z: float) -> float:
	return settings.water_level(scene_x + _origin_x, scene_z + _origin_z) - _origin_y


## The smooth downhill trend under a scene position, in scene coordinates (no ledges or hills).
func get_trend(scene_x: float, scene_z: float) -> float:
	return settings.trend(scene_x + _origin_x, scene_z + _origin_z) - _origin_y


## Which way is downhill at a scene position: a horizontal unit vector.
func get_downhill_direction(scene_x: float, scene_z: float) -> Vector3:
	var d := settings.downhill_direction(scene_x + _origin_x, scene_z + _origin_z)
	return Vector3(d.x, 0.0, d.y)


## Scene position -> true world position (differs after floating-origin shifts).
func to_world(scene_position: Vector3) -> Vector3:
	return scene_position + get_origin()


## World position -> scene position.
func to_scene(world_position: Vector3) -> Vector3:
	return world_position - get_origin()


## The floating-origin offset: scene position + this = world position.
func get_origin() -> Vector3:
	return Vector3(_origin_x, _origin_y, _origin_z)


## Change how many of the biggest cells are drawn round the target (view_cells) while
## running: the cells are picked again at once. Small for a quick start, then widen it.
func set_view_cells(count: int) -> void:
	view_cells = maxi(count, 1)
	_last_select = Vector3(INF, INF, INF)


## Changes view_radius while running (0 = no limit); the cells are picked again at once.
func set_view_radius(radius: float) -> void:
	view_radius = maxf(radius, 0.0)
	_last_select = Vector3(INF, INF, INF)


## True once set-up is done: heights, the slope and the origin can be queried.
func is_ready() -> bool:
	return _started


## True while cells are still being built.
func is_loading() -> bool:
	return _last_select.x == INF or not _queue.is_empty() or not _running.is_empty()


## Seconds on the tree fade clock (see tree_fresh in tree_fade.gdshaderinc).
func get_tree_clock() -> float:
	return _clock


## The altitude term the cell picker and the tree fades use (height above ground x 0.6).
func get_lod_altitude() -> float:
	return _lod_altitude


## How visible a tree is, as Vector2(model, card), each 0 to 1. Mirrors tree_fade.gdshaderinc
## (without the screen-space dissolve). metric = distance from the detail centre, including
## the altitude term; rank = the tree's rank (INSTANCE_CUSTOM.x).
func tree_weights(metric: float, rank: float) -> Vector2:
	var keep := 1.0
	var u := log(maxf(metric, 1.0) / _tree_fade.density) / log(2.0)
	if u > 0.0:
		var k := floorf(u)
		keep = pow(2.0, -2.0 * (k + smoothstep(0.35, 1.0, u - k)))
	var r := 0.25 + (rank - 0.25) * 0.1 if rank > 0.25 else rank # As tree_thin() in the shader.
	var thin := (1.0 - smoothstep(maxf(r, 0.25), 1.0, r / keep)) * (1.0 - smoothstep(_tree_fade.far_start, _tree_fade.far_end, metric))
	var share := 1.0 - smoothstep(_tree_fade.model_start, _tree_fade.model_end, metric)
	return Vector2(thin * share, thin * (1.0 - share))


func get_cell_count() -> int:
	return _nodes.size()


## Built cells kept hidden for reuse.
func get_cached_count() -> int:
	return _cache.size()


## Estimated memory of the kept cells, in megabytes.
func get_cache_mb() -> float:
	return float(_cache_bytes) / 1048576.0


## How many cells have been built since start-up (reused cells do not count).
func get_build_count() -> int:
	return _build_count


func get_pending_count() -> int:
	return _queue.size() + _running.size()


## True once there are no holes anywhere in view (every big cell is built), the cells within
## radius metres of the target are on screen at full detail, and so are the cells within
## ahead_radius metres in front of the camera. Good for hiding the world behind a loading
## screen until it looks right, without waiting for every far cell or the ones behind you.
func is_ready_around(radius: float, ahead_radius := 0.0) -> bool:
	if _last_select.x == INF:
		return false
	for key in _base:
		if not _nodes.has(key):
			return false
	if ahead_radius > 0.0:
		_view_at = _view()
	for key in _desired:
		# Built is not enough: a big cell keeps covering its smaller cells until all of them
		# are ready, so wait until these are actually on screen.
		if _nodes.has(key) and _nodes[key].visible:
			continue
		var d: float = _desired[key]
		if d < radius or (d < ahead_radius and _view_factor(key) < 1.0):
			return false
	return true


## How many cells may be built at the same time right now (see target_fps), and at most.
func get_builder_count() -> int:
	return _pacer.builders(get_max_builders())


func get_max_builders() -> int:
	if not use_threads:
		return 1
	return max_jobs if max_jobs > 0 else clampi(OS.get_processor_count() - 2, 1, 6)


## Frames that came late for target_fps while cells were building, since start-up.
func get_late_frame_count() -> int:
	return _pacer.late_frames


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if not _started:
		return
	_clock += delta
	_pace()
	var follow := target if target != null else get_viewport().get_camera_3d()
	if follow == null:
		return
	var p := follow.global_position
	if shift_distance > 0.0 and (Vector2(p.x, p.z).length() > shift_distance or absf(p.y) > shift_distance * 0.5):
		_shift_origin(follow)
		p = follow.global_position
	_lod_altitude = maxf(p.y - get_height(p.x, p.z), 0.0) * 0.6
	for m in _fade_materials():
		m.set_shader_parameter("lod_center", p)
		m.set_shader_parameter("lod_altitude", _lod_altitude)
		m.set_shader_parameter("tree_clock", _clock)
	var smallest := settings.cell_size / float(1 << max_lod)
	if p.distance_to(_last_select) > smallest * 0.35:
		_last_select = p
		# Add finished cells first: _select() then works out what to show once for both.
		_collect(false)
		_select(p.x + _origin_x, p.y + _origin_y, p.z + _origin_z)
		_start_jobs()
	else:
		if _queue.size() > 1 and _view_turned():
			_sort_queue()
		_start_jobs()
		_collect(true)


## Measures the last frame and sets how hard to work in this one (see DownhillTerrainPacer).
func _pace() -> void:
	# The real clock: delta is smoothed by Godot, which hides late frames.
	var now := Time.get_ticks_usec()
	var frame_ms := float(now - _frame_at) / 1000.0
	var first := _frame_at == 0
	_frame_at = now
	_pacer.target_fps = target_fps
	if first or Engine.get_process_frames() % 120 == 0:
		_display_fps = _find_display_fps()
	# The first big cells go at full speed: there is nothing to look at until they are in.
	if not _outline_built:
		_outline_built = not _base.is_empty() and _nodes.has_all(_base.keys())
	elif not first:
		_pacer.update(frame_ms, _was_building, _display_fps)
	_was_building = is_loading()


## The most frames per second the frame cap and the screen allow (0 = no limit).
func _find_display_fps() -> float:
	var most := float(Engine.max_fps)
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		var screen := DisplayServer.screen_get_refresh_rate()
		if screen > 0.0:
			most = minf(most, screen) if most > 0.0 else screen
	return most


func _shift_origin(follow: Node3D) -> void:
	# Whole cells sideways (so shader texture patterns line up across the shift), and up or
	# down to bring the target back near zero height.
	var s := settings.cell_size
	var p := follow.global_position
	var offset := Vector3(snappedf(p.x, s), snappedf(p.y, 256.0), snappedf(p.z, s))
	if offset == Vector3.ZERO:
		return
	_origin_x += offset.x
	_origin_y += offset.y
	_origin_z += offset.z
	for key in _nodes:
		_nodes[key].position -= offset
	for key in _cache:
		_cache[key].position -= offset
	if move_target_on_shift:
		follow.global_position -= offset
	var moved := 0
	if shift_group != &"":
		for node in get_tree().get_nodes_in_group(shift_group):
			if node is Node3D and node != follow and not is_ancestor_of(node):
				(node as Node3D).global_position -= offset
				moved += 1
	_last_select -= offset
	_push_origin()
	print("[DownhillTerrain] floating origin moved to (%.0f, %.0f, %.0f); %d grouped nodes moved" % [_origin_x, _origin_y, _origin_z, moved])
	origin_shifted.emit(offset)


var _lava_boost := 1.0


func _push_origin() -> void:
	if settings.lava and terrain_material != null:
		var values := settings.river_shader_values(_origin_x, _origin_z)
		for value_name: String in values:
			terrain_material.set_shader_parameter(value_name, values[value_name])
	if water_material != null:
		water_material.set_shader_parameter("origin_wrap", Vector2(fposmod(_origin_x, 1024.0), fposmod(_origin_z, 1024.0)))


# ---------------------------------------------------------------- choosing cells

func _select(wx: float, wy: float, wz: float) -> void:
	var s := settings.cell_size
	var altitude := maxf(wy - settings.height(wx, wz), 0.0) * 0.6
	_desired.clear()
	_base.clear()
	var cx := floori(wx / s)
	var cz := floori(wz / s)
	var reach := (float(view_cells) + 0.5) * (float(view_cells) + 0.5)
	var split_now := {}
	for dz in range(-view_cells, view_cells + 1):
		for dx in range(-view_cells, view_cells + 1):
			if float(dx * dx + dz * dz) <= reach:
				_base[Vector3i(0, cx + dx, cz + dz)] = true
				_visit(0, cx + dx, cz + dz, wx, wz, altitude, split_now)
	_was_split = split_now
	_select_at = Vector3(wx, wz, altitude)
	_pick_stand_ins(wx, wz, altitude)
	_reuse_cached()
	_queue.clear()
	for key in _desired:
		if not _nodes.has(key) and not _running.has(key):
			_queue.append(key)
	for key in _stand_ins:
		if not _nodes.has(key) and not _running.has(key):
			_queue.append(key)
	for key in _base:
		if not _desired.has(key) and not _nodes.has(key) and not _running.has(key):
			_queue.append(key)
	_sort_queue()
	var waiting := _queue.size() + _running.size()
	if waiting > 0:
		if _batch_done >= _batch_total:
			_batch_done = 0
			_batch_start = Time.get_ticks_msec()
			_batch_logged = -1
		_batch_total = _batch_done + waiting
	_resolve()
	_trim_cache(wx, wz, altitude)


## Stand-ins for finer cells still to come in big cells being built for the first time (no
## smaller cell of theirs on hand to stand in instead): their ancestor at the stand-in level.
func _pick_stand_ins(wx: float, wz: float, altitude: float) -> void:
	var old: Dictionary = _stand_ins
	_stand_ins = {}
	_stand_in_roots = {}
	var level: int = _stand_in_level()
	if level <= 0:
		return
	var worked: Dictionary = {} # Big cells that already have smaller cells (other than stand-ins) built.
	for key: Vector3i in _nodes:
		if key.x > 0 and not old.has(key):
			worked[_root_of(key)] = true
	for key: Vector3i in _desired:
		if key.x <= level or _nodes.has(key):
			continue
		var k: Vector3i = key
		while k.x > level:
			k = _parent(k)
		# Keep the stand-ins already chosen while their cells are still coming; add new ones
		# only in big cells being built for the first time.
		if not _stand_ins.has(k) and (old.has(k) or not worked.has(_root_of(key))):
			_stand_ins[k] = _cell_distance(k, wx, wz, altitude)
			_stand_in_roots[_root_of(k)] = true


func _visit(lod: int, x: int, z: int, wx: float, wz: float, altitude: float, split_now: Dictionary) -> void:
	var size := settings.cell_size / float(1 << lod)
	var key := Vector3i(lod, x, z)
	var distance := _cell_distance(key, wx, wz, altitude)
	# Split at the usual distance; once split, merge back only a little further out. (Only the
	# merge moves: a coarse cell is never shown closer than size x lod_distance, which the tree
	# fades rely on.)
	var limit := size * lod_distance * (merge_margin if _was_split.has(key) else 1.0)
	if lod < max_lod and distance < limit and (view_radius <= 0.0 or distance < view_radius):
		split_now[key] = true
		for j in 2:
			for i in 2:
				_visit(lod + 1, x * 2 + i, z * 2 + j, wx, wz, altitude, split_now)
	else:
		_desired[key] = distance


func _cell_distance(key: Vector3i, wx: float, wz: float, altitude: float) -> float:
	var size := settings.cell_size / float(1 << key.x)
	var dx := wx - clampf(wx, float(key.y) * size, float(key.y + 1) * size)
	var dz := wz - clampf(wz, float(key.z) * size, float(key.z + 1) * size)
	return sqrt(dx * dx + dz * dz + altitude * altitude)


# ---------------------------------------------------------------- the cell cache

## Brings kept cells that are wanted again back into play (still hidden: _resolve shows them
## when it is their turn). Their trees fade in as for a newly built cell.
func _reuse_cached() -> void:
	if _cache.is_empty():
		return
	for wanted in [_desired, _base, _stand_ins]:
		for key in wanted:
			if _nodes.has(key) or not _cache.has(key):
				continue
			var cell: MeshInstance3D = _cache[key]
			_cache.erase(key)
			_cache_bytes -= int(cell.get_meta("bytes", 0))
			if cell.get_meta("has_trees", false):
				cell.set_meta("fresh_rank", _fresh_rank(key))
			_nodes[key] = cell # (_resolve() switches its collision back on.)


## Hides a cell that is no longer wanted, switches off its collision and keeps it for reuse.
func _retire(key: Vector3i) -> void:
	var cell: MeshInstance3D = _nodes[key]
	_nodes.erase(key)
	_active.erase(key)
	cell.visible = false
	if cell.has_meta("fresh_rank"):
		cell.remove_meta("fresh_rank")
	_set_collision(cell, false)
	_cache[key] = cell
	_cache_bytes += int(cell.get_meta("bytes", 0))


## A disabled body is taken out of the physics world, so kept cells cannot be stood on.
func _set_collision(cell: MeshInstance3D, on: bool) -> void:
	if not cell.has_meta("body"):
		return
	var body: StaticBody3D = cell.get_meta("body")
	if (body.process_mode != Node.PROCESS_MODE_DISABLED) != on:
		body.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


## Collision follows what is drawn. Cells waiting to be swapped in (or out) are hidden, but their
## ground has a slightly different shape from the cell shown in their place, so having both solid
## leaves invisible bumps. A hidden cell is only solid where nothing solid is shown.
func _update_collision() -> void:
	var solid := {} # Shown cells with collision, and every cell above them.
	var hidden: Array[Vector3i] = []
	for key in _nodes:
		var cell: MeshInstance3D = _nodes[key]
		if not cell.has_meta("body"):
			continue
		if not cell.visible:
			hidden.append(key)
			continue
		_set_collision(cell, true)
		solid[key] = true
		var k: Vector3i = key
		while k.x > 0:
			k = _parent(k)
			if solid.has(k):
				break
			solid[k] = false
	for key in hidden:
		var covered := solid.has(key) # Something solid is shown inside it.
		var k := key
		while not covered and k.x > 0:
			k = _parent(k)
			covered = solid.get(k, false) # Or a solid cell is shown over it.
		_set_collision(_nodes[key], not covered)


## Drops kept cells once you are far enough away (keep_distance_factor times the distance at
## which each stops being shown), then the furthest ones while over the memory limit.
func _trim_cache(wx: float, wz: float, altitude: float) -> void:
	if _cache.is_empty():
		return
	var distances := {}
	for key in _cache.keys():
		var size := settings.cell_size / float(1 << key.x)
		var shown_until := 2.0 * size * lod_distance * merge_margin
		var distance := _cell_distance(key, wx, wz, altitude)
		if distance > shown_until * maxf(keep_distance_factor, 1.0):
			_drop_cached(key)
		else:
			distances[key] = distance
	var limit := int(cache_memory_mb * 1048576.0)
	if _cache_bytes <= limit:
		return
	var order := distances.keys()
	order.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return distances[a] > distances[b])
	for key in order:
		if _cache_bytes <= limit:
			break
		_drop_cached(key)


func _drop_cached(key: Vector3i) -> void:
	var cell: MeshInstance3D = _cache[key]
	_cache.erase(key)
	_cache_bytes -= int(cell.get_meta("bytes", 0))
	cell.queue_free()


## Orders the waiting cells, most urgent last, so pop_back() hands it out. Big cells always
## go first (they are the safety net), then the stand-ins and the other cells no finer than
## them (so the big cells can step aside), then the rest. Within each, urgency is distance
## measured in cell widths, shortened for cells in front of the camera and lengthened for
## those behind it.
func _sort_queue() -> void:
	_view_at = _view()
	var urgency: Dictionary = {}
	for key: Vector3i in _queue:
		urgency[key] = _urgency(key)
	_queue.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return urgency[a] > urgency[b])


func _urgency(key: Vector3i) -> float:
	if key.x == 0:
		return -3000000.0
	var distance: float = _desired.get(key, _stand_ins.get(key, 0.0))
	var widths: float = distance * float(1 << key.x) / settings.cell_size
	var u: float = widths * _view_factor(key)
	if _stand_ins.has(key) or (key.x <= _stand_in_level() and _stand_in_roots.has(_root_of(key))):
		u -= 2000000.0 # Stand-ins, and the coarse cells beside them, so their big cell can step aside.
	return u


## The level stand-ins are built at (0 when there are none).
func _stand_in_level() -> int:
	# At least level 2: a cell is only counted as covering a gap from level 2 down.
	var level: int = maxi(max_lod - stand_in_levels, 2)
	return level if stand_in_levels > 0 and level < max_lod else 0


## The camera's position (scene) and the way it looks, or a zero direction if there is none.
func _view() -> Array:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return [Vector3.ZERO, Vector3.ZERO]
	return [camera.global_position, -camera.global_transform.basis.z]


func _view_turned() -> bool:
	var now: Array = _view()
	var was: Vector3 = _view_at[1]
	var dir: Vector3 = now[1]
	if dir == Vector3.ZERO or was == Vector3.ZERO:
		return false
	return was.dot(dir) < cos(deg_to_rad(view_resort_degrees))


## 1 / view_priority straight ahead, 1 at the side, view_priority behind.
func _view_factor(key: Vector3i) -> float:
	var dir: Vector3 = _view_at[1]
	if dir == Vector3.ZERO or view_priority <= 1.0:
		return 1.0
	var size: float = settings.cell_size / float(1 << key.x)
	var cx: float = (float(key.y) + 0.5) * size
	var cz: float = (float(key.z) + 0.5) * size
	var centre: Vector3 = Vector3(cx - _origin_x, settings.trend(cx, cz) - _origin_y, cz - _origin_z)
	var to: Vector3 = centre - (_view_at[0] as Vector3)
	if to.length() < size * 0.75:
		return 1.0 / view_priority # The camera is over this cell: it is in view whatever the angle.
	var facing: float = to.normalized().dot(dir)
	return pow(view_priority, -clampf(facing * 1.4, -1.0, 1.0))


static func _parent(key: Vector3i) -> Vector3i:
	return Vector3i(key.x - 1, floori(key.y / 2.0), floori(key.z / 2.0))


## Decides which built cells are shown. An old cell stays until everything replacing it is
## ready, and new cells stay hidden until the old one can go, so the ground never has a hole
## and never draws twice. If flying outruns the builders, the big cell underneath is shown
## as a coarse stand-in until the finer cells catch up.
func _resolve() -> void:
	var blocked := {} # Cells with a wanted, unfinished cell somewhere inside them.
	for key in _desired:
		if not _nodes.has(key):
			var k: Vector3i = key
			while k.x > 0:
				k = _parent(k)
				blocked[k] = true
	var kept := {}
	var spare_roots: Array[Vector3i] = []
	for key in _nodes.keys():
		if _desired.has(key):
			_active.erase(key)
			continue
		if key.x == 0 and _base.has(key):
			spare_roots.append(key)
			continue
		var keep := false
		if blocked.has(key):
			keep = true # Splitting: its smaller cells are not all ready.
		else:
			var k: Vector3i = key
			while k.x > 0:
				k = _parent(k)
				if _desired.has(k):
					keep = not _nodes.has(k) # Merging: the bigger cell is not ready.
					break
		if keep:
			kept[key] = true # Stays as it is: shown, or hidden under an older cell that is also kept.
		else:
			_retire(key)

	# Find wanted cells that nothing is standing in for, and switch on the big cell under them.
	if not spare_roots.is_empty():
		var below := {} # Cells that have an old, shown cell somewhere inside them.
		for key in kept:
			if _nodes[key].visible:
				var k: Vector3i = key
				while k.x > 0:
					k = _parent(k)
					below[k] = true
		var holes := {}
		for key in _desired:
			if _nodes.has(key) or key.x == 0 or below.has(key):
				continue
			var covered := false
			var k: Vector3i = key
			while k.x > 1:
				k = _parent(k)
				if _nodes.has(k) and (_nodes[k].visible or (kept.has(k) and _stand_ins.has(k))):
					covered = true # (A built stand-in covers it: it is shown below once the big cell steps aside.)
					break
			if not covered:
				while k.x > 0:
					k = _parent(k)
				holes[k] = true
		for root in spare_roots:
			var cell: MeshInstance3D = _nodes[root]
			if _active.has(root):
				if blocked.has(root) and holes.has(root):
					kept[root] = true
				else:
					_active.erase(root)
					cell.visible = false
			elif holes.has(root):
				_active[root] = true
				kept[root] = true
				cell.visible = true
				for key in kept: # Hide older cells inside it so nothing draws twice.
					if key.x > 0 and _root_of(key) == root:
						_nodes[key].visible = false
			else:
				cell.visible = false

	# Built stand-ins still waiting on their smaller cells show, unless the big cell under them
	# is still up (it steps aside once nothing else in it is missing).
	for key in kept:
		if _stand_ins.has(key):
			var root := _root_of(key)
			_nodes[key].visible = not (_nodes.has(root) and _nodes[root].visible)

	for key in _desired:
		if _nodes.has(key):
			var show := true
			var k: Vector3i = key
			while k.x > 0:
				k = _parent(k)
				if kept.has(k) and _nodes[k].visible:
					show = false
					break
			_nodes[key].visible = show
	_update_edge_drops()
	_update_collision()
	_start_fresh_fades()


## Tells each shown cell how many levels coarser the shown cell across each of its edges is
## (0 when it is the same size or finer), so the terrain shader can bend the edge onto it.
func _update_edge_drops() -> void:
	var shown := {}
	for key in _nodes:
		if _nodes[key].visible:
			shown[key] = _nodes[key]
	for key: Vector3i in shown:
		var drops := Vector4.ZERO
		# Only the two edges on the outside of the cell's parent: across the other two are cells
		# split from the same parent, which are never coarser than this one.
		for axis in 2:
			var x := key.y
			var z := key.z
			var e: int
			if axis == 0: # Edges 0 (z-) and 1 (z+).
				e = z & 1
				z += 1 if e == 1 else -1
			else: # Edges 2 (x-) and 3 (x+).
				e = 2 + (x & 1)
				x += 1 if e == 3 else -1
			if key.x == 0 or shown.has(Vector3i(key.x, x, z)):
				continue
			for d in range(1, key.x + 1):
				if shown.has(Vector3i(key.x - d, x >> d, z >> d)):
					drops[e] = float(mini(d, _MAX_EDGE_DROP))
					break
		var cell: MeshInstance3D = shown[key]
		if cell.get_meta("edge_drop", Vector4.ZERO) != drops:
			cell.set_meta("edge_drop", drops)
			cell.set_instance_shader_parameter("edge_drop", drops)


## Starts the fade-in of a cell's new trees the first time it is shown.
func _start_fresh_fades() -> void:
	for key in _nodes:
		var cell: MeshInstance3D = _nodes[key]
		if cell.visible and cell.has_meta("fresh_rank"):
			var rank: float = cell.get_meta("fresh_rank")
			cell.remove_meta("fresh_rank")
			for child in cell.get_children():
				if child is MultiMeshInstance3D:
					child.set_instance_shader_parameter("fresh_rank", rank)
					child.set_instance_shader_parameter("fresh_time", _clock)


static func _root_of(key: Vector3i) -> Vector3i:
	var k := key
	while k.x > 0:
		k = _parent(k)
	return k


# ---------------------------------------------------------------- building cells

func _start_jobs() -> void:
	if not use_threads:
		# No threads: build here, most urgent first, until this frame's time budget is spent.
		if _round_wait > 0:
			return # Easing off: _collect() counts the frames down.
		var start := Time.get_ticks_usec()
		while not _queue.is_empty():
			var key: Vector3i = _queue.pop_back()
			_running[key] = true
			_build(key)
			if float(Time.get_ticks_usec() - start) >= main_thread_budget_ms * 1000.0:
				break
		return
	var limit := get_builder_count()
	for i in range(_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_tasks[i])
			_tasks.remove_at(i)
	# Keep one spare cell per builder, so a builder that finishes goes straight on to the next
	# instead of idling until the next frame. No more than that: the queue is re-sorted as you move.
	_mutex.lock()
	_builders_allowed = limit
	while _handoff.size() < limit and not _queue.is_empty():
		var key: Vector3i = _queue.pop_back()
		_running[key] = true
		_handoff.append(key)
	var wanted := mini(limit, _tasks.size() + _handoff.size())
	_builders += maxi(wanted - _tasks.size(), 0)
	_mutex.unlock()
	# High priority: Godot only lets low-priority tasks use 30% of its worker threads (one
	# thread on a 4-core machine, two on 8), whatever max_jobs says. The limit above is what
	# leaves processor time for the game.
	while _tasks.size() < wanted:
		_tasks.append(WorkerThreadPool.add_task(_build_waiting, true, "DownhillTerrain cells"))


## An empty mesh for a cell, one builder at a time: with no display (--headless) Godot's stand-in
## renderer mixes up meshes that two threads make at the same moment.
func _new_mesh() -> ArrayMesh:
	_mesh_mutex.lock()
	var mesh := ArrayMesh.new()
	_mesh_mutex.unlock()
	return mesh


## One builder, on a worker thread: builds the handed-over cells until there are none left, or
## until there are more builders than allowed.
func _build_waiting() -> void:
	while not _closing:
		_mutex.lock()
		var waiting := not _handoff.is_empty() and _builders <= _builders_allowed
		var key: Vector3i = _handoff.pop_front() if waiting else Vector3i.ZERO
		if not waiting:
			_builders -= 1
		_mutex.unlock()
		if not waiting:
			return
		_build(key)


## Adds finished cells to the scene: at least one, then more while there is time left in
## main_thread_budget_ms (a close cell takes several milliseconds, nearly all of it handing its
## collision to the physics engine). show_now = false leaves what is shown to a _select() that
## follows in the same frame.
func _collect(show_now: bool) -> void:
	if _round_wait > 0:
		_round_wait -= 1
		return
	var start := Time.get_ticks_usec()
	var added := 0
	var cut_short := false
	while added < cells_per_frame:
		_mutex.lock()
		var r: Dictionary = _results.pop_front() if not _results.is_empty() else {}
		_mutex.unlock()
		if r.is_empty():
			break
		added += 1
		var key: Vector3i = r.key
		_running.erase(key)
		_batch_done += 1
		_build_count += 1
		if _nodes.has(key) or _cache.has(key):
			continue
		_add_cell(r)
		if not (_desired.has(key) or _base.has(key) or _stand_ins.has(key)):
			_retire(key) # Arrived after it stopped being wanted: keep it for later.
		if float(Time.get_ticks_usec() - start) >= main_thread_budget_ms * 1000.0:
			cut_short = true
			break
	if added == 0:
		return
	# Easing off means fewer, fuller rounds. A round the time limit cut short goes on next frame
	# instead, or a slow machine would only get one cell every few frames.
	_round_wait = 0 if cut_short else _pacer.frames_per_round() - 1
	if show_now:
		_resolve()
		_trim_cache(_select_at.x, _select_at.y, _select_at.z)
	_report()


func _report() -> void:
	progress.emit(_batch_done, _batch_total)
	if _batch_total < 20 and not log_all_batches:
		return
	var tenth := floori(10.0 * _batch_done / maxi(_batch_total, 1))
	if tenth != _batch_logged:
		_batch_logged = tenth
		print("[DownhillTerrain] building cells: %d / %d (%d%%), %d on screen" % [
			_batch_done, _batch_total, floori(100.0 * _batch_done / maxi(_batch_total, 1)), _nodes.size()])
	if _batch_done >= _batch_total:
		print("[DownhillTerrain] batch finished: %d cells in %.2f s" % [
			_batch_total, float(Time.get_ticks_msec() - _batch_start) / 1000.0])


func _add_cell(r: Dictionary) -> void:
	var cell := MeshInstance3D.new()
	cell.mesh = r.mesh
	# Vertices are stored relative to the cell's own base height, so they stay precise
	# however far down the slope the cell is.
	cell.position = Vector3(r.x - _origin_x, r.base - _origin_y, r.z - _origin_z)
	cell.visible = false
	cell.set_meta("has_trees", r.tree_count > 0)
	if r.water != null:
		var pool := MeshInstance3D.new()
		pool.mesh = r.water
		pool.material_override = water_material
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cell.add_child(pool)
	if not r.faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(r.faces)
		var holder := CollisionShape3D.new()
		holder.shape = shape
		var body := StaticBody3D.new()
		body.collision_layer = collision_layer
		body.collision_mask = 0
		body.physics_material_override = _physics_material
		body.add_child(holder)
		cell.add_child(body)
		cell.set_meta("body", body)
	if r.tree_count > 0:
		cell.set_meta("fresh_rank", _fresh_rank(r.key))
		# Cards everywhere (the shader hides them up close); models as well in close cells,
		# so the two can dissolve into each other by distance instead of swapping per cell.
		cell.add_child(_tree_instance(r, _tree_card, _tree_card_material, false))
		if _cell_has_models(r.size):
			cell.add_child(_tree_instance(r, _tree_model, null, true)) # Materials are on the mesh.
	if r.rock_count > 0:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = _rock_model
		multi.instance_count = r.rock_count
		multi.buffer = r.rock_buffer
		var rocks_node := MultiMeshInstance3D.new()
		rocks_node.multimesh = multi
		rocks_node.material_override = rock_material
		rocks_node.name = "Rocks"
		cell.add_child(rocks_node)
	# Estimated memory: vertex (position, normal, colour, edge stitching), 16-bit
	# indices, collision faces, pool water and tree instances (cards everywhere, models as well in close cells).
	var trees_bytes: int = r.tree_count * 64 * (2 if _cell_has_models(r.size) else 1)
	cell.set_meta("bytes", r.vertex_count * 44 + _indices.size() * 2 + r.faces.size() * 12 + r.water_vertices * 24 + trees_bytes + r.rock_count * 48)
	add_child(cell)
	_nodes[r.key] = cell


## Whether a cell of this size carries tree models (it always carries cards).
func _cell_has_models(size: float) -> bool:
	match tree_draw:
		TreeDraw.MODELS_ONLY:
			return true
		TreeDraw.CARDS_ONLY:
			return false
	return size <= tree_model_cell_size


## Which of a new cell's trees are new compared with what is on screen now: trees ranked at or
## above the returned value. Splitting from a bigger cell: the ones that cell lacked. Merging
## from smaller cells: none (2.0). Nothing there before: all of them (0.0).
func _fresh_rank(key: Vector3i) -> float:
	var k := key
	while k.x > 0:
		k = _parent(k)
		if _nodes.has(k) and _nodes[k].visible:
			return pow(0.25, float(max_lod - _tree_level(k.x))) if k.x >= _tree_top_lod else 0.0
	for other in _nodes:
		if other.x > key.x and _nodes[other].visible:
			var shift: int = other.x - key.x
			if Vector3i(key.x, other.y >> shift, other.z >> shift) == key:
				return 2.0
	return 0.0


func _tree_instance(r: Dictionary, mesh: Mesh, material: Material, shadows: bool) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = _tree_stride == 20 # Set in start().
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = r.tree_count
	multi.buffer = r.tree_buffer
	multi.custom_aabb = r.mesh.custom_aabb
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


## The tree level a cell holds: its own level plus the boost, at most the finest.
func _tree_level(cell_level: int) -> int:
	return mini(cell_level + tree_detail_boost, max_lod)


## Vector2(forest, rock), each 0 to 1, for the ground colour and for placing trees.
## Rock: the rock patches, and anything rock_steepness degrees steeper than the slope.
## Forest: wet enough ground that is not rock and not too steep.
static func ground_cover(s: DownhillTerrainSettings, moist: float, rock_patch: float, normal_y: float) -> Vector2:
	var angle := rad_to_deg(acos(clampf(normal_y, -1.0, 1.0)))
	var steep := angle - s.tilt_degrees
	var limit := s.snow_rock_steepness if s.is_snowy() else s.rock_steepness # Snow clings to steeper ground than grass shows.
	var rock := maxf(rock_patch, smoothstep(limit - 5.0, limit + 5.0, steep))
	var wet := forest_threshold(s)
	var forest := smoothstep(wet, wet + 0.12, moist) * (1.0 - rock) * smoothstep(limit, limit - 8.0, steep)
	if s.lava:
		forest *= s.lava_tree_amount
	return Vector2(forest, rock)


## Moisture where forest starts.
static func forest_threshold(s: DownhillTerrainSettings) -> float:
	return lerpf(0.85, 0.3, s.forest_amount)


## Runs on a worker thread. Reads settings only; touches nothing in the scene.
func _build(key: Vector3i) -> void:
	if _closing:
		return
	# A private copy: threads calling into one shared settings object slow each other down a lot.
	var s := settings.thread_copy()
	var size := s.cell_size / float(1 << key.x)
	var n := cell_resolution
	var step := size / float(n)
	var ox := float(key.y) * size
	var oz := float(key.z) * size

	# Heights on a grid one square wider than the cell, so edge normals match the neighbours.
	# They are stored relative to the cell's base (the slope at its middle), so a cell far
	# down the slope still has small, precise numbers.
	var base := roundf(s.trend(ox + size * 0.5, oz + size * 0.5))
	var gw := n + 3
	var heights := PackedFloat32Array()
	heights.resize(gw * gw)
	for j in gw:
		var wz := oz + float(j - 1) * step
		for i in gw:
			heights[j * gw + i] = s.height(ox + float(i - 1) * step, wz) - base

	var vw := n + 1
	var main := vw * vw
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	vertices.resize(main + 4 * vw)
	normals.resize(main + 4 * vw)
	colours.resize(main + 4 * vw)
	var low := INF
	var high := -INF
	var driest := INF
	var wettest := -INF
	var frozen := s.is_frozen()
	var glow := PackedFloat32Array() # Lava worlds: how much of a crevice's glow is here (UV.y).
	if s.lava:
		glow.resize(main + 4 * vw)
	var damp := s._moist # s.moisture() is written out in the loops below: script calls are slow.
	var has_features := s.ramps or s.crevices or s.course_ramp_spacing > 0.0
	for j in vw:
		var wz := oz + float(j) * step
		for i in vw:
			var g := (j + 1) * gw + i + 1
			var h := heights[g]
			var normal := Vector3(heights[g - 1] - heights[g + 1], 2.0 * step, heights[g - gw] - heights[g + gw]).normalized()
			var wx := ox + float(i) * step
			var moist := clampf(damp.get_noise_2d(wx, wz) * 0.9 + 0.5, 0.0, 1.0)
			driest = minf(driest, moist)
			wettest = maxf(wettest, moist)
			var cover := ground_cover(s, moist, s.rock_patch(wx, wz), normal.y)
			if s.trails and cover.x > 0.0:
				# Open ground along the trails (no forest-floor or canopy tint there).
				cover.x *= smoothstep(s.trail_width * 0.5, s.trail_width * 0.5 + 6.0, s.trail_distance(wx, wz))
			if s.course:
				# The forest bands along a course are tinted too; the piste is open.
				cover.x = maxf(cover.x, s.course_forest(wx, wz))
				if s.course_clear(wx, wz):
					cover.x = 0.0
			if s.lifts and cover.x > 0.0 and s.lift_clear(wx, wz):
				cover.x = 0.0
			var v := j * vw + i
			vertices[v] = Vector3(float(i) * step, h, float(j) * step)
			normals[v] = normal
			var ice := s.ice_amount(wx, wz) if frozen else 0.0
			if has_features:
				# Ramps are packed snow (dry, bluer); crevices are ice, with no rock or trees.
				var feature := s.features(wx, wz)
				moist = lerpf(moist, 0.0, feature.y * 0.8)
				if s.lava:
					glow[v] = feature.z
				if feature.z > 0.0:
					ice = maxf(ice, feature.z)
					cover = cover * (1.0 - feature.z)
			# Alpha: ice (frozen pools, crevices) on a snowy mountain, lava pools on a lava world (the
			# shader works out the rivers itself); unused otherwise.
			var alpha := 1.0
			if s.lava:
				alpha = s._lava_pool(wx, wz)
			elif s.is_snowy():
				alpha = ice
			colours[v] = Color(moist, cover.x, cover.y, alpha)
			low = minf(low, h)
			high = maxf(high, h)

	# Skirts: a strip hanging down from each edge hides the cracks between cells of different detail.
	var skirt := size * 0.06 + 2.0
	for k in vw:
		var edge := [k, n * vw + k, k * vw, k * vw + n]
		for e in 4:
			var src: int = edge[e]
			var dst := main + e * vw + k
			vertices[dst] = vertices[src] - Vector3(0.0, skirt, 0.0)
			normals[dst] = normals[src]
			colours[dst] = colours[src]
			if s.lava:
				glow[dst] = glow[src]

	# Edge stitching, so no crack or skirt wall shows beside a coarser cell: how far each edge
	# point has to move to lie on the edge of a neighbour 1 to 4 levels coarser (CUSTOM0), and
	# which edge it is on (UV.x). See shaders/edge_stitch.gdshaderinc and _update_edge_drops().
	var edge_shift := PackedFloat32Array()
	edge_shift.resize((main + 4 * vw) * 4)
	var edge_id := PackedVector2Array()
	edge_id.resize(main + 4 * vw)
	for e in 4:
		var place := key.y if e < 2 else key.z
		var beyond := {} # Edge heights past this cell's own points, looked up once each.
		for k in range(1, n):
			var src := _edge_vertex(e, k, n)
			var shifts := Vector4.ZERO
			for d in range(1, _MAX_EDGE_DROP + 1):
				var dd := mini(d, key.x) # Never coarser than a big cell.
				if dd == 0:
					break
				var m := 1 << dd
				var offset := (place - ((place >> dd) << dd)) * n # This cell's start on the coarse grid, in steps.
				var k0 := (((offset + k) >> dd) << dd) - offset
				if k0 == k:
					continue # On a point of the coarse edge already: nothing to move.
				var ends := Vector2.ZERO
				for side in 2:
					var at := k0 + side * m
					var i := at if e < 2 else (0 if e == 2 else n)
					var j := at if e >= 2 else (0 if e == 0 else n)
					if at >= -1 and at <= n + 1:
						ends[side] = heights[(j + 1) * gw + i + 1]
					else:
						if not beyond.has(at):
							beyond[at] = s.height(ox + float(i) * step, oz + float(j) * step) - base
						ends[side] = beyond[at]
				shifts[d - 1] = lerpf(ends.x, ends.y, float(k - k0) / float(m)) - vertices[src].y
			for v in [src, main + e * vw + k]: # The point and the skirt point under it.
				edge_shift[v * 4] = shifts.x
				edge_shift[v * 4 + 1] = shifts.y
				edge_shift[v * 4 + 2] = shifts.z
				edge_shift[v * 4 + 3] = shifts.w
				edge_id[v] = Vector2(float(e + 1), 0.0)
	for v in glow.size(): # (None unless this is a lava world.)
		edge_id[v].y = glow[v]

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = edge_id
	arrays[Mesh.ARRAY_CUSTOM0] = edge_shift
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := _new_mesh()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, terrain_material)
	mesh.custom_aabb = AABB(Vector3(0.0, low - skirt, 0.0), Vector3(size, high - low + skirt + tree_height * 4.0, size))

	# Collision for cells near the target: the same triangles as the mesh (no skirts).
	var faces := PackedVector3Array()
	if collision and size <= collision_cell_size:
		faces.resize(n * n * 6)
		var corners := _indices # The ground's triangles come first in it, then the skirts'.
		for f in n * n * 6:
			faces[f] = vertices[corners[f]]

	# Pool water: a flat disc for each pool whose middle is in this cell.
	var water: ArrayMesh = null
	var water_vertices := 0
	if pool_water and size <= pool_cell_size and not s.is_filled():
		var found := s.pools_in(ox, oz, size)
		if not found.is_empty():
			var wv := PackedVector3Array()
			var segments := 28
			for pool in found:
				var centre := Vector3(pool.x - ox, pool.level - base, pool.z - oz)
				var radius: float = pool.radius + 1.0
				for k in segments:
					var a0 := TAU * float(k) / float(segments)
					var a1 := TAU * float(k + 1) / float(segments)
					wv.append(centre) # Clockwise seen from above: Godot's front face.
					wv.append(centre + Vector3(cos(a0), 0.0, sin(a0)) * radius)
					wv.append(centre + Vector3(cos(a1), 0.0, sin(a1)) * radius)
			var wn := PackedVector3Array()
			wn.resize(wv.size())
			wn.fill(Vector3.UP)
			var water_arrays := []
			water_arrays.resize(Mesh.ARRAY_MAX)
			water_arrays[Mesh.ARRAY_VERTEX] = wv
			water_arrays[Mesh.ARRAY_NORMAL] = wn
			water = _new_mesh()
			water.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, water_arrays)
			water_vertices = wv.size()

	var tree_buffer := PackedFloat32Array()
	var tree_count := 0
	# Where moisture barely changes between two points of this cell's grid, the values seen
	# above settle the quick skip below for the whole cell: nothing can grow in a cell that is
	# dry all over, and a cell that is wet all over has no square to skip.
	var threshold := forest_threshold(s)
	var smooth_moisture := s.moisture_scale >= step * 100.0
	var too_dry := smooth_moisture and not s.course and wettest < threshold - 0.03
	var check_squares := not (smooth_moisture and driest > threshold)
	if trees and key.x >= _tree_top_lod and not too_dry:
		# Trees live on one fixed world grid at the finest level. Each square of this cell's
		# tree grid stands for 4^n finest squares and picks one of them (by hash, one level at
		# a time), so a coarse cell holds exactly a subset of the trees its smaller cells hold:
		# same spot, size, turn and tint. Nothing moves when cells split or merge.
		# With tree_detail_boost a cell holds the trees of a finer level (more squares).
		var wet := threshold
		var tree_level := _tree_level(key.x)
		var t := tree_grid << (tree_level - key.x)
		var fine_size := s.cell_size / float(1 << max_lod) / float(tree_grid)
		var square := s.cell_size / float(1 << tree_level) / float(tree_grid)
		tree_buffer.resize(t * t * _tree_stride)
		for tj in t:
			for ti in t:
				var gx := key.y * t + ti
				var gz := key.z * t + tj
				# Quick skip: moisture barely changes across one square, so a square well
				# below the forest threshold at its centre has no trees anywhere in it.
				if check_squares and clampf(damp.get_noise_2d((float(gx) + 0.5) * square, (float(gz) + 0.5) * square) * 0.9 + 0.5, 0.0, 1.0) < wet - 0.03 \
						and not (s.course and s.course_distance((float(gx) + 0.5) * square, (float(gz) + 0.5) * square) < s.course_width * 0.5 + s.course_forest_band + square):
					continue
				var fx := gx
				var fz := gz
				for level in range(tree_level, max_lod):
					# _hash(fx, fz, 1000 + level) written out: this is the most-run line here.
					var mix := (fx * 374761393 + fz * 668265263 + (1000 + level) * 1442695041) & 0xFFFFFFFF
					mix = ((mix ^ (mix >> 13)) * 1274126177) & 0xFFFFFFFF
					var q := ((mix ^ (mix >> 16)) & 0xFFFFFF) >> 22 # Its top two bits: 0 to 3.
					fx = fx * 2 + (q & 1)
					fz = fz * 2 + (q >> 1)
				var wx := (float(fx) + _hash(fx, fz, 11)) * fine_size
				var wz := (float(fz) + _hash(fx, fz, 12)) * fine_size
				# Forest test on the true ground, not this cell's mesh, so every level agrees.
				var moist := clampf(damp.get_noise_2d(wx, wz) * 0.9 + 0.5, 0.0, 1.0)
				var band := s.course_forest(wx, wz) if s.course else 0.0 # forest along a course
				if moist <= wet and band <= 0.0:
					continue
				# The dice roll that thins the forest edge comes before the height lookups (the
				# slow part): wetness and rock patches alone already limit the cover.
				var patch := s.rock_patch(wx, wz)
				var roll := _hash(fx, fz, 13)
				var most := maxf(smoothstep(wet, wet + 0.12, moist) * (1.0 - patch), band)
				if most <= 0.02 or roll > pow(most, 0.6) + 0.000001:
					continue
				var ht := s.height(wx, wz)
				# Slope across about 15 m, like a mid-detail cell sees it: small bumps don't
				# stop trees, and it matches the forest tint on the ground better.
				var slope_x := s.height(wx + 15.0, wz) - ht
				var slope_z := s.height(wx, wz + 15.0) - ht
				var cover := ground_cover(s, moist, patch, 15.0 / sqrt(slope_x * slope_x + slope_z * slope_z + 225.0)).x
				cover = maxf(cover, band)
				if cover <= 0.02 or roll > pow(cover, 0.6):
					continue
				if ht < s.water_level(wx, wz) + 0.5: # Not in a pool.
					continue
				if s.keep_clear(wx, wz): # Not on a trail or the piste.
					continue
				# Rank: the coarsest level that still holds this tree sets its range, so the
				# distance thinning drops trees in the same order the coarse cells do.
				var c := tree_level
				var ux := gx
				var uz := gz
				while c > _tree_top_level:
					var px := ux >> 1
					var pz := uz >> 1
					if int(_hash(px, pz, 1000 + c - 1) * 4.0) != ((ux & 1) | ((uz & 1) << 1)):
						break
					c -= 1
					ux = px
					uz = pz
				var rank_top := pow(0.25, float(max_lod - c))
				var rank_bottom := 0.0 if c == _tree_top_level else rank_top * 0.25
				var rank := lerpf(rank_bottom, rank_top, _hash(fx, fz, 14))
				# Sit on this cell's drawn ground.
				var u := (wx - ox) / step
				var w := (wz - oz) / step
				var i0 := clampi(int(u), 0, n - 1)
				var j0 := clampi(int(w), 0, n - 1)
				var g := (j0 + 1) * gw + i0 + 1
				var tx := u - float(i0)
				var tz := w - float(j0)
				var h := lerpf(lerpf(heights[g], heights[g + 1], tx), lerpf(heights[g + gw], heights[g + gw + 1], tx), tz)
				var scale := tree_height * (0.7 + 0.6 * _hash(fx, fz, 15))
				var angle := TAU * _hash(fx, fz, 16)
				var cs := cos(angle) * scale
				var sn := sin(angle) * scale
				var b := tree_count * _tree_stride
				tree_buffer[b] = cs
				tree_buffer[b + 1] = 0.0
				tree_buffer[b + 2] = sn
				tree_buffer[b + 3] = wx - ox
				tree_buffer[b + 4] = 0.0
				tree_buffer[b + 5] = scale
				tree_buffer[b + 6] = 0.0
				tree_buffer[b + 7] = h - 0.3
				tree_buffer[b + 8] = -sn
				tree_buffer[b + 9] = 0.0
				tree_buffer[b + 10] = cs
				tree_buffer[b + 11] = wz - oz
				if _tree_stride == 20: # White, see start().
					for i in range(12, 16):
						tree_buffer[b + i] = 1.0
				var custom := b + _tree_stride - 4 # Custom data comes last.
				tree_buffer[custom] = rank
				tree_buffer[custom + 1] = _hash(fx, fz, 17) # Tint.
				tree_buffer[custom + 2] = 0.0
				tree_buffer[custom + 3] = 0.0
				tree_count += 1
		tree_buffer.resize(tree_count * _tree_stride)

	# Rocks: one possible rock per square of the settings' rock grid, sat on this cell's ground
	# and sunk a third of their height into it.
	var rock_buffer := PackedFloat32Array()
	var rock_count := 0
	if s.rocks and s.rock_spacing > 0.0 and size <= rock_cell_size and _rock_model != null:
		var g0x := floori(ox / s.rock_spacing)
		var g0z := floori(oz / s.rock_spacing)
		var g1x := floori((ox + size) / s.rock_spacing)
		var g1z := floori((oz + size) / s.rock_spacing)
		for gz in range(g0z, g1z + 1):
			for gx in range(g0x, g1x + 1):
				var r := s.rock_in(gx, gz)
				if r == Vector4.ZERO or r.x < ox or r.x >= ox + size or r.y < oz or r.y >= oz + size:
					continue
				var u := (r.x - ox) / step
				var w := (r.y - oz) / step
				var i0 := clampi(int(u), 0, n - 1)
				var j0 := clampi(int(w), 0, n - 1)
				var g := (j0 + 1) * gw + i0 + 1
				var tx := u - float(i0)
				var tz := w - float(j0)
				var h := lerpf(lerpf(heights[g], heights[g + 1], tx), lerpf(heights[g + gw], heights[g + gw + 1], tx), tz)
				var sx := gx * 7 + s.seed * 131
				var angle := TAU * _hash(sx, gz, 1511)
				var stretch := 0.75 + 0.5 * _hash(sx, gz, 1512)
				var tilt := (_hash(sx, gz, 1513) - 0.5) * 0.5
				var rock_basis := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, tilt)
				rock_basis = rock_basis * Basis.from_scale(Vector3(r.z * 2.0 * stretch, r.w, r.z * 2.0 / stretch))
				var b := rock_count * 12
				rock_buffer.resize(b + 12)
				rock_buffer[b] = rock_basis.x.x
				rock_buffer[b + 1] = rock_basis.y.x
				rock_buffer[b + 2] = rock_basis.z.x
				rock_buffer[b + 3] = r.x - ox
				rock_buffer[b + 4] = rock_basis.x.y
				rock_buffer[b + 5] = rock_basis.y.y
				rock_buffer[b + 6] = rock_basis.z.y
				rock_buffer[b + 7] = h + r.w * 0.2 # the mesh's middle; its top is about 0.6 out
				rock_buffer[b + 8] = rock_basis.x.z
				rock_buffer[b + 9] = rock_basis.y.z
				rock_buffer[b + 10] = rock_basis.z.z
				rock_buffer[b + 11] = r.y - oz
				rock_count += 1

	var result := {
		"key": key, "mesh": mesh, "x": ox, "z": oz, "size": size, "base": base,
		"tree_buffer": tree_buffer, "tree_count": tree_count, "vertex_count": vertices.size(),
		"faces": faces, "water": water, "water_vertices": water_vertices,
		"rock_buffer": rock_buffer, "rock_count": rock_count,
	}
	_mutex.lock()
	_results.append(result)
	_mutex.unlock()


## Vertex index of point k along edge e (0: z = 0, 1: z = size, 2: x = 0, 3: x = size).
static func _edge_vertex(e: int, k: int, n: int) -> int:
	var vw: int = n + 1
	match e:
		0:
			return k
		1:
			return n * vw + k
		2:
			return k * vw
	return k * vw + n


static func _hash(x: int, y: int, salt: int) -> float:
	var h := (x * 374761393 + y * 668265263 + salt * 1442695041) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


# ---------------------------------------------------------------- one-off setup

static func _make_indices(n: int) -> PackedInt32Array:
	var vw := n + 1
	var main := vw * vw
	var out := PackedInt32Array()
	for j in n:
		for i in n:
			var a := j * vw + i
			out.append_array([a, a + 1, a + vw, a + 1, a + vw + 1, a + vw])
	# Skirt strips, drawn both ways round so they show from either side.
	for e in 4:
		for k in n:
			var a: int
			var b: int
			match e:
				0:
					a = k
					b = k + 1
				1:
					a = n * vw + k
					b = n * vw + k + 1
				2:
					a = k * vw
					b = (k + 1) * vw
				_:
					a = k * vw + n
					b = (k + 1) * vw + n
			var c := main + e * vw + k
			var d := c + 1
			out.append_array([a, b, c, b, d, c, a, c, b, b, c, d])
	return out


func _make_materials() -> void:
	var grey := NoiseTexture2D.new()
	grey.width = 256
	grey.height = 256
	grey.seamless = true
	grey.generate_mipmaps = true
	var grey_noise := FastNoiseLite.new()
	grey_noise.frequency = 0.03
	grey_noise.fractal_octaves = 4
	grey.noise = grey_noise
	var bumps: NoiseTexture2D = grey.duplicate()
	bumps.as_normal_map = true
	bumps.bump_strength = 6.0
	if terrain_material == null:
		terrain_material = ShaderMaterial.new()
		terrain_material.shader = load(_SHADERS + ("terrain_lava.gdshader" if settings.lava else "terrain_snow.gdshader" if settings.is_snowy() else "terrain.gdshader"))
	terrain_material.set_shader_parameter("detail_noise", grey)
	terrain_material.set_shader_parameter("detail_normal", bumps)
	if settings.is_snowy():
		terrain_material.set_shader_parameter("snow_roughness", settings.snow_roughness)
		terrain_material.set_shader_parameter("snow_specular", settings.snow_shine)
		terrain_material.set_shader_parameter("ice_roughness", settings.ice_roughness)
	if settings.lava:
		# Cracked plates: each spot's value is how far it is from the nearest crack.
		var plates := NoiseTexture2D.new()
		plates.width = 512
		plates.height = 512
		plates.seamless = true
		plates.generate_mipmaps = true
		var plate_noise := FastNoiseLite.new()
		plate_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		plate_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		plate_noise.frequency = 0.022
		plate_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		plate_noise.domain_warp_enabled = true
		plate_noise.domain_warp_amplitude = 14.0
		plate_noise.domain_warp_frequency = 0.02
		plates.noise = plate_noise
		terrain_material.set_shader_parameter("plates", plates)
		terrain_material.set_shader_parameter("lava_glow", settings.lava_glow)
		terrain_material.set_shader_parameter("crack_glow", settings.lava_crack_glow)
		terrain_material.set_shader_parameter("heat_reach", settings.lava_heat_reach)
		terrain_material.set_shader_parameter("flow_speed", settings.lava_flow_speed)
		terrain_material.set_shader_parameter("average_slope", maxf(settings.get_slope(), 0.02))
	if pool_water and water_material == null:
		water_material = ShaderMaterial.new()
		water_material.shader = load(_SHADERS + "water.gdshader")
		water_material.set_shader_parameter("wave_normal", bumps)
		water_material.set_shader_parameter("clear_depth", 5.0)
	_tree_card_material = ShaderMaterial.new()
	_tree_card_material.shader = load(_SHADERS + "tree_billboard.gdshader")
	if settings.is_snowy():
		# Snow-laden cards (used as they are where no card texture is baked).
		_tree_card_material.set_shader_parameter("foliage_color", Color(0.32, 0.4, 0.36))
		_tree_card_material.set_shader_parameter("foliage_top_color", Color(0.86, 0.9, 0.94))
	_tree_materials = [_tree_card_material]
	_push_origin()


## Works out the distances the tree shaders fade over, from the cell sizes, so each change
## happens before the cell holding those trees can swap. A cell of size S only ever shows
## things at least S x lod_distance away, which gives safe limits.
func _setup_tree_fades() -> void:
	var smallest := settings.cell_size / float(1 << max_lod)
	_tree_top_lod = 0
	while _tree_top_lod < max_lod and settings.cell_size / float(1 << _tree_top_lod) > tree_max_cell_size:
		_tree_top_lod += 1
	_tree_top_level = _tree_level(_tree_top_lod)
	var tree_top := settings.cell_size / float(1 << _tree_top_lod)
	var model_limit := 2.0 * minf(tree_model_cell_size, tree_top) * lod_distance
	var far_limit := 2.0 * tree_top * lod_distance
	_tree_fade = {
		# 0.8 leaves room for the cell picker only re-checking every so often, and for build time.
		"density": smallest * lod_distance * 0.85 * float(1 << tree_detail_boost),
		"model_start": model_limit * 0.55,
		"model_end": model_limit * 0.75,
		"far_start": far_limit * 0.72,
		"far_end": far_limit * 0.9,
	}
	if tree_model_cell_size >= tree_top: # Models all the way out: no cards needed.
		_tree_fade.model_start = far_limit * 10.0
		_tree_fade.model_end = far_limit * 11.0
	elif tree_model_cell_size < smallest: # No cell is small enough for models: cards everywhere.
		_tree_fade.model_start = -2.0
		_tree_fade.model_end = -1.0
	if tree_draw == TreeDraw.MODELS_ONLY:
		_tree_fade.model_start = far_limit * 10.0
		_tree_fade.model_end = far_limit * 11.0
	elif tree_draw == TreeDraw.CARDS_ONLY:
		_tree_fade.model_start = -2.0
		_tree_fade.model_end = -1.0
	var floor_colour := snow_forest_floor_color if settings.is_snowy() else forest_floor_color
	if settings.lava:
		floor_colour = Color(0.13, 0.12, 0.115) # Ash.
	if floor_colour.a <= 0.0:
		floor_colour = _tree_ground.get("floor", Color(0.18, 0.23, 0.11))
	for m in _fade_materials():
		m.set_shader_parameter("forest_floor_color", floor_colour)
		m.set_shader_parameter("density_distance", _tree_fade.density)
		m.set_shader_parameter("model_fade_start", _tree_fade.model_start)
		m.set_shader_parameter("model_fade_end", _tree_fade.model_end)
		m.set_shader_parameter("far_fade_start", _tree_fade.far_start)
		m.set_shader_parameter("far_fade_end", _tree_fade.far_end)
		m.set_shader_parameter("grow_rate", tree_grow_rate)
	# Far forest painted on grass matches the trees too, unless the material has its own colour.
	# (Snowy trees keep the snow shader's own canopy colour.)
	if not settings.is_snowy() and not settings.lava and _tree_ground.has("canopy") and terrain_material.get_shader_parameter("forest_color") == null:
		terrain_material.set_shader_parameter("forest_color", _tree_ground.canopy)
	print("[DownhillTerrain] tree fades: all trees within %.0f m, models to cards %.0f-%.0f m, gone by %.0f m (detail boost %d)" % [
		_tree_fade.density, _tree_fade.model_start, _tree_fade.model_end, _tree_fade.far_end, tree_detail_boost])


## A small conifer, 1 unit tall: a trunk and two cones, coloured per vertex.
func _fade_materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = _tree_materials.duplicate()
	out.append(terrain_material)
	return out


## A copy of the tree mesh where every surface draws with the fading tree shader, filled in
## from that surface's own material.
func _prepare_tree_model(source: Mesh) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for i in source.get_surface_count():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(i))
		var original := source.surface_get_material(i)
		if original == null and source is PrimitiveMesh:
			original = (source as PrimitiveMesh).material
		var material := _tree_surface_material(original, i)
		mesh.surface_set_material(i, material)
		if not _tree_materials.has(material):
			_tree_materials.append(material)
	print("[DownhillTerrain] tree model: %d surface(s), %s" % [mesh.get_surface_count(), ("built-in " + TreePreset.keys()[tree_preset].to_lower().replace("_", " ") + (" (charred)" if settings.lava else " (snowy)" if settings.is_snowy() else "")) if tree_mesh == null else "your tree_mesh"])
	return mesh


func _tree_surface_material(original: Material, index: int) -> ShaderMaterial:
	# Your own shader can be used as it is if it includes tree_fade.gdshaderinc.
	if original is ShaderMaterial and original.shader != null and original.shader.code.contains("tree_fade.gdshaderinc"):
		return original
	var m := ShaderMaterial.new()
	m.shader = load(_SHADERS + "tree.gdshader")
	if original is BaseMaterial3D:
		var b := original as BaseMaterial3D
		m.set_shader_parameter("albedo_color", b.albedo_color)
		if b.albedo_texture != null:
			m.set_shader_parameter("albedo_texture", b.albedo_texture)
		m.set_shader_parameter("use_vertex_color", b.vertex_color_use_as_albedo)
		m.set_shader_parameter("roughness_value", b.roughness)
		m.set_shader_parameter("uv_scale", Vector2(b.uv1_scale.x, b.uv1_scale.y))
		m.set_shader_parameter("uv_offset", Vector2(b.uv1_offset.x, b.uv1_offset.y))
		if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			m.set_shader_parameter("alpha_scissor", b.alpha_scissor_threshold)
		elif b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			m.set_shader_parameter("alpha_scissor", 0.5) # Blended trees cannot dissolve; cut at half.
	elif original != null:
		push_warning("DownhillTerrain: tree_mesh surface %d uses a %s without tree_fade.gdshaderinc; drawn with the tree shader using vertex colours instead." % [index, original.get_class()])
	return m


## Renders a side view of the tree (with its own materials, flat white light, so the image
## holds plain colours) into the card texture, so distant cards look like the model.
func _bake_tree_card(source: Mesh) -> void:
	var aabb := source.get_aabb()
	var top := maxf(aabb.end.y, 0.05)
	var half := maxf(maxf(absf(aabb.position.x), absf(aabb.end.x)), maxf(absf(aabb.position.z), absf(aabb.end.z)))
	half = maxf(half, 0.02)
	_tree_card_material.set_shader_parameter("width", half * 2.0)
	_tree_card_material.set_shader_parameter("card_height", top)
	if not bake_tree_cards or DisplayServer.get_name() == "headless":
		print("[DownhillTerrain] tree cards: drawn conifer shape (no bake)")
		return
	print("[DownhillTerrain] tree cards: baking from the tree model...")
	var height_px := 256
	var width_px := clampi(roundi(height_px * half * 2.0 / top), 16, 512)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(width_px, height_px)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = env
	viewport.add_child(world)
	var model := MeshInstance3D.new()
	model.mesh = source
	viewport.add_child(model)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = top
	camera.near = 0.01
	camera.far = 20.0
	camera.position = Vector3(0.0, top * 0.5, 5.0)
	viewport.add_child(camera)
	camera.current = true
	add_child(viewport)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	if image == null or image.is_empty():
		print("[DownhillTerrain] tree cards: bake failed, using the drawn conifer shape")
		return
	image.convert(Image.FORMAT_RGBA8)
	# Fill the clear pixels with the tree's average colour, so mipmaps don't darken the edges.
	var sum := Color(0, 0, 0, 0)
	var count := 0
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a > 0.5:
				sum += c
				count += 1
	if count < 10:
		print("[DownhillTerrain] tree cards: the bake came out empty, using the drawn conifer shape")
		return
	var average := sum / float(count)
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a <= 0.5:
				image.set_pixel(x, y, Color(average.r, average.g, average.b, 0.0))
	image.generate_mipmaps()
	_tree_card_material.set_shader_parameter("card_texture", ImageTexture.create_from_image(image))
	_tree_card_material.set_shader_parameter("use_card_texture", true)
	print("[DownhillTerrain] tree cards: baked %dx%d from the tree model" % [width_px, height_px])


## Replaces the flat card with an octahedral impostor of the tree model, if impostor_layout is
## set and there is a display to bake with. The impostor keeps the card's fades.
func _bake_tree_impostor(source: Mesh) -> void:
	if impostor_layout == ImpostorLayout.OFF:
		return
	if DisplayServer.get_name() == "headless":
		print("[DownhillTerrain] tree impostors: no display, using the flat card")
		return
	print("[DownhillTerrain] tree impostors: baking %d views..." % [impostor_views * impostor_views])
	var baker := TreeImpostorBaker.new()
	baker.views = impostor_views
	baker.tile_size = impostor_tile_size
	baker.slices = impostor_slices
	baker.triangles = impostor_triangles
	baker.collapse_empty = impostor_collapse_empty
	baker.blend_padding = impostor_blend
	baker.bake_normals = impostor_normal_map
	var imp := await baker.bake(source, self)
	if imp == null:
		print("[DownhillTerrain] tree impostors: bake failed, using the flat card")
		return
	var layout := int(impostor_layout) - 1
	var material := ShaderMaterial.new()
	material.shader = load(_SHADERS + "tree_impostor.gdshader")
	imp.apply(material, layout, impostor_blend)
	_tree_materials.erase(_tree_card_material)
	_tree_card_material = material
	_tree_materials.push_front(material)
	_tree_card = imp.make_mesh(layout)
	_tree_impostor = imp
	print("[DownhillTerrain] tree impostors: %s, %d views about %.0f degrees apart, atlas %d px%s, %d triangles per tree, baked in %.1f s" % [
		imp.layouts[layout].name, imp.frame_count(), imp.view_step_degrees(), imp.views * imp.tile_size,
		" + normal map" if imp.normal_atlas != null else "", imp.triangle_count(layout), imp.bake_seconds])


## The baked impostor, or null when distant trees use the flat card.
func get_tree_impostor() -> TreeImpostor:
	return _tree_impostor



## A lumpy rock about 1 unit across (radius 0.5), its middle at the origin: a sphere pushed
## in and out by noise, with a flatter top and a few sharp faces.
static func _make_rock_mesh() -> Mesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 14
	sphere.rings = 8
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 1.6
	noise.fractal_octaves = 3
	for i in verts.size():
		var v := verts[i]
		var dir := v.normalized() if v.length() > 0.0001 else Vector3.UP
		var bump := 1.0 + 0.35 * noise.get_noise_3dv(dir * 1.3)
		v = dir * 0.5 * bump
		if v.y > 0.25:
			v.y = 0.25 + (v.y - 0.25) * 0.55 # a flatter top that snow can sit on
		verts[i] = v
	# Facets: no shared normals, so it reads as broken stone.
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(0, indices.size(), 3):
		var a := verts[indices[k]]
		var b := verts[indices[k + 1]]
		var c := verts[indices[k + 2]]
		var n := (c - a).cross(b - a).normalized()
		for p: Vector3 in [a, b, c]:
			st.set_normal(n)
			st.add_vertex(p)
	return st.commit()

static func _make_tree_model(snowy := false) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, 0.0, 0.3, 0.035, 0.03, 5, Color(0.2, 0.13, 0.08))
	if snowy:
		# Snow-laden: darker needles with a thick white cap over the top of each tier, and a
		# third, small tier at the top. The caps sit just above the green so the green shows
		# as a dark fringe round the bottom of each tier.
		_cone(st, 0.14, 0.62, 0.29, 0.0, 8, Color(0.06, 0.15, 0.08))
		_cone(st, 0.26, 0.64, 0.25, 0.0, 8, Color(0.9, 0.93, 0.97))
		_cone(st, 0.4, 0.86, 0.21, 0.0, 8, Color(0.07, 0.17, 0.09))
		_cone(st, 0.5, 0.88, 0.18, 0.0, 8, Color(0.92, 0.95, 0.98))
		_cone(st, 0.66, 1.0, 0.12, 0.0, 7, Color(0.08, 0.18, 0.1))
		_cone(st, 0.74, 1.01, 0.1, 0.0, 7, Color(0.95, 0.97, 1.0))
	else:
		_cone(st, 0.16, 0.72, 0.27, 0.0, 7, Color(0.08, 0.2, 0.05))
		_cone(st, 0.45, 1.0, 0.19, 0.0, 7, Color(0.13, 0.27, 0.07))
	st.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	st.set_material(material)
	return st.commit()


## Its faces point outward (clockwise from outside): the far trees are baked without back faces.
static func _cone(st: SurfaceTool, y0: float, y1: float, r0: float, r1: float, sides: int, colour: Color) -> void:
	st.set_color(colour)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var p0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var q0 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		var q1 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(q0)
		if r1 > 0.0:
			st.add_vertex(p1)
			st.add_vertex(q1)
			st.add_vertex(q0)


## One flat card, 1 unit tall; the shader turns it to the camera and cuts out the tree shape.
static func _make_tree_card() -> Mesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.3, 1, 0), Vector3(0.3, 1, 0), Vector3(-0.3, 0, 0), Vector3(0.3, 0, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
