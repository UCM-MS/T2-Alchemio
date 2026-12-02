extends Node2D
signal cargo_changed(atoms: Array[Dictionary], capacity: int)
signal collection_finished(atoms: Array[Dictionary])
signal health_changed(lives: int)
signal robot_destroyed
signal ammo_selected(index: int)
const Catalog = preload("res://scripts/catalog.gd")
const UI = preload("res://scripts/workspace_ui.gd")
const Atom = preload("res://scripts/atom.gd")
const AtomImpact = preload("res://scripts/atom_impact.gd")
const Collector = preload("res://scripts/collector.gd")
const Ball = preload("res://scripts/collection_ball.gd")
const Bag = preload("res://scripts/collection_bag.gd")
const Pickup = preload("res://scripts/collection_pickup.gd")
const Abilities = preload("res://scripts/robot_abilities.gd")
const TutorialContent = preload("res://scripts/tutorial_content.gd")
const WORLD_SIZE := Vector2(2600, 1800)
const TUTORIAL_WORLD_SIZE := Vector2(1280, 720)
const GAS_SPEED := 155.0
const ESCAPE_COOLDOWN := 0.85
const SUCTION_BRAKING := 280.0
const SUCTION_ACCELERATION := 1100.0
const MAX_LIVES := 5
const PICKUP_RESPAWN_TIME := 18.0
const BALL_SPEED_UP_INTERVAL := 10.0
const BALL_SPEED_UP_STEP := 0.08
const BALL_SPAWN_RATE_PER_SECOND := 0.015
const MAX_BALL_SPAWN_RATE := 3.0
const HOOK_CAST_TIME := 1.05
const HOOK_GRIP_TIME := 0.13
const HOOK_PULL_TIME := 0.85
const HOOK_STOW_TIME := 0.42
const HOOK_DROP_DISTANCE := 102.0
const HOOK_RELEASE_SPEED := 32.0
const SHOT_LOAD_TIME := 0.24
const SHOT_SPEED := 530.0
const SHOT_BRAKE_AFTER := 145.0
const SHOT_BRAKING := 610.0
class AtomShot:
	var atom: Atom
	var bag_origin := Vector2.ZERO
	var direction := Vector2.RIGHT
	var loaded_time := 0.0
	var distance := 0.0

enum HookPhase { IDLE, CAST, GRIP, PULL, STOW }
var collector: Collector
var camera: Camera2D
var free_atoms: Dictionary = {}
var cargo: Array[Dictionary] = []
var capacity: int
var active := true:
	set(value):
		active = value
		_sync_gamma_audio()
var lives := MAX_LIVES
var collection_time := 0.0
var ball_speed_multiplier := 1.0
var ammo_index := 0
var shots: Array[AtomShot] = []
var available_elements: Array[String] = ["H", "O"]
var tutorial_mode := false
var arena_size := WORLD_SIZE
var balls: Array[Ball] = []
var pickups: Array[Pickup] = []
var ball_spawn_in: float
var robot_module := ""
var controls_blocked := false:
	set(value):
		controls_blocked = value
		_sync_gamma_audio()
var ability_cooldown := 0.0
var ability_cooldown_total := Abilities.COOLDOWN
var boost_left := 0.0
var shield_left := 0.0
var pulse_left := 0.0
var hook_phase := HookPhase.IDLE
var hook_tip := Vector2.ZERO
var hook_direction := Vector2.ZERO
var hook_distance_left := 0.0
var hook_cast_speed := 0.0
var hook_width := 0.0
var hook_elapsed := 0.0
var hook_retract_start := Vector2.ZERO
var hook_grip_offset := Vector2.ZERO
var hook_target: Node2D
var hook_stow_duration := HOOK_STOW_TIME
var hook_stow_openness := 0.25

