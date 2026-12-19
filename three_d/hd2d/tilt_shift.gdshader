// HD-2D post: tilt-shift depth of field on the pixel frame (top and bottom bands blur, the middle stays sharp),
// a soft vignette and a touch of warmth. Runs on the TextureRect that shows the 3D SubViewport, so it works on the
// Compatibility renderer (Mac, PC, iPhone, web).
shader_type canvas_item;

uniform float focus_center = 0.56;  // screen y (0 top, 1 bottom) that stays sharp
uniform float focus_half = 0.20;    // half height of the sharp band
uniform float blur_top = 2.2;       // blur radius in frame pixels at the very top
uniform float blur_bottom = 1.3;    // and at the very bottom
uniform float vignette = 0.22;
uniform vec3 grade : source_color = vec3(1.0, 1.0, 1.0);

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	float d = UV.y - focus_center;
	float amt = smoothstep(focus_half, focus_half + 0.32, abs(d));
	float r = amt * (d < 0.0 ? blur_top : blur_bottom);
	vec4 c = texture(TEXTURE, UV);
	if (r > 0.05) {
		vec4 acc = c * 2.0;
		float wsum = 2.0;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398;
			vec2 o = vec2(cos(a), sin(a)) * r * px;
			acc += texture(TEXTURE, UV + o);
			acc += texture(TEXTURE, UV + o * 0.5) * 0.5;
			wsum += 1.5;
		}
		c = acc / wsum;
	}
	vec2 v = UV - 0.5;
	c.rgb *= 1.0 - vignette * dot(v, v) * 2.2;
	c.rgb *= grade;
	COLOR = vec4(c.rgb, 1.0);
}
