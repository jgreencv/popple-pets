shader_type spatial;
// Inverted-hull ink line for characters and interactables. The hull is pushed out in screen space,
// so the line keeps a constant pixel width whatever the mesh scale (Meshy rigs carry a 0.01 scale).
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;
uniform vec4 line_color : source_color = vec4(0.13, 0.1, 0.14, 1.0);
uniform float width = 1.6; // pixels at 1080p
void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 vn = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec2 dir = (PROJECTION_MATRIX * vec4(vn, 0.0)).xy;
	float l = length(dir);
	if (l > 0.0001) {
		clip.xy += dir / l * (width / 540.0) * clip.w;
	}
	POSITION = clip;
}
void fragment() {
	ALBEDO = line_color.rgb;
}
