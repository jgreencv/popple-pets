shader_type spatial;
// Z World cel shader: flat albedo, two-step light ramp with a soft edge, cool shadow tint, rim light.
// Works in GL Compatibility (custom light()).
render_mode diffuse_toon, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 shadow_tint : source_color = vec4(0.55, 0.58, 0.82, 1.0);
uniform float ramp_edge = 0.08;
uniform float ramp_soft = 0.06;
uniform float rim_amount : hint_range(0.0, 1.0) = 0.35;
uniform float rim_width = 0.7;
uniform vec4 rim_color : source_color = vec4(1.0, 0.95, 0.88, 1.0);
uniform float flash = 0.0;
uniform bool use_vcol = false;
uniform float saturation = 1.08;
// procedural quadruped gait (Kit): legs = lower band of the mesh AABB, forward = +X in mesh space
uniform float gait_amp = 0.0;
uniform float gait_phase = 0.0;
uniform float tail_amp = 0.0;
uniform vec3 aabb_lo = vec3(0.0);
uniform vec3 aabb_size = vec3(1.0);
uniform float fwd_sign = 1.0;

void vertex() {
	if (gait_amp > 0.0 || tail_amp > 0.0) {
		vec3 q = (VERTEX - aabb_lo) / aabb_size;
		if (fwd_sign < 0.0) { q.x = 1.0 - q.x; }
		float leg = 1.0 - smoothstep(0.0, 0.36, q.y);
		float front = step(0.5, q.x);
		float left = step(0.5, q.z);
		float ph = gait_phase + front * 3.14159 + left * 3.14159 * 0.5 + (1.0 - front) * left * 3.14159;
		VERTEX.x += sin(ph) * gait_amp * leg * aabb_size.y * fwd_sign;
		VERTEX.y += max(0.0, cos(ph)) * gait_amp * 0.35 * leg * aabb_size.y * step(0.04, q.y);
		float tail = 1.0 - smoothstep(0.0, 0.28, q.x);
		VERTEX.z += sin(gait_phase * 0.5 + TIME * 3.0) * tail_amp * tail * tail * aabb_size.z;
	}
}


void fragment() {
	vec4 c = texture(albedo_tex, UV) * tint;
	if (use_vcol) { c.rgb *= COLOR.rgb; }
	vec3 a = c.rgb;
	float l = dot(a, vec3(0.299, 0.587, 0.114));
	a = mix(vec3(l), a, saturation);
	ALBEDO = a;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.0 / max(rim_width, 0.01));
	rim = smoothstep(0.55, 0.62, rim) * rim_amount;
	EMISSION = rim_color.rgb * rim * a * 0.9 + vec3(flash);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(ramp_edge - ramp_soft, ramp_edge + ramp_soft, ndl) * ATTENUATION;
	vec3 shade = mix(shadow_tint.rgb * 0.42, vec3(1.0), lit);
	DIFFUSE_LIGHT += LIGHT_COLOR * shade / PI;
}
