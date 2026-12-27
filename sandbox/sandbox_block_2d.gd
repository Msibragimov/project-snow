@tool
class_name SandboxBlock2D
extends StaticBody2D
## Блок-укрытие песочницы размером в одну клетку. Перетаскивай и копируй в sandbox_level.tscn.

const HEIGHT := Vector2(0, -22)

@onready var _shape: CollisionPolygon2D = $CollisionPolygon2D


func grid_cell() -> Vector2i:
	var g := IsoMath.iso_to_grid(global_position)
	return Vector2i(roundi(g.x), roundi(g.y))


func _draw() -> void:
	var base := _shape.polygon  # Ромб: верх, право, низ, лево.
	draw_colored_polygon(PackedVector2Array([base[3], base[2], base[2] + HEIGHT, base[3] + HEIGHT]), Color(0.42, 0.45, 0.52))
	draw_colored_polygon(PackedVector2Array([base[2], base[1], base[1] + HEIGHT, base[2] + HEIGHT]), Color(0.34, 0.37, 0.44))
	draw_colored_polygon(PackedVector2Array([base[0] + HEIGHT, base[1] + HEIGHT, base[2] + HEIGHT, base[3] + HEIGHT]), Color(0.55, 0.59, 0.66))
