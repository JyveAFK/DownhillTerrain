shader_type spatial;
// Colours the downhill ground from the values the cell builder stores per vertex:
// COLOR.r = moisture (dry to lush grass), COLOR.g = forest cover, COLOR.b = rock (rock
// patches, and anything much steeper than the slope). No height bands: the ground keeps
// falling, so nothing here depends on how high it is.
// Where there is forest, the ground gets a darker forest-floor tint at every distance, and
// takes on the canopy colour as the trees thin out with distance (see tree_fade.gdshaderinc).

#include "tree_fade.gdshaderinc"
#include "edge_stitch.gdshaderinc"

uniform sampler2D detail_noise : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec3 grass_dry_color : source_color = vec3(0.46, 0.47, 0.24);
uniform vec3 grass_lush_color : source_color = vec3(0.22, 0.38, 0.12);
uniform vec3 forest_color : source_color = vec3(0.09, 0.19, 0.07); // Canopy seen from afar.
uniform float forest_floor_strength : hint_range(0.0, 1.0) = 0.85;
uniform vec3 rock_color : source_color = vec3(0.40, 0.38, 0.35);
uniform vec3 rock_dark_color : source_color = vec3(0.24, 0.23, 0.22);

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	VERTEX.y += edge_stitch(UV.x, CUSTOM0);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec2 xz = world_pos.xz;
	float dist = length(VERTEX);
	float n_fine = texture(detail_noise, xz / 16.0).r;
	float n_mid = texture(detail_noise, xz / 128.0).r;
	float n_big = texture(detail_noise, xz / 1024.0).r;

	// Fine bumps close to the camera.
	float near = smoothstep(500.0, 30.0, dist);
	if (near > 0.0) { // (They fade to nothing first, so skipping the texture further out doesn't show.)
		vec3 bump = texture(detail_normal, xz / 32.0).rgb * 2.0 - 1.0;
		n = normalize(n + vec3(bump.x, 0.0, bump.y) * 0.35 * near);
	}

	float moist = COLOR.r + (n_big - 0.5) * 0.12;
	float forest = COLOR.g;
	float rock_amount = COLOR.b;

	vec3 colour = mix(grass_dry_color, grass_lush_color, smoothstep(0.3, 0.7, moist)) * (0.8 + 0.4 * n_mid);
	// Forest: the same weighting the trees are placed with, so tint and trees match.
	float trees_here = pow(clamp(forest, 0.0, 1.0), 0.6);
	colour = mix(colour, forest_floor_color * (0.75 + 0.5 * n_mid), trees_here * forest_floor_strength);
	float canopy = trees_here * (1.0 - tree_drawn_share(tree_metric(world_pos)));
	colour = mix(colour, forest_color * (0.7 + 0.6 * n_mid), canopy * 0.9);

	// Rock, with ragged edges from the noise.
	vec3 rock = mix(rock_dark_color, rock_color, n_fine * n_mid * 2.0);
	colour = mix(colour, rock, smoothstep(0.35, 0.65, rock_amount + (n_mid - 0.5) * 0.35));

	ALBEDO = colour;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
