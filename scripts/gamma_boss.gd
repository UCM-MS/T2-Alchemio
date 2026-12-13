extends Node2D

signal fire_side(side: int)
signal defeated

enum AttackPhase { IDLE, FIRST_TURN, FOLLOW_UP_TURN, AIM, CHARGE }

const BossAudio = preload("res://scripts/boss_audio.gd")
const PLATE_SHADER = preload("res://scripts/boss_plate.gdshader")
const DRAW_SCALE := 1.4
const BODY_RADIUS := 94.0
const PLATE_RADIUS := 68.0
const RADIUS := BODY_RADIUS * DRAW_SCALE
const BARREL_ROOT := BODY_RADIUS - 1.0
const BARREL_LENGTH := 30.0
const MUZZLE_DISTANCE := (BARREL_ROOT + BARREL_LENGTH) * DRAW_SCALE
const MAX_HP := 1000
const MOVE_SPEED := 64.0
const FIGHT_DISTANCE := 320.0
const SPIN_SPEED := TAU / 4.0
const AIM_SPEED := 2.4
const TURN_ACCELERATION := 2.8
const DODGE_SPEED := 55.0
const ATTACK_INTERVAL := 6.0
const CHARGE_TIME := 0.85
const RECOVERY_TIME := 1.15
const STARTUP_TIME := 1.2
const SLOW_HITS := 10
const FULL_TURN_THRESHOLD := 0.5
const WRECK_GAMMA_INTERVAL := 60.0
const AIM_TOLERANCE := 0.025
const SIDE_ANGLES := [0.29, 2.34, -1.99]
const BARREL_ANGLES := [[0.0], [-0.16, 0.16], [-0.27, 0.0, 0.27]]
const RUST_TIME := 5.0
const RECOIL_TIME := 0.46
const HIT_TIME := 0.55
const ENERGY := Color("71f1ee")
const GAMMA := Color("db9bff")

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
var locked_side := -1
var charge_left := 0.0
var hit_left := 0.0
var hit_normal := Vector2.LEFT
var hit_is_water := false
var clock := 0.0
var audio := BossAudio.new()
var plate_material := ShaderMaterial.new()
var relay_clock := WRECK_GAMMA_INTERVAL
var relay_side := 0
var recoil := [[0.0], [0.0, 0.0], [0.0, 0.0, 0.0]]

func _ready() -> void:
	add_child(audio)
	# Only the fixed steel plate is shaded. The carrier and its mounts rotate independently.
	var plate := ColorRect.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.size = Vector2.ONE * (2.0 * PLATE_RADIUS * DRAW_SCALE)
	plate.position = -plate.size * 0.5
	plate_material.shader = PLATE_SHADER
	plate.material = plate_material
	add_child(plate)

func speed_fraction() -> float:
	return float(SLOW_HITS - water_hits) / SLOW_HITS

func receive_water_hit(slowing_water: bool, contact := Vector2.INF) -> void:
	if wreck:
		return
	corrosion_hits = mini(SLOW_HITS, corrosion_hits + 1)
	if slowing_water:
		water_hits = mini(SLOW_HITS, water_hits + 1)
	_take_damage(3, contact, true)

func receive_hit(damage: int, contact := Vector2.INF) -> void:
	_take_damage(damage, contact, false)

func _take_damage(damage: int, contact: Vector2, water: bool) -> void:
	if wreck:
		return
	hit_left = HIT_TIME
	hit_normal = position.direction_to(contact) if contact.is_finite() and contact != position else Vector2.LEFT
	hit_is_water = water
	hp = maxi(0, hp - damage)
	if hp == 0 or water_hits == SLOW_HITS:
		wreck = true
		attack_phase = AttackPhase.IDLE
		angular_velocity = 0.0
		charge_left = 0.0
		locked_side = -1
		audio.play_shutdown()
		defeated.emit()
	elif water:
		audio.play_water()
	queue_redraw()

func rust_fraction() -> float:
	var finish := smoothstep(0.0, RUST_TIME, rust_elapsed) if wreck else 0.0
	return lerpf(corrosion, 1.0, finish)

func advance_rust(delta: float) -> void:
	if rust_elapsed < RUST_TIME:
		rust_elapsed = minf(RUST_TIME, rust_elapsed + delta)
		hit_left = maxf(0.0, hit_left - delta)
		queue_redraw()

