extends Node2D

signal fire_side(side: int)
signal defeated

enum AttackPhase { IDLE, FIRST_TURN, FOLLOW_UP_TURN, AIM }

const UI = preload("res://scripts/workspace_ui.gd")
const DRAW_SCALE := 1.4
const BODY_RADIUS := 94.0
const RADIUS := BODY_RADIUS * DRAW_SCALE
const BARREL_ROOT := BODY_RADIUS - 1.0
const BARREL_LENGTH := 30.0
const MUZZLE_DISTANCE := (BARREL_ROOT + BARREL_LENGTH) * DRAW_SCALE
const MAX_HP := 1000
const MOVE_SPEED := 64.0
const SPIN_SPEED := TAU / 4.0
const AIM_SPEED := 2.4
const TURN_ACCELERATION := 2.8
const DODGE_SPEED := 55.0
const ATTACK_INTERVAL := 6.0
const SLOW_HITS := 10
const FULL_TURN_THRESHOLD := 0.5
const WRECK_GAMMA_INTERVAL := 60.0
const AIM_TOLERANCE := 0.025
const SIDE_ANGLES := [0.29, 2.34, -1.99]
const BARREL_ANGLES := [[0.0], [-0.16, 0.16], [-0.27, 0.0, 0.27]]
const RUST_TIME := 5.0
const RECOIL_TIME := 0.46

var hp := MAX_HP
var water_hits := 0
var wreck := false
var rust_elapsed := 0.0
var corrosion_hits := 0
var corrosion := 0.0
var ring_angle := 0.0
var next_attack := ATTACK_INTERVAL
var turn_left := 0.0
var angular_velocity := 0.0
var spin_direction := 1.0
var dodge_direction := 0.0
var last_player_position := Vector2.INF
var attack_phase := AttackPhase.IDLE
var next_aim_side := 0
var relay_clock := WRECK_GAMMA_INTERVAL
var relay_side := 0
var recoil := [[0.0], [0.0, 0.0], [0.0, 0.0, 0.0]]

func speed_fraction() -> float:
	return float(SLOW_HITS - water_hits) / SLOW_HITS

func receive_water_hit(slowing_water: bool) -> void:
	if wreck:
		return
	corrosion_hits = mini(SLOW_HITS, corrosion_hits + 1)
	if slowing_water:
		water_hits = mini(SLOW_HITS, water_hits + 1)
	receive_hit(3)

func receive_hit(damage: int) -> void:
	if wreck:
		return
	hp = maxi(0, hp - damage)
	if hp == 0 or water_hits == SLOW_HITS:
		wreck = true
		defeated.emit()
	queue_redraw()

func rust_fraction() -> float:
	var finish := smoothstep(0.0, RUST_TIME, rust_elapsed) if wreck else 0.0
	return lerpf(corrosion, 1.0, finish)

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
		corrosion = move_toward(corrosion, 0.88 * corrosion_hits / SLOW_HITS, delta * 0.8)
		var step := minf(MOVE_SPEED * speed_fraction() * delta, maxf(0.0, position.distance_to(player) - RADIUS - 48.0))
		var padding := Vector2.ONE * (MUZZLE_DISTANCE + 80.0)
		position = (position.move_toward(player, step)).clamp(padding, arena - padding)
		_advance_attack(delta, player)
	queue_redraw()

