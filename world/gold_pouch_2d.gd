class_name GoldPouch2D
extends Node2D
## Мешок Золота на месте смерти. Сумму задаёт Arena2D.spawn_gold_pouch().

const FRAMES := 4
const FPS := 5.0

var amount: int = 0
var _time: float = 0.0
@onready var _sprite: Sprite2D = $Sprite


func _process(delta: float) -> void:
	_time += delta
	_sprite.frame = int(_time * FPS) % FRAMES


func build_interact_payload() -> Dictionary:
	return {
		"kind": "gold_pouch",
		"id": "pouch",
		"pos": global_position,
		"prompt": "[F] Забрать Золото (%d)" % amount,
		"data": {"amount": amount},
		"node": null,
	}
