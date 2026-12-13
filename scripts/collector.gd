extends Node2D

const Bag = preload("res://scripts/collection_bag.gd")
const WeaponArt = preload("res://scripts/weapon_art.gd")
const RADIUS := 22.0
const SPEED := 255.0
const INTAKE_OFFSET := WeaponArt.INTAKE_OFFSET
const INTAKE_HALF_WIDTH := WeaponArt.INTAKE_HALF_WIDTH
const WATER_DEPLOY_TIME := 0.5
const SIDE_BRUSH_HUB := Vector2(9.0, 20.0)
const SUCTION_RANGE := 168.0
const SUCTION_HALF_ANGLE := PI / 4.0
const SUCTION_PARTICLE_SPEED := 360.0
const SUCTION_PARTICLE_INTERVAL := 0.075
const MAX_SUCTION_PARTICLES := 14
const BAG_OFFSET := Vector2(-77.0, 0.0)
const EDGE_MARGIN := RADIUS + 8.0
const BAG_EDGE_MARGIN := Bag.RADIUS + 5.0
const HOOK_MOUNT := Vector2(7.0, 20.0)
const HOOK_REST := Vector2(15.0, 29.0)
const HOOK_OUTLINE := Color("3b2453")
const HOOK_COLORS := [Color("9352b1"), Color("c278d5"), Color("a050be")]
const BLINK_DURATION := 0.42
const BLINK_TINT := Color("78d9ee")
const BARRIER_EMITTER_PATH := "res://assets/robot_barrier_emitter.svg"
const BLINK_DAGGER_PATH := "res://assets/robot_blink_dagger.svg"
const BARRIER_EMITTER_BOUNDS := Rect2(-28, -28, 56, 56)
const BLINK_DAGGER_BOUNDS := Rect2(-2, -43, 56, 40)
static var barrier_emitter: Texture2D
static var blink_dagger: Texture2D

var heading := 0.0
var arena_size := Vector2.ZERO
var drawing_scale := 1.0
var suction_enabled := true
var suction_multiplier := 1.0
class SuctionTrail:
	var particles := PackedVector2Array()
	var emit_in := 0.0

var suction_trails: Dictionary[int, SuctionTrail] = {}
var hook_equipped := false
var water_cannon_equipped := false
var water_extension := 0.0
var blink_equipped := false
var barrier_cap_visible := false
var hook_casting := false
var hook_hand_position := Vector2.ZERO
var hook_hand_heading := 0.0
var hook_openness := 0.25
var pulse_radius := 0.0
var pulse_fraction := 0.0
var shielded := false
var bag: Bag
var blink_origin := Vector2.ZERO
var blink_heading := 0.0
var blink_bag_offset := BAG_OFFSET
var blink_elapsed := BLINK_DURATION

func _ready() -> void:
	bag = Bag.new()
	bag.position = BAG_OFFSET
	bag.show_behind_parent = true
	add_child(bag)

func aim_at(point: Vector2) -> void:
	var offset := point - position
	if not offset.is_zero_approx():
		heading = offset.angle()
		_position_bag()
		queue_redraw()

func set_ability_equipment(mode: String, barrier_expanded := false) -> void:
	hook_equipped = mode == "hook"
	blink_equipped = mode == "blink"
	barrier_cap_visible = mode == "barrier" and not barrier_expanded
	if barrier_cap_visible and barrier_emitter == null:
		barrier_emitter = _load_equipment_svg(BARRIER_EMITTER_PATH)
	if blink_equipped and blink_dagger == null:
		blink_dagger = _load_equipment_svg(BLINK_DAGGER_PATH)
	queue_redraw()

func set_water_cannon(equipped: bool, animated := false) -> void:
	water_cannon_equipped = equipped
	if not animated:
		water_extension = float(equipped)
	queue_redraw()

func water_cannon_moving() -> bool:
	return water_extension != float(water_cannon_equipped)

