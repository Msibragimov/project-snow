class_name Projectile2D
extends Node2D
## Снаряд: болт, нож, огненный шар. Летит, бьёт, отражается парированием, гаснет о стены.

## Чем кончился выстрел по герою: попал или нет (Тень учится на этом).
signal resolved(hit: bool)

var _tag: String = "crossbow_bolt"
var _dir: Vector2 = Vector2.RIGHT
var _speed: float = 210.0
var _damage: float = 20.0
var _posture: float = 18.0
var _from_player: bool = false
var _life: float = 1.6
var _anim_t: float = 0.0
var _passed_player: bool = false
var _is_resolved: bool = false
# Статусы снаряда игрока: [[id, amount], ...] (оружие, навык, броски).
var statuses: Array = []

var _arena: Arena2D
var _player: Node2D
var _shooter: Node2D
@onready var _sprite: Sprite2D = $Sprite
var _meta: Dictionary = {}


func setup(
	p_tag: String,
	p_origin: Vector2,
	p_dir: Vector2,
	p_speed: float,
	p_damage: float,
	p_posture: float,
	p_from_player: bool,
	p_arena: Arena2D,
	p_player: Node2D,
	p_tint: Color = Color.WHITE,
	p_shooter: Node2D = null
) -> void:
	_tag = p_tag
	global_position = p_origin
	_dir = p_dir.normalized() if p_dir.length_squared() > 0.0001 else Vector2.RIGHT
	_speed = p_speed
	_damage = p_damage
	_posture = p_posture
	_from_player = p_from_player
	_arena = p_arena
	_player = p_player
	_shooter = p_shooter

	# Zero disk I/O per shot: cached in AssetCache2D
	_meta = AssetCache2D.get_sprite_meta("vfx_slashes")

	_sprite.rotation = atan2(_dir.y, _dir.x)
	_sprite.modulate = p_tint
	_update_frame()
	# Снаряд создаётся в (0,0) и сразу переносится: без сброса интерполяция физики
	# нарисовала бы один кадр «прилёта» из угла карты.
	reset_physics_interpolation()


func _resolve(hit: bool) -> void:
	if not _is_resolved:
		_is_resolved = true
		resolved.emit(hit)


func _hits_world_wall(prev_pos: Vector2, next_pos: Vector2) -> bool:
	var space := get_world_2d().direct_space_state
	if space != null:
		var ray := PhysicsRayQueryParameters2D.create(prev_pos, next_pos, 1)
		ray.collide_with_bodies = true
		ray.collide_with_areas = false
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			return true
	if _arena != null and _arena.has_method("is_walkable_world"):
		return not _arena.is_walkable_world(next_pos)
	return false


func shooter() -> Node2D:
	return _shooter if _shooter != null and is_instance_valid(_shooter) else null


