// Soft rotating light rays + core glow for the obtain beat. Camera-facing quad, additive.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.88, 0.64);
uniform vec3 core_tint : source_color = vec3(1.0, 0.97, 0.9);
uniform float intensity : hint_range(0.0, 3.0) = 0.0;
uniform float rot = 0.0;
uniform float rays = 9.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float r1 = pow(0.5 + 0.5 * cos(a * rays + rot), 5.0);
	float r2 = pow(0.5 + 0.5 * cos(a * (rays - 3.0) - rot * 0.6 + 1.7), 9.0);
	float fall = smoothstep(1.0, 0.05, r);
	float ray = (r1 * 0.7 + r2 * 0.45) * fall * fall;
	float core = exp(-r * r * 22.0) * 1.2 + exp(-r * r * 5.0) * 0.35;
	vec3 c = tint * ray * 0.55 + core_tint * core;
	ALBEDO = c * intensity;
	ALPHA = 1.0;
}
