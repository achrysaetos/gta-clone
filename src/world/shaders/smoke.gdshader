shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A soft, lit smoke puff on a camera-facing particle quad. Noise eats the
// edge so puffs merge into a column; COLOR from the particle ramp carries the
// tint (warm near the flames) and the fade.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying float seed;

float hash(uint n) {
	n = (n << 13u) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return float(n & 0x7fffffffu) / float(0x7fffffff);
}

void vertex() {
	mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * face * mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	seed = hash(uint(INSTANCE_ID) + 3u);
}

void fragment() {
	vec2 c = UV - 0.5;
	float n = texture(noise_tex, UV * 0.6 + vec2(seed, seed * 0.7) + vec2(0.0, TIME * 0.05)).r;
	float d = length(c) * 2.0 + (n - 0.5) * 0.35;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = (1.0 - smoothstep(0.2, 0.9, d)) * mix(0.55, 1.0, n) * COLOR.a;
}
