shader_type spatial;
// The snowy-mountain look for the downhill ground (DownhillTerrainSettings.snowy), from the
// same per-vertex values as terrain.gdshader:
// COLOR.r = moisture (wind-packed to fresh powder), COLOR.g = forest cover, COLOR.b = rock
// (rock patches, and ground much steeper than the slope), COLOR.a = ice (frozen pools).
// Snow lies everywhere else. Rock shows through on the steep faces with snow caught on its
// flatter parts; under the trees the snow is shaded and littered; ice is glassy blue-grey
// with frost streaks.

#include "tree_fade.gdshaderinc"
#include "edge_stitch.gdshaderinc"

uniform sampler2D detail_noise : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec3 snow_color : source_color = vec3(0.88, 0.9, 0.94);
uniform vec3 snow_packed_color : source_color = vec3(0.76, 0.8, 0.88); // Wind-packed, bluer.
uniform vec3 forest_color : source_color = vec3(0.16, 0.24, 0.2); // Snowy canopy seen from afar.
uniform float forest_floor_strength : hint_range(0.0, 1.0) = 0.6;
uniform vec3 rock_color : source_color = vec3(0.36, 0.35, 0.36);
uniform vec3 rock_dark_color : source_color = vec3(0.16, 0.16, 0.18);
uniform vec3 ice_color : source_color = vec3(0.55, 0.7, 0.8);
uniform vec3 ice_deep_color : source_color = vec3(0.2, 0.34, 0.46);
// How much snow stays on rock where the rock faces up (0 = bare rock).
uniform float rock_snow_cover : hint_range(0.0, 1.0) = 0.65;
// Set from DownhillTerrainSettings' Snow group (snow_roughness, snow_shine, ice_roughness).
uniform float snow_roughness : hint_range(0.0, 1.0) = 0.9;
uniform float snow_specular : hint_range(0.0, 1.0) = 0.22;
uniform float ice_roughness : hint_range(0.0, 1.0) = 0.22;
uniform float sparkle_strength : hint_range(0.0, 2.0) = 0.6;
// Wind ripples (sastrugi): long, low ridges the wind carves across the snow, and how strong.
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.5;
uniform vec2 wind_direction = vec2(0.8, 0.6);
// Snow in the hollows of its own bumps is a little bluer (light scattered through it).
uniform vec3 snow_shade_color : source_color = vec3(0.7, 0.8, 0.95);

varying vec3 world_pos;
varying vec3 world_normal;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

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

	float moist = COLOR.r + (n_big - 0.5) * 0.12;
	float forest = COLOR.g;
	float rock_amount = COLOR.b;
	float ice = clamp(COLOR.a, 0.0, 1.0);

	// Soft drifts close to the camera (gentler than the grass bumps), then wind ripples:
	// the same noise stretched long across the wind, at two sizes, fading out with distance.
	float near = smoothstep(400.0, 20.0, dist);
	// (Each fades to nothing before its textures are skipped, so the cut-off doesn't show.)
	vec2 tilt = vec2(0.0);
	float hollow = 0.0; // The low parts of the drifts (the bumps' own heights).
	if (near > 0.0) {
		vec3 bump = texture(detail_normal, xz / 24.0).rgb * 2.0 - 1.0;
		tilt = bump.xy * 0.18 * near;
		hollow = smoothstep(0.55, 0.25, texture(detail_noise, xz / 24.0).r);
	}
	float ripple_near = smoothstep(70.0, 4.0, dist) * ripple_strength;
	if (ripple_near > 0.0) {
		vec2 wd = normalize(wind_direction);
		vec2 wxz = vec2(dot(xz, wd), dot(xz, vec2(-wd.y, wd.x)));
		vec3 ripple = texture(detail_normal, wxz * vec2(1.0 / 3.0, 1.0 / 7.5)).rgb * 2.0 - 1.0;
		vec3 ripple_fine = texture(detail_normal, wxz * vec2(1.0 / 0.9, 1.0 / 2.0) + 0.37).rgb * 2.0 - 1.0;
		vec2 r2 = ripple.x * wd + ripple.y * vec2(-wd.y, wd.x);
		vec2 rf2 = ripple_fine.x * wd + ripple_fine.y * vec2(-wd.y, wd.x);
		tilt += r2 * 0.16 * ripple_near + rf2 * 0.1 * ripple_near * smoothstep(30.0, 4.0, dist);
	}
	n = normalize(n + vec3(tilt.x, 0.0, tilt.y) * (1.0 - ice));

	// Snow: fresh powder where it is "wet" (snowfall), packed and bluer where it is dry.
	float fresh = smoothstep(0.25, 0.7, moist);
	vec3 colour = mix(snow_packed_color, snow_color, fresh) * (0.95 + 0.06 * n_mid + 0.03 * n_fine);
	colour = mix(colour, colour * snow_shade_color, hollow * 0.35 * near);
	// Forest: shaded, littered snow under the trees, the canopy colour as trees thin out.
	float trees_here = pow(clamp(forest, 0.0, 1.0), 0.6);
	colour = mix(colour, forest_floor_color * (0.85 + 0.3 * n_mid), trees_here * forest_floor_strength);
	float canopy = trees_here * (1.0 - tree_drawn_share(tree_metric(world_pos)));
	colour = mix(colour, forest_color * (0.75 + 0.5 * n_mid), canopy * 0.85);

	// Rock showing through, with snow caught on the parts that face up.
	vec3 rock = mix(rock_dark_color, rock_color, n_fine * n_mid * 2.0);
	float caught = smoothstep(0.55, 0.85, n.y + (n_fine - 0.5) * 0.3) * rock_snow_cover;
	rock = mix(rock, snow_packed_color, caught);
	float rock_mix = smoothstep(0.35, 0.65, rock_amount + (n_mid - 0.5) * 0.35);
	colour = mix(colour, rock, rock_mix);

	// Ice: glassy, darker where "deeper" (noise), pale frost streaks across it.
	float streak = smoothstep(0.6, 0.85, texture(detail_noise, vec2(xz.x * 0.02, xz.y * 0.25)).r);
	// (Frost streaks only on flat ice: on a crevice's walls they would run in lines.)
	vec3 ice_col = mix(ice_deep_color, ice_color, n_mid) + vec3(0.25) * streak * smoothstep(0.7, 0.95, n.y);
	colour = mix(colour, ice_col, ice);

	// Glitter: a few ice crystals in every patch, each facing its own way, that flash when
	// they face the camera, so they twinkle as you move.
	vec2 cell = floor(xz * 7.0);
	float pick = step(0.93, hash12(cell));
	vec3 facet = normalize(n + (vec3(hash12(cell + 17.1), 0.0, hash12(cell + 41.7)) - vec3(0.5, 0.0, 0.5)) * 1.4);
	float facing = dot(normalize((VIEW_MATRIX * vec4(facet, 0.0)).xyz), VIEW);
	float glint = pick * smoothstep(0.96, 0.995, facing) * smoothstep(30.0, 2.0, dist) * (1.0 - rock_mix) * (1.0 - ice);

	ALBEDO = colour;
	// Packed, wind-blown snow is a little smoother (shinier) than fresh powder.
	ROUGHNESS = mix(mix(snow_roughness - 0.08 * (1.0 - fresh), 0.95, rock_mix), ice_roughness, ice);
	SPECULAR = mix(snow_specular, 0.6, ice);
	EMISSION = vec3(glint * sparkle_strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
