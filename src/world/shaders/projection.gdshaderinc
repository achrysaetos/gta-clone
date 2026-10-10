// World-space projection shared by the ground and palette shaders: textures
// are laid along the dominant axis, so meshes need no UVs or tangents.

// The projection plane's 2D coordinates (u, v) for a world position.
vec2 projected_uv(vec3 wpos, vec3 wn) {
	vec3 an = abs(wn);
	return an.y > max(an.x, an.z) ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
}

// Surface slope (x along +u, y along +v) from an OpenGL-convention normal map
// sample. Normal maps import as two-channel BC5, so blue is gone and z is
// rebuilt later; GL green points toward -v.
vec2 normal_slope(vec3 sample_rgb) {
	vec2 n = sample_rgb.rg * 2.0 - 1.0;
	return vec2(n.x, -n.y);
}

// World normal tilted by a slope in the projection plane.
vec3 projected_normal(vec2 slope, vec3 wn, float strength) {
	vec2 s = slope * strength;
	vec3 an = abs(wn);
	vec3 tu = an.y > max(an.x, an.z) ? vec3(1.0, 0.0, 0.0) : (an.x > an.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
	vec3 tv = an.y > max(an.x, an.z) ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	float z = sqrt(max(1.0 - dot(slope, slope), 0.0));
	return normalize(tu * s.x + tv * s.y + wn * max(z, 0.2));
}
