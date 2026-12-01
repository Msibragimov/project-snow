class_name HumanoidRig
extends Node3D

const STEP_FPS: float = 14.0
const STEP_INTERVAL: float = 1.0 / STEP_FPS

@export var is_enemy: bool = false

var body_pivot: Node3D
var pelvis: Node3D
var torso: Node3D
var head: Node3D
var shoulder_r: Node3D
var weapon_socket_r: Node3D
var shoulder_l: Node3D
var weapon_socket_l: Node3D
var back_socket: Node3D
var belt_socket: Node3D
var hip_l: Node3D
var hip_r: Node3D

var torch_light: OmniLight3D
var torch_flame: MeshInstance3D
var slash_arc: MeshInstance3D
var slash_mat: StandardMaterial3D

var sparks_parry: GPUParticles3D
var sparks_hit: GPUParticles3D
var dust_burst: GPUParticles3D

var _toon_shader: Shader
var _materials: Array[ShaderMaterial] = []
var _flash_timer: float = 0.0

var _step_accum: float = 0.0
var _anim_time: float = 0.0
var _current_anim: String = "idle"
var _anim_progress: float = 0.0
var _torch_flicker_t: float = 0.0

# Target joint angles (degrees) & pelvis offset, sampled at 14 FPS
var _tgt_pelvis_pos: Vector3 = Vector3(0.0, 0.92, 0.0)
var _tgt_pelvis_rot: Vector3 = Vector3.ZERO
var _tgt_torso_rot: Vector3 = Vector3.ZERO
var _tgt_head_rot: Vector3 = Vector3.ZERO
var _tgt_sh_r_rot: Vector3 = Vector3.ZERO
var _tgt_sh_l_rot: Vector3 = Vector3.ZERO
var _tgt_hip_l_rot: Vector3 = Vector3.ZERO
var _tgt_hip_r_rot: Vector3 = Vector3.ZERO


func _ready() -> void:
	_toon_shader = load("res://assets/shaders/toon_pixel.gdshader") as Shader
	_build_skeleton()
	_build_vfx()
	_apply_stepped_pose(1.0)


func _process(delta: float) -> void:
	_anim_time += delta

	# Torch warm flicker (Diablo 1996 mood)
	if torch_light != null:
		_torch_flicker_t += delta * 11.0
		var flick := sin(_torch_flicker_t) * 0.14 + sin(_torch_flicker_t * 2.3) * 0.08
		torch_light.light_energy = 2.4 + flick
		if torch_flame != null:
			var sc := 1.0 + flick * 0.55
			torch_flame.scale = Vector3(sc, 1.0 + flick * 0.85, sc)

	# Hit flash decay
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		var f := clampf(_flash_timer / 0.12, 0.0, 1.0)
		for m in _materials:
			m.set_shader_parameter("hit_flash", f)

	# Fade slash trail
	if slash_arc != null and slash_arc.visible:
		slash_mat.albedo_color.a = maxf(0.0, slash_mat.albedo_color.a - delta * 6.0)
		if slash_mat.albedo_color.a <= 0.02:
			slash_arc.visible = false

	# Stepped 14 FPS pose quantization (t3ssel8r / Diablo 1 feel)
	_step_accum += delta
	if _step_accum >= STEP_INTERVAL:
		_step_accum = fmod(_step_accum, STEP_INTERVAL)
		_compute_pose_targets()
		_apply_stepped_pose(0.78)


func set_anim(anim_name: String, progress: float = 0.0) -> void:
	if _current_anim != anim_name:
		_current_anim = anim_name
		_anim_progress = progress
		_compute_pose_targets()
		_apply_stepped_pose(1.0)
	else:
		_anim_progress = progress


func trigger_hit_flash(duration: float = 0.12) -> void:
	_flash_timer = maxf(_flash_timer, duration)
	for m in _materials:
		m.set_shader_parameter("hit_flash", 1.0)


func trigger_slash_arc(color: Color, arc_scale: float = 1.0, tilt_deg: float = 0.0) -> void:
	if slash_arc == null:
		return
	slash_mat.albedo_color = Color(color.r, color.g, color.b, 0.82)
	slash_mat.emission = color
	slash_arc.scale = Vector3(arc_scale, 1.0, arc_scale)
	slash_arc.rotation_degrees = Vector3(tilt_deg, 0.0, 0.0)
	slash_arc.visible = true


func emit_parry_sparks() -> void:
	if sparks_parry != null:
		sparks_parry.restart()
		sparks_parry.emitting = true


