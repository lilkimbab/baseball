shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// A jersey or a pair of uniform trousers as they are made (the user, 2026-12-02: "the uniform
// feels flimsy — its texture, its design"): a knit polyester cloth (a CC0 scan of a jersey
// knit, at its real size), its folds, and on it the lettering and trim sewn on in layers of
// tackle twill — each layer a little proud of the one under it, its edge catching the light, its
// cloth a finer twill with a little more shine — the seams sunk, the buttons and patches raised.
//
// Two paintings of the garment (UniformArt, each in an off-screen viewport): its colours, and
// its relief at half the size (red: the height, 0.5 the cloth and `relief_range` metres either
// way; green: where it is twill).

uniform sampler2D art : source_color, filter_linear, repeat_disable;
uniform sampler2D relief : filter_linear, repeat_disable;
uniform vec2 relief_size = vec2(512.0, 256.0);
uniform float relief_metres_per_texel = 0.0018;
uniform float relief_range = 0.003;
// Trousers worn to the knee: nothing drawn where the painting is clear.
uniform bool cut = false;

// The folds the cloth settled into, and the shade in them (make_player.py bake_folds).
uniform bool has_folds = false;
uniform sampler2D folds : hint_normal, filter_linear_mipmap;
uniform float folds_depth = 1.0;
uniform bool has_shade = false;
uniform sampler2D shade : hint_default_white, filter_linear_mipmap;
uniform float shade_affect = 0.35;
// The folds the cloth gathers into with the hips and knees bent (make_player.py BENT_POSE, a
// batter's stance), and the shade in them: laid over the others leg by leg as each leg bends
// (bend_l, bend_r: 0 straight, 1 bent as far as the bake; match/skinned_puppet.gd). The UVs
// run across the front and the back (make_player.py make_garment): the model's left leg is the
// far half of each.
uniform bool has_bent = false;
uniform sampler2D folds_bent : hint_normal, filter_linear_mipmap;
uniform sampler2D shade_bent : hint_default_white, filter_linear_mipmap;
// (Deeper than the hanging folds: the creases of a bent knee are the ones the eye finds.)
uniform float folds_bent_depth = 1.5;
instance uniform float bend_l = 0.0;
instance uniform float bend_r = 0.0;

// The cloth's own surface, along the garment's second UV map (metres of cloth round each part):
// the knit, and the twill of the lettering; one tile every so many metres (the scans' own size).
uniform sampler2D knit : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D knit_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float knit_tile = 0.264;
uniform float knit_depth = 1.6;
uniform sampler2D twill : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float twill_tile = 0.135;
uniform float twill_depth = 1.4;
// Pinstripes woven into the trousers, along the same map.
uniform bool has_stripes = false;
uniform sampler2D stripes : source_color, filter_linear_mipmap, repeat_enable;
uniform float stripe_tile = 0.025;

uniform float roughness_cloth = 0.86;
uniform float roughness_twill = 0.7;

float height_at(vec2 uv) {
	return (texture(relief, uv).r - 0.5) * 2.0 * relief_range;
}

void fragment() {
	vec4 painted = texture(art, UV);
	if (cut && painted.a < 0.5) {
		discard;
	}
	vec3 colour = painted.rgb;
	vec2 here = texture(relief, UV).rg;
	// The relief's slope from the texels either side.
	vec2 step = vec2(1.0) / relief_size;
	float hl = height_at(UV - vec2(step.x, 0.0));
	float hr = height_at(UV + vec2(step.x, 0.0));
	float hu = height_at(UV - vec2(0.0, step.y));
	float hd = height_at(UV + vec2(0.0, step.y));
	vec2 slope = vec2(hr - hl, hd - hu) / (2.0 * relief_metres_per_texel);
	// Where a texel is smaller than a pixel the relief would only shimmer: it fades out.
	float texels_a_pixel = length(fwidth(UV) * relief_size);
	slope *= 1.0 - smoothstep(1.0, 3.0, texels_a_pixel);

	if (has_stripes) {
		vec4 s = texture(stripes, UV2 / stripe_tile);
		colour = mix(colour, s.rgb, s.a);
	}

	float twilled = here.g;
	vec3 k = texture(knit, UV2 / knit_tile).xyz * 2.0 - 1.0;
	vec3 w = texture(twill, UV2 / twill_tile).xyz * 2.0 - 1.0;
	vec2 detail = mix(k.xy * knit_depth, w.xy * twill_depth, twilled);
	// (The folds' map is compressed to its two first channels, as normal maps are: its third
	// worked out from them.)
	vec3 f = vec3(0.0, 0.0, 1.0);
	float bent = 0.0;
	if (has_bent) {
		float across = UV.x < 0.5 ? 2.0 * UV.x : 2.0 - 2.0 * UV.x;
		bent = mix(bend_r, bend_l, smoothstep(0.42, 0.58, across));
	}
	if (has_folds) {
		f.xy = texture(folds, UV).xy * 2.0 - 1.0;
		if (bent > 0.001) {
			f.xy = mix(f.xy, (texture(folds_bent, UV).xy * 2.0 - 1.0) * folds_bent_depth, bent);
		}
		f.z = sqrt(max(1.0 - dot(f.xy, f.xy), 0.0));
	}
	// Twill sewn on stiffens the cloth under it: the folds ease out across the lettering.
	float stiff = 1.0 - 0.45 * twilled;
	vec3 n = normalize(vec3(f.xy * folds_depth * stiff + detail - slope * vec2(1.0, -1.0), max(f.z, 0.2)));
	NORMAL_MAP = n * 0.5 + 0.5;

	ALBEDO = colour;
	float grain = texture(knit_arm, UV2 / knit_tile).g;
	ROUGHNESS = clamp(mix(roughness_cloth, roughness_twill, twilled) * (0.85 + 0.25 * grain), 0.3, 1.0);
	SPECULAR = 0.3;
	// The soft bright edge cloth has against the light.
	RIM = 0.16;
	RIM_TINT = 0.7;
	if (has_shade) {
		float hollow = texture(shade, UV).r;
		if (bent > 0.001) {
			hollow = mix(hollow, texture(shade_bent, UV).r, bent);
		}
		AO = mix(hollow, 1.0, 0.5 * twilled);
		AO_LIGHT_AFFECT = shade_affect;
	}
}
