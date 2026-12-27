class_name ShockwaveRing2D
extends Node2D
## Кольцо ударной волны на земле. Живёт duration секунд и удаляется само.

var ring_color: Color = Color(0.75, 0.94, 1.0, 1.0)
var max_radius: float = 52.0
var duration: float = 0.30
var _t: float = 0.0

func _process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var u := clampf(_t / maxf(duration, 0.01), 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - u, 2.4)
	var r := lerpf(6.0, max_radius, eased)
	var alpha := (1.0 - u) * 0.92
	var col := Color(ring_color.r, ring_color.g, ring_color.b, alpha)
	# Isometric 2:1 flattened ellipse ring for authentic ground shockwave
	var pts := PackedVector2Array()
	var segs := 28
	for i in range(segs + 1):
		var ang := (float(i) / float(segs)) * TAU
		pts.append(Vector2(cos(ang) * r, sin(ang) * r * 0.5))
	draw_polyline(pts, col, 2.0, false)
	if r > 12.0:
		var inner_pts := PackedVector2Array()
		var r2 := r * 0.72
		var col2 := Color(1.0, 1.0, 1.0, alpha * 0.55)
		for i in range(segs + 1):
			var ang := (float(i) / float(segs)) * TAU
			inner_pts.append(Vector2(cos(ang) * r2, sin(ang) * r2 * 0.5))
		draw_polyline(inner_pts, col2, 1.0, false)
