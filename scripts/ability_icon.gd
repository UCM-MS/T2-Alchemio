extends Control

const UI = preload("res://scripts/workspace_ui.gd")
const ART_PATHS := {
	"hydrogen": "res://assets/hook_ability.png",
	"hydrogen_peroxide": "res://assets/water_pulse.png",
	"oxygen": "res://UI_Concepts/Blink_Ability.png",
	"methane": "res://UI_Concepts/Dash_Ability.png",
}
const COLORS := {
	"hydrogen": Color("c188ff"), "carbon_monoxide": Color("d699fa"),
	"oxygen": Color("58d8ff"), "ethanol": Color("7af1c6"), "water": Color("82ebdb"),
	"hydrogen_peroxide": Color("ef9bff"),
	"carbon_dioxide": Color("ffbe70"), "methane": Color("ffc477"),
	"methanol": Color("68edd2"), "formic_acid": Color("f49de9"), "acetic_acid": Color("ff968d"),
}
static var art_cache := {}
var module_id := ""
var locked := false
var seconds := 0.0
var remaining_fraction := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(70, 70)
	resized.connect(queue_redraw)

func update_display(id: String, remaining := 0.0, duration := 1.0, is_locked := false) -> void:
	var fraction := clampf(remaining / maxf(duration, 0.001), 0.0, 1.0)
	if id == module_id and remaining == seconds and fraction == remaining_fraction and locked == is_locked:
		return
	module_id = id
	seconds = remaining
	remaining_fraction = fraction
	locked = is_locked
	queue_redraw()

static func _module_art(id: String) -> Texture2D:
	var path: String = ART_PATHS.get(id, "")
	if path.is_empty():
		return null
	if not art_cache.has(id):
		var texture: Texture2D
		if FileAccess.file_exists(path):
			# Source checkouts can run before the editor imports new artwork.
			var source := Image.new()
			if source.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
				texture = ImageTexture.create_from_image(source)
		elif ResourceLoader.exists(path, "Texture2D"):
			texture = ResourceLoader.load(path, "Texture2D") as Texture2D
		art_cache[id] = texture
	return art_cache[id]

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 2.0
	if radius <= 0.0:
		return
	var accent: Color = COLORS.get(module_id, UI.EDGE)
	draw_circle(center, radius, accent.darkened(0.82), true, -1.0, true)
	var art := _module_art(module_id)
	if art:
		var vertices := PackedVector2Array()
		var uv := PackedVector2Array()
		for i in 64:
			var point := Vector2.from_angle(TAU * i / 64.0)
			vertices.append(center + point * (radius - 1.0))
			uv.append(Vector2.ONE * 0.5 + point * 0.48)
		draw_polygon(vertices, PackedColorArray([Color.WHITE]), uv, art)
	else:
		draw_set_transform(center, 0.0, Vector2.ONE * radius / 32.0)
		_draw_symbol(accent)
		draw_set_transform(Vector2.ZERO)
	if locked:
		draw_circle(center, radius, Color(0.02, 0.05, 0.09, 0.76), true, -1.0, true)
		var lock_color := Color("e1e9f4")
		draw_arc(center + Vector2(0, -2), 5, PI, TAU, 16, lock_color, 2, true)
		draw_rect(Rect2(center + Vector2(-7, -2), Vector2(14, 11)), lock_color)
	elif remaining_fraction > 0.0:
		var shade := Color(0.025, 0.045, 0.085, 0.72)
		if remaining_fraction >= 0.999:
			draw_circle(center, radius, shade, true, -1.0, true)
		else:
			var points := PackedVector2Array([center])
			var segments := maxi(2, ceili(64 * remaining_fraction))
			for i in range(segments + 1):
				var angle := -PI / 2.0 - TAU * remaining_fraction * i / segments
				points.append(center + Vector2.from_angle(angle) * radius)
			draw_colored_polygon(points, shade)
		var label := "%.1f" % seconds
		var extents := UI.FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 21)
		draw_string_outline(UI.FONT, center + Vector2(-extents.x / 2, 7), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, 5, Color("101b2c"))
		draw_string(UI.FONT, center + Vector2(-extents.x / 2, 7), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color.WHITE)
	draw_arc(center, radius, 0.0, TAU, 64, UI.EDGE if locked else accent, 2.0, true)

func _draw_symbol(color: Color) -> void:
	match module_id:
		"":
			draw_line(Vector2(-9, 0), Vector2(9, 0), color, 3.0, true)
		"oxygen":
			_arrow(Vector2(-9, 0), Vector2(19, 0), color)
			draw_line(Vector2(-22, -9), Vector2(-5, -9), color, 2.2, true)
			draw_line(Vector2(-18, 9), Vector2(-5, 9), color, 2.2, true)
		"ethanol":
			_stroke([Vector2(0,-21), Vector2(17,-13), Vector2(14,9), Vector2(0,21), Vector2(-14,9), Vector2(-17,-13), Vector2(0,-21)], color)
			_arrow(Vector2(-8, -1), Vector2(9, -1), color)
		"hydrogen_peroxide", "carbon_dioxide":
			var radius := 14.0 if module_id == "hydrogen_peroxide" else 20.0
			draw_circle(Vector2.ZERO, 4, color, true, -1.0, true)
			draw_arc(Vector2.ZERO, radius, 0, TAU, 32, color, 2.6, true)
			for i in 4:
				var direction := Vector2.from_angle(i * PI / 2.0)
				draw_line(direction * (radius + 2), direction * (radius + 7), color, 2.0, true)
		"water":
			for bubble: Vector3 in [Vector3(-10, 7, 10), Vector3(9, -8, 12), Vector3(12, 14, 5)]:
				var center := Vector2(bubble.x, bubble.y)
				draw_circle(center, bubble.z, Color(color, 0.18), true, -1.0, true)
				draw_arc(center, bubble.z, 0.0, TAU, 28, color, 2.0, true)
				draw_circle(center - Vector2.ONE * bubble.z * 0.3, 1.7, Color.WHITE, true, -1.0, true)
		"methane":
			_arrow(Vector2(-13, 13), Vector2(5,-11), color)
			_arrow(Vector2(0, 15), Vector2(18,-9), color)
		"methanol":
			for i in 3:
				var direction := Vector2.from_angle(-PI / 2 + i * TAU / 3)
				_arrow(direction * 23, direction * 7, color)
		"carbon_monoxide":
			draw_arc(Vector2(6, -2), 13, -PI / 2, PI, 24, color, 3.5, true)
			draw_line(Vector2(-20, 17), Vector2(-6, 9), color, 3.0, true)
		"formic_acid":
			draw_arc(Vector2.ZERO, 15, -PI / 2, PI, 24, color, 3, true)
			_arrow(Vector2(-15, 8), Vector2(-15,-4), color)
			draw_circle(Vector2.ZERO, 3, color, true, -1.0, true)
		"acetic_acid":
			_arrow(Vector2(17, 0), Vector2(-12, 0), color)
			draw_line(Vector2(18,-10), Vector2(18,10), color, 3.5, true)
			draw_line(Vector2(24,-7), Vector2(24,7), color, 2.5, true)

func _arrow(start: Vector2, end: Vector2, color: Color) -> void:
	var heading := start.direction_to(end)
	var flank := heading.orthogonal() * 5.0
	draw_line(start, end, color, 3.0, true)
	_stroke([end - heading * 8 + flank, end, end - heading * 8 - flank], color)

func _stroke(points: PackedVector2Array, color: Color) -> void:
	draw_polyline(points, color, 2.8, true)
