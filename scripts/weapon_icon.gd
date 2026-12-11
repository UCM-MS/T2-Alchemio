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
	var tint := Color("74cde7") if water else Color("ff9c4a")
	draw_circle(center, radius, tint.darkened(0.84), true, -1.0, true)
	var factor := minf(1.25, radius / 20.0)
	WeaponArt.draw(self, center - Vector2(19.0 if water else 17.5, 0.0) * factor, factor, water)
	if locked:
		UI.draw_icon_lock(self, center, radius)
	draw_arc(center, radius, 0.0, TAU, 48, UI.EDGE if locked else tint, 2.0, true)
