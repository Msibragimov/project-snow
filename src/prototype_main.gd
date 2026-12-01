class_name PrototypeMain
extends Node

const RES_HIGH := Vector2i(640, 360)
const RES_LOW := Vector2i(480, 270)
const PLAYER_SPAWN := Vector3(-4.2, 0.0, 4.8)
const ENEMY_SPAWN := Vector3(1.2, 0.0, -4.4)

var _current_res: Vector2i = RES_HIGH
var _viewport_clip: Control
var _sub_viewport: SubViewport
var _display_rect: TextureRect

var _arena: ArenaBuilder
var _camera_rig: PixelCameraRig
var _player: PlayerVessel
var _enemy: EnemyKnight
var _sfx: SfxSynth
var _hud: MinimalHud

var _hit_stop_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_render_pipeline()
	_build_world_and_entities()
	_build_hud()
	_restart_fight()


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
	_sub_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_sub_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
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

	_arena = ArenaBuilder.new()
	_sub_viewport.add_child(_arena)

	_camera_rig = PixelCameraRig.new()
	_sub_viewport.add_child(_camera_rig)

	_player = PlayerVessel.new()
	_player.sfx = _sfx
	_player.camera_rig = _camera_rig
	_sub_viewport.add_child(_player)

	_enemy = EnemyKnight.new()
	_enemy.sfx = _sfx
	_enemy.player_ref = _player
	_sub_viewport.add_child(_enemy)

	_player.hit_stop_requested.connect(_on_hit_stop_requested)
	_player.player_died.connect(_on_player_died)
	_player.combat_activity.connect(func() -> void: _hud.notify_combat_activity(2.6))
	_enemy.boss_engaged.connect(func() -> void: _hud.notify_combat_activity(3.5))
	_enemy.boss_died.connect(_on_boss_died)


func _build_hud() -> void:
	_hud = MinimalHud.new()
	add_child(_hud)
	_hud.set_resolution_label(_current_res.x, _current_res.y)
	_hud.restart_requested.connect(_restart_fight)
	_hud.toggle_resolution_requested.connect(_toggle_resolution)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_pixel_res"):
		_toggle_resolution()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# Hit-stop using real frame time (unscaled)
	if _hit_stop_timer > 0.0:
		_hit_stop_timer -= delta / maxf(Engine.time_scale, 0.001)
		if _hit_stop_timer <= 0.0:
			Engine.time_scale = 1.0

	if not get_tree().paused and _player != null and _camera_rig != null:
		var focus := _player.global_position + Vector3(0.0, 1.0, 0.0)
		if _player.lock_on_target != null and is_instance_valid(_player.lock_on_target):
			focus = focus.lerp(_player.lock_on_target.global_position + Vector3(0.0, 1.0, 0.0), 0.30)
		_camera_rig.update_follow(focus, delta, _current_res.y)
		_arena.update_occlusion_uniforms(_player.global_position, _camera_rig.camera.global_position)

	var screen_rect := _layout_display_rect()
	if _hud != null:
		_hud.update_state(delta, _player, _enemy, _camera_rig.camera, _current_res, screen_rect)


func _layout_display_rect() -> Rect2:
	var win_size := get_viewport().get_visible_rect().size
	var scale_factor := maxf(win_size.x / float(_current_res.x), win_size.y / float(_current_res.y))
	# Slight overscan (+2 viewport texels) hides 1px edge during subpixel compensation
	var tex_size := Vector2(_current_res) * scale_factor
	var base_pos := (win_size - tex_size) * 0.5
	var sub_shift := _camera_rig.subpixel_offset * scale_factor
	_display_rect.position = base_pos + sub_shift
	_display_rect.size = tex_size
	return Rect2(_display_rect.position, _display_rect.size)


func _toggle_resolution() -> void:
	_current_res = RES_LOW if _current_res == RES_HIGH else RES_HIGH
	_sub_viewport.size = _current_res
	if _hud != null:
		_hud.set_resolution_label(_current_res.x, _current_res.y)
	if _player != null and _camera_rig != null:
		_camera_rig.snap_immediately(_player.global_position + Vector3(0.0, 1.0, 0.0), _current_res.y)


func _restart_fight() -> void:
	Engine.time_scale = 1.0
	_hit_stop_timer = 0.0
	_player.reset_vessel(PLAYER_SPAWN)
	_enemy.reset_enemy(ENEMY_SPAWN)
	_camera_rig.snap_immediately(_player.global_position + Vector3(0.0, 1.0, 0.0), _current_res.y)
	_arena.update_occlusion_uniforms(_player.global_position, _camera_rig.camera.global_position)
	_hud.clear_outcome()


func _on_hit_stop_requested(duration: float, shake_amount: float) -> void:
	_hit_stop_timer = maxf(_hit_stop_timer, duration)
	Engine.time_scale = 0.05
	if _camera_rig != null and shake_amount > 0.0:
		_camera_rig.add_shake(shake_amount, 0.14)


func _on_boss_died() -> void:
	_hud.show_outcome(true)


func _on_player_died() -> void:
	_hud.show_outcome(false)
