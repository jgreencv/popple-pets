// Pixel world map: soft cloud banks over unexplored land and the sea; thicker at the sky zoom.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec4 explored[32];
uniform int explored_count = 0;
uniform vec4 lit : source_color = vec4(1.0, 0.88, 0.78, 1.0);
uniform vec4 shade : source_color = vec4(0.58, 0.60, 0.74, 1.0);
uniform float cover = 0.5;
uniform float alpha_max = 0.85;
uniform float time_s = 0.0;
uniform vec2 sun_dir = vec2(-0.8, 0.3);

varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float cl(vec2 p) {
	vec2 drift = vec2(time_s * 0.4, time_s * 0.15);
	return texture(noise_tex, (p + drift) / 160.0).r * 0.62 + texture(noise_tex, (p + drift * 1.6) / 55.0).g * 0.28 + texture(noise_tex, (p + drift) / 18.0).b * 0.10;
}

void fragment() {
	vec2 p = wpos.xz;
	float e = 0.0;
	for (int i = 0; i < 32; i++) {
		if (i >= explored_count) break;
		vec4 c = explored[i];
		e = max(e, 1.0 - smoothstep(c.z * 0.6, c.z * 1.15, distance(p, c.xy)));
	}
	float n = cl(p);
	float a = smoothstep(1.0 - cover, 1.0 - cover + 0.16, n) * (1.0 - e);
	// light from the low sun: the side facing it is warm, the far side violet
	float lit_side = clamp((n - cl(p + sun_dir * 3.0)) * 6.0 + 0.5, 0.0, 1.0);
	ALBEDO = mix(shade.rgb, lit.rgb, lit_side);
	ALPHA = a * alpha_max;
}
