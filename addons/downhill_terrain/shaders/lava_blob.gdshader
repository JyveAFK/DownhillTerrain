shader_type spatial;
// A blob of lava in the air: a wobbling molten lump, its skin cooling from yellow to dark red as it
// flies (cooling, 0 to 1, one value per blob).

uniform float strength = 2.4;
instance uniform float cooling = 0.0;
instance uniform float blob_seed = 0.0;

varying vec3 shape;

void vertex() {
	float t = TIME * 5.0 + blob_seed * 40.0;
	float wobble = sin(VERTEX.x * 7.0 + t) * 0.12 + sin(VERTEX.y * 9.0 - t * 1.3) * 0.1 + sin(VERTEX.z * 8.0 + t * 0.8) * 0.12;
	shape = VERTEX * 6.0 + blob_seed * 17.0;
	VERTEX *= 1.0 + wobble;
}

void fragment() {
	float veins = sin(shape.x + sin(shape.y * 1.3)) * sin(shape.y + sin(shape.z * 1.7)) * sin(shape.z + sin(shape.x * 1.1));
	float heat = clamp(1.0 - cooling * 0.75 - smoothstep(0.05, 0.5, abs(veins)) * (0.25 + cooling * 0.5), 0.0, 1.0);
	vec3 glow = mix(vec3(0.35, 0.02, 0.0), mix(vec3(1.0, 0.14, 0.01), vec3(1.0, 0.5, 0.09), smoothstep(0.5, 1.0, heat)), smoothstep(0.0, 0.5, heat));
	ALBEDO = vec3(0.04, 0.03, 0.03);
	ROUGHNESS = 0.7;
	EMISSION = glow * (0.15 + heat) * strength;
}
