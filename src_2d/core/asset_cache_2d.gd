@tool
class_name AssetCache2D
extends RefCounted

const SPRITE_DIR := "res://assets/sprites_2d/"

static var _canvas_textures: Dictionary = {}
static var _json_meta: Dictionary = {}
static var _textures: Dictionary = {}


static func get_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _textures.has(path):
		var cached: Variant = _textures[path]
		if cached is Texture2D:
			return cached as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	if tex != null:
		_textures[path] = tex
	return tex


static func get_canvas_texture(diffuse_path: String, normal_path: String = "") -> CanvasTexture:
	var key := diffuse_path + "|" + normal_path
	if _canvas_textures.has(key):
		var cached: Variant = _canvas_textures[key]
		if cached is CanvasTexture:
			return cached as CanvasTexture
	var ctex := CanvasTexture.new()
	ctex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var diff := get_texture(diffuse_path)
	if diff != null:
		ctex.diffuse_texture = diff
	if normal_path != "":
		var norm := get_texture(normal_path)
		if norm != null:
			ctex.normal_texture = norm
	_canvas_textures[key] = ctex
	return ctex


static func get_sprite_meta(asset_name: String) -> Dictionary:
	if _json_meta.has(asset_name):
		return _json_meta[asset_name] as Dictionary
	var path := asset_name if asset_name.begins_with("res://") else (SPRITE_DIR + asset_name + ".json")
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY:
		_json_meta[asset_name] = parsed
		return parsed as Dictionary
	return {}


static func get_tag_region(asset_name: String, tag_name: String, local_offset: int = 0) -> Rect2:
	var meta := get_sprite_meta(asset_name)
	if meta.is_empty():
		return Rect2(0, 0, 16, 16)
	var tags: Dictionary = meta.get("tags", {})
	var f_idx := 0
	if tags.has(tag_name):
		var t: Dictionary = tags[tag_name]
		var f_from := int(t["from"])
		var f_to := int(t["to"])
		var count := maxi(1, f_to - f_from + 1)
		f_idx = f_from + posmod(maxi(0, local_offset), count)
	var fw := int(meta.get("frame_w", 16))
	var fh := int(meta.get("frame_h", 16))
	var cols := maxi(1, int(meta.get("cols", 17)))
	return Rect2((f_idx % cols) * fw, (f_idx / cols) * fh, fw, fh)


static func clear_cache() -> void:
	_canvas_textures.clear()
	_json_meta.clear()
	_textures.clear()