func _ready() -> void:
	var data: Dictionary = Catalog.load_data()
	if tutorial_mode:
		arena_size = TUTORIAL_WORLD_SIZE
		available_elements = ["O"]
	capacity = TutorialContent.OXYGEN_ATOMS if tutorial_mode else int(data["collection"]["capacity"])
	collector = Collector.new()
	collector.name = "Collector"
	collector.arena_size = arena_size
	collector.position = arena_size / 2
	add_child(collector)
	collector.z_index = 1
	var listener := AudioListener2D.new()
	collector.add_child(listener)
	listener.make_current()
	ball_spawn_in = randf_range(4.0, 6.0)
	camera = Camera2D.new()
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(arena_size.x)
	camera.limit_bottom = int(arena_size.y)
	collector.add_child(camera)
	if tutorial_mode:
		_spawn_tutorial_atoms(data.elements)
	else:
		_spawn_regular_atoms(data.elements)
		_add_pickup(Pickup.Kind.BAG, Vector2(-216, -94))
		_add_pickup(Pickup.Kind.HEAL, Vector2(224, 118))
	cargo_changed.emit(cargo.duplicate(true), capacity)
	health_changed.emit(lives)
	queue_redraw()

func _spawn_tutorial_atoms(elements: Array) -> void:
	var oxygen: Dictionary
	for element in elements:
		if element.id == "O":
			oxygen = element
			break
	var offsets := [Vector2(132, -50), Vector2(-177, -74), Vector2(0, 145)]
	var drifts := [Vector2(12, -28), Vector2(-19, 20), Vector2(24, 15)]
	for i in TutorialContent.OXYGEN_ATOMS:
		var atom := Atom.new()
		atom.configure(i, oxygen)
		atom.position = collector.position + offsets[i]
		atom.velocity = drifts[i]
		add_child(atom)
		free_atoms[i] = atom

func _spawn_regular_atoms(elements: Array) -> void:
	# Spawn in world coordinates, independently of the window and camera.
	for i in 48:
		var atom := Atom.new()
		atom.configure(i, elements[i % 2])
		atom.position = Vector2(220 + (i % 8) * 305, 200 + floori(i / 8.0) * 280)
		# Lighter particles drift faster at the same temperature.
		var speed := GAS_SPEED * randf_range(0.85, 1.15) / sqrt(atom.relative_mass)
		atom.velocity = Vector2.from_angle(randf_range(0.0, TAU)) * speed
		add_child(atom)
		free_atoms[i] = atom
	# One nearby choice of each element; neither touches the starting collector.
	free_atoms[0].position = collector.position + Vector2(110, -15)
	free_atoms[1].position = collector.position + Vector2(-110, 15)
	free_atoms[0].velocity = Vector2(0.16, -1.0).normalized() * free_atoms[0].velocity.length()
	free_atoms[1].velocity = Vector2(-0.16, 1.0).normalized() * free_atoms[1].velocity.length()
	for element in elements:
		if element.id != "C" or element.id not in available_elements:
			continue
		var origin := Vector2(330, 325)
		var first_id := free_atoms.size()
		for i in 24:
			var atom := Atom.new()
			atom.configure(first_id + i, element)
			atom.position = origin + Vector2((i % 8) * 290, floori(i / 8.0) * 430)
			add_child(atom)
			free_atoms[first_id + i] = atom
		free_atoms[first_id].position = collector.position + Vector2(0, 130)

func handle_map_input(event: InputEvent) -> void:
	if not active or controls_blocked or tutorial_mode:
		return
	if not event is InputEventMouseButton or not event.pressed or event.canceled or cargo.is_empty():
		return
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
			ammo_index = posmod(ammo_index + step, cargo.size())
			ammo_selected.emit(ammo_index)
		MOUSE_BUTTON_LEFT:
			collector.aim_at(get_global_transform_with_canvas().affine_inverse() * event.position)
			fire_selected_atom()

