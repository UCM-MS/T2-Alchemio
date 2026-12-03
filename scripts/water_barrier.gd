extends Node2D

const HEX_RINGS := 3
# Each of the six lattice directions contributes one facet per ring.
const EDGE_COUNT := 6 * HEX_RINGS
const EXPANSION_TIME := 0.48
const FADE_TIME := 0.24
const START_RADIUS := 15.0
const OUTLINE := Color("ef9bff")
const GLOW := Color("b246f4")
const WAVE_SOUND_PATH := "res://assets/water_barrier.wav"
static var wave_sound: AudioStreamWAV

var max_radius := 250.0
var radius := START_RADIUS
var elapsed := 0.0
var opacity := 1.0
var hit_ids: Dictionary[int, bool] = {}
var rim := _polygon(EDGE_COUNT, 1.0)
var rim_stroke := PackedVector2Array()
var cells: Array[PackedVector2Array] = []
var cell_strokes: Array[PackedVector2Array] = []


func _ready() -> void:
	_play_wave_sound()
	rim_stroke = _closed(rim)
	var hex_radius := 1.0 / (sqrt(3.0) * (HEX_RINGS + 0.5))
	var hexagon := _polygon(6, hex_radius)
	for row in range(-HEX_RINGS - 1, HEX_RINGS + 2):
		for column in range(-HEX_RINGS - 1, HEX_RINGS + 2):
			var center := Vector2(sqrt(3.0) * (column + row * 0.5), 1.5 * row) * hex_radius
			var tile := PackedVector2Array()
			for corner in hexagon:
				tile.append(center + corner)
			for clipped: PackedVector2Array in Geometry2D.intersect_polygons(tile, rim):
				cells.append(clipped)
				cell_strokes.append(_closed(clipped))


func _play_wave_sound() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if wave_sound == null:
		if FileAccess.file_exists(WAVE_SOUND_PATH):
			wave_sound = AudioStreamWAV.load_from_file(WAVE_SOUND_PATH)
		elif ResourceLoader.exists(WAVE_SOUND_PATH, "AudioStreamWAV"):
			wave_sound = load(WAVE_SOUND_PATH)
	if wave_sound != null:
		var player := AudioStreamPlayer2D.new()
		player.stream = wave_sound
		player.volume_db = -4.0
		add_child(player)
		player.play()


func advance(delta: float) -> bool:
	elapsed += delta
	var expansion := clampf(elapsed / EXPANSION_TIME, 0.0, 1.0)
	radius = lerpf(START_RADIUS, max_radius, ease(expansion, 0.72))
	opacity = 1.0 - clampf((elapsed - EXPANSION_TIME) / FADE_TIME, 0.0, 1.0)
	queue_redraw()
	return opacity > 0.0


func reaches(target: Node2D) -> bool:
	var id := target.get_instance_id()
	var offset := (target.position - position) / radius
	if hit_ids.has(id) or offset.length_squared() > 1.0 or not Geometry2D.is_point_in_polygon(offset, rim):
		return false
	hit_ids[id] = true
	return true


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * radius)
	for index in cells.size():
		var fill_alpha := 0.065 + 0.026 * (index % 4)
		draw_colored_polygon(cells[index], Color(GLOW, fill_alpha * opacity))
		draw_polyline(cell_strokes[index], Color(OUTLINE, 0.28 * opacity), 1.1 / radius, true)
	var rim_width := clampf(radius / 86.0, 0.35, 1.0) / radius
	draw_polyline(rim_stroke, Color(GLOW, 0.18 * opacity), 13.0 * rim_width, true)
	draw_polyline(rim_stroke, Color(GLOW, 0.60 * opacity), 6.0 * rim_width, true)
	draw_polyline(rim_stroke, Color(OUTLINE, 0.95 * opacity), 2.4 * rim_width, true)


func _polygon(sides: int, polygon_radius: float) -> PackedVector2Array:
	var vertices := PackedVector2Array()
	for index in sides:
		var angle := -PI / 2.0 + TAU * index / sides
		vertices.append(Vector2.from_angle(angle) * polygon_radius)
	return vertices


func _closed(vertices: PackedVector2Array) -> PackedVector2Array:
	var stroke := vertices.duplicate()
	stroke.append(vertices[0])
	return stroke
