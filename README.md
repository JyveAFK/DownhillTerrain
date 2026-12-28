# DownhillTerrain

Endless height-based terrain for Godot 4 that always runs downhill. Hills still point straight
up and trees stay upright; only the overall trend is tilted, so hills come out lopsided
(gentle on the uphill side, steep on the downhill side). On the slope there are shelves and
drops, occasional rises that climb and then fall away, grass, rock, forest and small pools.
Clouds are volumetric and follow the slope down.

Forked from NoisyTerrain (its own copy of every file, but the tree impostor classes have the same
names, so the two addons can't sit in one project yet). The clouds are a
modified copy of WebSDFCloud (MIT, see `addons/downhill_terrain/clouds/LICENSE`).

Open the project and run `demo/demo.tscn`. Made for Godot 4.8, tested with software
rendering, mostly in Forward+; Compatibility was checked with a couple of views (terrain,
pools, trees, haze, clouds). Everything is GDScript and shaders.

**Demo keys:** right mouse (or Tab) to look, WASD to fly, Q/E down/up, Shift for speed, mouse
wheel to change speed. **F** = autopilot down the fall line (follows the downhill direction at
a height above the land, so you can watch it go downhill forever). **B** = drop a boulder ahead
(balls roll, blocks slide).

## The pieces

| Node / resource | What it does |
| --- | --- |
| `DownhillTerrain` | Streams the ground in cells around a target, on worker threads. Trees, pool water, collision, floating origin (sideways and vertical). |
| `DownhillTerrainSettings` | The recipe: slope, wander, ledges, rises, hills, pools, ground cover, cell overrides. |
| `DownhillTerrainCellOverride` | Drops a height-map texture (or its own unique noise) into one cell, on the slope. |
| `DownhillTerrainAtmosphere` | Gives the clouds the slope, passes on origin shifts, keeps the depth haze below the slope, matches fog and sky. |
| `DownhillCloudRenderer` | The volumetric clouds (WebSDFCloud copy), tilted to follow the slope. |

## The slope (`DownhillTerrainSettings`)

height = slope + ledges + rises + hills, then pools are cut in, then cell overrides.

- **Slope:** `tilt_degrees` (default 10, up to 35). The heights are pushed down, not rotated.
  About 3 to 15 degrees reads as "always downhill" with proper hills; above about 25 the hills
  need to be much taller (`detail_height`) to stick up at all, because a hill only rises if
  its sides are steeper than the tilt.
- **Direction:** `downhill_heading` (0 = towards -Z, Godot's forward; 90 = towards +X).
- **Wander:** `wander_degrees` (default 0 = straight) swings the downhill direction from place
  to place by up to that angle, over `wander_scale` metres. Follow the fall line and your path
  curves like a huge winding valley but always goes down (checked: 40 km along the fall line
  at 30 degrees of wander, heading swings between +15 and -31 degrees, every step down).
  It is made of three slow sine waves, so the clouds can follow exactly the same slope.
- **Ledges:** in some regions (`ledge_region_scale`) the fall comes in steps, `ledge_spacing`
  apart: tilted shelves (`ledge_shelf_fall` of each step's fall) and steep drops
  (`ledge_drop_share` of each step's length). `ledge_wobble` bends the drop lines;
  `ledge_strength` 0 turns ledges off. The average fall is unchanged.
- **Rises:** `rise_amount` (default 0.18) sets how common they are. In a rise the ground climbs
  against the slope for `rise_length`, by up to `rise_height`, then drops away steeply on the far side.
- **Hills:** biome noise through `roughness_curve` says how hilly; detail and ridged noise
  make the hills (`detail_scale`, `detail_height`, `ridge_amount`).
- **Pools:** one possible pool per `pool_spacing` square. The ground round its rim is sampled;
  the pool is only kept if the rim is level enough (`pool_max_tilt`), which means shelves and
  flat hollows, so there is not much water. A bowl is cut below the water, the shore is
  irregular, and the uphill side gets a bank.
- **Ground:** grass (dry to lush by moisture), forest where it is wet (`forest_amount`), rock
  on rock patches (`rock_patch_amount`, rough broken ground) and on anything more than
  `rock_steepness` degrees steeper than the slope (the ledge drops and rise faces). No beaches
  or tree line: nothing depends on how high the ground is. For snow, see *Snowy mountain*.

## Snowy mountain (`snowy`)

Tick `snowy` in the settings' Snow group for a snowy mountain instead of grass:

- **Snow** everywhere the grass would be: fresh powder where it is wet (where the forest
  grows), wind-packed and a little bluer where it is dry, soft drifts close up, and a few
  glints in the sun.
- **Rock** shows through on ground more than `snow_rock_steepness` (24) degrees steeper than
  the slope, and on rock patches, with snow caught on the parts that face up.
- **Sun glare:** `snow_roughness` (0.9, higher is more matt), `snow_shine` (0.22, the
  specular) and `ice_roughness` (0.22). Raise the roughness if the sun glares off the snow.
- **Snow-laden trees:** the built-in conifer gets three tiers, each with a white cap over
  dark needles. The ground under the forest is shaded snow (`snow_forest_floor_color` on the
  node). Your own `tree_mesh` is used as it is.
- **Ice instead of pools:** with `freeze_pools` (on), each pool's bowl is filled to the water
  level, so the ice is flat ground you can walk, slide or ride across, drawn glassy
  blue-grey with frost streaks. There is no water mesh. Trees still keep off it.
  `get_ice(x, z)` says how icy the ground is (0 to 1). Turn `freeze_pools` off for open
  water in the snow.

The snow look is `shaders/terrain_snow.gdshader` (picked when no `terrain_material` is set);
the grass look is unchanged. Try it with `tools/screenshot.gd -- --snow`.

## Lava (`lava`)

Tick `lava` in the settings' Lava group for a volcanic world instead of grass or snow (one look per
world; `snowy` is ignored). Run `demo/lava_demo.tscn` to see it. Its extra keys: **G** = ride the lava
or go back to flying, **A/D** = turn (dig in for spray), **W** = tuck, **S** = brake, **Space** = jump,
**N** = day or night.

- **Ground:** black basalt and grey ash, with cracks that glow near lava and on odd hot patches.
- **Rivers** (`lava_rivers`): one lane every `lava_river_spacing` (480 m) across the slope, holding two
  channels that split and join. They never run uphill: they cut through rises and pour over ledges.
  About 7% of the ground is lava. For an inferno, set `lava_river_chance` to 1, a smaller spacing and
  a larger `lava_river_width`. There are no rivers in a world with a `course`.
- **Pools and crevices:** pools fill with lava, level and solid; crevices glow from the bottom.
- **Lava is solid:** things ride on top of it. What it does to something that stops is up to the game.
- **Trees:** thin, burnt trunks (`lava_tree_amount`), none on the lava. Your own `tree_mesh` still works.
- **Air** (on `DownhillTerrainAtmosphere`, Lava group): grey, smoky day; dark night with a glow along the
  horizon and brighter lava. It follows the sun's height and `light_energy`, turns the clouds off and
  turns on bloom (`lava_bloom`).

Two nodes add the effects; both only need `terrain` set (the first needs `rider` too):

- **`DownhillTerrainLavaRider`** watches how `rider` moves, so it works with any controller. Embers blast
  out behind it with speed, molten lava sprays to the outside of hard turns, and a light from below
  glows on the rider: bright over lava, dim over hot basalt. `extra_spray` adds your own carve or
  landing. `on_lava`, `heat`, `spray` and `speed` can be read for sound or camera shake.
- **`DownhillTerrainLavaBlobs`** throws glowing blobs out of the rivers near the camera (or `target`);
  they arc over and splash down. `blob_landed` says where, `get_blobs_near()` finds ones that could
  hit you, and `throw_blob()` makes one on cue. It also drifts embers through the air.

Queries (node, scene coordinates): `get_lava(x, z)` (0 to 1, lava to ride on), `get_lava_heat(x, z)`,
`get_lava_flow(x, z)` (which way it runs) and `get_river_point(x, z, ahead)` (a point on the nearest
river to steer for).

The look is `shaders/terrain_lava.gdshader`. Nothing in it is a real light: the only two are the ones
under the rider and on the nearest blob, both small and without shadows.

## Trails through the forest (`trails`)

Tick `trails` (Trails group, off by default) for tree-free trails that wind down the slope
through the forest, so a skier, rider or walker always has a way through the woods. Every
`trail_spacing` (300 m) across the slope there is a lane holding two paths. Each swings from
side to side by `trail_swing` (50 m) over `trail_bend_length` (110 m), to its own beat
(`trail_split`), so the two paths split apart and join again as they go down. `trail_width`
(12 m) sets how wide the trees are kept apart, and `trail_wobble` stops the lanes being evenly
spaced. The trails follow `along`, so they bend with the wander. The forest-floor tint is left
off them, so they read as open ground. Out of the forest they change nothing.
`trail_distance(x, z)` and `on_trail(x, z)` (settings, world coordinates) say where they run.
`tools/trail_map.gd` draws a map of the trees and trails from above.

Queries (on `DownhillTerrain`, scene coordinates): `get_height(x, z)`, `get_water_level(x, z)`
(-INF where there is no pool), `get_trend(x, z)` (the smooth slope with no ledges or hills),
`get_downhill_direction(x, z)`, `get_ice(x, z)` (0 to 1, frozen pools on a snowy mountain),
`get_trees_near(x, z, radius)` (the trees standing there, for bumping into them),
`start_on_ready` (off: keep the node in your scene to set it up in the inspector, fill in `settings` and `target` from code, then call `start()`), `set_view_cells(n)` and `set_view_radius(m)` (change the view while running: small for a quick start), `to_world()`, `to_scene()`, `get_origin()`, `is_ready()`.
`DownhillTerrainSettings` has the same in world coordinates, plus `relief(x, z)` (height above
the slope) and `pools_in(x, z, size)`.

## Race course (`course`)

Turn on `course` for a groomed piste down the mountain (SnowTime's Slalom and Downhill
race use it). It starts at `course_start` and follows the fall line (with the wander),
swinging from side to side (`course_swing` metres, over `course_swing_length`), for
`course_length` metres.

- On the piste (`course_width`) the ledges, rises and small bumps are smoothed away
  (`course_groom`), and there are no trees or pools.
- Along each side there is a band of forest (`course_forest_band`, `course_forest_density`),
  whatever the moisture.
- After the finish the ground levels out into a run-out (`course_runout` long,
  `course_runout_width` wide), for a village. The last stretch before the finish eases into it.
- A straight lift line is cut through the trees from the run-out to beside the start
  (`course_lift_offset` beside the piste's widest swing, `course_lift_width` wide), and a
  second from the village up the other side (`course_village_lift` metres long, 0 = none).
- The start is a flat pad (`course_start_flat` metres across, easing into the slope over
  50 m more), so a race can wait there before pushing off.
- `course_tree_margin`: open snow between the piste's edge and the first trees (3 m by
  default; SnowTime uses 10 m so its chase camera has room at the edge).
- Ramps on the piste: `course_ramp_spacing` metres apart (0 = none), the first at
  `course_ramp_first`, `course_ramp_offset` metres from the middle (the sides take turns).
  `get_course_ramps()` gives their middles.
- For a game: `get_course_points()` (world x, z every 8 m, start to end of the run-out),
  `get_course_finish_index()`, `get_lift_ends()`, `get_runout()`, `course_distance(x, z)`,
  `course_clear()`.

## Lifts

Turn on `lifts` for chairlift lines across the whole mountain. It is split into squares
`lift_spacing` metres across; each square holds one lift by `lift_chance`, `lift_length_min`
to `lift_length_max` long, turned up to `lift_angle` degrees from level across the slope.
The trees are cut under each (`lift_width`). None run through a course's start or run-out.
The terrain only makes the cut: a game builds the pylons and chairs from `lifts_near(x, z,
radius)` (each `{key, a, b}`, bottom first; the course's lifts are in it too) or
`lift_in(square)`. `keep_clear(x, z)` is true wherever trees are kept off (trails, course,
lifts).
- `tools/course_map.gd` draws a course from above and prints its slope and any trees on it.

## Ramps, crevices and rocks

Three things you can ride into. Each is placed by squares on a fixed world grid (one
possible per square, picked by hash), so any spot can be worked out on any thread.

- **Ramps** (`ramps`): snow kickers set along the fall line, curving up to a lip
  (`ramp_height`) over `ramp_length`, `ramp_width` wide, then dropping away. One per
  `ramp_spacing` square by `ramp_chance`. Only where the ground falls away at a good part of
  the slope before, along and after the ramp. Drawn as packed snow.
- **Crevices** (`crevices`): deep, narrow cracks roughly across the slope (`crevice_length`,
  `crevice_width`, `crevice_depth`, turned up to `crevice_angle`). One per `crevice_spacing`
  square by `crevice_chance`. Ice inside on a snowy mountain. They keep off trails.
- **Rocks** (`rocks`): rocks sticking out of the ground, drawn in cells up to
  `rock_cell_size` (on the node; your own `rock_mesh` and `rock_material` there too). One
  possible per `rock_spacing` square: `rock_chance` anywhere, `rock_field_chance` in rock
  fields (`rock_field_scale`, `rock_field_amount`) and on rock patches. Sized
  `rock_size_min` to `rock_size_max`.

None go near the free-ride start, a course, lifts or pools, and trees keep off all three.
Ramps and crevices change `height()`; rocks are meshes. For a game: `get_ramp(x, z)`,
`get_crevice(x, z)` (0 to 1) and `get_rocks_near(x, z, radius)` (Vector4: x, z, size, height)
on the node; `features(x, z)`, `crevice_amount`, `rocks_near`, `rock_in` and
`feature_clear` on the settings.

## Floating origin

The ground keeps falling, so the origin shifts up and down as well as sideways: when the
target is `shift_distance` (8192 m) away sideways, or half that up or down. Every cell's
vertices are stored relative to its own base height (the slope at its middle), so a cell far
down the slope is as precise as one at the start. Checked: 54 km across and 5 km down with 7
shifts, no holes, no double draws, every cell at the right height, heights the same before
and after.

On a shift, the target and every Node3D in `shift_group` (default `downhill_shift`) move with
the world; `origin_shifted(offset)` fires for anything else. The atmosphere node passes the
shift on to the clouds.

## Collision and sliding

Cells of `collision_cell_size` (256 m) or smaller get trimesh collision, with a physics
material of `ground_friction` (default 0.05) and `ground_bounce`. Godot Physics uses the lower
of the two bodies' frictions, so things slide down the slope by default. Checked: blocks and
balls dropped on the 10 degree slope moved 11 to 88 m downhill in 12 s (and sideways
where hills tilt them); none fell through.
Raise `ground_friction` above tan(tilt) (0.18 at 10 degrees) if things should stay put.
Kept (hidden) cells have their collision switched off.

## Clouds and haze

The clouds are the WebSDFCloud renderer (SDF sphere tracing, half-resolution raymarch,
temporal blending, depth-aware composite), with these changes:

- **Following the slope, each cloud level:** cloud heights are measured above the terrain's
  slope, so the layers fall with the ground and stay the same height above it however far you
  go. Each cloud drops by the slope at its own middle, so every cloud keeps a flat, level
  base, and the step down to the next cloud happens in the clear air between them. The bake
  stores a small "cloud centre" map for this: for each spot in the tile, the offset to the
  middle of the cloud there. `bolLevelClouds` on the renderer (on by default); off = the
  whole volume is sheared along the slope, so cloud bases tilt with the ground.
  `set_slope()` takes the slope; `DownhillTerrainAtmosphere` calls it from the settings.
  The bake keeps every cloud clear of its neighbours (`fltCloudGap`, 250 m of clear air), so
  the step from one level to the next always falls in the gaps. The bake also marks those
  step bands: the shader keeps cloud out of them and never skips across one, which is what
  keeps steep slopes (up to 35 degrees) free of streaks. Clouds that find no clear spot are
  left out, so the sky is scattered rather than full. The thin cloud deck is off by default:
  it belongs to no one cloud and would be torn at the steps.
  On steep slopes, a wide cloud's uphill edge comes close to the ground: at 35 degrees, 2 km
  uphill of a cloud's middle the slope is 1.4 km higher. Raise `fltLayerBaseArray` for steep
  worlds if clouds dip into the hills.
- **Floating origin:** the slope at the origin is folded into the slab heights and wave
  phases in double precision on the CPU, so the shader's numbers stay small.
- **Scattered layers:** `DownhillCloudData.fltLayerBaseArray` (900, 2500, 4300 m above the
  slope) and `fltLayerShareArray`; each cloud picks a layer, with clear air between.
  Coverage is lower (0.3) for scattered cloud. Re-bake with `tools/bake_clouds.gd` after
  changing them (the baked volume is saved in `clouds/baked/cloud_data.res`).
- **CPU queries** (`get_cloud_distance`, `get_cloud_density`) take scene positions and handle
  the slope and origin.

**Depth haze:** `DownhillTerrainAtmosphere` keeps the Environment's height fog
`haze_start_below` metres under the slope beneath the camera, so land far down the slope fades
into haze instead of showing where the cells end. It also copies the sky's horizon colour
into the fog, and the fog colour into the sky below the horizon.

**MSAA:** in testing (Godot 4.5.1, Forward+), with MSAA on the clouds could not see the scene
depth and drew over near meshes. The demo camera uses FXAA on Forward+ and MSAA on
Compatibility (which has no FXAA, and where MSAA works with the clouds). The renderer warns
if MSAA is on under Forward+. `tools/cloud_depth_test.gd` checks it on your machine (a box in front of the clouds).

## Cells, cache, trees, renderers

These work as in NoiseTerrain:

- **Cells:** a quadtree of cells around the target (4096 m down to 128 m), built on worker
  threads, swapped only when replacements are ready. Edges are stitched onto coarser neighbours,
  so no cracks or skirt walls show between levels of detail.
- **Build order:** the big cells first, then what the camera looks at (`view_priority`, 1 = by
  distance only). On a first build, middle-sized stand-ins (`stand_in_levels`) let the ground ahead
  sharpen long before everything is in.
- **Frame rate:** `target_fps` (off, 30 or 60; default 60) builds fewer cells at once when
  frames come late. `main_thread_budget_ms` limits the time spent adding finished cells each frame.
  `get_builder_count()`, `get_max_builders()` and `get_late_frame_count()` report how it is doing.
- **Loading screens:** `stage_started(step, total, title)` as each start-up stage begins (also in
  `start_stage` and `start_stage_title`), `progress` while cells build, and
  `is_ready_around(radius, ahead_radius)` once the ground near you is on screen at full detail.
- **Ground under trees** takes its colour from the tree in use, unless you set a solid
  `forest_floor_color`. Snow keeps `snow_forest_floor_color`.
- **Cache:** kept cells are reused when you come back (`keep_distance_factor`,
  `cache_memory_mb`, `merge_margin`).
- **Trees:** a fixed world grid with distance fades, models and baked cards, your own
  `tree_mesh`, and `tree_detail_boost`. There are no trees in pools.
- **Tree styles (as NoisyTerrain):** `tree_preset` picks the built-in tree (conifer, palm,
  broadleaf, tall pine). On a snowy mountain each gets snow on its upward faces.
  `tree_draw` picks models then cards, models only, or cards only.
- **Tree impostors (as NoisyTerrain):** distant trees are octahedral impostors baked from the
  tree model at start-up (the "Tree impostors" group; `impostor_layout` OFF = the old flat
  card). They need a display; headless runs use the card.
- **View radius:** `view_radius` (0 = off) keeps cells beyond that many metres coarse, for a
  quick close view such as a title screen. `set_view_radius()` changes it while running.
- **Renderers:** the `profile` setting (AUTO, FULL, LIGHT) and the Compatibility/web
  handling are the same.

To try Compatibility on desktop: `godot --rendering-method gl_compatibility --path .`

## Tools

- `tools/build_demo.gd`: rebuilds the demo scene and settings.
- `tools/bake_clouds.gd`: bakes the cloud volume (`-- --seed=N`).
- `tools/height_check.gd`: a profile down the fall line, pool counts, the cost of one height
  sample, and a shaded relief map (`-- --wander=30 --size=24000 --out=path.png`).
- `tools/stream_test.gd`: flies diagonally downhill, headless. Checks for holes and double
  draws, that heights stay the same across origin shifts, and that cells sit at the right
  height.
- `tools/cell_hash.gd`: fingerprints built cells (grass, snow, course). Run it before and after a
  change to prove the terrain is the same.
- `tools/seam_test.gd`: cracks between cells of different detail, before and after stitching.
- `tools/collision_test.gd`: collision matches the cells that are drawn.
- `tools/view_priority_test.gd`: the ground ahead is built before the ground behind.
- `tools/frame_rate_test.gd`: `target_fps`, on made-up frame times and in a flight.
- `tools/cache_test.gd`: cache round trip, keep distance, hover flicker, collision on kept
  cells, and a floating origin that shifts downhill and back.
- `tools/slide_test.gd`: drops blocks and balls and reports how far they slide
  (`-- --friction=0.2`).
- `tools/cloud_depth_test.gd`: the clouds hide behind a near box (`-- --nomsaa` to compare).
- `tools/cloud_step_test.gd`: how level the cloud bases are (level against sheared clouds),
  and how much cloud the step bands would remove.
- `tools/snow_check.gd`: the snowy option headless: frozen pools are flat ice, the tree query finds trees, and no trees stand on the trails.
- `tools/lava_check.gd`: lava rivers headless: always downhill, level across, same answer in any order,
  and what they add to `height()` (`-- --wander=N`).
- `tools/lava_match.gd`: the rivers the shader draws are the ones `get_lava()` reports (needs a display).
- `tools/lava_ride_test.gd`: rides the lava demo for a few minutes, headless, and checks the rider, the
  effects and the blobs (`-- --seconds=N`; about 700 to cross an origin shift).
- `tools/lava_shots.gd`: pictures of the lava demo by day and night (`-- --only=ride,blobs,near,wide`).
- `tools/trail_map.gd`: a map of the trees and trails from above (`-- --out=path.png --size=2400`).
- `tools/tree_subset_test.gd` and `tools/tree_pop_test.gd`: tree consistency and popping.
- `tools/screenshot.gd`: renders views (`--view=name:x:above:z:pitch:yaw`, `--pool`,
  `--tilt=N`, `--wander=N`, `--snow`, `--lava`, `--night`, `--noclouds`, `--sheared`).

## Not done yet

- Pools are plain discs with a cut bowl; there are no streams or waterfalls between them.
- Ground cells swap detail in one step (trees fade).
- Noise is sampled in single precision, so very far out (thousands of km) fine detail would
  start to step, as in NoiseTerrain.