func advance(delta: float, player: Vector2, arena: Vector2) -> void:
	var recoiling := false
	for side: Array in recoil:
		for barrel in side.size():
			if side[barrel] > 0.0:
				side[barrel] = maxf(0.0, side[barrel] - delta)
				recoiling = true
	if wreck:
		advance_rust(delta)
		relay_clock -= delta
		if not recoiling:
			return
	else:
		clock += delta
		hit_left = maxf(0.0, hit_left - delta)
		corrosion = move_toward(corrosion, 0.88 * corrosion_hits / SLOW_HITS, delta * 0.8)
		if attack_phase != AttackPhase.CHARGE:
			# Leave room between the robot and the muzzle even if the player stands still.
			var distance := position.distance_to(player) - FIGHT_DISTANCE
			var step := clampf(distance * 2.0, -MOVE_SPEED, MOVE_SPEED) * speed_fraction() * delta
			var padding := Vector2.ONE * (MUZZLE_DISTANCE + 80.0)
			position = (position + position.direction_to(player) * step).clamp(padding, arena - padding)
		_advance_attack(delta, player)
	queue_redraw()

func _advance_attack(delta: float, player: Vector2) -> void:
	if wreck:
		return
	var player_angle := position.angle_to_point(player)
	var previous_player_angle := player_angle
	var lateral_speed := 0.0
	if last_player_position.is_finite():
		previous_player_angle = position.angle_to_point(last_player_position)
		lateral_speed = position.direction_to(player).cross(player - last_player_position) / maxf(delta, 0.001)
	last_player_position = player
	next_attack -= delta
	if attack_phase == AttackPhase.CHARGE:
		# Commit to the advertised lanes. Dodging now always works.
		charge_left = maxf(0.0, charge_left - delta)
		if charge_left <= 0.0:
			var side := locked_side
			attack_phase = AttackPhase.IDLE
			locked_side = -1
			next_attack = maxf(next_attack, RECOVERY_TIME)
			audio.play_volley()
			fire_side.emit(side)
		return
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
	var rate := SPIN_SPEED * speed_fraction()
	if attack_phase == AttackPhase.FOLLOW_UP_TURN:
		# Brake into alignment; never snap the carrier to the player's angle.
		var gap := TAU
		for offset: float in SIDE_ANGLES:
			gap = minf(gap, fposmod((player_angle - ring_angle - offset) * spin_direction, TAU))
		rate = minf(rate, sqrt(2.0 * TURN_ACCELERATION * gap))
	var turn := _turn_ring(spin_direction * rate, delta)
	if attack_phase == AttackPhase.FIRST_TURN:
		turn_left = maxf(0.0, turn_left - absf(turn))
		if is_zero_approx(turn_left):
			attack_phase = AttackPhase.FOLLOW_UP_TURN
		return

	var relative_turn := turn - angle_difference(previous_player_angle, player_angle)
	var side := _first_aligned_side(previous_player_angle - previous_ring, relative_turn)
	if side >= 0:
		_begin_charge(side)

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
		_begin_charge(side)

