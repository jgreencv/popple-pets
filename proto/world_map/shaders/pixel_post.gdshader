// Pixel world map: the pixel pass. Grade (orange and teal, a touch less vibrance), then
// quantise each channel with a 4x4 ordered dither so the 3D render reads as hand-placed pixels.
shader_type canvas_item;

uniform float levels = 18.0;
uniform float dither = 0.85;
uniform float vibrance = -0.08;
uniform float contrast = 1.12;
uniform vec4 shadow_tint : source_color = vec4(0.34, 0.40, 0.62, 1.0);
uniform vec4 high_tint : source_color = vec4(1.0, 0.84, 0.66, 1.0);
uniform float split = 0.10;

float bayer(ivec2 p) {
	int x = p.x % 4;
	int y = p.y % 4;
	int i = x + y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[i] / 16.0 - 0.5;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 col = c.rgb;
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, col * mix(shadow_tint.rgb, high_tint.rgb, smoothstep(0.15, 0.75, l)) * 1.25, split);
	col = (col - 0.5) * contrast + 0.5;
	float mx = max(col.r, max(col.g, col.b));
	float mn = min(col.r, min(col.g, col.b));
	float s = mx - mn;
	col = mix(vec3(l), col, 1.0 + vibrance * (1.0 - s));
	ivec2 px = ivec2(floor(UV / TEXTURE_PIXEL_SIZE));
	col = floor(clamp(col, 0.0, 1.0) * levels + 0.5 + bayer(px) * dither) / levels;
	COLOR = vec4(col, 1.0);
}
