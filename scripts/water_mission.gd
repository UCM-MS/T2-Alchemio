extends Node2D

const UI = preload("res://scripts/workspace_ui.gd")
const Collector = preload("res://scripts/collector.gd")
const STATION_RADIUS := 65.0
const RECEIVER_RADIUS := 53.0
const TALK_RADIUS := 105.0
const THANKS_TIME := 2.8
const WALK_AWAY_TIME := 2.1
const TINT := Color("78dcf2")

var station := Vector2.ZERO
var receiver := Vector2.ZERO
var available := false
var quest_started := false
var delivered := false
var waiting_robot: Collector
var speech_canvas: Node2D
var speech_left := 0.0
var departure_elapsed := -1.0

func _ready() -> void:
	waiting_robot = Collector.new()
	waiting_robot.position = receiver
	add_child(waiting_robot)
	waiting_robot.aim_at(station)
	waiting_robot.bag.hide()
	waiting_robot.suction_enabled = false
	speech_canvas = Node2D.new()
	speech_canvas.z_index = 4
	speech_canvas.draw.connect(_draw_speech)
	add_child(speech_canvas)
	_update_robot()

func can_supply(at: Vector2) -> bool:
	return available and quest_started and not delivered and at.distance_squared_to(station) <= STATION_RADIUS ** 2

func reveal() -> void:
	available = true
	_update_robot()
	queue_redraw()

func can_deliver() -> bool:
	return available and quest_started and not delivered

func greet(at: Vector2) -> bool:
	if not available or quest_started or delivered or at.distance_squared_to(receiver) > TALK_RADIUS ** 2:
		return false
	quest_started = true
	speech_left = 4.0
	speech_canvas.queue_redraw()
	queue_redraw()
	return true

func advance(delta: float) -> void:
	if speech_left > 0.0:
		speech_left = maxf(0.0, speech_left - delta)
		speech_canvas.queue_redraw()
	if departure_elapsed < 0.0:
		return
	departure_elapsed += delta
	var walking := maxf(0.0, departure_elapsed - THANKS_TIME)
	if walking > 0.0:
		var direction := Vector2(1.0, 0.43).normalized()
		waiting_robot.position = receiver + direction * 130.0 * walking
		waiting_robot.aim_at(waiting_robot.position + direction)
		waiting_robot.modulate.a = 1.0 - smoothstep(0.75, WALK_AWAY_TIME, walking)
	if walking >= WALK_AWAY_TIME:
		waiting_robot.hide()
		departure_elapsed = -1.0
	queue_redraw()

func complete() -> void:
	delivered = true
	speech_left = THANKS_TIME
	departure_elapsed = 0.0
	speech_canvas.queue_redraw()
	_update_robot()
	var wake := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	wake.tween_property(waiting_robot, "scale", Vector2.ONE * 1.18, 0.18)
	wake.tween_property(waiting_robot, "scale", Vector2.ONE, 0.26)
	queue_redraw()

func _update_robot() -> void:
	waiting_robot.modulate = Color.WHITE if delivered else Color("8ba3ad")
	waiting_robot.visible = available and (not delivered or departure_elapsed >= 0.0)

func _draw() -> void:
	if not available:
		return
	if delivered:
		_draw_hatch()
	else:
		_draw_station()

func _draw_station() -> void:
	draw_circle(station, STATION_RADIUS, Color("153843"), true, -1.0, true)
	draw_arc(station, STATION_RADIUS, 0.0, TAU, 56, TINT, 3.0, true)
	draw_arc(station, STATION_RADIUS - 8.0, 0.0, TAU, 48, Color(TINT, 0.35), 1.5, true)
	_draw_centered("H₂O", station + Vector2(0, 9), 23, TINT)
	_draw_centered("Vodná stanica", station + Vector2(0, -80), 16, UI.TEXT)
	if not quest_started:
		return
	_draw_centered("Ľavý klik  ·  2 H + 1 O", station + Vector2(0, 92), 14, UI.TEXT)
	var arrow := station.direction_to(receiver)
	var nozzle := station + arrow * (STATION_RADIUS + 14.0)
	draw_colored_polygon(PackedVector2Array([nozzle + arrow * 11.0, nozzle - arrow * 6.0 + arrow.orthogonal() * 7.0, nozzle - arrow * 6.0 - arrow.orthogonal() * 7.0]), TINT)
func _draw_hatch() -> void:
	var opacity := smoothstep(0.0, 0.6, departure_elapsed) if departure_elapsed >= 0.0 else 1.0
	if opacity < 1.0:
		_draw_station()
	draw_circle(station, STATION_RADIUS, Color(Color("8c939b"), opacity), true, -1.0, true)
	var half := PackedVector2Array()
	for i in 25:
		var angle := lerpf(-PI / 2.0, PI / 2.0, i / 24.0)
		half.append(station + Vector2.from_angle(angle) * (STATION_RADIUS - 1.0))
	draw_colored_polygon(half, Color(Color("a0a5ac"), opacity))
	draw_line(station - Vector2(0, STATION_RADIUS), station + Vector2(0, STATION_RADIUS), Color(Color("2a333e"), opacity), 3.0, true)
	draw_arc(station, STATION_RADIUS, 0.0, TAU, 64, Color(Color("313a44"), opacity), 3.0, true)
	for i in 18:
		var rivet := station + Vector2.from_angle((i + 0.5) * TAU / 18.0) * (STATION_RADIUS - 10.0)
		draw_circle(rivet, 3.4, Color(Color("59616a"), opacity), true, -1.0, true)

func _draw_speech() -> void:
	if speech_left <= 0.0:
		return
	var message := "Ďakujem za vodu! Vodná puška je tvoja." if delivered else "Som smädný. Prinesieš mi vodu?"
	var width := UI.FONT.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 22.0
	var box := Rect2(waiting_robot.position + Vector2(-width * 0.5 - 45.0, -117.0), Vector2(width, 32.0))
	speech_canvas.draw_style_box(UI.box(UI.PANEL, UI.MINT if delivered else Color("f0b778"), 10, 0), box)
	speech_canvas.draw_string(UI.FONT, box.position + Vector2(11, 21), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.TEXT)

func _draw_centered(value: String, baseline: Vector2, points: int, tint: Color) -> void:
	var width := UI.FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	draw_string(UI.FONT, baseline - Vector2(width * 0.5, 0.0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, points, tint)
