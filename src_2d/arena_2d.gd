class_name Arena2D
extends Node2D

const GRID_HALF: int = 10
const SPRITE_DIR := "res://assets/sprites_2d/"

var y_sort_root: Node2D
var _altar_sprite: Sprite2D
var _altar_light: PointLight2D
var _braziers: Array[Dictionary] = []
var _flicker_time: float = 0.0
var _props_meta: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_build_lighting_base()
	_build_ground_tiles()
	_build_boundary_walls()
	_build_ysort_props()
	_build_snow_particles()


func _build_lighting_base() -> void:
	var void_bg := ColorRect.new()
	void_bg.name = "NightVoid"
	void_bg.color = Color(0.035, 0.04, 0.065, 1.0)
	void_bg.position = Vector2(-1200.0, -1200.0)
	void_bg.size = Vector2(2400.0, 2400.0)
	void_bg.z_index = -100
	void_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(void_bg)

	var mod := CanvasModulate.new()
	mod.name = "TwilightModulate"
	mod.color = Color(0.20, 0.24, 0.35, 1.0)
	add_child(mod)


func _build_ground_tiles() -> void:
	var ground := Node2D.new()
	ground.name = "IsoGround"
	ground.z_index = -10
	add_child(ground)

	var tiles_tex := IsoMath.load_canvas_texture(
		SPRITE_DIR + "iso_tiles.png",
		SPRITE_DIR + "iso_tiles_n.png"
	)
	var meta := _load_json(SPRITE_DIR + "iso_tiles.json")
	var tags: Dictionary = meta.get("tags", {})
	var fw := int(meta.get("frame_w", 32))
	var fh := int(meta.get("frame_h", 16))
	var cols := maxi(1, int(meta.get("cols", 6)))

	for gx in range(-GRID_HALF, GRID_HALF + 1):
		for gy in range(-GRID_HALF, GRID_HALF + 1):
			var dist := sqrt(float(gx * gx + gy * gy))
			var tile_tag := "snow_a"
			if maxi(absi(gx), absi(gy)) == GRID_HALF:
				tile_tag = "ruin_border"
			elif dist <= 3.3:
				tile_tag = "stone_cracked" if ((gx + gy) % 3 == 0) else "stone_slab"
			elif dist <= 5.2 and (absi(gx) <= 1 or absi(gy) <= 1):
				tile_tag = "stone_slab"
			elif dist <= 6.2:
				tile_tag = "ash_snow"
			elif (gx * 3 + gy * 5) % 2 == 0:
				tile_tag = "snow_b"

			var f_idx := 0
			if tags.has(tile_tag):
				f_idx = int(tags[tile_tag]["from"])

			var sp := Sprite2D.new()
			sp.texture = tiles_tex
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sp.region_enabled = true
			sp.region_rect = Rect2((f_idx % cols) * fw, (f_idx / cols) * fh, fw, fh)
			sp.centered = true
			sp.position = IsoMath.grid_to_iso(float(gx), float(gy)).round()
			ground.add_child(sp)


func _build_boundary_walls() -> void:
	var body := StaticBody2D.new()
	body.name = "ArenaBorder"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var b := float(GRID_HALF) - 0.35
	var corners := [
		IsoMath.grid_to_iso(-b, -b),
		IsoMath.grid_to_iso(b, -b),
		IsoMath.grid_to_iso(b, b),
		IsoMath.grid_to_iso(-b, b),
	]
	for i in range(4):
		var seg := CollisionShape2D.new()
		var shape := SegmentShape2D.new()
		shape.a = corners[i]
		shape.b = corners[(i + 1) % 4]
		seg.shape = shape
		body.add_child(seg)


