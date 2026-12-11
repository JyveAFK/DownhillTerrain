class_name DownhillTerrainSettings
extends Resource
## The recipe for the endless downhill terrain. Every height comes from world coordinates and
## the seed, so any spot can be worked out on its own, in any order, on any thread.
##
## height = slope + ledges + rises + hills, then pools are cut in, then cell overrides.
##  1. Slope: a steady fall along the downhill direction (tilt_degrees). The heights are pushed
##     down, not rotated, so hills still point straight up and trees stay upright, and hills
##     come out lopsided: gentle on the uphill side, steep on the downhill side.
##     Wander swings the downhill direction slowly from place to place.
##  2. Ledges: in some regions the fall comes in steps: gently tilted shelves and steep drops.
##  3. Rises: here and there the ground climbs against the slope, then drops away steeply.
##  4. Hills: biome noise says how hilly; detail and ridged noise make the hills.
##  5. Pools: small water on shelves level enough to hold it.
##
## "Above the slope" heights (relief) are what the ground looks like with the tilt taken out;
## the slope itself carries on forever.

@export var seed: int = 1
## Size in metres of the biggest (most distant) terrain cell. Cell overrides use this size too.
@export var cell_size: float = 4096.0

@export_group("Slope")
## How steep the overall downhill trend is, in degrees. 3-15 reads as "always downhill" while
## keeping proper hills; above about 25 the hills need to be much taller to stick up at all.
@export_range(0.0, 35.0, 0.1) var tilt_degrees: float = 10.0
## Which way is downhill, in degrees: 0 = towards -Z (Godot's forward), 90 = towards +X.
@export_range(-180.0, 180.0, 0.1) var downhill_heading: float = 0.0
## How far the downhill direction swings from place to place, in degrees (0 = always straight).
## Following the fall line, your path curves like a huge winding valley, but still always goes down.
@export_range(0.0, 40.0, 0.1) var wander_degrees: float = 0.0
## Metres over which the downhill direction swings one way and back.
@export var wander_scale: float = 9000.0

@export_group("Ledges")
## How strongly the fall is broken into shelves and drops (0 = a smooth slope everywhere).
@export_range(0.0, 1.0) var ledge_strength: float = 0.8
## Metres between one drop and the next, measured downhill.
@export var ledge_spacing: float = 700.0
## Share of each step taken by the drop; the rest is shelf. Smaller = steeper, shorter drops.
@export_range(0.05, 0.6) var ledge_drop_share: float = 0.18
## Share of the fall that happens along the shelf (0 = flat shelves, 1 = no ledges).
@export_range(0.0, 0.9) var ledge_shelf_fall: float = 0.25
## Metres the ledge lines wander back and forth, so drops are not straight lines.
@export var ledge_wobble: float = 260.0
## Metres across the regions with ledges and the regions with a smooth slope.
@export var ledge_region_scale: float = 9000.0

@export_group("Rises")
## How common the rises are (ground climbing against the slope, then dropping away). 0 = none.
@export_range(0.0, 1.0) var rise_amount: float = 0.18
## Metres across one area of rises.
@export var rise_area_scale: float = 3200.0
## Metres from the bottom of a rise to its drop, measured downhill.
@export var rise_length: float = 900.0
## How high the rise lifts the ground above the slope, at its edge, in metres.
@export var rise_height: float = 190.0
## Share of each rise taken by the drop on the far side. Smaller = steeper drop.
@export_range(0.05, 0.5) var rise_drop_share: float = 0.14

@export_group("Hills")
## Metres across one hilly or flat region.
@export var biome_scale: float = 14000.0
## Biome noise (0 to 1) -> how hilly the ground is there (0 smooth, 1 full hills).
@export var roughness_curve: Curve
## Metres across one hill.
@export var detail_scale: float = 2200.0
## Height in metres the hills can reach where roughness is 1.
@export var detail_height: float = 420.0
@export_range(1, 8) var detail_octaves: int = 6
## 0 = rolling hills, 1 = sharp ridges.
@export_range(0.0, 1.0) var ridge_amount: float = 0.6

@export_group("Pools")
@export var pools: bool = true
## One possible pool per square of this many metres.
@export var pool_spacing: float = 380.0
## Share of squares that try for a pool (most fail: only level enough shelves keep one).
@export_range(0.0, 1.0) var pool_chance: float = 0.55
@export var pool_radius_min: float = 12.0
@export var pool_radius_max: float = 40.0
## Depth of the water in the middle, in metres.
@export var pool_depth: float = 3.0
## The ground around a pool may rise or fall by at most this many metres; steeper spots get no pool.
@export var pool_max_tilt: float = 5.0

@export_group("Ground")
## Metres across one wet or dry region. Wet ground grows forest, dry ground is plain grass.
@export var moisture_scale: float = 9000.0
## Share of the land with forest (0 none, 1 most of it).
@export_range(0.0, 1.0) var forest_amount: float = 0.45
## Metres across one patch of bare rock (rock also shows on anything steep).
@export var rock_patch_scale: float = 1600.0
## Share of the land with rock patches.
@export_range(0.0, 1.0) var rock_patch_amount: float = 0.2
## How much steeper than the slope the ground has to be before it turns to rock, in degrees.
@export var rock_steepness: float = 18.0
## Height in metres of the rough, broken ground on rock patches.
@export var rock_patch_relief: float = 6.0

