extends Node2D

enum Kind { BAG, HEAL }
const RADIUS := 18.0
const UI = preload("res://scripts/workspace_ui.gd")

var kind: Kind
var respawn_left := 0.0

func _draw() -> void:
	var size := Vector2.ONE * RADIUS * 2.0
	var frame := Rect2(-size / 2.0, size)
	var accent := Color("79ed9c") if kind == Kind.HEAL else Color("83cddd")
	draw_style_box(UI.box(Color("1d3b39") if kind == Kind.HEAL else UI.CARD, accent, 5, 0, 2), frame)
	if kind == Kind.HEAL:
		draw_rect(Rect2(-3, -10, 6, 20), accent)
		draw_rect(Rect2(-10, -3, 20, 6), accent)
	else:
		draw_arc(Vector2(-2, 0), 9, 0.0, TAU, 30, accent, 2.0, true)
		draw_rect(Rect2(7, -3, 5, 6), accent)
		draw_arc(Vector2(-2, 0), 5, PI * 0.55, TAU * 0.74, 16, Color("426a76"), 1.2, true)
