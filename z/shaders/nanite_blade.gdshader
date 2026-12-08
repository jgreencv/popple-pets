shader_type spatial;
// Nanite light blade: white, constantly fluxing. UV.y runs base (0) -> tip (1).
// form 0..1 builds the blade up from the hilt (edge glows where it is forming).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform float form : hint_range(0.0, 1.0) = 1.0;
uniform float intensity = 2.2;
uniform vec3 core : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 edge : source_color = vec3(0.62, 0.86, 1.0);
uniform float swing = 0.0; // 0..1 brightens during a swing

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float y = UV.y;
	if (y > form) discard;
	// facing ratio: bright core, cooler edge
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	// flux: bands of nanites streaming up the blade + sparkle
	float n1 = noise(vec2(UV.x * 6.0, y * 22.0 - TIME * 7.0));
	float n2 = noise(vec2(UV.x * 18.0 + 3.0, y * 60.0 + TIME * 11.0));
	float flux = 0.65 + 0.35 * n1 + 0.5 * pow(n2, 6.0);
	float flicker = 0.92 + 0.08 * sin(TIME * 37.0 + y * 9.0);
	float front = smoothstep(form - 0.08, form, y) * step(form, 0.999);
	vec3 col = mix(core, edge, fres * 0.8) * flux * flicker;
	col += vec3(0.8, 0.95, 1.0) * front * 2.5;
	float a = (0.55 + 0.45 * (1.0 - fres)) * (0.85 + 0.6 * swing);
	ALBEDO = col * intensity * a;
	ALPHA = 1.0;
}
