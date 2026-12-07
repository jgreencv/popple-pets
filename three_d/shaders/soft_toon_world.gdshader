// Popple Pets soft toon: 3 soft bands, lilac-lifted shadows, warm rim, hit flash.
// Works in the GL Compatibility renderer.
shader_type spatial;
render_mode cull_back, specular_disabled, ambient_light_disabled;

uniform vec3 albedo : source_color = vec3(0.8, 0.8, 0.8);
// Shadow colour = albedo * shade_tint * shade_strength (never black).
uniform vec3 shade_tint : source_color = vec3(0.88, 0.82, 1.0);
uniform float shade_strength : hint_range(0.0, 1.0) = 0.72;
uniform float band_softness : hint_range(0.0, 0.5) = 0.09;
uniform vec3 rim_color : source_color = vec3(1.0, 0.851, 0.659);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.35;
// Self fill (scene ambient is ignored so every environment reads the same; never black).
uniform float fill : hint_range(0.0, 1.0) = 0.12;
// Per-instance so a flash on one model never lights up others sharing the material.
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0; // world props: no per-instance flash (saves instance-uniform slots)

void fragment() {
	vec3 base = mix(albedo, vec3(1.0), hit_flash);
	ALBEDO = base;
	ROUGHNESS = 1.0;
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	float up = 0.55 + 0.45 * clamp(wn.y, -1.0, 1.0);
	EMISSION = base * shade_tint * fill + rim_color * (0.45 + 0.55 * base) * fres * rim_strength * up + vec3(hit_flash) * 0.55;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float s = band_softness;
	float shadow = smoothstep(0.15, 0.85, ATTENUATION);
	float b1 = smoothstep(-0.05 - s, -0.05 + s, ndl) * shadow;
	float b2 = smoothstep(0.45 - s, 0.45 + s, ndl) * shadow;
	vec3 shade = shade_tint * shade_strength;
	vec3 tone = mix(shade, vec3(1.0), 0.72 * b1 + 0.28 * b2);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * tone;
}
