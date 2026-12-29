shader_type canvas_item;
// Повёрнутый или растянутый спрайт рисуется крупными пикселями, а не гладко.
// Сетка пикселей привязана к узлу спрайта, поэтому едет вместе с бойцом и ничего не дрожит.

varying vec2 local_pos;
varying vec4 tint;
varying flat mat2 to_world;

void vertex() {
	local_pos = VERTEX;
	tint = COLOR;
	to_world = mat2(MODEL_MATRIX[0].xy, MODEL_MATRIX[1].xy);
}

void fragment() {
	// Середина крупного пикселя, в который попала эта точка экрана.
	vec2 cell = floor(to_world * local_pos) + 0.5;
	vec2 shift = inverse(to_world) * cell - local_pos;
	// Куда растёт UV: у отражённого спрайта (flip_h) — в обратную сторону.
	mat2 grow = mat2(dFdx(UV), dFdy(UV)) * inverse(mat2(dFdx(local_pos), dFdy(local_pos)));
	vec2 side = sign(vec2(grow[0][0], grow[1][1]));
	vec2 uv = UV + shift * side * TEXTURE_PIXEL_SIZE;
	vec2 from = REGION_RECT.xy;
	vec2 to = REGION_RECT.xy + abs(REGION_RECT.zw);  // У flip_h размер отрицательный.
	if (any(lessThan(uv, from)) || any(greaterThan(uv, to))) {
		discard;
	}
	COLOR = textureLod(TEXTURE, uv, 0.0) * tint;
	vec3 n = textureLod(NORMAL_TEXTURE, uv, 0.0).rgb;
	// Отражённому спрайту отражаем и рельеф, иначе свет ляжет не с той стороны.
	n.xy = mix(1.0 - n.xy, n.xy, step(0.0, side));
	// Высоту считаем так же, как движок у обычного спрайта, чтобы яркость не отличалась.
	vec2 slope = n.xy * 2.0 - 1.0;
	n.z = sqrt(max(0.0, 1.0 - dot(slope, slope)));
	NORMAL_MAP = n;
}