func emit_hit_sparks() -> void:
	if sparks_hit != null:
		sparks_hit.restart()
		sparks_hit.emitting = true


func emit_dust_burst() -> void:
	if dust_burst != null:
		dust_burst.restart()
		dust_burst.emitting = true


func _build_skeleton() -> void:
	body_pivot = Node3D.new()
	body_pivot.name = "BodyPivot"
	# Blender -Y forward -> glTF +Z; rotating 180 deg aligns character face with Godot -Z forward
	body_pivot.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	if is_enemy:
		body_pivot.scale = Vector3(1.18, 1.18, 1.18)
	add_child(body_pivot)

	pelvis = Node3D.new()
	pelvis.name = "Pelvis"
	pelvis.position = Vector3(0.0, 0.92, 0.0)
	body_pivot.add_child(pelvis)

	torso = Node3D.new()
	torso.name = "Torso"
	torso.position = Vector3(0.0, 0.30, 0.0)
	pelvis.add_child(torso)

	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 0.32, 0.0)
	torso.add_child(head)

	shoulder_r = Node3D.new()
	shoulder_r.name = "ShoulderR"
	shoulder_r.position = Vector3(-0.30, 0.22, 0.0)
	torso.add_child(shoulder_r)

	weapon_socket_r = Node3D.new()
	weapon_socket_r.name = "WeaponSocketR"
	weapon_socket_r.position = Vector3(0.0, -0.44, 0.06)
	weapon_socket_r.rotation_degrees = Vector3(72.0, 0.0, 0.0)
	shoulder_r.add_child(weapon_socket_r)

	shoulder_l = Node3D.new()
	shoulder_l.name = "ShoulderL"
	shoulder_l.position = Vector3(0.30, 0.22, 0.0)
	torso.add_child(shoulder_l)

	weapon_socket_l = Node3D.new()
	weapon_socket_l.name = "WeaponSocketL"
	weapon_socket_l.position = Vector3(0.08, -0.32, 0.14)
	shoulder_l.add_child(weapon_socket_l)

	back_socket = Node3D.new()
	back_socket.name = "BackSocket"
	back_socket.position = Vector3(0.0, 0.10, -0.20)
	torso.add_child(back_socket)

	belt_socket = Node3D.new()
	belt_socket.name = "BeltSocket"
	belt_socket.position = Vector3(0.24, 0.02, -0.04)
	belt_socket.rotation_degrees = Vector3(22.0, 0.0, -18.0)
	pelvis.add_child(belt_socket)

	hip_l = Node3D.new()
	hip_l.name = "HipL"
	hip_l.position = Vector3(0.14, 0.0, 0.0)
	pelvis.add_child(hip_l)

	hip_r = Node3D.new()
	hip_r.name = "HipR"
	hip_r.position = Vector3(-0.14, 0.0, 0.0)
	pelvis.add_child(hip_r)

	# Attach modular Blender GLB parts
	var limb_col := Color(0.22, 0.24, 0.28) if is_enemy else Color(0.38, 0.42, 0.48)
	var leg_l := _load_glb_or_fallback("res://assets/models/limb_segment.glb", limb_col, Vector3(0.16, 0.45, 0.16))
	leg_l.scale = Vector3(1.1, 2.1, 1.1)
	hip_l.add_child(leg_l)

	var leg_r := _load_glb_or_fallback("res://assets/models/limb_segment.glb", limb_col, Vector3(0.16, 0.45, 0.16))
	leg_r.scale = Vector3(1.1, 2.1, 1.1)
	hip_r.add_child(leg_r)

	var arm_r := _load_glb_or_fallback("res://assets/models/limb_segment.glb", limb_col, Vector3(0.13, 0.42, 0.13))
	arm_r.scale = Vector3(0.95, 1.15, 0.95)
	shoulder_r.add_child(arm_r)

	var arm_l := _load_glb_or_fallback("res://assets/models/limb_segment.glb", limb_col, Vector3(0.13, 0.42, 0.13))
	arm_l.scale = Vector3(0.95, 1.15, 0.95)
	shoulder_l.add_child(arm_l)

	if is_enemy:
		torso.add_child(_load_glb_or_fallback("res://assets/models/torso_enemy.glb", Color(0.20, 0.22, 0.26), Vector3(0.5, 0.55, 0.3)))
		head.add_child(_load_glb_or_fallback("res://assets/models/helmet_enemy.glb", Color(0.24, 0.26, 0.32), Vector3(0.32, 0.34, 0.32)))
		var axe := _load_glb_or_fallback("res://assets/models/greataxe_enemy.glb", Color(0.45, 0.48, 0.54), Vector3(0.12, 1.4, 0.12))
		axe.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		weapon_socket_r.add_child(axe)
	else:
		torso.add_child(_load_glb_or_fallback("res://assets/models/torso_knight.glb", Color(0.42, 0.47, 0.55), Vector3(0.45, 0.5, 0.28)))
		head.add_child(_load_glb_or_fallback("res://assets/models/helmet_knight.glb", Color(0.48, 0.53, 0.60), Vector3(0.3, 0.32, 0.3)))
		var sword := _load_glb_or_fallback("res://assets/models/sword_knight.glb", Color(0.72, 0.77, 0.84), Vector3(0.08, 1.0, 0.04))
		weapon_socket_r.add_child(sword)
		var shield := _load_glb_or_fallback("res://assets/models/shield_knight.glb", Color(0.32, 0.23, 0.16), Vector3(0.48, 0.65, 0.08))
		shield.rotation_degrees = Vector3(0.0, -70.0, 0.0)
		weapon_socket_l.add_child(shield)

		# Belt torch with warm Diablo 1 dynamic light
		var torch := _load_glb_or_fallback("res://assets/models/torch_belt.glb", Color(0.85, 0.42, 0.12), Vector3(0.06, 0.4, 0.06))
		belt_socket.add_child(torch)

		torch_flame = MeshInstance3D.new()
		var flame_mesh := BoxMesh.new()
		flame_mesh.size = Vector3(0.11, 0.16, 0.11)
		torch_flame.mesh = flame_mesh
		torch_flame.position = Vector3(0.0, 0.49, 0.0)
		var flame_mat := StandardMaterial3D.new()
		flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flame_mat.albedo_color = Color(1.0, 0.62, 0.18)
		torch_flame.material_override = flame_mat
		belt_socket.add_child(torch_flame)

		torch_light = OmniLight3D.new()
		torch_light.position = Vector3(0.0, 0.65, 0.0)
		torch_light.light_color = Color(1.0, 0.60, 0.26)
		torch_light.light_energy = 2.4
		torch_light.omni_range = 10.5
		torch_light.omni_attenuation = 1.35
		torch_light.shadow_enabled = true
		belt_socket.add_child(torch_light)


