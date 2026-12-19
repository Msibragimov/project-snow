@tool
extends SceneTree

const SPRITE_DIR := "res://assets/sprites_2d/"
const TILESET_PATH := "res://assets/tilesets/iso_ground_tileset.tres"


func _initialize() -> void:
	print("[BuildScenes] Starting native Godot 4.7 scene & tileset generation...")
	var tileset := _build_iso_tileset()
	_build_entity_prefabs()
	_build_prop_prefabs()
	_build_mvp_level(tileset)
	_build_ui_and_main_scenes()
	print("[BuildScenes] ALL DONE!")
	quit(0)


func _make_canvas_tex(diff_name: String, norm_name: String = "") -> CanvasTexture:
	var ctex := CanvasTexture.new()
	ctex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ctex.diffuse_texture = load(SPRITE_DIR + diff_name) as Texture2D
	if norm_name != "" and ResourceLoader.exists(SPRITE_DIR + norm_name):
		ctex.normal_texture = load(SPRITE_DIR + norm_name) as Texture2D
	return ctex


func _set_owner_recursive(node: Node, root: Node) -> void:
	for ch in node.get_children():
		ch.owner = root
		_set_owner_recursive(ch, root)


func _save_scene(root: Node, path: String, recurse_owners: bool = true) -> void:
	if recurse_owners:
		_set_owner_recursive(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		push_error("Failed to pack scene %s: %d" % [path, err])
		return
	err = ResourceSaver.save(packed, path)
	if err != OK:
		push_error("Failed to save scene %s: %d" % [path, err])
	else:
		print("  Saved: %s" % path)
	root.free()


func _build_iso_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(32, 16)

	ts.add_physics_layer(0)
	ts.set_physics_layer_collision_layer(0, 1)
	ts.set_physics_layer_collision_mask(0, 0)

	ts.add_custom_data_layer(0)
	ts.set_custom_data_layer_name(0, "ice_water")
	ts.set_custom_data_layer_type(0, TYPE_BOOL)

	var atlas := TileSetAtlasSource.new()
	atlas.texture = _make_canvas_tex("iso_tiles.png", "iso_tiles_n.png")
	atlas.texture_region_size = Vector2i(32, 16)
	ts.add_source(atlas, 0)

	var diamond := PackedVector2Array([
		Vector2(0.0, -8.0),
		Vector2(16.0, 0.0),
		Vector2(0.0, 8.0),
		Vector2(-16.0, 0.0),
	])

	for i in range(10):
		var coords := Vector2i(i, 0)
		atlas.create_tile(coords)
		var td := atlas.get_tile_data(coords, 0)
		# Tile 5 = ruin_border (solid wall collision)
		if i == 5:
			td.add_collision_polygon(0)
			td.set_collision_polygon_points(0, 0, diamond)
		# Tiles 6, 7 = ice_water, frozen_ice
		if i == 6 or i == 7:
			td.set_custom_data("ice_water", true)
		else:
			td.set_custom_data("ice_water", false)

	var err := ResourceSaver.save(ts, TILESET_PATH)
	if err != OK:
		push_error("Failed to save tileset: %d" % err)
	else:
		print("  Saved: %s" % TILESET_PATH)
	return load(TILESET_PATH) as TileSet


func _build_entity_prefabs() -> void:
	# 1. Player prefab
	var pl := CharacterBody2D.new()
	pl.name = "Player"
	pl.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	pl.collision_layer = 2
	pl.collision_mask = 1 | 4
	pl.set_script(load("res://src_2d/player_2d.gd"))

	var p_col := CollisionShape2D.new()
	p_col.name = "CollisionShape2D"
	var p_shape := CircleShape2D.new()
	p_shape.radius = 7.0
	p_col.shape = p_shape
	p_col.position = Vector2(0.0, -2.0)
	pl.add_child(p_col)

	var p_light := PointLight2D.new()
	p_light.name = "TorchLight"
	p_light.texture = load(SPRITE_DIR + "light_radial_dither.png") as Texture2D
	p_light.texture_scale = 2.15
	p_light.color = Color(1.0, 0.70, 0.36, 1.0)
	p_light.energy = 1.25
	p_light.position = Vector2(0.0, -16.0)
	p_light.shadow_enabled = true
	p_light.shadow_filter = PointLight2D.SHADOW_FILTER_NONE
	pl.add_child(p_light)

	_save_scene(pl, "res://scenes/entities/player.tscn")

	# 2. EnemyMob prefab
	var mob := CharacterBody2D.new()
	mob.name = "EnemyMob"
	mob.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	mob.collision_layer = 4
	mob.collision_mask = 1 | 2
	mob.set_script(load("res://src_2d/enemy_mob_2d.gd"))

	var m_col := CollisionShape2D.new()
	m_col.name = "CollisionShape2D"
	var m_shape := CircleShape2D.new()
	m_shape.radius = 7.0
	m_col.shape = m_shape
	m_col.position = Vector2(0.0, -2.0)
	mob.add_child(m_col)

	_save_scene(mob, "res://scenes/entities/enemy_mob.tscn")

	# 3. Ash Knight Boss prefab
	var boss := CharacterBody2D.new()
	boss.name = "EnemyAshKnight"
	boss.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	boss.collision_layer = 4
	boss.collision_mask = 1 | 2
	boss.set_script(load("res://src_2d/enemy_knight_2d.gd"))

	var b_col := CollisionShape2D.new()
	b_col.name = "CollisionShape2D"
	var b_shape := CircleShape2D.new()
	b_shape.radius = 9.0
	b_col.shape = b_shape
	b_col.position = Vector2(0.0, -2.0)
	boss.add_child(b_col)

	_save_scene(boss, "res://scenes/entities/enemy_ash_knight.tscn")


func _make_diamond(hw: float, hh: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, -hh), Vector2(hw, 0), Vector2(0, hh), Vector2(-hw, 0)])


