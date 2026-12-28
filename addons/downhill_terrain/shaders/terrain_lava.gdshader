shader_type spatial;
// The volcanic look for the downhill ground (DownhillTerrainSettings.lava), from the same
// per-vertex values as terrain.gdshader:
// COLOR.r = moisture (bare basalt to deep ash), COLOR.g = charred forest, COLOR.b = rock,
// COLOR.a = lava pools, UV.y = the glow from a crevice.
// The rivers are worked out here for every pixel (lava_river.gdshaderinc), so they stay whole and
// bright at any distance. Nothing lights anything: the glow on the banks is painted on.

#include "tree_fade.gdshaderinc"
#include "edge_stitch.gdshaderinc"
#include "lava_river.gdshaderinc"

uniform sampler2D detail_noise : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D plates : repeat_enable, filter_linear_mipmap_anisotropic; // 0 at a crack, up to 1 in a plate.

uniform vec3 basalt_color : source_color = vec3(0.17, 0.16, 0.155);
uniform vec3 basalt_dark_color : source_color = vec3(0.07, 0.065, 0.065);
uniform vec3 ash_color : source_color = vec3(0.33, 0.315, 0.3);
uniform vec3 crust_color : source_color = vec3(0.06, 0.05, 0.05);
uniform vec3 lava_hot_color : source_color = vec3(1.0, 0.6, 0.14);
uniform vec3 lava_color : source_color = vec3(1.0, 0.31, 0.04);
uniform vec3 lava_cool_color : source_color = vec3(0.62, 0.06, 0.01);
// How much of the lava is crusted over on gentle ground (steep falls stay open).
uniform float crust_amount : hint_range(0.0, 1.0) = 0.62;
// Set from DownhillTerrainSettings' Lava group, and by DownhillTerrain.set_lava_night().
uniform float lava_glow = 2.6;
uniform float crack_glow = 1.6;
uniform float heat_reach = 55.0;
uniform float flow_speed = 5.0;
uniform float average_slope = 0.176;
uniform float night_boost = 1.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	VERTEX.y += edge_stitch(UV.x, CUSTOM0);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

// Dull red, through orange, to yellow as it gets hotter (0 to 1).
vec3 heat_color(float t) {
	return mix(mix(vec3(0.0), lava_cool_color, smoothstep(0.0, 0.35, t)), mix(lava_color, lava_hot_color, smoothstep(0.65, 1.0, t)), smoothstep(0.25, 0.65, t));
}

