@tool
class_name SandboxFloor2D
extends Node2D
## Клетчатый пол песочницы. Виден и в редакторе, и в игре.

## Половина стороны площадки в клетках.
@export var half_size: int = 26:
	set(value):
		half_size = value
		queue_redraw()


func corners() -> PackedVector2Array:
	var s := float(half_size)
	return PackedVector2Array([
		IsoMath.grid_to_iso(-s, -s), IsoMath.grid_to_iso(s, -s),
		IsoMath.grid_to_iso(s, s), IsoMath.grid_to_iso(-s, s),
	])


func _draw() -> void:
	draw_colored_polygon(corners(), Color(0.20, 0.22, 0.27))
	# Толщина 1.0 — ровно пиксель графики: тоньше линия потеряется в PixelGroup2D.
	for i in range(-half_size, half_size + 1):
		var col := Color(0.36, 0.40, 0.48) if i % 5 == 0 else Color(0.25, 0.28, 0.34)
		draw_line(IsoMath.grid_to_iso(i, -half_size), IsoMath.grid_to_iso(i, half_size), col, 1.0)
		draw_line(IsoMath.grid_to_iso(-half_size, i), IsoMath.grid_to_iso(half_size, i), col, 1.0)
