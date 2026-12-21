@tool
class_name SpriteRig2D
extends Node2D

const SPRITE_DIR := "res://assets/sprites_2d/"
const FOOT_MARGIN := 6.0

var body_sprite: Sprite2D
var weapon_sprite: Sprite2D
var offhand_sprite: Sprite2D
var slash_sprite: Sprite2D

var _meta: Dictionary = {}
var _weapons_meta: Dictionary = {}
var _vfx_meta: Dictionary = {}
var _armor_layers: Dictionary = {}
var _last_full_tag: String = "idle_s"
var _last_local_idx: int = 0
var _last_flip_h: bool = false

var _anim_base: String = "idle"
var _facing: Vector2 = Vector2(0.0, 1.0)
var _anim_time: float = 0.0
var _frame_idx: int = 0

var _slash_active: bool = false
var _slash_tag: String = ""
var _slash_timer: float = 0.0
var _slash_dur: float = 0.22

var _flash_timer: float = 0.0
var _empowered: bool = false
var _counter_glow: bool = false
var _ult_ready_aura: bool = false
var _ult_ready_tint: Color = Color(1.0, 0.88, 0.46, 1.0)
# Плейсхолдер-цвет Стиля героя, пока у всех классов общий спрайт.
var class_tint: Color = Color.WHITE
var _weapon_tag: String = "north_sword"
var _offhand_tag: String = "north_shield"
var _show_offhand: bool = true

var _rng := RandomNumberGenerator.new()


class ShockwaveRing2D extends Node2D:
	var ring_color: Color = Color(0.75, 0.94, 1.0, 1.0)
	var max_radius: float = 52.0
	var duration: float = 0.30
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var u := clampf(_t / maxf(duration, 0.01), 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - u, 2.4)
		var r := lerpf(6.0, max_radius, eased)
		var alpha := (1.0 - u) * 0.92
		var col := Color(ring_color.r, ring_color.g, ring_color.b, alpha)
		# Isometric 2:1 flattened ellipse ring for authentic ground shockwave
		var pts := PackedVector2Array()
		var segs := 28
		for i in range(segs + 1):
			var ang := (float(i) / float(segs)) * TAU
			pts.append(Vector2(cos(ang) * r, sin(ang) * r * 0.5))
		draw_polyline(pts, col, 2.0, false)
		if r > 12.0:
			var inner_pts := PackedVector2Array()
			var r2 := r * 0.72
			var col2 := Color(1.0, 1.0, 1.0, alpha * 0.55)
			for i in range(segs + 1):
				var ang := (float(i) / float(segs)) * TAU
				inner_pts.append(Vector2(cos(ang) * r2, sin(ang) * r2 * 0.5))
			draw_polyline(inner_pts, col2, 1.0, false)


class PerilousRune2D extends Node2D:
	var duration: float = 0.48
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var u := clampf(_t / maxf(duration, 0.01), 0.0, 1.0)
		var alpha := 1.0 if u < 0.72 else clampf((1.0 - u) / 0.28, 0.0, 1.0)
		var pulse := 1.0 + 0.16 * sin(_t * 26.0)
		var r := 7.0 * pulse
		var diamond := PackedVector2Array([
			Vector2(0.0, -r),
			Vector2(r, 0.0),
			Vector2(0.0, r),
			Vector2(-r, 0.0),
			Vector2(0.0, -r),
		])
		draw_colored_polygon(diamond, Color(0.18, 0.03, 0.05, 0.78 * alpha))
		draw_polyline(diamond, Color(1.0, 0.24, 0.20, 0.96 * alpha), 1.6, false)
		var core_col := Color(1.0, 0.86, 0.38, alpha)
		draw_line(Vector2(0.0, -r * 0.52), Vector2(0.0, r * 0.16), core_col, 1.8)
		draw_rect(Rect2(-1.0, r * 0.30, 2.0, 2.0), core_col, true)


var body_asset: String = ""


