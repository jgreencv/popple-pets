shader_type canvas_item;
// v0.6 lighting: lit sprite. Superset of flash.gdshader (same uniforms: flash, flash_color, recolor,
// recolor_color), so Lighting.make_lit only swaps material.shader and every existing
// set_shader_parameter(&"flash", ...) keeps working.
// Upright 3/4 billboard: the light is evaluated at the sprite's feet with the pixel's real height, the
// normal map (CanvasTexture normal; RG = normal, B = 2 px rim mask) bends it, and the result is banded.
// Globals (set by the Lighting autoload):
//   lighting_lift     rgb = readability floor multiplier, a = 1 lit look / 0 legacy (flat) look
//   lighting_key      rgb = mood key light colour * energy (0 on LOW, where it is folded into the ambient)
//   lighting_key_dir  xyz = unit vector toward the key light (x east, y south, z up)
//   lighting_ambient  rgb = the scene's CanvasModulate colour
// The key light is evaluated here instead of a DirectionalLight2D so it never touches the floor
// (range_item_cull_mask is ignored for DirectionalLight2D in gl_compatibility) and costs no light slot.

global uniform vec4 lighting_lift;
global uniform vec4 lighting_key;
global uniform vec4 lighting_key_dir;
global uniform vec4 lighting_ambient;

uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.97, 0.88, 1.0);
uniform float recolor : hint_range(0.0, 1.0) = 0.0;
uniform vec4 recolor_color : source_color = vec4(0.6, 0.8, 1.0, 1.0);
uniform int swap_count = 0;      // v0.6 class palette swap, same as flash.gdshader
uniform vec3 swap_from[16];
uniform vec3 swap_to[16];
// v0.6.3 race sprites: 1 = draw the texture once (texture x modulate), not squared as below; set by
// HeroVisual.apply_tint for final race art (SpriteSet.art_final), whose sheet colours are the final colours.
uniform float tex_once = 0.0;

uniform float stand : hint_range(0.0, 1.0) = 1.0;   // 1 upright sprite, 0 flat ground decal
uniform float bands = 4.0;
uniform float wrap = 0.35;
uniform float lit_min = 0.6;
uniform float gain = 1.3;
uniform float rim = 0.65;
uniform float boost = 1.0;    // multiplier on point-light response (tuning)
uniform float pool_bands = 8.0;
uniform float cyl = 0.8;           // rounds the whole body like a cylinder (the bevel only bends the edges)
uniform float body_half = 12.0;    // half body width in the sprite's local px (set by Lighting.make_lit)
const float RADIUS_CODE = 256.0;   // Lighting.RADIUS_CODE: the actor light's colour alpha = radius / 256

varying float v_h;
varying float v_edge;
varying vec3 v_key;
varying float v_cv;
varying float v_cx;

float facing(vec3 N0, vec3 L, float st, out float side_up) {
	vec3 N = normalize(vec3(N0.x + clamp(v_cx, -1.0, 1.0) * cyl * st, N0.y, N0.z));
	side_up = N.x * L.x - N.y * L.z;
	return mix(dot(N, L), side_up + N.z * L.y, st);   // upright billboard: its face looks south
}

float shade(float d) {
	float k = clamp((d + wrap) / (1.0 + wrap), 0.0, 1.0);
	k = floor(k * bands + 0.5) / bands;
	return gain * mix(lit_min, 1.0, k);
}

void vertex() {
	float cs = length((CANVAS_MATRIX * MODEL_MATRIX)[1].xy);
	v_h = max(-VERTEX.y, 0.0) * cs;   // pixel height above the feet, screen px
	v_cv = length(CANVAS_MATRIX[0].xy);   // world px -> screen px
	v_cx = VERTEX.x / max(body_half, 1.0);   // -1 left edge .. 1 right edge of the body (clamped per pixel)
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec4 tint = COLOR;
	if (tex_once > 0.5) {   // v0.6.3 race sprites: keep only the modulate part of COLOR
		tint = vec4(COLOR.rgb / max(c.rgb, vec3(0.001)) * step(vec3(0.001), c.rgb) + (1.0 - step(vec3(0.001), c.rgb)), COLOR.a / max(c.a, 0.001));
	}
	for (int i = 0; i < 16; i++) {
		if (i >= swap_count) {
			break;
		}
		vec3 d = abs(c.rgb - swap_from[i]);
		if (max(d.r, max(d.g, d.b)) < 0.006) {
			tint.rgb = COLOR.rgb / max(swap_from[i], vec3(0.02)) * swap_to[i];
			c.rgb = swap_to[i];
			break;
		}
	}
	float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(c.rgb, clamp(lum * 1.35, 0.0, 1.0) * recolor_color.rgb + vec3(0.06), recolor);
	c *= tint;
	c.rgb = mix(c.rgb, flash_color.rgb, flash);
	float on = lighting_lift.a;
	v_edge = texture(NORMAL_TEXTURE, UV).b * on;   // B: rim mask (Godot rebuilds NORMAL.z from RG)
	float su;
	float kk = shade(facing(NORMAL, lighting_key_dir.xyz, stand, su)) + v_edge * rim * 0.5 * smoothstep(0.1, 0.45, su);
	v_key = vec3(1.0) + lighting_key.rgb * kk / max(lighting_ambient.rgb, vec3(0.25)) * on;
	c.rgb *= mix(vec3(1.0), lighting_lift.rgb, on);
	COLOR = vec4(c.rgb * v_key, c.a);
	float s = stand * on;
	LIGHT_VERTEX.y += v_h * s;   // evaluate the light at the feet ...
	LIGHT_VERTEX.z += v_h * s;   // ... with the pixel's own height
}

void light() {
	float on = lighting_lift.a;
	vec3 L = LIGHT_DIRECTION;   // toward the light; L.y > 0: the light is south of (in front of) the feet (verified)
	float side_up;
	float k = shade(facing(NORMAL, L, stand, side_up)) + v_edge * rim * smoothstep(0.1, 0.45, side_up);
	vec3 albedo = COLOR.rgb / v_key;   // lights see the albedo without the key term
	if (on < 0.5) {   // legacy look: plain light, as flash.gdshader got it
		LIGHT = vec4(LIGHT_COLOR.rgb * COLOR.rgb * LIGHT_ENERGY, LIGHT_COLOR.a);
	} else {
		// actor twin light (white texture): banded pool falloff evaluated at the feet, same curve as pool.png
		float r = max(LIGHT_COLOR.a * RADIUS_CODE * v_cv, 1.0);
		float dn = length(LIGHT_POSITION.xy - LIGHT_VERTEX.xy) / r;
		float att = dn < 1.0 ? pow(1.0 - dn * dn, 1.5) / (1.0 + dn * dn * 2.0) : 0.0;
		att = floor(att * pool_bands + 0.5) / pool_bands;
		LIGHT = vec4(LIGHT_COLOR.rgb * albedo * LIGHT_ENERGY * k * boost * att, 1.0);
	}
}