@export_group("Snow")
## The snowy-mountain look: snow on the ground instead of grass, rock showing through on the
## steep faces and rock patches, snow-laden trees, and frozen pools (ice) instead of water.
## Off = the usual grass, forest and water.
@export var snowy: bool = false
## With snow on: pools are frozen over. Their bowls are filled up to the water level, so the
## ice is flat ground you can ride across (ice_amount says where). Off = open water as usual.
@export var freeze_pools: bool = true
## With snow on: how much steeper than the slope (degrees) the ground must be before bare
## rock shows through the snow. Lower = more rock.
@export var snow_rock_steepness: float = 24.0
## With snow on: how rough the snow is (0 = mirror, 1 = matt). Higher = less sun glare.
@export_range(0.0, 1.0) var snow_roughness: float = 0.9
## With snow on: how much the snow shines in the sun (specular), and how rough the ice is.
@export_range(0.0, 1.0) var snow_shine: float = 0.22
@export_range(0.0, 1.0) var ice_roughness: float = 0.22

@export_group("Trails")
## Trails through the forest: corridors with no trees that wind down the slope, so there is
## always a way through the woods. Each lane (one per trail_spacing across the slope) holds
## two paths that wind differently, so they split apart and join again as they go down.
@export var trails: bool = false
## Metres across the slope between lanes (one lane = two paths that split and join).
@export var trail_spacing: float = 300.0
## Width of a trail (metres, tree trunk to tree trunk).
@export var trail_width: float = 12.0
## How far a path swings from side to side (metres), and over how far down the slope.
@export var trail_swing: float = 50.0
@export var trail_bend_length: float = 110.0
## 0 = each lane is one path; 1 = its second path winds quite differently, so the two split
## apart and join again often.
@export_range(0.0, 1.0) var trail_split: float = 0.7
## Slow side to side wobble added to both paths (metres), so lanes aren't evenly spaced.
@export var trail_wobble: float = 60.0

@export_group("Course")
## A race course down the mountain (SnowTime's Slalom and Downhill race): a groomed piste
## that winds down the fall line from course_start, with no trees on it and a band of forest
## along each side, a flat run-out after the finish for a village, and a lift line cut
## straight back up to the start. Built in prepare(); see get_course_points().
@export var course: bool = false
## Where the course starts (world x, z).
@export var course_start: Vector2 = Vector2.ZERO
## Metres from the start to the finish, measured along the course.
@export var course_length: float = 1500.0
## Width of the piste (metres, tree to tree).
@export var course_width: float = 40.0
## How far the course swings from side to side (metres) and over how far (metres for one
## swing there and back). 0 = straight down the fall line.
@export var course_swing: float = 30.0
@export var course_swing_length: float = 260.0
## How much of the ledges, rises and small bumps are smoothed away on the piste (0 to 1).
@export_range(0.0, 1.0) var course_groom: float = 0.85
## Metres of forest kept along each side of the piste, whatever the moisture (0 = as the
## mountain grows them), and how thick it is (0 to 1).
@export var course_forest_band: float = 30.0
@export_range(0.0, 1.0) var course_forest_density: float = 0.5
## The flat run-out after the finish: how long and how wide (metres).
@export var course_runout: float = 320.0
@export var course_runout_width: float = 300.0
## The lift: how far beside the piste's widest swing it runs (metres; the sign picks the
## side; 0 = no lift), and the width of the cut through the trees under it.
@export var course_lift_offset: float = 60.0
@export var course_lift_width: float = 12.0
## A flat pad at the start, so a race can wait there before pushing off: metres across its
## flat middle (it eases into the slope over 50 m more). 0 = none.
@export var course_start_flat: float = 24.0
## A second lift from the village, up the other side of the run-out: metres long (0 = none).
@export var course_village_lift: float = 650.0

@export_group("Lifts")
## Chairlifts across the slope all over the mountain (SnowTime builds the pylons and chairs;
## the terrain cuts a clear line through the trees under each). The mountain is split into
## squares lift_spacing metres across, and each square may hold one lift (lift_chance).
@export var lifts: bool = false
@export var lift_spacing: float = 1100.0
@export_range(0.0, 1.0) var lift_chance: float = 0.6
## How long each lift is (metres, picked between these).
@export var lift_length_min: float = 350.0
@export var lift_length_max: float = 700.0
## How far a lift turns from level across the slope (degrees, either way): 0 = straight
## across, 90 = straight up the fall line.
@export_range(0.0, 90.0) var lift_angle: float = 25.0
## Width of the cut through the trees under each lift (metres).
@export var lift_width: float = 12.0

@export_group("Cell overrides")
@export var overrides: Array[DownhillTerrainCellOverride] = []

const _LUT := 256
const _WANDER_WAVES := 3