func setup(asset_name: String, is_enemy: bool = false, default_weapon: String = "", default_offhand: String = "") -> void:
	body_asset = asset_name
	_rng.randomize()
	_meta = _load_meta(asset_name)
	_weapons_meta = _load_meta("weapons")
	_vfx_meta = _load_meta("vfx_slashes")

	for old_child in [body_sprite, weapon_sprite, offhand_sprite, slash_sprite]:
		if old_child != null and is_instance_valid(old_child):
			old_child.queue_free()

	body_sprite = Sprite2D.new()
	body_sprite.name = "Body"
	body_sprite.texture = AssetCache2D.get_canvas_texture(
		SPRITE_DIR + asset_name + ".png",
		SPRITE_DIR + asset_name + "_n.png"
	)
	body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body_sprite.region_enabled = true
	body_sprite.centered = true
	var fh := float(_meta.get("frame_h", 48))
	body_sprite.position = Vector2(0.0, -(fh * 0.5 - _foot_margin()))
	add_child(body_sprite)

	weapon_sprite = Sprite2D.new()
	weapon_sprite.name = "Weapon"
	weapon_sprite.texture = AssetCache2D.get_canvas_texture(
		SPRITE_DIR + "weapons.png",
		SPRITE_DIR + "weapons_n.png"
	)
	weapon_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	weapon_sprite.region_enabled = true
	weapon_sprite.centered = false
	add_child(weapon_sprite)

	offhand_sprite = Sprite2D.new()
	offhand_sprite.name = "Offhand"
	offhand_sprite.texture = weapon_sprite.texture
	offhand_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	offhand_sprite.region_enabled = true
	offhand_sprite.centered = false
	offhand_sprite.visible = not is_enemy
	add_child(offhand_sprite)

	slash_sprite = Sprite2D.new()
	slash_sprite.name = "SlashVfx"
	slash_sprite.texture = AssetCache2D.get_texture(SPRITE_DIR + "vfx_slashes.png")
	slash_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	slash_sprite.region_enabled = true
	slash_sprite.centered = true
	slash_sprite.visible = false
	slash_sprite.z_index = 4
	add_child(slash_sprite)

	if default_weapon != "":
		equip_weapon(default_weapon, default_offhand)
	elif is_enemy:
		equip_weapon("enemy_greataxe", "")
	else:
		equip_weapon("north_sword", "north_shield")


# Нижнее поле кадра под ногами: у больших листов (Рыцарь PixelLab) оно своё.
func _foot_margin() -> float:
	return float(_meta.get("foot_margin", FOOT_MARGIN))


# Меч нарисован прямо в кадрах: отдельный спрайт оружия и процедурный изгиб не нужны.
func has_baked_weapon() -> bool:
	return bool(_meta.get("baked_weapon", false))


# Есть ли в листе поза для текущего (или заданного) направления.
func has_pose(anim_base: String, facing: Vector2 = Vector2.ZERO) -> bool:
	if _meta.is_empty():
		return false
	var f := facing if facing.length_squared() > 0.0001 else _facing
	var dir_name: String = IsoMath.dir_to_8way(f)["name"]
	return (_meta.get("tags", {}) as Dictionary).has("%s_%s" % [anim_base, dir_name])


func _load_meta(asset_name: String) -> Dictionary:
	return AssetCache2D.get_sprite_meta(asset_name)


func set_paperdoll_layer(slot_name: String, asset_name: String, z_offset: int = 0) -> void:
	clear_paperdoll_layer(slot_name)
	var meta := _load_meta(asset_name)
	var tex_path := SPRITE_DIR + asset_name + ".png"
	if meta.is_empty() or not FileAccess.file_exists(tex_path):
		return
	var spr := Sprite2D.new()
	spr.name = "Armor_" + slot_name
	spr.texture = IsoMath.load_canvas_texture(
		tex_path,
		SPRITE_DIR + asset_name + "_n.png"
	)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.region_enabled = true
	spr.centered = true
	var fh := float(meta.get("frame_h", _meta.get("frame_h", 48)))
	spr.position = Vector2(0.0, -(fh * 0.5 - FOOT_MARGIN))
	spr.z_index = z_offset
	add_child(spr)
	if body_sprite != null and is_instance_valid(body_sprite):
		move_child(spr, mini(get_child_count() - 1, body_sprite.get_index() + 1))
	_armor_layers[slot_name] = {"sprite": spr, "meta": meta}
	_sync_paperdoll_layers(_last_full_tag, _last_local_idx, _last_flip_h, Vector2.ZERO, Vector2.ONE)


func clear_paperdoll_layer(slot_name: String) -> void:
	if not _armor_layers.has(slot_name):
		return
	var entry: Dictionary = _armor_layers[slot_name]
	var spr: Variant = entry.get("sprite", null)
	if spr is Node and is_instance_valid(spr):
		(spr as Node).queue_free()
	_armor_layers.erase(slot_name)


