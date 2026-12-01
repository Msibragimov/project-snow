class_name ArenaBuilder
extends Node3D

var occlusion_materials: Array[ShaderMaterial] = []
var altar_light: OmniLight3D
var _toon_shader: Shader
var _occl_shader: Shader
var _flicker_t: float = 0.0


func _ready() -> void:
	_toon_shader = load("res://assets/shaders/toon_pixel.gdshader") as Shader
	_occl_shader = load("res://assets/shaders/wall_dither_occlusion.gdshader") as Shader
	_build_lighting_and_env()
	_build_ground_and_elevation()
	_build_architecture_and_nature()


func _process(delta: float) -> void:
	if altar_light != null:
		_flicker_t += delta * 8.5
		altar_light.light_energy = 3.2 + sin(_flicker_t) * 0.25 + sin(_flicker_t * 2.1) * 0.14


func update_occlusion_uniforms(player_pos: Vector3, cam_pos: Vector3) -> void:
	for mat in occlusion_materials:
		mat.set_shader_parameter("player_world_pos", player_pos)
		mat.set_shader_parameter("camera_world_pos", cam_pos)


func _build_lighting_and_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.045, 0.070)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.14, 0.18, 0.28)
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.07, 0.11)
	env.fog_density = 0.012

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var moon := DirectionalLight3D.new()
	moon.name = "MoonLight"
	moon.light_color = Color(0.62, 0.74, 0.96)
	moon.light_energy = 0.45
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	add_child(moon)


func _build_ground_and_elevation() -> void:
	# Main 28x28 snow courtyard floor (top at y = 0)
	_add_static_box("SnowCourtyard", Vector3(0.0, -0.5, 0.0), Vector3(28.0, 1.0, 28.0), Color(0.62, 0.68, 0.78), 0.92, 0.0)

	# Central slate combat flagstones (subtle height contrast)
	_add_static_box("SlateArenaFloor", Vector3(1.0, 0.015, -2.5), Vector3(12.5, 0.05, 12.5), Color(0.24, 0.27, 0.33), 0.85, 0.08)

	# Perimeter low stone walls
	_add_static_box("WallN", Vector3(0.0, 0.8, -14.0), Vector3(28.0, 1.8, 1.0), Color(0.24, 0.26, 0.31), 0.9, 0.05)
	_add_static_box("WallW", Vector3(-14.0, 0.8, 0.0), Vector3(1.0, 1.8, 28.0), Color(0.24, 0.26, 0.31), 0.9, 0.05)
	_add_static_box("WallS", Vector3(0.0, 0.4, 14.0), Vector3(28.0, 1.0, 1.0), Color(0.22, 0.24, 0.29), 0.9, 0.05, true)
	_add_static_box("WallE", Vector3(14.0, 0.4, 0.0), Vector3(1.0, 1.0, 28.0), Color(0.22, 0.24, 0.29), 0.9, 0.05, true)

	# Elevated Stone Bastion (+2.4m) in NW corner for Plunge Attack onto Enemy Knight
	_add_static_box("HighBastion", Vector3(-6.2, 1.2, -5.8), Vector3(7.2, 2.4, 7.2), Color(0.28, 0.31, 0.37), 0.88, 0.05)
	_add_static_box("HighBastionSnow", Vector3(-6.2, 2.41, -5.8), Vector3(6.9, 0.04, 6.9), Color(0.66, 0.73, 0.84), 0.9, 0.0)

	# Smooth walkable stone ramp going up from south (+Z) onto the +2.4m bastion
	# Ramp length ~7.5m, rise 2.4m -> ~18 deg slope (easily walkable!)
	var ramp_body := StaticBody3D.new()
	ramp_body.name = "StoneRamp"
	ramp_body.collision_layer = 1
	ramp_body.position = Vector3(-7.4, 1.02, 0.65)
	ramp_body.rotation_degrees = Vector3(-18.5, 0.0, 0.0)
	var r_mesh := MeshInstance3D.new()
	var r_box := BoxMesh.new()
	r_box.size = Vector3(2.8, 0.45, 7.6)
	r_mesh.mesh = r_box
	r_mesh.material_override = _make_toon_mat(Color(0.32, 0.34, 0.40), 0.88, 0.05)
	ramp_body.add_child(r_mesh)
	var r_col := CollisionShape3D.new()
	var r_shape := BoxShape3D.new()
	r_shape.size = r_box.size
	r_col.shape = r_shape
	ramp_body.add_child(r_col)
	add_child(ramp_body)


