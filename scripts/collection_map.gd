extends Node2D
signal cargo_changed(atoms: Array[Dictionary], capacity: int)
signal collection_finished(atoms: Array[Dictionary])
signal health_changed(lives: int)
signal robot_destroyed
signal ammo_selected(index: int)
signal atom_fired
signal atom_shot_landed
signal ability_activated(id: String)
signal water_rifle_earned
signal cart_quest_accepted
signal cart_delivery_changed
signal water_quest_accepted
signal boss_defeated(at: Vector2)
const Catalog = preload("res://scripts/catalog.gd")
const UI = preload("res://scripts/workspace_ui.gd")
const Atom = preload("res://scripts/atom.gd")
const AtomImpact = preload("res://scripts/atom_impact.gd")
const Collector = preload("res://scripts/collector.gd")
const Ball = preload("res://scripts/collection_ball.gd")
const Bag = preload("res://scripts/collection_bag.gd")
const Pickup = preload("res://scripts/collection_pickup.gd")
const Abilities = preload("res://scripts/robot_abilities.gd")
const WaterBarrier = preload("res://scripts/water_barrier.gd")
const WaterProjectile = preload("res://scripts/water_projectile.gd")
const WaterImpact = preload("res://scripts/water_impact.gd")
const WaterMission = preload("res://scripts/water_mission.gd")
const CartMission = preload("res://scripts/cart_mission.gd")
const GammaBoss = preload("res://scripts/gamma_boss.gd")
const Bubble = preload("res://scripts/drifting_bubble.gd")
const Inventory = preload("res://scripts/inventory.gd")
const TutorialContent = preload("res://scripts/tutorial_content.gd")
const WORLD_SIZE := Vector2(2600, 1800)
const TUTORIAL_WORLD_SIZE := Vector2(1280, 720)
const GAS_SPEED := 155.0
const CARBON_SPAWN_COUNT := 8
const ESCAPE_COOLDOWN := 0.85
const SUCTION_BRAKING := 280.0
const SUCTION_ACCELERATION := 1100.0
const MAX_LIVES := 5
const PICKUP_RESPAWN_TIME := 18.0
const BOSS_BALL_SPEED_INTERVAL := 10.0
const BOSS_BALL_SPEED_STEP := 0.08
const BOSS_BALL_MAX_SPEED := 1.5
const POST_BOSS_BALL_SPEED := 1.1
const SUPPLY_INTERVAL := 4.0
const SUPPLY_TARGET := {"H": 14, "O": 9}
const BALL_SPAWN_RATE_PER_SECOND := 0.015
const MAX_BALL_SPAWN_RATE := 3.0
const BALL_MIN_SPAWN_DISTANCE := 520.0
const BALL_MAX_SPAWN_DISTANCE := 780.0
const HOOK_CAST_TIME := 1.05
const HOOK_GRIP_TIME := 0.13
const HOOK_PULL_TIME := 0.85
const HOOK_STOW_TIME := 0.42
const HOOK_DROP_DISTANCE := 102.0
const HOOK_RELEASE_SPEED := 32.0
const BOSS_HOOK_CLEARANCE := 8.0
const SHOT_LOAD_TIME := 0.24
const SHOT_SPEED := 530.0
const SHOT_BRAKE_AFTER := 145.0
const SHOT_BRAKING := 610.0
const BARRIER_KICK_SPEED := 560.0
const STATION_WATER_SPEED := 150.0
const BARRIER_IMPACT_DURATION := 1.5
class AtomShot:
	var atom: Atom
	var bag_origin := Vector2.ZERO
	var direction := Vector2.RIGHT
	var loaded_time := 0.0
	var distance := 0.0

enum HookPhase { IDLE, CAST, GRIP, PULL, STOW }
var collector: Collector
var camera: Camera2D
var starting_position := Vector2.INF
var free_atoms: Dictionary = {}
var cargo: Array[Dictionary] = []
var capacity: int
var active := true:
	set(value):
		active = value
		if not active:
			following_mouse = false
		_sync_gamma_audio()
var following_mouse := false
var pointer_position := Vector2.ZERO
var lives := MAX_LIVES
var collection_time := 0.0
var ball_speed_multiplier := 1.0
var boss_fight_time := 0.0
var supply_in := SUPPLY_INTERVAL
# IDs below 72 are reserved for the initial field.
var next_supply_id := 72
var supply_elements: Dictionary = {}
var ammo_index := 0
var ammo_types: Array[Dictionary] = []
var shots: Array[AtomShot] = []
var available_elements: Array[String] = ["H", "O"]
var tutorial_mode := false
var tutorial_shooting_enabled := false
var arena_size := WORLD_SIZE
var balls: Array[Ball] = []
var pickups: Array[Pickup] = []
var ball_spawn_in: float
var robot_module := ""
var controls_blocked := false:
	set(value):
		controls_blocked = value
		if controls_blocked:
			following_mouse = false
		_sync_gamma_audio()
