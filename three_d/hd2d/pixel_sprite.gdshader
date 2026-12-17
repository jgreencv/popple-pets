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
uniform bool has_normal = false;
uniform float normal_strength = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float rim_light = 0.0;      // adds a warm edge glow from the rim mask (B channel), for dusk readability
uniform vec3 rim_color : source_color = vec3(1.0, 0.72, 0.45);
uniform float self_light = 0.0;     // a little unlit floor so faces never go fully black

void fragment() {
	vec2 uv = UV;
	if (flip_h) {
		uv.x = 1.0 - uv.x;
	}
	vec2 suv = region.xy + uv * region.zw;
	vec4 c = texture(albedo_tex, suv);
	ALBEDO = c.rgb * tint.rgb;
	ALPHA = c.a * tint.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
	if (has_normal) {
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