func fire_selected_atom() -> bool:
	if not active or controls_blocked or tutorial_mode or cargo.is_empty():
		return false
	var bag := collector.bag
	var atom := bag.take_atom(cargo[ammo_index].id)
	if atom == null:
		return false
	var shot := AtomShot.new()
	shot.atom = atom
	shot.bag_origin = atom.position
	shot.direction = Vector2.from_angle(collector.heading)
	atom.reparent(self)
	atom.global_rotation = 0.0
	atom.z_index = 3
	shots.append(shot)
	_remove_cargo_at(ammo_index)
	cargo_changed.emit(cargo.duplicate(true), capacity)
	return true

func _remove_cargo_at(index: int) -> void:
	cargo.remove_at(index)
	if index < ammo_index:
		ammo_index -= 1
	ammo_index = clampi(ammo_index, 0, maxi(0, cargo.size() - 1))
	collector.suction_enabled = true

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		if active and not controls_blocked and not robot_module.is_empty():
			collector.aim_at(get_global_mouse_position())
			activate_ability()
			get_viewport().set_input_as_handled()

func activate_ability() -> bool:
	if not active or controls_blocked or ability_cooldown > 0.0 or not Abilities.MODULES.has(robot_module):
		return false
	var ability: Dictionary = Abilities.MODULES[robot_module]
	if ability.mode == "hook" and hook_phase != HookPhase.IDLE:
		return false
	var forward := Vector2.from_angle(collector.heading)
	ability_cooldown_total = Abilities.cooldown_for(ability)
	ability_cooldown = ability_cooldown_total
	match ability.mode:
		"hook":
			hook_phase = HookPhase.CAST
			hook_elapsed = 0.0
			hook_tip = collector.position + collector.hook_rest_offset()
			hook_direction = forward
			hook_distance_left = ability.reach
			hook_cast_speed = hook_distance_left / HOOK_CAST_TIME
			hook_width = ability.width
		"pulse":
			pulse_left = 0.32
			collector.pulse_radius = ability.radius
			for atom: Atom in free_atoms.values():
				if collector.position.distance_squared_to(atom.position) <= ability.radius ** 2:
					atom.suction_phase = Atom.SuctionPhase.FREE
					if atom.velocity.is_zero_approx():
						atom.velocity = collector.position.direction_to(atom.position) * 115.0
						if atom.velocity.is_zero_approx():
							atom.velocity = forward * 115.0
					else:
						atom.velocity = atom.velocity.rotated(ability.turn) * ability.speed
			for ball in balls:
				if collector.position.distance_squared_to(ball.position) <= ability.radius ** 2:
					if ball.velocity.is_zero_approx():
						ball.velocity = collector.position.direction_to(ball.position) * 145.0 * ability.speed
					else:
						ball.velocity = ball.velocity.rotated(ability.turn) * ability.speed
					ball.queue_redraw()
		"boost":
			boost_left = ability.duration
			collector.suction_multiplier = ability.suction
		"blink":
			var origin := collector.position
			var previous_bag_offset := collector.bag.position
			collector.position += forward * float(ability.reach)
			collector.move_in_arena(Vector2.ZERO, 0.0)
			collector.start_blink(origin, previous_bag_offset)
			shield_left = ability.get("shield", 0.0)
			collector.shielded = shield_left > 0.0
	_refresh_ability_effects()
	return true

