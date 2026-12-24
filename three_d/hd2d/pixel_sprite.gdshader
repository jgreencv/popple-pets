// HD-2D: a pixel-art sprite standing in the lit 3D world.
// The quad leans back to face the camera, so texels stay square on screen. Real 3D lights shade it through the
// bevel normal maps from tools/gen_normal_maps.py (R,G = normal x/y, G up; B = rim mask). Alpha scissor keeps the
// pixel edge hard, and the same scissor runs in the shadow pass, so the sprite casts its own pixel shadow.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_disabled, diffuse_lambert_wrap;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform sampler2D normal_tex : filter_nearest, repeat_disable;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0); // uv x, y, w, h of the frame in the sheet
uniform bool flip_h = false;
uniform bool soften = false;         // drawn smaller than its pixels: average four taps per screen pixel, so no texel drops out
uniform float thin : hint_range(0.0, 1.0) = 0.0;  // drops pixels in a checker so what stands behind shows through
uniform bool has_normal = false;
uniform float normal_strength = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float rim_light = 0.0;      // adds a warm edge glow from the rim mask (B channel), for dusk readability
uniform vec3 rim_color : source_color = vec3(1.0, 0.72, 0.45);
uniform float self_light = 0.0;     // a little unlit floor so faces never go fully black
// Character creator looks (HD2DLook): a mask (R hair, G skin) recolours drawn hair and skin keeping their shading,
// and a hairstyle overlay in grey levels is tinted with the hair colour (tools/hd2d/make_hero_looks.py).
uniform bool has_look = false;
uniform sampler2D look_tex : filter_nearest, repeat_disable;
uniform bool has_hair = false;
uniform sampler2D hair_tex : filter_nearest, repeat_disable;
uniform vec3 hair_color : source_color = vec3(0.51, 0.30, 0.18);
uniform vec3 skin_color : source_color = vec3(0.92, 0.72, 0.57);
uniform float hair_ref = 0.35;
uniform float skin_ref = 0.77;
uniform float hair_mid = 0.62;
uniform bool has_head = false;       // head gear (a crown, a hat) in its own colours, over the hair
uniform sampler2D head_tex : source_color, filter_nearest, repeat_disable;

void fragment() {
	vec2 uv = UV;
	if (flip_h) {
		uv.x = 1.0 - uv.x;
	}
	vec2 suv = region.xy + uv * region.zw;
	vec4 c = texture(albedo_tex, suv);
	if (soften) {
		vec2 dx = dFdx(suv);
		vec2 dy = dFdy(suv);
		vec4 acc = vec4(0.0);
		for (int i = 0; i < 4; i++) {
			vec2 o = i == 0 ? vec2(-0.125, -0.375) : (i == 1 ? vec2(0.375, -0.125) : (i == 2 ? vec2(0.125, 0.375) : vec2(-0.375, 0.125)));
			vec2 q = clamp(suv + dx * o.x + dy * o.y, region.xy, region.xy + region.zw);
			vec4 s = texture(albedo_tex, q);
			acc += vec4(s.rgb * s.a, s.a);
		}
		c = acc.a > 0.0 ? vec4(acc.rgb / acc.a, acc.a * 0.25) : c;
	}
	bool flat_n = false;
	if (has_look) {
		vec4 mk = texture(look_tex, suv);
		float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
		if (mk.r > 0.5) {
			c.rgb = clamp(hair_color * (lum / hair_ref), 0.0, 1.0);
		} else if (mk.g > 0.5) {
			c.rgb = clamp(skin_color * (lum / skin_ref), 0.0, 1.0);
		}
		if (has_hair) {
			vec4 h = texture(hair_tex, suv);
			if (h.a > 0.5) {
				flat_n = c.a < 0.5;
				c = vec4(clamp(hair_color * (h.r / hair_mid), 0.0, 1.0), 1.0);
			}
		}
	}
	if (has_head) {
		vec4 g = texture(head_tex, suv);
		if (g.a > 0.5) {
			flat_n = flat_n || c.a < 0.5;
			c = vec4(g.rgb, 1.0);
		}
	}
	ALBEDO = c.rgb * tint.rgb;
	ALPHA = c.a * tint.a;
	if (thin > 0.0 && !IN_SHADOW_PASS) {
		ivec2 g = ivec2(suv * vec2(textureSize(albedo_tex, 0))) % 2;
		float order = g.x == g.y ? (g.x == 0 ? 0.2 : 0.4) : (g.x == 0 ? 0.6 : 0.8);
		if (order < thin) {
			ALPHA = 0.0;
		}
	}
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
	if (has_normal && !flat_n) {
		vec3 n = texture(normal_tex, suv).rgb;
		vec2 nxy = (n.rg * 2.0 - 1.0) * normal_strength;
		if (flip_h) {
			nxy.x = -nxy.x;
		}
		NORMAL_MAP = vec3(nxy * 0.5 + 0.5, 1.0);
		EMISSION = rim_color * n.b * rim_light * c.rgb;
	}
	EMISSION += c.rgb * self_light;
}