func _build_static_prop_prefab(
	node_name: String,
	save_path: String,
	diff_name: String,
	norm_name: String,
	spr_offset: Vector2,
	hw: float,
	hh: float,
	cast_shadow: bool,
	region: Rect2 = Rect2()
) -> void:
	var body := StaticBody2D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0

	var poly := _make_diamond(hw, hh)
	var col := CollisionPolygon2D.new()
	col.name = "CollisionPolygon2D"
	col.polygon = poly
	body.add_child(col)

	if cast_shadow:
		var occ := LightOccluder2D.new()
		occ.name = "LightOccluder2D"
		var oc_poly := OccluderPolygon2D.new()
		oc_poly.polygon = poly
		occ.occluder = oc_poly
		body.add_child(occ)

	var spr := Sprite2D.new()
	spr.name = "Sprite2D"
	spr.texture = _make_canvas_tex(diff_name, norm_name)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.position = spr_offset
	if region.size != Vector2.ZERO:
		spr.region_enabled = true
		spr.region_rect = region
	body.add_child(spr)

	_save_scene(body, save_path)


func _build_prop_prefabs() -> void:
	var light_tex := load(SPRITE_DIR + "light_radial_dither.png") as Texture2D
	var wi_script := load("res://src_2d/world/world_interactable_2d.gd")

	# 1. Ash Altar (Bonfire)
	var altar := Node2D.new()
	altar.name = "AshAltar"
	altar.set_script(wi_script)
	altar.set("kind", "bonfire")
	altar.set("interact_id", "bonfire")
	altar.set("prompt_text", "[F] Костёр Пепла")
	altar.set("anim_frames", 4)
	altar.set("anim_fps", 7.5)
	altar.set("frame_size", Vector2i(48, 56))
	altar.set("flicker_light_base", 2.05)
	altar.set("flicker_light_amp", 0.14)

	var a_body := StaticBody2D.new()
	a_body.name = "StaticBody2D"
	a_body.collision_layer = 1
	a_body.collision_mask = 0
	var a_col := CollisionPolygon2D.new()
	a_col.name = "CollisionPolygon2D"
	a_col.polygon = _make_diamond(14.0, 8.0)
	a_body.add_child(a_col)
	altar.add_child(a_body)

	var a_spr := Sprite2D.new()
	a_spr.name = "Sprite2D"
	a_spr.texture = _make_canvas_tex("ash_altar.png", "ash_altar_n.png")
	a_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	a_spr.region_enabled = true
	a_spr.region_rect = Rect2(0, 0, 48, 56)
	a_spr.position = Vector2(0, -20)
	altar.add_child(a_spr)

	var a_light := PointLight2D.new()
	a_light.name = "PointLight2D"
	a_light.texture = light_tex
	a_light.texture_scale = 3.2
	a_light.color = Color(1.0, 0.62, 0.28, 1.0)
	a_light.energy = 2.15
	a_light.position = Vector2(0, -22)
	a_light.shadow_enabled = true
	a_light.shadow_filter = PointLight2D.SHADOW_FILTER_NONE
	altar.add_child(a_light)

	var embers := CPUParticles2D.new()
	embers.name = "Embers"
	embers.position = Vector2(0, -24)
	embers.amount = 14
	embers.lifetime = 1.4
	embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	embers.emission_rect_extents = Vector2(6, 2)
	embers.direction = Vector2(0, -1)
	embers.spread = 24.0
	embers.initial_velocity_min = 12.0
	embers.initial_velocity_max = 22.0
	embers.gravity = Vector2(0, -4)
	embers.color = Color(1.0, 0.65, 0.24, 0.9)
	altar.add_child(embers)

	_save_scene(altar, "res://scenes/props/ash_altar.tscn")

	# 2. NPC Merchant
	var merch := Node2D.new()
	merch.name = "NpcMerchant"
	merch.set_script(wi_script)
	merch.set("kind", "merchant")
	merch.set("interact_id", "merchant")
	merch.set("prompt_text", "[F] Странник (Торговец)")
	merch.set("anim_frames", 4)
	merch.set("anim_fps", 3.8)
	merch.set("frame_size", Vector2i(48, 48))
	merch.set("flicker_light_base", 1.15)
	merch.set("flicker_light_amp", 0.10)

	var m_body := StaticBody2D.new()
	m_body.name = "StaticBody2D"
	m_body.collision_layer = 1
	var m_col := CollisionPolygon2D.new()
	m_col.name = "CollisionPolygon2D"
	m_col.polygon = _make_diamond(9.0, 5.0)
	m_body.add_child(m_col)
	merch.add_child(m_body)

	var m_spr := Sprite2D.new()
	m_spr.name = "Sprite2D"
	m_spr.texture = _make_canvas_tex("npc_merchant.png", "npc_merchant_n.png")
	m_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	m_spr.region_enabled = true
	m_spr.region_rect = Rect2(0, 0, 48, 48)
	m_spr.position = Vector2(0, -18)
	merch.add_child(m_spr)

	var m_light := PointLight2D.new()
	m_light.name = "PointLight2D"
	m_light.texture = light_tex
	m_light.texture_scale = 1.45
	m_light.color = Color(1.0, 0.72, 0.34, 1.0)
	m_light.energy = 1.15
	m_light.position = Vector2(8, -14)
	merch.add_child(m_light)

	_save_scene(merch, "res://scenes/props/npc_merchant.tscn")

	# 3. Shortcut Gate (4 iso tiles wide along gx)
	var gate := Node2D.new()
	gate.name = "ShortcutGate"
	gate.set_script(wi_script)
	gate.set("kind", "shortcut_gate")
	gate.set("interact_id", "gate")
	gate.set("prompt_text", "[F] Осмотреть решётку")
	gate.set("anim_frames", 1)
	gate.set("frame_size", Vector2i(64, 64))
	gate.set("triggered_frame_index", 1)

	var g_body := StaticBody2D.new()
	g_body.name = "StaticBody2D"
	g_body.collision_layer = 1
	var gate_origin := IsoMath.grid_to_iso(-10.5, 3.0).round()
	for idx in range(4):
		var gx := -12 + idx
		var g_col := CollisionPolygon2D.new()
		g_col.name = "TileCol_%d" % idx
		g_col.polygon = _make_diamond(16.0, 8.0)
		g_col.position = IsoMath.grid_to_iso(float(gx), 3.0) - gate_origin
		g_body.add_child(g_col)
	gate.add_child(g_body)

	var g_spr := Sprite2D.new()
	g_spr.name = "Sprite2D"
	g_spr.texture = _make_canvas_tex("shortcut_gate.png", "shortcut_gate_n.png")
	g_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	g_spr.region_enabled = true
	g_spr.region_rect = Rect2(0, 0, 64, 64)
	g_spr.position = Vector2(0, -24)
	gate.add_child(g_spr)

	_save_scene(gate, "res://scenes/props/shortcut_gate.tscn")

	# 4. Shortcut Lever
	var lev := Node2D.new()
	lev.name = "ShortcutLever"
	lev.set_script(wi_script)
	lev.set("kind", "lever")
	lev.set("interact_id", "lever")
	lev.set("prompt_text", "[F] Дёрнуть рычаг")
	lev.set("anim_frames", 1)
	lev.set("frame_size", Vector2i(24, 32))
	lev.set("triggered_frame_index", 1)

	var l_body := StaticBody2D.new()
	l_body.name = "StaticBody2D"
	l_body.collision_layer = 1
	var l_col := CollisionPolygon2D.new()
	l_col.name = "CollisionPolygon2D"
	l_col.polygon = _make_diamond(7.0, 4.0)
	l_body.add_child(l_col)
	lev.add_child(l_body)

	var l_spr := Sprite2D.new()
	l_spr.name = "Sprite2D"
	l_spr.texture = _make_canvas_tex("lever.png", "lever_n.png")
	l_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	l_spr.region_enabled = true
	l_spr.region_rect = Rect2(0, 0, 24, 32)
	l_spr.position = Vector2(0, -11)
	lev.add_child(l_spr)

	_save_scene(lev, "res://scenes/props/shortcut_lever.tscn")

	# 5. Relic Chest
	var chest := Node2D.new()
	chest.name = "RelicChest"
	chest.set_script(wi_script)
	chest.set("kind", "chest")
	chest.set("interact_id", "relic_chest")
	chest.set("prompt_text", "[F] Открыть сундук")
	chest.set("grants_relic", true)
	chest.set("loot_ash_resin", 2)
	chest.set("loot_gold", 45)
	chest.set("anim_frames", 2)
	chest.set("anim_fps", 2.8)
	chest.set("frame_size", Vector2i(36, 36))
	chest.set("triggered_frame_index", 2)

	var c_body := StaticBody2D.new()
	c_body.name = "StaticBody2D"
	c_body.collision_layer = 1
	var c_col := CollisionPolygon2D.new()
	c_col.name = "CollisionPolygon2D"
	c_col.polygon = _make_diamond(10.0, 5.0)
	c_body.add_child(c_col)
	chest.add_child(c_body)

	var c_spr := Sprite2D.new()
	c_spr.name = "Sprite2D"
	c_spr.texture = _make_canvas_tex("chest.png", "chest_n.png")
	c_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	c_spr.region_enabled = true
	c_spr.region_rect = Rect2(0, 0, 36, 36)
	c_spr.position = Vector2(0, -12)
	chest.add_child(c_spr)

	_save_scene(chest, "res://scenes/props/relic_chest.tscn")

	# 6. Boss Fog Gate
	var fog := Node2D.new()
	fog.name = "BossFogGate"
	fog.set_script(wi_script)
	fog.set("kind", "fog_gate")
	fog.set("interact_id", "fog")
	fog.set("prompt_text", "[F] Войти в туман (Босс)")
	fog.set("anim_frames", 4)
	fog.set("anim_fps", 7.0)
	fog.set("frame_size", Vector2i(64, 68))
	fog.set("hide_on_triggered", true)

	var f_body := StaticBody2D.new()
	f_body.name = "StaticBody2D"
	f_body.collision_layer = 1
	var fog_origin := IsoMath.grid_to_iso(-10.5, -4.0).round()
	for idx in range(4):
		var gx := -12 + idx
		var f_col := CollisionPolygon2D.new()
		f_col.name = "TileCol_%d" % idx
		f_col.polygon = _make_diamond(16.0, 8.0)
		f_col.position = IsoMath.grid_to_iso(float(gx), -4.0) - fog_origin
		f_body.add_child(f_col)
	fog.add_child(f_body)

	var f_spr := Sprite2D.new()
	f_spr.name = "Sprite2D"
	f_spr.texture = _make_canvas_tex("fog_gate.png", "fog_gate_n.png")
	f_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	f_spr.region_enabled = true
	f_spr.region_rect = Rect2(0, 0, 64, 68)
	f_spr.position = Vector2(0, -26)
	fog.add_child(f_spr)

	_save_scene(fog, "res://scenes/props/boss_fog_gate.tscn")

	# 7. Brazier
	var brz := StaticBody2D.new()
	brz.name = "Brazier"
	brz.collision_layer = 1
	brz.set_script(load("res://src_2d/world/brazier_2d.gd"))

	var brz_col := CollisionPolygon2D.new()
	brz_col.name = "CollisionPolygon2D"
	brz_col.polygon = _make_diamond(8.0, 4.0)
	brz.add_child(brz_col)

	var brz_spr := Sprite2D.new()
	brz_spr.name = "Sprite2D"
	brz_spr.texture = _make_canvas_tex("brazier.png", "brazier_n.png")
	brz_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	brz_spr.region_enabled = true
	brz_spr.region_rect = Rect2(0, 0, 24, 36)
	brz_spr.position = Vector2(0, -13)
	brz.add_child(brz_spr)

	var brz_light := PointLight2D.new()
	brz_light.name = "PointLight2D"
	brz_light.texture = light_tex
	brz_light.texture_scale = 2.0
	brz_light.color = Color(1.0, 0.56, 0.24, 1.0)
	brz_light.energy = 1.3
	brz_light.position = Vector2(0, -16)
	brz_light.shadow_enabled = true
	brz_light.shadow_filter = PointLight2D.SHADOW_FILTER_NONE
	brz.add_child(brz_light)

	_save_scene(brz, "res://scenes/props/brazier.tscn")

	# 8. Rune Stone
	var rune := Node2D.new()
	rune.name = "RuneStone"
	rune.set_script(wi_script)
	rune.set("kind", "rune_stone")
	rune.set("prompt_text", "[F] Прочесть руну")
	rune.set("anim_frames", 4)
	rune.set("anim_fps", 3.5)
	rune.set("frame_size", Vector2i(28, 24))

	var r_spr := Sprite2D.new()
	r_spr.name = "Sprite2D"
	r_spr.texture = _make_canvas_tex("rune_stone.png", "rune_stone_n.png")
	r_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r_spr.region_enabled = true
	r_spr.region_rect = Rect2(0, 0, 28, 24)
	r_spr.position = Vector2(0, -4)
	rune.add_child(r_spr)

	_save_scene(rune, "res://scenes/props/rune_stone.tscn")

	# 9. Loot Drop
	var loot := Node2D.new()
	loot.name = "LootDrop"
	loot.set_script(wi_script)
	loot.set("kind", "loot_drop")
	loot.set("prompt_text", "[F] Подобрать добычу")
	loot.set("anim_frames", 4)
	loot.set("anim_fps", 5.0)
	loot.set("frame_size", Vector2i(24, 28))
	loot.set("hide_on_triggered", true)

	var ld_spr := Sprite2D.new()
	ld_spr.name = "Sprite2D"
	ld_spr.texture = _make_canvas_tex("loot_drop.png", "loot_drop_n.png")
	ld_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ld_spr.region_enabled = true
	ld_spr.region_rect = Rect2(0, 0, 24, 28)
	ld_spr.position = Vector2(0, -10)
	loot.add_child(ld_spr)

	_save_scene(loot, "res://scenes/props/loot_drop.tscn")

	# 10. Static Environment Prefabs
	_build_static_prop_prefab("RuinPillar", "res://scenes/props/ruin_pillar.tscn", "ruin_pillar.png", "ruin_pillar_n.png", Vector2(0, -24), 10.0, 5.0, true)
	_build_static_prop_prefab("SnowRock", "res://scenes/props/snow_rock.tscn", "snow_rock.png", "snow_rock_n.png", Vector2(0, -10), 11.0, 5.0, false, Rect2(0, 0, 40, 32))
	_build_static_prop_prefab("RuinWall", "res://scenes/props/ruin_wall.tscn", "ruin_wall.png", "ruin_wall_n.png", Vector2(0, -17), 16.0, 8.0, true)
	_build_static_prop_prefab("SnowPine", "res://scenes/props/snow_pine.tscn", "snow_pine.png", "snow_pine_n.png", Vector2(0, -25), 9.0, 5.0, false)