func _sync_paperdoll_layers(full_tag: String, local_offset: int, flip_h: bool, body_offset: Vector2, body_scale: Vector2) -> void:
	for slot_key in _armor_layers.keys():
		var entry: Dictionary = _armor_layers[slot_key]
		var spr: Sprite2D = entry.get("sprite", null) as Sprite2D
		var meta: Dictionary = entry.get("meta", {})
		if spr == null or not is_instance_valid(spr) or meta.is_empty():
			continue
		var l_tags: Dictionary = meta.get("tags", {})
		var use_tag := full_tag
		if not l_tags.has(use_tag):
			var parts := full_tag.split("_")
			var fallback_dir := parts[parts.size() - 1] if parts.size() > 0 else "s"
			use_tag = "idle_%s" % fallback_dir
		if not l_tags.has(use_tag):
			spr.visible = false
			continue
		var lt_info: Dictionary = l_tags[use_tag]
		var lf_from := int(lt_info["from"])
		var lf_to := int(lt_info["to"])
		var l_count := maxi(1, lf_to - lf_from + 1)
		var l_idx := lf_from + posmod(maxi(0, local_offset), l_count)
		var l_fw := int(meta.get("frame_w", 48))
		var l_fh := int(meta.get("frame_h", 48))
		var l_cols := maxi(1, int(meta.get("cols", 17)))
		var l_col := l_idx % l_cols
		var l_row := l_idx / l_cols
		spr.region_rect = Rect2(l_col * l_fw, l_row * l_fh, l_fw, l_fh)
		spr.flip_h = flip_h
		var base_l_pos := Vector2(0.0, -(float(l_fh) * 0.5 - FOOT_MARGIN))
		spr.position = (base_l_pos + body_offset).round()
		spr.scale = body_scale
		spr.visible = true


func equip_weapon(weapon_tag: String, offhand_tag: String = "") -> void:
	_weapon_tag = weapon_tag
	_offhand_tag = offhand_tag
	_show_offhand = offhand_tag != ""
	if offhand_sprite != null:
		offhand_sprite.visible = _show_offhand
	_apply_weapon_frame(weapon_sprite, _weapon_tag, true)
	if _show_offhand:
		_apply_weapon_frame(offhand_sprite, _offhand_tag, false)


func _apply_weapon_frame(spr: Sprite2D, tag_name: String, is_main_hand: bool) -> void:
	if spr == null or _weapons_meta.is_empty():
		return
	var tags: Dictionary = _weapons_meta.get("tags", {})
	if not tags.has(tag_name):
		# Плейсхолдер, пока у нового оружия нет своего спрайта (WeaponDb2D.SPRITE_PLACEHOLDERS).
		tag_name = str(WeaponDb2D.SPRITE_PLACEHOLDERS.get(tag_name, ""))
		if not tags.has(tag_name):
			return
	var f_idx := int(tags[tag_name]["from"])
	var fw := int(_weapons_meta.get("frame_w", 32))
	var fh := int(_weapons_meta.get("frame_h", 32))
	var cols := maxi(1, int(_weapons_meta.get("cols", 4)))
	var col := f_idx % cols
	var row := f_idx / cols
	spr.region_rect = Rect2(col * fw, row * fh, fw, fh)

	var sockets: Array = _weapons_meta.get("sockets", [])
	var pivot := Vector2(fw * 0.5, fh * 0.5)
	if f_idx < sockets.size():
		var s: Dictionary = sockets[f_idx]
		var key := "hand_r" if is_main_hand else "hand_l"
		var pt: Variant = s.get(key, null)
		if pt == null:
			pt = s.get("hand_r", null)
		if pt is Array and (pt as Array).size() >= 2:
			var arr := pt as Array
			pivot = Vector2(float(arr[0]) + 0.5, float(arr[1]) + 0.5)
	spr.offset = -pivot


