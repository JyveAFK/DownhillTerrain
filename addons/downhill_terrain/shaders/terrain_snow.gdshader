shader_type spatial;
// The snowy-mountain look for the downhill ground (DownhillTerrainSettings.snowy), from the
// same per-vertex values as terrain.gdshader:
// COLOR.r = moisture (wind-packed to fresh powder), COLOR.g = forest cover, COLOR.b = rock
// (rock patches, and ground much steeper than the slope), COLOR.a = ice (frozen pools).
// Snow lies everywhere else. Rock shows through on the steep faces with snow caught on its
// flatter parts; under the trees the snow is shaded and littered; ice is glassy blue-grey
// with frost streaks.

#include "tree_fade.gdshaderinc"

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
uniform float sparkle_strength : hint_range(0.0, 2.0) = 0.3;

varying vec3 world_pos;
varying vec3 world_normal;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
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

	// Soft drifts and wind ripples close to the camera (gentler than the grass bumps).
	vec3 bump = texture(detail_normal, xz / 24.0).rgb * 2.0 - 1.0;
	n = normalize(n + vec3(bump.x, 0.0, bump.y) * 0.18 * (1.0 - ice) * smoothstep(400.0, 20.0, dist));

	// Snow: fresh powder where it is "wet" (snowfall), packed and bluer where it is dry.
	vec3 colour = mix(snow_packed_color, snow_color, smoothstep(0.25, 0.7, moist)) * (0.94 + 0.08 * n_mid);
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
	vec3 ice_col = mix(ice_deep_color, ice_color, n_mid) + vec3(0.25) * streak;
	colour = mix(colour, ice_col, ice);

	// A little glitter on the snow in the sun, close up.
	float glint = step(0.9985, hash12(floor(xz * 9.0))) * smoothstep(25.0, 3.0, dist) * (1.0 - rock_mix) * (1.0 - ice);

	ALBEDO = colour;
	ROUGHNESS = mix(mix(snow_roughness, 0.95, rock_mix), ice_roughness, ice);
	SPECULAR = mix(snow_specular, 0.6, ice);
	EMISSION = vec3(glint * sparkle_strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