func _build_mvp_level(tileset: TileSet) -> void:
	var level := Node2D.new()
	level.name = "MvpLevel"
	level.set_script(load("res://src_2d/arena_2d.gd"))

	# 1. Background Void + Ambient Twilight
	var void_bg := ColorRect.new()
	void_bg.name = "NightVoid"
	void_bg.color = Color(0.03, 0.035, 0.055, 1.0)
	void_bg.position = Vector2(-2400.0, -2400.0)
	void_bg.size = Vector2(4800.0, 4800.0)
	void_bg.z_index = -100
	void_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level.add_child(void_bg)
	void_bg.owner = level

	var mod := CanvasModulate.new()
	mod.name = "TwilightModulate"
	mod.color = Color(0.22, 0.26, 0.37, 1.0)
	level.add_child(mod)
	mod.owner = level

	# 2. Native Isometric TileMapLayer (Ground + Walls + Ice Water!)
	var ground := TileMapLayer.new()
	ground.name = "GroundLayer"
	ground.tile_set = tileset
	ground.position = Vector2(-16.0, -8.0)
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ground.z_index = -10
	level.add_child(ground)
	ground.owner = level

	# Verify exact coordinate alignment between TileMapLayer and IsoMath
	var p00 := ground.position + ground.map_to_local(Vector2i(0, 0))
	var p10 := ground.position + ground.map_to_local(Vector2i(1, 0))
	var p01 := ground.position + ground.map_to_local(Vector2i(0, 1))
	print("  TileMapLayer verify: map(0,0)=%s, map(1,0)=%s (IsoMath=%s), map(0,1)=%s (IsoMath=%s)" % [
		str(p00), str(p10), str(IsoMath.grid_to_iso(1, 0)), str(p01), str(IsoMath.grid_to_iso(0, 1))
	])

	var walkable: Dictionary = {}
	var ice_water: Dictionary = {}
	_carve_rect(walkable, -18, -4, 4, 18)
	_carve_rect(walkable, -3, 3, 9, 12)
	_carve_rect(walkable, 4, 18, 4, 18)
	_carve_rect(walkable, 9, 12, -3, 3)
	_carve_rect(walkable, 4, 18, -18, -4)
	_carve_rect(walkable, -3, 3, -11, -8)
	_carve_rect(walkable, -6, -4, -11, 2)
	_carve_rect(walkable, -13, -4, -3, 2)
	_carve_rect(walkable, -12, -9, 3, 3)
	_carve_rect(walkable, -12, -9, -4, -4)
	_carve_rect(walkable, -21, -8, -19, -5)

	for gx in range(8, 15):
		for gy in range(7, 13):
			ice_water[Vector2i(gx, gy)] = true

	var tile_count := 0
	for gx in range(-22, 23):
		for gy in range(-22, 23):
			var cell := Vector2i(gx, gy)
			var is_walk := walkable.has(cell)
			if not is_walk and not _has_neighbor(walkable, gx, gy, 2):
				continue
			var tile_idx := _pick_tile_idx(gx, gy, is_walk, walkable, ice_water)
			ground.set_cell(cell, 0, Vector2i(tile_idx, 0))
			tile_count += 1
	print("  Painted %d isometric tiles onto GroundLayer" % tile_count)

	# 3. Spawn Markers
	var markers := Node2D.new()
	markers.name = "Markers"
	level.add_child(markers)
	markers.owner = level

	var pl_spawn := Marker2D.new()
	pl_spawn.name = "PlayerSpawn"
	pl_spawn.position = IsoMath.grid_to_iso(-13.0, 13.0).round()
	markers.add_child(pl_spawn)
	pl_spawn.owner = level

	var boss_in := Marker2D.new()
	boss_in.name = "BossEntryInside"
	boss_in.position = IsoMath.grid_to_iso(-10.5, -6.2).round()
	markers.add_child(boss_in)
	boss_in.owner = level

	# 4. YSortRoot with real instanced prefabs!
	var ysort := Node2D.new()
	ysort.name = "YSortRoot"
	ysort.y_sort_enabled = true
	level.add_child(ysort)
	ysort.owner = level

	# Entities
	_add_inst(ysort, level, "res://scenes/entities/player.tscn", "Player", IsoMath.grid_to_iso(-13.0, 13.0).round())
	_add_inst(ysort, level, "res://scenes/entities/enemy_ash_knight.tscn", "EnemyAshKnight", IsoMath.grid_to_iso(-14.0, -13.0).round())

	var mobs := [
		{"name": "Mob_Z1_Footman", "arch": "footman", "pos": IsoMath.grid_to_iso(9.0, 14.5).round()},
		{"name": "Mob_Z1_Crossbow", "arch": "crossbow", "pos": IsoMath.grid_to_iso(15.5, 8.0).round()},
		{"name": "Mob_Z2_Stalker", "arch": "stalker", "pos": IsoMath.grid_to_iso(13.0, -9.0).round()},
		{"name": "Mob_Z2_Footman", "arch": "footman", "pos": IsoMath.grid_to_iso(7.0, -13.5).round()},
	]
	for ms in mobs:
		var m := _add_inst(ysort, level, "res://scenes/entities/enemy_mob.tscn", str(ms["name"]), ms["pos"])
		m.set("archetype", str(ms["arch"]))

	# Core Interactive Landmarks
	_add_inst(ysort, level, "res://scenes/props/ash_altar.tscn", "AshAltar", IsoMath.grid_to_iso(-11.0, 11.0).round())
	_add_inst(ysort, level, "res://scenes/props/npc_merchant.tscn", "NpcMerchant", IsoMath.grid_to_iso(-14.0, 9.0).round())
	_add_inst(ysort, level, "res://scenes/props/shortcut_gate.tscn", "ShortcutGate", IsoMath.grid_to_iso(-10.5, 3.0).round())
	_add_inst(ysort, level, "res://scenes/props/shortcut_lever.tscn", "ShortcutLever", IsoMath.grid_to_iso(-8.0, 1.0).round())
	_add_inst(ysort, level, "res://scenes/props/relic_chest.tscn", "RelicChest", IsoMath.grid_to_iso(16.0, -15.0).round())
	_add_inst(ysort, level, "res://scenes/props/boss_fog_gate.tscn", "BossFogGate", IsoMath.grid_to_iso(-10.5, -4.0).round())

	# Braziers
	var brazier_pts := [
		Vector2(-15, 7), Vector2(-7, 15),
		Vector2(6, 6), Vector2(16, 15),
		Vector2(8, 3), Vector2(13, -3),
		Vector2(6, -6), Vector2(16, -13),
		Vector2(-7, 0), Vector2(-18, -8),
		Vector2(-18, -16), Vector2(-10, -16),
	]
	for i in range(brazier_pts.size()):
		var gp: Vector2 = brazier_pts[i]
		_add_inst(ysort, level, "res://scenes/props/brazier.tscn", "Brazier_%02d" % (i + 1), IsoMath.grid_to_iso(gp.x, gp.y).round())

	# Pillars & Rocks
	var pillar_pts := [Vector2(-16, 15), Vector2(11, -11), Vector2(14, -14), Vector2(-18, -11), Vector2(-10, -11)]
	for i in range(pillar_pts.size()):
		var gp: Vector2 = pillar_pts[i]
		_add_inst(ysort, level, "res://scenes/props/ruin_pillar.tscn", "RuinPillar_%02d" % (i + 1), IsoMath.grid_to_iso(gp.x, gp.y).round())

	var rock_pts := [Vector2(7.0, 12.0), Vector2(12.0, 14.0)]
	for i in range(rock_pts.size()):
		var gp: Vector2 = rock_pts[i]
		_add_inst(ysort, level, "res://scenes/props/snow_rock.tscn", "SnowRock_%02d" % (i + 1), IsoMath.grid_to_iso(gp.x, gp.y).round())

	# Border Ruin Walls & Snow Pines
	var wall_pts := [
		Vector2(-19, 10), Vector2(-19, 15), Vector2(-3, 7), Vector2(3, 7),
		Vector2(19, 10), Vector2(19, -10), Vector2(-7, -13), Vector2(-22, -12),
	]
	for i in range(wall_pts.size()):
		var gp: Vector2 = wall_pts[i]
		_add_inst(ysort, level, "res://scenes/props/ruin_wall.tscn", "RuinWall_%02d" % (i + 1), IsoMath.grid_to_iso(gp.x, gp.y).round())

	var pine_pts := [
		Vector2(-20, 6), Vector2(-12, 20), Vector2(-5, 20),
		Vector2(6, 20), Vector2(14, 20), Vector2(20, 14),
		Vector2(20, 5), Vector2(20, -6), Vector2(16, -20),
		Vector2(6, -20), Vector2(-14, -21), Vector2(-22, -16),
	]
	for i in range(pine_pts.size()):
		var gp: Vector2 = pine_pts[i]
		_add_inst(ysort, level, "res://scenes/props/snow_pine.tscn", "SnowPine_%02d" % (i + 1), IsoMath.grid_to_iso(gp.x, gp.y).round())

	# Updated Rune Stones (accurate to new Counter-Attack, Focus Core & Ultimate rules!)
	var rune_specs := [
		{"id": "r1", "pos": IsoMath.grid_to_iso(-10.0, 14.0).round(), "text": "Руна Потока: Захват цели [СКМ / Tab] (смена цели рывком мыши или СКМ+WASD). Уворот [Пробел] имеет 2 заряда и возвращается за дефлект!"},
		{"id": "r2", "pos": IsoMath.grid_to_iso(-7.0, 11.0).round(), "text": "Руна Ядер: Казнь/Бэкстаб вытягивает +30% Ядра ОЗ для Перевязки [R]. 100% Ядра ОК даёт Поток Души (+15% к Стойке) и Ультимейт [ПКМ+ЛКМ]!"},
		{"id": "r3", "pos": IsoMath.grid_to_iso(5.0, 11.0).round(), "text": "Руна Брода: Ледяная вода копит Обморожение. Прячься от арбалета за валунами или лови болт идеальным уворотом."},
		{"id": "r4", "pos": IsoMath.grid_to_iso(-7.0, 0.0).round(), "text": "Руна Пути: Дёрни рычаг [F], чтобы открыть решётку-шорткат обратно к Костру Пепла."},
		{"id": "r5", "pos": IsoMath.grid_to_iso(-12.0, -2.0).round(), "text": "Руна Стража: За туманом ждёт Страж Пепла. Найди Реликвию в руинах Зоны 2, чтобы пробудить стихийный Ультимейт."},
	]
	for i in range(rune_specs.size()):
		var rs: Dictionary = rune_specs[i]
		var rn := _add_inst(ysort, level, "res://scenes/props/rune_stone.tscn", "RuneStone_%02d" % (i + 1), rs["pos"])
		rn.set("interact_id", str(rs["id"]))
		rn.set("rune_text", str(rs["text"]))

	# Loot Drops
	var l1 := _add_inst(ysort, level, "res://scenes/props/loot_drop.tscn", "Loot_Z1_Body", IsoMath.grid_to_iso(16.0, 15.0).round())
	l1.set("interact_id", "loot_z1")
	l1.set("prompt_text", "[F] Обыскать тело (Паёк, Оленина, Золото)")
	l1.set("loot_gold", 25)
	l1.set("loot_smoked_venison", 1)
	l1.set("loot_ration", 1)

	var l2 := _add_inst(ysort, level, "res://scenes/props/loot_drop.tscn", "Loot_Z2_Supplies", IsoMath.grid_to_iso(15.0, -6.0).round())
	l2.set("interact_id", "loot_z2")
	l2.set("prompt_text", "[F] Подобрать припасы (Леденец, Антидот)")
	l2.set("loot_gold", 20)
	l2.set("loot_north_candy", 1)
	l2.set("loot_antidote", 1)

	# 5. Falling Snow Particles
	var snow := CPUParticles2D.new()
	snow.name = "FallingSnow"
	snow.position = Vector2(0, -280)
	snow.z_index = 20
	snow.amount = 140
	snow.lifetime = 3.8
	snow.preprocess = 2.0
	snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	snow.emission_rect_extents = Vector2(720, 40)
	snow.direction = Vector2(-0.35, 1.0)
	snow.spread = 14.0
	snow.initial_velocity_min = 42.0
	snow.initial_velocity_max = 68.0
	snow.gravity = Vector2.ZERO
	snow.color = Color(0.84, 0.90, 0.98, 0.50)
	level.add_child(snow)
	snow.owner = level

	_save_scene(level, "res://scenes/world/mvp_level.tscn", false)


