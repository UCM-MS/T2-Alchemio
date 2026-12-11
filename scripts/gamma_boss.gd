extends Node2D

signal fire_side(side: int)
signal defeated

const UI = preload("res://scripts/workspace_ui.gd")
const RADIUS := 94.0
const MUZZLE_DISTANCE := 123.0
const MAX_HP := 1000
const MOVE_SPEED := 64.0
const TURN_SPEED := TAU
const ATTACK_INTERVAL := 5.0
const SLOW_HITS := 10
const FULL_TURN_THRESHOLD := 0.7
const WRECK_GAMMA_INTERVAL := 60.0
const PATTERN := [0, 1, 1, 2, 0, 2]
const SIDE_ANGLES := [0.0, PI / 2.0, -2.37]
const BARREL_ANGLES := [[0.0], [-0.75, 0.75], [-0.55, 0.0, 0.55]]
const RUST_TIME := 5.0
const RECOIL_TIME := 0.46

var hp := MAX_HP
var water_hits := 0
var wreck := false
var rust_elapsed := 0.0
var ring_angle := 0.0
var next_attack := ATTACK_INTERVAL
var turn_left := 0.0
var attack_side := -1
var attack_index := 0
var relay_clock := WRECK_GAMMA_INTERVAL
var relay_side := 0
var recoil := [[0.0], [0.0, 0.0], [0.0, 0.0, 0.0]]

func speed_fraction() -> float:
	return float(SLOW_HITS - water_hits) / SLOW_HITS

func receive_hit(damage: int, slowing_water := false) -> void:
	if wreck:
		return
	hp = maxi(0, hp - damage)
	if slowing_water:
		water_hits = mini(SLOW_HITS, water_hits + 1)
	if hp == 0 or water_hits == SLOW_HITS:
		wreck = true
		defeated.emit()
	queue_redraw()

func advance_rust(delta: float) -> void:
	if rust_elapsed < RUST_TIME:
		rust_elapsed = minf(RUST_TIME, rust_elapsed + delta)
		queue_redraw()

func advance(delta: float, player: Vector2, arena: Vector2) -> void:
	for side: Array in recoil:
		for barrel in side.size():
			side[barrel] = maxf(0.0, side[barrel] - delta)
	if wreck:
		advance_rust(delta)
		relay_clock -= delta
	else:
		var step := minf(MOVE_SPEED * speed_fraction() * delta, maxf(0.0, position.distance_to(player) - RADIUS - 48.0))
		var padding := Vector2.ONE * (MUZZLE_DISTANCE + 80.0)
		position = (position.move_toward(player, step)).clamp(padding, arena - padding)
		_advance_attack(delta, player)
	queue_redraw()

func _advance_attack(delta: float, player: Vector2) -> void:
	next_attack -= delta
	if attack_side < 0:
		if next_attack > 0.0:
			return
		next_attack = ATTACK_INTERVAL
		attack_side = PATTERN[attack_index]
		attack_index = (attack_index + 1) % PATTERN.size()
		turn_left = TAU if speed_fraction() > FULL_TURN_THRESHOLD else 0.0
	if speed_fraction() <= FULL_TURN_THRESHOLD:
		turn_left = 0.0
	var turn_step := TURN_SPEED * speed_fraction() * delta
	var spin := minf(turn_left, turn_step)
	ring_angle = wrapf(ring_angle + spin, -PI, PI)
	turn_left -= spin
	if turn_left > 0.0:
		return
	var target_angle := position.angle_to_point(player) - side_offset(attack_side)
	ring_angle = rotate_toward(ring_angle, target_angle, turn_step - spin)
	if absf(angle_difference(ring_angle, target_angle)) <= 0.025:
		fire_side.emit(attack_side)
		attack_side = -1

func side_offset(side: int) -> float:
	return SIDE_ANGLES[side]

func side_direction(side: int, offset := 0.0) -> Vector2:
	return Vector2.from_angle(ring_angle + side_offset(side) + offset)

func kick_barrel(side: int, barrel: int) -> void:
	recoil[side][barrel] = RECOIL_TIME
	queue_redraw()

