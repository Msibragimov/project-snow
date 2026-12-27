class_name DodgeGhost2D
extends Node2D
## Идеальное уклонение: силуэт героя остаётся там, где его ждал удар, и зелёный след тянется
## к герою. Обычный перекат этого не даёт. Стоит на месте, хотя висит на герое; удаляется сам.

const DURATION := 0.45

var hero: Node2D
var from: Vector2 = Vector2.ZERO  # Где герой нажал Рывок, в мире.
var body_radius: float = 7.0
var body_height: float = 30.0
var color: Color = Color.WHITE
var _t: float = 0.0


func _ready() -> void:
	top_level = true
	global_position = from
	reset_physics_interpolation()


func _process(delta: float) -> void:
	_t += delta
	if _t >= DURATION or not is_instance_valid(hero):
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var fade := 1.0 - _t / DURATION
	# След: тонкий у силуэта, широкий у героя.
	var to_hero := hero.global_position - global_position
	if to_hero.length() > 4.0:
		var side := to_hero.normalized().orthogonal() * body_radius
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, to_hero + side, to_hero - side]), Color(color, 0.55 * fade))
	var r := body_radius
	var outline := PackedVector2Array()
	for i in 9:  # Низ, потом крышка: контур столбика.
		outline.append(Vector2(cos(PI * i / 8.0) * r, sin(PI * i / 8.0) * r * 0.5))
	for i in 9:
		outline.append(Vector2(-cos(PI * i / 8.0) * r, -body_height - sin(PI * i / 8.0) * r * 0.5))
	draw_colored_polygon(outline, Color(color, 0.40 * fade))
	outline.append(outline[0])
	draw_polyline(outline, Color(1.0, 1.0, 1.0, fade), 1.0)