func _begin_charge(side: int) -> void:
	attack_phase = AttackPhase.CHARGE
	locked_side = side
	angular_velocity = 0.0
	charge_left = CHARGE_TIME
	audio.play_charge(CHARGE_TIME)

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
	var rust := rust_fraction()
	var shutdown := smoothstep(0.0, RUST_TIME, rust_elapsed)
	plate_material.set_shader_parameter("corrosion", rust)
	plate_material.set_shader_parameter("shutdown", shutdown)
	plate_material.set_shader_parameter("flash", pow(hit_left / HIT_TIME, 3.0))
	plate_material.set_shader_parameter("impact", hit_normal)
	var steel := Color("a9c1cf").lerp(Color("ac5f35"), rust)
	var rim := Color("435e72").lerp(Color("71381f"), rust)
	var shine := Color("effbff").lerp(Color("e6a25f"), rust)
	var seam := Color("0a1623").lerp(Color("351f1d"), rust)
	var power := 1.0 - smoothstep(0.0, 0.62, shutdown) if wreck else smoothstep(0.0, STARTUP_TIME, clock)
	draw_circle(Vector2(0, 10), RADIUS + 8.0, Color(0.0, 0.025, 0.06, 0.55), true, -1.0, true)
	if clock < STARTUP_TIME and not wreck:
		var t := clock / STARTUP_TIME
		var radius := RADIUS + 90.0 * (1.0 - pow(1.0 - t, 3.0))
		draw_arc(Vector2.ZERO, radius, 0, TAU, 120, Color(ENERGY, (1.0 - t) * 0.58), 2.5, true)
	if locked_side >= 0:
		_draw_lanes()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * DRAW_SCALE)
	draw_circle(Vector2.ZERO, BODY_RADIUS + 2.0, seam, true, -1.0, true)
	draw_circle(Vector2.ZERO, BODY_RADIUS, rim, true, -1.0, true)
	# Staggered armor plates are bolted to the moving carrier.
	for i in 18:
		var angle := ring_angle + i * TAU / 18.0
		var axis := Vector2.from_angle(angle)
		var light := 0.5 + 0.5 * axis.dot(Vector2(-0.55, -0.83))
		var panel := rim.lerp(steel, 0.26 + light * 0.68)
		draw_arc(Vector2.ZERO, 87.0, angle - 0.166, angle + 0.166, 14, panel, 12.0, true)
		draw_arc(Vector2.ZERO, 92.1, angle - 0.155, angle + 0.155, 12, panel.lerp(shine, light), 1.7, true)
		draw_arc(Vector2.ZERO, 82.4, angle - 0.16, angle + 0.16, 12, rim.darkened(0.23), 1.4, true)
		var bolt := axis * 87.5
		draw_circle(bolt, 2.7, seam, true, -1.0, true)
		draw_circle(bolt, 1.6, rim.lerp(steel, light), true, -1.0, true)
		draw_line(bolt - axis, bolt + axis, seam, 0.85, true)
	draw_circle(Vector2.ZERO, 81.0, seam, true, -1.0, true)
	draw_arc(Vector2.ZERO, 79.0, 0.0, TAU, 120, rim, 1.5, true)
	# Ten independent lamps mirror the remaining speed, one per water hit.
	for i in SLOW_HITS:
		var start := -PI * 0.5 + i * TAU / SLOW_HITS
		var end := start + TAU / SLOW_HITS
		var lit := i >= water_hits and i < power * SLOW_HITS and not wreck
		var energy := GAMMA if locked_side >= 0 else ENERGY
		var pulse := 0.82 + 0.14 * sin(clock * 3.2 + i * 0.4)
		var color := rim.darkened(0.48)
		if lit:
			color = color.lerp(energy, pulse)
			draw_arc(Vector2.ZERO, 75.0, start, end, 16, Color(energy, 0.14), 7.0, true)
		draw_arc(Vector2.ZERO, 75.0, start + 0.035, end - 0.035, 18, color, 3.4, true)
	draw_arc(Vector2.ZERO, 69.8, 0.0, TAU, 128, rim, 2.5, true)
	draw_arc(Vector2.ZERO, 69.8, PI * 0.96, PI * 1.65, 54, steel, 1.5, true)
	for side in SIDE_ANGLES.size():
		_draw_mounts(side, steel, seam, shine, power)
	draw_set_transform(Vector2.ZERO)
	if hit_left > 0.0:
		_draw_impact()
	if wreck and rust_elapsed < RUST_TIME:
		_draw_shutdown()

