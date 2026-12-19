// HD-2D water: a lit, glossy surface so lanterns and the low sun throw streaks across it, with slow ripples.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec3 deep : source_color = vec3(0.16, 0.30, 0.42);
uniform vec3 shallow : source_color = vec3(0.30, 0.50, 0.58);
uniform float ripple = 0.16;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = mix(deep, shallow, fres);
	ROUGHNESS = 0.18;
	METALLIC = 0.0;
	SPECULAR = 0.7;
	// quantised ripples keep the pixel feel at 960x540
	float t = TIME;
	vec2 p = floor(wpos.xz * 8.0) / 8.0;
	float nx = sin(p.x * 1.3 + p.y * 0.4 + t * 0.9) * 0.6 + sin(p.y * 2.7 - t * 0.7 + p.x * 0.9) * 0.4;
	float nz = cos(p.y * 1.1 - p.x * 0.3 + t * 0.6) * 0.6 + cos(p.x * 2.3 + t * 0.8 - p.y * 0.7) * 0.4;
	NORMAL_MAP = vec3(nx * ripple * 0.5 + 0.5, nz * ripple * 0.5 + 0.5, 1.0);
}
