class_name PixelScreen2D
extends Control
## Экран игры: мир рисуется сразу в разрешении окна, а камера увеличивает его ровно
## в целое число раз, чтобы пиксели графики были одинаковыми. Так бойцы и камера движутся
## шагом в один пиксель экрана, а не в целый пиксель мира, и ничего не дрожит.
## Здесь же следование за героем, тряска и толчок от ударов. Что показывать, решает game_main_2d.gd.

const RES_HIGH := Vector2i(480, 270)
const RES_LOW := Vector2i(320, 180)
# Камера смотрит на грудь бойца, а не под ноги.
const LOOK_OFFSET := Vector2(0.0, -14.0)
const SHAKE_TIME := 0.14

@onready var viewport: SubViewport = $SubViewport
@onready var camera: Camera2D = $SubViewport/IsoPixelCamera2D
@onready var _display_rect: TextureRect = $DisplayRect

## Сколько пикселей мира видно на экране (примерно, точное число зависит от окна).
var resolution: Vector2i = RES_HIGH

var _camera_pos: Vector2 = Vector2.ZERO
# Точка фокуса камеры на двух последних тиках физики: камера в _process берёт
# промежуточное значение, совпадающее с тем, где интерполяция физики рисует игрока.
var _focus_prev: Vector2 = Vector2.ZERO
var _focus_curr: Vector2 = Vector2.ZERO
var _focus_valid: bool = false
# Во сколько раз увеличен мир: пиксель графики = столько пикселей экрана.
var _pixel_scale: int = 1
var _last_logical: Vector2 = Vector2(-1.0, -1.0)
var _last_real: Vector2 = Vector2(-1.0, -1.0)
var _last_resolution: Vector2i = Vector2i(-1, -1)
var _cached_rect: Rect2 = Rect2()
var _shake_amount: float = 0.0
var _shake_timer: float = 0.0
# Направленный толчок камеры (пиксели мира), затухает пружиной.
var _kick: Vector2 = Vector2.ZERO
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	fit_to_window()
	_display_rect.texture = viewport.get_texture()


func toggle_resolution() -> void:
	# Масштаб и размер SubViewport пересчитает fit_to_window.
	resolution = RES_LOW if resolution == RES_HIGH else RES_HIGH


func shake(amount: float) -> void:
	_shake_amount = maxf(_shake_amount, amount)
	_shake_timer = maxf(_shake_timer, SHAKE_TIME)


func kick(direction: Vector2, strength: float) -> void:
	if direction.length_squared() < 0.0001:
		return
	_kick = (_kick + direction.normalized() * strength).limit_length(4.0)


## Перенести камеру сразу, без плавного пролёта.
func snap_camera_to(world_pos: Vector2) -> void:
	_camera_pos = world_pos + LOOK_OFFSET
	camera.global_position = _to_screen_grid(_camera_pos)
	_focus_valid = false


## Каждый тик физики, после того как бойцы сдвинулись.
func track_focus(focus: Vector2) -> void:
	_focus_prev = _focus_curr if _focus_valid else focus
	_focus_curr = focus
	_focus_valid = true


## Каждый кадр. fallback — фокус на случай, если тика физики после переноса ещё не было.
func update_camera(delta: float, fallback: Vector2) -> void:
	var focus := fallback
	if _focus_valid:
		focus = _focus_prev.lerp(_focus_curr, Engine.get_physics_interpolation_fraction())
	_move_camera(focus, delta)


func _move_camera(target_pos: Vector2, delta: float) -> void:
	# Экспоненциальное сглаживание, не зависящее от FPS (раньше lerp(delta*9)
	# вёл себя по-разному на 60 и 144 Гц).
	_camera_pos = _camera_pos.lerp(target_pos, 1.0 - exp(-9.0 * delta))

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		if _shake_timer <= 0.0:
			_shake_amount = 0.0

	# Тряска: короткая, затухающая квадратично и в ~2 раза мягче прежней
	# (раньше до ±4 px мира каждый кадр — это само по себе «рябило» в глазах).
	var shake_vec := Vector2.ZERO
	if _shake_amount > 0.01 and _shake_timer > 0.0:
		var k := _shake_timer / SHAKE_TIME
		var amp := _shake_amount * 0.45 * k * k
		shake_vec = Vector2(_rng.randf_range(-amp, amp), _rng.randf_range(-amp, amp))

	# Толчок по направлению удара: во время хитстопа delta мала, поэтому кадр
	# удара «замирает» со сдвигом, а потом камера мягко возвращается.
	_kick = _kick.lerp(Vector2.ZERO, 1.0 - exp(-16.0 * delta))

	# Отставание камеры от героя округляем отдельно: иначе герой и камера перешагивают
	# на соседний пиксель в разные кадры, и герой дрожит на один пиксель экрана.
	var lag := _camera_pos + shake_vec + _kick - target_pos
	camera.global_position = _to_screen_grid(target_pos) + _to_screen_grid(lag)


## Ближайшая точка мира, которая попадает ровно в пиксель экрана: пол и стены остаются чёткими.
func _to_screen_grid(pos: Vector2) -> Vector2:
	return (pos * float(_pixel_scale)).round() / float(_pixel_scale)


## Масштаб — целое число, чтобы видимая область была ближе всего к resolution (480×270):
## при дробном пиксели выходят разной толщины и ползут при каждом сдвиге камеры.
## Возвращает прямоугольник картинки на экране: по нему HUD ставит полоски над врагами.
func fit_to_window() -> Rect2:
	var logical := get_viewport().get_visible_rect().size
	var real := Vector2(get_window().size)
	if logical.x < 1.0 or real.x < 1.0:
		return Rect2(_display_rect.position, _display_rect.size)
	if logical == _last_logical and real == _last_real and resolution == _last_resolution:
		return _cached_rect
	_last_logical = logical
	_last_real = real
	_last_resolution = resolution
	# canvas_items-стретч корня: логические единицы UI → реальные пиксели окна.
	var ui_scale := real.x / logical.x

	_pixel_scale = maxi(1, roundi(minf(real.x / float(resolution.x), real.y / float(resolution.y))))
	# Чётное число пикселей мира: тогда центр камеры не попадает между пикселями экрана.
	var half := Vector2i((real / float(_pixel_scale * 2)).ceil())
	var vp_size := half * 2 * _pixel_scale
	if viewport.size != vp_size:
		viewport.size = vp_size
	camera.zoom = Vector2.ONE * float(_pixel_scale)

	_display_rect.position = ((real - Vector2(vp_size)) * 0.5).floor() / ui_scale
	_display_rect.size = Vector2(vp_size) / ui_scale
	_cached_rect = Rect2(_display_rect.position, _display_rect.size)
	return _cached_rect
