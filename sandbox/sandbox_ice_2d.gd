@tool
class_name SandboxIce2D
extends Node2D
## Ледяная вода песочницы: замедляет героя и копит Обморожение, как в игре.
## Передвигай узел Ice в sandbox_level.tscn, размер — half_size.

## Половина стороны в клетках.
@export var half_size: int = 6:
	set(value):
		half_size = value
		queue_redraw()


func contains(world_pos: Vector2) -> bool:
	var g := IsoMath.iso_to_grid(world_pos - global_position)
	return maxf(absf(g.x), absf(g.y)) <= float(half_size)


func _draw() -> void:
	var s := float(half_size)
	var shore := PackedVector2Array([
		IsoMath.grid_to_iso(-s, -s), IsoMath.grid_to_iso(s, -s),
		IsoMath.grid_to_iso(s, s), IsoMath.grid_to_iso(-s, s), IsoMath.grid_to_iso(-s, -s),
	])
	draw_colored_polygon(shore.slice(0, 4), Color(0.26, 0.48, 0.62))
	draw_polyline(shore, Color(0.66, 0.88, 0.98), 1.0)