func _advance_attack(delta: float, player: Vector2) -> void:
	var player_angle := position.angle_to_point(player)
	var previous_player_angle := player_angle
	var lateral_speed := 0.0
	if last_player_position.is_finite():
		previous_player_angle = position.angle_to_point(last_player_position)
		lateral_speed = position.direction_to(player).cross(player - last_player_position) / maxf(delta, 0.001)
	last_player_position = player
	next_attack -= delta
	if attack_phase == AttackPhase.IDLE:
		if next_attack > 0.0:
			_turn_ring(0.0, delta)
			return
		delta = minf(delta, maxf(0.0, -next_attack))
		next_attack = ATTACK_INTERVAL
		attack_phase = AttackPhase.FIRST_TURN
		turn_left = TAU
		spin_direction = signf(angular_velocity) if absf(angular_velocity) > 0.05 else 1.0
		dodge_direction = 0.0
	if speed_fraction() < FULL_TURN_THRESHOLD:
		attack_phase = AttackPhase.AIM
		turn_left = 0.0
	if attack_phase == AttackPhase.AIM:
		_aim_and_fire(player_angle, delta)
		return

	_update_dodge(lateral_speed)
	var previous_ring := ring_angle
	var turn := _turn_ring(spin_direction * SPIN_SPEED * speed_fraction(), delta)
	if attack_phase == AttackPhase.FIRST_TURN:
		turn_left = maxf(0.0, turn_left - absf(turn))
		if is_zero_approx(turn_left):
			attack_phase = AttackPhase.FOLLOW_UP_TURN
		return

	var relative_turn := turn - angle_difference(previous_player_angle, player_angle)
	var side := _first_aligned_side(previous_player_angle - previous_ring, relative_turn)
	if side >= 0:
		_fire_attack(side)

func _first_aligned_side(start_angle: float, relative_turn: float) -> int:
	var first_side := -1
	var closest := INF
	for side in SIDE_ANGLES.size():
		var error := angle_difference(side_offset(side), start_angle)
		var distance := error * signf(relative_turn)
		if absf(error) <= AIM_TOLERANCE:
			distance = 0.0
		elif is_zero_approx(relative_turn) or distance < 0.0 or distance > absf(relative_turn) + AIM_TOLERANCE:
			continue
		if distance < closest:
			first_side = side
			closest = distance
	return first_side

func _aim_and_fire(player_angle: float, delta: float) -> void:
	var target_angle := player_angle - side_offset(next_aim_side)
	var error := angle_difference(ring_angle, target_angle)
	var brake_speed := sqrt(2.0 * TURN_ACCELERATION * absf(error))
	_turn_ring(signf(error) * minf(AIM_SPEED * speed_fraction(), brake_speed), delta)
	if absf(angle_difference(ring_angle, target_angle)) <= AIM_TOLERANCE:
		var side := next_aim_side
		next_aim_side = (next_aim_side + 1) % SIDE_ANGLES.size()
		_fire_attack(side)

func _fire_attack(side: int) -> void:
	attack_phase = AttackPhase.IDLE
	fire_side.emit(side)

func _update_dodge(lateral_speed: float) -> void:
	if absf(lateral_speed) < DODGE_SPEED * 0.5:
		dodge_direction = 0.0
	elif absf(lateral_speed) >= DODGE_SPEED and signf(lateral_speed) != dodge_direction:
		dodge_direction = signf(lateral_speed)
		spin_direction *= -1.0

func _turn_ring(target_velocity: float, delta: float) -> float:
	var previous := angular_velocity
	angular_velocity = move_toward(previous, target_velocity, TURN_ACCELERATION * delta)
	var turn := (previous + angular_velocity) * 0.5 * delta
	ring_angle = wrapf(ring_angle + turn, -PI, PI)
	return turn

func side_offset(side: int) -> float:
	return SIDE_ANGLES[side]

func side_direction(side: int, offset := 0.0) -> Vector2:
	return Vector2.from_angle(ring_angle + side_offset(side) + offset)