func set_pose(
	anim_base: String,
	facing: Vector2,
	normalized_progress: float = -1.0,
	weapon_angle_deg: float = 0.0,
	delta: float = 0.0
) -> void:
	if _meta.is_empty():
		return
	_anim_base = anim_base
	if facing.length_squared() > 0.0001:
		_facing = facing

	var dir_info := IsoMath.dir_to_8way(_facing)
	var dir_name: String = dir_info["name"]
	var flip_h: bool = dir_info["flip_h"]

	var full_tag := "%s_%s" % [anim_base, dir_name]
	var tags: Dictionary = _meta.get("tags", {})
	var use_recovery_last_frame := false
	if not tags.has(full_tag):
		if anim_base == "recovery" and tags.has("attack_%s" % dir_name):
			full_tag = "attack_%s" % dir_name
			use_recovery_last_frame = true
		else:
			full_tag = "idle_%s" % dir_name
	if not tags.has(full_tag):
		return

	var t_info: Dictionary = tags[full_tag]
	var f_from := int(t_info["from"])
	var f_to := int(t_info["to"])
	var count := maxi(1, f_to - f_from + 1)

	if use_recovery_last_frame:
		_frame_idx = f_to
	elif normalized_progress >= 0.0 and bool(_meta.get("progress_by_duration", false)):
		# Прогресс фазы раскладывается по длительностям кадров: удержания замаха
		# занимают свою долю времени, быстрый удар — свою.
		var durs: Array = _meta.get("durations_ms", [])
		var total := 0.0
		for i in range(f_from, f_to + 1):
			total += float(durs[i]) if i < durs.size() else 100.0
		var target := clampf(normalized_progress, 0.0, 0.999) * total
		var acc := 0.0
		_frame_idx = f_to
		for i in range(f_from, f_to + 1):
			acc += float(durs[i]) if i < durs.size() else 100.0
			if target < acc:
				_frame_idx = i
				break
	elif normalized_progress >= 0.0:
		var local_i := clampi(int(floor(clampf(normalized_progress, 0.0, 0.999) * float(count))), 0, count - 1)
		_frame_idx = f_from + local_i
	else:
		var durations: Array = _meta.get("durations_ms", [])
		var dur_s := 0.14
		if _frame_idx >= 0 and _frame_idx < durations.size():
			dur_s = maxf(0.04, float(durations[_frame_idx]) / 1000.0)
		_anim_time += delta
		if _anim_time >= dur_s or _frame_idx < f_from or _frame_idx > f_to:
			if _frame_idx < f_from or _frame_idx > f_to:
				_frame_idx = f_from
				_anim_time = 0.0
			else:
				_anim_time = fmod(_anim_time, dur_s)
				_frame_idx = f_from + ((_frame_idx - f_from + 1) % count)

	var fw := int(_meta.get("frame_w", 48))
	var fh := int(_meta.get("frame_h", 48))
	var cols := maxi(1, int(_meta.get("cols", 17)))
	var col := _frame_idx % cols
	var row := _frame_idx / cols

	# Sakurai 3-phase combat kinematics (Fast Lead-In -> Apex Hold -> Pre-Strike Snap -> Follow-Through)
	var base_body_pos := Vector2(0.0, -(float(fh) * 0.5 - _foot_margin()))
	var body_offset := Vector2.ZERO
	var body_scale := Vector2.ONE
	var socket_reach_offset := Vector2.ZERO
	var dynamic_weapon_deg := weapon_angle_deg
	var use_dynamic_curve := false

	if normalized_progress >= 0.0 and not has_baked_weapon():
		var p := clampf(normalized_progress, 0.0, 1.0)
		var face_n := _facing.normalized() if _facing.length_squared() > 0.0001 else Vector2(0.0, 1.0)
		if anim_base == "windup" or anim_base == "windup_cleave" or anim_base == "windup_slam":
			use_dynamic_curve = true
			var max_pull_deg := -118.0 if anim_base == "windup_slam" else -102.0
			var lift_y := -5.5 if anim_base == "windup_slam" else -3.0
			if p < 0.26:
				var t1 := 1.0 - pow(1.0 - (p / 0.26), 2.2)
				dynamic_weapon_deg += lerpf(0.0, max_pull_deg * 0.88, t1)
				body_offset = -face_n * (3.5 * t1) + Vector2(0.0, 1.0 * t1)
				body_scale = Vector2(1.0 + 0.06 * t1, 1.0 - 0.06 * t1)
				socket_reach_offset = Vector2(-3.5 * t1, (lift_y + 0.5) * t1)
			elif p < 0.84:
				var t2 := (p - 0.26) / 0.58
				dynamic_weapon_deg += lerpf(max_pull_deg * 0.88, max_pull_deg, t2)
				body_offset = -face_n * (3.5 + 1.0 * t2) + Vector2(0.0, 1.0)
				body_scale = Vector2(1.07, 0.93)
				socket_reach_offset = Vector2(-4.0, lift_y)
			else:
				var t3 := pow((p - 0.84) / 0.16, 1.8)
				dynamic_weapon_deg += lerpf(max_pull_deg, -32.0, t3)
				body_offset = (-face_n * 4.5).lerp(face_n * 1.5, t3)
				body_scale = Vector2(lerpf(1.07, 0.96, t3), lerpf(0.93, 1.04, t3))
				socket_reach_offset = Vector2(lerpf(-4.0, 1.5, t3), lerpf(lift_y, 0.0, t3))
		elif anim_base == "attack":
			use_dynamic_curve = true
			var t_swing := 1.0 - pow(1.0 - p, 2.0)
			dynamic_weapon_deg += lerpf(-28.0, 74.0, t_swing)
			body_offset = face_n * (4.0 * sin(p * PI))
			body_scale = Vector2(lerpf(1.07, 1.0, p), lerpf(0.94, 1.0, p))
			socket_reach_offset = Vector2(4.5 * (1.0 - p * 0.4), 1.0)
		elif anim_base == "recovery":
			use_dynamic_curve = true
			var t_rec := 1.0 - pow(1.0 - p, 2.0)
			dynamic_weapon_deg += lerpf(74.0, 0.0, t_rec)
			body_offset = (face_n * 2.0).lerp(Vector2.ZERO, t_rec)
			body_scale = Vector2.ONE

	body_sprite.region_rect = Rect2(col * fw, row * fh, fw, fh)
	body_sprite.flip_h = flip_h
	body_sprite.position = (base_body_pos + body_offset).round()
	body_sprite.scale = body_scale
	_last_full_tag = full_tag
	_last_local_idx = _frame_idx - f_from
	_last_flip_h = flip_h
	_sync_paperdoll_layers(full_tag, _last_local_idx, flip_h, body_offset, body_scale)

	# Position weapons on parsed hand sockets
	var sockets: Array = _meta.get("sockets", [])
	var hide_weapons := has_baked_weapon() or anim_base == "death" or anim_base == "dodge" or anim_base == "meditate" or anim_base == "use_item"
	weapon_sprite.visible = not hide_weapons
	offhand_sprite.visible = _show_offhand and not hide_weapons

	if not hide_weapons and _frame_idx < sockets.size():
		var s: Dictionary = sockets[_frame_idx]
		var behind := bool(s.get("behind", false))
		var hr: Variant = s.get("hand_r", null)
		if hr is Array and (hr as Array).size() >= 2:
			var arr := hr as Array
			var sx := (float(arr[0]) + 0.5) - float(fw) * 0.5
			if flip_h:
				sx = -sx
			var sy := (float(arr[1]) + 0.5) - (float(fh) - _foot_margin())
			var reach_x := -socket_reach_offset.x if flip_h else socket_reach_offset.x
			weapon_sprite.position = Vector2(roundf(sx + reach_x), roundf(sy + socket_reach_offset.y))
			weapon_sprite.z_index = -1 if behind else 1
			weapon_sprite.scale.x = -1.0 if flip_h else 1.0
			var base_ang := _base_weapon_angle(dir_name, flip_h, anim_base, use_dynamic_curve)
			weapon_sprite.rotation = deg_to_rad(base_ang + (-dynamic_weapon_deg if flip_h else dynamic_weapon_deg))
		else:
			weapon_sprite.visible = false

		if _show_offhand:
			var hl: Variant = s.get("hand_l", null)
			if hl is Array and (hl as Array).size() >= 2:
				var larr := hl as Array
				var lx := (float(larr[0]) + 0.5) - float(fw) * 0.5
				if flip_h:
					lx = -lx
				var ly := (float(larr[1]) + 0.5) - (float(fh) - _foot_margin())
				offhand_sprite.position = Vector2(roundf(lx), roundf(ly))
				offhand_sprite.z_index = -1 if (dir_name == "n" or dir_name == "ne") else 1
				offhand_sprite.scale.x = -1.0 if flip_h else 1.0
			else:
				offhand_sprite.visible = false

	_update_effects(delta)