func _advance_hook(delta: float) -> void:
	if hook_phase == HookPhase.IDLE:
		return
	hook_elapsed += delta
	match hook_phase:
		HookPhase.CAST:
			var distance := minf(hook_distance_left, delta * hook_cast_speed)
			var next_tip := hook_tip + hook_direction * distance
			hook_target = _find_hook_target(hook_tip, next_tip)
			hook_tip = next_tip
			hook_distance_left -= distance
			if is_instance_valid(hook_target):
				var radius := Atom.RADIUS if hook_target is Atom else Ball.RADIUS
				hook_grip_offset = hook_direction * (radius + 4.0)
				hook_retract_start = hook_target.position - hook_grip_offset
				hook_phase = HookPhase.GRIP
				hook_elapsed = 0.0
			elif hook_distance_left <= 0.0:
				_stow_hook()
		HookPhase.GRIP:
			var fraction := smoothstep(0.0, HOOK_GRIP_TIME, hook_elapsed)
			hook_tip = hook_tip.lerp(hook_retract_start, fraction)
			if hook_elapsed >= HOOK_GRIP_TIME:
				hook_phase = HookPhase.PULL
				hook_elapsed = 0.0
		HookPhase.PULL:
			if not is_instance_valid(hook_target):
				_stow_hook()
				return
			var progress := minf(1.0, hook_elapsed / HOOK_PULL_TIME)
			var fraction := lerpf(smoothstep(0.0, 1.0, progress), progress, 0.12)
			var release_tip := _hook_drop_position() - hook_grip_offset
			hook_tip = hook_retract_start.lerp(release_tip, fraction)
			hook_target.position = hook_tip + hook_grip_offset
			if hook_elapsed >= HOOK_PULL_TIME:
				var direction := hook_retract_start.direction_to(release_tip)
				if direction.is_zero_approx():
					direction = -hook_direction
				if hook_target is Atom:
					var atom := hook_target as Atom
					atom.velocity = direction * HOOK_RELEASE_SPEED
					atom.suction_phase = Atom.SuctionPhase.FREE
					atom.needs_suction_approach = true
				else:
					var ball := hook_target as Ball
					ball.velocity = direction * HOOK_RELEASE_SPEED
					ball.queue_redraw()
				_stow_hook()
		HookPhase.STOW:
			var fraction := smoothstep(0.0, hook_stow_duration, hook_elapsed)
			var rest := collector.position + collector.hook_rest_offset()
			hook_tip = hook_retract_start.lerp(rest, fraction)
			if hook_elapsed >= hook_stow_duration:
				hook_phase = HookPhase.IDLE

func _find_hook_target(start: Vector2, end: Vector2) -> Node2D:
	var nearest: Node2D
	var nearest_distance := start.distance_to(end)
	for particle: Node2D in free_atoms.values() + balls:
		if particle is Atom and (particle as Atom).suction_cooldown > 0.0:
			continue
		var radius := hook_width + (Atom.RADIUS if particle is Atom else Ball.RADIUS)
		var offset := particle.position - start
		var along := offset.dot(hook_direction)
		var side := offset.cross(hook_direction)
		if absf(side) > radius:
			continue
		var half_chord := sqrt(radius * radius - side * side)
		var entry := maxf(0.0, along - half_chord)
		if along + half_chord >= 0.0 and entry <= nearest_distance:
			nearest = particle
			nearest_distance = entry
	return nearest

func _hook_drop_position() -> Vector2:
	var current_offset := hook_retract_start + hook_grip_offset - collector.position
	var distance := clampf(current_offset.length(), 76.0, HOOK_DROP_DISTANCE)
	var drop := collector.position + hook_direction * distance
	var radius := Atom.RADIUS
	if hook_target is Ball:
		radius = Ball.RADIUS
		var bag_center := to_local(collector.bag.global_position)
		if drop.distance_squared_to(bag_center) <= (Bag.RADIUS + Ball.RADIUS + 4.0) ** 2:
			var side := Vector2.from_angle(collector.heading).orthogonal()
			if side.dot(hook_direction) < 0.0:
				side = -side
			drop = collector.position + side * distance
	var padding := Vector2.ONE * radius
	return drop.clamp(padding, arena_size - padding)

func _stow_hook() -> void:
	hook_target = null
	hook_retract_start = hook_tip
	var rest := collector.position + collector.hook_rest_offset()
	hook_stow_duration = clampf(hook_tip.distance_to(rest) / 360.0, HOOK_STOW_TIME, 1.2)
	hook_stow_openness = 1.0 if hook_phase == HookPhase.CAST else 0.05
	hook_elapsed = 0.0
	hook_phase = HookPhase.STOW

