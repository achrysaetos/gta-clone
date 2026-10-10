shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Rain streak drawn along the particle's velocity (the process material aligns
// the particle's Y axis to it) and turned to face the camera. Each drop gets
// its own length and alpha from its instance id, so the rain is not a comb of
// identical lines.

global uniform float night_glow;

uniform vec4 color : source_color = vec4(0.78, 0.84, 0.92, 1.0);
uniform float width = 0.022;
uniform vec2 length_range = vec2(0.35, 1.1);
uniform vec2 alpha_range = vec2(0.08, 0.42);

varying float alpha;

float hash(uint n) {
	n = (n << 13u) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return float(n & 0x7fffffffu) / float(0x7fffffff);
}

void vertex() {
	vec3 along = normalize(MODEL_MATRIX[1].xyz);
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 to_cam = INV_VIEW_MATRIX[2].xyz;
	vec3 side = normalize(cross(along, to_cam));
	float r = hash(uint(INSTANCE_ID) * 2u + 1u);
	float len = mix(length_range.x, length_range.y, r);
	vec3 world = center + side * VERTEX.x * width / 0.025 + along * VERTEX.y * len;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	alpha = mix(alpha_range.x, alpha_range.y, hash(uint(INSTANCE_ID) * 2u + 7u));
}

void fragment() {
	// UV.y is 0 at the leading (lower) end: fade the tail.
	ALBEDO = color.rgb * mix(1.0, 0.4, night_glow);
	ALPHA = alpha * (1.0 - smoothstep(0.2, 1.0, UV.y)) * smoothstep(0.0, 0.08, UV.y);
}
