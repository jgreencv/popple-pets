// Spark glitch: RGB split, horizontal slice offsets, white-blue flash, pixel mosaic.
// Driven from story_ui.gd (amount / flash / mosaic all 0..1). GL Compatibility safe.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float mosaic : hint_range(0.0, 1.0) = 0.0;
uniform vec3 flash_color : source_color = vec3(0.88, 0.94, 1.0);

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	if (mosaic > 0.001) {
		vec2 cell = vec2(mix(2.0, 56.0, mosaic)) / res;
		uv = (floor(uv / cell) + 0.5) * cell;
	}
	float step_t = floor(TIME * 30.0);
	// a few thick slices jump sideways each frame
	float rows = 18.0 + 10.0 * hash(step_t);
	float band = floor(uv.y * rows);
	float r = hash(band * 3.17 + step_t * 1.31);
	float off = r > 0.62 ? (r - 0.62) * 2.6 : 0.0;
	off *= amount * 0.11 * (hash(band + step_t * 7.0) > 0.5 ? 1.0 : -1.0);
	uv.x += off;
	float split = amount * 0.011 + abs(off) * 0.35;
	vec3 c;
	c.r = texture(screen_tex, uv + vec2(split, 0.0)).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - vec2(split, split * 0.3)).b;
	// thin bright scan streaks on the jumped slices
	c += vec3(0.25, 0.35, 0.5) * step(0.001, abs(off)) * amount * 0.35;
	c = mix(c, flash_color, clamp(flash, 0.0, 1.0));
	COLOR = vec4(c, 1.0);
}