func _refresh_ability_effects() -> void:
	var ability: Dictionary = Abilities.MODULES.get(robot_module, {})
	collector.hook_equipped = ability.get("mode") == "hook"
	collector.hook_casting = hook_phase != HookPhase.IDLE
	collector.hook_hand_position = to_global(hook_tip)
	collector.hook_hand_heading = hook_direction.angle()
	collector.hook_openness = 0.25
	match hook_phase:
		HookPhase.CAST:
			collector.hook_openness = lerpf(0.25, 1.0, minf(hook_elapsed / 0.24, 1.0))
		HookPhase.GRIP:
			collector.hook_openness = lerpf(1.0, 0.05, smoothstep(0.0, HOOK_GRIP_TIME, hook_elapsed))
		HookPhase.PULL:
			collector.hook_openness = 0.05
		HookPhase.STOW:
			var fraction := smoothstep(0.0, hook_stow_duration, hook_elapsed)
			collector.hook_hand_heading = lerp_angle(hook_direction.angle(), collector.heading, fraction)
			collector.hook_openness = lerpf(hook_stow_openness, 0.25, fraction)
	collector.pulse_fraction = pulse_left / 0.32
	collector.queue_redraw()

func _physics_process(delta: float) -> void:
	if not active or controls_blocked:
		return
	if not tutorial_mode:
		collection_time += delta
		ball_speed_multiplier = 1.0 + floorf(collection_time / BALL_SPEED_UP_INTERVAL) * BALL_SPEED_UP_STEP
	ability_cooldown = maxf(0.0, ability_cooldown - delta)
	boost_left = maxf(0.0, boost_left - delta)
	shield_left = maxf(0.0, shield_left - delta)
	pulse_left = maxf(0.0, pulse_left - delta)
	collector.shielded = shield_left > 0.0
	if boost_left <= 0.0:
		collector.suction_multiplier = 1.0
	var speed_multiplier := 2.0 if boost_left > 0.0 else 1.0
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var previous_position := collector.position
	collector.move_in_arena(direction, delta * speed_multiplier)
	collector.aim_at(get_global_mouse_position())
	if delta > 0.0:
		collector.advance_blink(delta)
		_advance_hook(delta)
		_advance_free_atoms(delta, collector.position - previous_position)
		_advance_shots(delta)
		_advance_balls(delta)
		if not active:
			return
		_advance_bag(delta)
		_advance_pickups(delta)
		_refresh_ability_effects()
	if cargo.size() >= capacity:
		return
	for id in free_atoms.keys():
		var atom: Atom = free_atoms[id]
		if atom.suction_phase != Atom.SuctionPhase.BRAKING and collector.reaches_intake(atom.position, Atom.RADIUS):
			collect_atom(id)
			if controls_blocked:
				break

func _advance_free_atoms(delta: float, robot_motion: Vector2 = Vector2.ZERO) -> void:
	var suction_sources: Dictionary[int, Vector2] = {}
	var previous_position := collector.position - robot_motion
	for atom: Atom in free_atoms.values():
		if atom == hook_target:
			continue
		atom.suction_cooldown = maxf(0.0, atom.suction_cooldown - delta)
		var airflow := Vector2.ZERO if atom.suction_cooldown > 0.0 else collector.suction_velocity(atom.position)
		if atom.needs_suction_approach:
			# The robot has to close the distance itself; the drifting atom alone cannot start suction.
			var moved_closer := collector.position.distance_squared_to(atom.position) < previous_position.distance_squared_to(atom.position)
			var near_intake := not airflow.is_zero_approx() or collector.reaches_intake(atom.position, Atom.RADIUS)
			if moved_closer and near_intake:
				atom.needs_suction_approach = false
			else:
				airflow = Vector2.ZERO
		if not airflow.is_zero_approx():
			suction_sources[atom.atom_id] = atom.position
			_step_atom_suction(atom, airflow, delta)
		else:
			if atom.suction_phase != Atom.SuctionPhase.FREE:
				atom.suction_phase = Atom.SuctionPhase.RELEASED
			atom.position += atom.velocity * delta
			if atom.suction_phase == Atom.SuctionPhase.FREE and not atom.needs_suction_approach and atom.element_id not in ["H", "O"]:
				atom.velocity = atom.velocity.move_toward(Vector2.ZERO, 155.0 * delta)
		_reflect_at_walls(atom)
	collector.advance_suction_particles(delta, suction_sources)

