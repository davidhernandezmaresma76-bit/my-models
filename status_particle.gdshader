// EmberForge Status Effects: the particle look (embers, flakes, sparks, wisps, bubbles, motes). MIT licence.
// One camera-facing quad per particle; the shape is drawn here, so there are no textures to import.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// 0 soft dot, 1 spark streak, 2 six-point flake, 3 ring (bubble), 4 four-point twinkle
uniform int shape : hint_range(0, 4) = 0;
uniform float brightness = 2.5;
// Low-poly style: hard-edged diamonds and hexagons instead of soft shapes.
uniform bool low_poly = false;
// Additive particles can't be dark; curse wisps use this to draw dimmer, smokier shapes instead.
uniform float softness : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	// Billboard that keeps the particle's own scale and rotation (sparks stretch along their path via scale).
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
		INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
		INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz),
		MODEL_MATRIX[3]);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float a = 0.0;
	if (low_poly) {
		if (shape == 2 || shape == 3) {
			// hexagon
			vec2 q = abs(uv);
			float hex = max(q.x * 0.866 + q.y * 0.5, q.y);
			a = step(hex, 0.8) * (shape == 3 ? step(0.55, hex) : 1.0);
		} else {
			// diamond
			a = step(abs(uv.x) + abs(uv.y), 0.85);
		}
	} else if (shape == 0) {
		a = pow(max(0.0, 1.0 - r), 2.2 - softness * 1.4);
	} else if (shape == 1) {
		a = pow(max(0.0, 1.0 - abs(uv.x) * 3.0), 2.0) * max(0.0, 1.0 - abs(uv.y));
	} else if (shape == 2) {
		float ang = atan(uv.y, uv.x);
		float arms = pow(abs(cos(ang * 3.0)), 18.0);
		a = max(arms * max(0.0, 1.0 - r), pow(max(0.0, 1.0 - r * 2.5), 2.0));
	} else if (shape == 3) {
		a = smoothstep(0.62, 0.8, r) * smoothstep(1.0, 0.85, r) + pow(max(0.0, 1.0 - length(uv - vec2(-0.3, 0.3)) * 5.0), 2.0);
	} else {
		float cross_ = max(max(0.0, 1.0 - abs(uv.x) * 8.0) * max(0.0, 1.0 - abs(uv.y)),
			max(0.0, 1.0 - abs(uv.y) * 8.0) * max(0.0, 1.0 - abs(uv.x)));
		a = max(cross_, pow(max(0.0, 1.0 - r * 3.0), 2.0));
	}
	// COLOR comes from the particle system (colour over life, fade in and out).
	a *= COLOR.a;
	if (a < 0.003) {
		discard;
	}
	ALBEDO = COLOR.rgb * brightness * a;
}