func advance_water_cannon(delta: float) -> void:
	if not water_cannon_moving():
		return
	var target := float(water_cannon_equipped)
	water_extension = move_toward(water_extension, target, delta / WATER_DEPLOY_TIME)
	if absf(water_extension - target) < 0.00001:
		water_extension = target
	queue_redraw()

static func _load_equipment_svg(path: String) -> Texture2D:
	if ResourceLoader.exists(path, "Texture2D"):
		return load(path) as Texture2D
	# The desktop shortcut also runs source checkouts before an editor import.
	var source := Image.new()
	if source.load_svg_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
		return ImageTexture.create_from_image(source)
	return null

func intake_position() -> Vector2:
	return position + Vector2.from_angle(heading) * INTAKE_OFFSET

func suction_velocity(point: Vector2) -> Vector2:
	if not suction_enabled:
		return Vector2.ZERO
	var offset := point - intake_position()
	var distance := offset.length()
	if distance == 0.0 or distance > SUCTION_RANGE:
		return Vector2.ZERO
	var direction := offset / distance
	if direction.dot(Vector2.from_angle(heading)) < cos(SUCTION_HALF_ANGLE):
		return Vector2.ZERO
	var proximity := 1.0 - distance / SUCTION_RANGE
	return -direction * lerpf(30.0, 660.0, proximity * proximity) * suction_multiplier

func advance_suction_particles(delta: float, sources: Dictionary[int, Vector2]) -> void:
	for id in suction_trails.keys():
		if not sources.has(id):
			suction_trails.erase(id)
	var intake := intake_position()
	for id in sources:
		if not suction_trails.has(id):
			suction_trails[id] = SuctionTrail.new()
		_step_suction_trail(suction_trails[id], intake, sources[id], delta)

func _step_suction_trail(trail: SuctionTrail, intake: Vector2, source: Vector2, delta: float) -> void:
	for index in range(trail.particles.size() - 1, -1, -1):
		var point := trail.particles[index]
		if point.distance_squared_to(intake) > (SUCTION_RANGE + 32.0) ** 2:
			trail.particles.remove_at(index)
			continue
		point = point.move_toward(intake, SUCTION_PARTICLE_SPEED * delta)
		if point.distance_squared_to(intake) < 4.0 ** 2:
			trail.particles.remove_at(index)
		else:
			trail.particles[index] = point
	trail.emit_in -= delta
	if trail.emit_in > 0.0 and not trail.particles.is_empty():
		return
	trail.emit_in = SUCTION_PARTICLE_INTERVAL
	var direction := intake.direction_to(source)
	for side in range(-1, 2, 2):
		if trail.particles.size() >= MAX_SUCTION_PARTICLES:
			break
		var offset := direction.orthogonal() * side * randf_range(4.0, 12.0)
		trail.particles.append(source + direction * randf_range(8.0, 25.0) + offset)

func hook_rest_offset() -> Vector2:
	return HOOK_REST.rotated(heading)

func reaches_intake(point: Vector2, radius: float) -> bool:
	var forward := Vector2.from_angle(heading)
	var offset := point - position
	return (
		offset.dot(forward) >= INTAKE_OFFSET - radius * 0.5
		and offset.distance_squared_to(forward * INTAKE_OFFSET) <= (INTAKE_HALF_WIDTH + radius) ** 2
	)

func move_in_arena(direction: Vector2, delta: float) -> void:
	position += direction.limit_length() * SPEED * delta
	var padding := Vector2.ONE * EDGE_MARGIN
	position = position.clamp(padding, arena_size - padding)
	_position_bag()

func _position_bag() -> void:
	var offset := BAG_OFFSET.rotated(heading)
	if not arena_size.is_zero_approx():
		var padding := Vector2.ONE * BAG_EDGE_MARGIN
		offset = _fit_bag_offset(offset, padding, arena_size - padding)
	bag.position = offset
	bag.rotation = (-offset).angle()