func _step_atom_suction(atom: Atom, airflow: Vector2, delta: float) -> void:
	var velocity := atom.velocity
	var next_velocity: Vector2
	var travel_time := delta
	if atom.suction_phase != Atom.SuctionPhase.PULLING and not velocity.is_zero_approx():
		atom.suction_phase = Atom.SuctionPhase.BRAKING
		var deceleration := SUCTION_BRAKING + airflow.length()
		travel_time = minf(delta, velocity.length() / deceleration)
		next_velocity = velocity.move_toward(Vector2.ZERO, deceleration * delta)
	else:
		atom.suction_phase = Atom.SuctionPhase.PULLING
		next_velocity = velocity.move_toward(airflow, SUCTION_ACCELERATION * delta)
	atom.position += (velocity + next_velocity) * (travel_time * 0.5)
	atom.velocity = next_velocity

func _reflect_at_walls(atom: Atom) -> void:
	var padding := Vector2.ONE * Atom.RADIUS
	var clamped := atom.position.clamp(padding, arena_size - padding)
	var overflow := atom.position - clamped
	if overflow.x * atom.velocity.x > 0.0:
		atom.velocity.x = -atom.velocity.x
	if overflow.y * atom.velocity.y > 0.0:
		atom.velocity.y = -atom.velocity.y
	atom.position = clamped

func _advance_shots(delta: float) -> void:
	var padding := Vector2.ONE * Atom.RADIUS
	for index in range(shots.size() - 1, -1, -1):
		var shot := shots[index]
		var atom := shot.atom
		if shot.loaded_time < SHOT_LOAD_TIME:
			shot.loaded_time = minf(SHOT_LOAD_TIME, shot.loaded_time + delta)
			var fraction := smoothstep(0.0, SHOT_LOAD_TIME, shot.loaded_time)
			var start := to_local(collector.bag.to_global(shot.bag_origin))
			var muzzle := collector.position + shot.direction * (Collector.RADIUS + Atom.RADIUS)
			atom.position = start.lerp(muzzle, fraction).clamp(padding, arena_size - padding)
			atom.scale = Vector2.ONE * lerpf(Bag.ATOM_SCALE, 1.0, fraction)
			atom.velocity = shot.direction * SHOT_SPEED
			continue
		var start := atom.position
		var velocity := atom.velocity
		var stop := start + velocity * delta
		if shot.distance >= SHOT_BRAKE_AFTER:
			atom.velocity = velocity.move_toward(Vector2.ZERO, SHOT_BRAKING * delta)
			var travel_time := minf(delta, velocity.length() / SHOT_BRAKING)
			stop = start + (velocity + atom.velocity) * (travel_time * 0.5)
		var end := stop.clamp(padding, arena_size - padding)
		var hit := _shot_target(start, end, delta)
		if not hit.is_empty():
			var impact := AtomImpact.new(Atom.RADIUS, atom.tint)
			impact.position = start.lerp(end, hit.time)
			add_child(impact)
			_remove_ball_at(hit.index)
			shots.remove_at(index)
			atom.hide()
			atom.queue_free()
			continue
		shot.distance += start.distance_to(end)
		atom.position = end
		if atom.velocity.is_zero_approx() or not end.is_equal_approx(stop):
			shots.remove_at(index)
			atom.velocity = Vector2.ZERO
			atom.z_index = 0
			atom.suction_cooldown = ESCAPE_COOLDOWN
			free_atoms[atom.atom_id] = atom

