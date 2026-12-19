class_name Arena2D
extends Node2D

const SPRITE_DIR := "res://assets/sprites_2d/"

@onready var ground_layer: TileMapLayer = get_node_or_null("GroundLayer") as TileMapLayer
@onready var y_sort_root: Node2D = get_node_or_null("YSortRoot") as Node2D

var altar_world_pos: Vector2 = Vector2.ZERO
var player_spawn_pos: Vector2 = Vector2.ZERO
var boss_spawn_pos: Vector2 = Vector2.ZERO
var boss_entry_inside_pos: Vector2 = Vector2.ZERO
var merchant_world_pos: Vector2 = Vector2.ZERO
var fog_gate_world_pos: Vector2 = Vector2.ZERO

var _interactables: Array[WorldInteractable2D] = []
var _shortcut_gates: Array[WorldInteractable2D] = []
var _levers: Array[WorldInteractable2D] = []
var _fog_gates: Array[WorldInteractable2D] = []

var _gold_pouch_node: Node2D
var _gold_pouch_sprite: Sprite2D
var _gold_pouch_amount: int = 0
var _gold_pouch_pos: Vector2 = Vector2.ZERO
var _pouch_anim_time: float = 0.0


func _ready() -> void:
	if y_sort_root == null:
		y_sort_root = Node2D.new()
		y_sort_root.name = "YSortRoot"
		y_sort_root.y_sort_enabled = true
		add_child(y_sort_root)
	_index_scene_objects()


func _index_scene_objects() -> void:
	_interactables.clear()
	_shortcut_gates.clear()
	_levers.clear()
	_fog_gates.clear()

	_collect_interactables(self)

	var pl_marker := get_node_or_null("Markers/PlayerSpawn") as Marker2D
	var pl_node := y_sort_root.get_node_or_null("Player") as Node2D
	if pl_marker != null:
		player_spawn_pos = pl_marker.global_position
	elif pl_node != null:
		player_spawn_pos = pl_node.global_position

	var boss_in_marker := get_node_or_null("Markers/BossEntryInside") as Marker2D
	if boss_in_marker != null:
		boss_entry_inside_pos = boss_in_marker.global_position

	var boss_node := get_boss_node()
	if boss_node != null:
		boss_spawn_pos = boss_node.global_position


func _collect_interactables(node: Node) -> void:
	if node is WorldInteractable2D:
		var wi := node as WorldInteractable2D
		_interactables.append(wi)
		match wi.kind:
			"bonfire":
				altar_world_pos = wi.global_position
			"merchant":
				merchant_world_pos = wi.global_position
			"shortcut_gate":
				_shortcut_gates.append(wi)
			"lever":
				_levers.append(wi)
			"fog_gate":
				fog_gate_world_pos = wi.global_position
				_fog_gates.append(wi)
	for ch in node.get_children():
		_collect_interactables(ch)


func get_player_node() -> Player2D:
	if y_sort_root == null:
		return null
	for ch in y_sort_root.get_children():
		if ch is Player2D:
			return ch as Player2D
	return null


func get_boss_node() -> EnemyKnight2D:
	if y_sort_root == null:
		return null
	for ch in y_sort_root.get_children():
		if ch is EnemyKnight2D:
			return ch as EnemyKnight2D
	return null


func get_mob_nodes() -> Array[EnemyMob2D]:
	var out: Array[EnemyMob2D] = []
	if y_sort_root == null:
		return out
	for ch in y_sort_root.get_children():
		if ch is EnemyMob2D:
			out.append(ch as EnemyMob2D)
	return out


## Астральная арена дуэли с Тенью (вне тайлов): внутри её эллипса всё «проходимо».
var astral_zone: Node2D = null


func is_walkable_world(world_pos: Vector2) -> bool:
	if astral_zone != null and is_instance_valid(astral_zone) and astral_zone.has_method("contains"):
		if bool(astral_zone.call("contains", world_pos)):
			return true
	if ground_layer == null:
		return true
	var cell := ground_layer.local_to_map(ground_layer.to_local(world_pos))
	var td := ground_layer.get_cell_tile_data(cell)
	if td == null:
		return false
	return td.get_collision_polygons_count(0) == 0


func is_in_ice_water(world_pos: Vector2) -> bool:
	if ground_layer == null:
		return false
	var cell := ground_layer.local_to_map(ground_layer.to_local(world_pos))
	var td := ground_layer.get_cell_tile_data(cell)
	if td == null:
		return false
	return bool(td.get_custom_data("ice_water"))


