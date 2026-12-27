class_name HudWidgets2D
extends RefCounted

## Reusable pixel-art HUD widgets and shared panel styles for Project Snow.


class CoreBadgeControl extends Control:
	var tex: Texture2D
	var region: Rect2 = Rect2(0, 0, 16, 16)
	var ratio: float = 1.0
	var gold: float = 0.0
	var pulse_time: float = 0.0
	var is_focus_ult_core: bool = false
	var ready_tint: Color = Color(1.0, 0.86, 0.42, 1.0)

	func _init(p_tex: Texture2D, p_region: Rect2) -> void:
		tex = p_tex
		region = p_region
		custom_minimum_size = Vector2(22.0, 22.0)
		size = Vector2(22.0, 22.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.05, 0.055, 0.08, 0.94), true)

		var border_col := Color(0.32, 0.34, 0.42, 0.95)
		if gold > 0.1:
			var g_pulse := 0.82 + 0.18 * sin(pulse_time * 6.0)
			border_col = Color(0.98, 0.80, 0.28, g_pulse)
		elif is_focus_ult_core and ratio >= 0.995:
			var pulse := 0.65 + 0.35 * sin(pulse_time * 9.0)
			border_col = Color(ready_tint.r, ready_tint.g, ready_tint.b, pulse)
		elif not is_focus_ult_core and ratio < 0.20:
			var blink := 0.55 + 0.45 * sin(pulse_time * 8.0)
			border_col = Color(0.92, 0.22, 0.22, blink)
		draw_rect(r, border_col, false, 1.0)

		if tex == null:
			return
		var icon_rect := Rect2(3.0, 3.0, 16.0, 16.0)
		draw_texture_rect_region(tex, icon_rect, region, Color(0.30, 0.32, 0.38, 0.42))

		var cl := clampf(ratio, 0.0, 1.0)
		if cl > 0.01:
			var fill_h := roundf(16.0 * cl)
			var y_off := 16.0 - fill_h
			var dst := Rect2(3.0, 3.0 + y_off, 16.0, fill_h)
			var src := Rect2(region.position.x, region.position.y + y_off, 16.0, fill_h)
			var tint := Color.WHITE
			if is_focus_ult_core and cl >= 0.995:
				tint = ready_tint
			elif gold > 0.1:
				tint = Color(1.0, 0.90, 0.48, 1.0)
			draw_texture_rect_region(tex, dst, src, tint)


class DodgePipControl extends Control:
	var fill_ratio: float = 1.0
	var is_poisoned: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(24.0, 11.0)
		size = Vector2(24.0, 11.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var skew := 4.0
		var bg_pts := PackedVector2Array([
			Vector2(skew, 0.0),
			Vector2(w, 0.0),
			Vector2(w - skew, h),
			Vector2(0.0, h),
		])
		draw_colored_polygon(bg_pts, Color(0.05, 0.055, 0.08, 0.94))

		var cl := clampf(fill_ratio, 0.0, 1.0)
		var ready := cl >= 0.999
		if cl > 0.02:
			var fw := (w - 4.0) * cl
			var f_pts := PackedVector2Array([
				Vector2(skew + 1.0, 2.0),
				Vector2(skew + 1.0 + fw, 2.0),
				Vector2(2.0 + fw, h - 2.0),
				Vector2(2.0, h - 2.0),
			])
			var fill_col := Color(0.68, 0.94, 1.0, 0.96) if ready else Color(0.32, 0.56, 0.72, 0.75)
			if is_poisoned and not ready:
				fill_col = Color(0.46, 0.74, 0.46, 0.78)
			draw_colored_polygon(f_pts, fill_col)

		var border_col := Color(0.86, 0.96, 1.0, 0.95) if ready else Color(0.30, 0.34, 0.42, 0.90)
		var loop_pts := PackedVector2Array([
			Vector2(skew, 0.0),
			Vector2(w, 0.0),
			Vector2(w - skew, h),
			Vector2(0.0, h),
			Vector2(skew, 0.0),
		])
		draw_polyline(loop_pts, border_col, 1.0, false)


class SekiroLockReticleControl extends Control:
	var pulse_time: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(26.0, 26.0)
		size = Vector2(26.0, 26.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var breathe := 1.0 + 0.08 * sin(pulse_time * 7.5)
		var r_out := 9.0 * breathe
		var r_in := 4.5 * breathe
		var outer := PackedVector2Array([
			c + Vector2(0.0, -r_out),
			c + Vector2(r_out, 0.0),
			c + Vector2(0.0, r_out),
			c + Vector2(-r_out, 0.0),
			c + Vector2(0.0, -r_out),
		])
		draw_polyline(outer, Color(0.04, 0.04, 0.06, 0.85), 2.8, false)
		draw_polyline(outer, Color(1.0, 0.90, 0.54, 0.96), 1.4, false)

		var inner := PackedVector2Array([
			c + Vector2(0.0, -r_in),
			c + Vector2(r_in, 0.0),
			c + Vector2(0.0, r_in),
			c + Vector2(-r_in, 0.0),
			c + Vector2(0.0, -r_in),
		])
		draw_polyline(inner, Color(1.0, 0.98, 0.92, 0.90), 1.0, false)
		draw_rect(Rect2(c - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), Color(1.0, 0.94, 0.68, 1.0), true)


class HudSlotControl extends Control:
	var frame_tex: Texture2D
	var frame_region: Rect2 = Rect2(0, 0, 64, 64)
	var icon_tex: Texture2D
	var icon_region: Rect2 = Rect2(0, 0, 16, 16)
	var icon_size: float = 24.0
	var icon_tint: Color = Color.WHITE
	var frame_tint: Color = Color.WHITE
	var overlay_glow: Color = Color(0, 0, 0, 0)

	func _init(p_size: Vector2, p_icon_size: float) -> void:
		custom_minimum_size = p_size
		size = p_size
		icon_size = p_icon_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		if frame_tex != null:
			draw_texture_rect_region(frame_tex, Rect2(Vector2.ZERO, size), frame_region, frame_tint)
		if overlay_glow.a > 0.01:
			draw_rect(Rect2(Vector2(6, 6), size - Vector2(12, 12)), overlay_glow, true)
		if icon_tex != null:
			var off := ((size - Vector2(icon_size, icon_size)) * 0.5).round()
			draw_texture_rect_region(icon_tex, Rect2(off, Vector2(icon_size, icon_size)), icon_region, icon_tint)


class IconSpriteControl extends Control:
	var tex: Texture2D
	var region: Rect2 = Rect2(0, 0, 16, 16)
	var icon_tint: Color = Color.WHITE

	func _init(p_tex: Texture2D, p_region: Rect2, p_size: float = 16.0) -> void:
		tex = p_tex
		region = p_region
		custom_minimum_size = Vector2(p_size, p_size)
		size = Vector2(p_size, p_size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		if tex != null:
			draw_texture_rect_region(tex, Rect2(Vector2.ZERO, size), region, icon_tint)


static func make_dark_panel_style(
	border_col: Color = Color(0.36, 0.32, 0.24, 0.90),
	bg_col: Color = Color(0.06, 0.065, 0.09, 0.96)
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_content_margin_all(10)
	return sb
