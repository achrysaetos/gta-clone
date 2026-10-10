shader_type spatial;
// Shared material of every baked asset. Vertex color carries the palette color
// (RGB, linear) and roughness (A). Wall colors pick up a world-projected detail
// texture whose hue comes from the palette. On backdrop buildings, WindowDark
// panes light up at night: a pane's grid cell (face, bay, floor) and the
// building's seed decide whether it is lit, the same way Materials.window_lit does.

#include "res://src/world/shaders/projection.gdshaderinc"

global uniform float wetness;
global uniform float night_glow;

uniform sampler2D brick_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D brick_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D concrete_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D concrete_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foliage_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D foliage_normal : hint_normal, filter_linear_mipmap, repeat_enable;
// Palette colors (linear) per detail class, up to four each; unused slots are -1.
uniform vec3 brick_colors[4];
uniform vec3 plaster_colors[4];
uniform vec3 concrete_colors[4];
uniform vec3 foliage_colors[4];
// Mean color of each detail texture, so the detail keeps the palette hue.
uniform vec3 brick_avg = vec3(0.5);
uniform vec3 plaster_avg = vec3(0.5);
uniform vec3 concrete_avg = vec3(0.5);
uniform vec3 foliage_avg = vec3(0.5);
uniform vec3 window_color;
uniform vec3 sign_color;
uniform float brick_tile = 2.4;
uniform float plaster_tile = 3.0;
uniform float concrete_tile = 3.0;
uniform float foliage_tile = 1.5;
// Metres a crown leans at 3 m above its base in calm weather; rain doubles it.
uniform float wind_sway = 0.03;
uniform float upper_share = 0.38;
uniform float storefront_share = 0.8;
uniform bool sign_emits = false;
// Keeps the followed actor in view among imported towers (NycView).
// slice_mode 0: within slice_center.w meters and on the camera's side of the
// actor, nothing above slice_height draws. slice_mode 1: inside a cylinder of
// radius slice_center.w around the ray from the actor to the camera, walls
// fade to a dither that keeps fade_floor of the pixels at the axis.
uniform bool slice_on = false;
uniform int slice_mode = 0;
uniform vec4 slice_center = vec4(0.0);
uniform vec3 slice_to_cam = vec3(0.0, 0.0, 1.0);
uniform float slice_height = 3.0;
// Fade mode: the cylinder widens by fade_spread meters per meter toward the
// camera, and up to four more actors (xyz, radius; radius 0 = unused) get
// their own narrower cylinders.
uniform float fade_spread = 0.0;
uniform vec4 fade_extra[4];
uniform float fade_floor = 0.12;
// How much of the fade applies to this instance: NycView ramps it to 1 on
// towers that stand between an actor and the camera, so a tower beside the
// sight line never shows the cone's edge.
instance uniform float fade_gate = 1.0;

// 0 disables window lighting (props, the shop).
instance uniform int window_seed = 0;
// ground_h, floor_h, pier, floors. floors < 0: generated facades (NYC) whose
// window faces carry their cell in UV (meters along the facade, floor; -1 is
// the storefront).
instance uniform vec4 window_grid = vec4(0.0);
// width (x), depth (z), bays across x faces, bays across z faces
instance uniform vec4 window_bays = vec4(0.0);

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 lpos;
varying vec3 lnrm;

