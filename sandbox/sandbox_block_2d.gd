@tool
class_name SandboxBlock2D
extends StaticBody2D
## Блок-укрытие песочницы размером в одну клетку. Перетаскивай и копируй в sandbox_level.tscn.
## Рисуется одним общим запечённым пиксельным спрайтом вместо CanvasGroup на каждый блок.

const HEIGHT := Vector2(0, -22)
const TEX_W := 32
const TEX_H := 38
const ORIGIN_X := 16.0
const ORIGIN_Y := 30.0
const COL_LEFT := Color(0.42, 0.45, 0.52)
const COL_RIGHT := Color(0.34, 0.37, 0.44)
const COL_TOP := Color(0.55, 0.59, 0.66)

static var _cached_texture: ImageTexture
static var _unlit_material: CanvasItemMaterial

@onready var _look: Sprite2D = $Look


func _ready() -> void:
	if _cached_texture == null:
		_cached_texture = _bake_block_texture()
	if _unlit_material == null:
		_unlit_material = CanvasItemMaterial.new()
		_unlit_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_look.texture = _cached_texture
	_look.material = _unlit_material


func grid_cell() -> Vector2i:
	var g := IsoMath.iso_to_grid(global_position)
	return Vector2i(roundi(g.x), roundi(g.y))


static func _bake_block_texture() -> ImageTexture:
	var img := Image.create(TEX_W, TEX_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for py in TEX_H:
		var y := (float(py) + 0.5) - ORIGIN_Y
		for px in TEX_W:
			var x := (float(px) + 0.5) - ORIGIN_X
			# Верхняя крышка (ромб с центром (0, -22), полуоси 16×8).
			if absf(x) / 16.0 + absf(y + 22.0) / 8.0 <= 1.0:
				img.set_pixel(px, py, COL_TOP)
			elif x < 0.0:
				# Левая грань: от верхнего ребра к нижнему (x ∈ [-16, 0]).
				var bot_y := (x + 16.0) * 0.5
				var top_y := bot_y - 22.0
				if y >= top_y and y <= bot_y:
					img.set_pixel(px, py, COL_LEFT)
			else:
				# Правая грань: от верхнего ребра к нижнему (x ∈ [0, 16]).
				var bot_y := (16.0 - x) * 0.5
				var top_y := bot_y - 22.0
				if y >= top_y and y <= bot_y:
					img.set_pixel(px, py, COL_RIGHT)
	return ImageTexture.create_from_image(img)
