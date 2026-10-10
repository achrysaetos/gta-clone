shader_type spatial;
// One material for every person. Vertex color red is the body region * 16
// (see REGION in tools/blender/characters/build_characters.py), green is how far
// down the arm, leg or skirt the vertex sits, blue the bind-pose height. UV2 is
// the bind-pose position across and through the body. Each person differs only
// in instance uniforms.

uniform sampler2D detail : hint_default_white, filter_linear_mipmap;

instance uniform vec4 skin_color : source_color = vec4(0.8, 0.6, 0.45, 1.0);
instance uniform vec4 shirt_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
instance uniform vec4 pants_color : source_color = vec4(0.2, 0.25, 0.35, 1.0);
instance uniform vec4 shoes_color : source_color = vec4(0.1, 0.1, 0.1, 1.0);
instance uniform vec4 hair_color : source_color = vec4(0.15, 0.1, 0.08, 1.0);
// Garment drawn over the shirt (undershirt, vest, apron), and the hat.
instance uniform vec4 accent_color : source_color = vec4(0.9, 0.9, 0.9, 1.0);
instance uniform vec4 hat_color : source_color = vec4(0.1, 0.1, 0.1, 1.0);
// x: hairstyle index, y: sleeve end (0 vest .. 1 long), z: trouser end (0.5 shorts .. 1 long), w: beard.
instance uniform vec4 style = vec4(0.0, 1.0, 1.0, 0.0);
// x: garment (HumanoidRig.GARMENTS), y: hat (HumanoidRig.HATS), z: skirt shown.
instance uniform vec4 outfit = vec4(0.0);

const float SKIRT = 5.0;
const float HAIR = 8.0;
const float BEARD = 5.0;
// Hats follow the six hairstyles.
const float HAT = 14.0;
const float JACKET = 1.0;
const float VEST = 2.0;
const float APRON = 3.0;
const float DRESS = 4.0;

// Bind-pose heights of the trouser waistband and the collar, scaled like vertex color blue.
uniform float waist = 0.5;
uniform float collar = 0.75;

varying flat float region;
varying float limb;
varying float height;
varying vec2 bind_pos;

void vertex() {
	region = round(COLOR.r * 16.0);
	limb = COLOR.g;
	height = COLOR.b;
	bind_pos = (UV2 - 0.5) * 2.0;
	bool shown = true;
	if (region >= HAT) {
		shown = abs(region - HAT + 1.0 - outfit.y) < 0.5;
	} else if (region >= HAIR) {
		float hair = region - HAIR;
		shown = hair == BEARD ? style.w > 0.5 : abs(hair - style.x) < 0.5;
	} else if (region == SKIRT) {
		shown = outfit.z > 0.5;
	}
	if (!shown) {
		// Unworn pieces collapse to a point: degenerate triangles, no pixels.
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float d = texture(detail, UV).r;
	vec3 skin = skin_color.rgb * clamp(d / 0.55, 0.55, 1.35);
	vec3 c = skin;
	float rough = 0.7;
	bool front = bind_pos.y < -0.02;
	float across = abs(bind_pos.x);
	vec3 lower = outfit.x == DRESS ? shirt_color.rgb : pants_color.rgb;
	if (region == 4.0) {
		// A jacket hangs below the waistband.
		float hem = outfit.x == JACKET ? waist - 0.05 : waist;
		c = height > collar ? skin : (height > hem ? shirt_color.rgb : lower);
		rough = height > collar ? rough : 0.9;
		if (outfit.x == JACKET && front && across < 0.05 && height > hem && height < collar) {
			c = accent_color.rgb;
		}
		if (outfit.x == VEST && height > waist && height < collar - 0.02) {
			float band = fract((height - waist) / 0.075);
			c = band > 0.3 && band < 0.62 ? vec3(0.8) : accent_color.rgb;
			rough = band > 0.3 && band < 0.62 ? 0.3 : 0.8;
		}
		if (outfit.x == VEST && abs(height - waist) < 0.008) {
			c = vec3(0.05);
		}
	} else if (region == 1.0) {
		c = limb <= style.y ? shirt_color.rgb : skin;
		rough = limb <= style.y ? 0.9 : rough;
	} else if (region == 2.0) {
		c = limb <= style.z ? pants_color.rgb : skin;
		rough = limb <= style.z ? 0.9 : rough;
	} else if (region == 3.0) {
		c = shoes_color.rgb;
		rough = 0.6;
	} else if (region == SKIRT) {
		c = lower;
		rough = 0.9;
	} else if (region == 6.0) {
		c = hair_color.rgb * 0.8;
	} else if (region == 7.0) {
		c = vec3(0.04);
		rough = 0.2;
	} else if (region >= HAT) {
		c = hat_color.rgb * mix(0.85, 1.1, d);
		rough = 0.8;
	} else if (region >= HAIR) {
		c = hair_color.rgb * mix(0.6, 1.3, d);
		rough = 0.65;
	}
	// The apron covers the front from mid-chest to the knee, trunk and thighs alike.
	if (outfit.x == APRON && front && across < 0.14 && height < collar - 0.06 && height > 0.24
			&& (region == 4.0 || region == 2.0 || region == SKIRT)) {
		c = accent_color.rgb;
		rough = 0.9;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
}
