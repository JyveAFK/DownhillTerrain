// DownhillClouds: makes the cloud volume follow the terrain's downhill slope.
//
// The cloud volume is a flat slab in "cloud space". A point's height in cloud space is its
// height above the terrain's slope, so the clouds fall with the ground and stay the same
// height above it however far downhill you go.
//
// Stepped clouds (fltCloudSteps = 1): the slope is read at the middle of the cloud the point
// belongs to (texCloudCentre, baked), not at the point itself. Every point of a cloud then
// drops by the same amount, so each cloud keeps a level base, and the step down to the next
// cloud happens in the clear air between them. fltCloudSteps = 0: the whole volume is sheared
// along the slope (cloud bases tilt with the ground).
//
//   cloud_y(p) = p.y + dot(vc2TiltGradient, c) + sum of the wander waves at c
//   c = p.xz + fltCloudSteps * (offset to the cloud's middle)
//
// Scene-space p. The script folds the floating-origin offset into the slab heights and the
// wave phases (in double precision), so every number here stays small.
// Needs fltTileSize and vc2ShapeOffset declared before it is included.

uniform vec2 vc2TiltGradient = vec2(0.0); // tan(tilt) x downhill direction (x, z)
uniform vec4 vc4TiltWaveArray[3];          // (kx, kz, phase, height): the slope's wander
uniform float fltTiltWaveMax = 0.0;        // most the waves and cloud steps move the slab (metres)
uniform sampler2D texCloudCentre : filter_linear, repeat_enable; // RG: offset to the cloud's middle (m)
uniform float fltCloudSteps = 0.0;         // 1 = each cloud level (stepped), 0 = sheared

vec2 cloud_centre(vec3 vc3P) {
	if (fltCloudSteps <= 0.0) {
		return vc3P.xz;
	}
	vec2 vc2Uv = (vc3P.xz + vc2ShapeOffset) / fltTileSize;
	return vc3P.xz + texture(texCloudCentre, vc2Uv).rg * fltCloudSteps;
}

float cloud_y(vec3 vc3P) {
	vec2 vc2C = cloud_centre(vc3P);
	float fltY = vc3P.y + dot(vc2TiltGradient, vc2C);
	for (int intI = 0; intI < 3; intI++) {
		vec4 vc4W = vc4TiltWaveArray[intI];
		fltY += vc4W.w * sin(dot(vc4W.xy, vc2C) + vc4W.z);
	}
	return fltY;
}

vec3 to_cloud_space(vec3 vc3P) {
	return vec3(vc3P.x, cloud_y(vc3P), vc3P.z);
}

// How fast the smooth slope changes along a ray (ignores the waves and cloud steps, whose
// effect is bounded by fltTiltWaveMax).
float cloud_y_rate(vec3 vc3Rd) {
	return vc3Rd.y + dot(vc2TiltGradient, vc3Rd.xz);
}