// Distance from a crack in the floating crust, big plates and small ones.
float crust_at(vec2 p, float near) {
	float big = texture(plates, p / 58.0).r;
	float small = texture(plates, p / 17.0 + 0.4).r;
	float rough = texture(detail_noise, p / 6.0).r - 0.5;
	return big * 0.62 + mix(0.12, small * 0.38, near) + rough * 0.2 * near;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec2 xz = world_pos.xz;
	float dist = length(VERTEX);
	float n_fine = texture(detail_noise, xz / 16.0).r;
	float n_mid = texture(detail_noise, xz / 128.0).r;
	float n_big = texture(detail_noise, xz / 1024.0).r;
	float near = smoothstep(500.0, 30.0, dist);

	// Where the lava is. A river thinner than a pixel is widened to one and dimmed to match.
	vec4 river = river_at(xz);
	float pixel = max(fwidth(xz.x) + fwidth(xz.y), 0.02);
	float ragged = river.x + (n_fine - 0.5) * 1.6 * near;
	float on_river = clamp(0.5 - ragged / max(pixel, 0.5), 0.0, 1.0);
	on_river *= clamp(river.y * 2.0 / pixel, 0.25, 1.0);
	float pool = smoothstep(0.35, 0.65, COLOR.a + (n_fine - 0.5) * 0.3 * near);
	float lava = max(on_river, pool);

	// ---- The ground: basalt, with ash lying where it is flat and "wet".
	vec3 bump = texture(detail_normal, xz / 24.0).rgb * 2.0 - 1.0;
	vec3 bump_small = texture(detail_normal, xz / 5.0).rgb * 2.0 - 1.0;
	vec2 tilt = (bump.xy * 0.5 + bump_small.xy * 0.35 * smoothstep(80.0, 10.0, dist)) * near;
	float plate = texture(plates, xz / 46.0).r;
	float plate_small = texture(plates, xz / 13.0 + 0.3).r;
	float ash = smoothstep(0.35, 0.75, COLOR.r + (n_big - 0.5) * 0.3) * smoothstep(0.75, 0.95, n.y) * (1.0 - COLOR.b);
	vec3 colour = mix(basalt_dark_color, basalt_color, clamp(n_fine * 0.6 + n_mid * 0.7, 0.0, 1.0));
	colour *= 0.55 + 0.45 * smoothstep(0.0, 0.16, mix(0.3, plate, near));
	colour = mix(colour, ash_color * (0.8 + 0.35 * n_mid), ash * (0.55 + 0.45 * n_fine));
	float trees_here = pow(clamp(COLOR.g, 0.0, 1.0), 0.6);
	colour = mix(colour, forest_floor_color * (0.8 + 0.4 * n_mid), trees_here * 0.5);

	// ---- Heat: strong by a river or pool, and in odd patches of thin ground far from both.
	float away = max(river.x, 0.0);
	float by_river = clamp(1.0 - away / heat_reach, 0.0, 1.0);
	float patch = smoothstep(0.62, 0.8, n_big * 0.6 + n_mid * 0.4) * (1.0 - ash);
	float heat = max(by_river * by_river, max(smoothstep(0.0, 0.4, COLOR.a), patch * 0.55));
	heat *= 0.85 + 0.15 * sin(TIME * 0.7 + n_mid * 20.0); // Breathing slowly.
	// Glowing cracks: thin lines, wider where it is hotter. Far off, their average instead.
	float wide = 0.012 + 0.055 * heat;
	float line = 1.0 - smoothstep(wide * 0.4, wide, plate);
	line = max(line, (1.0 - smoothstep(wide * 0.3, wide * 0.8, plate_small)) * smoothstep(0.35, 0.8, heat) * 0.8);
	line = mix(heat * 0.1, line, smoothstep(900.0, 200.0, dist));
	float crack = line * smoothstep(0.02, 0.3, heat);
	vec3 emission = heat_color(crack * (0.45 + 0.5 * heat)) * crack * crack_glow;
	// Crevices: molten at the bottom, the walls lit from below.
	float slot = clamp(UV.y, 0.0, 1.0);
	emission += heat_color(slot * (0.62 + 0.38 * n_fine)) * slot * slot * lava_glow * 0.7;
	// The lava's light on the ground beside it.
	float lit = exp(-away / 11.0) * step(river.x, 1e5) + smoothstep(0.0, 0.5, COLOR.a) * 0.6;
	emission += lava_color * (colour * 2.2 + 0.015) * lit * (0.6 + 0.4 * n_fine) * lava_glow * 0.36;

	// ---- The lava: a dark crust of plates drifting on bright melt, faster and more open where it
	// is steep. Two copies slide along the flow and take turns, so the pattern never stretches.
	if (lava > 0.0) {
		float steep = sqrt(max(1.0 - n.y * n.y, 0.0)) / max(n.y, 0.2);
		float rush = clamp(steep / average_slope, 0.0, 6.0);
		vec2 flow = river.zw * flow_speed * (0.35 + 0.65 * rush) * (0.6 + 0.4 * clamp(-river.x / max(river.y, 0.1), 0.0, 1.0));
		flow = mix(flow, (vec2(n_mid, texture(detail_noise, xz.yx / 128.0 + 0.5).r) - 0.5) * 3.0, pool * (1.0 - on_river));
		const float PERIOD = 4.0;
		float t0 = fract(TIME / PERIOD + n_mid * 0.6);
		float t1 = fract(t0 + 0.5);
		float share = abs(t0 - 0.5) * 2.0;
		share = smoothstep(0.25, 0.75, share); // A quick change-over: a long one blurs the crust.
		float crust_gap = mix(crust_at(xz - flow * PERIOD * (t0 - 0.5), near), crust_at(xz - flow * PERIOD * (t1 - 0.5) + 37.0, near), share);
		float open = crust_amount * (1.0 - smoothstep(1.3, 4.0, rush) * 0.85);
		// Cooler (more crust) by the edges.
		float edge = on_river > 0.0 ? smoothstep(-3.0, 0.0, river.x) : 0.0;
		float melt = 1.0 - smoothstep(0.1, 0.34, crust_gap + (open - 0.5) * 0.4 + edge * 0.12);
		melt = mix(0.42 + 0.3 * (1.0 - open), melt, smoothstep(2500.0, 500.0, dist)); // Far off: its average.
		vec3 glow = heat_color(0.13 + 0.8 * melt) * (0.07 + 0.93 * melt * melt) * lava_glow;
		emission = mix(emission, glow, lava);
		colour = mix(colour, crust_color, lava);
		tilt = mix(tilt, bump_small.xy * 0.25 * (1.0 - melt) * near, lava);
	}
	n = normalize(n + vec3(tilt.x, 0.0, tilt.y));

	ALBEDO = colour;
	ROUGHNESS = mix(mix(0.8, 0.96, ash), 0.6, lava);
	SPECULAR = mix(0.35, 0.15, ash);
	EMISSION = emission * night_boost;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
