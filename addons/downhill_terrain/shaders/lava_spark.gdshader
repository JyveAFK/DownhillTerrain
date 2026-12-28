shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;
// Embers and molten droplets (the lava effects' particles): a soft-edged streak that turns to face
// the camera round the way it is flying (the particle's Y axis).

uniform float streak = 1.0; // Length over width.
uniform float strength = 4.0; // Brightness; above 1 it blooms.
uniform float solid : hint_range(0.0, 1.0) = 0.0; // 0 = pure light (embers), 1 = hides what is behind (droplets).

varying float closeness; // Fades out right in front of the camera (big ones sooner), where one would fill the screen.

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 up = normalize(MODEL_MATRIX[1].xyz + vec3(0.0, 0.0001, 0.0));
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - centre);
	vec3 side = normalize(cross(up, to_camera) + vec3(0.0001, 0.0, 0.0));
	vec3 place = centre + (side * VERTEX.x + up * VERTEX.y * streak) * size;
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	closeness = smoothstep(1.5 + size * 6.0, 5.0 + size * 22.0, distance(CAMERA_POSITION_WORLD, centre));
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float edge = clamp(1.0 - length(UV * 2.0 - 1.0), 0.0, 1.0);
	float body = smoothstep(0.0, mix(0.9, 0.35, solid), edge) * COLOR.a * closeness;
	ALBEDO = COLOR.rgb * strength * body;
	ALPHA = body * solid;
}