var ability_cooldown := 0.0
var ability_cooldown_total := Abilities.COOLDOWN
var boost_left := 0.0
var shield_left := 0.0
var pulse_left := 0.0
var water_barrier: WaterBarrier
var water_projectiles: Array[WaterProjectile] = []
var water_bubbles: Array[Bubble] = []
var water_mission: WaterMission
var boss: GammaBoss
var water_rifle_unlocked := false
var cart_quest_started := false
var cart_delivery := {"H": 0, "O": 0, "water": 0}
var cart_mission: CartMission
var water_recipe_known := false
var water_quest_started := false
var weapon_active := false
var _last_atom_symbol := ""
var robot_weapon := "":
	set(value):
		if robot_weapon == value:
			return
		robot_weapon = value
		weapon_active = false
		if is_instance_valid(collector):
			collector.set_water_cannon(false)
			_sync_ammo()
			ammo_selected.emit(ammo_index)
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
var hook_boss_normal := Vector2.ZERO
var hook_pull_origin := Vector2.ZERO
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
	var padding := Vector2.ONE * Collector.EDGE_MARGIN
	collector.position = arena_size / 2
	if not tutorial_mode and starting_position.is_finite():
		collector.position = starting_position.clamp(padding, arena_size - padding)
	add_child(collector)
	collector.z_index = 1
	get_window().focus_exited.connect(func(): following_mouse = false)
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
		water_mission = WaterMission.new()
		water_mission.receiver = arena_size - Vector2(190, 185)
		var station_offset := Vector2(920, 361)
		water_mission.station = water_mission.receiver - station_offset + station_offset.normalized() * (2.0 * WaterMission.STATION_RADIUS)
		water_mission.available = water_recipe_known or water_rifle_unlocked
		water_mission.quest_started = water_quest_started or water_rifle_unlocked
		water_mission.delivered = water_rifle_unlocked
		add_child(water_mission)
		_spawn_regular_atoms(data.elements)
		_add_pickup(Pickup.Kind.BAG, Vector2(-216, -94))
		_add_pickup(Pickup.Kind.HEAL, Vector2(224, 118))
	_publish_cargo()
	health_changed.emit(lives)
	_refresh_ability_effects()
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
	for element in elements:
		if element.id in SUPPLY_TARGET:
			supply_elements[element.id] = element
	# Spawn in world coordinates, independently of the window and camera.
	for i in 48:
		var at := Vector2(220 + (i % 8) * 305, 200 + floori(i / 8.0) * 280)
		_spawn_free_atom(i, elements[i % 2], at)
	# One nearby choice of each element; neither touches the starting collector.
	var padding := Vector2.ONE * Atom.RADIUS
	free_atoms[0].position = (collector.position + Vector2(110, -15)).clamp(padding, arena_size - padding)
	free_atoms[1].position = (collector.position + Vector2(-110, 15)).clamp(padding, arena_size - padding)
	free_atoms[0].velocity = Vector2(0.16, -1.0).normalized() * free_atoms[0].velocity.length()
	free_atoms[1].velocity = Vector2(-0.16, 1.0).normalized() * free_atoms[1].velocity.length()
	if "C" in available_elements:
		_spawn_carbon_atoms(elements)

func unlock_field_carbon() -> void:
	if "C" in available_elements:
		return
	available_elements.append("C")
	_spawn_carbon_atoms(Catalog.load_data().elements)
	_publish_cargo()

func _spawn_carbon_atoms(elements: Array) -> void:
	for element in elements:
		if element.id != "C":
			continue
		var padding := Vector2.ONE * Atom.RADIUS
		for i in CARBON_SPAWN_COUNT:
			var at := arena_size * Vector2((i % 4 + 0.5) / 4.0, (floori(i / 4.0) + 0.5) / 2.0)
			_spawn_free_atom(48 + i, element, at, false)
		free_atoms[48].position = (collector.position + Vector2(0, 130)).clamp(padding, arena_size - padding)
		return

func _spawn_free_atom(id: int, element: Dictionary, at: Vector2, drifting := true) -> void:
	var atom := Atom.new()
	atom.configure(id, element)
	atom.position = at
	if drifting:
		# Lighter particles drift faster at the same temperature.
		var speed := GAS_SPEED * randf_range(0.85, 1.15) / sqrt(atom.relative_mass)
		atom.velocity = Vector2.from_angle(randf_range(0.0, TAU)) * speed
	add_child(atom)
	free_atoms[id] = atom

