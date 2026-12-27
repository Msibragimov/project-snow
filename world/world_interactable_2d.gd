@tool
class_name WorldInteractable2D
extends Node2D
## Предмет мира, с которым взаимодействуют по [F]: Костёр, Торговец, сундук, рычаг, врата, руна, лут.
## Что происходит при нажатии, решает game_main_2d.gd.

@export_enum("bonfire", "merchant", "lever", "shortcut_gate", "chest", "fog_gate", "rune_stone", "loot_drop") var kind: String = "rune_stone"
@export var interact_id: String = ""
@export var prompt_text: String = "[F] Взаимодействовать"
@export var interact_radius: float = 54.0

@export_group("Rune Stone")
@export_multiline var rune_text: String = ""

@export_group("Loot & Chest Rewards")
@export var grants_relic: bool = false
@export var loot_gold: int = 0
@export var loot_smoked_venison: int = 0
@export var loot_north_candy: int = 0
@export var loot_ration: int = 0
@export var loot_antidote: int = 0
@export var loot_ash_resin: int = 0

@export_group("Animation & Light")
@export var anim_frames: int = 1
@export var anim_fps: float = 4.0
@export var frame_size: Vector2i = Vector2i(32, 32)
@export var triggered_frame_index: int = 1
@export var hide_on_triggered: bool = false
@export var flicker_light_base: float = 0.0
@export var flicker_light_amp: float = 0.12

var is_triggered: bool = false
var _time: float = 0.0
var _phase: float = 0.0
var _sprite: Sprite2D
var _body: StaticBody2D
var _light: PointLight2D


func _ready() -> void:
	_sprite = get_node_or_null("Sprite2D") as Sprite2D
	_body = get_node_or_null("StaticBody2D") as StaticBody2D
	_light = get_node_or_null("PointLight2D") as PointLight2D
	if not Engine.is_editor_hint():
		add_to_group("world_interactable")
		_phase = randf() * TAU


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_time += delta
	if _sprite != null and not is_triggered and anim_frames > 1:
		var idx := int(floor((_time + _phase) * anim_fps)) % anim_frames
		_sprite.region_enabled = true
		_sprite.region_rect = Rect2(idx * frame_size.x, 0, frame_size.x, frame_size.y)
	if _light != null and flicker_light_base > 0.0:
		_light.energy = flicker_light_base + sin((_time + _phase) * 7.5) * flicker_light_amp + cos((_time + _phase) * 13.0) * (flicker_light_amp * 0.5)


func set_triggered(triggered: bool) -> void:
	is_triggered = triggered
	if hide_on_triggered:
		visible = not triggered
	if _sprite != null and not hide_on_triggered:
		var f_idx := triggered_frame_index if triggered else 0
		_sprite.region_enabled = true
		_sprite.region_rect = Rect2(f_idx * frame_size.x, 0, frame_size.x, frame_size.y)
	set_collider_disabled(triggered)


func set_collider_disabled(disabled: bool) -> void:
	if _body == null:
		return
	for ch in _body.get_children():
		if ch is CollisionPolygon2D:
			(ch as CollisionPolygon2D).set_deferred("disabled", disabled)
		elif ch is CollisionShape2D:
			(ch as CollisionShape2D).set_deferred("disabled", disabled)


func reset_state() -> void:
	set_triggered(false)


func get_rewards_dict() -> Dictionary:
	var d: Dictionary = {}
	if grants_relic:
		d["relic"] = true
	if loot_gold > 0:
		d["gold"] = loot_gold
	if loot_smoked_venison > 0:
		d["smoked_venison"] = loot_smoked_venison
	if loot_north_candy > 0:
		d["north_candy"] = loot_north_candy
	if loot_ration > 0:
		d["ration"] = loot_ration
	if loot_antidote > 0:
		d["antidote"] = loot_antidote
	if loot_ash_resin > 0:
		d["ash_resin"] = loot_ash_resin
	return d


func can_interact(in_combat: bool, boss_alive: bool) -> bool:
	match kind:
		"bonfire", "merchant":
			return true
		"lever", "shortcut_gate", "chest", "loot_drop":
			return not is_triggered
		"fog_gate":
			return not is_triggered and boss_alive
		"rune_stone":
			return not in_combat
	return false


func build_interact_payload() -> Dictionary:
	var data: Dictionary = {}
	if kind == "rune_stone":
		data["text"] = rune_text
	elif kind == "chest" or kind == "loot_drop":
		data = get_rewards_dict()
	return {
		"kind": kind,
		"id": interact_id if interact_id != "" else name,
		"pos": global_position,
		"prompt": prompt_text,
		"data": data,
		"node": self,
	}