func _base_weapon_angle(dir_name: String, flip_h: bool, anim_base: String, use_dynamic_curve: bool = false) -> float:
	var ang := 0.0
	match dir_name:
		"s":
			ang = 155.0
		"se":
			ang = 75.0
		"e":
			ang = 52.0
		"ne":
			ang = 25.0
		"n":
			ang = -15.0
	if not use_dynamic_curve:
		if anim_base == "windup" or anim_base == "windup_cleave" or anim_base == "windup_slam":
			ang -= 65.0
		elif anim_base == "attack":
			ang += 58.0
		elif anim_base == "block":
			ang = 10.0
	return -ang if flip_h else ang


func _update_effects(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0:
			_restore_tint()

	if _slash_active:
		_slash_timer += delta
		if _slash_timer >= _slash_dur:
			_slash_active = false
			slash_sprite.visible = false
		else:
			var tags: Dictionary = _vfx_meta.get("tags", {})
			if tags.has(_slash_tag):
				var t: Dictionary = tags[_slash_tag]
				var f_from := int(t["from"])
				var f_to := int(t["to"])
				var count := maxi(1, f_to - f_from + 1)
				var prog := clampf(_slash_timer / _slash_dur, 0.0, 0.999)
				var f_idx := f_from + int(floor(prog * float(count)))
				var fw := int(_vfx_meta.get("frame_w", 48))
				var fh := int(_vfx_meta.get("frame_h", 48))
				var cols := maxi(1, int(_vfx_meta.get("cols", 12)))
				slash_sprite.region_rect = Rect2((f_idx % cols) * fw, (f_idx / cols) * fh, fw, fh)


func play_slash(slash_tag: String, aim_dir: Vector2, tint: Color = Color.WHITE) -> void:
	if _vfx_meta.is_empty():
		return
	_slash_tag = slash_tag
	_slash_timer = 0.0
	_slash_dur = 0.24 if slash_tag == "slash_axe" else 0.20
	_slash_active = true
	var dir_n := IsoMath.iso_dir_normalized(aim_dir)
	slash_sprite.position = Vector2(0.0, -14.0) + dir_n * 14.0
	slash_sprite.rotation = atan2(aim_dir.y, aim_dir.x)
	slash_sprite.modulate = tint
	slash_sprite.visible = true
	_update_effects(0.0)


func trigger_hit_flash(duration: float = 0.11) -> void:
	_flash_timer = maxf(_flash_timer, duration)
	if body_sprite != null:
		body_sprite.modulate = Color(2.2, 1.4, 1.4, 1.0)
	for slot_key in _armor_layers.keys():
		var entry: Dictionary = _armor_layers[slot_key]
		var spr: Sprite2D = entry.get("sprite", null) as Sprite2D
		if spr != null and is_instance_valid(spr):
			spr.modulate = Color(2.2, 1.4, 1.4, 1.0)


func set_empowered_glow(active: bool) -> void:
	_empowered = active
	if _flash_timer <= 0.0:
		_restore_tint()


func set_counter_window_glow(active: bool) -> void:
	_counter_glow = active
	if _flash_timer <= 0.0:
		_restore_tint()


func set_ultimate_ready_aura(active: bool, tint: Color = Color(1.0, 0.88, 0.46, 1.0)) -> void:
	_ult_ready_aura = active
	_ult_ready_tint = tint
	if _flash_timer <= 0.0:
		_restore_tint()


func set_class_tint(col: Color) -> void:
	class_tint = col
	_restore_tint()


func _restore_tint() -> void:
	var body_col := class_tint
	if _counter_glow:
		body_col = Color(1.12, 1.24, 1.32, 1.0)
	elif _ult_ready_aura:
		body_col = Color(
			lerpf(1.0, _ult_ready_tint.r * 1.15, 0.22),
			lerpf(1.0, _ult_ready_tint.g * 1.15, 0.22),
			lerpf(1.0, _ult_ready_tint.b * 1.15, 0.22),
			1.0
		)
	if body_sprite != null:
		body_sprite.modulate = body_col
	for slot_key in _armor_layers.keys():
		var entry: Dictionary = _armor_layers[slot_key]
		var spr: Sprite2D = entry.get("sprite", null) as Sprite2D
		if spr != null and is_instance_valid(spr):
			spr.modulate = body_col
	if weapon_sprite != null:
		if _counter_glow:
			weapon_sprite.modulate = Color(0.85, 1.55, 1.65, 1.0)
		elif _ult_ready_aura:
			weapon_sprite.modulate = Color(_ult_ready_tint.r * 1.35, _ult_ready_tint.g * 1.35, _ult_ready_tint.b * 1.35, 1.0)
		elif _empowered:
			weapon_sprite.modulate = Color(1.35, 1.25, 0.85, 1.0)
		else:
			weapon_sprite.modulate = Color.WHITE


func spawn_shockwave_ring(col: Color, max_radius: float = 52.0, duration: float = 0.30) -> void:
	var ring := ShockwaveRing2D.new()
	ring.ring_color = col
	ring.max_radius = max_radius
	ring.duration = duration
	ring.position = Vector2(0.0, -4.0)
	ring.z_index = 5
	add_child(ring)


func spawn_perfect_dodge_vfx() -> void:
	_spawn_pixel_burst(Color(0.58, 0.94, 1.0), 14, 72.0, Vector2(0.0, -14.0))
	spawn_shockwave_ring(Color(0.62, 0.95, 1.0), 34.0, 0.22)
	_flash_timer = maxf(_flash_timer, 0.10)
	if body_sprite != null:
		body_sprite.modulate = Color(1.4, 2.0, 2.3, 0.92)


func spawn_parry_sparks() -> void:
	_spawn_pixel_burst(Color(1.0, 0.88, 0.42), 14, 75.0, Vector2(0.0, -16.0))
	play_slash("parry_sparks", Vector2.RIGHT, Color(1.0, 0.92, 0.55))


# Искры дефлекта: точка контакта сдвинута к атакующему, два слоя частиц —
# белые «раскалённые» быстрые искры конусом от врага и золотые медленные с гравитацией.
func spawn_deflect_clash(toward: Vector2 = Vector2.ZERO) -> void:
	var dir := toward.normalized() if toward.length_squared() > 0.0001 else Vector2.RIGHT
	var contact := Vector2(0.0, -16.0) + Vector2(dir.x, dir.y * 0.5) * 9.0
	# Белые: быстрые, узкий конус «отлёта» вбок от линии удара.
	_spawn_pixel_burst(Color(1.0, 1.0, 0.92), 12, 150.0, contact, -dir, 75.0, 0.16, Vector2(0.0, 60.0), 1.0, 1.6)
	# Золотые: шире, медленнее, падают.
	_spawn_pixel_burst(Color(1.0, 0.80, 0.30), 18, 95.0, contact, -dir, 140.0, 0.34, Vector2(0.0, 220.0), 1.2, 2.2)
	spawn_shockwave_ring(Color(1.0, 0.90, 0.50), 30.0, 0.16)
	play_slash("parry_sparks", dir, Color(1.0, 0.96, 0.70))
	_flash_timer = maxf(_flash_timer, 0.07)
	if body_sprite != null:
		body_sprite.modulate = Color(1.7, 1.55, 1.2, 1.0)


func spawn_guard_sparks() -> void:
	_spawn_pixel_burst(Color(0.76, 0.84, 0.94), 7, 52.0, Vector2(0.0, -14.0))


func spawn_perilous_warning(duration: float = 0.48) -> void:
	var fh := float(_meta.get("frame_h", 48))
	var rune := PerilousRune2D.new()
	rune.duration = duration
	rune.position = Vector2(0.0, -(fh + 4.0))
	rune.z_index = 8
	add_child(rune)


func spawn_hit_burst(color: Color = Color(0.75, 0.14, 0.16), count: int = 10) -> void:
	_spawn_pixel_burst(color, count, 55.0, Vector2(0.0, -14.0))


func _spawn_pixel_burst(
	col: Color,
	count: int,
	speed: float,
	origin: Vector2,
	direction: Vector2 = Vector2(0.0, -1.0),
	spread_deg: float = 180.0,
	lifetime: float = 0.28,
	gravity: Vector2 = Vector2(0.0, 120.0),
	scale_min: float = 1.5,
	scale_max: float = 2.5
) -> void:
	var p := CPUParticles2D.new()
	p.position = origin
	p.emitting = true
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = lifetime
	p.direction = direction
	p.spread = spread_deg
	p.initial_velocity_min = speed * 0.55
	p.initial_velocity_max = speed
	p.gravity = gravity
	p.damping_min = speed * 0.8
	p.damping_max = speed * 1.6
	p.scale_amount_min = scale_min
	p.scale_amount_max = scale_max
	p.color = col
	p.z_index = 6
	add_child(p)
	get_tree().create_timer(0.45, false).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)
