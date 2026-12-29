shader_type canvas_item;
render_mode unshaded;
// Собирает нарисованное кодом в крупные пиксели: каждый берёт цвет из своей середины.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

varying flat vec2 origin;
varying flat float pixel;

void vertex() {
	mat4 to_screen = CANVAS_MATRIX * MODEL_MATRIX;
	origin = floor((to_screen * vec4(0.0, 0.0, 0.0, 1.0)).xy + 0.5);
	pixel = max(1.0, length(CANVAS_MATRIX[0].xy));
}

void fragment() {
	vec2 cell = floor((FRAGCOORD.xy - origin) / pixel);
	vec2 middle = origin + floor((cell + 0.5) * pixel) + 0.5;
	vec4 c = textureLod(screen_texture, middle * SCREEN_PIXEL_SIZE, 0.0);
	if (c.a > 0.0001) {
		c.rgb /= c.a;
	}
	COLOR *= c;
}