func _draw() -> void:
	var rust := smoothstep(0.0, RUST_TIME, rust_elapsed)
	var steel := Color("97adb9").lerp(Color("ac633c"), rust)
	var rim := Color("344b5a").lerp(Color("593226"), rust)
	var highlight := Color("d7e9ef").lerp(Color("d28b54"), rust)
	var seam := Color("132530").lerp(Color("37221f"), rust)
	draw_circle(Vector2(0, 8), RADIUS + 5.0, Color(0.01, 0.04, 0.08, 0.65), true, -1.0, true)
	draw_circle(Vector2.ZERO, RADIUS + 2.0, seam, true, -1.0, true)
	draw_circle(Vector2.ZERO, RADIUS, steel, true, -1.0, true)
	draw_arc(Vector2.ZERO, RADIUS - 4.0, -PI * 0.93, -PI * 0.13, 30, highlight, 2.5, true)
	for i in 12:
		var bolt := Vector2.from_angle(ring_angle + i * TAU / 12.0) * (RADIUS - 11.0)
		draw_circle(bolt, 4.3, rim, true, -1.0, true)
		draw_circle(bolt - Vector2.ONE, 1.4, highlight, true, -1.0, true)
	for side in 3:
		_draw_turrets(side, steel, seam, highlight)
	var core := PackedVector2Array([
		Vector2(-51, -50), Vector2(-24, -66), Vector2(9, -69), Vector2(44, -58),
		Vector2(65, -38), Vector2(71, -9), Vector2(68, 23), Vector2(47, 51),
		Vector2(21, 65), Vector2(-14, 68), Vector2(-43, 57), Vector2(-63, 33),
		Vector2(-70, 5), Vector2(-65, -27), Vector2(-51, -50),
	])
	draw_colored_polygon(core, rim)
	draw_polyline(core, seam, 6.0, true)
	draw_polyline(core.slice(0, 5), highlight.darkened(0.27), 2.0, true)
	var lens := Color("bd9be9").lerp(Color("6a4739"), rust)
	_draw_core_port(Vector2(-27, -16), -0.55, seam, lens, highlight)
	_draw_core_port(Vector2(24, -15), 0.47, seam, lens, highlight)
	_draw_core_port(Vector2(1, 28), 1.28, seam, lens, highlight)
	for i in 28:
		var patch := Vector2.from_angle(i * 2.39996) * (25.0 + float(posmod(i * 23, 62)))
		var growth := clampf(rust * 1.6 - i / 47.0, 0.0, 1.0)
		if growth > 0.0:
			draw_circle(patch, (4.0 + i % 5) * growth, Color(0.40, 0.19, 0.12, growth * 0.64), true, -1.0, true)
	if not wreck:
		var meter := Rect2(-72.0, -155.0, 144.0, 9.0)
		draw_rect(Rect2(-78.0, -180.0, 156.0, 40.0), Color("101e29"))
		draw_rect(meter, seam)
		draw_rect(Rect2(meter.position, Vector2(meter.size.x * hp / MAX_HP, meter.size.y)), Color("ff747b"))
		var caption := "%d / %d HP" % [hp, MAX_HP]
		draw_string(UI.FONT, Vector2(-72, -162), caption, HORIZONTAL_ALIGNMENT_CENTER, 144, 14, UI.TEXT)

func _draw_core_port(center: Vector2, angle: float, frame: Color, lens: Color, highlight: Color) -> void:
	draw_set_transform(center, angle)
	var outline := PackedVector2Array([
		Vector2(-14, -10), Vector2(-6, -17), Vector2(7, -15), Vector2(16, -5),
		Vector2(14, 8), Vector2(6, 14), Vector2(-7, 11), Vector2(-4, 2), Vector2(-14, -10),
	])
	draw_colored_polygon(outline, lens.darkened(0.3))
	draw_polyline(outline, frame, 4.0, true)
	draw_line(Vector2(-6, -11), Vector2(6, -9), highlight, 2.0, true)
	draw_set_transform(Vector2.ZERO)

func _draw_turrets(side: int, steel: Color, seam: Color, highlight: Color) -> void:
	var angle := ring_angle + side_offset(side)
	for barrel_index in BARREL_ANGLES[side].size():
		var offset: float = BARREL_ANGLES[side][barrel_index]
		var remaining: float = recoil[side][barrel_index]
		var elapsed := RECOIL_TIME - remaining
		var kick := sin(elapsed * 29.0) * exp(-elapsed * 10.0) * 17.0 if remaining > 0.0 else 0.0
		var direction := side_direction(side, offset)
		draw_set_transform(direction * (RADIUS - kick), angle + offset)
		var barrel := PackedVector2Array([
			Vector2(-9, -7), Vector2(12, -9), Vector2(23, -15), Vector2(29, -13),
			Vector2(29, 13), Vector2(23, 15), Vector2(12, 9), Vector2(-9, 7), Vector2(-9, -7),
		])
		draw_colored_polygon(barrel, steel)
		draw_polyline(barrel, seam, 3.0, true)
		draw_line(Vector2(0, -5), Vector2(20, -9), highlight, 2.0, true)
		draw_line(Vector2(13, -9), Vector2(13, 9), seam, 2.0, true)
		draw_line(Vector2(25, -9), Vector2(25, 9), Color("c2a4e7").lerp(steel, rust_elapsed / RUST_TIME), 3.0, true)
	draw_set_transform(Vector2.ZERO)
