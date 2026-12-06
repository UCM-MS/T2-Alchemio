extends Control

const WeaponArt = preload("res://scripts/weapon_art.gd")
var water := false:
	set(value):
		water = value
		queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var center := size * 0.5
	var factor := minf(1.45, minf(size.x, size.y) / 30.0)
	WeaponArt.draw(self, center - Vector2(19.0 if water else 17.5, 0.0) * factor, factor, water)