func _build_vfx() -> void:
	# 3D Slash trail arc
	slash_arc = MeshInstance3D.new()
	slash_arc.position = Vector3(0.0, 1.15, -0.85)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.35
	torus.rings = 16
	torus.ring_segments = 4
	slash_arc.mesh = torus
	slash_mat = StandardMaterial3D.new()
	slash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	slash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	slash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	slash_mat.albedo_color = Color(0.85, 0.92, 1.0, 0.0)
	slash_arc.material_override = slash_mat
	slash_arc.visible = false
	add_child(slash_arc)

	# Parry gold sparks
	sparks_parry = _make_spark_particles(Color(1.0, 0.86, 0.28), 26, 7.5, 0.09)
	sparks_parry.position = Vector3(0.0, 1.25, -0.65)
	add_child(sparks_parry)

	# Hit crimson/steel sparks
	sparks_hit = _make_spark_particles(Color(0.95, 0.22, 0.18), 18, 5.5, 0.08)
	sparks_hit.position = Vector3(0.0, 1.15, 0.0)
	add_child(sparks_hit)

	# Ground dust burst (Plunge Attack / Heavy slam)
	dust_burst = _make_spark_particles(Color(0.76, 0.82, 0.90), 22, 4.8, 0.16)
	dust_burst.position = Vector3(0.0, 0.15, 0.0)
	add_child(dust_burst)


func _make_spark_particles(col: Color, amount: int, speed: float, box_sz: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.34

	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 1.0, 0.0)
	proc.spread = 155.0
	proc.initial_velocity_min = speed * 0.55
	proc.initial_velocity_max = speed
	proc.gravity = Vector3(0.0, -14.0, 0.0)
	proc.scale_min = 0.6
	proc.scale_max = 1.3
	p.process_material = proc

	var m := BoxMesh.new()
	m.size = Vector3(box_sz, box_sz, box_sz)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	m.material = mat
	p.draw_pass_1 = m
	return p


