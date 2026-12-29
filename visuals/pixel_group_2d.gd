@tool
class_name PixelGroup2D
extends CanvasGroup
## Всё, что дети рисуют кодом (_draw), выходит крупными пикселями, как спрайты.
## Сетка пикселей едет вместе с узлом, поэтому движение остаётся плавным.
## Новый эффект: add_child(PixelGroup2D.wrap(effect)). Линиям задавай толщину от 1.0, тоньше пропадут.
## z_index ставь группе, а не ребёнку: ребёнок с другим z_index рисуется мимо группы.

const GROUP_SHADER := preload("res://visuals/pixel_group.gdshader")
const INK_LIT := preload("res://visuals/pixel_ink_lit.gdshader")
const INK_UNLIT := preload("res://visuals/pixel_ink_unlit.gdshader")

# Материалы общие на всю игру: у них нет своих настроек.
static var _group_material: ShaderMaterial
static var _lit_material: ShaderMaterial
static var _unlit_material: ShaderMaterial

## Рисунок не темнеет в сумерках и не ловит свет факелов.
@export var unlit: bool = false

var _is_wrapper: bool = false


## Обернуть эффект, который живёт недолго: группа удалится вместе с ним.
static func wrap(effect: Node2D, is_unlit: bool = false) -> PixelGroup2D:
	var group := PixelGroup2D.new()
	group._is_wrapper = true
	group.unlit = is_unlit
	group.position = effect.position
	group.z_index = effect.z_index
	effect.position = Vector2.ZERO
	effect.z_index = 0
	group.add_child(effect)
	return group


func _init() -> void:
	if _group_material == null:
		_group_material = _make_material(GROUP_SHADER)
		_lit_material = _make_material(INK_LIT)
		_unlit_material = _make_material(INK_UNLIT)
	material = _group_material
	child_exiting_tree.connect(_on_child_exiting)


func _ready() -> void:
	for child in get_children():
		if child is CanvasItem:
			(child as CanvasItem).material = _unlit_material if unlit else _lit_material


static func _make_material(shader: Shader) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = shader
	return made


func _on_child_exiting(child: Node) -> void:
	if _is_wrapper and child.is_queued_for_deletion():
		queue_free()
