shader_type canvas_item;
render_mode unshaded;
// Ставит рисунок ровно на пиксель экрана: иначе края крупных пикселей мерцают на ходу.

void vertex() {
	vec2 at = (CANVAS_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	VERTEX += (floor(at + 0.5) - at) / max(1.0, length(CANVAS_MATRIX[0].xy));
}