func _build_architecture_and_nature() -> void:
	# Ash Altar (Warm Diablo 1 anchor in SW courtyard)
	var altar := _spawn_glb("res://assets/models/ash_altar.glb", Vector3(-6.5, 0.0, 6.2), Vector3.ZERO, 1.0, false, true, 0.9)
	add_child(altar)

	altar_light = OmniLight3D.new()
	altar_light.position = Vector3(-6.5, 2.0, 6.2)
	altar_light.light_color = Color(1.0, 0.56, 0.22)
	altar_light.light_energy = 3.2
	altar_light.omni_range = 12.0
	altar_light.omni_attenuation = 1.25
	altar_light.shadow_enabled = true
	add_child(altar_light)

	var altar_sparks := GPUParticles3D.new()
	altar_sparks.position = Vector3(-6.5, 1.55, 6.2)
	altar_sparks.amount = 16
	altar_sparks.lifetime = 1.4
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 1.0, 0.0)
	proc.spread = 22.0
	proc.initial_velocity_min = 0.8
	proc.initial_velocity_max = 1.8
	proc.gravity = Vector3(0.0, 0.4, 0.0)
	altar_sparks.process_material = proc
	var ember_m := BoxMesh.new()
	ember_m.size = Vector3(0.07, 0.07, 0.07)
	var ember_mat := StandardMaterial3D.new()
	ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mat.albedo_color = Color(1.0, 0.65, 0.20)
	ember_m.material = ember_mat
	altar_sparks.draw_pass_1 = ember_m
	add_child(altar_sparks)

	# Ruin Arches (in foreground +X/+Z so player can walk behind them to test Dither Occlusion!)
	add_child(_spawn_glb("res://assets/models/ruin_arch.glb", Vector3(3.2, 0.0, 5.2), Vector3(0.0, -45.0, 0.0), 1.0, true, true, 1.4))
	add_child(_spawn_glb("res://assets/models/ruin_arch.glb", Vector3(-1.5, 0.0, -10.5), Vector3(0.0, 0.0, 0.0), 1.0, true, true, 1.4))

	# Ruin Pillars
	var pillar_coords := [
		Vector3(-2.6, 0.0, -2.0),
		Vector3(6.8, 0.0, -8.5),
		Vector3(8.5, 0.0, 2.2),
		Vector3(-9.5, 2.4, -8.8),
	]
	for p in pillar_coords:
		add_child(_spawn_glb("res://assets/models/ruin_pillar.glb", p, Vector3.ZERO, 1.0, true, true, 0.6))

	# Snow Pine Trees (including foreground trees on +X/+Z for Dither Occlusion check)
	var pine_coords := [
		Vector3(7.6, 0.0, 6.8),
		Vector3(10.5, 0.0, 1.5),
		Vector3(1.0, 0.0, 9.6),
		Vector3(-10.8, 0.0, 9.2),
		Vector3(-11.2, 0.0, -1.5),
		Vector3(10.2, 0.0, -10.5),
	]
	for i in range(pine_coords.size()):
		var sc := 0.9 + float(i % 3) * 0.14
		add_child(_spawn_glb("res://assets/models/pine_tree.glb", pine_coords[i], Vector3(0.0, float(i) * 47.0, 0.0), sc, true, true, 0.65))


func _add_static_box(node_name: String, pos: Vector3, size: Vector3, col: Color, rough: float, metal: float, use_occlusion: bool = false) -> void:
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.collision_layer = 1
	sb.position = pos

	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = _make_occlusion_mat(col, rough, metal) if use_occlusion else _make_toon_mat(col, rough, metal)
	sb.add_child(mi)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	add_child(sb)


func _spawn_glb(path: String, pos: Vector3, rot_deg: Vector3, scale_val: float, use_occlusion: bool, with_collider: bool, col_radius: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees = rot_deg
	root.scale = Vector3(scale_val, scale_val, scale_val)

	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			_apply_env_shader_recursive(inst, use_occlusion)
			root.add_child(inst)

	if with_collider:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = col_radius
		cyl.height = 3.2
		cs.shape = cyl
		cs.position = Vector3(0.0, 1.6, 0.0)
		sb.add_child(cs)
		root.add_child(sb)
	return root


func _apply_env_shader_recursive(node: Node, use_occlusion: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var orig := mi.get_active_material(s)
				var col := Color(0.3, 0.33, 0.38)
				var rough := 0.85
				var metal := 0.05
				var em_col := Color.BLACK
				var em_en := 0.0
				if orig is BaseMaterial3D:
					var bm := orig as BaseMaterial3D
					col = bm.albedo_color
					rough = bm.roughness
					metal = bm.metallic
					if col.r > 0.85 and col.g > 0.35 and col.b < 0.2:
						em_col = col
						em_en = 2.4
				var smat := _make_occlusion_mat(col, rough, metal) if (use_occlusion and em_en <= 0.01) else _make_toon_mat(col, rough, metal, em_col, em_en)
				mi.set_surface_override_material(s, smat)
	for child in node.get_children():
		_apply_env_shader_recursive(child, use_occlusion)


func _make_toon_mat(col: Color, rough: float, metal: float, em_col: Color = Color.BLACK, em_en: float = 0.0) -> ShaderMaterial:
	var smat := ShaderMaterial.new()
	smat.shader = _toon_shader
	smat.set_shader_parameter("albedo_color", col)
	smat.set_shader_parameter("roughness_val", rough)
	smat.set_shader_parameter("metallic_val", metal)
	smat.set_shader_parameter("emission_color", Vector3(em_col.r, em_col.g, em_col.b))
	smat.set_shader_parameter("emission_energy", em_en)
	smat.set_shader_parameter("rim_strength", 0.08)
	return smat


func _make_occlusion_mat(col: Color, rough: float, metal: float) -> ShaderMaterial:
	var smat := ShaderMaterial.new()
	smat.shader = _occl_shader
	smat.set_shader_parameter("albedo_color", col)
	smat.set_shader_parameter("roughness_val", rough)
	smat.set_shader_parameter("metallic_val", metal)
	occlusion_materials.append(smat)
	return smat
