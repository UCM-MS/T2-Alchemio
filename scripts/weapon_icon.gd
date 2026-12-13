extends Control

const UI = preload("res://scripts/workspace_ui.gd")
const WeaponArt = preload("res://scripts/weapon_art.gd")
var water := false:
	set(value):
		water = value
		queue_redraw()

var locked := false:
	set(value):
		locked = value
		queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 2.0
	if radius <= 0.0:
		return
	if not water:
		draw_arc(center, radius, 0.0, TAU, 48, UI.EDGE, 2.0, true)
		for axis in [Vector2.RIGHT, Vector2.UP]:
			draw_line(center - axis * radius * 0.42, center + axis * radius * 0.42, UI.MUTED, 2.0, true)
		return
	var tint := Color("74cde7")
	draw_circle(center, radius, tint.darkened(0.84), true, -1.0, true)
	var factor := radius / 20.0
	WeaponArt.draw(self, center - Vector2(24, 0) * factor, factor, 1.0)
	if locked:
		UI.draw_icon_lock(self, center, radius)
	draw_arc(center, radius, 0.0, TAU, 48, UI.EDGE if locked else tint, 2.0, true)
