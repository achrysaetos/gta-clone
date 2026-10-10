shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// One flame tongue on a camera-facing particle quad. Scrolling noise bends a
// teardrop that narrows upward; heat runs from a pale core through orange to
// a dark red edge. Particle COLOR.a fades the tongue over its life.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float intensity = 2.2;
// 1 = flame tongue, 0 = soft round glow (the bed of the fire).
uniform float tongue = 1.0;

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
	seed = hash(uint(INSTANCE_ID) + 11u);
}

void fragment() {
	float y = 1.0 - UV.y;
	float x = UV.x - 0.5;
	float n = texture(noise_tex, vec2(UV.x * 0.5 + seed, y * 0.7 - TIME * (0.9 + seed * 0.6))).r;
	float n2 = texture(noise_tex, vec2(UV.x * 1.3 - seed, y * 1.6 - TIME * 2.1)).r;
	float bend = (n - 0.5) * 0.35 * y;
	float half_w = mix(0.3, 0.02, pow(y, 0.7));
	float d = abs(x + bend) / half_w + (n2 - 0.5) * 0.5;
	float flame = (1.0 - smoothstep(0.4, 1.0, d)) * smoothstep(0.0, 0.15, y) * (1.0 - smoothstep(0.7, 0.95, y));
	float glow = 1.0 - smoothstep(0.0, 0.45, length(vec2(x, (y - 0.4) * 0.8)) + (n - 0.5) * 0.15);
	// Nothing may reach the quad's border, or the particle reads as a square.
	float border = (1.0 - smoothstep(0.38, 0.5, abs(x))) * (1.0 - smoothstep(0.42, 0.5, abs(y - 0.5)));
	float mask = mix(glow, flame, tongue) * border;
	float heat = mask * mix(1.0, 1.0 - y * 0.75, tongue);
	vec3 col = mix(vec3(0.7, 0.1, 0.01), vec3(1.0, 0.38, 0.03), smoothstep(0.1, 0.5, heat));
	col = mix(col, vec3(1.0, 0.72, 0.28), smoothstep(0.65, 1.0, heat));
	ALBEDO = col * intensity;
	ALPHA = clamp(mask * 1.4, 0.0, 1.0) * COLOR.a;
}