## Через сколько секунд снаряд врага долетит до точки. INF — мимо или уже пролетел.
func time_to_hit(point: Vector2) -> float:
	if _from_player or _passed_player:
		return INF
	var fly := IsoMath.screen_dir_to_iso_velocity(_dir, _speed)
	fly.y *= 2.0
	var offset := point - global_position
	offset.y *= 2.0
	var along := offset.dot(fly.normalized())
	if along <= 0.0 or absf(offset.cross(fly.normalized())) > 18.0:
		return INF
	return maxf(0.0, along - 18.0) / fly.length()


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		_resolve(false)
		queue_free()
		return

	_anim_t += delta
	_update_frame()

	var prev_pos := global_position
	var next_pos := global_position + IsoMath.screen_dir_to_iso_velocity(_dir, _speed) * delta
	if _hits_world_wall(prev_pos, next_pos):
		_resolve(false)
		global_position = next_pos
		_spawn_burst(Color(0.85, 0.85, 0.90))
		queue_free()
		return
	global_position = next_pos

	if _from_player:
		for e in get_tree().get_nodes_in_group("enemy"):
			if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
				var enemy := e as Node2D
				var closest := Geometry2D.get_closest_point_to_segment(enemy.global_position, prev_pos, next_pos)
				if IsoMath.iso_distance(closest, enemy.global_position) <= 24.0:
					var atk := CombatTypes.AttackData.new(_tag, _damage, _posture, 0.055, 36.0, false, false, false, false, 0.0, 0.0, 0.0, 0.0)
					var res: Variant = enemy.call("receive_attack", _damage, _posture, 8.0, _dir, atk)
					var r: Dictionary = res if res is Dictionary else {}
					if not statuses.is_empty() and enemy.has_method("add_status_buildup") and not bool(r.get("evaded", false)) and not bool(r.get("deflected", false)) and not bool(r.get("parried_player", false)):
						var st_mult := 0.35 if bool(r.get("blocked", false)) else 1.0
						for st in statuses:
							enemy.call("add_status_buildup", str(st[0]), float(st[1]) * st_mult)
					SfxSynth.play_sound("hit_impact", 0.08, -3.0)
					_spawn_burst(_sprite.modulate)
					queue_free()
					return
	else:
		# Вражеский снаряд попадает и по призванным стражам.
		var src_node: Node2D = _shooter if (_shooter != null and is_instance_valid(_shooter)) else null
		for s in get_tree().get_nodes_in_group("player_summon"):
			if s == null or not is_instance_valid(s) or not (s is Node2D):
				continue
			var summon := s as Node2D
			if not summon.is_inside_tree() or summon.is_queued_for_deletion() or bool(summon.call("is_dead")):
				continue
			if summon.has_method("is_emerging") and bool(summon.call("is_emerging")):
				continue
			var closest_s := Geometry2D.get_closest_point_to_segment(summon.global_position, prev_pos, next_pos)
			if IsoMath.iso_distance(closest_s, summon.global_position) <= 18.0:
				var s_res: String = str(summon.call("receive_enemy_attack", _damage, _posture, _dir, "", 0.0, src_node))
				if s_res != "dodged" and s_res != "dead":
					_resolve(false)
					_spawn_burst(Color(0.74, 0.92, 1.0))
					queue_free()
					return
		if not _passed_player and _player != null and is_instance_valid(_player):
			var closest_p := Geometry2D.get_closest_point_to_segment(_player.global_position, prev_pos, next_pos)
			if IsoMath.iso_distance(closest_p, _player.global_position) <= 18.0:
				var res: String = str(_player.call("receive_enemy_attack", _damage, _posture, _dir, "", 0.0, src_node))
				_resolve(res == "hit" or res == "killed")
				if res == "dodged":
					_passed_player = true
				elif (res == "parried" or res == "blocked") and _player.just_perfect_parried() and _player.loadout.has_passive("reflect"):
					# Отражение (Маг): парированный снаряд летит обратно в стрелка.
					_from_player = true
					_damage *= 1.5
					_posture *= 1.5
					_life = 1.6
					if src_node != null:
						_dir = IsoMath.iso_dir_normalized(src_node.global_position - global_position)
					else:
						_dir = -_dir
					_sprite.rotation = atan2(_dir.y, _dir.x)
					_sprite.modulate = Color(0.70, 0.90, 1.0)
					return
				else:
					_spawn_burst(Color(0.92, 0.78, 0.44))
					queue_free()
					return


func _update_frame() -> void:
	if _sprite == null or _meta.is_empty():
		return
	var tags: Dictionary = _meta.get("tags", {})
	if not tags.has(_tag):
		return
	var t: Dictionary = tags[_tag]
	var f_from := int(t["from"])
	var f_to := int(t["to"])
	var count := maxi(1, f_to - f_from + 1)
	var f_idx := f_from + (int(floor(_anim_t * 14.0)) % count)
	var fw := int(_meta.get("frame_w", 48))
	var fh := int(_meta.get("frame_h", 48))
	var cols := maxi(1, int(_meta.get("cols", 17)))
	_sprite.region_rect = Rect2((f_idx % cols) * fw, (f_idx / cols) * fh, fw, fh)


func _spawn_burst(col: Color) -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var p := PixelBurst2D.new()
	p.position = global_position + Vector2(0.0, -14.0)
	p.amount = 8
	p.lifetime = 0.25
	p.spread = 180.0
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 55.0
	p.color = col
	parent_node.add_child(p)
