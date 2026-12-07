shader_type spatial;
// Playing surface drawn from field coordinates instead of a painted texture: mown grass with
// stripes, infield dirt, warning track, foul lines and batter's boxes. Edges stay sharp at any
// distance, and changing the fence profile moves the warning track with it.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
// Fence distance from home (m) for azimuth -45..+45 degrees in one-degree steps.
uniform float fence_dist[91];
uniform float track_width = 4.5;
// Half the width of a chalk line. Lines are 3 inches wide (Field.LINE_WIDTH).
uniform float line_half_width = 0.0381;
uniform vec3 grass_light : source_color = vec3(0.19, 0.43, 0.14);
uniform vec3 grass_dark : source_color = vec3(0.14, 0.36, 0.11);
uniform vec3 dirt : source_color = vec3(0.56, 0.38, 0.24);
uniform vec3 chalk : source_color = vec3(0.94, 0.94, 0.90);
uniform vec3 apron : source_color = vec3(0.10, 0.27, 0.10);
// Mowing pattern (StadiumDef.Mow): 0 diagonal stripes, 1 checkerboard, 2 rings round home,
// 3 straight stripes. Turf (1) is artificial grass: dirt only in cut-outs round the plate,
// the mound and the bases.
uniform int mow = 0;
uniform float turf = 0.0;
// Real surfaces (CC0 scans, assets/materials): grass, infield dirt, the warning track's
// gravel. detail = 1 when they are set; without them the grain above does the work.
uniform sampler2D grass_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_nrm : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_nrm : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float detail = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 1 where |d| < half_width, with an edge aa wide.
float band(float d, float half_width, float aa) {
	return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(d));
}

