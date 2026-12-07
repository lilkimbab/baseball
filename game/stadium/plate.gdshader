shader_type spatial;
render_mode cull_disabled;
// Home plate's white rubber as it is a few innings in (2026-12-06, ui2.md: it was spotless):
// the infield's soil gathered along its edges, a faint film and a few scuffs over the rest,
// and its bevelled sides brown where the dirt lies against them.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 rubber : source_color = vec3(0.93, 0.93, 0.91);
uniform vec3 dust : source_color = vec3(0.56, 0.38, 0.24);

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 f = vec2(wpos.x, -wpos.z);
	// How far in from the plate's edge (m): 17 in across, its point at the back.
	float edge = min(min(0.2159 - abs(f.x), 0.4318 - f.y), (f.y - abs(f.x)) * 0.7071);
	// Swept by the umpire, so the dust lies along the edges, in soft drifts, and the middle
	// stays white but for a faint film and a few scuffs.
	float drift = texture(grain, f * 1.7 + vec2(0.2, 0.5)).r;
	float fleck = texture(grain, f * 7.0 + vec2(0.6, 0.1)).r;
	float film = 0.06 + 0.1 * smoothstep(0.45, 0.8, drift);
	film += 0.7 * (1.0 - smoothstep(0.004, 0.035 + 0.03 * drift, edge));
	film += 0.18 * smoothstep(0.62, 0.8, fleck) * smoothstep(0.4, 0.7, drift);
	// The bevel and the sides.
	film = mix(film, 0.8, 1.0 - smoothstep(0.6, 0.95, abs(wnormal.y)));
	film = clamp(film, 0.0, 0.85);
	ALBEDO = mix(rubber, dust * 1.1, film);
	ROUGHNESS = mix(0.68, 0.95, film);
}
