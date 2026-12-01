shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform vec4 albedo_color : source_color = vec4(0.3, 0.32, 0.36, 1.0);
uniform float roughness_val : hint_range(0.0, 1.0) = 0.85;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.05;
uniform float light_steps : hint_range(2.0, 8.0) = 4.0;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.22;

uniform vec3 player_world_pos = vec3(0.0);
uniform vec3 camera_world_pos = vec3(10.0, 10.0, 10.0);
uniform float cutout_radius : hint_range(0.5, 6.0) = 2.5;
uniform float cutout_softness : hint_range(0.2, 3.0) = 1.2;

varying vec3 world_pos;

float bayer4x4(vec2 pos) {
	int x = int(mod(pos.x, 4.0));
	int y = int(mod(pos.y, 4.0));
	int idx = x + y * 4;
	const float m[16] = float[16](
		 0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
		12.0/16.0,  4.0/16.0, 14.0/16.0,  6.0/16.0,
		 3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
		15.0/16.0,  7.0/16.0, 13.0/16.0,  5.0/16.0
	);
	return m[idx];
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 cam_to_player = (player_world_pos + vec3(0.0, 1.05, 0.0)) - camera_world_pos;
	float seg_len = length(cam_to_player);
	if (seg_len > 0.01) {
		vec3 dir = cam_to_player / seg_len;
		vec3 to_frag = world_pos - camera_world_pos;
		float proj = dot(to_frag, dir);
		// Only dissolve geometry between camera and player
		if (proj > 0.5 && proj < seg_len - 0.35) {
			vec3 closest = camera_world_pos + dir * proj;
			float dist = length(world_pos - closest);
			if (dist < cutout_radius + cutout_softness) {
				float fade = clamp((dist - (cutout_radius - 0.6)) / (cutout_softness + 0.6), 0.14, 1.0);
				if (fade < bayer4x4(FRAGCOORD.xy) + 0.02) {
					discard;
				}
			}
		}
	}

	ALBEDO = albedo_color.rgb;
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
}

void light() {
	float ndotl = max(dot(NORMAL, LIGHT), 0.0);
	float raw_l = ndotl * ATTENUATION;
	float bayer = bayer4x4(FRAGCOORD.xy) - 0.5;
	float stepped = floor((raw_l + bayer * (dither_strength / light_steps)) * light_steps + 0.35) / light_steps;
	stepped = clamp(stepped, 0.0, 1.0);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * stepped * 0.95;
}
