// Pixel world map: the sea. Depth from the baked height, shallow-water band, sun glints, fog.
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D height_tex : filter_nearest, repeat_disable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float world_size = 200.0;
uniform float max_h = 34.0;
uniform float sea_level = 1.0;
uniform vec4 deep : source_color = vec4(0.17, 0.33, 0.52, 1.0);
uniform vec4 shallow : source_color = vec4(0.36, 0.66, 0.74, 1.0);
uniform vec4 foam : source_color = vec4(0.95, 0.9, 0.82, 1.0);
uniform vec4 fog_color : source_color = vec4(0.62, 0.62, 0.72, 1.0);
uniform float fog_strength = 0.7;
uniform float time_s = 0.0;

varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 uv = wpos.xz / world_size;
	float h = 0.0;
	if (uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
		vec3 c = texture(height_tex, uv).rgb;
		h = (c.r * 255.0 * 256.0 + c.g * 255.0) / 65535.0 * max_h;
	}
	float depth = clamp((sea_level - h) / 3.0, 0.0, 1.0);
	vec3 col = mix(shallow.rgb, deep.rgb, smoothstep(0.0, 0.9, depth));
	float wave = texture(noise_tex, wpos.xz / 7.0 + vec2(time_s * 0.02, time_s * 0.013)).b;
	col += foam.rgb * (1.0 - smoothstep(0.02, 0.12, depth)) * 0.55;
	col *= 0.92 + 0.16 * wave;
	// the open sea sits under the same soft fog as unexplored land
	float far = texture(noise_tex, wpos.xz / 70.0).r;
	float fog = fog_strength * smoothstep(0.08, 0.6, depth) * (0.75 + 0.25 * far);
	col = mix(col, fog_color.rgb, fog);
	ALBEDO = col;
	ROUGHNESS = mix(0.18, 0.6, fog);
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
