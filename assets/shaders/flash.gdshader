shader_type canvas_item;
// Hit flash + optional recolour + optional palette swap.
// flash: mixes toward flash_color (drive 1 -> 0 over ~0.14 s).
// recolor: 0..1, re-tints the sprite by luminance toward recolor_color (used for placeholder wild Popples).
// swap_*: v06 class colours. The first swap_count entries of swap_from are exact sheet colours (pixel art, so an
//   exact match with a tiny epsilon); a matching texel becomes swap_to. swap_count defaults to 0, so every sprite
//   that does not set it (Popples, battle units, the evolution scene) draws exactly as before.
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.97, 0.88, 1.0);
uniform float recolor : hint_range(0.0, 1.0) = 0.0;
uniform vec4 recolor_color : source_color = vec4(0.6, 0.8, 1.0, 1.0);
uniform int swap_count = 0;
uniform vec3 swap_from[16];
uniform vec3 swap_to[16];
// v0.6.3 race sprites: 1 = draw the texture once (texture x modulate), not squared as below; set by
// HeroVisual.apply_tint for final race art (SpriteSet.art_final), whose sheet colours are the final colours.
uniform float tex_once = 0.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	// COLOR arrives as texture colour x modulate (so `c *= COLOR` below draws every sprite as its colour squared:
	// the look the game has shipped with, kept as is). A swapped texel must not keep the OLD colour in that
	// product, so its factor is rebuilt from the new colour.
	vec4 lit = COLOR;
	if (tex_once > 0.5) {   // v0.6.3 race sprites: keep only the modulate part of COLOR
		lit = vec4(COLOR.rgb / max(c.rgb, vec3(0.001)) * step(vec3(0.001), c.rgb) + (1.0 - step(vec3(0.001), c.rgb)), COLOR.a / max(c.a, 0.001));
	}
	for (int i = 0; i < 16; i++) {
		if (i >= swap_count) {
			break;
		}
		vec3 d = abs(c.rgb - swap_from[i]);
		if (max(d.r, max(d.g, d.b)) < 0.006) {
			lit.rgb = COLOR.rgb / max(swap_from[i], vec3(0.02)) * swap_to[i];
			c.rgb = swap_to[i];
			break;
		}
	}
	float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(c.rgb, clamp(lum * 1.35, 0.0, 1.0) * recolor_color.rgb + vec3(0.06), recolor);
	c *= lit;
	c.rgb = mix(c.rgb, flash_color.rgb, flash);
	COLOR = c;
}