func _fit_bag_offset(preferred: Vector2, minimum: Vector2, maximum: Vector2) -> Vector2:
	var desired := position + preferred
	var clamped := desired.clamp(minimum, maximum)
	if desired == clamped:
		return preferred
	# Find the closest legal attachment angle where the tether circle meets a wall.
	var best := clamped - position
	var best_distance := INF
	for axis in [Vector2.AXIS_X, Vector2.AXIS_Y]:
		var other_axis: int = 1 - axis
		for boundary in [minimum[axis], maximum[axis]]:
			var wall_offset: float = boundary - position[axis]
			var other_squared := BAG_OFFSET.length_squared() - wall_offset * wall_offset
			if other_squared < 0.0:
				continue
			for side in [-1.0, 1.0]:
				var candidate := Vector2.ZERO
				candidate[axis] = wall_offset
				candidate[other_axis] = side * sqrt(other_squared)
				var coordinate: float = position[other_axis] + candidate[other_axis]
				if coordinate < minimum[other_axis] or coordinate > maximum[other_axis]:
					continue
				var distance := candidate.distance_squared_to(preferred)
				if is_equal_approx(distance, best_distance):
					if candidate.distance_squared_to(bag.position) < best.distance_squared_to(bag.position):
						best = candidate
				elif distance < best_distance:
					best = candidate
					best_distance = distance
	return best

func start_blink(origin: Vector2, previous_bag_offset: Vector2) -> void:
	if origin.is_equal_approx(position):
		return
	blink_origin = origin
	blink_heading = heading
	blink_bag_offset = previous_bag_offset
	blink_elapsed = 0.0
	bag.modulate.a = 0.22
	queue_redraw()

func advance_blink(delta: float) -> void:
	if blink_elapsed >= BLINK_DURATION:
		return
	blink_elapsed = minf(BLINK_DURATION, blink_elapsed + delta)
	bag.modulate.a = lerpf(0.22, 1.0, smoothstep(0.0, BLINK_DURATION, blink_elapsed))
	queue_redraw()

func _draw() -> void:
	_draw_suction_particles()
	if pulse_fraction > 0.0:
		draw_arc(Vector2.ZERO, lerpf(pulse_radius, 22.0, pulse_fraction), 0.0, TAU, 96, Color(0.53, 0.96, 0.88, pulse_fraction), 2.5, true)
	if shielded:
		draw_arc(bag.position, Bag.RADIUS + 5.0, 0.0, TAU, 64, Color(Color("72eac5"), bag.modulate.a), 2.5, true)
	if blink_elapsed < BLINK_DURATION:
		_draw_blink()
	else:
		_draw_chassis(Vector2.ZERO, heading, 1.0, 0.0, 1.0)
	if hook_equipped or hook_casting:
		_draw_hook()

func _draw_blink() -> void:
	var fraction := blink_elapsed / BLINK_DURATION
	var exchange := smoothstep(0.0, 1.0, fraction)
	var origin := blink_origin - position
	var direction := (-origin).normalized()
	var normal := direction.orthogonal()
	var head := origin.lerp(Vector2.ZERO, exchange)
	var brightness := sin(PI * fraction)
	for lane in range(-1, 2):
		var line_color := Color(BLINK_TINT, brightness * (0.82 if lane == 0 else 0.55))
		var length := 0.24 if lane == 0 else 0.18
		var tail := origin.lerp(Vector2.ZERO, maxf(0.0, exchange - length))
		draw_line(tail + normal * lane * 14.0, head + normal * lane * 9.0, line_color, 2.4 if lane == 0 else 1.6, true)
	var departure_scale := lerpf(1.0, 0.16, exchange)
	var departure_alpha := 1.0 - smoothstep(0.44, 1.0, fraction)
	var departure_ghost := smoothstep(0.08, 0.66, fraction)
	var bag_origin := origin + blink_bag_offset * departure_scale
	draw_circle(bag_origin, Bag.RADIUS * departure_scale, Color(BLINK_TINT, departure_alpha * 0.12), true, -1, true)
	draw_arc(bag_origin, Bag.RADIUS * departure_scale, 0.0, TAU, 48, Color(BLINK_TINT, departure_alpha * 0.48), 1.7, true)
	_draw_chassis(origin, blink_heading, departure_scale, departure_ghost, departure_alpha)
	var arrival_ghost := 1.0 - smoothstep(0.32, 0.96, fraction)
	_draw_chassis(Vector2.ZERO, heading, lerpf(0.16, 1.0, exchange), arrival_ghost, lerpf(0.68, 1.0, exchange))