uint pcg(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

bool near(vec3 c, vec3 ref) {
	vec3 d = c - ref;
	return dot(d, d) < 0.00004;
}

// Share of pixels kept at rel from an actor inside its fade cylinder.
float fade_keep(vec3 rel, float r) {
	float along = dot(rel, slice_to_cam);
	if (along < 0.5) return 1.0;
	float radius = r + along * fade_spread;
	float lateral = length(rel - slice_to_cam * along);
	return mix(fade_floor, 1.0, smoothstep(radius * 0.45, radius, lateral));
}

bool in_class(vec3 c, vec3 refs[4]) {
	for (int i = 0; i < 4; i++) {
		if (near(c, refs[i])) return true;
	}
	return false;
}

void vertex() {
	if (in_class(COLOR.rgb, foliage_colors)) {
		float lift = clamp(VERTEX.y - 1.2, 0.0, 3.0);
		vec2 base = MODEL_MATRIX[3].xz;
		float t = TIME * 1.3 + dot(base, vec2(0.37, 0.21));
		float flutter = sin(TIME * 4.7 + dot(VERTEX, vec3(3.1, 2.3, 2.7))) * 0.25;
		vec2 lean = vec2(sin(t) + 0.4 * sin(t * 2.3), cos(t * 0.8)) * (1.0 + flutter);
		VERTEX.xz += lean * lift * wind_sway * (1.0 + wetness);
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lpos = VERTEX;
	lnrm = NORMAL;
}

void fragment() {
	if (slice_on) {
		vec3 rel = wpos - slice_center.xyz;
		if (slice_mode == 0) {
			if (wpos.y > slice_height && length(rel.xz) < slice_center.w && dot(rel.xz, slice_to_cam.xz) > -2.0) {
				discard;
			}
		} else {
			float keep = fade_keep(rel, slice_center.w);
			for (int i = 0; i < 4; i++) {
				if (fade_extra[i].w > 0.0) {
					keep = min(keep, fade_keep(wpos - fade_extra[i].xyz, fade_extra[i].w));
				}
			}
			keep = mix(1.0, keep, fade_gate);
			const float BAYER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
			ivec2 px = ivec2(FRAGCOORD.xy) % 4;
			if (keep < 1.0 && (BAYER[px.y * 4 + px.x] + 0.5) / 16.0 > keep) {
				discard;
			}
		}
	}
	vec3 c = COLOR.rgb;
	float rough = COLOR.a;
	vec2 p = projected_uv(wpos, wnrm);
	vec3 alb = c;
	vec2 slope = vec2(0.0);
	float tile = 0.0;
	bool brick = in_class(c, brick_colors);
	bool plaster = !brick && in_class(c, plaster_colors);
	bool concrete = !brick && !plaster && in_class(c, concrete_colors);
	bool foliage = !brick && !plaster && !concrete && in_class(c, foliage_colors);
	if (brick || plaster || concrete || foliage) {
		vec2 uv = p / (brick ? brick_tile : (plaster ? plaster_tile : (concrete ? concrete_tile : foliage_tile)));
		vec3 d;
		vec3 avg;
		if (brick) {
			d = texture(brick_albedo, uv).rgb; avg = brick_avg; slope = normal_slope(texture(brick_normal, uv).rgb);
		} else if (plaster) {
			d = texture(plaster_albedo, uv).rgb; avg = plaster_avg; slope = normal_slope(texture(plaster_normal, uv).rgb) * 0.3;
		} else if (concrete) {
			d = texture(concrete_albedo, uv).rgb; avg = concrete_avg; slope = normal_slope(texture(concrete_normal, uv).rgb) * 0.3;
		} else {
			d = texture(foliage_albedo, uv).rgb; avg = foliage_avg; slope = normal_slope(texture(foliage_normal, uv).rgb) * 0.7;
		}
		float lum = dot(d, vec3(0.333)) / max(dot(avg, vec3(0.333)), 0.02);
		alb = c * clamp(mix(1.0, lum, brick ? 0.9 : (foliage ? 0.7 : 0.4)), 0.35, 1.8);
	}
	vec3 emit = vec3(0.0);
	bool window = near(c, window_color);
	if (window && window_seed != 0 && window_grid.w < 0.0) {
		float fl = UV.y;
		if (fl > -1.5) {
			float bay = floor(UV.x / window_grid.z);
			uint h = pcg(uint(window_seed) ^ pcg(uint(bay) * 131u + 64u * uint(fl + 1.0)));
			float share = fl < 0.0 ? storefront_share : upper_share;
			if (float(h & 65535u) / 65535.0 < share) {
				float tone = float((h >> 16u) & 255u) / 255.0;
				vec3 warm = mix(vec3(1.0, 0.45, 0.16), vec3(1.0, 0.7, 0.4), tone);
				vec3 col = tone > 0.85 ? vec3(0.45, 0.62, 1.0) : warm;
				emit = col * (fl < 0.0 ? 0.8 : 0.5) * night_glow;
			}
		}
	} else if (window && window_seed != 0) {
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
	NORMAL = normalize((VIEW_MATRIX * vec4(projected_normal(slope, normalize(wnrm), 0.8), 0.0)).xyz);
	EMISSION = emit;
}
