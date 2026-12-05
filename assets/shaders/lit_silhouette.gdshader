shader_type canvas_item;
// v0.6 lighting: flat cast-shadow silhouette (Lighting.add_shadow, MED+). Draws the sprite's current frame
// as one colour; scene ambient (CanvasModulate) still applies, lights do not (light_mask 0).
uniform vec4 tint : source_color = vec4(0.102, 0.078, 0.188, 0.35);

void fragment() {
	float a = texture(TEXTURE, UV).a;
	COLOR = vec4(tint.rgb, step(0.5, a) * tint.a * COLOR.a);
}
