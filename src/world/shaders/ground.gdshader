shader_type spatial;
// Tiled PBR surface projected in world space along the dominant axis, so
// adjacent quads and boxes share one continuous texture. A second rotated,
// rescaled sample blended by low-frequency noise hides tiling; wetness darkens
// it, lowers roughness and pools water in noise-picked hollows.

#include "res://src/world/shaders/projection.gdshaderinc"

global uniform float wetness;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
// Meters per texture repeat.
uniform float tile = 4.0;
uniform float normal_strength = 1.0;
// Painted markings: albedo becomes paint_color where the noise says the paint survives.
uniform vec4 paint_color : source_color = vec4(0.0);
// Paving joints every joint_spacing meters (0 = none).
uniform float joint_spacing = 0.0;
// 0 = absorbs no water (paint), 1 = asphalt, puddles only where puddles > 0.
uniform float porosity = 1.0;
uniform float puddles = 0.0;
// Patches of a second texture (weeds on bare ground) over overlay_share of the area.
uniform sampler2D overlay_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float overlay_share = 0.0;
uniform float overlay_tile = 2.5;
uniform vec4 overlay_tint : source_color = vec4(1.0);
// 1 keeps the photo's colour, 0 greys it (before tint).
uniform float saturation = 1.0;

const float B_ANGLE = 0.9;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec2 rot(vec2 p, float a) {
	float c = cos(a), s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void fragment() {
	vec2 p = projected_uv(wpos, wnrm);
	vec2 uv_a = p / tile;
	vec2 uv_b = rot(p / (tile * 1.37), B_ANGLE) + vec2(0.31, 0.77);
	float n_lo = texture(macro_noise, p * 0.013).r;
	float n_hi = texture(macro_noise, p * 0.071 + 0.5).r;
	float blend = smoothstep(0.35, 0.65, n_lo);
	vec3 alb = mix(texture(albedo_tex, uv_a).rgb, texture(albedo_tex, uv_b).rgb, blend);
	// The second sample is rotated, so its slope is rotated back into p.
	vec2 slope = mix(normal_slope(texture(normal_tex, uv_a).rgb), rot(normal_slope(texture(normal_tex, uv_b).rgb), -B_ANGLE), blend);
	float rough = mix(texture(rough_tex, uv_a).r, texture(rough_tex, uv_b).r, blend);
	alb = mix(vec3(dot(alb, vec3(0.299, 0.587, 0.114))), alb, saturation);
	alb *= tint.rgb * mix(0.82, 1.12, n_hi);
	if (overlay_share > 0.0) {
		float n_patch = texture(macro_noise, p * 0.03 + vec2(0.2, 0.6)).r * 0.75 + n_hi * 0.25;
		float edge = 1.0 - overlay_share;
		float m = smoothstep(edge - 0.06, edge + 0.06, n_patch);
		alb = mix(alb, texture(overlay_tex, p / overlay_tile).rgb * overlay_tint.rgb, m);
		rough = mix(rough, 0.95, m);
	}
	if (paint_color.a > 0.0) {
		// Lightly worn: thin spots keep most of the paint, and the asphalt's grain
		// shows through faintly. Full wear-through against near-black asphalt read
		// as black blotches.
		float wear = texture(macro_noise, p * 0.9).r + n_hi * 0.3;
		float keep = mix(0.7, 1.0, smoothstep(0.3, 0.5, wear));
		float grit = mix(0.82, 1.0, smoothstep(0.03, 0.15, dot(alb, vec3(0.333))));
		alb = mix(alb, paint_color.rgb * grit, keep * paint_color.a);
		rough = mix(rough, 0.6, keep);
		slope *= 1.0 - 0.7 * keep;
	}
	if (joint_spacing > 0.0) {
		vec2 g = abs(fract(p / joint_spacing + 0.5) - 0.5) * joint_spacing;
		float joint = 1.0 - smoothstep(0.02, 0.05, min(g.x, g.y));
		alb *= 1.0 - joint * 0.45;
	}
	float up = smoothstep(0.6, 0.9, wnrm.y);
	if (wetness > 0.0) {
		float puddle = up * puddles * smoothstep(0.56, 0.64, n_lo * 0.6 + texture(macro_noise, p * 0.04).r * 0.6);
		float wet = wetness * porosity;
		alb *= mix(1.0, 0.42, wet * (0.6 + 0.4 * up));
		alb *= mix(1.0, 0.7, wetness * puddle);
		rough = mix(rough, 0.2, wet * up);
		rough = mix(rough, 0.02, wetness * puddle);
		slope *= 1.0 - wetness * max(puddle, 0.35 * up);
	}
	ALBEDO = alb;
	ROUGHNESS = clamp(rough, 0.02, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(projected_normal(slope, normalize(wnrm), normal_strength), 0.0)).xyz);
	SPECULAR = 0.5 + 0.3 * wetness * up;
}
