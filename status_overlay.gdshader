// EmberForge Status Effects: one overlay shader, six looks (burn, frost, shock, curse, poison, holy).
// Put it on a MeshInstance3D's "Material Overlay" (or use EmberStatus.apply()). Works on any mesh, skinned or not.
// Made with EmberForge (miacatt.itch.io/emberforge-suite-pro). MIT licence: use it in anything.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

// 0 burn, 1 frost, 2 shock, 3 curse, 4 poison, 5 holy
uniform int mode : hint_range(0, 5) = 0;
uniform float intensity : hint_range(0.0, 1.5) = 1.0;
uniform vec3 core_color : source_color = vec3(1.0, 0.976, 0.871);
uniform vec3 primary_color : source_color = vec3(1.0, 0.322, 0.0);
uniform vec3 secondary_color : source_color = vec3(0.62, 0.055, 0.0);
// How far the glow shell sits outside the mesh, in metres.
uniform float grow : hint_range(0.0, 0.1) = 0.012;
// Pattern size. Raise it for small characters, lower it for giants.
uniform float pattern_scale : hint_range(0.1, 10.0) = 1.0;
uniform float brightness : hint_range(0.0, 4.0) = 1.85;
// Low-poly style: flat facets and three hard colour bands instead of smooth gradients.
uniform bool low_poly = false;
// A short flash when the status lands (EmberStatus sets it to 1 and lets it fall back to 0).
uniform float flash : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_local;
// One position per triangle (the first vertex's), so the low-poly style colours each face as one solid facet.
varying flat vec3 v_facet;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float gnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 ga = normalize(hash22(i) * 2.0 - 1.0);
	vec2 gb = normalize(hash22(i + vec2(1.0, 0.0)) * 2.0 - 1.0);
	vec2 gc = normalize(hash22(i + vec2(0.0, 1.0)) * 2.0 - 1.0);
	vec2 gd = normalize(hash22(i + vec2(1.0, 1.0)) * 2.0 - 1.0);
	float va = dot(ga, f);
	float vb = dot(gb, f - vec2(1.0, 0.0));
	float vc = dot(gc, f - vec2(0.0, 1.0));
	float vd = dot(gd, f - vec2(1.0, 1.0));
	return 0.5 + 0.5 * mix(mix(va, vb, u.x), mix(vc, vd, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 m = mat2(vec2(cos(0.55), sin(0.55)), vec2(-sin(0.55), cos(0.55)));
	for (int i = 0; i < 4; i++) {
		v += amp * gnoise(p);
		p = m * p * 2.04 + vec2(1.7, 9.2);
		amp *= 0.5;
	}
	return v;
}

// Distances to the nearest (x) and second-nearest (y) cell points. y - x is small along cell edges.
vec2 voronoi(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			float d = length(g + hash22(n + g) - f);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return vec2(f1, f2);
}

// Thin bright lines where the noise crosses its middle value.
float ridge(vec2 p) {
	return 1.0 - abs(gnoise(p) * 2.0 - 1.0);
}

void vertex() {
	VERTEX += NORMAL * grow;
	// Model-space position: the pattern sticks to the character as it moves.
	v_local = VERTEX * pattern_scale;
	v_facet = v_local;
}

void fragment() {
	if (intensity <= 0.01) {
		discard;
	}
	float t = TIME;
	vec3 p = v_local;
	vec3 n_view = NORMAL;
	if (low_poly) {
		// Flat facet normal, and the pattern sampled on a coarse grid so it moves in chunky steps.
		n_view = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		p = v_facet;
		t = floor(t * 8.0) / 8.0;
	}
	float fresnel = pow(1.0 - abs(dot(n_view, VIEW)), 2.0);
	float around = p.x * 5.0 + p.z * 5.0;

	float pat = 0.0;
	if (mode == 0) {
		// Burn: flame tongues licking upward, warped so they flicker instead of scrolling
		vec2 q = vec2(around * 0.8, p.y * 3.2 - t * 3.8);
		q.x += (fbm(q * 0.9 + vec2(0.0, t * 1.3)) - 0.5) * 1.6;
		float n = fbm(q);
		float tongues = smoothstep(0.34, 0.7, n);
		float licks = smoothstep(0.9, 0.98, ridge(q * 1.3 + vec2(0.0, -t * 1.5)));
		float embers = smoothstep(0.86, 0.95, gnoise(vec2(around * 3.0, p.y * 6.0 - t * 7.0)));
		pat = tongues * (0.9 + fresnel * 1.3) + licks * 0.9 + embers * 1.3;
	} else if (mode == 1) {
		// Frost: a crust of ice plates with bright cracks between them
		vec2 v = voronoi(vec2(around * 1.3, p.y * 6.0));
		float cracks = smoothstep(0.09, 0.0, v.y - v.x);
		float rime = smoothstep(0.35, 0.75, fbm(vec2(around * 2.0, p.y * 2.5)));
		pat = cracks * 1.1 + rime * 0.35 + fresnel * 1.15;
	} else if (mode == 2) {
		// Shock: thin arcs that jump to a new shape 15 times a second
		float snap = floor(t * 15.0);
		vec2 q = vec2(p.y * 7.0 + snap * 3.7, around * 1.4 + snap * 1.3);
		float arc = max(ridge(q), ridge(q * 1.7 + 11.0) * 0.8);
		pat = smoothstep(0.9, 0.985, arc) * 2.2 + fresnel * 0.9;
	} else if (mode == 3) {
		// Curse: dark smoke crawling up the body with violet veins showing through
		float n = fbm(vec2(around * 0.7 + t * 0.4, p.y * 2.5 - t * 1.6));
		float veins = smoothstep(0.93, 0.99, ridge(vec2(around * 1.5, p.y * 3.0 - t * 0.8)));
		pat = smoothstep(0.35, 0.8, n) * (0.3 + fresnel * 1.3) + veins * 1.1;
	} else if (mode == 4) {
		// Poison: bubbling, dripping blotches
		float n = fbm(vec2(p.x * 6.5 + p.z * 6.5, p.y * 5.5 + t * 3.2));
		pat = smoothstep(0.38, 0.84, n) * 1.1 + fresnel * 0.75;
	} else {
		// Holy: golden bands washing up the body
		float wave = 0.5 + 0.5 * sin(p.y * 7.0 - t * 5.0);
		pat = fresnel * 1.25 + wave * 0.4;
	}

	float energy = clamp((fresnel * 0.65 + pat * 0.85) * intensity + flash * 0.9, 0.0, 1.4);
	if (low_poly) {
		energy = floor(energy * 3.0 + 0.35) / 3.0;
	}
	vec3 col = mix(secondary_color, primary_color, clamp(energy * 0.85, 0.0, 1.0));
	col = mix(col, core_color, clamp((energy - 0.65) * 1.4, 0.0, 1.0));
	float alpha = clamp(energy * 0.82, 0.0, 0.92);
	if (alpha < 0.01) {
		discard;
	}
	// Additive: colour times alpha is what lands on screen.
	ALBEDO = col * brightness * alpha;
}
