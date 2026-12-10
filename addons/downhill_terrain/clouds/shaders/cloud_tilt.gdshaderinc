// DownhillClouds: tilts the cloud volume to follow the terrain's downhill slope.
//
// The cloud volume is a flat slab in "cloud space". Here the height of a point in cloud space
// is its height above the terrain's smooth slope, so the whole layer falls with the ground:
// the clouds stay the same height above the land however far downhill you go.
//
//   cloud_y(p) = p.y + dot(vc2TiltGradient, p.xz) + sum of the wander waves
//
// Scene-space p. The script folds the floating-origin offset into the slab heights and the
// wave phases (in double precision), so every number here stays small.

uniform vec2 vc2TiltGradient = vec2(0.0); // tan(tilt) x downhill direction (x, z)
uniform vec4 vc4TiltWaveArray[3];          // (kx, kz, phase, height): the slope's wander
uniform float fltTiltWaveMax = 0.0;        // largest the waves can add or take away (metres)

float cloud_y(vec3 vc3P) {
	float fltY = vc3P.y + dot(vc2TiltGradient, vc3P.xz);
	for (int intI = 0; intI < 3; intI++) {
		vec4 vc4W = vc4TiltWaveArray[intI];
		fltY += vc4W.w * sin(dot(vc4W.xy, vc3P.xz) + vc4W.z);
	}
	return fltY;
}

vec3 to_cloud_space(vec3 vc3P) {
	return vec3(vc3P.x, cloud_y(vc3P), vc3P.z);
}

// How fast cloud_y changes along a ray (ignoring the waves, whose effect is bounded).
float cloud_y_rate(vec3 vc3Rd) {
	return vc3Rd.y + dot(vc2TiltGradient, vc3Rd.xz);
}