vec3 hash3(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

// A trodden spot: 1 at c, falling off over r (an ellipse), with the slope of a hollow that
// deep there (added to grad).
float tread(vec2 f, vec2 c, vec2 r, float depth, inout vec2 grad) {
	vec2 q = (f - c) / r;
	float w = exp(-dot(q, q));
	grad += depth * w * 2.0 * (f - c) / (r * r);
	return w;
}

// How worn the soil is where the game is played (2026-12-06, ui2.md: the dirt, the chalk and
// the plate were spotless — "a box of colour"): the batters' back and front feet in both
// boxes, the catcher and the umpire behind the plate, the runners' path to first, the
// pitcher's landing and his push off the rubber, the bags. 0 untouched to 1 dug in; grad is
// the slope of the hollows (field metres) for the shading, pit how deep the holes dug by the
// feet are there (1 at the bottom of the deepest).
float wear_at(vec2 f, out vec2 grad, out float pit) {
	grad = vec2(0.0);
	float w = 0.0;
	pit = 0.0;
	for (int k = 0; k < 2; k++) {
		float side = k == 0 ? -1.0 : 1.0;
		float back = tread(f, vec2(side * 0.80, -0.12), vec2(0.17, 0.24), 0.035, grad);
		float front = tread(f, vec2(side * 0.86, 0.62), vec2(0.2, 0.28), 0.02, grad);
		w += 1.0 * back + 0.75 * front;
		pit += back + 0.6 * front;
		w += 0.3 * tread(f, vec2(side * 0.88, 0.22), vec2(0.42, 0.85), 0.0, grad);
	}
	w += 0.8 * tread(f, vec2(0.0, -1.05), vec2(0.5, 0.34), 0.015, grad);
	w += 0.35 * tread(f, vec2(0.0, -1.95), vec2(0.5, 0.36), 0.0, grad);
	w += 0.22 * tread(f, vec2(0.0, 0.1), vec2(1.3, 1.1), 0.0, grad);
	// Down the line to first, just outside it, where the batter runs.
	float s = (f.x + f.y) * 0.7071;
	float d = (f.x - f.y) * 0.7071;
	float lane_q = (d - 0.45) / 0.45;
	w += 0.28 * exp(-lane_q * lane_q) * smoothstep(1.5, 3.0, s) * (1.0 - smoothstep(26.0, 27.5, s));
	// The mound: the landing in front of the rubber and the push off it.
	float landing = tread(f, vec2(0.0, 17.1), vec2(0.3, 0.42), 0.03, grad);
	float push = tread(f, vec2(0.0, 18.3), vec2(0.32, 0.16), 0.025, grad);
	w += 0.9 * landing + 0.8 * push;
	pit += 0.9 * landing + 0.7 * push;
	pit = min(pit, 1.0);
	// Round the bags.
	w += 0.4 * tread(f, vec2(19.16, 19.16), vec2(0.9, 0.9), 0.0, grad);
	w += 0.4 * tread(f, vec2(0.0, 38.795), vec2(0.9, 0.9), 0.0, grad);
	w += 0.4 * tread(f, vec2(-19.16, 19.16), vec2(0.9, 0.9), 0.0, grad);
	return clamp(w, 0.0, 1.0);
}

// Spike prints where people stand and run: a cell of the ground holds one print, more likely
// the more worn it is, at a turn that faces the pitcher in the boxes. 1 inside a print (the
// pressed sole), with its raised rim as a negative edge.
float prints_at(vec2 f, float wear, out float rim) {
	rim = 0.0;
	float inside = 0.0;
	const float CELL = 0.3;
	vec2 cell = floor(f / CELL);
	for (int i = -1; i <= 1; i++) {
		for (int j = -1; j <= 1; j++) {
			vec2 id = cell + vec2(float(i), float(j));
			vec3 h = hash3(id + 17.0);
			if (h.z > wear * 0.9) {
				continue;
			}
			vec2 c = (id + 0.2 + 0.6 * h.xy) * CELL;
			float turn = (h.x - 0.5) * 2.4 + (h.y > 0.5 ? 0.0 : 3.14159);
			vec2 q = f - c;
			vec2 u = vec2(cos(turn) * q.x + sin(turn) * q.y, -sin(turn) * q.x + cos(turn) * q.y);
			// A sole 26 cm long, a little wider at the ball of the foot.
			float wide = mix(0.042, 0.05, smoothstep(-0.13, 0.08, u.y));
			float e = length(vec2(u.x / wide, u.y / 0.13));
			inside = max(inside, 1.0 - smoothstep(0.8, 1.0, e));
			rim = max(rim, smoothstep(0.85, 1.0, e) * (1.0 - smoothstep(1.0, 1.25, e)));
		}
	}
	return inside;
}

void fragment() {
	// Field coordinates: x toward first base, y toward centre field.
	vec2 f = vec2(wpos.x, -wpos.z);
	float aa = clamp(length(fwidth(f)), 0.002, 2.0);
	float r = length(f);
	float az = clamp(degrees(atan(f.x, f.y)) + 45.0, 0.0, 90.0);
	int i0 = int(floor(az));
	int i1 = min(i0 + 1, 90);
	float fence = mix(fence_dist[i0], fence_dist[i1], fract(az));
	float fair = smoothstep(-aa, aa, f.y - abs(f.x));

	// Dirt: around home, the mound, the infield skin and the warning track. The cut edges wander
	// a few centimetres, as a groundsman's do (they were drawn with a compass).
	float wob = (texture(grain, f * 0.31 + vec2(0.71, 0.29)).r - 0.5) * 0.12 + (texture(grain, f * 1.6).r - 0.5) * 0.035;
	float home_d = length(f - vec2(0.0, 0.2)) - 3.96 - wob;
	float mound_d = length(f - vec2(0.0, 17.98)) - 2.74 - wob * 0.6;
	float arc_d = length(f - vec2(0.0, 18.44)) - 28.96 - wob;
	float side_d = -(f.y - abs(f.x) + 3.0) - wob * 0.7;
	float diamond_d = abs(f.x) + abs(f.y - 19.397) - 18.4 - wob;
	float home = 1.0 - smoothstep(-aa, aa, home_d);
	float mound = 1.0 - smoothstep(-aa, aa, mound_d);
	float arc = 1.0 - smoothstep(-aa, aa, arc_d);
	float side = 1.0 - smoothstep(-aa, aa, side_d);
	float diamond = 1.0 - smoothstep(-aa, aa, diamond_d);
	float skin = arc * side * (1.0 - diamond);
	// How far into the grass from the nearest cut edge (m; for the lip of soil kicked onto it).
	float into_grass = min(min(abs(home_d), abs(mound_d)), min(min(abs(arc_d) + 9.0 * (1.0 - side), abs(side_d) + 9.0 * (1.0 - arc)), abs(diamond_d) + 9.0 * (1.0 - arc)));
	if (turf > 0.5) {
		// Turf: cut-outs round the bases only.
		float cut = 0.0;
		cut = max(cut, 1.0 - smoothstep(2.6 - aa, 2.6 + aa, length(f - vec2(19.16, 19.16))));
		cut = max(cut, 1.0 - smoothstep(2.6 - aa, 2.6 + aa, length(f - vec2(0.0, 38.795))));
		cut = max(cut, 1.0 - smoothstep(2.6 - aa, 2.6 + aa, length(f - vec2(-19.16, 19.16))));
		skin = cut;
	}
	float track = fair * smoothstep(fence - track_width - aa, fence - track_width + aa, r);
	float dirt_mask = clamp(max(max(home, mound), max(skin, track)), 0.0, 1.0);
	float beyond = fair * smoothstep(fence - aa, fence + aa, r);

	// Grass: mowing stripes (diagonal in the outfield, straight in the infield) plus patchy
	// and fine variation so it is never one flat colour.
	vec2 g = vec2(f.x + f.y, f.y - f.x) * 0.7071;
	float soft = clamp(aa * 0.25, 0.04, 0.5);
	float stripe_out = smoothstep(0.5 - soft, 0.5 + soft, abs(fract(g.x / 11.0) - 0.5) * 2.0);
	if (mow == 1) {
		float u = smoothstep(0.5 - soft, 0.5 + soft, abs(fract(g.x / 9.0) - 0.5) * 2.0);
		float v = smoothstep(0.5 - soft, 0.5 + soft, abs(fract(g.y / 9.0) - 0.5) * 2.0);
		stripe_out = abs(u - v);
	} else if (mow == 2) {
		stripe_out = smoothstep(0.5 - soft, 0.5 + soft, abs(fract(r / 8.0) - 0.5) * 2.0);
	} else if (mow == 3) {
		stripe_out = smoothstep(0.5 - soft, 0.5 + soft, abs(fract(f.x / 7.0) - 0.5) * 2.0);
	}
	float stripe_in = smoothstep(0.5 - soft, 0.5 + soft, abs(fract(f.y / 5.0) - 0.5) * 2.0);
	float stripe = mix(stripe_out, stripe_in, diamond);
	if (turf > 0.5) {
		stripe = mix(0.5, stripe, 0.35);
	}
	// Only what this pixel shows is read: grass where there is grass, soil where there is soil,
	// both along the edges between them (most of the field is one or the other; reading both
	// everywhere cost a millisecond a frame on an integrated GPU, 2026-12-02).
	// (Derivatives taken here, outside the branches below, where every pixel of a quad runs.)
	vec2 fdx = dFdx(f);
	vec2 fdy = dFdy(f);
	bool has_grass = dirt_mask < 0.999;
	// (The on-deck circles are soil in the grass too.)
	float deck_r = length(vec2(abs(f.x) - 11.28, f.y + 3.96));
	float on_deck = 1.0 - smoothstep(0.762 - aa, 0.762 + aa, deck_r);
	bool has_soil = dirt_mask > 0.001 || on_deck > 0.001;
	float patches = textureGrad(grain, f * 0.03, fdx * 0.03, fdy * 0.03).r;
	vec3 grass = vec3(0.0);
	if (has_grass) {
		float blades = textureGrad(grain, f * 0.85, fdx * 0.85, fdy * 0.85).r;
		grass = mix(grass_dark, grass_light, stripe) * (0.84 + 0.26 * patches) * (0.88 + 0.24 * blades);
		if (detail > 0.5) {
			// Each scan is used as its pattern only (the texture over its own average), so the
			// park's own greens and its clay keep their colours and the mowing shows through.
			vec3 g_avg = textureLod(grass_tex, vec2(0.5), 10.0).rgb + vec3(0.001);
			vec3 g_fine = textureGrad(grass_tex, f * 0.42, fdx * 0.42, fdy * 0.42).rgb / g_avg;
			vec3 g_broad = textureGrad(grass_tex, f * 0.047 + vec2(0.37, 0.11), fdx * 0.047, fdy * 0.047).rgb / g_avg;
			grass = mix(grass_dark, grass_light, stripe) * mix(vec3(1.0), g_fine, 0.8) * mix(vec3(1.0), g_broad, 0.4) * (0.9 + 0.2 * patches);
		}
		// The lip: soil thrown onto the first hand's breadth of grass, thinner further in.
		float lip = (1.0 - smoothstep(0.0, 0.32, into_grass)) * (0.55 + 0.45 * textureGrad(grain, f * 2.3, fdx * 2.3, fdy * 2.3).r);
		grass = mix(grass, mix(grass * 0.8, dirt * 0.7, 0.45), lip * 0.7);
	}
	float grit = textureGrad(grain, f * 1.9, fdx * 1.9, fdy * 1.9).r;
	vec3 soil = vec3(0.0);
	float wear = 0.0;
	vec2 wear_grad = vec2(0.0);
	float print_mark = 0.0;
	float pit = 0.0;
	if (has_soil) {
		float clumps = textureGrad(grain, f * 0.11 + vec2(3.7, 1.3), fdx * 0.11, fdy * 0.11).r;
		soil = dirt * (0.82 + 0.26 * clumps) * (0.88 + 0.24 * grit);
		if (detail > 0.5) {
			vec3 d_avg = textureLod(dirt_tex, vec2(0.5), 10.0).rgb + vec3(0.001);
			vec3 d_fine = textureGrad(dirt_tex, f * 0.31, fdx * 0.31, fdy * 0.31).rgb / d_avg;
			vec3 d_broad = textureGrad(dirt_tex, f * 0.04 + vec2(0.13, 0.57), fdx * 0.04, fdy * 0.04).rgb / d_avg;
			soil = dirt * mix(vec3(1.0), d_fine, 0.85) * mix(vec3(1.0), d_broad, 0.4) * (0.9 + 0.16 * clumps);
			if (track > 0.001) {
				vec3 v_avg = textureLod(gravel_tex, vec2(0.5), 10.0).rgb + vec3(0.001);
				vec3 crushed = dirt * 0.92 * (textureGrad(gravel_tex, f * 0.55, fdx * 0.55, fdy * 0.55).rgb / v_avg);
				soil = mix(soil, crushed, track * (1.0 - max(max(home, mound), skin)) * 0.85);
			}
		}
		// Watered by the groundsmen in patches, the circle round the plate most.
		float damp = smoothstep(0.52, 0.78, textureGrad(grain, f * 0.055 + vec2(0.4, 0.8), fdx * 0.055, fdy * 0.055).r);
		soil *= mix(1.0, 0.88, damp) * mix(1.0, 0.94, home);
		// Trodden: packed and darker, a little redder, the grain flattened; spike prints in it.
		if (r < 45.0) {
			wear = wear_at(f, wear_grad, pit);
			if (wear > 0.02) {
				soil = mix(soil, soil * vec3(0.8, 0.72, 0.68), wear * 0.85);
				// The holes the feet dig: damp and dark at the bottom, the loose dry soil they
				// threw out lighter round them, in lumps.
				float lumps = textureGrad(grain, f * 6.0 + vec2(0.5, 0.1), fdx * 6.0, fdy * 6.0).r;
				float hole = smoothstep(0.35, 0.9, pit);
				float loose = smoothstep(0.05, 0.22, pit) * (1.0 - smoothstep(0.3, 0.6, pit));
				soil *= mix(1.0, 0.74, hole * (0.75 + 0.25 * lumps));
				soil = mix(soil, soil * vec3(1.2, 1.16, 1.1), loose * smoothstep(0.3, 0.7, lumps));
				float lip_of_print = 0.0;
				print_mark = prints_at(f, wear, lip_of_print);
				soil *= 1.0 - 0.22 * print_mark;
				soil *= 1.0 + 0.14 * lip_of_print;
			}
		}
	}
	vec3 colour = mix(grass, soil, dirt_mask);

	// Chalk: foul lines out to the fence, and the two batter's boxes.
	float in_play = 1.0 - smoothstep(fence - aa, fence + aa, r);
	// The foul lines' outer edges run through the apex of home plate.
	float half_line = line_half_width;
	// They are chalked from the front of the batter's boxes out (none inside a box, none
	// between the box and the plate).
	float foul_line = band((abs(f.x) - f.y) * 0.7071 + half_line, half_line, aa) * step(1.131, f.y) * in_play;
	// Batter's boxes: 4 ft by 6 ft, 6 in from the plate, centred on its middle.
	vec2 q = abs(vec2(abs(f.x) - 0.978, f.y - 0.216)) - vec2(0.61, 0.915);
	float box_edge = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
	float boxes = band(box_edge + half_line, half_line, aa);
	// Catcher's box: 43 in wide, from the back of the batter's boxes to 8 ft behind the apex.
	float behind = step(f.y, -0.699) * step(-2.438, f.y);
	float catcher = band(abs(f.x) - 0.546 + half_line, half_line, aa) * behind;
	catcher = max(catcher, band(f.y + 2.438 - half_line, half_line, aa) * step(abs(f.x), 0.546));
	// Along and away from the lines: s down the line from home, d out into foul ground.
	float s = (abs(f.x) + f.y) * 0.7071;
	float d = (abs(f.x) - f.y) * 0.7071;
	// Coaches' boxes: 20 by 10 ft, 15 ft out from the line, the far end level with the bag.
	vec2 cq = abs(vec2(s - (27.432 - 3.048), d - (4.572 + 1.524))) - vec2(3.048, 1.524);
	float coach_edge = length(max(cq, vec2(0.0))) + min(max(cq.x, cq.y), 0.0);
	float coaches = band(coach_edge + half_line, half_line, aa);
	// The first-base running lane: 3 ft wide outside the line over the last 45 ft, its outer
	// line and the mark where it starts.
	float lane_side = step(0.0, f.x);
	float lane = band(d - 0.914 + half_line, half_line, aa) * step(13.716, s) * step(s, 27.432) * lane_side;
	lane = max(lane, band(s - 13.716, half_line, aa) * step(0.0, d) * step(d, 0.914) * lane_side);
	// On-deck circles: 5 ft across, 37 ft either side of the line home to second.
	colour = mix(colour, soil * 0.8, on_deck * 0.85);
	float deck_ring = band(deck_r - 0.762 + half_line, half_line, aa);
	// Chalk is powder: it lies thicker and thinner, is rubbed out where the feet go and takes
	// the soil's colour where it is trodden.
	float powder = 0.55 + 0.45 * smoothstep(0.25, 0.7, textureGrad(grain, f * 5.0 + vec2(0.3, 0.6), fdx * 5.0, fdy * 5.0).r);
	float rubbed = (1.0 - smoothstep(0.3, 0.8, wear)) * (1.0 - 0.8 * print_mark);
	// The box lines a few innings in: the inside and back lines broken where the batters dig
	// in and rub them out, the front where they stride, the catcher's lines where he squats.
	float ax = abs(f.x);
	float scuff = exp(-pow((f.y + 0.15) / 0.45, 2.0)) * (1.0 - smoothstep(0.08, 0.2, abs(ax - 0.368)));
	scuff = max(scuff, exp(-pow((ax - 0.78) / 0.38, 2.0)) * (1.0 - smoothstep(0.08, 0.2, abs(f.y + 0.699))));
	scuff = max(scuff, 0.7 * exp(-pow((ax - 0.9) / 0.3, 2.0)) * (1.0 - smoothstep(0.08, 0.2, abs(f.y - 1.131))));
	scuff = max(scuff, 0.6 * exp(-pow((f.y + 1.05) / 0.4, 2.0)) * (1.0 - smoothstep(0.08, 0.2, abs(ax - 0.546))));
	float smear = 0.0;
	if (scuff > 0.01) {
		// Gaps a hand or two long with soft ends, what is left thinner, and the powder pushed
		// a little way into the soil either side.
		float broken = textureGrad(grain, f * 1.6 + vec2(0.9, 0.2), fdx * 1.6, fdy * 1.6).r;
		float flecks = textureGrad(grain, f * 6.0 + vec2(0.3, 0.4), fdx * 6.0, fdy * 6.0).r;
		float gone = smoothstep(0.4, 0.6, broken * 0.9 + flecks * 0.12);
		rubbed *= 1.0 - scuff * mix(0.3, 1.0, gone);
		// Where it is gone, it was pushed out into the soil a hand's breadth.
		float off_line = min(abs(box_edge + half_line), abs(abs(f.x) - 0.546 + half_line) + 9.0 * (1.0 - behind));
		float near_line = 1.0 - smoothstep(half_line * 0.5, half_line * 3.0, off_line);
		smear = scuff * gone * near_line * 0.2 * (0.55 + 0.45 * flecks);
	}
	float chalk_amount = clamp(max(max(max(foul_line, boxes), catcher), max(max(coaches, lane), deck_ring)), 0.0, 1.0);
	vec3 chalk_here = mix(chalk * (0.9 + 0.1 * grit), soil, 0.1 + 0.35 * wear);
	colour = mix(colour, chalk_here, max(chalk_amount * 0.92 * powder * rubbed, smear));
	colour = mix(colour, apron, beyond);

	ALBEDO = colour;
	// Mown grass lies over: the lighter stripes are the ones laid away from the eye, a
	// little glossier.
	ROUGHNESS = mix(mix(0.93, 0.82, stripe), 0.97 - 0.1 * wear, dirt_mask);
	// The dug holes as hollows in the light (field y is the world's -z).
	if (wear > 0.02) {
		vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		vec3 tilted = normalize(up + vec3(-wear_grad.x, 0.0, wear_grad.y) * dirt_mask);
		NORMAL = normalize((VIEW_MATRIX * vec4(tilted, 0.0)).xyz);
	}
	if (detail > 0.5) {
		vec3 n_grass = has_grass ? textureGrad(grass_nrm, f * 0.42, fdx * 0.42, fdy * 0.42).rgb : vec3(0.5, 0.5, 1.0);
		vec3 n_soil = has_soil ? textureGrad(dirt_nrm, f * 0.31, fdx * 0.31, fdy * 0.31).rgb : vec3(0.5, 0.5, 1.0);
		NORMAL_MAP = mix(n_grass, n_soil, dirt_mask);
		NORMAL_MAP_DEPTH = mix(1.3, 0.9, dirt_mask);
	} else {
		NORMAL_MAP = texture(grain_normal, f * 0.7).rgb;
		NORMAL_MAP_DEPTH = mix(0.9, 0.5, dirt_mask);
	}
}
