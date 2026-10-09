shader_type spatial;
// Shared material of every baked asset. Vertex color carries the palette color
// (RGB, linear) and roughness (A). Wall colors pick up a world-projected detail
// texture whose hue comes from the palette. On backdrop buildings, WindowDark
// panes light up at night: a pane's grid cell (face, bay, floor) and the
// building's seed decide whether it is lit, the same way Materials.window_lit does.

global uniform float wetness;
global uniform float night_glow;

uniform sampler2D brick_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D brick_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D concrete_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D concrete_normal : hint_normal, filter_linear_mipmap, repeat_enable;
// Palette colors (linear) per detail class, up to four each; unused slots are -1.
uniform vec3 brick_colors[4];
uniform vec3 plaster_colors[4];
uniform vec3 concrete_colors[4];
// Mean color of each detail texture, so the detail keeps the palette hue.
uniform vec3 brick_avg = vec3(0.5);
uniform vec3 plaster_avg = vec3(0.5);
uniform vec3 concrete_avg = vec3(0.5);
uniform vec3 window_color;
uniform vec3 sign_color;
uniform float brick_tile = 2.4;
uniform float plaster_tile = 3.0;
uniform float concrete_tile = 3.0;
uniform float upper_share = 0.38;
uniform float storefront_share = 0.8;
uniform bool sign_emits = false;

// 0 disables window lighting (props, the shop).
instance uniform int window_seed = 0;
// ground_h, floor_h, pier, floors
instance uniform vec4 window_grid = vec4(0.0);
// width (x), depth (z), bays across x faces, bays across z faces
instance uniform vec4 window_bays = vec4(0.0);

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 lpos;
varying vec3 lnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lpos = VERTEX;
	lnrm = NORMAL;
}

uint pcg(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

bool near(vec3 c, vec3 ref) {
	vec3 d = c - ref;
	return dot(d, d) < 0.00004;
}

bool in_class(vec3 c, vec3 refs[4]) {
	for (int i = 0; i < 4; i++) {
		if (near(c, refs[i])) return true;
	}
	return false;
}

// Detail normal in the frame of the axis-aligned world projection, so meshes
// need no tangents that match it.
vec3 projected_normal(vec3 nm, vec3 wn, float strength) {
	vec3 tn = nm * 2.0 - 1.0;
	tn.xy *= strength;
	vec3 an = abs(wn);
	vec3 t = an.y > max(an.x, an.z) ? vec3(1.0, 0.0, 0.0) : (an.x > an.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
	vec3 b = an.y > max(an.x, an.z) ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	return normalize(t * tn.x + b * tn.y + wn * max(tn.z, 0.05));
}

void fragment() {
	vec3 c = COLOR.rgb;
	float rough = COLOR.a;
	vec3 an = abs(wnrm);
	vec2 p = an.y > max(an.x, an.z) ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
	vec3 alb = c;
	vec3 nm = vec3(0.5, 0.5, 1.0);
	float tile = 0.0;
	bool brick = in_class(c, brick_colors);
	bool plaster = !brick && in_class(c, plaster_colors);
	bool concrete = !brick && !plaster && in_class(c, concrete_colors);
	if (brick || plaster || concrete) {
		vec2 uv = p / (brick ? brick_tile : (plaster ? plaster_tile : concrete_tile));
		vec3 d;
		vec3 avg;
		if (brick) {
			d = texture(brick_albedo, uv).rgb; avg = brick_avg; nm = texture(brick_normal, uv).rgb;
		} else if (plaster) {
			d = texture(plaster_albedo, uv).rgb; avg = plaster_avg; nm = texture(plaster_normal, uv).rgb;
		} else {
			d = texture(concrete_albedo, uv).rgb; avg = concrete_avg; nm = texture(concrete_normal, uv).rgb;
		}
		float lum = dot(d, vec3(0.333)) / max(dot(avg, vec3(0.333)), 0.02);
		alb = c * clamp(mix(1.0, lum, brick ? 0.9 : 0.4), 0.35, 1.8);
		nm = mix(vec3(0.5, 0.5, 1.0), nm, brick ? 1.0 : 0.3);
	}
	vec3 emit = vec3(0.0);
	bool window = near(c, window_color);
	if (window && window_seed != 0) {
		vec3 n = abs(lnrm);
		bool x_face = n.z > n.x;  // faces whose normal is +-z run along x
		uint face = x_face ? (lnrm.z > 0.0 ? 0u : 1u) : (lnrm.x > 0.0 ? 2u : 3u);
		float len = x_face ? window_bays.x : window_bays.y;
		float cols = x_face ? window_bays.z : window_bays.w;
		float a = x_face ? lpos.x : -lpos.z;
		float pier = window_grid.z;
		float bay = clamp(floor((a + len * 0.5 - pier * 0.5) / ((len - pier) / cols)), 0.0, cols - 1.0);
		float fl = lpos.y < window_grid.x ? -1.0 : min(floor((lpos.y - window_grid.x) / window_grid.y), window_grid.w - 1.0);
		uint h = pcg(uint(window_seed) ^ pcg(face + 4u * uint(bay) + 64u * uint(fl + 1.0)));
		float share = fl < 0.0 ? storefront_share : upper_share;
		if (float(h & 65535u) / 65535.0 < share) {
			float tone = float((h >> 16u) & 255u) / 255.0;
			vec3 warm = mix(vec3(1.0, 0.45, 0.16), vec3(1.0, 0.7, 0.4), tone);
			vec3 col = tone > 0.88 ? vec3(0.45, 0.62, 1.0) : warm;
			float in_floor = fl < 0.0 ? lpos.y / window_grid.x : fract((lpos.y - window_grid.x) / window_grid.y);
			emit = col * (fl < 0.0 ? 0.8 : 0.45) * mix(0.6, 1.1, in_floor) * night_glow;
		}
	}
	if (sign_emits && near(c, sign_color)) {
		emit = c * 3.0 * night_glow + c * 0.25;
	}
	float up = smoothstep(0.6, 0.9, wnrm.y);
	alb *= mix(1.0, 0.65, wetness * (0.4 + 0.6 * up));
	rough = mix(rough, 0.15, wetness * (0.3 + 0.7 * up));
	ALBEDO = alb;
	ROUGHNESS = rough;
	NORMAL = normalize((VIEW_MATRIX * vec4(projected_normal(nm, normalize(wnrm), 0.8), 0.0)).xyz);
	EMISSION = emit;
}
