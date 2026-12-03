extends Node2D

const Atom = preload("res://scripts/atom.gd")
const BUBBLE_RADIUS := 68.0
const BUBBLE_RECHARGE := 5.0
const BOND_DELAY := 1.0
const DRIFT_SPEED := 65.0
const BRAKING := 610.0
const BOND_WIDTH := 5.0
const SHAPE := [Vector2(21, 0), Vector2(-26, -40), Vector2(-26, 40)]
const TINT := Color("82ebdb")

var atoms: Array[Atom] = []
var offsets := PackedVector2Array()
var bonds: Array[bool] = [true, true]
var bubble_ready_in := 0.0
var break_in := -1.0
var direction := Vector2.RIGHT
var speed := 0.0
var previous_position := Vector2.ZERO
var motion := Vector2.ZERO

func launch(particles: Array[Atom], heading: Vector2, launch_speed: float) -> void:
	direction = heading
	speed = launch_speed
	previous_position = position
	for index in particles.size():
		var atom := particles[index]
		atom.reparent(self)
		atom.rotation = 0.0
		atom.scale = Vector2.ONE
		atom.z_index = 0
		var offset: Vector2 = SHAPE[index].rotated(heading.angle())
		atom.position = offset
		offsets.append(offset)
		atoms.append(atom)

func advance(delta: float, arena_size: Vector2) -> void:
	previous_position = position
	var next_speed := move_toward(speed, DRIFT_SPEED, BRAKING * delta)
	var braking_time := minf(delta, (speed - next_speed) / BRAKING)
	var travel := (speed + next_speed) * 0.5 * braking_time + next_speed * (delta - braking_time)
	var padding := Vector2.ONE * BUBBLE_RADIUS
	position = (position + direction * travel).clamp(padding, arena_size - padding)
	motion = position - previous_position
	speed = next_speed
	bubble_ready_in = maxf(0.0, bubble_ready_in - delta)
	if break_in >= 0.0:
		break_in = maxf(0.0, break_in - delta)
	queue_redraw()

func has_bubble() -> bool:
	return bubble_ready_in <= 0.0 and break_in < 0.0

func is_bound(index: int) -> bool:
	return (bonds[0] or bonds[1]) if index == 0 else bonds[index - 1]

func begin_breakdown() -> void:
	if break_in < 0.0:
		break_in = BOND_DELAY
	queue_redraw()

func find_collision(gamma_position: Vector2, gamma_motion: Vector2, gamma_radius: float) -> Dictionary:
	var start := gamma_position - previous_position
	var movement := gamma_motion - motion
	if has_bubble():
		var bubble_time := _circle_entry(start, movement, BUBBLE_RADIUS + gamma_radius)
		return {"kind": "bubble", "index": -1, "time": bubble_time} if bubble_time <= 1.0 else {}
	var best := INF
	var result := {}
	for index in atoms.size():
		if not is_instance_valid(atoms[index]):
			continue
		var time := _circle_entry(start - offsets[index], movement, Atom.RADIUS + gamma_radius)
		if time <= 1.0 and time < best:
			best = time
			result = {"kind": "atom", "index": index, "time": time}
	for index in bonds.size():
		if not bonds[index]:
			continue
		var bond := offsets[index + 1] - offsets[0]
		var time := _bond_entry(start - offsets[0], movement, bond, gamma_radius + BOND_WIDTH * 0.5)
		if time <= 1.0 and time < best:
			best = time
			result = {"kind": "bond", "index": index, "time": time}
	return result

func _circle_entry(start: Vector2, movement: Vector2, radius: float) -> float:
	if start.length_squared() <= radius * radius:
		return 0.0
	var time := Geometry2D.segment_intersects_circle(start, start + movement, Vector2.ZERO, radius)
	return INF if time < 0.0 else time

func _bond_entry(start: Vector2, movement: Vector2, bond: Vector2, half_width: float) -> float:
	var local_start := start.rotated(-bond.angle())
	var local_motion := movement.rotated(-bond.angle())
	var limits := Vector2(bond.length(), half_width)
	if Rect2(Vector2(0, -half_width), Vector2(limits.x, 2.0 * half_width)).has_point(local_start):
		return 0.0
	if local_motion.is_zero_approx():
		return INF
	var corners := [Vector2(0, -half_width), Vector2(limits.x, -half_width), limits, Vector2(0, half_width)]
	var earliest := INF
	for i in corners.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(local_start, local_start + local_motion, corners[i], corners[(i + 1) % corners.size()])
		if hit != null:
			earliest = minf(earliest, local_start.distance_to(hit) / local_motion.length())
	return earliest

func _draw() -> void:
	for index in bonds.size():
		if not bonds[index]:
			continue
		draw_line(offsets[0], offsets[index + 1], Color("254053"), BOND_WIDTH + 2.0, true)
		draw_line(offsets[0], offsets[index + 1], Color("a9e3ed"), BOND_WIDTH - 1.0, true)
	if has_bubble():
		draw_circle(Vector2.ZERO, BUBBLE_RADIUS, Color(TINT, 0.095), true, -1.0, true)
		draw_arc(Vector2.ZERO, BUBBLE_RADIUS, 0.0, TAU, 56, Color(TINT, 0.85), 2.5, true)
		draw_arc(Vector2.ZERO, BUBBLE_RADIUS - 5.0, PI * 1.12, PI * 1.55, 16, Color("d7fff2"), 2.2, true)