func _shot_target(start: Vector2, end: Vector2, delta: float) -> Dictionary:
	var hit := -1
	var earliest := INF
	for index in balls.size():
		var ball := balls[index]
		var initial := start - ball.position
		var change := end - start
		if ball != hook_target:
			change -= ball.velocity * ball_speed_multiplier * delta
		var c := initial.length_squared() - (Atom.RADIUS + Ball.RADIUS) ** 2
		var time := 0.0
		if c > 0.0:
			var a := change.length_squared()
			var b := initial.dot(change)
			var discriminant := b * b - a * c
			if a <= 0.0 or b >= 0.0 or discriminant < 0.0:
				continue
			time = (-b - sqrt(discriminant)) / a
		if time <= 1.0 and time < earliest:
			earliest = time
			hit = index
	return {} if hit < 0 else {"index": hit, "time": earliest}

func _remove_ball_at(index: int) -> void:
	var ball: Ball = balls.pop_at(index)
	ball.set_flight_sound_enabled(false)
	if ball == hook_target:
		_stow_hook()
	ball.hide()
	ball.queue_free()

func _advance_balls(delta: float) -> void:
	if not tutorial_mode:
		var spawn_rate := minf(MAX_BALL_SPAWN_RATE, 1.0 + collection_time * BALL_SPAWN_RATE_PER_SECOND)
		ball_spawn_in -= delta * spawn_rate
		if ball_spawn_in <= 0.0:
			_spawn_ball()
			ball_spawn_in = randf_range(4.5, 7.2)
	var bounds := Rect2(Vector2.ZERO, arena_size).grow(65.0)
	for index in range(balls.size() - 1, -1, -1):
		var ball := balls[index]
		ball.set_flight_sound_enabled(active and not controls_blocked and ball != hook_target and not ball.velocity.is_zero_approx())
		if ball == hook_target:
			continue
		ball.position += ball.velocity * ball_speed_multiplier * delta
		var hit_bag := ball.global_position.distance_squared_to(collector.bag.global_position) <= (Bag.RADIUS + Ball.RADIUS) ** 2
		var hit_body := ball.position.distance_squared_to(collector.position) <= (Collector.RADIUS + Ball.RADIUS) ** 2
		if hit_bag and not collector.shielded:
			collector.bag.puncture(ball.global_position)
		if hit_bag or hit_body or not bounds.has_point(ball.position):
			_remove_ball_at(index)
		if not tutorial_mode and hit_body and not hit_bag:
			lives = maxi(0, lives - 1)
			health_changed.emit(lives)
			if lives == 0:
				active = false
				robot_destroyed.emit()
				return

func _spawn_ball() -> void:
	var padding := Vector2.ONE * Ball.RADIUS
	for attempt in 6:
		var approach := Vector2.from_angle(randf_range(0.0, TAU))
		var spawn := (collector.position + approach * randf_range(380.0, 555.0)).clamp(padding, arena_size - padding)
		if spawn.distance_squared_to(collector.position) < 325.0 ** 2:
			continue
		var target := to_local(collector.bag.global_position) + approach.orthogonal() * randf_range(-90.0, 90.0)
		if randf() < 0.45:
			target = collector.position + approach.orthogonal() * randf_range(-45.0, 45.0)
		_add_ball(spawn, target, randf_range(145.0, 205.0))
		return

func spawn_tutorial_gamma_particle() -> void:
	var target := to_local(collector.bag.global_position)
	var behind := collector.position.direction_to(target)
	var padding := Vector2.ONE * Ball.RADIUS
	var spawn := (target + behind * 220.0).clamp(padding, arena_size - padding)
	for angle in [-PI / 2.0, PI / 2.0]:
		var candidate := (target + behind.rotated(angle) * 195.0).clamp(padding, arena_size - padding)
		if candidate.distance_squared_to(target) > spawn.distance_squared_to(target):
			spawn = candidate
	_add_ball(spawn, target, 160.0)

func _add_ball(spawn: Vector2, target: Vector2, speed: float) -> void:
	var ball := Ball.new()
	ball.position = spawn
	ball.velocity = spawn.direction_to(target) * speed
	ball.z_index = 2
	add_child(ball)
	balls.append(ball)
	ball.set_flight_sound_enabled(active and not controls_blocked and not ball.velocity.is_zero_approx())

