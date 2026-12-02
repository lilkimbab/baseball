shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// A player's cap as an on-field fitted cap is made (the user, 2026-12-02: "make the cap more
// like a real ballplayer's; is it under-rendered?"): six panels sewn together, each seam a
// groove with a row of stitching either side; an embroidered eyelet high on each panel; a row of
// stitching round the crown above the sweatband; the bill's top stitched in eight rows parallel
// to its edge, its underside dark; the cloth a twill, its diagonal rib fading out where a pixel
// covers more than it. Drawn from the cap's UV map (tools/blender/kit.py _cap_uvs): u round the
// head (0.5 ahead, the seams every sixth), v from the button (0) to the band (1); the bill u
// across, v from the crown (1) to its edge (2).

uniform vec3 colour : source_color = vec3(0.1, 0.15, 0.35);
uniform vec3 under_colour : source_color = vec3(0.13, 0.14, 0.13);
// Real sizes (m): round the band, the crown's height, the bill's length.
uniform float band_round = 0.58;
uniform float crown_height = 0.14;
uniform float bill_length = 0.072;

varying vec3 world_normal;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// A dashed line of stitches: across (m) from the line's middle, along (m) it. The dashes even out
// to a plain line where a pixel spans more than half of one (else they shimmer), and the line to
// a faint tint where it is thinner than a pixel.
float stitches(float across, float along, float sharp) {
	float wide = max(0.0006, fwidth(across) * 0.8);
	float row = (1.0 - smoothstep(0.0003, wide, abs(across))) * mix(0.35, 1.0, sharp);
	float phase = along / 0.0032;
	float fine = 1.0 - smoothstep(0.3, 0.6, fwidth(phase));
	float dash = smoothstep(0.1, 0.25, fract(phase)) * (1.0 - smoothstep(0.75, 0.9, fract(phase)));
	return row * mix(0.6, dash, fine * sharp);
}

void fragment() {
	vec2 uv = UV;
	bool bill = uv.y > 1.0;
	// How fine a pixel is here (m): details smaller than a pixel fade to their average.
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	float pixel = max(length(dpx), length(dpy));
	float sharp = 1.0 - smoothstep(0.0006, 0.0025, pixel);
	float height = 0.0;
	float thread = 0.0;
	float shade = 1.0;
	vec3 base = colour;
	if (!bill) {
		float v = clamp(uv.y, 0.0, 1.0);
		// Round the crown at this height (the panels narrow to the button).
		float round_here = band_round * clamp(sqrt(v) * 1.05, 0.04, 1.0);
		float s = (uv.x - 0.5) * 6.0;
		float from_seam = abs(s - round(s)) / 6.0 * round_here;
		float down = v * crown_height;
		// The seam: a groove, its stitching 3.5 mm either side.
		float groove = 1.0 - smoothstep(0.0004, 0.0016, from_seam);
		height -= 0.0007 * groove;
		shade *= 1.0 - 0.3 * groove * (0.4 + 0.6 * sharp);
		thread = max(thread, stitches(from_seam - 0.0035, down, sharp));
		// Round the crown 6 mm above the band.
		float above_band = (1.0 - v) * crown_height;
		thread = max(thread, stitches(above_band - 0.006, uv.x * band_round, sharp) * step(0.02, 1.0 - v));
		// An eyelet high on each panel: an embroidered ring round a small hole.
		float panel_mid = (s - floor(s) - 0.5) / 6.0 * round_here;
		float eyelet = length(vec2(panel_mid, down - 0.3 * crown_height));
		float ring = 1.0 - smoothstep(0.0007, 0.0011, abs(eyelet - 0.0022));
		float hole = 1.0 - smoothstep(0.0009, 0.0013, eyelet);
		thread = max(thread, ring * sharp);
		height += 0.0004 * ring - 0.0008 * hole;
		shade *= 1.0 - 0.75 * hole;
	} else {
		float out_m = (uv.y - 1.0) * bill_length;
		float to_edge = bill_length - out_m;
		// Eight rows of stitching, 6 mm apart, from 5 mm inside the edge.
		float rows = 0.0;
		for (int k = 0; k < 8; k++) {
			rows = max(rows, stitches(to_edge - 0.005 - 0.006 * float(k), uv.x * 0.18, sharp));
		}
		thread = max(thread, rows);
		// The edge rolled over, a little lighter where it turns.
		height += 0.0006 * (1.0 - smoothstep(0.0, 0.003, to_edge));
		// Underneath: the visor's underside cloth.
		float under = smoothstep(0.1, -0.25, world_normal.y);
		base = mix(base, under_colour, under);
	}
	// The twill: fine diagonal ribs, measured along the cloth itself (round the crown where it is,
	// narrower toward the button), faded out before a pixel spans half of one (a moire ripple).
	float round_at = band_round * clamp(sqrt(clamp(uv.y, 0.0, 1.0)) * 1.05, 0.04, 1.0);
	vec2 metric = bill ? vec2(uv.x * 0.18, uv.y * bill_length) : vec2(uv.x * round_at, uv.y * crown_height);
	float rib_phase = (metric.x + metric.y) / 0.0011;
	float rib_fine = 1.0 - smoothstep(0.2, 0.45, fwidth(rib_phase));
	height += 0.00006 * sin(rib_phase * 6.2832) * rib_fine;
	// Stitches stand a little proud, in a thread a shade lighter than the cloth (tonal: a cap's
	// stitching is sewn in its own colour, seen close up, hardly from a few steps).
	height += 0.00035 * thread;
	vec3 thread_colour = base * 1.3 + vec3(0.02);
	base = mix(base, thread_colour, thread * (bill ? 0.28 : 0.55));
	ALBEDO = base * shade;
	// The surface tilted by the heights (bump), only where they are sharper than a pixel.
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	vec3 slope = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	if (abs(det) > 0.0) {
		NORMAL = normalize(abs(det) * NORMAL - slope * 1.5);
	}
	ROUGHNESS = mix(0.86, 0.7, thread);
	SPECULAR = 0.3;
	// Wool and polyester: a soft sheen at grazing angles.
	RIM = 0.14;
	RIM_TINT = 0.6;
}
