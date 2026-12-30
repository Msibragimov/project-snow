class_name HudEnemyOverlay2D
extends Control

## Projects enemy HP/Posture/Stun bars and Sekiro lock-on reticle onto screen space.

var _bars_pool: Array[Dictionary] = []
var _summon_bars_pool: Array[Dictionary] = []
var _lock_reticle: HudWidgets2D.SekiroLockReticleControl
# Позиции врагов и стражей на двух последних тиках физики (как в PixelScreen2D):
# в Godot 4 2D у Node2D нет get_global_transform_interpolated(), поэтому интерполируем
# полоски и прицел через Engine.get_physics_interpolation_fraction().
var _pos_prev: Dictionary = {}
var _pos_curr: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_pool()


func _build_pool() -> void:
	for _i in range(8):
		var bar_root := Control.new()
		bar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_root.visible = false
		add_child(bar_root)

		var bg := ColorRect.new()
		bg.color = Color(0.05, 0.05, 0.07, 0.88)
		bg.size = Vector2(120.0, 16.0)
		bar_root.add_child(bg)

		var hp_fill := ColorRect.new()
		hp_fill.color = Color(0.72, 0.16, 0.18, 1.0)
		hp_fill.position = Vector2(2.0, 2.0)
		hp_fill.size = Vector2(116.0, 5.0)
		bg.add_child(hp_fill)

		var pos_fill := ColorRect.new()
		pos_fill.color = Color(0.92, 0.74, 0.26, 1.0)
		pos_fill.position = Vector2(2.0, 8.0)
		pos_fill.size = Vector2(0.0, 3.0)
		bg.add_child(pos_fill)

		var stun_fill := ColorRect.new()
		stun_fill.color = Color(1.0, 0.56, 0.22, 1.0)
		stun_fill.position = Vector2(2.0, 12.0)
		stun_fill.size = Vector2(0.0, 2.0)
		stun_fill.visible = false
		bg.add_child(stun_fill)

		var st_lbl := Label.new()
		st_lbl.text = "КАЗНЬ"
		st_lbl.position = Vector2(12.0, -18.0)
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.visible = false
		bar_root.add_child(st_lbl)

		_bars_pool.append({
			"root": bar_root,
			"hp": hp_fill,
			"pos": pos_fill,
			"stun": stun_fill,
			"lbl": st_lbl,
		})

	_lock_reticle = HudWidgets2D.SekiroLockReticleControl.new()
	_lock_reticle.visible = false
	add_child(_lock_reticle)

	for _j in range(4):
		var s_root := Control.new()
		s_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s_root.visible = false
		add_child(s_root)

		var s_bg := ColorRect.new()
		s_bg.color = Color(0.04, 0.06, 0.12, 0.88)
		s_bg.size = Vector2(84.0, 9.0)
		s_root.add_child(s_bg)

		var s_hp := ColorRect.new()
		s_hp.color = Color(0.60, 0.88, 1.0, 1.0)
		s_hp.position = Vector2(2.0, 2.0)
		s_hp.size = Vector2(80.0, 5.0)
		s_bg.add_child(s_hp)

		var s_lbl := Label.new()
		s_lbl.position = Vector2(0.0, -15.0)
		s_lbl.size = Vector2(84.0, 14.0)
		s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s_lbl.add_theme_font_size_override("font_size", 10)
		s_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		s_lbl.add_theme_constant_override("outline_size", 3)
		s_lbl.modulate = Color(0.80, 0.94, 1.0)
		s_root.add_child(s_lbl)

		_summon_bars_pool.append({
			"root": s_root,
			"hp": s_hp,
			"lbl": s_lbl,
		})


