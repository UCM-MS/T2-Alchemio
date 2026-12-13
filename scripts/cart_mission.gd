extends Node2D

const UI = preload("res://scripts/workspace_ui.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Robot = preload("res://scripts/mission_robot.gd")
const Wagon = preload("res://scripts/cargo_wagon.gd")
const RADIUS := 54.0
const TALK_RANGE := 110.0
const AMBER := Color("efbd77")

var counts: Dictionary
var started := false
var cart_offset := Vector2(92, 0)
var speech_left := 0.0
var speech_canvas: Node2D
var wagon: Wagon

func _ready() -> void:
	wagon = Wagon.new()
	wagon.counts = counts
	wagon.position = cart_offset
	add_child(wagon)
	var robot := Robot.new()
	robot.merchant = true
	add_child(robot)
	robot.aim_at(-cart_offset)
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
	wagon.advance(delta)
	if speech_left > 0.0:
		speech_left = maxf(0.0, speech_left - delta)
		speech_canvas.queue_redraw()

func accepts(id: String) -> bool:
	return started and Inventory.CART_QUOTA.has(id) and counts[id] < Inventory.CART_QUOTA[id]

func collect(id: String) -> void:
	counts[id] += 1
	wagon.delivered(id)

func _draw() -> void:
	var direction := cart_offset.normalized()
	var hitch := direction * 26
	var axle := cart_offset - direction * 47
	draw_line(hitch, axle, Robot.INK, 10, true)
	draw_line(hitch, axle, Color("ad8055"), 5, true)
	draw_line(hitch + Vector2.UP, axle + Vector2.UP, AMBER, 1.5, true)

func _draw_speech() -> void:
	if speech_left <= 0.0:
		return
	var message := "Nalož mi 2 H, 2 O a 2 H₂O."
	var width := UI.FONT.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 22.0
	var box := Rect2(-width * 0.5 - 45.0, -110.0, width, 32.0)
	speech_canvas.draw_style_box(UI.box(UI.PANEL, AMBER, 10, 0), box)
	speech_canvas.draw_string(UI.FONT, box.position + Vector2(11, 21), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.TEXT)