func open_shortcut() -> void:
	for gate in _shortcut_gates:
		if is_instance_valid(gate):
			gate.set_triggered(true)
	for lev in _levers:
		if is_instance_valid(lev):
			lev.set_triggered(true)


func open_chest(chest_node: WorldInteractable2D = null) -> void:
	if chest_node != null and is_instance_valid(chest_node):
		chest_node.set_triggered(true)
		return
	for wi in _interactables:
		if is_instance_valid(wi) and wi.kind == "chest":
			wi.set_triggered(true)


func set_fog_gate_locked(locked: bool) -> void:
	for fg in _fog_gates:
		if is_instance_valid(fg) and not fg.is_triggered:
			fg.set_collider_disabled(not locked)


func clear_fog_gate() -> void:
	for fg in _fog_gates:
		if is_instance_valid(fg):
			fg.set_triggered(true)


func collect_loot_node(loot_id: String, loot_node: WorldInteractable2D = null) -> void:
	if loot_node != null and is_instance_valid(loot_node):
		loot_node.set_triggered(true)
		return
	for wi in _interactables:
		if is_instance_valid(wi) and wi.kind == "loot_drop" and (wi.interact_id == loot_id or wi.name == loot_id):
			wi.set_triggered(true)
			break


func reset_full_world() -> void:
	for wi in _interactables:
		if is_instance_valid(wi):
			wi.reset_state()
	clear_gold_pouch()


func spawn_gold_pouch(pos: Vector2, amount: int) -> void:
	clear_gold_pouch()
	if amount <= 0:
		return
	_gold_pouch_amount = amount
	_gold_pouch_pos = pos
	_gold_pouch_node = Node2D.new()
	_gold_pouch_node.name = "GoldPouch"
	_gold_pouch_node.position = pos
	y_sort_root.add_child(_gold_pouch_node)

	_gold_pouch_sprite = Sprite2D.new()
	_gold_pouch_sprite.texture = AssetCache2D.get_canvas_texture(SPRITE_DIR + "gold_pouch.png", SPRITE_DIR + "gold_pouch_n.png")
	_gold_pouch_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_gold_pouch_sprite.region_enabled = true
	_gold_pouch_sprite.region_rect = Rect2(0, 0, 24, 24)
	_gold_pouch_sprite.position = Vector2(0, -6)
	_gold_pouch_node.add_child(_gold_pouch_sprite)


func clear_gold_pouch() -> void:
	_gold_pouch_amount = 0
	_gold_pouch_pos = Vector2.ZERO
	_gold_pouch_sprite = null
	if _gold_pouch_node != null and is_instance_valid(_gold_pouch_node):
		_gold_pouch_node.queue_free()
	_gold_pouch_node = null


func get_gold_pouch_info() -> Dictionary:
	return {
		"active": _gold_pouch_amount > 0 and _gold_pouch_node != null,
		"amount": _gold_pouch_amount,
		"pos": _gold_pouch_pos,
	}


func get_nearest_interactable(player_pos: Vector2, in_combat: bool, boss_alive: bool) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 54.0

	if _gold_pouch_amount > 0 and _gold_pouch_node != null and is_instance_valid(_gold_pouch_node):
		var dp := IsoMath.iso_distance(player_pos, _gold_pouch_pos)
		if dp < best_d:
			best_d = dp
			best = {
				"kind": "gold_pouch",
				"id": "pouch",
				"pos": _gold_pouch_pos,
				"prompt": "[F] Забрать Золото (%d)" % _gold_pouch_amount,
				"data": {"amount": _gold_pouch_amount},
				"node": null,
			}

	for wi in _interactables:
		if not is_instance_valid(wi) or not wi.can_interact(in_combat, boss_alive):
			continue
		var d := IsoMath.iso_distance(player_pos, wi.global_position)
		if d < minf(best_d, wi.interact_radius):
			best_d = d
			best = wi.build_interact_payload()

	return best


func _process(delta: float) -> void:
	if _gold_pouch_sprite != null and is_instance_valid(_gold_pouch_sprite):
		_pouch_anim_time += delta
		var gf := int(floor(_pouch_anim_time * 5.0)) % 4
		_gold_pouch_sprite.region_rect = Rect2(gf * 24, 0, 24, 24)
