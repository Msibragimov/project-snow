@tool
class_name Brazier2D
extends StaticBody2D
## Жаровня: мерцание огня.

@export var anim_frames: int = 4
@export var anim_fps: float = 8.0
@export var frame_size: Vector2i = Vector2i(24, 36)
@export var base_light_energy: float = 1.25

var _time: float = 0.0
var _phase: float = 0.0
var _sprite: Sprite2D
var _light: PointLight2D


func _ready() -> void:
	_sprite = get_node_or_null("Sprite2D") as Sprite2D
	_light = get_node_or_null("PointLight2D") as PointLight2D
	if not Engine.is_editor_hint():
		_phase = randf() * TAU


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_time += delta
	if _sprite != null and anim_frames > 1:
		var idx := int(floor((_time + _phase) * anim_fps)) % anim_frames
		_sprite.region_enabled = true
		_sprite.region_rect = Rect2(idx * frame_size.x, 0, frame_size.x, frame_size.y)
	if _light != null:
		_light.energy = base_light_energy + sin(_time * 9.0 + _phase) * 0.14
