class_name AstralArena2D
extends Node2D

## Астральная арена для дуэли с Тенью: минимальная графика (_draw), изо-эллипс
## пола с рунным кругом и парящими искрами. Держит бойцов внутри эллипса.

const RX: float = 150.0
const RY: float = 75.0

var _bodies: Array[Node2D] = []
var _t: float = 0.0
var _motes: Array[Vector3] = []  # x, y, фаза
var _rng := RandomNumberGenerator.new()

@onready var _look: Node2D = $Pixels/Look


func _ready() -> void:
	_rng.randomize()
	_look.draw.connect(_draw_look)
	for i in range(28):
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf())
		_motes.append(Vector3(cos(a) * RX * r, sin(a) * RY * r, _rng.randf() * TAU))


func track(body: Node2D) -> void:
	if body != null and not _bodies.has(body):
		_bodies.append(body)


func contains(world_pos: Vector2) -> bool:
	var local := world_pos - global_position
	return (local.x * local.x) / (RX * RX) + (local.y * local.y) / (RY * RY) <= 1.0


func untrack_all() -> void:
	_bodies.clear()


func _physics_process(delta: float) -> void:
	_t += delta
	for b in _bodies:
		if b == null or not is_instance_valid(b):
			continue
		var local := b.global_position - global_position
		var e := (local.x * local.x) / (RX * RX) + (local.y * local.y) / (RY * RY)
		if e > 1.0:
			b.global_position = global_position + local / sqrt(e) * 0.995
	_look.queue_redraw()


func _ellipse(rx: float, ry: float, n: int = 48) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(n + 1):
		var a := TAU * float(i) / float(n)
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _draw_look() -> void:
	# Фон бездны вокруг арены.
	_look.draw_rect(Rect2(-1600.0, -1000.0, 3200.0, 2000.0), Color(0.03, 0.02, 0.06, 1.0))
	# Пол: тёмная бездна с фиолетовым свечением к центру.
	_look.draw_colored_polygon(_ellipse(RX + 18.0, RY + 9.0), Color(0.05, 0.03, 0.10, 0.85))
	_look.draw_colored_polygon(_ellipse(RX, RY), Color(0.12, 0.08, 0.22, 1.0))
	_look.draw_colored_polygon(_ellipse(RX * 0.66, RY * 0.66), Color(0.17, 0.11, 0.30, 1.0))
	_look.draw_colored_polygon(_ellipse(RX * 0.33, RY * 0.33), Color(0.22, 0.14, 0.38, 1.0))
	# Края и рунный круг.
	var pulse := 0.55 + 0.25 * sin(_t * 2.2)
	_look.draw_polyline(_ellipse(RX, RY), Color(0.66, 0.46, 1.0, pulse), 1.5)
	_look.draw_polyline(_ellipse(RX * 0.5, RY * 0.5), Color(0.56, 0.40, 0.92, 0.45), 1.0)
	for i in range(12):
		var a := TAU * float(i) / 12.0 + _t * 0.15
		var p := Vector2(cos(a) * RX * 0.5, sin(a) * RY * 0.5)
		_look.draw_rect(Rect2(p - Vector2(1.5, 1.0), Vector2(3.0, 2.0)), Color(0.86, 0.72, 1.0, 0.7))
	# Парящие искры (поднимаются и гаснут).
	for m in _motes:
		var ph := fmod(m.z + _t * 0.6, TAU)
		var rise := fmod(ph / TAU * 28.0, 28.0)
		var alpha := sin(ph * 0.5) * 0.8
		if alpha > 0.05:
			_look.draw_rect(Rect2(Vector2(m.x, m.y - rise), Vector2(1.0, 1.0)), Color(0.80, 0.66, 1.0, alpha))