## Снять позиции врагов и стражей в конце тика физики (process_physics_priority = 1000).
func track_positions(enemies: Array[Node2D], summons: Array) -> void:
	var seen := {}
	for enemy: Node2D in enemies:
		if enemy != null and is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			_record_node_pos(enemy, seen)
	for s_v: Variant in summons:
		if s_v != null and is_instance_valid(s_v) and s_v is Node2D and not (s_v as Node).is_queued_for_deletion():
			_record_node_pos(s_v as Node2D, seen)
	if _pos_curr.size() > seen.size():
		for id: int in _pos_curr.keys():
			if not seen.has(id):
				_pos_curr.erase(id)
				_pos_prev.erase(id)


func _record_node_pos(node: Node2D, seen: Dictionary) -> void:
	var id := node.get_instance_id()
	seen[id] = true
	var cur := node.global_position
	var prev: Vector2 = _pos_curr.get(id, cur)
	# При телепорте (врата босса / респаун) сбрасываем, чтобы полоска не тянулась через карту.
	if prev.distance_squared_to(cur) > 64.0 * 64.0:
		prev = cur
	_pos_prev[id] = prev
	_pos_curr[id] = cur


func _interp_pos(node: Node2D, frac: float) -> Vector2:
	var id := node.get_instance_id()
	if _pos_curr.has(id) and _pos_prev.has(id):
		return (_pos_prev[id] as Vector2).lerp(_pos_curr[id] as Vector2, frac)
	return node.global_position


