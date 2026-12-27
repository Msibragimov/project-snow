class_name PerilousRune2D
extends Node2D
## Красный знак над головой: опасная атака. Живёт duration секунд и удаляется сам.

var duration: float = 0.48
var _t: float = 0.0

func _process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var u := clampf(_t / maxf(duration, 0.01), 0.0, 1.0)
	var alpha := 1.0 if u < 0.72 else clampf((1.0 - u) / 0.28, 0.0, 1.0)
	var pulse := 1.0 + 0.16 * sin(_t * 26.0)
	var r := 7.0 * pulse
	var diamond := PackedVector2Array([
		Vector2(0.0, -r),
		Vector2(r, 0.0),
		Vector2(0.0, r),
		Vector2(-r, 0.0),
		Vector2(0.0, -r),
	])
	draw_colored_polygon(diamond, Color(0.18, 0.03, 0.05, 0.78 * alpha))
	draw_polyline(diamond, Color(1.0, 0.24, 0.20, 0.96 * alpha), 1.6, false)
	var core_col := Color(1.0, 0.86, 0.38, alpha)
	draw_line(Vector2(0.0, -r * 0.52), Vector2(0.0, r * 0.16), core_col, 1.8)
	draw_rect(Rect2(-1.0, r * 0.30, 2.0, 2.0), core_col, true)