var _biome := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _moist := FastNoiseLite.new()
var _ledge_region := FastNoiseLite.new()
var _ledge_wobble := FastNoiseLite.new()
var _rise_area := FastNoiseLite.new()
var _rise_wobble := FastNoiseLite.new()
var _rock := FastNoiseLite.new()
var _rock_bumps := FastNoiseLite.new()
var _trail_wobble := FastNoiseLite.new()
var _rough_lut := PackedFloat32Array()
var _cells := {} # Vector2i -> [PackedFloat32Array, width, height, DownhillTerrainCellOverride]
var _prepared := false
var _slope := 0.0 # tan(tilt): metres down per metre along.
var _dir := Vector2(0.0, -1.0) # Downhill direction in (x, z).
# Wander waves: each is Vector4(kx, kz, phase, amplitude), u += amplitude * sin(kx x + kz z + phase).
var _waves: Array[Vector4] = []
var _pool_cache := {} # Vector2i -> pool info (see _pool_info)
# The course (see the Course group): points every _COURSE_STEP metres from the start through
# the finish and the run-out, a grid of which segments are near each square, and its bounds.
const _COURSE_STEP := 8.0
const _COURSE_GRID := 32.0
var _course_pts := PackedVector2Array()
var _course_grid := {} # Vector2i -> PackedInt32Array of segment indices
var _course_box := Rect2()
var _course_finish := 0 # Index of the finish point.
var _course_live := false # False while the course itself is being worked out.
var _runout_from := Vector2.ZERO
var _runout_dir := Vector2.ZERO
var _runout_level := 0.0
var _lift_a := Vector2.ZERO # Bottom (by the village) and top (by the start) of the lift.
var _lift_b := Vector2.ZERO
var _lift_c := Vector2.ZERO # Bottom (by the village) and top of the second, village lift.
var _lift_d := Vector2.ZERO
var _start_level := 0.0
var _start_dir := Vector2(0.0, -1.0)
var _lift_cache := {} # Vector2i -> PackedVector2Array (the lift in that square, or empty)
var _lift_mutex := Mutex.new()
var _pool_mutex := Mutex.new()


## Fills in any missing curves with sensible defaults.
func ensure_defaults() -> void:
	if roughness_curve == null:
		roughness_curve = _curve([[0.0, 0.08], [0.35, 0.15], [0.55, 0.45], [0.75, 0.8], [1.0, 1.0]], 0.0, 1.0)


static func _curve(points: Array, low: float, high: float) -> Curve:
	var c := Curve.new()
	c.min_value = low
	c.max_value = high
	for p in points:
		c.add_point(Vector2(p[0], p[1]))
	return c


## Call once on the main thread before any height queries. Bakes the curves and height maps
## into plain arrays so worker threads can read them safely. Await it: noise textures may
## still be generating.
func prepare() -> void:
	ensure_defaults()
	_setup(_biome, 0, 1.0 / biome_scale, 3, FastNoiseLite.FRACTAL_FBM)
	_setup(_detail, 1, 1.0 / detail_scale, detail_octaves, FastNoiseLite.FRACTAL_FBM)
	_setup(_ridge, 2, 1.0 / (detail_scale * 1.7), maxi(detail_octaves - 1, 1), FastNoiseLite.FRACTAL_RIDGED)
	_setup(_moist, 5, 1.0 / moisture_scale, 3, FastNoiseLite.FRACTAL_FBM)
	_setup(_ledge_region, 6, 1.0 / ledge_region_scale, 2, FastNoiseLite.FRACTAL_FBM)
	_setup(_ledge_wobble, 7, 1.0 / maxf(ledge_spacing * 2.6, 1.0), 2, FastNoiseLite.FRACTAL_FBM)
	_setup(_rise_area, 8, 1.0 / rise_area_scale, 2, FastNoiseLite.FRACTAL_FBM)
	_setup(_rise_wobble, 9, 1.0 / maxf(rise_length * 2.2, 1.0), 2, FastNoiseLite.FRACTAL_FBM)
	_setup(_rock, 10, 1.0 / rock_patch_scale, 3, FastNoiseLite.FRACTAL_FBM)
	_setup(_rock_bumps, 11, 1.0 / 40.0, 3, FastNoiseLite.FRACTAL_RIDGED)
	_setup(_trail_wobble, 12, 1.0 / maxf(trail_bend_length * 3.0, 1.0), 2, FastNoiseLite.FRACTAL_FBM)
	_rough_lut = _bake(roughness_curve)
	_slope = tan(deg_to_rad(tilt_degrees))
	var heading := deg_to_rad(downhill_heading)
	_dir = Vector2(sin(heading), -cos(heading))
	_make_waves()
	_pool_cache.clear()
	_lift_cache.clear()
	_make_course()
	_cells.clear()
	for o in overrides:
		if o == null or o.height_map == null:
			continue
		var image := o.height_map.get_image()
		if image == null: # A NoiseTexture2D that is still generating.
			await o.height_map.changed
			image = o.height_map.get_image()
		if image == null:
			push_warning("DownhillTerrain: override at %s has no readable image, skipped." % o.cell)
			continue
		if image.is_compressed():
			image.decompress()
		var w := image.get_width()
		var h := image.get_height()
		var data := PackedFloat32Array()
		data.resize(w * h)
		for y in h:
			for x in w:
				data[y * w + x] = image.get_pixel(x, y).r
		_cells[o.cell] = [data, w, h, o]
		print("[DownhillTerrain] override cell %s ready (%dx%d height map)" % [o.cell, w, h])
	_prepared = true


func _setup(n: FastNoiseLite, offset: int, frequency: float, octaves: int, fractal: int) -> void:
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed * 31 + offset * 1013
	n.frequency = frequency
	n.fractal_type = fractal
	n.fractal_octaves = octaves


func _bake(c: Curve) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(_LUT)
	for i in _LUT:
		a[i] = c.sample(float(i) / float(_LUT - 1))
	return a


static func _lut(a: PackedFloat32Array, t: float) -> float:
	var f := clampf(t, 0.0, 1.0) * float(_LUT - 1)
	var i := int(f)
	if i >= _LUT - 1:
		return a[_LUT - 1]
	return lerpf(a[i], a[i + 1], f - float(i))