func update_enemies(
	delta: float,
	enemies: Array[Node2D],
	locked_target: Node2D,
	cam: Camera2D,
	viewport_size: Vector2i,
	screen_rect: Rect2
) -> void:
	for b in _bars_pool:
		(b["root"] as Control).visible = false
	for sb in _summon_bars_pool:
		(sb["root"] as Control).visible = false
	if _lock_reticle != null:
		_lock_reticle.visible = false

	if cam == null:
		return

	var interp_frac := Engine.get_physics_interpolation_fraction()
	var atk_hint := InputBindings2D.get_compact_hint("attack_primary")
	var bar_idx := 0
	for enemy: Node2D in enemies:
		if not is_instance_valid(enemy) or bool(enemy.call("is_dead")):
			continue
		var e_hp := float(enemy.get("hp"))
		var e_max_hp := float(enemy.get("max_hp"))
		var e_pos := float(enemy.get("posture"))
		var e_max_pos := float(enemy.get("max_posture"))
		var e_stun := float(enemy.get("stun_buildup"))
		var e_alerted := bool(enemy.get("is_alerted"))

		var enemy_pos := _interp_pos(enemy, interp_frac)
		var rig := enemy.get("rig") as SpriteRig2D
		var show_bar := e_alerted or e_hp < e_max_hp - 0.5 or e_pos > 1.0 or e_stun > 1.0
		if show_bar and bar_idx < _bars_pool.size():
			var slot := _bars_pool[bar_idx]
			bar_idx += 1
			var root: Control = slot["root"]
			var hp_fill: ColorRect = slot["hp"]
			var pos_fill: ColorRect = slot["pos"]
			var stun_fill: ColorRect = slot["stun"]
			var st_lbl: Label = slot["lbl"]

			var top_vp := cam.get_canvas_transform() * (enemy_pos + Vector2(0.0, -rig.bars_height))
			var sx := screen_rect.position.x + (top_vp.x / float(maxi(viewport_size.x, 1))) * screen_rect.size.x
			var sy := screen_rect.position.y + (top_vp.y / float(maxi(viewport_size.y, 1))) * screen_rect.size.y
			root.visible = true
			root.position = Vector2(sx - 60.0, sy - 20.0)
			hp_fill.size.x = 116.0 * clampf(e_hp / maxf(e_max_hp, 1.0), 0.0, 1.0)
			pos_fill.size.x = 116.0 * clampf(e_pos / maxf(e_max_pos, 1.0), 0.0, 1.0)
			pos_fill.color = Color(1.0, 0.52, 0.18, 1.0) if (e_hp / maxf(e_max_hp, 1.0)) <= 0.35 else Color(0.92, 0.74, 0.26, 1.0)
			stun_fill.size.x = 116.0 * clampf(e_stun / 100.0, 0.0, 1.0)
			stun_fill.visible = e_stun > 1.0

			if bool(enemy.call("is_posture_broken")):
				st_lbl.text = "КАЗНЬ [%s]" % atk_hint
				st_lbl.modulate = Color(0.98, 0.82, 0.32)
				st_lbl.visible = true
			elif not rig.names_actions and bool(enemy.call("is_stunned")):
				st_lbl.text = "ОГЛУШЁН"
				st_lbl.modulate = Color(1.0, 0.65, 0.25)
				st_lbl.visible = true
			elif enemy.has_method("is_wavering") and bool(enemy.call("is_wavering")):
				st_lbl.text = "КОЛЕБАНИЕ"
				st_lbl.modulate = Color(1.0, 0.84, 0.36)
				st_lbl.visible = true
			elif enemy.has_method("get_status_display") and not (enemy.call("get_status_display") as Dictionary).is_empty():
				var sd: Dictionary = enemy.call("get_status_display")
				st_lbl.text = str(sd.get("text", ""))
				st_lbl.modulate = sd.get("col", Color.WHITE)
				st_lbl.visible = true
			elif not rig.names_actions and enemy.has_method("is_guarding") and bool(enemy.call("is_guarding")):
				st_lbl.text = "БЛОК"
				st_lbl.modulate = Color(0.68, 0.84, 0.98)
				st_lbl.visible = true
			else:
				st_lbl.visible = false

		if locked_target == enemy and _lock_reticle != null:
			var chest_vp := cam.get_canvas_transform() * (enemy_pos + Vector2(0.0, -22.0))
			var cx := screen_rect.position.x + (chest_vp.x / float(maxi(viewport_size.x, 1))) * screen_rect.size.x
			var cy := screen_rect.position.y + (chest_vp.y / float(maxi(viewport_size.y, 1))) * screen_rect.size.y
			_lock_reticle.visible = true
			_lock_reticle.pulse_time += delta
			_lock_reticle.position = Vector2(cx - 13.0, cy - 13.0)
			_lock_reticle.queue_redraw()

	var s_idx := 0
	for s_node in get_tree().get_nodes_in_group("player_summon"):
		if s_idx >= _summon_bars_pool.size():
			break
		if s_node == null or not is_instance_valid(s_node) or not (s_node is Node2D):
			continue
		var summon := s_node as Node2D
		if not summon.is_inside_tree() or summon.is_queued_for_deletion() or bool(summon.call("is_dead")):
			continue
		var s_hp := float(summon.get("hp"))
		var s_max_hp := maxf(float(summon.get("max_hp")), 1.0)
		var s_rig_v: Variant = summon.get("rig")
		var bar_h := (s_rig_v as SpriteRig2D).bars_height if (s_rig_v != null and is_instance_valid(s_rig_v) and s_rig_v is SpriteRig2D) else 48.0
		var summon_pos := _interp_pos(summon, interp_frac)
		var s_top_vp := cam.get_canvas_transform() * (summon_pos + Vector2(0.0, -bar_h))
		var ssx := screen_rect.position.x + (s_top_vp.x / float(maxi(viewport_size.x, 1))) * screen_rect.size.x
		var ssy := screen_rect.position.y + (s_top_vp.y / float(maxi(viewport_size.y, 1))) * screen_rect.size.y
		var s_slot := _summon_bars_pool[s_idx]
		s_idx += 1
		var s_root: Control = s_slot["root"]
		var s_fill: ColorRect = s_slot["hp"]
		var s_lbl: Label = s_slot["lbl"]
		var ratio := clampf(s_hp / s_max_hp, 0.0, 1.0)
		s_root.visible = true
		s_root.position = Vector2(ssx - 42.0, ssy - 14.0)
		s_fill.size.x = 80.0 * ratio
		s_fill.color = Color(0.95, 0.44, 0.56, 1.0) if ratio <= 0.30 else Color(0.60, 0.88, 1.0, 1.0)
		s_lbl.text = "%d/%d" % [ceili(s_hp), roundi(s_max_hp)]
