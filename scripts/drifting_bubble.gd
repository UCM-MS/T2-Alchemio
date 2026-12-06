extends Node2D

const RADIUS := 45.0
const LIFETIME := 6.0
const SPEED := 210.0
const TINT := Color("82ebdb")

var direction := Vector2.RIGHT
var motion := Vector2.ZERO
var remaining := LIFETIME

func advance(delta: float, arena_size: Vector2) -> void:
	remaining -= delta
	var padding := Vector2.ONE * RADIUS
	var next := (position + direction * SPEED * delta).clamp(padding, arena_size - padding)
	motion = next - position
	position = next
	queue_redraw()

func _draw() -> void:
	var fade := clampf(remaining * 2.0, 0.0, 1.0)
	draw_circle(Vector2.ZERO, RADIUS, Color(TINT, 0.17 * fade), true, -1.0, true)
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 48, Color(TINT, fade), 2.5, true)
	draw_arc(Vector2.ZERO, RADIUS - 5.0, PI * 1.12, PI * 1.55, 16, Color(Color("d7fff2"), fade), 2.2, true)