func _add_inst(parent: Node, owner_root: Node, scene_path: String, node_name: String, pos: Vector2) -> Node2D:
	var ps := load(scene_path) as PackedScene
	var inst := ps.instantiate() as Node2D
	inst.name = node_name
	inst.position = pos
	parent.add_child(inst)
	inst.owner = owner_root
	return inst


func _carve_rect(grid: Dictionary, x0: int, x1: int, y0: int, y1: int) -> void:
	for gx in range(x0, x1 + 1):
		for gy in range(y0, y1 + 1):
			grid[Vector2i(gx, gy)] = true


func _has_neighbor(grid: Dictionary, gx: int, gy: int, radius: int) -> bool:
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			if grid.has(Vector2i(gx + dx, gy + dy)):
				return true
	return false


func _pick_tile_idx(gx: int, gy: int, is_walk: bool, walkable: Dictionary, ice_water: Dictionary) -> int:
	# 0:snow_a 1:snow_b 2:ash_snow 3:stone_slab 4:stone_cracked 5:ruin_border 6:ice_water 7:frozen_ice 8:wood_bridge 9:snow_path
	if not is_walk:
		return 5 if _has_neighbor(walkable, gx, gy, 1) else 0
	if gx >= 9 and gx <= 12 and gy >= -3 and gy <= 3:
		return 8
	if ice_water.has(Vector2i(gx, gy)):
		if (gx + gy) % 5 == 0 or gx == 8 or gx == 14:
			return 7
		return 6
	if (gx >= -3 and gx <= 3 and gy >= 9 and gy <= 12) or (gx >= -3 and gx <= 3 and gy >= -11 and gy <= -8):
		return 9
	if gx >= -12 and gx <= -9 and gy >= -4 and gy <= 3:
		return 3
	var d_altar := Vector2(gx + 11.0, gy - 11.0).length()
	if d_altar <= 3.6:
		return 4 if ((gx + gy) % 3 == 0) else 3
	if d_altar <= 5.2:
		return 2
	if gx >= -19 and gx <= -9 and gy >= -17 and gy <= -7:
		return 4 if ((gx * 2 + gy) % 4 == 0) else 3
	if gx >= 4 and gx <= 18 and gy >= -18 and gy <= -4:
		if (gx + gy) % 3 == 0:
			return 3
		return 2 if ((gx * 3 + gy) % 2 == 0) else 1
	return 0 if ((gx * 3 + gy * 5) % 2 == 0) else 1