func kick_barrel(side: int, barrel: int) -> void:
	recoil[side][barrel] = RECOIL_TIME
	queue_redraw()

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * DRAW_SCALE)
	var rust := rust_fraction()
	var steel := Color("a6b9c5").lerp(Color("ac633c"), rust)
	var rim := Color("394b59").lerp(Color("593226"), rust)
	var highlight := Color("e0edf3").lerp(Color("d28b54"), rust)
	var seam := Color("132530").lerp(Color("37221f"), rust)
	draw_circle(Vector2(0, 8), BODY_RADIUS + 5.0, Color(0.01, 0.04, 0.08, 0.65), true, -1.0, true)
	draw_circle(Vector2.ZERO, BODY_RADIUS + 2.0, seam, true, -1.0, true)
	draw_circle(Vector2.ZERO, BODY_RADIUS, steel, true, -1.0, true)
	draw_arc(Vector2.ZERO, BODY_RADIUS - 3.0, -PI * 0.93, -PI * 0.13, 30, highlight, 2.0, true)
	for i in 12:
		var bolt := Vector2.from_angle(ring_angle + i * TAU / 12.0) * (BODY_RADIUS - 6.0)
		draw_circle(bolt, 2.3, rim, true, -1.0, true)
	for side in SIDE_ANGLES.size():
		_draw_turrets(side, steel, seam, highlight)
	draw_circle(Vector2.ZERO, 84.0, seam, true, -1.0, true)
	draw_circle(Vector2.ZERO, 80.0, rim, true, -1.0, true)
	draw_arc(Vector2.ZERO, 76.5, PI * 0.97, PI * 1.64, 30, highlight.darkened(0.38), 1.8, true)
	for i in 32:
		var patch := Vector2.from_angle(i * 2.39996) * (23.0 + float(posmod(i * 23, 68)))
		var growth := clampf(rust * 1.6 - i / 56.0, 0.0, 1.0)
		if growth > 0.0:
			draw_circle(patch, (4.0 + i % 6) * growth, Color(0.40, 0.19, 0.12, growth * 0.64), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	if not wreck:
		var meter := Rect2(-82.0, -MUZZLE_DISTANCE - 18.0, 164.0, 10.0)
		draw_rect(Rect2(meter.position - Vector2(6, 22), Vector2(176, 37)), Color("101e29"))
		draw_rect(meter, seam)
		draw_rect(Rect2(meter.position, Vector2(meter.size.x * hp / MAX_HP, meter.size.y)), Color("ff747b"))
		var caption := "%d / %d HP" % [hp, MAX_HP]
		draw_string(UI.FONT, meter.position - Vector2(0, 6), caption, HORIZONTAL_ALIGNMENT_CENTER, 164, 15, UI.TEXT)

func _draw_turrets(side: int, steel: Color, seam: Color, highlight: Color) -> void:
	var angle := ring_angle + side_offset(side)
	for barrel_index in BARREL_ANGLES[side].size():
		var offset: float = BARREL_ANGLES[side][barrel_index]
		var remaining: float = recoil[side][barrel_index]
		var elapsed := RECOIL_TIME - remaining
		var kick := sin(elapsed * 29.0) * exp(-elapsed * 10.0) * 10.0 if remaining > 0.0 else 0.0
		var direction := side_direction(side, offset)
		var mount := direction * BARREL_ROOT * DRAW_SCALE
		var heading := angle + offset
		draw_set_transform(mount, heading, Vector2.ONE * DRAW_SCALE)
		draw_rect(Rect2(-2, -10, 12, 20), seam)
		draw_rect(Rect2(0, -7, 9, 14), steel.darkened(0.25))
		draw_set_transform(mount - direction * kick * DRAW_SCALE, heading, Vector2.ONE * DRAW_SCALE)
		var barrel := PackedVector2Array([
			Vector2(7, -7), Vector2(16, -9), Vector2(24, -15), Vector2(BARREL_LENGTH, -13),
			Vector2(BARREL_LENGTH, 13), Vector2(24, 15), Vector2(16, 9), Vector2(7, 7), Vector2(7, -7),
		])
		draw_colored_polygon(barrel, steel)
		draw_polyline(barrel, seam, 3.0, true)
		draw_line(Vector2(9, -5), Vector2(22, -9), highlight, 2.0, true)
		draw_line(Vector2(16, -9), Vector2(16, 9), seam, 2.0, true)
		draw_line(Vector2(26, -9), Vector2(26, 9), Color("b1c9d5").lerp(steel, rust_fraction()), 3.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * DRAW_SCALE)
