// The lava rivers, worked out for any pixel: the same sums as river_layout() and river_distance()
// in downhill_terrain_settings.gd (tools/lava_match.gd compares them). Every value comes from
// DownhillTerrainSettings.river_shader_values(), which folds in the floating origin.

uniform bool river_on = false;
uniform vec2 river_dir = vec2(0.0, -1.0);
uniform vec4 river_waves[3];
uniform float river_spacing = 480.0;
uniform int river_lane = 0;
uniform float river_lane_start = 0.0;
uniform int river_seed = 1;
uniform float river_chance = 0.85;
uniform float river_width = 20.0;
uniform float river_swing = 62.0;
uniform float river_bend = 0.00667;
uniform float river_phases[5];

float river_hash(int lane, int salt) {
	uint h = uint(lane) * 374761393u + uint(river_seed) * 668265263u + uint(salt) * 1442695041u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h = h ^ (h >> 16u);
	return float(h & 0xFFFFFFu) / 16777216.0;
}

// Metres to the edge of the nearest river (negative on it) in x, half its width in y, and the way
// it flows in zw. A big number in x where there is none.
vec4 river_at(vec2 xz) {
	if (!river_on) {
		return vec4(1e6, 0.0, river_dir);
	}
	vec2 side = vec2(-river_dir.y, river_dir.x);
	float v = river_lane_start + dot(xz, side);
	float lane_step = floor(v / river_spacing);
	int lane = river_lane + int(lane_step);
	if (river_hash(lane, 1601) >= river_chance) {
		return vec4(1e6, 0.0, river_dir);
	}
	v -= lane_step * river_spacing;
	float u = dot(xz, river_dir);
	for (int i = 0; i < 3; i++) {
		vec4 w = river_waves[i];
		u += w.w * sin(dot(w.xy, xz) + w.z);
	}
	float k1 = river_bend;
	float k2 = k1 * 1.618;
	float middle = river_spacing * (0.42 + 0.16 * river_hash(lane, 1602));
	float a1 = u * k1 + river_phases[0] + TAU * river_hash(lane, 1603);
	float a2 = u * k2 + river_phases[1] + TAU * river_hash(lane, 1604);
	float b1 = u * k1 * 0.83 + river_phases[2] + TAU * river_hash(lane, 1605);
	float b2 = u * k2 * 0.77 + river_phases[3] + TAU * river_hash(lane, 1606);
	float path_a = middle + river_swing * (0.7 * sin(a1) + 0.3 * sin(a2));
	float path_b = middle + river_swing * (0.7 * sin(b1) + 0.3 * sin(b2));
	float turn_a = river_swing * k1 * (0.7 * cos(a1) + 0.3 * 1.618 * cos(a2));
	float turn_b = river_swing * k1 * (0.7 * 0.83 * cos(b1) + 0.3 * 1.618 * 0.77 * cos(b2));
	float half_width = river_width * 0.5 * (1.0 + 0.33 * sin(u * k1 * 0.41 + river_phases[4] + TAU * river_hash(lane, 1607)));
	float da = abs(v - path_a) / sqrt(1.0 + turn_a * turn_a);
	float db = abs(v - path_b) / sqrt(1.0 + turn_b * turn_b);
	// The flow turns smoothly from one channel's to the other's where they meet.
	float turn = mix(turn_a, turn_b, clamp(0.5 + (da - db) / river_width, 0.0, 1.0));
	return vec4(min(da, db) - half_width, half_width, normalize(river_dir + side * turn));
}