## The wander: three slow sine waves added to the distance along the slope. Their directions
## sit well across the slope, so mostly they turn the fall line rather than speed it up, and
## their sizes are set so the direction swings by up to wander_degrees.
## Plain sines (not noise) so the cloud shader can follow exactly the same slope.
func _make_waves() -> void:
	_waves.clear()
	if wander_degrees <= 0.0:
		return
	var angles := [62.0, -71.0, 78.0]
	var lengths := [1.0, 1.618, 2.618]
	var weights := [0.5, 0.3, 0.2]
	var across := 0.0
	for i in _WANDER_WAVES:
		across += weights[i] * absf(sin(deg_to_rad(angles[i])))
	var turn := tan(deg_to_rad(wander_degrees))
	for i in _WANDER_WAVES:
		var a: float = deg_to_rad(angles[i])
		var d := Vector2(_dir.x * cos(a) - _dir.y * sin(a), _dir.x * sin(a) + _dir.y * cos(a))
		var k: float = TAU / (wander_scale * lengths[i])
		var gradient: float = turn * weights[i] / across # Steepness of this wave's sine.
		var phase := TAU * _hash01(seed, i, 77)
		_waves.append(Vector4(d.x * k, d.y * k, phase, gradient / k))


# ---------------------------------------------------------------- the slope

## Metres travelled downhill from the origin (bent by the wander). The slope is -tan(tilt) x this.
func along(x: float, z: float) -> float:
	var u := x * _dir.x + z * _dir.y
	for w in _waves:
		u += w.w * sin(w.x * x + w.y * z + w.z)
	return u


## The smooth downhill trend at a point: where the ground would be with no ledges or hills.
func trend(x: float, z: float) -> float:
	return -_slope * along(x, z)


## The downhill direction at a point, as a unit Vector2(x, z) (it varies with wander).
func downhill_direction(x: float, z: float) -> Vector2:
	var g := _dir
	for w in _waves:
		g += Vector2(w.x, w.y) * (w.w * cos(w.x * x + w.y * z + w.z))
	return g.normalized()


## tan(tilt): metres down per metre along the slope.
func get_slope() -> float:
	return _slope


## The wander waves for shaders that need the same slope (Vector4(kx, kz, phase, amplitude)).
func get_waves() -> Array[Vector4]:
	return _waves


# ---------------------------------------------------------------- heights

## 0 = dry (grass), 1 = wet (forest). Safe on any thread after prepare().
func moisture(x: float, z: float) -> float:
	return clampf(_moist.get_noise_2d(x, z) * 0.9 + 0.5, 0.0, 1.0)


## 0 to 1: bare rock patches (steep ground is rock as well; the cell builder adds that).
func rock_patch(x: float, z: float) -> float:
	if rock_patch_amount <= 0.0:
		return 0.0
	var r := _rock.get_noise_2d(x, z) * 0.9 + 0.5
	var start := 1.0 - rock_patch_amount * 0.6
	return smoothstep(start, start + 0.08, r)


## Ground height in metres at a world position. Safe on any thread after prepare().
func height(x: float, z: float) -> float:
	var u := along(x, z)
	var groom := 0.0
	var runout := 0.0
	if _course_live:
		var d := course_distance(x, z)
		groom = course_groom * (1.0 - smoothstep(course_width * 0.5, course_width * 0.5 + 30.0, d))
		runout = _runout_weight(x, z)
	var h := _ground(x, z, u, groom)
	if runout > 0.0:
		h = lerpf(h, _runout_height(x, z), runout)
		return h # no pools on the run-out
	if _course_live and course_start_flat > 0.0:
		var half := course_start_flat * 0.5
		var rel := Vector2(x, z) - _course_pts[0]
		var pad := 1.0 - smoothstep(half, half + 50.0, rel.length())
		if pad > 0.0:
			# Level to the pad's downhill edge (cut into the slope there), then on down at the
			# mountain's slope, so it runs off the pad without a lip.
			var t := rel.dot(_start_dir)
			return lerpf(h, _start_level - _slope * maxf(t - half, 0.0), pad)
	if groom > 0.0:
		return h # nor on the piste
	if pools and pool_chance > 0.0:
		var p := _pool_at(x, z)
		if not p.is_empty():
			h = _cut_pool(h, x, z, p)
			if is_frozen():
				h = maxf(h, p.level) # Frozen: the bowl is filled with ice, flat at the water level.
	return h


## Metres from a world position to the middle of the nearest trail (INF with trails off).
## Down the slope it follows `along`, so the trails bend with the wander. Safe on any thread
## after prepare().
func trail_distance(x: float, z: float) -> float:
	if not trails or trail_spacing <= 0.0:
		return INF
	var u := along(x, z)
	var v := x * -_dir.y + z * _dir.x + _trail_wobble.get_noise_2d(x, z) * trail_wobble # across the slope
	var lane := floori(v / trail_spacing)
	var best := INF
	for k in range(lane - 1, lane + 2):
		var mid := (float(k) + 0.5) * trail_spacing
		var a := _hash01(k, 0, 701) * TAU
		var b := _hash01(k, 0, 702) * TAU
		var len_a := trail_bend_length * lerpf(0.8, 1.25, _hash01(k, 0, 703))
		var len_b := trail_bend_length * lerpf(0.55, 0.9, _hash01(k, 0, 704))
		var path_a := mid + trail_swing * sin(u / len_a + a)
		# The second path: the same lane, winding to a different beat, so it crosses the first
		# (a join) and swings away from it again (a split). With no split it is the first path.
		var path_b := mid + trail_swing * lerpf(sin(u / len_a + a), sin(u / len_b + b), trail_split)
		best = minf(best, minf(absf(v - path_a), absf(v - path_b)))
	return best


## True where a trail runs (no trees there).
func on_trail(x: float, z: float) -> bool:
	return trails and trail_distance(x, z) < trail_width * 0.5


