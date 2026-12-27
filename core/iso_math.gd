@tool
class_name IsoMath
extends RefCounted
## Изометрия 2:1: клетки в экран и обратно, расстояния, скорость, 8 направлений.

const TILE_W: float = 32.0
const TILE_H: float = 16.0


static func grid_to_iso(gx: float, gy: float) -> Vector2:
	return Vector2((gx - gy) * (TILE_W * 0.5), (gx + gy) * (TILE_H * 0.5))


static func iso_to_grid(pos: Vector2) -> Vector2:
	var half_w := TILE_W * 0.5
	var half_h := TILE_H * 0.5
	var gx := (pos.x / half_w + pos.y / half_h) * 0.5
	var gy := (pos.y / half_h - pos.x / half_w) * 0.5
	return Vector2(gx, gy)


static func iso_distance(a: Vector2, b: Vector2) -> float:
	var d := b - a
	# In 2:1 isometric projection, 1 vertical pixel equals 2 horizontal world units
	return Vector2(d.x, d.y * 2.0).length()


## Скорость по направлению на земле (ввод игрока WASD). Для направления на экране,
## например «от меня к врагу», нужна screen_dir_to_iso_velocity: иначе Y сожмётся дважды.
static func iso_move_velocity(input_dir: Vector2, world_speed: float) -> Vector2:
	if input_dir.length_squared() < 0.0001:
		return Vector2.ZERO
	var n := input_dir.normalized()
	return Vector2(n.x * world_speed, n.y * world_speed * 0.5)


static func iso_dir_normalized(screen_delta: Vector2) -> Vector2:
	if screen_delta.length_squared() < 0.0001:
		return Vector2(0.0, 1.0)
	var world_vec := Vector2(screen_delta.x, screen_delta.y * 2.0).normalized()
	return Vector2(world_vec.x, world_vec.y * 0.5).normalized()


static func screen_dir_to_iso_velocity(screen_delta: Vector2, world_speed: float) -> Vector2:
	if screen_delta.length_squared() < 0.0001:
		return Vector2.ZERO
	var world_dir := Vector2(screen_delta.x, screen_delta.y * 2.0).normalized()
	return Vector2(world_dir.x * world_speed, world_dir.y * world_speed * 0.5)


## Направление вбок (по часовой) от направления на экране, под прямым углом на земле.
static func iso_side(screen_dir: Vector2) -> Vector2:
	return Vector2(-screen_dir.y * 2.0, screen_dir.x * 0.5).normalized()


static func dir_to_8way(dir: Vector2) -> Dictionary:
	# Quantize screen direction into 5 authored tags ("s","se","e","ne","n") + flip_h
	var v := dir
	if v.length_squared() < 0.0001:
		v = Vector2(0.0, 1.0)
	else:
		# Account for 2:1 iso foreshortening when deciding diagonal angles
		v = Vector2(v.x, v.y * 2.0).normalized()

	var ang := atan2(v.y, v.x) # 0 = +X (East), +PI/2 = +Y (South), -PI/2 = -Y (North)
	var deg := rad_to_deg(ang)
	if deg < 0.0:
		deg += 360.0

	# 8 sectors of 45 degrees centered at 0(E), 45(SE), 90(S), 135(SW), 180(W), 225(NW), 270(N), 315(NE)
	var sector := int(floor((deg + 22.5) / 45.0)) % 8
	match sector:
		0:
			return {"name": "e", "flip_h": false, "angle_deg": 0.0}
		1:
			return {"name": "se", "flip_h": false, "angle_deg": 45.0}
		2:
			return {"name": "s", "flip_h": false, "angle_deg": 90.0}
		3:
			return {"name": "se", "flip_h": true, "angle_deg": 135.0}
		4:
			return {"name": "e", "flip_h": true, "angle_deg": 180.0}
		5:
			return {"name": "ne", "flip_h": true, "angle_deg": 225.0}
		6:
			return {"name": "n", "flip_h": false, "angle_deg": 270.0}
		_:
			return {"name": "ne", "flip_h": false, "angle_deg": 315.0}


static func load_canvas_texture(diffuse_path: String, normal_path: String = "") -> CanvasTexture:
	return AssetCache2D.get_canvas_texture(diffuse_path, normal_path)
