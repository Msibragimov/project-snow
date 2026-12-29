class_name SandboxLevel2D
extends Arena2D
## Пустая площадка для механик. Герой, враги, пол и блоки-укрытия — обычные узлы
## в sandbox/sandbox_level.tscn: двигай, копируй и удаляй их прямо в сцене.

@onready var _floor: SandboxFloor2D = $Ground/Floor
@onready var _ice: SandboxIce2D = $Ground/Ice

var _blocked_cells: Array[Vector2i] = []


func _ready() -> void:
	super()
	for node in y_sort_root.get_children():
		if node is SandboxBlock2D:
			_blocked_cells.append((node as SandboxBlock2D).grid_cell())
	_build_walls()


func is_walkable_world(world_pos: Vector2) -> bool:
	if astral_zone != null and super(world_pos):
		return true
	var g := IsoMath.iso_to_grid(world_pos)
	if maxf(absf(g.x), absf(g.y)) > float(_floor.half_size):
		return false
	return not _blocked_cells.has(Vector2i(roundi(g.x), roundi(g.y)))


func is_in_ice_water(world_pos: Vector2) -> bool:
	return _ice.contains(world_pos)


## Площадка из Markers/Zones: пустая, укрытия, коридор, ледяная вода.
func zone_position(zone_name: String) -> Vector2:
	return (get_node("Markers/Zones/" + zone_name) as Marker2D).global_position


## Невидимые стенки по краю пола.
func _build_walls() -> void:
	var body := StaticBody2D.new()
	body.name = "Walls"
	var c := _floor.corners()
	for i in 4:
		var seg := SegmentShape2D.new()
		seg.a = c[i]
		seg.b = c[(i + 1) % 4]
		var shape := CollisionShape2D.new()
		shape.shape = seg
		body.add_child(shape)
	add_child(body)
