extends Control

const UI = preload("res://scripts/workspace_ui.gd")
var rounds: Array[Dictionary] = []
var selected := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func update_ammo(atoms: Array[Dictionary], index: int) -> void:
	rounds = atoms
	selected = index
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	draw_style_box(UI.box(UI.PANEL, UI.EDGE, 29, 0, 2), Rect2(center - Vector2(32, 99), Vector2(64, 198)))
	draw_circle(center, 43.0, UI.CANVAS, true, -1.0, true)
	draw_arc(center, 43.0, 0.0, TAU, 48, UI.TEAL, 2.0, true)
	if rounds.is_empty():
		_symbol(center, "–", UI.MUTED, 22)
		return
	if rounds.size() >= 3:
		_draw_round(posmod(selected - 1, rounds.size()), center - Vector2(0, 67), 17.0, false)
	if rounds.size() >= 2:
		_draw_round(posmod(selected + 1, rounds.size()), center + Vector2(0, 67), 17.0, false)
	_draw_round(selected, center, 26.0, true)

func _draw_round(index: int, center: Vector2, radius: float, is_selected: bool) -> void:
	var symbol: String = rounds[index].element
	var color := UI.tint(symbol)
	if not is_selected:
		color = color.darkened(0.25)
	draw_circle(center, radius, UI.pigment(symbol), true, -1.0, true)
	draw_arc(center, radius, 0.0, TAU, 40, color, 1.7, true)
	_symbol(center, symbol, color, 22 if is_selected else 15)

func _symbol(center: Vector2, value: String, color: Color, points: int) -> void:
	var width := UI.FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var baseline := (UI.FONT.get_ascent(points) - UI.FONT.get_descent(points)) * 0.5
	draw_string(UI.FONT, center + Vector2(-width * 0.5, baseline), value, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)
