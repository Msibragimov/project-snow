class_name PixelBurst2D
extends CPUParticles2D
## Одноразовая вспышка пикселей. Удаляет себя сама, когда частицы погасли.


func _init() -> void:
	one_shot = true
	explosiveness = 1.0
	z_index = 6


func _ready() -> void:
	finished.connect(queue_free)
	emitting = true
