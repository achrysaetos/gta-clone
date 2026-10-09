shader_type spatial;
// One material for every person. Vertex color red is the body region * 16
// (see REGION in tools/blender/characters/build_characters.py), green is how far
// down the arm or leg the vertex sits. Each person differs only in instance uniforms.

uniform sampler2D detail : hint_default_white, filter_linear_mipmap;

instance uniform vec4 skin_color : source_color = vec4(0.8, 0.6, 0.45, 1.0);
instance uniform vec4 shirt_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
instance uniform vec4 pants_color : source_color = vec4(0.2, 0.25, 0.35, 1.0);
instance uniform vec4 shoes_color : source_color = vec4(0.1, 0.1, 0.1, 1.0);
instance uniform vec4 hair_color : source_color = vec4(0.15, 0.1, 0.08, 1.0);
// x: hairstyle index, y: sleeve end (0 vest .. 1 long), z: trouser end (0.5 shorts .. 1 long), w: beard.
instance uniform vec4 style = vec4(0.0, 1.0, 1.0, 0.0);

const float BEARD = 5.0;

// Bind-pose heights of the trouser waistband and the collar, scaled like vertex color blue.
uniform float waist = 0.5;
uniform float collar = 0.75;

varying flat float region;
varying float limb;
varying float height;

void vertex() {
	region = round(COLOR.r * 16.0);
	limb = COLOR.g;
	height = COLOR.b;
	if (region >= 8.0) {
		float hair = region - 8.0;
		bool shown = hair == BEARD ? style.w > 0.5 : abs(hair - style.x) < 0.5;
		if (!shown) {
			// Unused hairstyles collapse to a point: degenerate triangles, no pixels.
			VERTEX = vec3(0.0);
		}
	}
}

void fragment() {
	float d = texture(detail, UV).r;
	vec3 skin = skin_color.rgb * clamp(d / 0.55, 0.55, 1.35);
	vec3 c = skin;
	float rough = 0.7;
	if (region == 4.0) {
		c = height > collar ? skin : (height > waist ? shirt_color.rgb : pants_color.rgb);
		rough = height > collar ? rough : 0.9;
	} else if (region == 1.0) {
		c = limb <= style.y ? shirt_color.rgb : skin;
		rough = limb <= style.y ? 0.9 : rough;
	} else if (region == 2.0) {
		c = limb <= style.z ? pants_color.rgb : skin;
		rough = limb <= style.z ? 0.9 : rough;
	} else if (region == 3.0) {
		c = shoes_color.rgb;
		rough = 0.6;
	} else if (region == 6.0) {
		c = hair_color.rgb * 0.8;
	} else if (region == 7.0) {
		c = vec3(0.04);
		rough = 0.2;
	} else if (region >= 8.0) {
		c = hair_color.rgb * mix(0.6, 1.3, d);
		rough = 0.65;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
}