## True when pools are frozen over (snowy, with freeze_pools on).
func is_frozen() -> bool:
	return snowy and freeze_pools and pools and pool_chance > 0.0


## 0 to 1: how much of the ground here is ice (frozen pools; 0 when not frozen). Eases from 1
## to 0 just past the shore. Safe on any thread after prepare().
func ice_amount(x: float, z: float) -> float:
	if not is_frozen():
		return 0.0
	var p := _pool_at(x, z)
	if p.is_empty():
		return 0.0
	var dx: float = x - p.x
	var dz: float = z - p.z
	var d := sqrt(dx * dx + dz * dz)
	var angle := atan2(dz, dx)
	var shore: float = p.radius * 0.78 * (1.0 + 0.14 * sin(3.0 * angle + p.wave_a) + 0.08 * sin(5.0 * angle + p.wave_b))
	return 1.0 - smoothstep(shore + 0.8, shore + 2.0, d) # The ice fills the shallow ring just past the shore too.


## Height above the smooth slope (the ground with the tilt taken out).
func relief(x: float, z: float) -> float:
	return height(x, z) + _slope * along(x, z)


## The water surface over a point, or -INF where there is no pool.
func water_level(x: float, z: float) -> float:
	if not pools or pool_chance <= 0.0:
		return -INF
	var p := _pool_at(x, z)
	if p.is_empty():
		return -INF
	var dx: float = x - p.x
	var dz: float = z - p.z
	return p.level if dx * dx + dz * dz <= p.radius * p.radius else -INF


## Pools whose middle is inside the square (x0, z0, size): Array of {x, z, radius, level}.
func pools_in(x0: float, z0: float, size: float) -> Array:
	var out := []
	if not pools or pool_chance <= 0.0:
		return out
	var g := pool_spacing
	for gz in range(floori(z0 / g), floori((z0 + size) / g) + 1):
		for gx in range(floori(x0 / g), floori((x0 + size) / g) + 1):
			var p := _pool_info(gx, gz)
			if p.is_empty() or p.x < x0 or p.x >= x0 + size or p.z < z0 or p.z >= z0 + size:
				continue
			out.append(p)
	return out


## `groom` (0 to 1) smooths away the ledges, rises and small bumps (the course's piste).
func _ground(x: float, z: float, u: float, groom := 0.0) -> float:
	var h := -_slope * u
	var keep := 1.0 - groom
	# Ledges: the fall comes in steps. f runs 0 to 1 across one step; along the shelf the
	# ground falls ledge_shelf_fall of the step, then the rest in the drop (eased at both ends).
	# Only the difference from the smooth slope is added, so the average fall is unchanged.
	if ledge_strength > 0.0 and ledge_spacing > 0.0:
		var region := smoothstep(0.35, 0.6, _ledge_region.get_noise_2d(x, z) * 0.9 + 0.5) * ledge_strength
		if region > 0.0:
			var t := (u + _ledge_wobble.get_noise_2d(x, z) * ledge_wobble) / ledge_spacing
			var f := t - floorf(t)
			var drop := 1.0 - ledge_drop_share
			var s := clampf((f - drop) / ledge_drop_share, 0.0, 1.0)
			var g := ledge_shelf_fall * f + (1.0 - ledge_shelf_fall) * s * s * s * (s * (s * 6.0 - 15.0) + 10.0)
			h -= region * _slope * ledge_spacing * (g - f) * keep
	# Rises: inside rise areas, the ground climbs slowly against the slope, then drops steeply.
	if rise_amount > 0.0 and rise_length > 0.0:
		var area := _rise_area.get_noise_2d(x, z) * 0.9 + 0.5
		var start := 1.0 - rise_amount * 0.5
		var strength := smoothstep(start, start + 0.12, area)
		if strength > 0.0:
			var t := (u + _rise_wobble.get_noise_2d(x, z) * rise_length * 0.35) / rise_length
			var f := t - floorf(t)
			var climb := 1.0 - rise_drop_share
			var lift: float
			if f < climb:
				var c := f / climb
				lift = c * c * (3.0 - 2.0 * c) * 0.35 + c * 0.65 # Climbs most of the way, steadily.
			else:
				var d := (f - climb) / rise_drop_share
				lift = 1.0 - d * d * (3.0 - 2.0 * d)
			h += strength * rise_height * lift * keep
	# Hills.
	var b := _biome.get_noise_2d(x, z) * 0.9 + 0.5
	var rough := _lut(_rough_lut, b)
	var d := _detail.get_noise_2d(x, z)
	var r := _ridge.get_noise_2d(x, z) * 0.5 + 0.5
	var hills := rough * detail_height * (d * 0.5 + ridge_amount * (r * r - 0.3)) + d * 10.0 * keep
	# Rock patches: rough, broken ground.
	if rock_patch_relief > 0.0:
		var patch := rock_patch(x, z)
		if patch > 0.0:
			hills += patch * rock_patch_relief * (_rock_bumps.get_noise_2d(x, z) * 0.5 + 0.5) * keep
	if not _cells.is_empty():
		hills = _override(x, z, hills)
	return h + hills


func _override(x: float, z: float, hills: float) -> float:
	var cx := floori(x / cell_size)
	var cz := floori(z / cell_size)
	var entry = _cells.get(Vector2i(cx, cz))
	if entry == null:
		return hills
	var o: DownhillTerrainCellOverride = entry[3]
	var u := x / cell_size - float(cx)
	var v := z / cell_size - float(cz)
	var edge := minf(minf(u, 1.0 - u), minf(v, 1.0 - v)) / o.blend_margin
	var weight := smoothstep(0.0, 1.0, edge)
	var mapped := o.base_height + o.height_scale * _bilinear(entry[0], entry[1], entry[2], u, v)
	if o.mode == DownhillTerrainCellOverride.Mode.ADD:
		return hills + mapped * weight
	return lerpf(hills, mapped, weight)


