// Pixel world map: terrain. Painted albedo + baked normals, gold roads, river shine,
// fog of war over unexplored land, compass rings around the player. Rendered small, then pixel-posted.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear, repeat_disable;
uniform sampler2D normal_tex : filter_linear, repeat_disable;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float world_size = 200.0;
uniform vec4 road_color : source_color = vec4(1.0, 0.80, 0.34, 1.0);
uniform vec4 road_dark : source_color = vec4(0.45, 0.28, 0.12, 1.0);
uniform vec4 fog_color : source_color = vec4(0.58, 0.63, 0.74, 1.0);
uniform vec4 water_glow : source_color = vec4(0.55, 0.85, 1.0, 1.0);
uniform vec4 explored[32];
uniform int explored_count = 0;
uniform float fog_strength = 0.9;
uniform vec3 player_pos = vec3(0.0);
uniform vec3 ring_radii = vec3(6.0, 16.0, 34.0);
uniform float ring_width = 0.25;
uniform float ring_alpha = 0.0;
uniform float road_half_w = 0.2;   // map units
uniform float path_alpha = 0.0;
uniform float time_s = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float explored_amount(vec2 p) {
	float e = 0.0;
	float n = texture(noise_tex, p / 60.0).g * 0.6 + texture(noise_tex, p / 18.0).b * 0.4;
	for (int i = 0; i < 32; i++) {
		if (i >= explored_count) break;
		vec4 c = explored[i];
		float d = distance(p, c.xy) + (n - 0.5) * c.z * 0.8;
		e = max(e, 1.0 - smoothstep(c.z * 0.55, c.z, d));
	}
	return e;
}

void fragment() {
	vec2 uv = wpos.xz / world_size;
	vec3 alb = texture(albedo_tex, uv).rgb;
	vec3 m = texture(mask_tex, uv).rgb;
	vec3 nw = texture(normal_tex, uv).rgb * 2.0 - 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);

	float e = explored_amount(wpos.xz);

	// rivers and canals: brighter, cooler, a slow shimmer
	float sh = texture(noise_tex, wpos.xz / 9.0 + vec2(time_s * 0.01, 0.0)).b;
	alb = mix(alb, mix(alb * 1.05, water_glow.rgb, 0.35 * sh), m.g);

	// gold roads with a darker bed so they read at any zoom
	// masks.r is linear in distance: d = 0.08 + 0.30 * (1 - r) map units. Keep the gold line about
	// 1-2 screen pixels wide at every zoom; up close the road shows as a packed-earth path instead.
	float r = m.r;
	float d_road = 0.08 + 0.30 * (1.0 - r);
	float bed = step(0.001, r) * (1.0 - smoothstep(0.24, 0.38, d_road)) * path_alpha;
	alb = mix(alb, road_dark.rgb * 1.6, bed * 0.7);
	float gold = step(0.001, r) * (1.0 - smoothstep(road_half_w * 0.6, road_half_w, d_road));
	alb = mix(alb, road_color.rgb, gold);
	EMISSION = road_color.rgb * gold * 0.45 * e;

	// fog of war: unexplored land goes pale, flat and cool
	// (mostly unlit, so the warm sun does not tint the fog pink; a little relief still shows through)
	float lum = dot(alb, vec3(0.3, 0.55, 0.15));
	vec3 fogged = mix(vec3(lum), fog_color.rgb, 0.7);
	float fog = (1.0 - e) * fog_strength;
	EMISSION *= (1.0 - fog);
	EMISSION += fogged * fog * 0.55;
	alb = mix(alb, fogged * 0.55, fog);

	// compass rings around the player (drawn on the ground so they follow the hills)
	float d = distance(wpos.xz, player_pos.xz);
	float ring = 0.0;
	ring = max(ring, 1.0 - smoothstep(0.0, ring_width, abs(d - ring_radii.x)));
	ring = max(ring, 1.0 - smoothstep(0.0, ring_width, abs(d - ring_radii.y)));
	ring = max(ring, (1.0 - smoothstep(0.0, ring_width, abs(d - ring_radii.z))) * 0.8);
	alb = mix(alb, vec3(0.96, 0.95, 1.0), ring * ring_alpha);
	EMISSION += vec3(0.9, 0.9, 1.0) * ring * ring_alpha * 0.4;

	ALBEDO = alb;
	ROUGHNESS = 1.0;
}