func _load_glb_or_fallback(path: String, fallback_col: Color, fallback_size: Vector3) -> Node3D:
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			_apply_toon_shader_recursive(inst, fallback_col)
			return inst
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = fallback_size
	mi.mesh = box
	mi.material_override = _make_toon_mat(fallback_col, 0.65, 0.3)
	return mi


func _apply_toon_shader_recursive(node: Node, default_col: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var orig_mat := mi.get_active_material(s)
				var col := default_col
				var rough := 0.7
				var metal := 0.2
				var em_col := Color.BLACK
				var em_en := 0.0
				if orig_mat is BaseMaterial3D:
					var bm := orig_mat as BaseMaterial3D
					col = bm.albedo_color
					rough = bm.roughness
					metal = bm.metallic
					if col.r > 0.85 and col.g > 0.35 and col.b < 0.2:
						em_col = col
						em_en = 2.0
				var smat := _make_toon_mat(col, rough, metal, em_col, em_en)
				mi.set_surface_override_material(s, smat)
	for child in node.get_children():
		_apply_toon_shader_recursive(child, default_col)


func _make_toon_mat(col: Color, rough: float, metal: float, em_col: Color = Color.BLACK, em_en: float = 0.0) -> ShaderMaterial:
	var smat := ShaderMaterial.new()
	smat.shader = _toon_shader
	smat.set_shader_parameter("albedo_color", col)
	smat.set_shader_parameter("roughness_val", rough)
	smat.set_shader_parameter("metallic_val", metal)
	smat.set_shader_parameter("emission_color", Vector3(em_col.r, em_col.g, em_col.b))
	smat.set_shader_parameter("emission_energy", em_en)
	if is_enemy:
		smat.set_shader_parameter("rim_color", Color(0.75, 0.25, 0.22))
		smat.set_shader_parameter("rim_strength", 0.22)
	_materials.append(smat)
	return smat


func _compute_pose_targets() -> void:
	_tgt_pelvis_pos = Vector3(0.0, 0.92, 0.0)
	_tgt_pelvis_rot = Vector3.ZERO
	_tgt_torso_rot = Vector3.ZERO
	_tgt_head_rot = Vector3.ZERO
	_tgt_sh_r_rot = Vector3(-12.0, 0.0, -8.0)
	_tgt_sh_l_rot = Vector3(-14.0, 0.0, 10.0)
	_tgt_hip_l_rot = Vector3.ZERO
	_tgt_hip_r_rot = Vector3.ZERO

	match _current_anim:
		"idle":
			var b := sin(_anim_time * 2.6)
			_tgt_pelvis_pos.y = 0.92 + b * 0.015
			_tgt_torso_rot = Vector3(4.0 + b * 1.5, 0.0, 0.0)
			_tgt_sh_r_rot = Vector3(-18.0 + b * 2.0, -10.0, -12.0)
			_tgt_sh_l_rot = Vector3(-26.0, 18.0, 12.0)
		"walk":
			var s := sin(_anim_time * 8.5)
			_tgt_pelvis_pos.y = 0.92 + absf(s) * 0.03
			_tgt_torso_rot = Vector3(8.0, s * 6.0, 0.0)
			_tgt_hip_l_rot = Vector3(s * 28.0, 0.0, 0.0)
			_tgt_hip_r_rot = Vector3(-s * 28.0, 0.0, 0.0)
			_tgt_sh_r_rot = Vector3(-18.0 - s * 16.0, 0.0, -10.0)
			_tgt_sh_l_rot = Vector3(-22.0 + s * 16.0, 14.0, 10.0)
		"run":
			var s := sin(_anim_time * 13.0)
			_tgt_pelvis_pos.y = 0.88 + absf(s) * 0.06
			_tgt_torso_rot = Vector3(18.0, s * 10.0, 0.0)
			_tgt_hip_l_rot = Vector3(s * 46.0, 0.0, 0.0)
			_tgt_hip_r_rot = Vector3(-s * 46.0, 0.0, 0.0)
			_tgt_sh_r_rot = Vector3(-35.0 - s * 28.0, 0.0, -14.0)
			_tgt_sh_l_rot = Vector3(-30.0 + s * 28.0, 14.0, 14.0)
		"crouch":
			var s := sin(_anim_time * 6.0) * _anim_progress
			_tgt_pelvis_pos.y = 0.64
			_tgt_torso_rot = Vector3(28.0, s * 5.0, 0.0)
			_tgt_head_rot = Vector3(-16.0, 0.0, 0.0)
			_tgt_hip_l_rot = Vector3(-38.0 + s * 22.0, 0.0, 0.0)
			_tgt_hip_r_rot = Vector3(-38.0 - s * 22.0, 0.0, 0.0)
			_tgt_sh_r_rot = Vector3(-34.0, -12.0, -14.0)
			_tgt_sh_l_rot = Vector3(-42.0, 22.0, 10.0)
		"roll":
			_tgt_pelvis_pos.y = 0.56
			_tgt_pelvis_rot = Vector3(clampf(_anim_progress, 0.0, 1.0) * 340.0, 0.0, 0.0)
			_tgt_torso_rot = Vector3(24.0, 0.0, 0.0)
			_tgt_hip_l_rot = Vector3(-48.0, 0.0, 0.0)
			_tgt_hip_r_rot = Vector3(-48.0, 0.0, 0.0)
		"block":
			_tgt_pelvis_pos.y = 0.86
			_tgt_torso_rot = Vector3(10.0, -24.0, 0.0)
			_tgt_sh_l_rot = Vector3(68.0, -45.0, -18.0)
			_tgt_sh_r_rot = Vector3(-28.0, -20.0, -18.0)
			_tgt_hip_l_rot = Vector3(-14.0, 0.0, 0.0)
			_tgt_hip_r_rot = Vector3(14.0, 0.0, 0.0)
		"parry":
			_tgt_pelvis_pos.y = 0.90
			_tgt_torso_rot = Vector3(4.0, 32.0, 0.0)
			_tgt_sh_l_rot = Vector3(88.0, 35.0, 25.0)
			_tgt_sh_r_rot = Vector3(-40.0, -25.0, -20.0)
		"attack_1":
			var p := clampf(_anim_progress, 0.0, 1.0)
			var swing := lerpf(-70.0, 85.0, p)
			_tgt_torso_rot = Vector3(14.0, swing * 0.45, 0.0)
			_tgt_sh_r_rot = Vector3(75.0, swing, -55.0)
			_tgt_sh_l_rot = Vector3(-25.0, 20.0, 20.0)
		"attack_2":
			var p := clampf(_anim_progress, 0.0, 1.0)
			var swing := lerpf(85.0, -75.0, p)
			_tgt_torso_rot = Vector3(16.0, swing * 0.45, 0.0)
			_tgt_sh_r_rot = Vector3(82.0, swing, 45.0)
		"attack_3", "guard_counter", "riposte", "backstab":
			var p := clampf(_anim_progress, 0.0, 1.0)
			_tgt_torso_rot = Vector3(lerpf(-18.0, 32.0, p), lerpf(-25.0, 20.0, p), 0.0)
			_tgt_sh_r_rot = Vector3(lerpf(145.0, 20.0, p), 0.0, -10.0)
			_tgt_hip_l_rot = Vector3(22.0, 0.0, 0.0)
			_tgt_hip_r_rot = Vector3(-28.0, 0.0, 0.0)
		"heavy_charge":
			_tgt_pelvis_pos.y = 0.84
			_tgt_torso_rot = Vector3(-16.0, -48.0, 0.0)
			_tgt_sh_r_rot = Vector3(128.0, -55.0, -32.0)
			_tgt_sh_l_rot = Vector3(38.0, -22.0, 10.0)
		"heavy_release", "dash_attack":
			var p := clampf(_anim_progress, 0.0, 1.0)
			_tgt_torso_rot = Vector3(24.0, lerpf(-40.0, 58.0, p), 0.0)
			_tgt_sh_r_rot = Vector3(88.0, lerpf(-50.0, 95.0, p), -65.0)
			_tgt_hip_l_rot = Vector3(-30.0, 0.0, 0.0)
			_tgt_hip_r_rot = Vector3(30.0, 0.0, 0.0)
		"plunge_fall":
			_tgt_pelvis_pos.y = 0.86
			_tgt_torso_rot = Vector3(28.0, 0.0, 0.0)
			_tgt_sh_r_rot = Vector3(-10.0, 0.0, 0.0)
			_tgt_sh_l_rot = Vector3(55.0, 0.0, 25.0)
			_tgt_hip_l_rot = Vector3(-25.0, 0.0, 0.0)
			_tgt_hip_r_rot = Vector3(18.0, 0.0, 0.0)
		"plunge_land":
			_tgt_pelvis_pos.y = 0.60
			_tgt_torso_rot = Vector3(38.0, 0.0, 0.0)
			_tgt_sh_r_rot = Vector3(35.0, 0.0, -10.0)
			_tgt_hip_l_rot = Vector3(-42.0, 0.0, 0.0)
			_tgt_hip_r_rot = Vector3(32.0, 0.0, 0.0)
		# Dark Souls clear anticipation poses for Enemy Knight (NO arcade flashes!)
		"enemy_windup_cleave":
			_tgt_pelvis_pos.y = 0.86
			_tgt_torso_rot = Vector3(-12.0, -64.0, -10.0)
			_tgt_sh_r_rot = Vector3(72.0, -78.0, -52.0)
			_tgt_sh_l_rot = Vector3(45.0, -35.0, 22.0)
			_tgt_hip_l_rot = Vector3(-18.0, 0.0, 0.0)
			_tgt_hip_r_rot = Vector3(20.0, 0.0, 0.0)
		"enemy_windup_overhead":
			_tgt_pelvis_pos.y = 0.96
			_tgt_torso_rot = Vector3(-26.0, 0.0, 0.0)
			_tgt_head_rot = Vector3(12.0, 0.0, 0.0)
			_tgt_sh_r_rot = Vector3(165.0, -8.0, -18.0)
			_tgt_sh_l_rot = Vector3(145.0, 18.0, 22.0)
		"enemy_swing_cleave":
			var p := clampf(_anim_progress, 0.0, 1.0)
			_tgt_torso_rot = Vector3(22.0, lerpf(-55.0, 72.0, p), 0.0)
			_tgt_sh_r_rot = Vector3(84.0, lerpf(-65.0, 95.0, p), -65.0)
			_tgt_sh_l_rot = Vector3(25.0, 35.0, 20.0)
		"enemy_swing_overhead":
			var p := clampf(_anim_progress, 0.0, 1.0)
			_tgt_pelvis_pos.y = lerpf(0.94, 0.74, p)
			_tgt_torso_rot = Vector3(lerpf(-18.0, 42.0, p), 0.0, 0.0)
			_tgt_sh_r_rot = Vector3(lerpf(160.0, 12.0, p), 0.0, -10.0)
			_tgt_sh_l_rot = Vector3(lerpf(135.0, 15.0, p), 12.0, 12.0)
		"stagger":
			_tgt_pelvis_pos.y = 0.85
			_tgt_torso_rot = Vector3(-28.0, 18.0, 0.0)
			_tgt_head_rot = Vector3(-18.0, 0.0, 0.0)
			_tgt_sh_r_rot = Vector3(15.0, 28.0, -42.0)
			_tgt_sh_l_rot = Vector3(25.0, -25.0, 38.0)
		"posture_broken_kneel":
			var wobble := sin(_anim_time * 9.0) * 3.0
			_tgt_pelvis_pos.y = 0.56
			_tgt_torso_rot = Vector3(36.0, wobble, 0.0)
			_tgt_head_rot = Vector3(24.0, 0.0, 0.0)
			_tgt_sh_r_rot = Vector3(-28.0, 0.0, -25.0)
			_tgt_sh_l_rot = Vector3(-28.0, 0.0, 25.0)
			_tgt_hip_l_rot = Vector3(-55.0, 0.0, 0.0)
			_tgt_hip_r_rot = Vector3(45.0, 0.0, 0.0)
		"death":
			_tgt_pelvis_pos = Vector3(0.0, 0.22, 0.35)
			_tgt_pelvis_rot = Vector3(-86.0, 0.0, 14.0)
			_tgt_sh_r_rot = Vector3(15.0, 0.0, -45.0)
			_tgt_sh_l_rot = Vector3(20.0, 0.0, 40.0)


func _apply_stepped_pose(blend: float) -> void:
	pelvis.position = pelvis.position.lerp(_tgt_pelvis_pos, blend)
	pelvis.rotation_degrees = pelvis.rotation_degrees.lerp(_tgt_pelvis_rot, blend)
	torso.rotation_degrees = torso.rotation_degrees.lerp(_tgt_torso_rot, blend)
	head.rotation_degrees = head.rotation_degrees.lerp(_tgt_head_rot, blend)
	shoulder_r.rotation_degrees = shoulder_r.rotation_degrees.lerp(_tgt_sh_r_rot, blend)
	shoulder_l.rotation_degrees = shoulder_l.rotation_degrees.lerp(_tgt_sh_l_rot, blend)
	hip_l.rotation_degrees = hip_l.rotation_degrees.lerp(_tgt_hip_l_rot, blend)
	hip_r.rotation_degrees = hip_r.rotation_degrees.lerp(_tgt_hip_r_rot, blend)
