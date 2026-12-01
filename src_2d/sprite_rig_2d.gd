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
var _weapon_tag: String = "north_sword"
var _offhand_tag: String = "north_shield"
var _show_offhand: bool = true

var _rng := RandomNumberGenerator.new()


func setup(asset_name: String, is_enemy: bool = false) -> void:
	_rng.randomize()
	_meta = _load_meta(asset_name)
	_weapons_meta = _load_meta("weapons")
	_vfx_meta = _load_meta("vfx_slashes")

	body_sprite = Sprite2D.new()
	body_sprite.name = "Body"
	body_sprite.texture = IsoMath.load_canvas_texture(
		SPRITE_DIR + asset_name + ".png",
		SPRITE_DIR + asset_name + "_n.png"
	)
	body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body_sprite.region_enabled = true
	body_sprite.centered = true
	var fh := float(_meta.get("frame_h", 48))
	body_sprite.position = Vector2(0.0, -(fh * 0.5 - FOOT_MARGIN))
	add_child(body_sprite)

	weapon_sprite = Sprite2D.new()
	weapon_sprite.name = "Weapon"
	weapon_sprite.texture = IsoMath.load_canvas_texture(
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
	slash_sprite.texture = load(SPRITE_DIR + "vfx_slashes.png") as Texture2D
	slash_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	slash_sprite.region_enabled = true
	slash_sprite.centered = true
	slash_sprite.visible = false
	slash_sprite.z_index = 4
	add_child(slash_sprite)

	if is_enemy:
		equip_weapon("enemy_greataxe", "")
	else:
		equip_weapon("north_sword", "north_shield")


func _load_meta(asset_name: String) -> Dictionary:
	var path := SPRITE_DIR + asset_name + ".json"
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		return parsed as Dictionary
	return {}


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
	if not tags.has(full_tag):
		full_tag = "idle_%s" % dir_name
	if not tags.has(full_tag):
		return

	var t_info: Dictionary = tags[full_tag]
	var f_from := int(t_info["from"])
	var f_to := int(t_info["to"])
	var count := maxi(1, f_to - f_from + 1)

	if normalized_progress >= 0.0:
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
	body_sprite.region_rect = Rect2(col * fw, row * fh, fw, fh)
	body_sprite.flip_h = flip_h

	# Position weapons on parsed hand sockets
	var sockets: Array = _meta.get("sockets", [])
	var hide_weapons := anim_base == "death" or anim_base == "dodge"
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
			var sy := (float(arr[1]) + 0.5) - (float(fh) - FOOT_MARGIN)
			weapon_sprite.position = Vector2(roundf(sx), roundf(sy))
			weapon_sprite.z_index = -1 if behind else 1
			weapon_sprite.scale.x = -1.0 if flip_h else 1.0
			var base_ang := _base_weapon_angle(dir_name, flip_h, anim_base)
			weapon_sprite.rotation = deg_to_rad(base_ang + (-weapon_angle_deg if flip_h else weapon_angle_deg))
		else:
			weapon_sprite.visible = false

		if _show_offhand:
			var hl: Variant = s.get("hand_l", null)
			if hl is Array and (hl as Array).size() >= 2:
				var larr := hl as Array
				var lx := (float(larr[0]) + 0.5) - float(fw) * 0.5
				if flip_h:
					lx = -lx
				var ly := (float(larr[1]) + 0.5) - (float(fh) - FOOT_MARGIN)
				offhand_sprite.position = Vector2(roundf(lx), roundf(ly))
				offhand_sprite.z_index = -1 if (dir_name == "n" or dir_name == "ne") else 1
				offhand_sprite.scale.x = -1.0 if flip_h else 1.0
			else:
				offhand_sprite.visible = false

	_update_effects(delta)


func _base_weapon_angle(dir_name: String, flip_h: bool, anim_base: String) -> float:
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


func set_empowered_glow(active: bool) -> void:
	_empowered = active
	if _flash_timer <= 0.0:
		_restore_tint()


func _restore_tint() -> void:
	if body_sprite != null:
		body_sprite.modulate = Color.WHITE
	if weapon_sprite != null:
		weapon_sprite.modulate = Color(1.35, 1.25, 0.85, 1.0) if _empowered else Color.WHITE


func spawn_parry_sparks() -> void:
	_spawn_pixel_burst(Color(1.0, 0.88, 0.42), 14, 75.0, Vector2(0.0, -16.0))
	play_slash("parry_sparks", Vector2.RIGHT, Color(1.0, 0.92, 0.55))


func spawn_hit_burst(color: Color = Color(0.75, 0.14, 0.16), count: int = 10) -> void:
	_spawn_pixel_burst(color, count, 55.0, Vector2(0.0, -14.0))


func _spawn_pixel_burst(col: Color, count: int, speed: float, origin: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.position = origin
	p.emitting = true
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = 0.28
	p.direction = Vector2(0.0, -1.0)
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.55
	p.initial_velocity_max = speed
	p.gravity = Vector2(0.0, 120.0)
	p.scale_amount_min = 1.5
	p.scale_amount_max = 2.5
	p.color = col
	p.z_index = 6
	add_child(p)
	get_tree().create_timer(0.45).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)
