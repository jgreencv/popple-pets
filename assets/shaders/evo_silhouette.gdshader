shader_type canvas_item;
// v0.5 lane C evolution animation: white silhouette + placeholder tint for forms without a sheet yet.
// white: 0..1 mixes the sprite to a flat white silhouette (alpha kept, hard edges).
// tint_amount: 0..1 re-tints by luminance toward tint (placeholder forms drawn with the fox kit sheet).
uniform float white : hint_range(0.0, 1.0) = 0.0;
uniform float tint_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint = vec3(0.6, 0.8, 1.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(c.rgb, clamp(lum * 1.35, 0.0, 1.0) * tint + vec3(0.06), tint_amount);
	c *= COLOR;
	c.rgb = mix(c.rgb, vec3(1.0), white);
	COLOR = c;
}
