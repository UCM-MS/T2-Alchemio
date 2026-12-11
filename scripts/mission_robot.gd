extends Node2D

const UI = preload("res://scripts/workspace_ui.gd")
var heading := 0.0
var merchant := false
var awake := false

func aim_at(point: Vector2) -> void:
	heading = position.angle_to_point(point)
	queue_redraw()

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, heading)
	var shell := Color("bd9767") if merchant else Color("83aeb9")
	var trim := Color("ffe6aa") if merchant else Color("bce8ec")
	for side in [-1.0, 1.0]:
		draw_style_box(UI.box(Color("1d2c37"), Color("314b5f"), 4, 0), Rect2(Vector2(-17, side * 16.0 - 4.0), Vector2(32, 8)))
	draw_style_box(UI.box(shell, Color("253645"), 13, 0, 2), Rect2(-20, -14, 40, 28))
	draw_style_box(UI.box(Color("21384a"), trim, 6, 0), Rect2(1, -9, 15, 18))
	var light := trim if awake or merchant else Color("547484")
	for side in [-1.0, 1.0]:
		draw_circle(Vector2(9, side * 4.0), 2.7, light, true, -1.0, true)
	draw_arc(Vector2(-10, 0), 4.0, 0.0, TAU, 15, trim, 1.5, true)
	draw_set_transform(Vector2.ZERO)
