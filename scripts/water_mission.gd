extends Node2D

const UI = preload("res://scripts/workspace_ui.gd")
const MissionRobot = preload("res://scripts/mission_robot.gd")
const Atom = preload("res://scripts/atom.gd")
const WaterProjectile = preload("res://scripts/water_projectile.gd")
const STATION_RADIUS := 65.0
const INTAKE_RADIUS := 36.0
const ASSEMBLY_TIME := 0.9
const RECEIVER_RADIUS := 53.0
const TALK_RADIUS := 105.0
const HATCH_CLOSE_TIME := 0.85
const THANKS_TIME := 2.8
const WALK_AWAY_TIME := 2.1
const TINT := Color("78dcf2")

var station := Vector2.ZERO
var receiver := Vector2.ZERO
var available := false
var quest_started := false
var delivered := false
var waiting_robot: MissionRobot
var speech_canvas: Node2D
var speech_left := 0.0
var departure_elapsed := -1.0
var ingredients: Array[Atom] = [null, null, null]
var assembly_elapsed := -1.0
var prepared_water: WaterProjectile

func _ready() -> void:
	waiting_robot = MissionRobot.new()
	waiting_robot.position = receiver
	add_child(waiting_robot)
	waiting_robot.aim_at(station)
	speech_canvas = Node2D.new()
	speech_canvas.z_index = 4
	speech_canvas.draw.connect(_draw_speech)
	add_child(speech_canvas)
	_update_robot()

func has_prepared_water() -> bool:
	return (
		can_deliver() and is_instance_valid(prepared_water) and not prepared_water.is_queued_for_deletion()
		and prepared_water.break_in < 0.0 and is_zero_approx(prepared_water.speed)
		and prepared_water.position.is_equal_approx(station)
	)

func ingredient_slot(element: String) -> int:
	if not can_deliver() or has_prepared_water() or assembly_elapsed >= 0.0:
		return -1
	match element:
		"O":
			return 0 if ingredients[0] == null else -1
		"H":
			if ingredients[1] == null:
				return 1
			if ingredients[2] == null:
				return 2
	return -1

func attach_atom(atom: Atom, slot: int) -> void:
	atom.reparent(self)
	atom.position = _ingredient_anchor(slot)
	atom.velocity = Vector2.ZERO
	atom.z_index = 2
	ingredients[slot] = atom
	if not ingredients.has(null):
		assembly_elapsed = 0.0
	queue_redraw()

func _ingredient_anchor(slot: int) -> Vector2:
	var angle := -PI / 2.0 + slot * TAU / 3.0
	return station + Vector2.from_angle(angle) * INTAKE_RADIUS

func take_assembled_atoms() -> Array[Atom]:
	if assembly_elapsed < ASSEMBLY_TIME:
		return []
	var atoms := ingredients
	ingredients = [null, null, null]
	assembly_elapsed = -1.0
	queue_redraw()
	return atoms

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
	if assembly_elapsed >= 0.0:
		assembly_elapsed = minf(ASSEMBLY_TIME, assembly_elapsed + delta)
		var blend := smoothstep(0.0, ASSEMBLY_TIME, assembly_elapsed)
		var angle := station.direction_to(receiver).angle()
		for slot in ingredients.size():
			var offset: Vector2 = WaterProjectile.SHAPE[slot]
			ingredients[slot].position = _ingredient_anchor(slot).lerp(station + offset.rotated(angle), blend)
		queue_redraw()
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
	for atom in ingredients:
		if is_instance_valid(atom):
			atom.hide()
			atom.queue_free()
	ingredients = [null, null, null]
	assembly_elapsed = -1.0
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
	waiting_robot.awake = delivered
	waiting_robot.modulate = Color.WHITE if delivered else Color("8ba3ad")
	waiting_robot.visible = available and (not delivered or departure_elapsed >= 0.0)
	waiting_robot.queue_redraw()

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
	_draw_centered("Vodná stanica", station + Vector2(0, -80), 16, UI.TEXT)
	if not quest_started:
		_draw_centered("H₂O", station + Vector2(0, 9), 23, TINT)
		return
	if has_prepared_water():
		_draw_centered("H₂O pripravená", station + Vector2(0, 92), 14, TINT)
	elif assembly_elapsed >= 0.0:
		var tint := Color(TINT, smoothstep(0.3, ASSEMBLY_TIME, assembly_elapsed))
		for slot in [1, 2]:
			draw_line(ingredients[0].position, ingredients[slot].position, tint, 4.0, true)
		_draw_centered("Skladá sa H₂O", station + Vector2(0, 92), 14, TINT)
	else:
		draw_circle(station, INTAKE_RADIUS, Color("102b35"), true, -1.0, true)
		draw_arc(station, INTAKE_RADIUS, 0.0, TAU, 48, Color(TINT, 0.65), 2.0, true)
		for slot in ingredients.size():
			if ingredients[slot] == null:
				var anchor := _ingredient_anchor(slot)
				draw_circle(anchor, 13.0, Color(TINT, 0.13), true, -1.0, true)
				_draw_centered("O" if slot == 0 else "H", anchor + Vector2(0, 5), 14, TINT)
		_draw_centered("Vystreľ dnu 2 H + 1 O", station + Vector2(0, 92), 14, UI.TEXT)
func _hatch_closure() -> float:
	return 1.0 if departure_elapsed < 0.0 else smoothstep(0.0, HATCH_CLOSE_TIME, departure_elapsed)

func _draw_hatch() -> void:
	draw_circle(station, STATION_RADIUS, Color("172630"), true, -1.0, true)
	var closure := _hatch_closure()
	if closure > 0.001:
		var radius := STATION_RADIUS - 1.0
		var gap := radius * (1.0 - closure)
		var angle_limit := acos(gap / radius)
		var left_door := PackedVector2Array()
		var right_door := PackedVector2Array()
		for i in 25:
			var offset := Vector2.from_angle(lerpf(-angle_limit, angle_limit, i / 24.0)) * radius
			left_door.append(station + Vector2(-offset.x, offset.y))
			right_door.append(station + offset)
		draw_colored_polygon(left_door, Color("8c939b"))
		draw_colored_polygon(right_door, Color("a0a5ac"))
		var seam := Color("2a333e")
		draw_line(left_door[0], left_door[-1], seam, 3.0, true)
		if gap > 0.1:
			draw_line(right_door[0], right_door[-1], seam, 3.0, true)
	draw_arc(station, STATION_RADIUS, 0.0, TAU, 64, Color("313a44"), 3.0, true)
	for i in 18:
		var rivet := station + Vector2.from_angle((i + 0.5) * TAU / 18.0) * (STATION_RADIUS - 6.0)
		draw_circle(rivet, 3.4, Color("59616a"), true, -1.0, true)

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
