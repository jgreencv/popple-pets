// Calm canal water: soft gradient by view angle, slow drifting light streaks, mood tint.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

uniform vec3 deep : source_color = vec3(0.47, 0.62, 0.78);
uniform vec3 shallow : source_color = vec3(0.68, 0.80, 0.88);
uniform vec3 glint : source_color = vec3(1.0, 0.86, 0.72);
uniform float glint_strength = 0.18;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 c = mix(deep, shallow, fres);
	float w = sin(wpos.x * 1.7 + TIME * 0.6 + sin(wpos.z * 0.8 + TIME * 0.3) * 1.5);
	float w2 = sin(wpos.z * 2.3 - TIME * 0.45 + wpos.x * 0.4);
	float streak = smoothstep(0.82, 0.98, w * 0.6 + w2 * 0.4);
	c += glint * streak * glint_strength;
	ALBEDO = c;
}