# ---------------------------------------------------------------- pools
#
# One possible pool per pool_spacing square, its middle placed by hash so that the pool and
# its blend ring stay inside that square (so any point only ever checks one pool). The ground
# is sampled round the rim: the water sits just under the lowest point, and the pool is only
# kept if the rim is level enough (pool_max_tilt), which in practice means shelves and flat
# hollows. Inside, a bowl is cut below the water; just outside, higher ground is eased down
# to the water so the uphill side has a bank, not a wall.

func _pool_at(x: float, z: float) -> Dictionary:
	var g := pool_spacing
	var gx := floori(x / g)
	var gz := floori(z / g)
	if _hash01(gx, gz, 501) >= pool_chance:
		return {}
	var c := _pool_spot(gx, gz)
	var dx := x - c.x
	var dz := z - c.y
	var reach := c.z * 1.8 + 6.0
	if dx * dx + dz * dz > reach * reach:
		return {}
	return _pool_info(gx, gz)


## Vector3(middle x, middle z, radius) of the possible pool in a square.
func _pool_spot(gx: int, gz: int) -> Vector3:
	var g := pool_spacing
	var radius := lerpf(pool_radius_min, pool_radius_max, _hash01(gx, gz, 502))
	radius = minf(radius, (g * 0.5 - 8.0) / 1.8)
	var reach := radius * 1.8 + 6.0
	var px := lerpf(reach, g - reach, _hash01(gx, gz, 503))
	var pz := lerpf(reach, g - reach, _hash01(gx, gz, 504))
	return Vector3(float(gx) * g + px, float(gz) * g + pz, radius)


func _pool_info(gx: int, gz: int) -> Dictionary:
	if _hash01(gx, gz, 501) >= pool_chance:
		return {}
	var key := Vector2i(gx, gz)
	_pool_mutex.lock()
	var cached = _pool_cache.get(key)
	_pool_mutex.unlock()
	if cached != null:
		return cached
	var c := _pool_spot(gx, gz)
	var low := INF
	var high := -INF
	for i in 12:
		var a := TAU * float(i) / 12.0
		var sx := c.x + cos(a) * c.z
		var sz := c.y + sin(a) * c.z
		var h := _ground(sx, sz, along(sx, sz))
		low = minf(low, h)
		high = maxf(high, h)
	var middle := _ground(c.x, c.y, along(c.x, c.y))
	var info := {}
	if high - low <= pool_max_tilt and middle > low - pool_depth * 2.5:
		# The shore wobbles (two slow waves round the edge) and always stays inside radius, so
		# the flat water disc ends under the bank, never in the open.
		info = {"x": c.x, "z": c.y, "radius": c.z, "level": low - 0.35,
				"wave_a": TAU * _hash01(gx, gz, 505), "wave_b": TAU * _hash01(gx, gz, 506)}
	_pool_mutex.lock()
	if _pool_cache.size() > 20000:
		_pool_cache.clear()
	_pool_cache[key] = info
	_pool_mutex.unlock()
	return info