func _draw_mounts(side: int, steel: Color, seam: Color, shine: Color, power: float) -> void:
	var hot := side == locked_side
	var charge := 1.0 - charge_left / CHARGE_TIME if hot else 0.0
	var accent := GAMMA.lerp(Color.WHITE, charge * 0.8) if hot else Color("ad84f4")
	for index in BARREL_ANGLES[side].size():
		var direction := side_direction(side, BARREL_ANGLES[side][index])
		var heading := direction.angle()
		var mount := direction * BARREL_ROOT * DRAW_SCALE
		var remaining: float = recoil[side][index]
		var elapsed := RECOIL_TIME - remaining
		var kick := sin(elapsed * 29.0) * exp(-elapsed * 10.0) * 10.0 if remaining > 0.0 else 0.0
		# The fixed socket stays entirely outside the central plate, even in recoil.
		draw_set_transform(mount, heading, Vector2.ONE * DRAW_SCALE)
		draw_rect(Rect2(-8, -10.5, 18, 21), seam)
		draw_rect(Rect2(-6, -8.5, 13, 17), steel.darkened(0.26))
		draw_rect(Rect2(-5, -6.5, 3, 13), seam.lerp(Color("ffb762"), power))
		draw_rect(Rect2(1, -6, 14, 12), seam)
		draw_set_transform(mount - direction * kick * DRAW_SCALE, heading, Vector2.ONE * DRAW_SCALE)
		var shell := PackedVector2Array([
			Vector2(5,-6), Vector2(16,-9), Vector2(23,-13), Vector2(30,-11),
			Vector2(30,11), Vector2(23,13), Vector2(16,9), Vector2(5,6), Vector2(5,-6),
		])
		draw_colored_polygon(shell, steel)
		draw_polyline(shell, seam, 2.7, true)
		draw_line(Vector2(8,-4), Vector2(22,-9), shine, 1.7, true)
		draw_line(Vector2(8,4), Vector2(22,9), steel.darkened(0.32), 2.0, true)
		draw_rect(Rect2(10,-2.6,12,5.2), seam)
		draw_rect(Rect2(11,-1.3,11,2.6), seam.lerp(accent, power))
		draw_rect(Rect2(22,-10,5.5,20), seam)
		draw_rect(Rect2(24,-7,2,14), seam.lerp(accent, power))
		if hot or elapsed < 0.16:
			var intensity := 0.22 + 0.78 * charge if hot else 1.0 - elapsed / 0.16
			var mouth := Vector2(BARREL_LENGTH, 0)
			draw_circle(mouth, 19.0 * intensity, Color(GAMMA, intensity * 0.24), true, -1.0, true)
			draw_circle(mouth, 8.0 * intensity, Color("f5d6ff"), true, -1.0, true)
			draw_circle(mouth, 4.5 * intensity, Color.WHITE, true, -1.0, true)

func _draw_lanes() -> void:
	var t := 1.0 - charge_left / CHARGE_TIME
	for offset: float in BARREL_ANGLES[locked_side]:
		var axis := side_direction(locked_side, offset)
		draw_set_transform(axis * MUZZLE_DISTANCE, axis.angle())
		# The width marks the actual gamma diameter and the end extends past the viewport.
		draw_rect(Rect2(0, -16, 1600, 32), Color(GAMMA, 0.055 + t * 0.065))
		for y in [-16, 16]:
			draw_line(Vector2(0,y), Vector2(1600,y), Color(GAMMA, 0.12 + t * 0.30), 1.2, true)
		draw_dashed_line(Vector2.ZERO, Vector2(1600, 0), Color(GAMMA, 0.46 + t * 0.42), 1.8, 11.0, true, true)
		for index in 12:
			var tip := Vector2(22 + fmod(t * 240.0, 120.0) + index * 120, 0)
			draw_polyline(PackedVector2Array([tip - Vector2(8,7), tip, tip - Vector2(8,-7)]), Color("f7daff"), 2.0, true)
	draw_set_transform(Vector2.ZERO)

func _draw_impact() -> void:
	var t := 1.0 - hit_left / HIT_TIME
	var color := Color("90edff") if hit_is_water else Color("ffd694")
	var edge := hit_normal * RADIUS
	draw_arc(edge, 5 + t * 44, 0, TAU, 40, Color(color, (1.0 - t) * 0.8), 3.0 - t * 2.0, true)
	for i in 13:
		var axis := hit_normal.rotated((i - 6) * 0.24)
		var distance := (25 + i * 47 % 52) * (1.0 - pow(1.0 - t, 3.0))
		var tip := edge + axis * distance + Vector2.UP * t * t * 24.0
		draw_line(tip - axis * (1.0 - t) * 9.0, tip, Color(color, 1.0 - t), 2.8, true)

func _draw_shutdown() -> void:
	# Several staggered wisps and flecks leave the joints as the metal seizes.
	for i in 38:
		var t := (rust_elapsed - i * 0.10) / 1.15
		if t < 0.0 or t > 1.0:
			continue
		var axis := Vector2.from_angle(i * 2.4)
		var at := axis * (RADIUS + 45.0 * t) + Vector2.UP * (t * t * 75.0)
		var opacity := sin(t * PI)
		draw_circle(at, 6.0 + 20.0 * t, Color(0.7, 0.84, 0.95, opacity * 0.14), true, -1.0, true)
		draw_line(at + axis * 5, at + axis * 12, Color(1.0, 0.65, 0.30, opacity * 0.8), 2.4, true)
