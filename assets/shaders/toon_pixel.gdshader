shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform vec4 albedo_color : source_color = vec4(0.5, 0.55, 0.62, 1.0);
uniform float roughness_val : hint_range(0.0, 1.0) = 0.7;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.2;
uniform float light_steps : hint_range(2.0, 8.0) = 4.0;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.22;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 rim_color : source_color = vec4(0.55, 0.72, 0.92, 1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.18;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy : hint_range(0.0, 5.0) = 0.0;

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

void fragment() {
	vec3 col = mix(albedo_color.rgb, vec3(1.0, 0.92, 0.80), hit_flash);
	ALBEDO = col;
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
	EMISSION = emission_color * emission_energy + vec3(1.0, 0.9, 0.75) * hit_flash * 0.85;
}

void light() {
	float ndotl = max(dot(NORMAL, LIGHT), 0.0);
	float raw_l = ndotl * ATTENUATION;
	float bayer = bayer4x4(FRAGCOORD.xy) - 0.5;
	float stepped = floor((raw_l + bayer * (dither_strength / light_steps)) * light_steps + 0.35) / light_steps;
	stepped = clamp(stepped, 0.0, 1.0);

	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * stepped * 0.95;

	if (metallic_val > 0.3) {
		vec3 h = normalize(LIGHT + VIEW);
		float spec = pow(max(dot(NORMAL, h), 0.0), 24.0);
		float spec_step = step(0.45, spec * ATTENUATION);
		SPECULAR_LIGHT += LIGHT_COLOR * spec_step * metallic_val * 0.35;
	}

	float fresnel = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0);
	DIFFUSE_LIGHT += rim_color.rgb * rim_strength * step(0.55, fresnel) * ATTENUATION * 0.35;
}
