class_name ShadowTelegraph2D
extends Node2D
## Разметка удара Тени на земле: сектор заливается к моменту удара, точки над головой — длина серии.

var active: bool = false
var dir: Vector2 = Vector2.RIGHT
var reach: float = 40.0
var prog: float = 0.0
var col: Color = Color.WHITE
var half_angle: float = 0.85
var pips: int = 0
var hold: bool = false
var flash: float = 0.0
var _t: float = 0.0

func _process(delta: float) -> void:
	_t += delta
	flash = maxf(0.0, flash - delta * 5.0)
	queue_redraw()

func _sector(r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(Vector2.ZERO)
	var base := atan2(dir.y * 2.0, dir.x)
	var n := 12
	for i in range(n + 1):
		var a := base - half_angle + 2.0 * half_angle * float(i) / float(n)
		pts.append(Vector2(cos(a), sin(a) * 0.5) * r)
	return pts

func _draw() -> void:
	# Точки серии над головой: сколько ударов осталось.
	for i in range(pips):
		var x := -float(pips - 1) * 3.0 + float(i) * 6.0
		draw_rect(Rect2(x - 1.5, -46.0, 3.0, 3.0), Color(1.0, 1.0, 1.0, 0.95))
	if not active and flash <= 0.0:
		return
	var c := col
	if hold:
		c.a = 0.5 + 0.5 * sin(_t * 22.0)
	draw_colored_polygon(_sector(reach), Color(c.r, c.g, c.b, 0.14))
	var outline := _sector(reach)
	outline.remove_at(0)
	draw_polyline(outline, Color(c.r, c.g, c.b, 0.55), 1.0)
	if prog > 0.02:
		draw_colored_polygon(_sector(reach * clampf(prog, 0.0, 1.0)), Color(c.r, c.g, c.b, 0.38 * c.a + 0.1))
	# Блик перед ударом — «сейчас».
	if prog > 0.84 and active:
		var g := Vector2(dir.x, dir.y) * 6.0 + Vector2(0.0, -30.0)
		draw_line(g + Vector2(-4, 0), g + Vector2(4, 0), Color(1, 1, 1, 0.95), 1.0)
		draw_line(g + Vector2(0, -4), g + Vector2(0, 4), Color(1, 1, 1, 0.95), 1.0)
	if flash > 0.0:
		draw_colored_polygon(_sector(reach), Color(c.r, c.g, c.b, 0.45 * flash))
