shader_type spatial;
// Tiled PBR surface projected in world space along the dominant axis, so
// adjacent quads and boxes share one continuous texture. A second rotated,
// rescaled sample blended by low-frequency noise hides tiling; wetness darkens
// it, lowers roughness and pools water in noise-picked hollows.

global uniform float wetness;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
// Meters per texture repeat.
uniform float tile = 4.0;
uniform float normal_strength = 1.0;
uniform float rough_bias = 0.0;
// Painted markings: albedo becomes paint_color where the noise says the paint survives.
uniform vec4 paint_color : source_color = vec4(0.0);
// Paving joints every joint_spacing meters (0 = none).
uniform float joint_spacing = 0.0;
// 0 = absorbs no water (paint), 1 = asphalt, puddles only where puddles > 0.
uniform float porosity = 1.0;
uniform float puddles = 0.0;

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
	vec3 an = abs(wnrm);
	vec2 p = an.y > max(an.x, an.z) ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
	vec2 uv_a = p / tile;
	vec2 uv_b = rot(p / (tile * 1.37), 0.9) + vec2(0.31, 0.77);
	float n_lo = texture(macro_noise, p * 0.013).r;
	float n_hi = texture(macro_noise, p * 0.071 + 0.5).r;
	float blend = smoothstep(0.35, 0.65, n_lo);
	vec3 alb = mix(texture(albedo_tex, uv_a).rgb, texture(albedo_tex, uv_b).rgb, blend);
	vec2 uv_n = blend < 0.5 ? uv_a : uv_b;
	vec3 nm = texture(normal_tex, uv_n).rgb;
	float rough = texture(rough_tex, uv_n).r;
	alb *= tint.rgb * mix(0.82, 1.12, n_hi);
	if (paint_color.a > 0.0) {
		float keep = smoothstep(0.25, 0.45, texture(macro_noise, p * 0.9).r + n_hi * 0.3);
		alb = mix(alb, paint_color.rgb, keep * paint_color.a);
		rough = mix(rough, 0.6, keep);
	}
	if (joint_spacing > 0.0) {
		vec2 g = abs(fract(p / joint_spacing + 0.5) - 0.5) * joint_spacing;
		float joint = 1.0 - smoothstep(0.02, 0.05, min(g.x, g.y));
		alb *= 1.0 - joint * 0.45;
	}
	float up = smoothstep(0.6, 0.9, wnrm.y);
	float puddle = up * puddles * smoothstep(0.62, 0.7, n_lo * 0.6 + texture(macro_noise, p * 0.04).r * 0.6);
	float wet = wetness * porosity;
	alb *= mix(1.0, 0.55, wet * (0.6 + 0.4 * up));
	alb *= mix(1.0, 0.7, wetness * puddle);
	rough = mix(rough + rough_bias, 0.12, wet * up);
	rough = mix(rough, 0.02, wetness * puddle);
	nm = mix(nm, vec3(0.5, 0.5, 1.0), wetness * max(puddle, 0.35 * up));
	ALBEDO = alb;
	ROUGHNESS = clamp(rough, 0.02, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(projected_normal(nm, normalize(wnrm), normal_strength), 0.0)).xyz);
	SPECULAR = mix(0.5, 0.8, wetness * up);
}
