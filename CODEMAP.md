# DownhillTerrain code map

Where things are, so you can go straight to the right script. What every setting does is in
[README.md](README.md); the design, the maths and the checks are in [HANDOFF.md](HANDOFF.md).

## How it fits together

- `DownhillTerrainSettings` is the recipe. It works out the height (and pools, trails, course, lifts,
  ramps, crevices, rocks) at any world position, on any thread. It draws nothing.
- `DownhillTerrain` is the node. It follows a target, builds cells from the recipe on worker
  threads, adds trees, rocks, water and collision, and shifts the origin.
- `DownhillTerrainAtmosphere` links the terrain to the clouds and the fog.
- `DownhillCloudRenderer` draws the clouds from a baked `DownhillCloudData`.
- The node takes scene positions; the settings take world positions. `to_world()` and `to_scene()`
  on the node convert.

## The addon (`addons/downhill_terrain/`)

| File | What it does | Connects to |
| --- | --- | --- |
| `downhill_terrain_settings.gd` | The recipe: every height, and where each feature goes | Used by the node, tools and games |
| `downhill_terrain.gd` | Cells, cache, trees, rocks, collision, floating origin, questions from a game | The settings, `impostor/`, `shaders/` |
| `downhill_terrain_pacer.gd` | Decides how hard to build, from how long frames take (`target_fps`) | The node, once a frame |
| `downhill_terrain_cell_override.gd` | Puts your own height map in one cell | Listed in the settings |
| `downhill_terrain_atmosphere.gd` | Slope and origin shifts to the clouds; haze and sky colours | The node, the clouds, a WorldEnvironment |
| `downhill_terrain_lava_rider.gd` | Embers, spray and glow from below for something riding | The node's lava questions; any rider |
| `downhill_terrain_lava_blobs.gd` | Blobs thrown from the rivers, their splashes, embers in the air | The node's lava questions |
| `downhill_terrain_lava_effects.gd` | Makes the particles those two share | `shaders/lava_spark.gdshader` |
| `clouds/downhill_cloud_renderer.gd` | Draws the clouds; cloud questions from code | The cloud data and `clouds/shaders/` |
| `clouds/downhill_cloud_data.gd` | The baked cloud volume and its settings | `clouds/baked/cloud_data.res` |
| `clouds/downhill_cloud_baker.gd` | Bakes the cloud data | `tools/bake_clouds.gd`, the renderer |
| `impostor/impostor_test_trees.gd` | The built-in trees and their snow (the snowy conifer is in the node) | The node's Tree Preset |
| `impostor/tree_impostor_baker.gd`, `impostor/tree_impostor.gd` | Bakes far-off trees into cards (`impostor/impostor_mips.gdshader` makes the smaller copies); holds the result | The node, at start-up |

Shaders, in `shaders/`: `terrain.gdshader` (grass), `terrain_snow.gdshader` (snow), `terrain_lava.gdshader`
(lava, with `lava_river.gdshaderinc`), `lava_blob.gdshader`, `lava_spark.gdshader`, `rock.gdshader`,
`water.gdshader`, and the trees: `tree.gdshader` (close), `tree_impostor.gdshader` and
`tree_billboard.gdshader` (far), sharing `tree_fade.gdshaderinc` and `tree_fresh.gdshaderinc`.
`colour.gdshaderinc` turns colours into light and back in Compatibility, for the impostors.
`edge_stitch.gdshaderinc` closes the cracks between cells of different detail, for all three ground shaders.

## Demo and tools

- `demo/`: `demo.tscn` and `terrain_settings.tres`, both written by `tools/build_demo.gd`;
  `fly_camera.gd` (flying, autopilot, boulders); `hud.gd` (read-out). Many tools load these settings.
- `demo/lava_demo.tscn` (built on `demo.tscn`, edited by hand), `lava_settings.tres` and
  `lava_rider.gd` (a simple board to ride, not part of the addon).
- `tools/`: checks, maps, screenshots and the cloud bake. The README's Tools section lists them all.

## Using it in another project

- Copy the whole `addons/downhill_terrain/` folder to the same path (shaders and the cloud data are
  loaded by full path). There is no plugin to turn on, and no autoload or input setup.
- Add a `DownhillTerrain` node and set `target`. Without `settings` it uses the defaults. To fill it
  in from code, turn `start_on_ready` off and call `start()`.
- For clouds, add a `DownhillCloudRenderer` (camera, sun, `cloud_data.res`) and a
  `DownhillTerrainAtmosphere` (terrain, clouds, WorldEnvironment). `tools/build_demo.gd` shows it.
- Put anything you place in the world in the `downhill_shift` group, or listen for `origin_shifted`.
- Clouds need MSAA off in Forward+ (use FXAA). The tree impostor classes have the same names as
  NoisyTerrain's, so the two addons can't share a project.
- For a loading screen, use `stage_started`, `progress` and `is_ready_around()`.
- [SnowTime](https://github.com/JyveAFK/SnowTime) uses a copy of this folder. Change it here first,
  then copy it over.

## Where to start for common jobs

- **Shape of the ground, or a new feature on it:** `height()` and `features()` in the settings.
  `along()`, `moisture()`, `rock_patch()` and the hashes are also written out in `height()`, `_ground()`
  and the node's `_build()` for speed: keep the copies the same.
- **Where trees grow:** `keep_clear()` in the settings keeps them off places. `_build()` and
  `_tree_at()` in the node both place trees and must match, or games hit trees that aren't drawn.
- **How trees fade:** `tree_fade.gdshaderinc` and `tree_weights()` in the node must match.
- **Snow, ice or rock look:** `terrain_snow.gdshader`, `rock.gdshader`; their numbers are in the
  settings' Snow group.
- **Lava rivers:** the lava section of the settings (`river_layout()`, `_river_bed()`, `_cut_river()`).
  `lava_river.gdshaderinc` does the same sums: change both, then run `tools/lava_match.gd` and
  `tools/lava_check.gd`. The look is `terrain_lava.gdshader`; the sky is in the atmosphere.
- **Race course and lifts:** the Course and Lifts groups and `_make_course()` in the settings. Check
  with `tools/course_map.gd`.
- **Holes, flicker or loading order:** `_select()`, `_sort_queue()` and `_resolve()` in the node. Check
  with `tools/stream_test.gd`, `tools/cache_test.gd` and `tools/view_priority_test.gd`.
- **Cracks between cells:** `_build()` stores the edge moves and `_update_edge_drops()` picks one, for
  `edge_stitch.gdshaderinc`. Check with `tools/seam_test.gd`.
- **Collision:** `_update_collision()` in the node. Check with `tools/collision_test.gd`.
- **Late frames while loading:** `downhill_terrain_pacer.gd`, and `_collect()` in the node. Check with
  `tools/frame_rate_test.gd`.
- **Speeding up `_build()` or the settings:** run `tools/cell_hash.gd` before and after; the
  numbers must not change.
- **Clouds:** settings in `downhill_cloud_data.gd` (bake again after), look in
  `clouds/shaders/cloud_march.gdshader`.
