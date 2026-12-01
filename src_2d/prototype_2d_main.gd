class_name Prototype2DMain
extends Node

const RES_HIGH := Vector2i(480, 270)
const RES_LOW := Vector2i(320, 180)

var _current_res: Vector2i = RES_HIGH
var _viewport_clip: Control
var _sub_viewport: SubViewport
var _display_rect: TextureRect

var _arena: Arena2D
var _camera: Camera2D
var _player: Player2D
var _enemy: EnemyKnight2D
var _sfx: SfxSynth
var _hud: Hud2D

var _raw_cam_pos: Vector2 = Vector2.ZERO
var _subpixel_offset: Vector2 = Vector2.ZERO
var _shake_amount: float = 0.0
var _shake_timer: float = 0.0
var _hit_stop_timer: float = 0.0
var _rng := RandomNumberGenerator.new()

var _screenshot_path: String = ""
var _screenshot_frames: int = 0


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_parse_cli_args()
	_build_render_pipeline()
	_build_world_and_entities()
	_build_hud()
	_restart_fight()


func _parse_cli_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_screenshot_path = arg.substr("--screenshot=".length())


func _build_render_pipeline() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.025, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_viewport_clip = Control.new()
	_viewport_clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	_viewport_clip.clip_contents = true
	_viewport_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_viewport_clip)

	_sub_viewport = SubViewport.new()
	_sub_viewport.size = _current_res
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sub_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_sub_viewport.snap_2d_transforms_to_pixel = true
	_sub_viewport.snap_2d_vertices_to_pixel = true
	_sub_viewport.physics_object_picking = false
	_viewport_clip.add_child(_sub_viewport)

	_display_rect = TextureRect.new()
	_display_rect.texture = _sub_viewport.get_texture()
	_display_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_display_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_display_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_clip.add_child(_display_rect)


func _build_world_and_entities() -> void:
	_sfx = SfxSynth.new()
	add_child(_sfx)

	_arena = Arena2D.new()
	_sub_viewport.add_child(_arena)

	_camera = Camera2D.new()
	_camera.name = "IsoPixelCamera2D"
	_camera.enabled = true
	_camera.ignore_rotation = true
	_sub_viewport.add_child(_camera)

	_player = Player2D.new()
	_player.sfx = _sfx
	_arena.y_sort_root.add_child(_player)

	_enemy = EnemyKnight2D.new()
	_enemy.sfx = _sfx
	_enemy.player_ref = _player
	_arena.y_sort_root.add_child(_enemy)

	_player.hit_stop_requested.connect(_on_hit_stop_requested)
	_player.player_died.connect(_on_player_died)
	_player.combat_activity.connect(func() -> void: _hud.notify_combat_activity(3.0))
	_player.weapon_changed.connect(func(w: WeaponDb2D.WeaponDef) -> void:
		if _hud != null:
			_hud.set_weapon_info(w)
	)
	_enemy.boss_engaged.connect(func() -> void: _hud.notify_combat_activity(3.5))
	_enemy.boss_died.connect(_on_boss_died)


func _build_hud() -> void:
	_hud = Hud2D.new()
	add_child(_hud)
	_hud.set_resolution_label(_current_res.x, _current_res.y)
	_hud.set_weapon_info(_player.current_weapon)
	_hud.restart_requested.connect(_restart_fight)
	_hud.toggle_resolution_requested.connect(_toggle_resolution)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_pixel_res"):
		_toggle_resolution()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _hit_stop_timer > 0.0:
		_hit_stop_timer -= delta / maxf(Engine.time_scale, 0.001)
		if _hit_stop_timer <= 0.0:
			Engine.time_scale = 1.0

	var screen_rect := _layout_display_rect()

	if not get_tree().paused and _player != null and _camera != null:
		# Update mouse aim position in 2D world coordinates
		var win_mouse := get_viewport().get_mouse_position()
		var vp_mouse := Vector2(
			((win_mouse.x - screen_rect.position.x) / maxf(screen_rect.size.x, 1.0)) * float(_current_res.x),
			((win_mouse.y - screen_rect.position.y) / maxf(screen_rect.size.y, 1.0)) * float(_current_res.y)
		)
		_player.aim_screen_pos = _camera.get_canvas_transform().affine_inverse() * vp_mouse

		var focus := _player.global_position + Vector2(0.0, -14.0)
		if _player.lock_on_target != null and is_instance_valid(_player.lock_on_target):
			focus = focus.lerp(_player.lock_on_target.global_position + Vector2(0.0, -14.0), 0.32)
		elif _screenshot_path != "" and _enemy != null:
			focus = focus.lerp(_enemy.global_position + Vector2(0.0, -14.0), 0.45)

		_update_camera_snapped(focus, delta)

	if _hud != null:
		_hud.update_state(delta, _player, _enemy, _camera, _current_res, screen_rect)

	if _screenshot_path != "":
		_screenshot_frames += 1
		if _screenshot_frames >= 24:
			var img := get_viewport().get_texture().get_image()
			img.save_png(_screenshot_path)
			_screenshot_path = ""
			get_tree().quit()


func _update_camera_snapped(target_pos: Vector2, delta: float) -> void:
	_raw_cam_pos = _raw_cam_pos.lerp(target_pos, clampf(delta * 9.0, 0.0, 1.0))

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		if _shake_timer <= 0.0:
			_shake_amount = 0.0

	var shake_vec := Vector2.ZERO
	if _shake_amount > 0.01:
		shake_vec = Vector2(
			_rng.randf_range(-_shake_amount, _shake_amount),
			_rng.randf_range(-_shake_amount, _shake_amount)
		)

	var desired := _raw_cam_pos + shake_vec
	var snapped := desired.round()
	_camera.global_position = snapped
	_subpixel_offset = snapped - desired


func _layout_display_rect() -> Rect2:
	var win_size := get_viewport().get_visible_rect().size
	var scale_factor := maxf(win_size.x / float(_current_res.x), win_size.y / float(_current_res.y))
	var tex_size := Vector2(_current_res) * scale_factor
	var base_pos := (win_size - tex_size) * 0.5
	_display_rect.position = base_pos + _subpixel_offset * scale_factor
	_display_rect.size = tex_size
	return Rect2(_display_rect.position, _display_rect.size)


func _toggle_resolution() -> void:
	_current_res = RES_LOW if _current_res == RES_HIGH else RES_HIGH
	_sub_viewport.size = _current_res
	if _hud != null:
		_hud.set_resolution_label(_current_res.x, _current_res.y)


func _restart_fight() -> void:
	Engine.time_scale = 1.0
	_hit_stop_timer = 0.0
	var p_spawn := IsoMath.grid_to_iso(-3.2, 2.4).round()
	var e_spawn := IsoMath.grid_to_iso(2.8, -2.2).round()
	_player.reset_vessel(p_spawn)
	_enemy.reset_enemy(e_spawn)
	_raw_cam_pos = p_spawn + Vector2(0.0, -14.0)
	_camera.global_position = _raw_cam_pos.round()
	_subpixel_offset = Vector2.ZERO
	_hud.clear_outcome()


func _on_hit_stop_requested(duration: float, shake_amount: float) -> void:
	_hit_stop_timer = maxf(_hit_stop_timer, duration)
	Engine.time_scale = 0.05
	_shake_amount = maxf(_shake_amount, shake_amount)
	_shake_timer = maxf(_shake_timer, 0.14)


func _on_boss_died() -> void:
	_hud.show_outcome(true)


func _on_player_died() -> void:
	_hud.show_outcome(false)