func _build_ysort_props() -> void:
	y_sort_root = Node2D.new()
	y_sort_root.name = "YSortRoot"
	y_sort_root.y_sort_enabled = true
	add_child(y_sort_root)

	var light_tex := load(SPRITE_DIR + "light_radial_dither.png") as Texture2D

	# Central Ash Altar (0, 0)
	_props_meta["ash_altar"] = _load_json(SPRITE_DIR + "ash_altar.json")
	var altar_node := StaticBody2D.new()
	altar_node.name = "AshAltar"
	altar_node.position = IsoMath.grid_to_iso(0.0, 0.0).round()
	altar_node.collision_layer = 1
	altar_node.collision_mask = 0
	y_sort_root.add_child(altar_node)

	var altar_col := CollisionPolygon2D.new()
	altar_col.polygon = PackedVector2Array([
		Vector2(0, -8), Vector2(14, 0), Vector2(0, 8), Vector2(-14, 0)
	])
	altar_node.add_child(altar_col)

	_altar_sprite = Sprite2D.new()
	_altar_sprite.texture = IsoMath.load_canvas_texture(SPRITE_DIR + "ash_altar.png", SPRITE_DIR + "ash_altar_n.png")
	_altar_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_altar_sprite.region_enabled = true
	_altar_sprite.region_rect = Rect2(0, 0, 48, 56)
	_altar_sprite.position = Vector2(0, -20)
	altar_node.add_child(_altar_sprite)

	_altar_light = PointLight2D.new()
	_altar_light.texture = light_tex
	_altar_light.texture_scale = 3.0
	_altar_light.color = Color(1.0, 0.62, 0.28, 1.0)
	_altar_light.energy = 2.1
	_altar_light.position = Vector2(0, -22)
	_altar_light.shadow_enabled = true
	_altar_light.shadow_filter = PointLight2D.SHADOW_FILTER_NONE
	_altar_light.range_item_cull_mask = 1
	altar_node.add_child(_altar_light)

	var embers := CPUParticles2D.new()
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
	altar_node.add_child(embers)

	# 4 Corner Braziers
	_props_meta["brazier"] = _load_json(SPRITE_DIR + "brazier.json")
	var brazier_tex := IsoMath.load_canvas_texture(SPRITE_DIR + "brazier.png", SPRITE_DIR + "brazier_n.png")
	for gp in [Vector2(-5, -5), Vector2(5, -5), Vector2(-5, 5), Vector2(5, 5)]:
		var b_body := StaticBody2D.new()
		b_body.position = IsoMath.grid_to_iso(gp.x, gp.y).round()
		b_body.collision_layer = 1
		y_sort_root.add_child(b_body)

		var b_col := CollisionPolygon2D.new()
		b_col.polygon = PackedVector2Array([Vector2(0, -4), Vector2(8, 0), Vector2(0, 4), Vector2(-8, 0)])
		b_body.add_child(b_col)

		var b_spr := Sprite2D.new()
		b_spr.texture = brazier_tex
		b_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		b_spr.region_enabled = true
		b_spr.region_rect = Rect2(0, 0, 24, 36)
		b_spr.position = Vector2(0, -13)
		b_body.add_child(b_spr)

		var b_light := PointLight2D.new()
		b_light.texture = light_tex
		b_light.texture_scale = 1.85
		b_light.color = Color(1.0, 0.56, 0.24, 1.0)
		b_light.energy = 1.25
		b_light.position = Vector2(0, -16)
		b_light.shadow_enabled = true
		b_light.shadow_filter = PointLight2D.SHADOW_FILTER_NONE
		b_body.add_child(b_light)

		_braziers.append({"sprite": b_spr, "light": b_light, "phase": _rng.randf() * TAU})

	# Ruin Pillars with LightOccluder2D
	var pillar_tex := IsoMath.load_canvas_texture(SPRITE_DIR + "ruin_pillar.png", SPRITE_DIR + "ruin_pillar_n.png")
	for gp in [Vector2(-7, -2), Vector2(7, 2), Vector2(-2, -7), Vector2(2, 7)]:
		_add_static_prop("RuinPillar", gp, pillar_tex, Vector2(0, -24), 10.0, 5.0, true)

	# Broken Ruin Walls
	var wall_tex := IsoMath.load_canvas_texture(SPRITE_DIR + "ruin_wall.png", SPRITE_DIR + "ruin_wall_n.png")
	for gp in [Vector2(-8, -7), Vector2(8, -7), Vector2(-8, 7), Vector2(8, 7)]:
		_add_static_prop("RuinWall", gp, wall_tex, Vector2(0, -17), 16.0, 8.0, true)

	# Snow Pines along outer rim
	var pine_tex := IsoMath.load_canvas_texture(SPRITE_DIR + "snow_pine.png", SPRITE_DIR + "snow_pine_n.png")
	for gp in [Vector2(-9, -4), Vector2(-9, 3), Vector2(9, -3), Vector2(9, 4), Vector2(-4, -9), Vector2(4, -9), Vector2(-4, 9), Vector2(4, 9)]:
		_add_static_prop("SnowPine", gp, pine_tex, Vector2(0, -25), 9.0, 5.0, false)


func _add_static_prop(
	p_name: String,
	grid_pos: Vector2,
	tex: Texture2D,
	spr_offset: Vector2,
	half_w: float,
	half_h: float,
	cast_shadow: bool
) -> void:
	var body := StaticBody2D.new()
	body.name = p_name
	body.position = IsoMath.grid_to_iso(grid_pos.x, grid_pos.y).round()
	body.collision_layer = 1
	body.collision_mask = 0
	y_sort_root.add_child(body)

	var poly := PackedVector2Array([
		Vector2(0, -half_h), Vector2(half_w, 0), Vector2(0, half_h), Vector2(-half_w, 0)
	])
	var col := CollisionPolygon2D.new()
	col.polygon = poly
	body.add_child(col)

	if cast_shadow:
		var occ := LightOccluder2D.new()
		var oc_poly := OccluderPolygon2D.new()
		oc_poly.polygon = poly
		occ.occluder = oc_poly
		body.add_child(occ)

	var spr := Sprite2D.new()
	spr.texture = tex
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.position = spr_offset
	body.add_child(spr)


func _build_snow_particles() -> void:
	var snow := CPUParticles2D.new()
	snow.name = "FallingSnow"
	snow.position = Vector2(0, -140)
	snow.z_index = 20
	snow.amount = 75
	snow.lifetime = 3.2
	snow.preprocess = 2.0
	snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	snow.emission_rect_extents = Vector2(360, 20)
	snow.direction = Vector2(-0.35, 1.0)
	snow.spread = 14.0
	snow.initial_velocity_min = 42.0
	snow.initial_velocity_max = 68.0
	snow.gravity = Vector2.ZERO
	snow.color = Color(0.84, 0.90, 0.98, 0.55)
	add_child(snow)


func _process(delta: float) -> void:
	_flicker_time += delta
	if _altar_sprite != null:
		var af := int(floor(_flicker_time * 7.5)) % 4
		_altar_sprite.region_rect = Rect2(af * 48, 0, 48, 56)
	if _altar_light != null:
		_altar_light.energy = 2.05 + sin(_flicker_time * 8.0) * 0.14 + cos(_flicker_time * 13.0) * 0.08

	for b in _braziers:
		var spr: Sprite2D = b["sprite"]
		var light: PointLight2D = b["light"]
		var ph: float = b["phase"]
		var bf := int(floor((_flicker_time + ph) * 8.0)) % 4
		spr.region_rect = Rect2(bf * 24, 0, 24, 36)
		light.energy = 1.50 + sin(_flicker_time * 7.0 + ph) * 0.14


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY:
		return parsed as Dictionary
	return {}