func _cut_pool(h: float, x: float, z: float, p: Dictionary) -> float:
	var dx: float = x - p.x
	var dz: float = z - p.z
	var d := sqrt(dx * dx + dz * dz)
	var radius: float = p.radius
	var level: float = p.level
	var angle := atan2(dz, dx)
	var shore := radius * 0.78 * (1.0 + 0.14 * sin(3.0 * angle + p.wave_a) + 0.08 * sin(5.0 * angle + p.wave_b))
	if d < shore:
		var k := d / shore
		return minf(h, level - pool_depth * (1.0 - k * k) - 0.25)
	# The bank: from just under the water at the shore, rising gently, then easing into the
	# ground. Higher ground (the uphill side) is cut down to it; lower ground is left alone.
	var bank := radius * 0.8 + 6.0
	var t := clampf((d - shore) / bank, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var beach := level - 0.25 + (d - shore) * 0.15
	return minf(h, lerpf(beach, h, t))


# ---------------------------------------------------------------- the course

## Works out the course: down the fall line from course_start, swinging from side to side,
## then the run-out, the lift and the lookup grid.
func _make_course() -> void:
	_course_live = false
	_course_pts = PackedVector2Array()
	_course_grid.clear()
	if not course or course_length <= 0.0:
		return
	var a := TAU * _hash01(seed, 3, 901)
	var b := TAU * _hash01(seed, 3, 902)
	var swing_len := maxf(course_swing_length, 20.0)
	# The fall line from the start, then each point pushed sideways by the swing (eased in
	# over the first stretch so the start is straight).
	var base := course_start
	var total := course_length + course_runout
	var count := int(ceil(total / _COURSE_STEP)) + 1
	_course_finish = int(round(course_length / _COURSE_STEP))
	var last_dir := Vector2.ZERO
	for i in count:
		var s := float(i) * _COURSE_STEP
		var d := downhill_direction(base.x, base.y)
		if i > _course_finish:
			d = last_dir # the run-out goes straight on
		last_dir = d
		var side := Vector2(-d.y, d.x)
		var ease := smoothstep(0.0, 120.0, s) * (1.0 - smoothstep(course_length - 140.0, course_length - 20.0, s))
		var swing := course_swing * ease * (0.7 * sin(TAU * s / swing_len + a) + 0.3 * sin(TAU * s / (swing_len * 0.47) + b))
		_course_pts.append(base + side * swing)
		base += d * _COURSE_STEP
	# Run-out and lift.
	_runout_from = _course_pts[_course_finish]
	_runout_dir = (_course_pts[count - 1] - _runout_from).normalized()
	# The lift runs straight, parallel to the line from the start to the finish, far enough
	# to the side that it never crosses the winding piste.
	var bottom := _runout_from + _runout_dir * course_runout * 0.35
	var line_dir := (bottom - _course_pts[0]).normalized()
	var line_side := Vector2(-line_dir.y, line_dir.x) * signf(course_lift_offset if course_lift_offset != 0.0 else 1.0)
	var furthest := 0.0
	for i in _course_finish + 1:
		furthest = maxf(furthest, (_course_pts[i] - _course_pts[0]).dot(line_side))
	var off := furthest + course_width * 0.5 + absf(course_lift_offset)
	_lift_a = bottom + line_side * off
	_lift_b = _course_pts[0] - line_dir * 30.0 + line_side * off
	# The village lift: from the other side of the run-out, up and a little away from the piste.
	var up := -_runout_dir
	var other := -line_side
	_lift_c = _runout_from + _runout_dir * course_runout * 0.2 + other * (course_runout_width * 0.5 - 30.0)
	_lift_d = _lift_c + (up + other * 0.3).normalized() * course_village_lift
	# The grid: each segment goes in every square it might be the nearest piste for.
	var pad := course_width * 0.5 + 34.0 + course_forest_band
	_course_box = Rect2(_course_pts[0], Vector2.ZERO)
	for i in count - 1:
		var p := _course_pts[i]
		var q := _course_pts[i + 1]
		_course_box = _course_box.expand(p).expand(q)
		for gz in range(floori((minf(p.y, q.y) - pad) / _COURSE_GRID), floori((maxf(p.y, q.y) + pad) / _COURSE_GRID) + 1):
			for gx in range(floori((minf(p.x, q.x) - pad) / _COURSE_GRID), floori((maxf(p.x, q.x) + pad) / _COURSE_GRID) + 1):
				var key := Vector2i(gx, gz)
				var list: PackedInt32Array = _course_grid.get(key, PackedInt32Array())
				list.append(i)
				_course_grid[key] = list
	_course_box = _course_box.grow(pad)
	# The run-out's level: the ground at the finish (groomed), before the run-out exists.
	_course_live = true
	_runout_level = _ground(_runout_from.x, _runout_from.y, along(_runout_from.x, _runout_from.y), course_groom)
	_start_dir = downhill_direction(_course_pts[0].x, _course_pts[0].y)
	var edge := _course_pts[0] + _start_dir * course_start_flat * 0.5
	_start_level = _ground(edge.x, edge.y, along(edge.x, edge.y), course_groom)
	print("[DownhillTerrain] course: %.0f m with a %.0f m run-out, %d points, lift %.0f m" % [
		course_length, course_runout, _course_pts.size(), _lift_a.distance_to(_lift_b) if course_lift_offset != 0.0 else 0.0])


## Metres from a world position to the middle of the course's piste (INF far from it, or
## with no course). Safe on any thread after prepare().
func course_distance(x: float, z: float) -> float:
	if not _course_live or not _course_box.has_point(Vector2(x, z)):
		return INF
	var list: PackedInt32Array = _course_grid.get(Vector2i(floori(x / _COURSE_GRID), floori(z / _COURSE_GRID)), PackedInt32Array())
	var best := INF
	var p := Vector2(x, z)
	for i in list:
		best = minf(best, _segment_distance(p, _course_pts[i], _course_pts[i + 1]))
	return best


## Metres from a world position to the middle of the cut under the course's lifts (INF with
## none). The lifts across the mountain (the Lifts group) are in lift_clear().
func lift_distance(x: float, z: float) -> float:
	if not _course_live:
		return INF
	var p := Vector2(x, z)
	var best := INF
	if course_lift_offset != 0.0:
		best = _segment_distance(p, _lift_a, _lift_b)
	if course_village_lift > 0.0:
		best = minf(best, _segment_distance(p, _lift_c, _lift_d))
	return best


## True under a lift across the mountain (the Lifts group), where the trees are cut.
func lift_clear(x: float, z: float) -> bool:
	if not lifts or lift_spacing <= 0.0:
		return false
	var gx := floori(x / lift_spacing)
	var gz := floori(z / lift_spacing)
	var p := Vector2(x, z)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var ends := lift_in(Vector2i(gx + dx, gz + dz))
			if ends.size() == 2 and _segment_distance(p, ends[0], ends[1]) < lift_width * 0.5:
				return true
	return false


## True where trees are kept off: trails, the course (piste, run-out, its lifts) and the cuts
## under the lifts across the mountain.
func keep_clear(x: float, z: float) -> bool:
	return on_trail(x, z) or (course and course_clear(x, z)) or lift_clear(x, z)


## The lift across the mountain in one square of the Lifts grid: [bottom, top] (world x, z),
## or empty for none. Safe on any thread after prepare().
func lift_in(g: Vector2i) -> PackedVector2Array:
	_lift_mutex.lock()
	var cached = _lift_cache.get(g)
	_lift_mutex.unlock()
	if cached != null:
		return cached
	var ends := PackedVector2Array()
	var sx := g.x * 7 + seed * 131
	if _hash01(sx, g.y, 1201) < lift_chance:
		var centre := (Vector2(g) + Vector2(0.25 + 0.5 * _hash01(sx, g.y, 1202), 0.25 + 0.5 * _hash01(sx, g.y, 1203))) * lift_spacing
		var d := downhill_direction(centre.x, centre.y)
		var dir := Vector2(-d.y, d.x).rotated(deg_to_rad(lift_angle) * (2.0 * _hash01(sx, g.y, 1204) - 1.0))
		var half := lerpf(lift_length_min, lift_length_max, _hash01(sx, g.y, 1205)) * 0.5
		var a := centre - dir * half
		var b := centre + dir * half
		if trend(a.x, a.y) > trend(b.x, b.y):
			var t := a
			a = b
			b = t
		# Not through a course's start or its village.
		var clash := false
		if _course_live:
			for q: Vector2 in [a, centre, b]:
				if _runout_weight(q.x, q.y) > 0.0 or q.distance_to(_course_pts[0]) < 150.0:
					clash = true
		if not clash:
			ends = PackedVector2Array([a, b])
	_lift_mutex.lock()
	_lift_cache[g] = ends
	_lift_mutex.unlock()
	return ends


## Every lift near a world position: an Array of {key, a (bottom), b (top)}, the course's lifts
## first. For a game that builds the pylons and chairs.
func lifts_near(x: float, z: float, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p := Vector2(x, z)
	if _course_live:
		if course_lift_offset != 0.0 and _segment_distance(p, _lift_a, _lift_b) < radius:
			out.append({"key": "course", "a": _lift_a, "b": _lift_b})
		if course_village_lift > 0.0 and _segment_distance(p, _lift_c, _lift_d) < radius:
			out.append({"key": "village", "a": _lift_c, "b": _lift_d})
	if lifts and lift_spacing > 0.0:
		var r := int(ceil(radius / lift_spacing)) + 1
		var gx := floori(x / lift_spacing)
		var gz := floori(z / lift_spacing)
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var g := Vector2i(gx + dx, gz + dz)
				var ends := lift_in(g)
				if ends.size() == 2 and _segment_distance(p, ends[0], ends[1]) < radius:
					out.append({"key": "%d,%d" % [g.x, g.y], "a": ends[0], "b": ends[1]})
	return out


## True where the course keeps the ground clear of trees (the piste, the run-out, the lift).
func course_clear(x: float, z: float) -> bool:
	if not _course_live:
		return false
	if course_distance(x, z) < course_width * 0.5 + 3.0:
		return true
	if lift_distance(x, z) < course_lift_width * 0.5:
		return true
	return _runout_weight(x, z) > 0.3


## 0 to 1: how much forest the course wants at a world position (the bands along its sides).
func course_forest(x: float, z: float) -> float:
	if not _course_live or course_forest_band <= 0.0:
		return 0.0
	var d := course_distance(x, z) - course_width * 0.5 - 3.0
	if d < 0.0 or d > course_forest_band:
		return 0.0
	return course_forest_density * (1.0 - smoothstep(course_forest_band * 0.7, course_forest_band, d))


## The course's points (world x, z), every 8 m from the start through the run-out.
func get_course_points() -> PackedVector2Array:
	return _course_pts


## Index in get_course_points() of the finish line.
func get_course_finish_index() -> int:
	return _course_finish


## The lift's bottom (by the run-out) and top (by the start), world x, z.
func get_lift_ends() -> PackedVector2Array:
	return PackedVector2Array([_lift_a, _lift_b]) if _course_live and course_lift_offset != 0.0 else PackedVector2Array()


## The middle of the run-out's flat (world x, z) and the way it runs (on from the finish).
func get_runout() -> Array:
	return [_runout_from, _runout_dir] if _course_live else []


## How much a position is on the run-out (0 to 1): from a little before the finish to its end,
## across its width, eased at every edge.
func _runout_weight(x: float, z: float) -> float:
	if course_runout <= 0.0:
		return 0.0
	var rel := Vector2(x, z) - _runout_from
	var t := rel.dot(_runout_dir)
	if t < -160.0 or t > course_runout + 260.0:
		return 0.0
	var q := absf(rel.dot(Vector2(-_runout_dir.y, _runout_dir.x)))
	var w := smoothstep(-160.0, 0.0, t) * (1.0 - smoothstep(course_runout, course_runout + 260.0, t))
	return w * (1.0 - smoothstep(course_runout_width * 0.5, course_runout_width * 0.5 + 200.0, q))


## The run-out's ground: level after the finish (falling a little), and before it a gentler
## slope than the mountain's, so the last stretch eases out onto the flat.
func _runout_height(x: float, z: float) -> float:
	var t := (Vector2(x, z) - _runout_from).dot(_runout_dir)
	if t < 0.0:
		return _runout_level - t * _slope * 0.6
	return _runout_level - t * 0.03


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _hash01(x: int, y: int, salt: int) -> float:
	var h := (x * 374761393 + y * 668265263 + salt * 1442695041) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


static func _bilinear(data: PackedFloat32Array, w: int, h: int, u: float, v: float) -> float:
	var fx := clampf(u, 0.0, 1.0) * float(w - 1)
	var fy := clampf(v, 0.0, 1.0) * float(h - 1)
	var x0 := int(fx)
	var y0 := int(fy)
	var x1 := mini(x0 + 1, w - 1)
	var y1 := mini(y0 + 1, h - 1)
	var tx := fx - float(x0)
	var ty := fy - float(y0)
	var top := lerpf(data[y0 * w + x0], data[y0 * w + x1], tx)
	var bottom := lerpf(data[y1 * w + x0], data[y1 * w + x1], tx)
	return lerpf(top, bottom, ty)
