shader_type canvas_item;
// Hit flash + optional recolour.
// flash: mixes toward flash_color (drive 1 -> 0 over ~0.14 s).
// recolor: 0..1, re-tints the sprite by luminance toward recolor_color (used for placeholder wild Popples).
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.97, 0.88, 1.0);
uniform float recolor : hint_range(0.0, 1.0) = 0.0;
uniform vec4 recolor_color : source_color = vec4(0.6, 0.8, 1.0, 1.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(c.rgb, clamp(lum * 1.35, 0.0, 1.0) * recolor_color.rgb + vec3(0.06), recolor);
	c *= COLOR;
	c.rgb = mix(c.rgb, flash_color.rgb, flash);
	COLOR = c;
}