func _chassis_color(base: Color, ghost: float, opacity: float) -> Color:
	var tinted := base.lerp(BLINK_TINT, ghost * 0.75)
	tinted.a = base.a * opacity
	return tinted

# Size the geometry before drawing so antialiasing stays sharp in the garage.
func _draw_body_circle(center: Vector2, radius: float, color: Color) -> void:
	draw_circle(center * drawing_scale, radius * drawing_scale, color, true, -1.0, true)

func _draw_body_line(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	draw_line(from * drawing_scale, to * drawing_scale, color, width * drawing_scale, true)

func _draw_chassis(center: Vector2, angle: float, scale_amount: float, ghost: float, opacity: float) -> void:
	draw_set_transform(center, angle, Vector2.ONE * scale_amount)
	_draw_body_circle(Vector2(1, 3).rotated(-angle), RADIUS + 2.0, Color(0.02, 0.04, 0.08, 0.65 * opacity))
	# Low circular chassis, side brush and raised navigation sensor.
	for side in [-1.0, 1.0]:
		var hub := Vector2(SIDE_BRUSH_HUB.x, side * SIDE_BRUSH_HUB.y)
		for step in 3:
			var bristle := Vector2.from_angle(side * PI / 2.0 + (step - 1) * 0.65)
			_draw_body_line(hub, hub + bristle * 7.0, _chassis_color(Color("8f9da0"), ghost, opacity), 1.5)
		_draw_body_circle(hub, 3.0, _chassis_color(Color("46596a"), ghost, opacity))
	_draw_body_circle(Vector2.ZERO, RADIUS, _chassis_color(Color("172835"), ghost, opacity))
	_draw_body_circle(Vector2(-1, -1), RADIUS - 3.0, _chassis_color(Color("cfdfdf"), ghost, opacity))
	draw_arc(
		Vector2(-1, -1) * drawing_scale, (RADIUS - 4.0) * drawing_scale, PI * 0.65, PI * 1.43,
		ceili(32 * drawing_scale), _chassis_color(Color("f3faf2"), ghost, opacity), 1.5 * drawing_scale, true
	)
	_draw_body_circle(Vector2(-7, -2), 8.0, _chassis_color(Color("586d76"), ghost, opacity))
	_draw_body_circle(Vector2(-7, -3), 6.1, _chassis_color(Color("223a46"), ghost, opacity))
	_draw_body_circle(Vector2(-9, -5), 2.0, _chassis_color(Color("a0c9c6"), ghost, opacity))
	_draw_body_line(Vector2(4, -6), Vector2(4, 6), _chassis_color(Color("738c94"), ghost, opacity), 1.0)

	WeaponArt.draw(self, Vector2.ZERO, drawing_scale, water_extension, suction_enabled, _chassis_color.bind(ghost, opacity))
	if ghost > 0.0:
		draw_arc(Vector2.ZERO, (RADIUS + 1.0) * drawing_scale, 0.0, TAU, 48, Color(BLINK_TINT, ghost * opacity), 1.5 * drawing_scale, true)
	if barrier_cap_visible and barrier_emitter != null:
		_draw_equipment(barrier_emitter, BARRIER_EMITTER_BOUNDS, ghost, opacity)
	if blink_equipped and blink_dagger != null:
		_draw_equipment(blink_dagger, BLINK_DAGGER_BOUNDS, ghost, opacity)
	draw_set_transform(Vector2.ZERO)

func _draw_equipment(texture: Texture2D, bounds: Rect2, ghost: float, opacity: float) -> void:
	var scaled_bounds := Rect2(bounds.position * drawing_scale, bounds.size * drawing_scale)
	draw_texture_rect(texture, scaled_bounds, false, _chassis_color(Color.WHITE, ghost, opacity))

func _draw_suction_particles() -> void:
	var intake := intake_position()
	for trail: SuctionTrail in suction_trails.values():
		for point in trail.particles:
			var offset := point - position
			var direction := intake.direction_to(point)
			var opacity := smoothstep(4.0, 24.0, intake.distance_to(point))
			draw_line(offset, offset + direction * 7.0, Color(1.0, 1.0, 1.0, opacity * 0.55), 1.4, true)
			draw_circle(offset, 1.7, Color(1.0, 1.0, 1.0, opacity * 0.92), true, -1.0, true)

func _draw_hook() -> void:
	var mount := HOOK_MOUNT.rotated(heading)
	var hand := to_local(hook_hand_position) if hook_casting else hook_rest_offset()
	var angle := hook_hand_heading if hook_casting else heading
	var arm := hand - mount
	var normal := arm.normalized().orthogonal()
	var stretch := clampf((arm.length() - 10.0) / 180.0, 0.0, 1.0)
	var strands: Array[PackedVector2Array] = []
	for strand in range(-1, 2):
		var points := PackedVector2Array()
		for step in 19:
			var progress := step / 18.0
			var curve := sin(PI * progress)
			var bow := sin(TAU * progress) * stretch * 8.0
			var separation := strand * (2.5 + curve * 14.0 * stretch)
			points.append((mount.lerp(hand, progress) + normal * (bow + separation)) * drawing_scale)
		strands.append(points)
		draw_polyline(points, HOOK_OUTLINE, 7.0 * drawing_scale, true)
	for index in strands.size():
		draw_polyline(strands[index], HOOK_COLORS[index], 4.0 * drawing_scale, true)
	_draw_body_circle(mount, 6.0, HOOK_OUTLINE)
	_draw_body_circle(mount, 3.7, HOOK_COLORS[0])

	draw_set_transform(hand * drawing_scale, angle)
	var fingers: Array[PackedVector2Array] = []
	for side: float in [-1.0, 1.0]:
		var spread := side * lerpf(5.5, 12.0, hook_openness)
		fingers.append(PackedVector2Array([Vector2(4.0, side * 4.0), Vector2(10.0, spread), Vector2(15.0, spread - side * 2.0)]))
	fingers.append(PackedVector2Array([Vector2(5.0, 0.0), Vector2(12.0, -1.0), Vector2(16.0 + hook_openness * 3.0, -1.0)]))
	for finger in fingers:
		_draw_hook_finger(finger, HOOK_OUTLINE, 7.5)
	var palm := Vector2(1.0, 0.0)
	_draw_body_circle(palm, 8.0, HOOK_OUTLINE)
	for finger in fingers:
		_draw_hook_finger(finger, HOOK_COLORS[2], 5.0)
	_draw_body_circle(palm, 6.3, HOOK_COLORS[0])
	draw_arc(palm * drawing_scale, 5.2 * drawing_scale, PI, TAU * 0.82, ceili(10 * drawing_scale), HOOK_COLORS[1], 1.5 * drawing_scale, true)
	draw_set_transform(Vector2.ZERO)

func _draw_hook_finger(points: PackedVector2Array, color: Color, width: float) -> void:
	var scaled_points := PackedVector2Array()
	for point in points:
		scaled_points.append(point * drawing_scale)
	draw_polyline(scaled_points, color, width * drawing_scale, true)
	for point in points:
		_draw_body_circle(point, width * 0.5, color)
