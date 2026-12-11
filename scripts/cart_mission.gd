extends Node2D

const UI = preload("res://scripts/workspace_ui.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Robot = preload("res://scripts/mission_robot.gd")
const RADIUS := 54.0
const TALK_RANGE := 110.0
const AMBER := Color("efbd77")

var counts: Dictionary
var started := false
var cart_offset := Vector2(92, 0)
var speech_left := 0.0
var speech_canvas: Node2D

func _ready() -> void:
	var robot := Robot.new()
	robot.merchant = true
	add_child(robot)
	robot.aim_at(cart_offset)
	speech_canvas = Node2D.new()
	speech_canvas.z_index = 4
	speech_canvas.draw.connect(_draw_speech)
	add_child(speech_canvas)

func greet(collector_position: Vector2) -> bool:
	if started or collector_position.distance_to(position) > TALK_RANGE:
		return false
	started = true
	speech_left = 4.25
	speech_canvas.queue_redraw()
	queue_redraw()
	return true

func advance(delta: float) -> void:
	if speech_left > 0.0:
		speech_left = maxf(0.0, speech_left - delta)
		speech_canvas.queue_redraw()

func accepts(id: String) -> bool:
	return started and Inventory.CART_QUOTA.has(id) and counts[id] < Inventory.CART_QUOTA[id]

func collect(id: String) -> void:
	counts[id] += 1
	queue_redraw()

func _draw() -> void:
	var cargo_bed := Rect2(cart_offset - Vector2(48, 34), Vector2(96, 68))
	draw_line(Vector2.ZERO, cart_offset, Color("6c7d83"), 5.0, true)
	for wheel in [-1.0, 1.0]:
		for side in [-1.0, 1.0]:
			draw_circle(cart_offset + Vector2(wheel * 34.0, side * 35.0), 9.0, Color("253746"), true, -1.0, true)
	draw_style_box(UI.box(Color("274453"), AMBER, 11, 0, 2), cargo_bed)
	_label("Vozík", cart_offset + Vector2(0, -44), 15, AMBER)
	if started:
		_label("%d/2 H   %d/2 O" % [counts.H, counts.O], cart_offset + Vector2(0, -4), 13, UI.TEXT)
		_label("%d/2 H₂O" % counts.water, cart_offset + Vector2(0, 16), 13, UI.TEXT)

func _draw_speech() -> void:
	if speech_left <= 0.0:
		return
	var message := "Nalož mi 2 H, 2 O a 2 H₂O."
	var width := UI.FONT.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 22.0
	var box := Rect2(-width * 0.5 - 45.0, -110.0, width, 32.0)
	speech_canvas.draw_style_box(UI.box(UI.PANEL, AMBER, 10, 0), box)
	speech_canvas.draw_string(UI.FONT, box.position + Vector2(11, 21), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.TEXT)

func _label(value: String, baseline: Vector2, points: int, tint: Color) -> void:
	var width := UI.FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var at := baseline - Vector2(width * 0.5, 0.0)
	draw_string_outline(UI.FONT, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 4, UI.BG)
	draw_string(UI.FONT, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, points, tint)
