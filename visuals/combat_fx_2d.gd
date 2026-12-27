class_name CombatFx2D
extends Node
## Искры и звуки бойца. Узел "Fx" в сцене бойца слушает его сигнал combat_event и решает,
## чем ответить. Бой про искры и звуки не знает: новую графику или звук подключают здесь,
## в наследниках (player_fx_2d.gd, enemy_fx_2d.gd и рядом), не трогая бой.

# Облик берём у бойца каждый раз: песочница меняет спрайты на фигуры на ходу.
var rig: SpriteRig2D:
	get:
		return get_parent().get("rig") as SpriteRig2D


func _ready() -> void:
	get_parent().connect("combat_event", _on_combat_event)


func _on_combat_event(_event: StringName, _data: Dictionary) -> void:
	pass


func sound(sfx_name: String, pitch_jitter: float, volume_db: float) -> void:
	SfxSynth.play_sound(sfx_name, pitch_jitter, volume_db)
