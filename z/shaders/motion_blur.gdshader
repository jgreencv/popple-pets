shader_type canvas_item;
// Smooth camera motion blur + soft grade (GL Compatibility friendly).
// blur: screen-space smear (uv units per frame) from the camera rig; centre stays sharper.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 blur = vec2(0.0);
uniform float vignette = 0.28;
uniform vec3 lift : source_color = vec3(0.02, 0.015, 0.035);
uniform float warmth = 0.04;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float edge = clamp(length(c) * 1.4, 0.0, 1.0);
	vec2 d = blur * edge;
	vec3 col = vec3(0.0);
	const int N = 9;
	for (int i = 0; i < N; i++) {
		float t = float(i) / float(N - 1) - 0.5;
		col += textureLod(screen_tex, uv + d * t, 0.0).rgb;
	}
	col /= float(N);
	col = col + lift * (1.0 - col);
	col.r *= 1.0 + warmth; col.b *= 1.0 - warmth * 0.6;
	col *= 1.0 - vignette * smoothstep(0.35, 0.95, length(c * vec2(1.0, 0.8)) * 1.25);
	COLOR = vec4(col, 1.0);
}
