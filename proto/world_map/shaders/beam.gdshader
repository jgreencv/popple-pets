shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform vec4 col : source_color = vec4(1.0, 0.97, 0.9, 1.0);
varying float yy;
void vertex() { yy = UV.y; }
void fragment() {
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = col.rgb;
	ALPHA = (0.2 + 0.8 * yy) * edge;
}