func _build_ui_and_main_scenes() -> void:
	# 1. HUD scene
	var hud := CanvasLayer.new()
	hud.name = "Hud2D"
	hud.layer = 10
	hud.set_script(load("res://src_2d/hud_2d.gd"))
	_save_scene(hud, "res://scenes/ui/hud_2d.tscn")

	# 2. Main Prototype2D scene wiring SubViewport + MvpLevel + Hud2D visibly in Scene Tree
	var main := Node.new()
	main.name = "Prototype2D"
	main.set_script(load("res://src_2d/prototype_2d_main.gd"))

	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.color = Color(0.02, 0.025, 0.04, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	main.add_child(bg)
	bg.owner = main

	var clip := Control.new()
	clip.name = "ViewportClip"
	clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.add_child(clip)
	clip.owner = main

	var svp := SubViewport.new()
	svp.name = "SubViewport"
	svp.size = Vector2i(480, 270)
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	svp.snap_2d_transforms_to_pixel = true
	svp.snap_2d_vertices_to_pixel = true
	svp.physics_object_picking = false
	clip.add_child(svp)
	svp.owner = main

	var level_ps := load("res://scenes/world/mvp_level.tscn") as PackedScene
	var level_inst := level_ps.instantiate()
	level_inst.name = "MvpLevel"
	svp.add_child(level_inst)
	level_inst.owner = main

	var cam := Camera2D.new()
	cam.name = "IsoPixelCamera2D"
	cam.enabled = true
	cam.ignore_rotation = true
	svp.add_child(cam)
	cam.owner = main

	var disp := TextureRect.new()
	disp.name = "DisplayRect"
	disp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	disp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	disp.stretch_mode = TextureRect.STRETCH_SCALE
	disp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(disp)
	disp.owner = main

	var sfx := Node.new()
	sfx.name = "SfxSynth"
	sfx.set_script(load("res://src_2d/core/sfx_synth.gd"))
	main.add_child(sfx)
	sfx.owner = main

	var hud_ps := load("res://scenes/ui/hud_2d.tscn") as PackedScene
	var hud_inst := hud_ps.instantiate()
	hud_inst.name = "Hud2D"
	main.add_child(hud_inst)
	hud_inst.owner = main

	_save_scene(main, "res://scenes/prototype_2d.tscn", false)
