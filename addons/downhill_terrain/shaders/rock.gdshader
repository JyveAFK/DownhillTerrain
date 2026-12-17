shader_type spatial;
// Rocks jutting out of the ground (DownhillTerrainSettings' Rocks group). Grey stone, darker
// in its cracks, with snow caught on the parts that face up (snow_cover; 0 = bare).

uniform vec3 rock_color : source_color = vec3(0.4, 0.39, 0.4);
uniform vec3 rock_dark_color : source_color = vec3(0.14, 0.14, 0.16);
uniform vec3 snow_color : source_color = vec3(0.9, 0.92, 0.96);
uniform float snow_cover : hint_range(0.0, 1.0) = 0.75;

varying vec3 world_pos;
varying vec3 world_normal;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(world_normal);
	float grain = noise3(world_pos * 2.3) * 0.6 + noise3(world_pos * 7.0) * 0.4;
	float streaks = noise3(world_pos * vec3(0.6, 4.0, 0.6));
	vec3 colour = mix(rock_dark_color, rock_color, smoothstep(0.2, 0.8, grain * 0.7 + streaks * 0.3));
	// Snow on top, ragged at its edge.
	float snow = smoothstep(0.45, 0.7, n.y + (grain - 0.5) * 0.5) * snow_cover;
	colour = mix(colour, snow_color, snow);
	ALBEDO = colour;
	ROUGHNESS = mix(0.92, 0.85, snow);
	SPECULAR = mix(0.3, 0.2, snow);
}