func handle_map_input(event: InputEvent) -> void:
	if not active or controls_blocked:
		return
	if event is InputEventMouseMotion and following_mouse:
		pointer_position = event.position
		following_mouse = (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0
	if not event is InputEventMouseButton:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		following_mouse = event.pressed and not event.canceled
		pointer_position = event.position
		return
	if (tutorial_mode and not tutorial_shooting_enabled) or not event.pressed or event.canceled or cargo.is_empty():
		return
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if ammo_types.is_empty():
				return
			var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
			ammo_index = posmod(ammo_index + step, ammo_types.size())
			ammo_selected.emit(ammo_index)
		MOUSE_BUTTON_LEFT:
			collector.aim_at(get_global_transform_with_canvas().affine_inverse() * event.position)
			fire_selected_atom()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and (not event.pressed or event.canceled):
		following_mouse = false

func fire_selected_atom() -> bool:
	if not active or controls_blocked or (tutorial_mode and not tutorial_shooting_enabled):
		return false
	if collector.water_cannon_moving():
		return false
	if _send_prepared_water():
		return true
	if cargo.is_empty():
		return false
	if weapon_active:
		return _launch_water(Vector2.from_angle(collector.heading))
	if ammo_types.is_empty():
		return false
	var symbol: String = ammo_types[ammo_index].element
	var index := cargo.find_custom(func(record): return record.element == symbol)
	if index < 0:
		return false
	var bag := collector.bag
	var atom := bag.take_atom(cargo[index].id)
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
	_remove_cargo_at(index)
	_publish_cargo()
	atom_fired.emit()
	return true

func _remove_cargo_at(index: int) -> void:
	cargo.remove_at(index)
	collector.suction_enabled = true

func _sync_ammo() -> void:
	var selected: String = ammo_types[ammo_index].element if ammo_index < ammo_types.size() else ""
	ammo_types = []
	if weapon_active:
		if not _water_ingredients().is_empty():
			ammo_types.append({"element": "H₂O"})
	else:
		if not _last_atom_symbol.is_empty():
			selected = _last_atom_symbol
			_last_atom_symbol = ""
		var seen := {}
		for record in cargo:
			if not seen.has(record.element):
				seen[record.element] = true
				ammo_types.append(record.duplicate())
	var matching := ammo_types.find_custom(func(record): return record.element == selected)
	ammo_index = matching if matching >= 0 else clampi(ammo_index, 0, maxi(0, ammo_types.size() - 1))

func _publish_cargo() -> void:
	_sync_ammo()
	cargo_changed.emit(cargo.duplicate(true), capacity)

func toggle_weapon() -> bool:
	if not active or controls_blocked or tutorial_mode or get_tree().paused:
		return false
	if robot_weapon != Inventory.WATER_RIFLE or not water_rifle_unlocked:
		return false
	if not weapon_active and not ammo_types.is_empty():
		_last_atom_symbol = ammo_types[ammo_index].element
	weapon_active = not weapon_active
	collector.set_water_cannon(weapon_active, true)
	_sync_ammo()
	ammo_selected.emit(ammo_index)
	return true

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_R or event.keycode == KEY_R:
		if toggle_weapon():
			get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_SPACE and active and not controls_blocked and not robot_module.is_empty():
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
		"barrier":
			water_barrier = WaterBarrier.new()
			water_barrier.position = collector.position
			water_barrier.max_radius = ability.radius
			water_barrier.z_index = collector.z_index
			add_child(water_barrier)
		"bubble":
			var bubble := Bubble.new()
			bubble.direction = forward
			var padding := Vector2.ONE * Bubble.RADIUS
			bubble.position = (collector.position + forward * (Collector.RADIUS + Bubble.RADIUS)).clamp(padding, arena_size - padding)
			bubble.z_index = 2
			add_child(bubble)
			water_bubbles.append(bubble)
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
			_block_collector_at_boss(origin)
			collector.move_in_arena(Vector2.ZERO, 0.0)
			collector.start_blink(origin, previous_bag_offset)
			shield_left = ability.get("shield", 0.0)
			collector.shielded = shield_left > 0.0
	_refresh_ability_effects()
	ability_activated.emit(robot_module)
	return true

func _advance_hook(delta: float) -> void:
	if hook_phase == HookPhase.IDLE:
		return
	hook_elapsed += delta
	match hook_phase:
		HookPhase.CAST:
			var distance := minf(hook_distance_left, delta * hook_cast_speed)
			var start_tip := hook_tip
			var next_tip := start_tip + hook_direction * distance
			hook_target = _find_hook_target(start_tip, next_tip)
			hook_tip = next_tip
			hook_distance_left -= distance
			if is_instance_valid(hook_target):
				if hook_target == boss:
					var contact := start_tip.lerp(next_tip, _boss_impact(start_tip, next_tip - start_tip, hook_width))
					hook_boss_normal = boss.position.direction_to(contact)
					if hook_boss_normal.is_zero_approx():
						hook_boss_normal = -hook_direction
					hook_retract_start = _boss_hook_anchor()
				else:
					var radius := Atom.RADIUS if hook_target is Atom else Ball.RADIUS
					hook_grip_offset = hook_direction * (radius + 4.0)
					hook_retract_start = to_local(hook_target.global_position) - hook_grip_offset
				hook_phase = HookPhase.GRIP
				hook_elapsed = 0.0
			elif hook_distance_left <= 0.0:
				_stow_hook()
		HookPhase.GRIP:
			var fraction := smoothstep(0.0, HOOK_GRIP_TIME, hook_elapsed)
			var grip := _boss_hook_anchor() if is_instance_valid(boss) and hook_target == boss else hook_retract_start
			hook_tip = hook_tip.lerp(grip, fraction)
			if hook_elapsed >= HOOK_GRIP_TIME:
				hook_phase = HookPhase.PULL
				hook_pull_origin = collector.position
				hook_elapsed = 0.0
		HookPhase.PULL:
			if not is_instance_valid(hook_target):
				_stow_hook()
				return
			var progress := minf(1.0, hook_elapsed / HOOK_PULL_TIME)
			var fraction := lerpf(smoothstep(0.0, 1.0, progress), progress, 0.12)
			if hook_target == boss:
				_pull_collector_to_boss(fraction)
				return
			var release_tip := _hook_drop_position() - hook_grip_offset
			hook_tip = hook_retract_start.lerp(release_tip, fraction)
			var destination := hook_tip + hook_grip_offset
			var molecule := hook_target.get_parent() as WaterProjectile
			if molecule != null:
				molecule.position = molecule.bounded_position(destination - hook_target.position, arena_size)
				hook_tip = molecule.position + hook_target.position - hook_grip_offset
			else:
				hook_target.position = destination
			if hook_elapsed >= HOOK_PULL_TIME:
				var direction := hook_retract_start.direction_to(release_tip)
				if direction.is_zero_approx():
					direction = -hook_direction
				if molecule != null:
					molecule.direction = direction
					molecule.speed = HOOK_RELEASE_SPEED
				elif hook_target is Atom:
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
	var boss_fraction := _boss_impact(start, end - start, hook_width)
	if boss_fraction <= 1.0:
		nearest = boss
		nearest_distance *= boss_fraction
	var particles: Array = free_atoms.values() + balls
	for molecule in water_projectiles:
		for atom in molecule.atoms:
			if is_instance_valid(atom):
				particles.append(atom)
	for particle: Node2D in particles:
		if particle is Atom and (particle as Atom).suction_cooldown > 0.0:
			continue
		var radius := hook_width + (Atom.RADIUS if particle is Atom else Ball.RADIUS)
		var offset := to_local(particle.global_position) - start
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

func _boss_hook_anchor() -> Vector2:
	return boss.position + hook_boss_normal * GammaBoss.RADIUS

func _pull_collector_to_boss(fraction: float) -> void:
	hook_tip = _boss_hook_anchor()
	var previous := collector.position
	var landing := hook_tip + hook_boss_normal * (Collector.RADIUS + BOSS_HOOK_CLEARANCE)
	collector.position = hook_pull_origin.lerp(landing, fraction)
	_block_collector_at_boss(previous)
	collector.move_in_arena(Vector2.ZERO, 0.0)
	if hook_elapsed >= HOOK_PULL_TIME:
		_stow_hook()

func _hook_drop_position() -> Vector2:
	var current_offset := hook_retract_start + hook_grip_offset - collector.position
	var distance := clampf(current_offset.length(), 76.0, HOOK_DROP_DISTANCE)
	var drop := collector.position + hook_direction * distance
	var molecule := hook_target.get_parent() as WaterProjectile
	if molecule != null:
		return molecule.bounded_position(drop - hook_target.position, arena_size) + hook_target.position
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
	collector.set_ability_equipment(ability.get("mode", ""), is_instance_valid(water_barrier))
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

func _physics_process(delta: float) -> void:
	if not active or controls_blocked:
		if active and is_instance_valid(boss) and boss.wreck:
			boss.advance_rust(delta)
		return
	if not tutorial_mode:
		collection_time += delta
	ability_cooldown = maxf(0.0, ability_cooldown - delta)
	boost_left = maxf(0.0, boost_left - delta)
	shield_left = maxf(0.0, shield_left - delta)
	pulse_left = maxf(0.0, pulse_left - delta)
	collector.shielded = shield_left > 0.0
	if boost_left <= 0.0:
		collector.suction_multiplier = 1.0
	var speed_multiplier := 2.0 if boost_left > 0.0 else 1.0
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if following_mouse and direction.is_zero_approx() and delta > 0.0:
		# Recalculate the destination as the camera moves under the stationary cursor.
		var target := get_global_transform_with_canvas().affine_inverse() * pointer_position
		direction = ((target - collector.position) / (Collector.SPEED * delta * speed_multiplier)).limit_length()
	var previous_position := collector.position
	if hook_phase == HookPhase.PULL and is_instance_valid(boss) and hook_target == boss:
		direction = Vector2.ZERO
	collector.move_in_arena(direction, delta * speed_multiplier)
	if delta > 0.0:
		_advance_boss(delta)
	_block_collector_at_boss(previous_position)
	collector.aim_at(get_global_mouse_position())
	if delta > 0.0:
		collector.advance_water_cannon(delta)
		collector.advance_blink(delta)
		_advance_hook(delta)
		_advance_water_barrier(delta)
		_advance_water_mission(delta)
		_advance_cart_mission(delta)
		_advance_free_atoms(delta, collector.position - previous_position)
		_advance_shots(delta)
		if controls_blocked:
			return
		_advance_water_projectiles(delta)
		if controls_blocked:
			return
		_advance_water_bubbles(delta)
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

func _advance_water_barrier(delta: float) -> void:
	if not is_instance_valid(water_barrier):
		return
	water_barrier.position = collector.position
	if not water_barrier.advance(delta):
		water_barrier.queue_free()
		water_barrier = null
		return
	for atom: Atom in free_atoms.values():
		if water_barrier.reaches(atom):
			atom.velocity = _barrier_kick(atom, atom.velocity)
			atom.barrier_deflected = true
			atom.suction_phase = Atom.SuctionPhase.RELEASED
			atom.suction_cooldown = ESCAPE_COOLDOWN
	for shot in shots:
		if shot.loaded_time >= SHOT_LOAD_TIME and water_barrier.reaches(shot.atom):
			shot.atom.velocity = _barrier_kick(shot.atom, shot.atom.velocity)
			shot.atom.barrier_deflected = true
	for ball in balls:
		if water_barrier.reaches(ball):
			ball.velocity = _barrier_kick(ball, ball.velocity)
			ball.barrier_deflected = true
			ball.queue_redraw()

func _barrier_kick(target: Node2D, velocity: Vector2) -> Vector2:
	if target == hook_target:
		_stow_hook()
	var outward := water_barrier.position.direction_to(target.position)
	if outward.is_zero_approx():
		outward = -velocity.normalized()
	if outward.is_zero_approx():
		outward = Vector2.from_angle(collector.heading)
	return outward * maxf(BARRIER_KICK_SPEED, velocity.length())

func _advance_free_atoms(delta: float, robot_motion: Vector2 = Vector2.ZERO) -> void:
	var suction_sources: Dictionary[int, Vector2] = {}
	var previous_position := collector.position - robot_motion
	for atom: Atom in free_atoms.values():
		if atom == hook_target:
			continue
		var previous := atom.position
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
			atom.barrier_deflected = false
			suction_sources[atom.atom_id] = atom.position
			_step_atom_suction(atom, airflow, delta)
		else:
			if atom.suction_phase != Atom.SuctionPhase.FREE:
				atom.suction_phase = Atom.SuctionPhase.RELEASED
			var end := atom.position + atom.velocity * delta
			if atom.barrier_deflected:
				var hit := _shot_target(atom.position, end, delta)
				if not hit.is_empty():
					_resolve_atom_gamma_impact(atom, atom.position.lerp(end, hit.time), hit.index, delta * hit.time)
					free_atoms.erase(atom.atom_id)
					continue
			atom.position = end
			if atom.suction_phase == Atom.SuctionPhase.FREE and not atom.needs_suction_approach and atom.element_id not in ["H", "O", "C"]:
				atom.velocity = atom.velocity.move_toward(Vector2.ZERO, 155.0 * delta)
		_bounce_free_atom_from_boss(atom, previous)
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
		var boss_time := _boss_impact(start, end - start, Atom.RADIUS)
		var max_time := minf(hit.get("time", 1.0), boss_time)
		if _attach_station_shot(atom, start, end - start, max_time):
			shots.remove_at(index)
			continue
		if _deliver_to_cart(atom.element_id, start, end - start, max_time):
			shots.remove_at(index)
			atom.hide()
			atom.queue_free()
			continue
		if boss_time <= 1.0 and boss_time <= hit.get("time", 1.0):
			if boss.wreck:
				atom.position = end
				_bounce_free_atom_from_boss(atom, start)
				shot.direction = atom.velocity.normalized()
			else:
				boss.receive_hit(1, start.lerp(end, boss_time))
				shots.remove_at(index)
				atom.hide()
				atom.queue_free()
			continue
		if not hit.is_empty():
			_resolve_atom_gamma_impact(atom, start.lerp(end, hit.time), hit.index, delta * hit.time)
			shots.remove_at(index)
			continue
		shot.distance += start.distance_to(end)
		atom.position = end
		if atom.velocity.is_zero_approx() or not end.is_equal_approx(stop):
			shots.remove_at(index)
			atom.velocity = Vector2.ZERO
			atom.z_index = 0
			atom.suction_cooldown = ESCAPE_COOLDOWN
			free_atoms[atom.atom_id] = atom
			atom_shot_landed.emit()

func _attach_station_shot(atom: Atom, start: Vector2, motion: Vector2, max_time: float) -> bool:
	if not is_instance_valid(water_mission):
		return false
	var slot := water_mission.ingredient_slot(atom.element_id)
	if slot < 0 or _impact_fraction(start - water_mission.station, motion, WaterMission.INTAKE_RADIUS) > max_time:
		return false
	water_mission.attach_atom(atom, slot)
	return true

func _send_prepared_water() -> bool:
	if not is_instance_valid(water_mission) or not water_mission.has_prepared_water():
		return false
	if collector.position.distance_squared_to(water_mission.station) > WaterMission.STATION_RADIUS ** 2:
		return false
	var molecule := water_mission.prepared_water
	if is_instance_valid(hook_target) and hook_target.get_parent() == molecule:
		return false
	molecule.drift_speed = STATION_WATER_SPEED
	molecule.speed = STATION_WATER_SPEED
	water_mission.prepared_water = null
	water_mission.queue_redraw()
	return true

func _water_ingredients() -> Array[int]:
	var oxygen_index := -1
	var hydrogen_indices: Array[int] = []
	for index in cargo.size():
		match cargo[index].element:
			"O":
				if oxygen_index < 0:
					oxygen_index = index
			"H":
				if hydrogen_indices.size() < 2:
					hydrogen_indices.append(index)
	if oxygen_index < 0 or hydrogen_indices.size() < 2:
		return []
	var indices: Array[int] = [oxygen_index]
	indices.append_array(hydrogen_indices)
	return indices

func _launch_water(direction: Vector2) -> bool:
	var indices := _water_ingredients()
	if indices.is_empty():
		return false
	var particles: Array[Atom] = []
	for index in indices:
		particles.append(collector.bag.take_atom(cargo[index].id))
	indices.sort()
	indices.reverse()
	for index in indices:
		_remove_cargo_at(index)
	var molecule := WaterProjectile.new()
	molecule.position = molecule.bounded_position(collector.position + direction * (Collector.RADIUS + WaterProjectile.CLEARANCE), arena_size)
	molecule.z_index = 2
	add_child(molecule)
	molecule.fired_by_rifle = true
	molecule.launch(particles, direction, SHOT_SPEED)
	water_projectiles.append(molecule)
	_publish_cargo()
	return true

func _advance_water_mission(delta: float) -> void:
	if is_instance_valid(water_mission):
		water_mission.advance(delta)
		var atoms := water_mission.take_assembled_atoms()
		if not atoms.is_empty():
			var molecule := WaterProjectile.new()
			molecule.position = water_mission.station
			molecule.z_index = 2
			add_child(molecule)
			molecule.launch(atoms, water_mission.station.direction_to(water_mission.receiver), 0.0)
			water_mission.prepared_water = molecule
			water_projectiles.append(molecule)
		elif is_instance_valid(water_mission.prepared_water) and not water_mission.has_prepared_water():
			water_mission.prepared_water = null
			water_mission.queue_redraw()
		if water_mission.greet(collector.position):
			water_quest_started = true
			water_quest_accepted.emit()

func _advance_water_projectiles(delta: float) -> void:
	var held_molecule := hook_target.get_parent() as WaterProjectile if is_instance_valid(hook_target) else null
	for molecule in water_projectiles.duplicate():
		molecule.advance(delta, arena_size, molecule == held_molecule)
		if _water_hits_boss(molecule, molecule == held_molecule):
			continue
		if is_instance_valid(water_mission) and water_mission.can_deliver() and molecule.break_in < 0.0:
			var distance := WaterMission.RECEIVER_RADIUS + Atom.RADIUS
			if _impact_fraction(molecule.previous_position - water_mission.receiver, molecule.motion, distance) <= 1.0:
				if molecule == held_molecule:
					_stow_hook()
				water_projectiles.erase(molecule)
				molecule.hide()
				molecule.queue_free()
				water_mission.complete()
				water_rifle_unlocked = true
				water_rifle_earned.emit()
				continue
		if molecule.break_in < 0.0 and _deliver_to_cart("water", molecule.previous_position, molecule.motion):
			if molecule == held_molecule:
				_stow_hook()
			water_projectiles.erase(molecule)
			molecule.hide()
			molecule.queue_free()
			continue
		if molecule.break_in == 0.0:
			_shatter_water_bonds(molecule, molecule.position, [0, 1])

func _advance_cart_mission(delta: float) -> void:
	if not water_rifle_unlocked or not is_instance_valid(water_mission):
		return
	if not is_instance_valid(cart_mission):
		_spawn_cart_offscreen()
	if is_instance_valid(cart_mission):
		cart_mission.advance(delta)
		if cart_mission.greet(collector.position):
			cart_quest_started = true
			cart_quest_accepted.emit()

func _spawn_cart_offscreen() -> void:
	var view := get_viewport_rect().grow(100.0)
	var canvas := get_global_transform_with_canvas()
	var bounds := Rect2(Vector2(155, 110), arena_size - Vector2(310, 220))
	for distance: float in [255.0, 390.0, 525.0, 660.0, 795.0]:
		for i in 12:
			var spot := water_mission.receiver + Vector2.UP.rotated(TAU * i / 12.0) * distance
			if not bounds.has_point(spot):
				continue
			var offset := Vector2(-92, 0) if spot.x > arena_size.x * 0.5 else Vector2(92, 0)
			if view.has_point(canvas * spot) or view.has_point(canvas * (spot + offset)):
				continue
			cart_mission = CartMission.new()
			cart_mission.position = spot
			cart_mission.cart_offset = offset
			cart_mission.started = cart_quest_started
			cart_mission.counts = cart_delivery
			add_child(cart_mission)
			return

func _deliver_to_cart(id: String, start: Vector2, motion: Vector2, max_time := 1.0) -> bool:
	if not is_instance_valid(cart_mission) or not cart_mission.accepts(id):
		return false
	var bed := cart_mission.position + cart_mission.cart_offset
	if _impact_fraction(start - bed, motion, CartMission.RADIUS) > max_time:
		return false
	cart_mission.collect(id)
	cart_delivery_changed.emit()
	return true

func _advance_water_bubbles(delta: float) -> void:
	for index in range(water_bubbles.size() - 1, -1, -1):
		var bubble := water_bubbles[index]
		bubble.advance(delta, arena_size)
		if bubble.remaining <= 0.0:
			water_bubbles.remove_at(index)
			bubble.hide()
			bubble.queue_free()

func _bubble_hit(ball_index: int, motion: Vector2) -> bool:
	var ball := balls[ball_index]
	var target := -1
	var earliest := INF
	for index in water_bubbles.size():
		var bubble := water_bubbles[index]
		var start := bubble.position - bubble.motion
		var time := _impact_fraction(ball.position - start, motion - bubble.motion, Bubble.RADIUS + Ball.RADIUS)
		if time <= 1.0 and time < earliest:
			earliest = time
			target = index
	if target < 0:
		return false
	var bubble: Bubble = water_bubbles.pop_at(target)
	var pop := WaterImpact.new()
	pop.position = bubble.position - bubble.motion * (1.0 - earliest)
	pop.pop_radius = Bubble.RADIUS
	add_child(pop)
	bubble.hide()
	bubble.queue_free()
	_remove_ball_at(ball_index)
	return true

func _water_hit(ball_index: int, motion: Vector2, delta: float) -> bool:
	var ball := balls[ball_index]
	var hit := {}
	var target: WaterProjectile
	for molecule in water_projectiles:
		var candidate := molecule.find_collision(ball.position, motion, Ball.RADIUS)
		if not candidate.is_empty() and (hit.is_empty() or candidate.time < hit.time):
			hit = candidate
			target = molecule
	if target == null:
		return false
	var center := target.previous_position.lerp(target.position, hit.time)
	var atom_index: int = hit.index
	match hit.kind:
		"atom":
			var atom := target.atoms[atom_index]
			target.atoms[atom_index] = null
			target.begin_breakdown()
			_resolve_atom_gamma_impact(atom, center + target.offsets[atom_index], ball_index, delta * hit.time)
			return true
		"bond":
			target.begin_breakdown()
			_shatter_water_bonds(target, center, [atom_index])
	return false

func _shatter_water_bonds(molecule: WaterProjectile, center: Vector2, indices: Array[int]) -> void:
	var effect := WaterImpact.new()
	effect.position = center
	for index in indices:
		if not molecule.bonds[index]:
			continue
		var a := molecule.offsets[0]
		var b := molecule.offsets[index + 1]
		var direction := a.direction_to(b)
		effect.shatter.add_bond(a + direction * Atom.RADIUS, b - direction * Atom.RADIUS)
		molecule.bonds[index] = false
	if effect.shatter.shards.is_empty():
		effect.free()
	else:
		add_child(effect)
	for index in molecule.atoms.size():
		var atom := molecule.atoms[index]
		if not is_instance_valid(atom) or molecule.is_bound(index):
			continue
		atom.reparent(self)
		atom.z_index = 0
		atom.velocity = molecule.direction * molecule.speed
		atom.barrier_deflected = false
		atom.suction_cooldown = 0.0
		atom.needs_suction_approach = false
		free_atoms[atom.atom_id] = atom
		molecule.atoms[index] = null
	if not molecule.is_bound(0):
		water_projectiles.erase(molecule)
		molecule.hide()
		molecule.queue_free()
	else:
		molecule.queue_redraw()

func _resolve_atom_gamma_impact(atom: Atom, atom_center: Vector2, ball_index: int, hit_time: float) -> void:
	if atom == hook_target:
		_stow_hook()
	var ball := balls[ball_index]
	var after_barrier := atom.barrier_deflected or ball.barrier_deflected
	var duration := BARRIER_IMPACT_DURATION if after_barrier else AtomImpact.DURATION
	var impact := AtomImpact.new(Atom.RADIUS, atom.tint, duration)
	impact.position = atom_center
	add_child(impact)
	atom.hide()
	atom.queue_free()
	if not after_barrier:
		_remove_ball_at(ball_index)
		return
	var ball_center := ball.position + _gamma_motion(ball, hit_time)
	var direction := ball_center.direction_to(atom_center)
	ball = _detach_ball_at(ball_index)
	ball.begin_dissolve(ball_center + direction * Ball.RADIUS, direction, duration, false)

func _shot_target(start: Vector2, end: Vector2, delta: float) -> Dictionary:
	var hit := -1
	var earliest := INF
	for index in balls.size():
		var ball := balls[index]
		var time := _impact_fraction(start - ball.position, end - start - _gamma_motion(ball, delta), Atom.RADIUS + Ball.RADIUS)
		if time <= 1.0 and time < earliest:
			earliest = time
			hit = index
	return {} if hit < 0 else {"index": hit, "time": earliest}

func _impact_fraction(offset: Vector2, motion: Vector2, radius: float) -> float:
	var c := offset.length_squared() - radius * radius
	if c <= 0.0:
		return 0.0
	var a := motion.length_squared()
	var b := offset.dot(motion)
	var discriminant := b * b - a * c
	if a <= 0.0 or b >= 0.0 or discriminant < 0.0:
		return INF
	return (-b - sqrt(discriminant)) / a

func _gamma_motion(ball: Ball, delta: float) -> Vector2:
	return Vector2.ZERO if ball == hook_target else ball.velocity * ball_speed_multiplier * delta

func _detach_ball_at(index: int) -> Ball:
	var ball: Ball = balls.pop_at(index)
	ball.set_flight_sound_enabled(false)
	if ball == hook_target:
		_stow_hook()
	return ball

func _remove_ball_at(index: int) -> void:
	var ball := _detach_ball_at(index)
	ball.hide()
	ball.queue_free()

func _resolve_gamma_clashes(delta: float) -> void:
	for source: Ball in balls.duplicate():
		if not source.barrier_deflected or not balls.has(source):
			continue
		var motion := _gamma_motion(source, delta)
		var target: Ball
		var earliest := INF
		for candidate in balls:
			if candidate == source:
				continue
			var relative_motion := motion - _gamma_motion(candidate, delta)
			var time := _impact_fraction(source.position - candidate.position, relative_motion, Ball.RADIUS * 2.0)
			if time <= 1.0 and time < earliest:
				earliest = time
				target = candidate
		if target == null:
			continue
		var source_hit := source.position + motion * earliest
		var target_hit := target.position + _gamma_motion(target, delta) * earliest
		var contact := source_hit.lerp(target_hit, 0.5)
		if hook_target == source or hook_target == target:
			_stow_hook()
		balls.erase(source)
		balls.erase(target)
		source.begin_dissolve(contact, target_hit - source_hit, BARRIER_IMPACT_DURATION, true)
		target.begin_dissolve(contact, source_hit - target_hit, BARRIER_IMPACT_DURATION, false)

func start_boss(wreck_position := Vector2.INF) -> void:
	if tutorial_mode or is_instance_valid(boss):
		return
	boss = GammaBoss.new()
	boss.z_index = 1
	var offset := Vector2(420, -140)
	var edge := Vector2(255, 255)
	var spawn := (collector.position + offset).clamp(edge, arena_size - edge)
	if spawn.distance_to(collector.position) < 280.0:
		spawn = (collector.position - offset).clamp(edge, arena_size - edge)
	boss.position = spawn
	if wreck_position.is_finite():
		var wreck_edge := Vector2.ONE * GammaBoss.RADIUS
		boss.position = wreck_position.clamp(wreck_edge, arena_size - wreck_edge)
		boss.wreck = true
		boss.rust_elapsed = GammaBoss.RUST_TIME
		ball_speed_multiplier = POST_BOSS_BALL_SPEED
	boss.fire_side.connect(_fire_boss_side)
	boss.defeated.connect(func():
		ball_speed_multiplier = POST_BOSS_BALL_SPEED
		boss_defeated.emit(boss.position)
	)
	add_child(boss)

func _advance_boss(delta: float) -> void:
	if not is_instance_valid(boss):
		return
	if not boss.wreck:
		boss_fight_time += delta
		ball_speed_multiplier = minf(BOSS_BALL_MAX_SPEED, 1.0 + floorf(boss_fight_time / BOSS_BALL_SPEED_INTERVAL) * BOSS_BALL_SPEED_STEP)
		supply_in -= delta
		if supply_in <= 0.0:
			supply_in = SUPPLY_INTERVAL
			_replenish_boss_atoms()
	boss.advance(delta, collector.position, arena_size)
	if boss.wreck and boss.relay_clock <= 0.0:
		boss.relay_clock = GammaBoss.WRECK_GAMMA_INTERVAL
		var heading := boss.side_direction(boss.relay_side, GammaBoss.BARREL_ANGLES[boss.relay_side][0])
		var target := boss.position + heading * GammaBoss.MUZZLE_DISTANCE
		var spawn := (boss.position + heading * 470.0).clamp(Vector2.ZERO, arena_size)
		_add_ball(spawn, target, 235.0)
		boss.relay_side = (boss.relay_side + 1) % 3

func _replenish_boss_atoms() -> void:
	# Missed water rounds can strand a finite supply at the map edge.
	# Only replenish scarce loose ingredients, never put them directly into the bag.
	var loose := {"H": 0, "O": 0}
	for atom: Atom in free_atoms.values():
		if loose.has(atom.element_id):
			loose[atom.element_id] += 1
	for symbol in ["H", "O", "H"]:
		if loose[symbol] >= SUPPLY_TARGET[symbol]:
			continue
		var padding := Vector2.ONE * Atom.RADIUS
		var angle := randf_range(0.0, TAU)
		for i in 12:
			var axis := Vector2.from_angle(angle + i * TAU / 12.0)
			var at := collector.position + axis * 290.0
			if at != at.clamp(padding, arena_size - padding) or at.distance_to(boss.position) < GammaBoss.MUZZLE_DISTANCE + Atom.RADIUS:
				continue
			_spawn_free_atom(next_supply_id, supply_elements[symbol], at)
			var atom: Atom = free_atoms[next_supply_id]
			atom.velocity = -axis.rotated(randf_range(-0.4, 0.4)) * atom.velocity.length()
			loose[symbol] += 1
			next_supply_id += 1
			break

func _fire_boss_side(side: int) -> void:
	for barrel in GammaBoss.BARREL_ANGLES[side].size():
		_fire_boss_barrel(side, barrel)

func _fire_boss_barrel(side: int, barrel: int) -> void:
	boss.kick_barrel(side, barrel)
	var heading := boss.side_direction(side, GammaBoss.BARREL_ANGLES[side][barrel])
	var start := boss.position + heading * (GammaBoss.MUZZLE_DISTANCE + Ball.RADIUS + 14.0)
	_add_ball(start, start + heading * 150.0, 260.0)

func _boss_impact(start: Vector2, motion: Vector2, padding: float) -> float:
	if not is_instance_valid(boss):
		return INF
	return _impact_fraction(start - boss.position, motion, GammaBoss.RADIUS + padding)

func _block_collector_at_boss(previous: Vector2) -> void:
	var motion := collector.position - previous
	var fraction := _boss_impact(previous, motion, Collector.RADIUS)
	if fraction > 1.0:
		return
	var contact := previous + motion * fraction
	var normal := boss.position.direction_to(contact)
	if normal.is_zero_approx():
		normal = Vector2.LEFT
	collector.position = boss.position + normal * (GammaBoss.RADIUS + Collector.RADIUS + 0.5)
	collector.move_in_arena(Vector2.ZERO, 0.0)

func _bounce_free_atom_from_boss(atom: Atom, previous: Vector2) -> void:
	var motion := atom.position - previous
	var fraction := _boss_impact(previous, motion, Atom.RADIUS)
	if fraction > 1.0:
		return
	var normal := boss.position.direction_to(previous + motion * fraction)
	if normal.is_zero_approx():
		normal = Vector2.LEFT
	atom.position = boss.position + normal * (GammaBoss.RADIUS + Atom.RADIUS + 0.5)
	if atom.velocity.dot(normal) < 0.0:
		atom.velocity = atom.velocity.bounce(normal)

func _water_hits_boss(molecule: WaterProjectile, held: bool) -> bool:
	if not is_instance_valid(boss) or molecule.break_in >= 0.0:
		return false
	var earliest := INF
	var hit_offset := Vector2.ZERO
	for offset in molecule.offsets:
		var fraction := _boss_impact(molecule.previous_position + offset, molecule.motion, Atom.RADIUS)
		if fraction < earliest:
			earliest = fraction
			hit_offset = offset
	if earliest > 1.0:
		return false
	if held:
		_stow_hook()
	if boss.wreck:
		var contact := molecule.previous_position + hit_offset + molecule.motion * earliest
		var normal := boss.position.direction_to(contact)
		if normal.is_zero_approx():
			normal = Vector2.LEFT
		molecule.position = boss.position + normal * (GammaBoss.RADIUS + Atom.RADIUS + 0.5) - hit_offset
		if molecule.direction.dot(normal) < 0.0:
			molecule.direction = molecule.direction.bounce(normal)
			molecule.speed = maxf(molecule.speed, WaterProjectile.DRIFT_SPEED)
		return true
	var contact_point := molecule.previous_position + hit_offset + molecule.motion * earliest
	boss.receive_water_hit(molecule.fired_by_rifle and not held, contact_point)
	water_projectiles.erase(molecule)
	molecule.hide()
	molecule.queue_free()
	return true

func _boss_absorbs_gamma(index: int, motion: Vector2) -> bool:
	if not is_instance_valid(boss):
		return false
	var ball := balls[index]
	var earliest := _boss_impact(ball.position, motion, Ball.RADIUS)
	var input_side := -1
	var input_barrel := -1
	if boss.wreck:
		for side in GammaBoss.BARREL_ANGLES.size():
			for barrel in GammaBoss.BARREL_ANGLES[side].size():
				var heading := boss.side_direction(side, GammaBoss.BARREL_ANGLES[side][barrel])
				var muzzle := boss.position + heading * GammaBoss.MUZZLE_DISTANCE
				var fraction := _impact_fraction(ball.position - muzzle, motion, Ball.RADIUS + 10.0)
				if fraction < earliest:
					earliest = fraction
					input_side = side
					input_barrel = barrel
	if earliest > 1.0:
		return false
	_remove_ball_at(index)
	if input_side >= 0:
		for side in GammaBoss.BARREL_ANGLES.size():
			for barrel in GammaBoss.BARREL_ANGLES[side].size():
				if side != input_side or barrel != input_barrel:
					_fire_boss_barrel(side, barrel)
	return true

func _advance_balls(delta: float) -> void:
	if not tutorial_mode:
		var spawn_rate := minf(MAX_BALL_SPAWN_RATE, 1.0 + collection_time * BALL_SPAWN_RATE_PER_SECOND)
		ball_spawn_in -= delta * spawn_rate
		if ball_spawn_in <= 0.0:
			_spawn_ball()
			ball_spawn_in = randf_range(4.5, 7.2)
	_resolve_gamma_clashes(delta)
	var bounds := Rect2(Vector2.ZERO, arena_size).grow(65.0)
	for index in range(balls.size() - 1, -1, -1):
		var ball := balls[index]
		ball.set_flight_sound_enabled(active and not controls_blocked and ball != hook_target and not ball.velocity.is_zero_approx())
		if ball == hook_target:
			continue
		var motion := _gamma_motion(ball, delta)
		if _boss_absorbs_gamma(index, motion) or _bubble_hit(index, motion) or _water_hit(index, motion, delta):
			continue
		ball.position += motion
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
	var angle := randf_range(0.0, TAU)
	for attempt in 6:
		var approach := Vector2.from_angle(angle + TAU * attempt / 6.0)
		var distance := randf_range(BALL_MIN_SPAWN_DISTANCE, BALL_MAX_SPAWN_DISTANCE)
		var spawn := (collector.position + approach * distance).clamp(padding, arena_size - padding)
		if spawn.distance_squared_to(collector.position) < BALL_MIN_SPAWN_DISTANCE ** 2:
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
	if is_instance_valid(boss) and (not active or (controls_blocked and not boss.wreck)):
		boss.audio.stop_all()
	for ball in balls:
		ball.set_flight_sound_enabled(active and not controls_blocked and ball != hook_target and not ball.velocity.is_zero_approx())

func _add_pickup(kind: Pickup.Kind, offset: Vector2) -> void:
	var pickup := Pickup.new()
	pickup.kind = kind
	var padding := Vector2.ONE * Pickup.RADIUS
	pickup.position = (collector.position + offset).clamp(padding, arena_size - padding)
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
	_publish_cargo()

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
	_publish_cargo()
	return true

func clear_cargo() -> void:
	cargo.clear()
	ammo_index = 0
	collector.bag.clear_contents()
	collector.suction_enabled = true
	_publish_cargo()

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
