# DownhillTerrain: handoff notes (10 Dec 2026, first version)

For whoever continues this project (person or AI). Read with `README.md`. These notes describe
the design and the reasons for it; the exact values are in the code, which is the reference.

## Goal and decisions (from the owner)

- Tilt the whole terrain so it looks like it goes downhill forever. Trees still point up.
  Hills stick up, but the trend is always downhill. Lopsided hills are the wanted look.
- Approach chosen: **add a ramp to the heights** (a shear), not a rotation. It stays purely
  height-based, hills stay vertical, and no overhangs appear.
- Water: only occasional small pools, where a ledge can hold them. Not much water.
- Biomes: no beaches, no snow, no tree line. Grass, rock, forest areas and small pools.
  (Later: snow added as an option, see *Snowy mountain option*.)
- Ground shape: mix it up, with ledges and very occasional rises that climb and then drop
  steeply on the far side, still height-based.
- Clouds: not the NoiseTerrain sky clouds. Use the owner's WebSDFCloud
  (github.com/JyveAFK/WebSDFCloud) with occasional scattered layers. **Keep a modified copy in
  this project; leave that repo alone.**
- Floating origin must handle the endless fall (vertical shifts).
- Fog and coarse cells hide how deep the land goes.
- Things slide downhill by default.
- One downhill direction only (no cone). "Wander" (the downhill direction swinging from place
  to place) is an option to try, off by default.
- A new project, forked from NoiseTerrain ("DownhillTerrain"), pushed to
  github.com/JyveAFK/DownhillTerrain.
- Long-running work must show progress (stage, counts or %, console lines).
- Owner's code style for new code: clear camelCase with type prefixes (str, int, flt, bol,
  vc3, vc2, dic, col, trn, nod, res, obj; arrays end in Array), but don't rename third-party or
  addon code such as NoiseTerrain.

