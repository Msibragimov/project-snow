class_name ParryWave2D
extends Node2D
## Волна парирования на земле: белый полумесяц летит от того, кто отбил, к тому, чей удар
## отбит. Только у парирования: блок и попадание её не дают. Удаляется сама.

const DURATION := 0.42
const RADIUS_FROM := 16.0
const RADIUS_TO := 66.0
const THICKNESS := 15.0
const HALF_ANGLE := 1.25

var toward: Vector2 = Vector2.RIGHT  # Направление на экране.
var _t: float = 0.0


func _process(delta: float) -> void:
	_t += delta
	if _t >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var u := _t / DURATION
	var radius := lerpf(RADIUS_FROM, RADIUS_TO, 1.0 - pow(1.0 - u, 2.2))
	var middle := Vector2(toward.x, toward.y * 2.0).angle()
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 17:
		var side := lerpf(-1.0, 1.0, float(i) / 16.0)
		var ray := Vector2(cos(middle + side * HALF_ANGLE), sin(middle + side * HALF_ANGLE) * 0.5)
		outer.append(ray * radius)
		# Полумесяц: толстый посередине, острый по краям.
		inner.append(ray * (radius - 1.0 - THICKNESS * (1.0 - side * side)))
	inner.reverse()
	var fade := 1.0 - u * u
	draw_colored_polygon(outer + inner, Color(0.80, 0.95, 1.0, 0.75 * fade))
	draw_polyline(outer, Color(1.0, 1.0, 1.0, fade), 2.0)
