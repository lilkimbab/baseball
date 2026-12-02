shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// The belt (the user, 2026-12-02: the uniform looked flimsy; the belt shone like black plastic):
// a leather belt with a dull grain, the trousers' belt loops over it — two either side of the
// buckle, two at the back either side of one in the middle, one at each hip — each a band of the
// trousers' cloth standing a little proud of the leather. Laid out along the trousers' front/back
// map (u across the front half, then the back half; `across_m` metres each).

uniform vec3 leather : source_color = vec3(0.05, 0.05, 0.06);
uniform vec3 cloth : source_color = vec3(0.93, 0.93, 0.94);
uniform float across_m = 0.45;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grain_tile = 0.16;
uniform sampler2D knit : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float knit_tile = 0.264;

// The loops' middles, in metres from the middle of the front or the back.
const float FRONT_LOOPS[4] = float[4](-0.1, 0.1, -0.185, 0.185);
const float BACK_LOOPS[3] = float[3](0.0, -0.11, 0.11);

void fragment() {
	bool front = UV.x < 0.5;
	float x = (front ? UV.x : UV.x - 0.5) * 2.0 * across_m - across_m * 0.5;
	float d = 1e9;
	float side = 1.0;
	if (front) {
		for (int i = 0; i < 4; i++) {
			float at = FRONT_LOOPS[i];
			if (abs(x - at) < d) { d = abs(x - at); side = sign(x - at); }
		}
	} else {
		for (int i = 0; i < 3; i++) {
			float at = BACK_LOOPS[i];
			if (abs(x - at) < d) { d = abs(x - at); side = sign(x - at); }
		}
	}
	const float HALF = 0.0065;
	float soft = max(fwidth(x), 0.0006);
	float loop = 1.0 - smoothstep(HALF - soft, HALF + soft, d);
	// The loop's edges: 2 mm of cloth over the leather.
	float slope = (smoothstep(HALF + 0.0015, HALF - 0.0015, d) - smoothstep(HALF + 0.0015, HALF - 0.0015, d + 0.0005)) * 0.002 / 0.0005;
	vec3 g = texture(grain, UV2 / grain_tile).xyz * 2.0 - 1.0;
	vec3 k = texture(knit, UV2 / knit_tile).xyz * 2.0 - 1.0;
	vec2 detail = mix(g.xy * 0.7, k.xy * 1.4, loop);
	vec3 n = normalize(vec3(detail + vec2(slope * side * (front ? 1.0 : -1.0), 0.0), 1.0));
	NORMAL_MAP = n * 0.5 + 0.5;
	ALBEDO = mix(leather, cloth, loop);
	// Leather a season old: a soft sheen, not a shine.
	ROUGHNESS = mix(0.7, 0.86, loop);
	SPECULAR = mix(0.32, 0.3, loop);
	RIM = 0.1 * loop;
	RIM_TINT = 0.7;
}
