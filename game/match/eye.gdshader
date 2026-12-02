shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Eyes (the user, 2026-12-02: "it does not look like a person's face at all"). What makes eyes
// read as a person's, and what MakeHuman's lacked:
//  - the iris a little under half the eye's opening across (11-12 mm in an opening of 27-28),
//    the white showing on both sides; the painted iris filled the opening, and was red-brown;
//  - a Korean player's iris dark brown, nearly black a few steps away, a darker ring (the
//    limbus) round it and the pupil black;
//  - the white not white: warm, a little pink toward the corners, in shade under the upper
//    lid and its lashes (games call it eye occlusion; without it the eye looks pasted on);
//  - the cornea wet: a sharp highlight of the light (the catchlight), the white less glossy.
// The texture holds both eyeballs, each a disc round its iris: (0.707, 0.297) and (0.289, 0.709).

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform vec2 iris_a = vec2(0.707, 0.297);
uniform vec2 iris_b = vec2(0.289, 0.709);
// The painted iris's radius in the texture, and how much smaller it is drawn.
uniform float iris_radius = 0.111;
uniform float iris_shrink = 1.22;
uniform vec3 iris_colour : source_color = vec3(0.16, 0.1, 0.065);
uniform vec3 white_tint : source_color = vec3(0.93, 0.89, 0.86);
uniform float lid_shade : hint_range(0.0, 1.0) = 0.55;

varying vec3 world_normal;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 c = distance(UV, iris_a) < distance(UV, iris_b) ? iris_a : iris_b;
	vec2 d = UV - c;
	float r = length(d);
	// The iris drawn smaller, the white stretched back to meet it (no seam: the remap eases out
	// to none at twice the iris's radius).
	float r1 = iris_radius;
	float r2 = iris_radius * 1.9;
	float rs = r < r1 / iris_shrink ? r * iris_shrink : (r < r2 ? mix(r1, r2, (r - r1 / iris_shrink) / (r2 - r1 / iris_shrink)) : r);
	vec2 at = c + (r > 1e-5 ? d / r * rs : vec2(0.0));
	vec3 tex = texture(albedo_texture, at).rgb;
	// Where on the eye this is: the iris (its edge soft), the pupil, the white.
	float iris_r = iris_radius / iris_shrink;
	float in_iris = 1.0 - smoothstep(iris_r * 0.94, iris_r * 1.04, r);
	float limbus = smoothstep(iris_r * 0.7, iris_r * 0.98, r) * in_iris;
	float pupil = 1.0 - smoothstep(iris_r * 0.32, iris_r * 0.38, r);
	// The iris: the painted fibres' light and dark kept, its colour a dark brown.
	float fibre = dot(tex, vec3(0.3, 0.59, 0.11));
	vec3 iris = iris_colour * (0.55 + 1.1 * fibre);
	iris = mix(iris, iris * 0.35, limbus);
	iris = mix(iris, vec3(0.012), pupil);
	vec3 white = tex * white_tint;
	vec3 base = mix(white, iris, in_iris);
	// The upper lid's shade over the eye: the upper half of the eyeball in shadow, deepest at the
	// top, a little toward the corners too.
	float up = clamp(world_normal.y, -1.0, 1.0);
	float shade = smoothstep(-0.15, 0.55, up) * lid_shade;
	base *= 1.0 - shade;
	ALBEDO = base;
	// The cornea over the iris wet and sharp (the catchlight), the white a softer sheen.
	float cornea = 1.0 - smoothstep(iris_r * 1.05, iris_r * 1.5, r);
	ROUGHNESS = mix(0.22, 0.04, cornea);
	SPECULAR = mix(0.45, 0.6, cornea);
	SSS_STRENGTH = 0.0;
}
