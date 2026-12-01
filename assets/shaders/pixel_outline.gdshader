shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;

uniform float depth_threshold : hint_range(0.01, 2.0) = 0.32;
uniform float normal_threshold : hint_range(0.05, 1.5) = 0.42;
uniform vec3 dark_edge_color : source_color = vec3(0.03, 0.04, 0.07);
uniform float dark_edge_strength : hint_range(0.0, 1.0) = 0.62;
uniform float highlight_strength : hint_range(0.0, 1.0) = 0.16;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float get_linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
	vec4 view = inv_proj * vec4(ndc, 1.0);
	return -view.z / view.w;
}

vec3 get_normal(vec2 uv) {
	return texture(normal_tex, uv).xyz * 2.0 - 1.0;
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec3 col = texture(screen_tex, SCREEN_UV).rgb;

	float d_c = get_linear_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float d_r = get_linear_depth(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float d_l = get_linear_depth(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float d_u = get_linear_depth(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float d_d = get_linear_depth(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);

	float max_d_diff = max(max(d_c - d_r, d_c - d_l), max(d_c - d_u, d_c - d_d));
	float depth_edge = step(depth_threshold, abs(max_d_diff));

	vec3 n_c = get_normal(SCREEN_UV);
	vec3 n_l = get_normal(SCREEN_UV - vec2(px.x, 0.0));
	vec3 n_u = get_normal(SCREEN_UV + vec2(0.0, px.y));
	float n_diff = length(n_c - n_l) + length(n_c - n_u);
	float normal_edge = step(normal_threshold, n_diff);

	// Dark outer silhouette on depth jumps, subtle highlight on convex normal creases
	if (depth_edge > 0.5 && (d_r > d_c + depth_threshold || d_l > d_c + depth_threshold || d_u > d_c + depth_threshold || d_d > d_c + depth_threshold)) {
		col = mix(col, dark_edge_color, dark_edge_strength);
	} else if (normal_edge > 0.5) {
		float top_bias = clamp(n_c.y, 0.0, 1.0);
		col = mix(col, col + vec3(0.20, 0.24, 0.30), highlight_strength * top_bias);
		col = mix(col, dark_edge_color, dark_edge_strength * 0.35 * (1.0 - top_bias));
	}

	ALBEDO = col;
}
