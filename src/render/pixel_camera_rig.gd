class_name PixelCameraRig
extends Node3D

@export var ortho_size: float = 13.5
@export var follow_speed: float = 8.5
@export var cam_distance: float = 28.0

var camera: Camera3D
var outline_quad: MeshInstance3D

var _raw_target: Vector3 = Vector3.ZERO
var _shake_amount: float = 0.0
var _shake_timer: float = 0.0
var _rng := RandomNumberGenerator.new()
var subpixel_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	_rng.randomize()
	camera = Camera3D.new()
	camera.name = "IsoPixelCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = ortho_size
	camera.near = 0.5
	camera.far = 120.0
	camera.rotation_degrees = Vector3(-35.264, 45.0, 0.0)
	add_child(camera)

	# Fullscreen depth/normal outline post-process quad
	outline_quad = MeshInstance3D.new()
	outline_quad.name = "OutlineQuad"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	outline_quad.mesh = quad
	outline_quad.extra_cull_margin = 16384.0
	var shader := load("res://assets/shaders/pixel_outline.gdshader") as Shader
	if shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		outline_quad.material_override = mat
	camera.add_child(outline_quad)


func snap_immediately(target_pos: Vector3, viewport_height: int) -> void:
	_raw_target = target_pos
	_update_snapped_transform(viewport_height)


func add_shake(amount: float, duration: float = 0.14) -> void:
	_shake_amount = maxf(_shake_amount, amount)
	_shake_timer = maxf(_shake_timer, duration)


func update_follow(target_pos: Vector3, delta: float, viewport_height: int) -> void:
	_raw_target = _raw_target.lerp(target_pos, clampf(follow_speed * delta, 0.0, 1.0))

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		if _shake_timer <= 0.0:
			_shake_amount = 0.0

	_update_snapped_transform(viewport_height)


func _update_snapped_transform(viewport_height: int) -> void:
	var shake_vec := Vector3.ZERO
	if _shake_amount > 0.001:
		shake_vec = Vector3(
			_rng.randf_range(-_shake_amount, _shake_amount),
			_rng.randf_range(-_shake_amount * 0.6, _shake_amount * 0.6),
			_rng.randf_range(-_shake_amount, _shake_amount)
		)

	var look_focus := _raw_target + shake_vec
	var cam_back := camera.global_transform.basis.z
	var raw_cam_pos := look_focus + cam_back * cam_distance

	var vh := maxi(viewport_height, 1)
	var texel_size := ortho_size / float(vh)
	var right_axis := camera.global_transform.basis.x
	var up_axis := camera.global_transform.basis.y

	var proj_x := raw_cam_pos.dot(right_axis)
	var proj_y := raw_cam_pos.dot(up_axis)
	var proj_z := raw_cam_pos.dot(cam_back)

	var snapped_x := roundf(proj_x / texel_size) * texel_size
	var snapped_y := roundf(proj_y / texel_size) * texel_size

	var snapped_pos := right_axis * snapped_x + up_axis * snapped_y + cam_back * proj_z
	camera.global_position = snapped_pos

	# Subpixel remainder in viewport pixels [-0.5, 0.5] to compensate snap
	var rem_x := (proj_x - snapped_x) / texel_size
	var rem_y := (proj_y - snapped_y) / texel_size
	subpixel_offset = Vector2(-rem_x, rem_y)


func get_iso_forward_xz() -> Vector3:
	var fwd := -camera.global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized()


func get_iso_right_xz() -> Vector3:
	var right := camera.global_transform.basis.x
	right.y = 0.0
	return right.normalized()