func _sync_gamma_audio() -> void:
	for ball in balls:
		ball.set_flight_sound_enabled(active and not controls_blocked and ball != hook_target and not ball.velocity.is_zero_approx())

func _add_pickup(kind: Pickup.Kind, offset: Vector2) -> void:
	var pickup := Pickup.new()
	pickup.kind = kind
	pickup.position = collector.position + offset
	pickup.z_index = 2
	add_child(pickup)
	pickups.append(pickup)

func _advance_pickups(delta: float) -> void:
	var reach := Collector.RADIUS + Pickup.RADIUS
	for pickup in pickups:
		if not pickup.visible:
			pickup.respawn_left -= delta
			if pickup.respawn_left <= 0.0:
				var offset := Vector2.from_angle(randf_range(0.0, TAU)) * randf_range(225.0, 360.0)
				var padding := Vector2.ONE * Pickup.RADIUS
				pickup.position = (collector.position + offset).clamp(padding, arena_size - padding)
				pickup.show()
			continue
		if collector.position.distance_squared_to(pickup.position) > reach * reach:
			continue
		if pickup.kind == Pickup.Kind.HEAL and lives >= MAX_LIVES:
			continue
		pickup.respawn_left = PICKUP_RESPAWN_TIME
		pickup.hide()
		if pickup.kind == Pickup.Kind.BAG:
			collector.bag.repair()
		else:
			lives += 1
			health_changed.emit(lives)

func _advance_bag(delta: float) -> void:
	var bag := collector.bag
	var escaped := bag.step(delta)
	if escaped.is_empty():
		return
	for atom in escaped:
		var direction := atom.position.normalized().rotated(bag.global_rotation)
		var exit_position := bag.global_position + direction * (Bag.RADIUS + Atom.RADIUS + 3.0)
		var exit_velocity := atom.velocity.rotated(bag.global_rotation) + direction * 58.0
		atom.reparent(self)
		atom.global_position = exit_position
		atom.global_rotation = 0.0
		atom.scale = Vector2.ONE
		atom.velocity = exit_velocity
		atom.suction_cooldown = ESCAPE_COOLDOWN
		_reflect_at_walls(atom)
		free_atoms[atom.atom_id] = atom
		for index in cargo.size():
			if cargo[index].id == atom.atom_id:
				_remove_cargo_at(index)
				break
	collector.suction_enabled = true
	cargo_changed.emit(cargo.duplicate(true), capacity)

func collect_atom(id: int) -> bool:
	if not active or cargo.size() >= capacity or not free_atoms.has(id):
		return false
	if tutorial_mode and controls_blocked:
		return false
	var atom: Atom = free_atoms[id]
	if atom.suction_cooldown > 0.0 or atom == hook_target or atom.needs_suction_approach:
		return false
	var record := {"id": id, "element": atom.element_id}
	cargo.append(record)
	free_atoms.erase(id)
	atom.suction_phase = Atom.SuctionPhase.FREE
	collector.suction_trails.erase(id)
	collector.bag.insert_atom(atom)
	if cargo.size() == capacity:
		collector.suction_enabled = false
	cargo_changed.emit(cargo.duplicate(true), capacity)
	return true

func clear_cargo() -> void:
	cargo.clear()
	ammo_index = 0
	collector.bag.clear_contents()
	collector.suction_enabled = true
	cargo_changed.emit(cargo.duplicate(true), capacity)

func finish_collection() -> void:
	if not active or cargo.is_empty():
		return
	if tutorial_mode and (controls_blocked or cargo.size() < capacity):
		return
	active = false
	collection_finished.emit(cargo.duplicate(true))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, arena_size), UI.BG)
	for x in range(20, int(arena_size.x), 48):
		for y in range(20, int(arena_size.y), 48):
			draw_circle(Vector2(x, y), 1, Color(0.42, 0.59, 0.68, 0.16))