Notes of my own (not the owner's decisions): the forked NoiseTerrain code keeps its snake_case
style, as the owner asked for NoiseTerrain code. The cloud copy keeps the owner's prefixed
camelCase. New code follows whichever file it is in. Ask the owner if they want the terrain
side converted.

## Files

See the [code map](CODEMAP.md).

## How the slope works (the key maths)

- `along(x, z)` = x·dir.x + z·dir.y + Σ wave.w · sin(wave.x·x + wave.y·z + wave.z).
  `trend` = −tan(tilt) · along. `dir` = (sin heading, −cos heading).
- The wander uses 3 sine waves at 62°, −71° and 78° to the downhill direction, with lengths
  scale × (1, 1.618, 2.618) and weights 0.5/0.3/0.2. Amplitudes are set so the sideways
  gradient sums to tan(wander_degrees). The along-slope part stays below 1, so `along` always
  increases down the fall line (always downhill). They are sines, not noise, so the GPU can
  evaluate the identical slope for the clouds.
- Ledges add only the difference from the smooth slope:
  −region · s · spacing · (g(f) − f), where f is the position within a step and
  g(f) = shelf_fall · f + (1 − shelf_fall) · smootherstep over the last `drop_share` of f.
  The region (low-frequency noise) fades ledges in and out, and wobble noise is added to
  `along` so the drop lines bend.
- Rises: inside the rise-area noise blobs, a sawtooth along `along` (period `rise_length`)
  climbs for (1 − drop_share), then drops (smoothstep), scaled by `rise_height`.
- Hills: roughness(biome) × detail_height × (fbm · 0.5 + ridge · (ridged² − 0.3)) + fbm · 10.
  This is roughly zero-mean, so the hills sit on the slope.
- Pools: one candidate per `pool_spacing` square, kept by hash with probability
  `pool_chance`. The middle and radius come from hashes, and the radius plus bank stays inside
  the square, so a point only checks one pool. The rim is sampled at 12 points:
  level = min − 0.35, and the pool is kept only if max − min ≤ `pool_max_tilt` and the middle
  is not a pit.
  - The shore wobbles (3rd and 5th harmonics) and stays inside 0.95 × radius, so the water
    disc (radius + 1) always ends under the bank.
  - Pool info is cached per square behind a mutex (cleared above 20000 entries), because
    worker threads ask for it constantly near pools.
- Cells store vertices relative to `base` = round(trend at the cell's middle). The node sits
  at base − origin_y. Trees are relative to the same base.
- The vertical floating-origin shift snaps the target's y to 256 m; sideways it snaps to whole
  cells, so shader texture patterns stay continuous.

## Clouds: what was changed in the copy

- `cloud_y(p) = p.y + dot(s·dir, p.xz) + Σ s·wave.w·sin(k·p.xz + phase)`; the slab bottom and
  top become `bottom − base`. Here base = O.y + s·dot(dir, O.xz) (O = the clouds'
  vc3WorldOffset), and phase = k·O.xz + φ mod 2π. All of this is worked out on the CPU in
  doubles.
- `slab_range` intersects the tilted slab linearly (ignoring the waves), with the slab widened
  by the largest the waves can bend it (`fltTiltWaveMax`). Shape and detail sampling, the sun
  march and ambient height all use cloud space. Reprojection still uses scene positions.
- Detail noise offsets use (O.x, base, O.z), so the billows don't jump on a vertical shift.
- The atmosphere node compares the terrain's origin with the clouds' offset when it first sets
  the slope, and shifts the clouds to match.
- Level clouds (owner's request, 10 Dec: clouds tilted with the slope looked odd; each cloud
  should have its own level base, stepping down the slope):
  - The baker records each cloud's middle and reach, then builds `fltCentreOffsetArray`
    (128 x 128, RG half floats in the texture). Each texel holds the offset to the middle of
    its cloud. Clouds are weighted by pow(1 − distance / (1.1 × reach), 12), so the deeper
    cloud wins quickly where clouds overlap. Spots far from any cloud get 0. Tiny weight sums
    are guarded against (they produced a NaN).
  - `cloud_y` reads the slope at `c = p.xz + offset` instead of at p. Inside a lone cloud c is
    constant, so the whole cloud drops by one amount. The slab margin adds
    s × `fltCentreReachMax`. Sphere-tracing skips are scaled by 0.75 when stepped, to allow
    for the bent distance field. The CPU `to_cloud_space` does the same with
    `get_centre_offset()`.
  - `cloud_step_test`: inside clouds, 69% of points are level to within 0.5 m per 20 m sideways
    (sheared: 0%). The rest are in the overlap bands between clouds. Renders across the slope
    show level bases stepping down; sheared bases run parallel to the ground.
  - The deck now defaults to 0: it would be torn at the steps.
- Steep-slope streaks (owner's report, 10 Dec, 35°): in the bands where one cloud's level
  hands over to the next, the drop changes by up to tan(tilt) × the distance between cloud
  middles over a texel or two (about 1.6 km at 35°). Any cloud in a band was stretched into
  vertical streaks, and SDF skips could jump across a band and clip the next cloud. Fixes:
  - **Separate clouds:** the baker now builds each cloud around (0, 0), measures its reach,
    then places it only where it keeps `fltCloudGap` (250 m) clear of every placed cloud
    (60 tries, coverage-weighted), otherwise leaves it out. Result: 73 clouds placed and 128
    left out, so the 20 km tile is full at current cloud sizes. Smaller clouds would allow
    more.
  - **Step bands baked:** `_build_steadiness` stores, per centre-map texel, steadiness
    (1 − smoothstep(25, 120 m, the largest jump in cloud middle to any neighbour; open air on
    both sides counts as no jump)) and the chamfer distance to the nearest band, less one
    texel. The texture is now RGBA half: offset xz, steadiness, band distance.
  - **Shader:** base density × steadiness in the march, the sun march and shadows. With steps
    on, SDF skips are capped at band distance / |ray.xz|. The old blanket 0.75 skip factor is
    gone.
  - `cloud_step_test`: 100% of points inside clouds level to 0.5 m; 100% of cloud is kept
    outside the bands. Before the separation, overlapping clouds put 53% of cloud in bands.
    Renders at 35° and 10° show clean, separate, level clouds with no streaks.
- Layers: `_pick_layer` in the baker picks a base from `fltLayerBaseArray`, weighted by
  `fltLayerShareArray`. Defaults: coverage 0.3, towers 0.04, deck 0.18.

## Checked (Godot 4.5.1, software rendering: lavapipe Vulkan and llvmpipe GL)

- `height_check`: one height sample ≈ 4 µs. About 1,100 pools in 40 × 40 km. With 30° of
  wander, 40 km down the fall line drops on every 100 m step (at least 14 m) while the
  heading swings from +15° to −31°.
- `stream_test` (4.2 km/s diagonally downhill): 7 origin shifts to (53248, −4864, −28672);
  0 double draws, 0 frames without ground; the height at a fixed world point was the same
  before and after; 381 cells, 0 at the wrong height.
- `cache_test`:
  - 1 km round trip: 347 of 379 cells are the same cells, 0 rebuilds.
  - 5 km trip: 321 kept cells, 51 MB, peaking at 53 MB.
  - Hovering: 0 changes, including across a 256 m cell's split distance.
  - Kept cells with live collision bodies: 0.
  - Floating origin downhill and back: 0 cells out of place, including their height.
  - Kept cells were never visible.
- `slide_test` (friction 0.05, 10°): blocks and balls moved 11–88 m downhill in 12 s (plus
  sideways where hills tilt them); 0 frames below the ground.
- `tree_subset_test`: 6,058 coarse trees checked, none missing, none differing. Cells build
  in about 17 ms each (NoiseTerrain: about 12).
- `tree_pop_test`: 0 pops, but its path crosses little forest here (only about 7 trees were
  in range), so it proves little. Move its path into forest if you need it.
- Screenshots in Forward+ (start, uphill, side, high, low, clouds, far_down at 40 km and
  6.8 km down, pool): ledges, rises, pools, forest and rock all show, and the clouds follow the
  slope down.
- **Found and fixed:**
  - The pool discs were wound the wrong way round, so they were culled from above.
  - Forward+ with MSAA gave the cloud composite an empty depth texture, so clouds drew over
    near meshes. `cloud_depth_test` passes with MSAA off and fails with it on. The demo camera
    sets FXAA on Forward+ and 2x MSAA on Compatibility (no FXAA there; setting it in the project
    logged an error), and the renderer warns about MSAA under Forward+.
  - Compatibility was fine in either case.
- WebSDFCloud's own demo runs on 4.5.1 Compatibility (it was built on 4.8).
- Wander with the clouds: a 30 degree wander run passed 3 waves to the cloud shader
  (PackedVector4Array) with no shader or uniform errors, and rendered normally. That is as far
  as it was checked: the waves only move the cloud layers by a few hundred metres, too little
  to confirm by eye that they match the ground exactly.
- Compatibility: two quick-detail views (terrain, pools, trees, haze, clouds, clouds hidden
  behind a rise), no errors.
- Sliding was only tested with the project's default physics engine; under Jolt run
  `slide_test` again (friction combining may differ).

## Close trees see-through (fixed 10 Dec)

The owner saw trees close to the camera still dissolved. The cause was the distance thinning
inherited from NoiseTerrain: `tree_thin` faded each tree while the kept share fell from
4 × rank to rank. Close in, the share is capped at 1, so the finest trees (ranks 0.25 to 1)
never got their full window. Only 6% of them were solid at any distance, and 88% were part
dissolved.

Fixed with the same change NoisyTerrain and FloatingIslands already have (from their own
chats): finest-level ranks are squeezed into 0.25 to 0.325 for the fade, with the fade's lower
edge at the squeezed rank. They are solid while all trees are kept, they still fade gently, and
all are gone by 0.25 as before. The shader `tree_thin` and the CPU `tree_weights` match.

A first attempt (fading each tree from the top of its rank band down to its rank) made trees
ranked near 1 vanish within a frame or two: NoisyTerrain's pop test went from 0 to 717 pops.
It was replaced by the fix above.

## Snowy mountain option (10 Dec 2026, for SnowTime)

Owner's request: the snowy-mountain look goes in this repo as an option (snow, rock,
snow-laden trees, ice instead of pools), for the SnowTime snowboard game.

- `DownhillTerrainSettings.snowy` (off by default, so nothing changes unless ticked),
  `freeze_pools`, `snow_rock_steepness`. `ground_cover` uses `snow_rock_steepness` in place
  of `rock_steepness` when snowy (snow clings to steeper ground than grass shows).
- Frozen pools: `height()` takes `max(cut, level)` inside a pool's reach, so the bowl and the
  shallow ring just past the shore are flat at the water level. `ice_amount()` mirrors the
  shore shape (fades out 0.8 to 2 m past the shore, where that ring ends). The cell builder
  stores it in vertex alpha (alpha was unused) and skips the water discs.
- `terrain_snow.gdshader` reads the same vertex colours as `terrain.gdshader`, plus alpha.
- `_make_tree_model(snowy)`: three tiers with white caps. Card colours are set for the
  unbaked (headless) case; baked cards come from the model, so they match.
- `get_trees_near()` / `_tree_at()` repeat the finest-level tree placement from `_build`
  so a game can bump into the trees it sees close up. Keep the two in step.
- Checked: `screenshot.gd --snow` (start view): snow, snowy forest, ice patches and clouds
  render with no shader errors. It is slow on software rendering (about 3 minutes a view).

## Trails through the forest (10 Dec 2026, for SnowTime)

Owner's request: the trees blocked the snowboarder at any density; wanted trails looping
through the trees, with occasional splits and joins, as a faster route.

- `trail_distance`: across-slope coordinate v = position · (perpendicular to the downhill
  heading) + low-frequency noise × `trail_wobble`; down-slope coordinate u = `along`. Lane k
  is centred at (k + 0.5) × spacing. Path A = mid + swing · sin(u / len_a + a); path B =
  mid + swing · lerp(sin(u / len_a + a), sin(u / len_b + b), split). Lengths and phases from
  hashes of k. Checks lanes k - 1 to k + 1.
- Trees are skipped on trails in both `_build` and `_tree_at` (keep in step). The forest cover
  in the vertex colours fades to 0 within 6 m of a trail's edge.
- `set_view_cells(n)`: SnowTime starts its title screen on a small view, then widens it.
- Checked: `snow_check` (no trees on 331 sampled trail spots; trails about 8% of the ground),
  `trail_map` (winding pairs of paths that split and join).

## Tree styles, impostors and view radius (SnowTime, second round)

- Owner: trees "not looking the same as in the other noise terrain setups", and wanted to set
  the tree style and amount. Brought over from NoisyTerrain: `tree_preset`, `tree_draw`,
  the "Tree impostors" group, and `addons/downhill_terrain/impostor/` (TreeImpostor,
  TreeImpostorBaker, ImpostorTestTrees and the normal-bake shaders; the lab files were
  left out). `shaders/tree_impostor.gdshader` is NoisyTerrain's with the paths changed.
- `ImpostorTestTrees.preset(index, snowy)`: conifer uses this repo's snow-laden model; the
  others go through `snow_dress()`, which whitens faces that look up.
- Class names are the same as NoisyTerrain's, so the two addons can't sit in one project.
- `view_radius`: `_visit` stops splitting beyond it. Cells stay coarse, so there are no
  holes. SnowTime's title went from 237 cells (8 s headless) to 109 (2.5 s).
- Checked: `tools/screenshot.gd --snow --tree=N` (new `--tree` and `--impostors` options)
  for conifer, broadleaf and tall pine.

## Race course

- For SnowTime's Slalom and Downhill race (owner: flags, trees to the sides, a wide piste,
  end in a village, chairlifts). Settings group "Course"; built in `prepare()` by
  `_make_course()`, after the wander waves.
- Points every 8 m: a base line stepped along `downhill_direction`, pushed sideways by two
  sines (eased to 0 at the start and the last 140 m). The run-out goes straight on.
- `course_distance` uses a 32 m grid of nearby segments, padded by the piste, its edge and the
  forest band, and a bounding box for a fast miss elsewhere.
- `height()`: `_ground(..., groom)` scales ledges, rises, the small detail noise and rock
  bumps by (1 - groom). Hills stay, so the piste edges never become walls. The run-out blends
  to a flat level (`_runout_level`, the groomed height at the finish) and skips pools.
- Trees: `course_forest` raises the cover in the bands (and skips the moisture checks there);
  `course_clear` removes trees on the piste, the run-out and the lift cut. Kept in step in
  `_build`, `_tree_at` and the vertex cover.
- `tools/course_map.gd`: 1500 m course, 0 trees on the piste, run-out drops 9.6 m; 3000 m
  twisty course, 1 uphill 8 m bit, steepest 36 degrees (hill sides).

## Ramps, crevices, rocks (SnowTime build, 16 Dec 2026)

- Owner asked for snow ramps, rocks jutting out and crevices to avoid (for SnowTime), and
  for side trees further back from the piste (`course_tree_margin`).
- `features(x, z)` returns (height change, ramp share, crevice share). `height()` adds it
  after the start pad and before the groom early-return, so course ramps sit on the piste.
  It runs for every height, so the first "is there one in this square" hash is written out
  inline; the rest (`_ramp_near`, `_crevice_near`) only runs near a feature. A square's
  checks (`_spot_ok`, the slope test) are cached in `_feature_cache` under a mutex.
  `_spot_ok` and the ramp slope test use `_ground`, never `height`, to avoid recursion.
- Cost: about 30% more per `height()` call with all three on (7.3 against 5.6 µs in a
  GDScript loop); SnowTime's first batch went from 6.7 s to 7.1 s headless.
- The vertex colour: ramps lower moisture (packed, bluer snow); crevices set alpha (ice) and
  take away forest and rock. Alpha is now 0 (not 1) on a snowy mountain without frozen pools.
- Rocks: `rock_in(gx, gz)` decides; `_build` puts a MultiMesh of them in cells up to
  `rock_cell_size`, sat on the cell's own ground. The built-in mesh is a noisy, faceted sphere
  (`_make_rock_mesh`), `shaders/rock.gdshader` adds snow on top.
- Snow shader: wind ripples (the detail normal map stretched across `wind_direction`, two
  sizes, close up), bluer hollows (`snow_shade_color` where the drift noise is low), glitter
  that faces its own way and flashes as the view moves, packed snow a little shinier.

## Faster cell building (build 8, 22 Dec 2026)

Ported from NoisyTerrain, then taken further. The cells are the same, byte for byte (meshes, trees,
rocks and collision of 505 cells compared, grass, snowy and with a course).

- **Builders** (`_build_waiting()`, `_handoff`): high-priority tasks that go straight on to the next
  cell. Godot gives low-priority tasks only 30% of its worker threads (one on 4 cores), so
  `max_jobs` above that did nothing.
- **Each cell gets its own `thread_copy()` of the settings**, so threads don't fight over shared use
  counts. The copy also keeps small caches of its own (trail lanes, lifts nearby) with no mutex.
- **Fewer script calls.** Godot counts the users of the script itself on every call, which a copy
  can't avoid: on the test machine 2 threads calling a small function took 4 times as long as
  one. So the calls made for every point are written out in `height()`, `_ground()` and `_build()`:
  `along()`, `moisture()`, `rock_patch()`, the pool hash and the tree-square hash. **Change one of
  those and change its written-out copy too.**
- **Trees:** the hash roll is tested before the height look-ups.
- `_new_mesh()` makes meshes one at a time: with no display Godot's stand-in renderer mixes up
  meshes that two threads make at once (errors in the headless tests, not in a real renderer).
- SnowTime, headless, 4 cores, 2 builders: title 4.4 s to 3.6 s, full view 17.2 s to 13.4 s. With
  `max_jobs` 3 the cells build a little faster still, but leave less processor time for the game.
- Checked: stream (with and without threads), cache, tree subset, tree pop, slide, snow and course
  tools. Not checked: a real GPU.

## Fixes from NoisyTerrain and FloatingIslands, and a review (22 Dec 2026)

The cells are unchanged: `cell_hash.gd` gives the same ground, trees, rocks, collision and water as
before for 216 cells (grass, snow, course).

From NoisyTerrain (#6, #7, #9, #10, #11, #15, #20) and FloatingIslands (#7):

- **Edge stitching**, adapted: heights here are relative to each cell's base, and both ground shaders
  share `edge_stitch.gdshaderinc`. Only the two edges on the outside of a cell's parent can meet a
  coarser cell, so `_update_edge_drops()` checks just those.
- **View priority, stand-ins, `is_ready_around()`, `stage_started`.** `_view_factor()` uses the smooth
  slope instead of the true height, which is cheaper on the main thread.
- **`target_fps`** (`DownhillTerrainPacer`) and one visibility update per frame instead of two.
- **Time limit on adding cells.** A close cell takes 6-7 ms to add, nearly all of it collision, and
  up to 6 were added in one frame. A round cut short by the limit goes on next frame: waiting out the
  pacer's round as well left a slow machine with one cell every four frames.
- **Ground colours from the trees** (grass only).

Found in the review, not in the other two:

- **Hidden cells were solid.** A cell waiting to be swapped in or out kept its collision under the
  one shown, with a slightly different shape. `_update_collision()` makes collision follow what is
  drawn; a hidden cell is only solid where nothing solid is shown.
- **The sky's lighting was worked out again every frame.** The clouds and the atmosphere both wrote
  the sky material's colours each frame, and any write does that, even of the same colour. They now
  write only changes.
- **Clouds faded right out were still raymarched.** They are now skipped.
- **The lift, ramp and crevice caches grew for ever** on an endless slope. They are now cleared past
  20,000 entries, like the pools'.
- The ground shaders skip the close-up bump and ripple textures where they have faded to nothing.

Not brought over, on purpose: the FADE and EASE cell swaps (options, off by default there; here
the rocks, pools and collision would have to move with the ground too), and writing out every
inferred type. The hedgerow fix doesn't apply: there is no `tree_moisture()` here.

Measured on Godot 4.8, 2 cores, one builder, no GPU:

| | Before | After |
| --- | --- | --- |
| Frames with doubled-up collision, riding at 120 m/s (`collision_test`) | 393 of 1500 | 0 |
| Worst crack beside a coarser cell (`seam_test`) | 26.5 m | 0.000 m |
| Ground 600 m ahead sharp, from a cold start (3 spots) | 8.9 to 11.8 s | 6.9 to 9.7 s |
| Everything built | 8.9 to 11.8 s | 8.9 to 11.7 s |
| Clouds faded out, per frame (software rendering) | 363 ms | 134 ms |
| One visibility update | about 0.5 ms | about 1.2 ms |

The last row is the cost of stitching and collision, once per frame at most, and only when cells
change. Kept cells take more memory (stitching data): 70 MB instead of 51 MB on the 5 km trip in
`cache_test`. Riding at 70 m/s, the worst frame fell slightly (15-19 ms to 14-15 ms), but adding one
close cell still costs 6-7 ms: collision is what to improve next. Snow drawn before and after was the
same picture. Every test in the README's list for cells, trees, collision and snow passes. Not checked: a
real GPU, more than 2 cores, SnowTime itself.

## Rainbow trees in Compatibility (23 Dec, from NoisyTerrain PR 22)

Close-up trees came out in random bright colours in the Compatibility renderer, which web builds use.
It is a Godot 4.8 bug: when a MultiMesh has custom data but no colours, the driver leaves the instance
colour unfilled, so the raw bits of each tree's rank and tint were read as a colour and multiplied into
the tree. Far-off cards don't use that colour, so they were right.

- In Compatibility each tree now carries a white colour (`_tree_stride` 20 instead of 16 floats). The
  driver reserves that space either way. Forward+ and Mobile keep the old layout.
- Godot's master branch has a fix. Once the project needs a version with it, `_tree_stride` can go back
  to a fixed 16.
- Rocks have no custom data, so they don't need it.
- `tools/screenshot.gd --quick` draws only cards, so it can't show this bug.
- Checked on Godot 4.8, software rendering: conifers on grass and snowy broadleaf trees, rainbow before
  and right after in Compatibility; the snowy Forward+ picture is the same pixel for pixel; `cell_hash`
  and `tree_subset_test` give the same results. Not checked: a real GPU, a web export.

## Lava (28 Dec)

A third look beside grass and snow (`lava`). What it does and its settings are in the README.

- **Rivers from plain sines and hashes, not noise,** so the shader can work out the same channels for
  every pixel. A far cell's grid is coarser than a river, which would break into dashes otherwise. The
  floating origin is folded in on the CPU (`river_shader_values()`), so it stays exact far from the start.
- **The level** of a lane is the lowest of the ground uphill (2.3 km back or less) minus a small steady
  fall. It never climbs, both channels share it so they can join, and any cell gets the same answer. The
  price is deep cuts through rises: 182 m at the worst in the check.
- **Lava is ground:** pools use the frozen-pool route (`is_filled()`). Vertex alpha holds the pools and
  UV.y the crevice glow, on lava worlds only.
- **The rider's light** sits below and a little towards the camera. Straight below, it left the side you
  see dark.
- **Clouds are off** on a lava world: the owner found them wrong for it. If they come back: undersides lit
  red by the lava at night, and not visible by day.
- Particles in flight restart on an origin shift, so spray and embers blink once then.
- `cell_hash` for grass, snow and course is the same before and after. Rivers add about 2.2 us to each
  `height()` (2.8 to 5.0); lava cells took about as long to build as snow ones.
- Checked on 4.8 in software rendering, Forward+ and Compatibility, and headless on 4.5.1. Shader and
  recipe agree on every pixel, 900 km down and with wander too. Not checked: a real GPU, a web export.

## Known, not done

- The MSAA depth problem was seen on lavapipe. On a real GPU it may or may not happen; run
  `tools/cloud_depth_test.gd` with MSAA on to see.
- Tree cards look paler than the models (as in NoiseTerrain since the card bake).
- Pools are flat discs: no streams or overflow between pools.
- The clouds follow the smooth slope, not the ledges or rises: those move the ground by up
  to about ±200 m relative to the cloud layers. With level clouds, each cloud also sits up to
  about tan(tilt) × 2.3 km (≈ 400 m at 10°) above or below the slope at a given spot.
- Two clouds that overlap get a narrow slanted band between their two levels.
- No standin_test or tree_coverage tool was copied over from NoiseTerrain (not needed so far).

## Far trees (29 Dec 2026)

Three impostor fixes from NoisyTerrain (its PRs 41 and 51), and one of this terrain's own:

- **No dark rims on small, far trees.** `Image.generate_mipmaps()` averages sRGB values, which darkens every spot where leaves meet gaps.
  The baker's `_add_mipmaps()` draws the smaller copies with `impostor/impostor_mips.gdshader`, which averages light.
- **Right light on far trees in Compatibility (web).** Their normals were read as sRGB. `imp_light()` turns each reading into light
  (`shaders/colour.gdshaderinc`).
- **Far trees lit from the right side.** In `fragment()` a MultiMesh's `MODEL_MATRIX` leaves out each tree's own turn, so the tree's axes
  now come from `vertex()`.
- **Built-in cones face outward.** `DownhillTerrain._cone()` wound its triangles the wrong way. The far conifer and tall pine showed the
  inside of their cones, and the near ones (and the broadleaf's trunk) were lit as if from the other side.

Checked on Godot 4.8 with software rendering, Forward+ and Compatibility, against the real tree model. Not checked: a real graphics card,
a web export.

## Ideas raised, not started

- Streams or waterfalls down the ledge drops.
- The owner's own tree scenes near the player (as planned for FloatingIslands).
