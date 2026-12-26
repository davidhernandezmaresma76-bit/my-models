// EmberForge Status Effects: the tint layer. Drawn over the body before the glow, so frost can frost a character
// over and a curse can darken one (a glow on its own can only add light). Used by EmberStatus; MIT licence.
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_back, shadows_disabled;

uniform float intensity : hint_range(0.0, 1.5) = 1.0;
uniform vec4 tint : source_color = vec4(0.6, 0.85, 1.0, 0.35);
// 0 flat tint, 1 tint gathers at the edges, -1 tint gathers in the middle (facing you).
uniform float edge_bias : hint_range(-1.0, 1.0) = 0.0;
uniform float grow : hint_range(0.0, 0.1) = 0.006;
// Low-poly style: flat facets.
uniform bool low_poly = false;

void vertex() {
	VERTEX += NORMAL * grow;
}

void fragment() {
	vec3 n = NORMAL;
	if (low_poly) {
		n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	}
	float facing = abs(dot(n, VIEW));
	float edge = 1.0 - facing;
	float w = mix(1.0, edge_bias > 0.0 ? edge : facing, abs(edge_bias));
	if (low_poly) {
		w = floor(w * 3.0 + 0.5) / 3.0;
	}
	ALBEDO = tint.rgb;
	ALPHA = clamp(tint.a * w * min(intensity, 1.0), 0.0, 1.0);
}
