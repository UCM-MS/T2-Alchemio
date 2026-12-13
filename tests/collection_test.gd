extends SceneTree
## Integration checks for A1: real map, input, pickup and handoff controls.
const Atom = preload("res://scripts/atom.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Ball = preload("res://scripts/collection_ball.gd")
const AtomImpact = preload("res://scripts/atom_impact.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run_checks")

func run_checks() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.persistence_enabled = false
	root.add_child(main)
	var arena = main.collection_map
	arena.set_physics_process(false)
	await process_frame
	await process_frame
	check(arena.cargo.is_empty(), "Empty initial cargo")
	var book_button: Button = main.map_page.find_child("CollectionButton", true, false)
	book_button.pressed.emit()
	check(main.laboratory.discovery.visible and arena.controls_blocked, "The book opens the collection without leaving the map")
	main.laboratory.discovery.get_ok_button().pressed.emit()
	check(not main.laboratory.discovery.visible and not arena.controls_blocked and main.map_page.visible, "Closing the collection resumes the same map")
	check(main.finish_button.disabled, "Cannot finish empty collection")
	arena.finish_collection()
	check(arena.active and main.assembly_atoms.is_empty(), "Empty handoff rejected")
	check(arena.free_atoms.size() == 48, "Guaranteed initial supply")
	var counts := {"H": 0, "O": 0}
	for atom in arena.free_atoms.values():
		check(atom.element_id in ["H", "O"], "No locked elements")
		counts[atom.element_id] += 1
	check(counts.H == 24 and counts.O == 24, "Balanced H/O supply")
	check_airflow(arena)
	# Keep the explicit pickup fixtures clear of the steering tests.
	for id in 3:
		arena.free_atoms[id].position = Vector2(80 + id * 45, 105)
	var initial: Vector2 = arena.collector.position
	arena.camera.force_update_scroll()
	var center: Vector2 = arena.get_global_transform_with_canvas() * initial
	map_click(center + Vector2(0, 100), true)
	arena._physics_process(0.1)
	check(arena.collector.position == initial and arena.shots.is_empty(), "Holding left no longer steers or fires an empty bag")
	map_click(center + Vector2(0, 100), false)
	var menu_button: Button = main.map_page.find_child("MenuButton", true, false)
	var menu_center := menu_button.get_global_rect().get_center()
	map_click(menu_center, true)
	arena._physics_process(0.1)
	check(arena.collector.position == initial, "Pressing the menu button does not steer")
	map_click(menu_center, false)
	check(main.pause_menu.visible and paused, "Map menu pauses the collection")
	for button in main.pause_menu.find_children("*", "Button", true, false):
		if button.text == "Nová hra":
			button.pressed.emit()
			break
	check(main.reset_confirmation.visible and not paused, "New game is available from the menu and requires confirmation")
	main.reset_confirmation.get_cancel_button().pressed.emit()
	await process_frame
	Input.action_press("move_right")
	arena._physics_process(0.1)
	Input.action_release("move_right")
	check(is_equal_approx(arena.collector.position.x - initial.x, 25.5), "Actual input moves collector")
	arena.collector.position = initial
	Input.action_press("move_right")
	Input.action_press("move_down")
	arena._physics_process(0.1)
	Input.action_release("move_right")
	Input.action_release("move_down")
	check(is_equal_approx(arena.collector.position.distance_to(initial), 25.5), "No diagonal speed boost")
	arena.collector.position = initial
	arena.camera.force_update_scroll()
	var mouse_target: Vector2 = arena.get_global_transform_with_canvas() * (initial + Vector2.UP * 86.0)
	map_click(mouse_target, true, MOUSE_BUTTON_RIGHT)
	arena._physics_process(0.1)
	var mouse_position: Vector2 = arena.collector.position
	check(mouse_position.is_equal_approx(initial + Vector2.UP * 25.5) and arena.shots.is_empty(), "Holding right follows the cursor even with an empty bag")
	map_click(mouse_target, false, MOUSE_BUTTON_RIGHT)
	arena._physics_process(0.1)
	check(arena.collector.position == mouse_position, "Releasing right stops mouse movement")
	var margin := Vector2.ONE * float(arena.collector.EDGE_MARGIN)
	var bag_margin := Vector2.ONE * float(arena.collector.bag.RADIUS)
	for direction in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		arena.collector.move_in_arena(direction, 100)
		var corner: Vector2 = arena.collector.position
		var expected := Vector2(margin.x if direction.x < 0 else arena.WORLD_SIZE.x - margin.x, margin.y if direction.y < 0 else arena.WORLD_SIZE.y - margin.y)
		check(corner.is_equal_approx(expected), "The chassis reaches the corner without reserving room for the bag")
		for angle in 16:
			arena.collector.aim_at(corner + Vector2.from_angle(angle * TAU / 16.0) * 100.0)
			var bag_center: Vector2 = arena.collector.bag.global_position
			check(bag_center.is_equal_approx(bag_center.clamp(bag_margin, arena.WORLD_SIZE - bag_margin)), "The bag stays inside while aiming at a corner")
			check(is_equal_approx(bag_center.distance_to(corner), arena.collector.BAG_OFFSET.length()), "The bag keeps its tether length at the corner")
	arena.collector.position = Vector2(arena.WORLD_SIZE.x - margin.x - 45.0, arena.WORLD_SIZE.y / 2.0)
	arena.camera.force_update_scroll()
	await process_frame
	Input.action_press("move_right")
	arena._physics_process(0.25)
	Input.action_release("move_right")
	check(is_equal_approx(arena.collector.position.x, arena.WORLD_SIZE.x - margin.x), "Keyboard movement reaches the wall")
	# The intake follows the cursor even while the player stands still.
	arena.collector.position = Vector2(315, 295)
	arena.camera.force_update_scroll()
	arena._physics_process(0)
	var forward := Vector2.from_angle(arena.collector.heading)
	arena.free_atoms[0].position = arena.collector.position + forward * 32.0
	arena._physics_process(0)
	check(arena.cargo.size() == 1 and not arena.free_atoms.has(0), "Intake pickup removes free atom")
	check(not arena.collect_atom(0), "Duplicate pickup rejected")
	check(not main.finish_button.disabled, "Finish enabled after pickup")
	arena.free_atoms[1].position = arena.collector.position - forward * 32.0
	arena._physics_process(0)
	check(arena.cargo.size() == 1, "Back of the vacuum does not collect atoms")
	arena.free_atoms[1].position = arena.collector.position + forward * 32.0
	arena._physics_process(0)
	check(arena.cargo.size() == 2, "Intake picks up a second atom")
	var bag = arena.collector.bag
	var particle = bag.atoms[0]
	var original_offset: Vector2 = particle.position
	arena.collector.aim_at(arena.collector.position - forward * 100.0)
	check(bag.position.is_equal_approx(arena.collector.BAG_OFFSET.rotated(arena.collector.heading)), "Bag follows the rear of the vacuum as it aims")
	arena._advance_bag(0.04)
	check(particle.get_parent() == bag and particle.position != original_offset, "Collected atom moves freely inside the bag")
	for id in range(1, 12):
		arena.collect_atom(id)
	check(arena.cargo.size() == 12 and arena.free_atoms.size() == 36, "Capacity preserves total atom count")
	check(not arena.collect_atom(12) and arena.free_atoms.has(12), "Full collector leaves extra atom on map")
	check(not arena.collector.suction_enabled, "Full collector stops pulling atoms")
	check_bag_impact(arena)
	arena.collector.move_in_arena(Vector2(-1, -1), 100)
	check(bag.global_position.x >= bag.RADIUS and bag.global_position.y >= bag.RADIUS, "Bag stays within the map when the player reaches an edge")
	arena.collector.position = arena.WORLD_SIZE / 2
	await process_frame
	arena.camera.force_update_scroll()
	var hud_before: Vector2 = main.cargo_label.get_global_transform_with_canvas().origin
	var camera_before: Vector2 = arena.camera.get_screen_center_position()
	var atom_before: Vector2 = arena.free_atoms[12].position
	arena.collector.position += Vector2(180, 0)
	arena.camera.force_update_scroll()
	check(arena.camera.get_screen_center_position().x > camera_before.x, "Camera follows movement")
	check(main.cargo_label.get_global_transform_with_canvas().origin == hud_before, "HUD stays fixed as camera moves")
	check(arena.free_atoms[12].position == atom_before, "Camera does not relocate world atoms")
	await screenshot("res://artifacts/a1-map.png")
	var field_exit: Vector2 = arena.collector.position
	main.finish_button.pressed.emit()
	check(not arena.active and main.preview_page.visible, "Button enters handoff and freezes map")
	arena._physics_process(0.1)
	check(arena.cargo.size() == 12 and arena.free_atoms.size() == 36, "Handoff preserves collection state")
	check(main.assembly_atoms == arena.cargo and main.assembly_atoms.size() == 12, "All IDs and elements survive handoff")
	main.assembly_atoms[0]["element"] = "test"
	check(arena.cargo[0]["element"] == "H", "Handoff is an independent deep copy")
	main.assembly_atoms[0]["element"] = "H"
	arena.finish_collection()
	check(main.assembly_atoms.size() == 12, "Repeated handoff does not duplicate atoms")
	check(not arena.collect_atom(12), "Cannot collect during preview")
	await screenshot("res://artifacts/a1-handoff.png")
	main.preview_page.finalize_assembly()
	main.laboratory.garage_button.pressed.emit()
	main.garage.next_button.pressed.emit()
	var fresh_arena: Node2D = main.collection_map
	check(fresh_arena != arena and fresh_arena.active and fresh_arena.cargo.is_empty(), "The garage starts a fresh collection")
	check(fresh_arena.collector.position == field_exit and field_exit != fresh_arena.arena_size / 2, "Returning from the garage resumes at the departure position")
	fresh_arena.set_physics_process(false)
	for id in range(12):
		fresh_arena.collect_atom(id)
	check_bag_impact(fresh_arena)
	check_survival(main, fresh_arena)
	check_atom_shots(main)
	check_barrier_collisions(main.collection_map)
	check_water_mission(main)
	check_water_projectile(main.collection_map)
	check_cart_mission(main)
	check_boss(main)
	check_boss_warning_and_supplies()
	main.queue_free()
	await process_frame
	if OS.is_debug_build():
		await check_debug_menu()
	if failures.is_empty():
		print("A1 PASS: input, suction, bag collisions, handoff, pickups, health, speed, ammo and gamma collisions")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)

func check_debug_menu() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.persistence_enabled = false
	root.add_child(game)
	game.collection_map.set_physics_process(false)
	var shortcut := InputEventKey.new()
	shortcut.physical_keycode = KEY_F10
	shortcut.ctrl_pressed = true
	shortcut.shift_pressed = true
	shortcut.pressed = true
	Input.parse_input_event(shortcut)
	await process_frame
	var menu = game.debug_menu
	check(menu.visible and paused, "Ctrl+Shift+F10 opens the debug overlay and pauses gameplay")
	var stock_before: Dictionary = game.inventory.stock.duplicate()
	menu.reactions_tab.button_pressed = true
	menu.reactions_tab.pressed.emit()
	await process_frame
	await process_frame
	check(menu.reactions_page.is_visible_in_tree() and not menu.picker.is_visible_in_tree() and paused,
		"The reaction tab replaces developer actions without unpausing")
	var formulas: Array[String] = []
	for label in menu.reactions_page.find_children("*", "Label", true, false):
		if label.text.contains("→") or label.text.contains("⇌"):
			formulas.append(label.text)
	var lab = game.laboratory.experiment
	for id in lab.catalog.experiments:
		var recipe: Dictionary = lab.catalog.experiments[id]
		if recipe.products.is_empty() or id == "iron_rusting":
			continue
		var equation: String = recipe.get("equation", lab.quantities(recipe.reactants) + " → " + lab.quantities(recipe.products))
		check(equation in formulas, "Debug formula available before unlock: " + id)
	check("3 C + 2 O₂ → 2 CO + CO₂" in formulas and "4 Fe + 3 O₂ + 2n H₂O → 2 Fe₂O₃·nH₂O" in formulas,
		"Mixed carbon and rust use formulas")
	check(formulas.count("2 H₂O₂ → 2 H₂O + O₂") == 1 and formulas.count("2 H₂ + O₂ → 2 H₂O") == 1,
		"The scale does not duplicate reactions in the developer menu")
	check(game.inventory.stock == stock_before and "C" not in game.research.available_elements and lab.instrument_id == "burner",
		"Browsing does not unlock elements, grant stock or change the current instrument")
	menu.tools_tab.button_pressed = true
	menu.tools_tab.pressed.emit()
	check(menu.picker.is_visible_in_tree() and not menu.reactions_page.visible, "Return to developer tools")
	for index in menu.picker.item_count:
		if not menu.picker.is_item_separator(index) and menu.picker.get_item_metadata(index).id == "Mg":
			menu.picker.select(index)
			break
	menu.quantity.get_line_edit().text = "5"
	menu.add_button.pressed.emit()
	check(game.inventory.stock.Mg == 5 and game.inventory.shop_unlocked() and game.laboratory.rows.Mg.button.visible,
		"Granting magnesium adds the selected quantity and makes the shop progression and inventory available")
	check(not game.inventory.has_boss_elements() and not is_instance_valid(game.collection_map.boss),
		"Granting one shop element does not start the boss")
	menu.skip_boss_button.pressed.emit()
	var boss = game.collection_map.boss
	check(is_instance_valid(boss) and boss.wreck and menu.skip_boss_button.disabled and "C" in game.research.available_elements,
		"Skip defeats the boss through the normal victory path without its inventory prerequisites")
	var saved: Dictionary = game.save_service.validate(JSON.parse_string(JSON.stringify(game.save_service.snapshot(game.inventory, game.research))))
	check(not saved.is_empty() and saved.inventory.Mg == 5 and saved.boss_wreck.is_finite(),
		"Debug stock and the skipped encounter survive the standard save format")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	Input.parse_input_event(escape)
	await process_frame
	check(not menu.visible and not game.pause_menu.visible and not paused, "Esc closes the developer overlay and resumes the game")
	game.queue_free()
	await process_frame

func check_airflow(arena: Node2D) -> void:
	var collector = arena.collector
	var origin: Vector2 = collector.position
	collector.aim_at(origin + Vector2.RIGHT)
	var near: Vector2 = collector.suction_velocity(origin + Vector2(70, 0))
	var far: Vector2 = collector.suction_velocity(origin + Vector2(150, 0))
	check(near.x < far.x and far.x < 0.0, "Suction is stronger near the intake")
	check(collector.suction_velocity(origin + Vector2(50, 90)) == Vector2.ZERO, "Suction only applies inside the invisible cone")
	collector.aim_at(origin + Vector2.LEFT)
	check(collector.suction_velocity(origin + Vector2(70, 0)) == Vector2.ZERO, "Suction direction changes when the intake turns")
	collector.aim_at(origin + Vector2.RIGHT)
	var atom = arena.free_atoms[2]
	atom.position = origin + Vector2(112, 40)
	atom.velocity = Vector2(0, 75)
	var start: Vector2 = atom.position
	var drift_only: Vector2 = atom.position + atom.velocity * 0.02
	arena._advance_free_atoms(0.02)
	check(atom.position.x == start.x and atom.position.y > start.y and atom.position.y < drift_only.y, "Braking slows the atom along its original track")
	check(collector.suction_trails.has(2) and atom.velocity.y > 0.0 and atom.velocity.y < 75.0, "The atom shows white particles from the beginning of braking")
	collector.aim_at(origin + Vector2.LEFT)
	var remaining_velocity: Vector2 = atom.velocity
	var unobstructed: Vector2 = atom.position + remaining_velocity * 0.02
	arena._advance_free_atoms(0.02)
	check(atom.position.is_equal_approx(unobstructed) and atom.velocity == remaining_velocity and not collector.suction_trails.has(2), "Interrupted suction stops the particles and preserves the remaining drift")

	collector.aim_at(origin + Vector2.RIGHT)
	var track_x: float = atom.position.x
	for tick in 60:
		if atom.velocity == Vector2.ZERO:
			break
		arena._advance_free_atoms(1.0 / 60.0)
	check(atom.velocity == Vector2.ZERO and atom.position.x == track_x, "Uninterrupted braking brings the atom to zero before turning it")
	var stopped_at: Vector2 = atom.position
	arena._advance_free_atoms(1.0 / 60.0)
	check(atom.position.x < stopped_at.x and atom.position.y < stopped_at.y, "After stopping, the atom accelerates toward the intake")
	for id in range(3, 7):
		arena.free_atoms[id].position = origin + Vector2(122, (id - 5) * 9)
		arena.free_atoms[id].velocity = Vector2.DOWN * 40.0
	arena._advance_free_atoms(0.02)
	for id in range(3, 7):
		check(collector.suction_trails.has(id) and not collector.suction_trails[id].particles.is_empty(), "Each affected atom can display its own particles")

func check_bag_impact(arena: Node2D) -> void:
	arena.collector.position = arena.WORLD_SIZE / 2.0
	var bag = arena.collector.bag
	var particle = bag.atoms[0]
	for candidate in bag.atoms:
		if candidate.position.x < particle.position.x:
			particle = candidate
	var direction := Vector2.LEFT
	particle.position = direction * (bag.INNER_RADIUS - 0.7)
	particle.velocity = direction * 100.0
	arena._advance_bag(0.025)
	check(particle.velocity.x > 0.0 and arena.cargo.size() == 12, "Intact fabric reflects particles")
	arena.ball_spawn_in = 0.0
	arena._advance_balls(0.01)
	check(arena.balls.size() == 1, "Gamma particles spawn and move in the collection map")
	if arena.balls.is_empty():
		return
	var ball = arena.balls[0]
	check(ball.position.distance_to(arena.collector.position) >= 517.9, "A new gamma spawns outside the 520-pixel exclusion zone before its first movement step")
	ball.global_position = bag.to_global(direction * (bag.RADIUS + ball.RADIUS - 1.0))
	arena._advance_balls(0.0)
	check(bag.tears.size() == 1 and bag.tears[0].is_equal_approx(direction) and arena.balls.is_empty(), "A hit opens the fabric at the contact angle")
	var escaped_id: int = particle.atom_id
	particle.position = direction * (bag.INNER_RADIUS - 0.7)
	particle.velocity = direction * 100.0
	arena._advance_bag(0.025)
	check(particle.get_parent() == arena and arena.free_atoms.get(escaped_id) == particle, "A particle exits only after reaching the tear")
	check(arena.cargo.size() + arena.free_atoms.size() == 48 and arena.cargo.size() < 12 and arena.collector.suction_enabled, "Escape updates cargo count and reopens the intake")
	check(not arena.collect_atom(escaped_id), "A leaking particle is not immediately sucked back in")
	var escaped_ids: Array[int] = []
	for atom in arena.free_atoms.values():
		if atom.suction_cooldown > 0.0:
			escaped_ids.append(atom.atom_id)
	arena._advance_free_atoms(arena.ESCAPE_COOLDOWN)
	for id in escaped_ids:
		check(arena.collect_atom(id), "Escaped particle can be collected again by ID")
	check(arena.cargo.size() == 12, "Recovered particles refill the bag")

func check_survival(main: Control, arena: Node2D) -> void:
	check(arena.lives == 5 and main.health_hearts.size() == 5 and main.health_hearts[4].text == "♥", "The robot starts with five visible hearts")
	var bag_pickup = arena.pickups[0]
	var heal_pickup = arena.pickups[1]
	var bag = arena.collector.bag
	check(bag_pickup.visible and heal_pickup.visible and not bag.tears.is_empty(), "Map starts with both pickups and the test bag is damaged")
	var original_atoms: Array = bag.atoms.duplicate()
	var original_cargo: Array = arena.cargo.duplicate(true)
	arena.collector.position = bag_pickup.position
	arena._advance_pickups(0.1)
	check(not bag_pickup.visible and bag.tears.is_empty() and bag.impact_time == 0.0, "Picking up a bag removes all damage")
	check(bag.atoms == original_atoms and arena.cargo == original_cargo and not arena.collector.suction_enabled, "Replacing a full bag preserves every atom and keeps suction off")
	arena.collector.position = heal_pickup.position
	arena._advance_pickups(0.1)
	check(heal_pickup.visible and arena.lives == 5, "A heal pickup stays on the map when all hearts are full")

	add_ball(arena, bag.position + arena.collector.position)
	arena._advance_balls(0.0)
	check(arena.lives == 5 and not bag.tears.is_empty(), "A bag hit damages the bag only")
	add_ball(arena, arena.collector.position)
	arena._advance_balls(0.0)
	check(arena.lives == 4 and main.health_hearts[4].text == "♡", "A body hit costs exactly one heart in the HUD")
	arena._advance_pickups(0.1)
	check(arena.lives == 5 and main.health_hearts[4].text == "♥" and not heal_pickup.visible, "The green cross restores one heart")
	arena._advance_pickups(arena.PICKUP_RESPAWN_TIME)
	check(bag_pickup.visible and heal_pickup.visible, "Used pickups reappear")

	arena.collector.position = arena.WORLD_SIZE / 2.0
	var atom = arena.free_atoms.values()[0]
	atom.position = Vector2(220, 220)
	atom.velocity = Vector2.RIGHT * 100.0
	var ball := add_ball(arena, Vector2(320, 320))
	ball.velocity = Vector2.RIGHT * 100.0
	arena.collection_time = 9.95
	arena._physics_process(0.1)
	check(is_equal_approx(arena.ball_speed_multiplier, 1.0) and absf(atom.position.x - 230.0) < 0.001 and absf(ball.position.x - 330.0) < 0.001, "Regular collection keeps the original particle speeds")
	arena.collection_time = 239.95
	arena._physics_process(0.1)
	check(is_equal_approx(arena.ball_speed_multiplier, 1.0), "Long runs without a boss do not speed gamma up")

	var ball_count: int = arena.balls.size()
	arena.collection_time = 0.0
	arena.ball_spawn_in = 1.0
	arena._advance_balls(0.8)
	check(arena.balls.size() == ball_count, "A fresh run uses the baseline spawn rate")
	arena.collection_time = 60.0
	arena.ball_spawn_in = 1.0
	arena._advance_balls(0.8)
	check(arena.balls.size() == ball_count + 1, "The same countdown produces a ball sooner in a longer run")

	main.inventory.credit({"hydrogen": 1})
	arena.collector.position += Vector2(155, -95)
	for hit in 5:
		add_ball(arena, arena.collector.position)
		arena._advance_balls(0.0)
	check(arena.lives == 0 and not arena.active and main.collection_over.visible, "Losing the last heart ends the collection and shows retry")
	var retry: Button = main.collection_over.find_child("RetryCollection", true, false)
	retry.pressed.emit()
	check(main.collection_map != arena and main.collection_map.lives == 5 and main.collection_map.ball_speed_multiplier == 1.0 and main.inventory.stock.hydrogen == 1 and not main.collection_over.visible, "Retry starts a new run without resetting saved discoveries or inventory")
	check(main.collection_map.collector.position == main.collection_map.arena_size / 2, "Death moves the respawn back to the center")

func check_atom_shots(main: Control) -> void:
	var arena = main.collection_map
	arena.set_physics_process(false)
	for id in [0, 1, 2]:
		arena.collect_atom(id)
	check(main.ammo_selector.rounds.map(func(item): return item.element) == ["H", "O"], "The roulette shows each available atom type once")
	var wheel := InputEventMouseButton.new()
	wheel.position = root.get_visible_rect().get_center()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	root.push_input(wheel, true)
	check(arena.ammo_index == 1 and main.ammo_selector.selected == 1, "The mouse wheel selects the next atom")
	arena.camera.force_update_scroll()
	var origin: Vector2 = arena.collector.position
	var click: Vector2 = arena.get_global_transform_with_canvas() * (origin + Vector2.RIGHT * 150)
	map_click(click, true)
	map_click(click, false)
	if arena.shots.is_empty():
		check(false, "Left click launches an atom")
		return
	check(arena.shots.size() == 1 and arena.cargo.map(func(item): return item.id) == [0, 2], "The shot removes the chosen atom and preserves the order of the rest")
	check(main.ammo_selector.rounds.map(func(item): return item.element) == ["H"], "The roulette removes the last spent atom type")
	var shot = arena.shots[0]
	check(shot.atom.atom_id == 1 and shot.direction.is_equal_approx(Vector2.RIGHT), "The shot records the cursor direction on the click")
	arena.collector.aim_at(origin + Vector2.UP)
	arena._advance_shots(arena.SHOT_LOAD_TIME * 0.5)
	check(shot.atom.scale.x > 0.49 and shot.atom.scale.x < 1.0, "The atom grows as it moves from the bag to the robot")
	arena._advance_shots(arena.SHOT_LOAD_TIME)
	var gamma := add_ball(arena, origin + Vector2.RIGHT * 125.0)
	arena._advance_shots(0.3)
	check(arena.shots.is_empty() and not arena.balls.has(gamma) and gamma.is_queued_for_deletion(), "A sweeping shot destroys both the atom and the gamma particle")
	var impacts: Array = arena.get_children().filter(func(node): return node is AtomImpact)
	check(impacts.size() == 1, "The shot spawns one impact effect")
	if not impacts.is_empty():
		var impact: AtomImpact = impacts[0]
		var contact: Vector2 = origin + Vector2.RIGHT * (125.0 - shot.atom.RADIUS - gamma.RADIUS)
		check(impact.position.is_equal_approx(contact) and impact.fragments.shards.size() == 24, "The atom splits into shards at the swept contact")
		impact._process(AtomImpact.DURATION + 0.1)
		check(impact.is_queued_for_deletion(), "The effect cleans itself up after fading")
	check(arena.fire_selected_atom(), "A second shot can be fired after the hit")
	var miss = arena.shots[0]
	for step in 90:
		arena._advance_shots(1.0 / 60.0)
	check(arena.shots.is_empty() and arena.free_atoms.has(miss.atom.atom_id) and miss.atom.velocity == Vector2.ZERO, "A missed shot slows to rest and becomes collectible again")

func check_barrier_collisions(arena: Node2D) -> void:
	var origin: Vector2 = arena.collector.position
	arena.robot_module = "hydrogen_peroxide"
	arena.ability_cooldown = 0.0
	var atom = arena.free_atoms[3]
	atom.position = origin + Vector2(170, 0)
	atom.velocity = Vector2.LEFT * 50.0
	var repelled := add_ball(arena, origin + Vector2(0, -170))
	var atom_target := add_ball(arena, origin + Vector2(330, 0))
	atom_target.velocity = Vector2.LEFT * 40.0
	var gamma_target := add_ball(arena, origin + Vector2(0, -330))
	gamma_target.velocity = Vector2.DOWN * 45.0
	check(arena.activate_ability(), "The H₂O₂ barrier activates")
	arena._advance_water_barrier(0.48)
	check(atom.barrier_deflected and repelled.barrier_deflected and not gamma_target.barrier_deflected, "The barrier arms particles inside its perimeter")
	arena._advance_free_atoms(0.32)
	check(atom.is_queued_for_deletion() and not arena.free_atoms.has(3), "A repelled free atom shatters on impact")
	check(not arena.balls.has(atom_target) and atom_target.dissolve_elapsed == 0.0 and atom_target.dissolve_duration == 1.5, "A gamma hit by a repelled atom starts a 1.5 second dissolve")
	var impacts: Array = arena.get_children().filter(func(node): return node is AtomImpact and not node.is_queued_for_deletion())
	check(impacts.size() == 1 and impacts[0].duration == 1.5, "The repelled atom shatters over 1.5 seconds")
	if not impacts.is_empty():
		impacts[0]._process(1.49)
		check(not impacts[0].is_queued_for_deletion(), "Fragments are still alive just before 1.5 seconds")
		impacts[0]._process(0.02)
		check(impacts[0].is_queued_for_deletion(), "Fragments are removed after 1.5 seconds")
	arena._resolve_gamma_clashes(0.32)
	check(not arena.balls.has(repelled) and not arena.balls.has(gamma_target), "Clashing gammas stop interacting immediately")
	check(repelled.dissolve_elapsed == 0.0 and gamma_target.dissolve_elapsed == 0.0 and not repelled.is_queued_for_deletion(), "Both gammas start dissolving from the collision point")
	check(repelled.dissolve_duration == 1.5 and gamma_target.dissolve_duration == 1.5, "Both gammas dissolve over 1.5 seconds after clashing")
	repelled._process(1.49)
	check(not repelled.is_queued_for_deletion(), "The clashing gamma remains visible while its tail disappears")
	repelled._process(0.02)
	check(repelled.is_queued_for_deletion(), "The clashing gamma is removed once the dissolve ends")

func check_water_mission(main: Control) -> void:
	var arena = main.collection_map
	main._process(0.0)
	check(not arena.water_mission.available and not main.water_quest_marker.visible, "The mission and its marker are hidden before water is discovered")
	arena.robot_module = "hydrogen"
	arena.ability_cooldown = 0.0
	arena.ball_spawn_in = 100.0
	arena.clear_cargo()
	var origin: Vector2 = arena.collector.position
	arena.collector.aim_at(origin + Vector2.RIGHT * 100.0)
	check(arena.activate_ability() and arena.ability_cooldown == 8.0 and arena.water_bubbles.size() == 1 and arena.water_projectiles.is_empty(), "The H₂O ability launches just a bubble even with an empty bag")
	var bubble = arena.water_bubbles[0]
	var gamma := add_ball(arena, bubble.position + Vector2.RIGHT * 110.0)
	check(arena._bubble_hit(arena.balls.find(gamma), Vector2.LEFT * 130.0) and arena.water_bubbles.is_empty() and gamma.is_queued_for_deletion(), "The standalone bubble pops and absorbs one gamma")
	check(not main.inventory.equip_weapon("water_rifle"), "The water rifle cannot be equipped before delivery")
	main._discover_products({"water": 1})
	main._process(0.0)
	check(arena.water_mission.available and main.water_quest_marker.visible and main.water_quest_marker.text == "?", "Discovering water reveals the station and an NPC question mark")
	check(main.water_mission_label.visible and main.water_mission_label.text.contains("?"), "The guide explains how to meet the robot when water is discovered")
	check(arena.water_mission.ingredient_slot("H") < 0, "The station waits until the player meets the robot")
	check(arena.water_mission.get_index() < arena.free_atoms[11].get_index(), "Loose atoms draw above the station and its hatch")
	var station: Vector2 = arena.water_mission.station
	var receiver: Vector2 = arena.water_mission.receiver
	check(station.x < receiver.x and station.y < receiver.y, "The water station sits diagonally across from the thirsty robot")
	arena.collector.position = receiver - Vector2(170, 55)
	arena.camera.force_update_scroll()
	var world_to_view: Transform2D = arena.get_global_transform_with_canvas()
	var view: Rect2 = arena.get_viewport_rect()
	var station_screen := world_to_view * station
	check(view.has_point(station_screen - Vector2(70, 100)) and station_screen.x < view.size.x * 0.25 and station_screen.y < view.size.y / 3.0, "The complete water station is in the upper-left of the shared view")
	check(view.has_point(world_to_view * (receiver + Vector2(55, 55))), "The thirsty robot is visible across from the station")
	arena.collector.position = arena.water_mission.receiver
	arena._advance_water_mission(0.1)
	main._process(0.0)
	check(main.inventory.water_quest_started and main.water_quest_marker.text == "!" and main.water_quest_toast.visible, "Approaching the robot starts the quest and marks the water station")
	check(main.water_mission_label.text.contains("0/2 H, 0/1 O"), "The station lesson displays the required ingredients")
	var mission = arena.water_mission
	arena.collector.position = station - Vector2(150, 0)
	arena.collector.aim_at(station)
	check(not arena.fire_selected_atom(), "An empty bag cannot fire ingredients")
	for id in [11, 13, 12, 14]:
		arena.free_atoms[id].suction_cooldown = 0.0
		arena.collect_atom(id)
		check(arena.fire_selected_atom(), "The player can shoot each ingredient into the intake")
		arena._advance_shots(arena.SHOT_LOAD_TIME)
		arena._advance_shots(0.25)
		if id == 13:
			check(mission.ingredients[0].atom_id == 11 and arena.shots.size() == 1, "The second oxygen passes through the intake")
			for i in 10:
				arena._advance_shots(0.15)
			check(arena.free_atoms.has(13), "An excess ingredient lands and can be collected again")
		check(arena.water_projectiles.is_empty(), "A water projectile only forms after the assembly animation")
	check(arena.cargo.is_empty() and mission.ingredient_slot("H") < 0, "Exactly two hydrogen and one oxygen fill the station")
	main._process(0.0)
	check(main.water_mission_label.text.contains("2/2 H, 1/1 O"), "The HUD counts atoms in the station")
	var attached_position: Vector2 = mission.ingredients[0].position
	var half_time: float = mission.ASSEMBLY_TIME * 0.5
	arena._advance_water_mission(half_time)
	check(mission.ingredients[0].position != attached_position and arena.water_projectiles.is_empty(), "The attached atoms slide into their molecular shape")
	arena._advance_water_mission(half_time)
	check(mission.has_prepared_water() and arena.water_projectiles.size() == 1, "The station assembles one water molecule")
	arena._advance_water_projectiles(1.0)
	check(mission.has_prepared_water() and mission.prepared_water.position == station, "The completed water remains stationary")
	check(not arena.fire_selected_atom(), "A normal click outside the station leaves the water in place")
	arena.collector.position = station
	check(arena.fire_selected_atom() and arena.cargo.is_empty() and not mission.has_prepared_water(), "Clicking inside the station sends the water without another atom")
	for i in 120:
		arena._advance_water_projectiles(0.2)
	check(arena.water_mission.delivered and main.inventory.water_rifle_unlocked and arena.water_projectiles.is_empty(), "The intact water shot crosses the map and revives the robot")
	main._process(0.0)
	check(arena.water_mission.waiting_robot.visible and arena.water_mission.speech_left > 0.0 and not main.water_quest_marker.visible, "The robot thanks the player and the quest marker disappears")
	check(main.water_mission_label.text.contains("vozíkom") and main.water_quest_toast_label.text.contains("Menu → Robot"), "Delivery keeps the rifle equipment hint and introduces the cart quest")
	check(arena.water_mission.ingredient_slot("H") < 0, "The station stops accepting ingredients once the quest is complete")
	check(is_zero_approx(arena.water_mission._hatch_closure()), "The hatch starts open at delivery")
	var close_time: float = arena.water_mission.HATCH_CLOSE_TIME
	arena._advance_water_mission(close_time * 0.5)
	check(is_equal_approx(arena.water_mission._hatch_closure(), 0.5), "The hatch closes gradually")
	arena._advance_water_mission(close_time * 0.5)
	check(is_equal_approx(arena.water_mission._hatch_closure(), 1.0), "The hatch finishes closing")
	arena._advance_water_mission(3.2 - close_time)
	check(arena.water_mission.waiting_robot.position != arena.water_mission.receiver and arena.water_mission.waiting_robot.visible, "The revived robot walks away after thanking the player")
	arena._advance_water_mission(2.0)
	check(not arena.water_mission.waiting_robot.visible, "The robot leaves once its departure animation ends")
	main._open_garage()
	check(not main.garage.weapon_buttons.water_rifle.disabled, "The recovered rifle appears unlocked in the garage")
	var weapon_drag := {"garage": main.garage, "weapon_id": "water_rifle"}
	main.garage._drop_weapon(Vector2.ZERO, weapon_drag)
	check(main.garage.robot.water_cannon_equipped and main.garage.weapon_slot_label.text == "Vodná puška", "The garage equips and previews the water cannon")
	main._close_garage()
	check(arena.robot_weapon == "water_rifle" and not arena.weapon_active and is_zero_approx(arena.collector.water_extension), "The installed water rifle starts stowed on the field")
	var checkpoint: Dictionary = main.save_service.validate(main.save_service.snapshot(main.inventory, main.research))
	check(checkpoint.water_quest_started and checkpoint.water_rifle_unlocked and checkpoint.robot_weapon == "water_rifle", "Quest, weapon unlock and equipment survive save validation")
	arena.collector.position = origin

func switch_water_mode(arena: Node2D, enabled: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_R
	key.physical_keycode = KEY_R
	key.pressed = true
	root.push_input(key, true)
	check(arena.weapon_active == enabled, "R toggles the installed attachment")
	key.echo = true
	root.push_input(key, true)
	check(arena.weapon_active == enabled, "Holding R does not repeatedly toggle the attachment")
	key.echo = false
	key.pressed = false
	root.push_input(key, true)
	arena.collector.advance_water_cannon(0.5)
	check(is_equal_approx(arena.collector.water_extension, 1.0 if enabled else 0.0), "Releasing R lets the transformation reach the requested endpoint")

func check_water_projectile(arena: Node2D) -> void:
	switch_water_mode(arena, true)
	check(not arena.fire_selected_atom(), "The water rifle does not fire without ingredients")
	for id in [4, 5, 6, 8, 9, 10]:
		arena.free_atoms[id].suction_cooldown = 0.0
		arena.collect_atom(id)
	var origin: Vector2 = arena.collector.position
	arena.collector.aim_at(origin + Vector2.RIGHT * 100.0)
	var contents: Array = arena.cargo.duplicate(true)
	check(arena.toggle_weapon(), "A loaded attachment can be stowed")
	arena.collector.advance_water_cannon(0.2)
	var partial: float = arena.collector.water_extension
	check(partial > 0.0 and partial < 1.0 and not arena.fire_selected_atom(), "Stowing animates and prevents an accidental atom shot")
	check(arena.toggle_weapon() and is_equal_approx(arena.collector.water_extension, partial), "Reversing mid-animation preserves the current extension")
	arena.collector.advance_water_cannon(0.1)
	check(arena.collector.water_extension > partial and not arena.fire_selected_atom(), "Reversing extends smoothly without firing water")
	switch_water_mode(arena, false)
	check(arena.ammo_types.map(func(item): return item.element) == ["H", "O"], "Stowing restores the vacuum's individual atom choices")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	arena.handle_map_input(wheel)
	check(arena.ammo_index == 1, "The stowed vacuum can select oxygen")
	switch_water_mode(arena, true)
	switch_water_mode(arena, false)
	check(arena.ammo_index == 1, "The vacuum remembers the selected oxygen after a water-mode cycle")
	switch_water_mode(arena, true)
	check(arena.cargo == contents and arena.shots.is_empty() and arena.water_projectiles.is_empty(), "Changing modes never spends cargo or launches a shot")
	check(arena.ammo_types.map(func(item): return item.element) == ["H₂O"], "The rifle only offers a funded water round")
	check(arena.fire_selected_atom(), "The water rifle launches a molecule outside of the station")
	var molecule = arena.water_projectiles[0]
	check(arena.cargo.map(func(item): return item.id) == [8, 9, 10] and molecule.atoms.map(func(item): return item.element_id) == ["O", "H", "H"], "Each water projectile consumes a single oxygen and two hydrogen atoms")
	check(molecule.speed == arena.SHOT_SPEED and arena.water_bubbles.is_empty(), "Water rifle rounds have no surrounding bubble")
	arena._advance_water_projectiles(0.9)
	check(molecule.speed == 65.0 and molecule.position.x > origin.x, "The molecule slows to a steady drift")
	arena.collector.aim_at(origin + Vector2.LEFT * 100.0)
	check(arena.fire_selected_atom() and arena.water_projectiles.size() == 2 and arena.ammo_types.is_empty(), "A second water shot keeps the first and spends the last available round")
	var second = arena.water_projectiles[1]
	check_hooked_molecule(arena, second, origin)
	arena._advance_water_projectiles(0.0)
	var gamma := add_ball(arena, molecule.position + Vector2.RIGHT * 120.0)
	check(arena._water_hit(arena.balls.find(gamma), Vector2.LEFT * 130.0, 0.1) and gamma.is_queued_for_deletion(), "An unshielded water round is damaged by its first gamma hit")
	check(molecule.atoms[0] == null and molecule.bonds.all(func(bond): return bond), "An exposed atom is destroyed while its bonds remain visible")
	arena._advance_water_projectiles(0.99)
	check(arena.water_projectiles.has(molecule), "Damaged bonds hold for one second")
	arena._advance_water_projectiles(0.02)
	check(not arena.water_projectiles.has(molecule) and arena.free_atoms.has(4) and arena.free_atoms.has(6), "Remaining atoms become normal free atoms after the glass shatter")

	arena._advance_water_projectiles(0.0)
	var bond_center: Vector2 = second.position + second.offsets[0].lerp(second.offsets[1], 0.5)
	var normal: Vector2 = (second.offsets[1] - second.offsets[0]).normalized().orthogonal()
	if normal.dot(second.position + second.offsets[2] - bond_center) > 0.0:
		normal = -normal
	gamma = add_ball(arena, bond_center + normal * 45.0)
	check(not arena._water_hit(arena.balls.find(gamma), -normal * 46.0, 0.1) and arena.balls.has(gamma), "A gamma striking a bond continues flying")
	check(not second.bonds[0] and second.bonds[1] and arena.free_atoms.has(8), "Breaking one bond frees its hydrogen and leaves OH temporarily attached")
	arena._advance_water_projectiles(1.01)
	check(not arena.water_projectiles.has(second) and arena.free_atoms.has(9) and arena.free_atoms.has(10), "The remaining OH bond shatters and releases both atoms")

func check_cart_mission(main: Control) -> void:
	var arena = main.collection_map
	arena.collector.position = arena.water_mission.receiver
	arena.camera.force_update_scroll()
	arena._advance_cart_mission(0.0)
	var cart = arena.cart_mission
	if not is_instance_valid(cart):
		check(false, "The merchant spawns after the water rifle is unlocked")
		return
	var bed: Vector2 = cart.position + cart.cart_offset
	var view := root.get_visible_rect()
	var canvas: Transform2D = arena.get_global_transform_with_canvas()
	check(not view.has_point(canvas * cart.position) and not view.has_point(canvas * bed), "The merchant and cart spawn outside the camera view")
	main._process(0.0)
	check(main.water_quest_marker.visible and main.water_quest_marker.text == "?", "The new NPC has a directional question mark")
	check(not cart.accepts("H") and not main.shop_tab.visible, "The cart must be visited and the shop is initially locked")
	arena.collector.position = cart.position
	arena._advance_cart_mission(0.1)
	check(main.inventory.cart_quest_started and main.water_quest_toast_label.text.contains("Naplň vozík"), "Meeting the merchant starts the quota quest")
	arena.collector.position = bed + Vector2.UP * 150.0
	arena.collector.aim_at(bed)
	switch_water_mode(arena, false)
	for id in [16, 17, 18, 19]:
		arena.free_atoms[id].suction_cooldown = 0.0
		check(arena.collect_atom(id) and arena.fire_selected_atom(), "A single atom is fired towards the cart")
		arena._advance_shots(0.25)
		arena._advance_shots(0.3)
	check(cart.counts == {"H": 2, "O": 2, "water": 0} and not main.inventory.shop_unlocked(), "The cart counts H and O but still needs water")
	switch_water_mode(arena, true)
	for batch in [[20, 21, 22], [24, 23, 26]]:
		for id in batch:
			arena.free_atoms[id].suction_cooldown = 0.0
			arena.collect_atom(id)
		check(arena.fire_selected_atom(), "A water round is fired towards the cart")
		arena._advance_water_projectiles(0.3)
	check(main.inventory.shop_unlocked() and cart.counts.water == 2, "Two molecular shots finish the quota and unlock the shop")
	check(not cart.accepts("H") and not cart.accepts("water"), "A filled cart does not consume any further shots")
	var saved: Dictionary = main.save_service.validate(main.save_service.snapshot(main.inventory, main.research))
	check(saved.cart_quest_started and saved.cart_delivery == {"H": 2, "O": 2, "water": 2}, "The quota survives save validation")
	main.map_page.hide()
	main.laboratory.show()
	main._refresh_workspace_tabs()
	check(main.workspace_tabs.visible and main.shop_tab.visible, "The shop tab appears beside the lab and garage after the quest")
	main.shop_tab.pressed.emit()
	check(main.shop_page.visible and not main.laboratory.visible, "Selecting the shop opens its own page")
	check(main.shop_page.cards.keys() == ["Mg", "S", "Fe"], "The shop lists magnesium, sulfur and iron")
	main.inventory.stock.hydrogen = 1
	main.inventory.stock.oxygen = 2
	main.inventory.stock.hydrogen_peroxide = 1
	main.shop_page.refresh()
	check(main.shop_page.cards.Mg.button.disabled, "One H₂ cannot pay for magnesium")
	main.shop_page.cards.Mg.button.pressed.emit()
	check(main.inventory.stock.hydrogen == 1 and main.inventory.stock.Mg == 0, "An unfunded purchase leaves stock untouched")
	main.inventory.credit({"hydrogen": 1})
	main.shop_page.refresh()
	for id in ["Mg", "S", "Fe"]:
		check(not main.shop_page.cards[id].button.disabled, "The funded offer can be purchased")
		main.shop_page.cards[id].button.pressed.emit()
		check(main.shop_page.cards[id].button.disabled and main.inventory.stock[id] == 1, "The purchased element enters stock and the offer refreshes")
	check(main.inventory.stock.hydrogen == 0 and main.inventory.stock.oxygen == 0 and main.inventory.stock.hydrogen_peroxide == 0, "All three prices are deducted from the laboratory stock")
	saved = main.save_service.validate(JSON.parse_string(JSON.stringify(main.save_service.snapshot(main.inventory, main.research))))
	check(not saved.is_empty() and saved.inventory.Mg == 1 and saved.inventory.S == 1 and saved.inventory.Fe == 1, "Purchased stock survives JSON save validation")
	check(not saved.available_elements.has("Mg") and not saved.available_elements.has("S") and not saved.available_elements.has("Fe"), "Buying stock does not change field progression")
	main.garage_tab.pressed.emit()
	check(main.garage.visible and not main.shop_page.visible, "The garage tab opens the garage from the shop")
	main.lab_tab.pressed.emit()
	check(main.laboratory.visible and not main.garage.visible, "The lab tab returns from the garage")
	for id in ["Mg", "S", "Fe"]:
		check(main.laboratory.rows[id].row.visible and main.laboratory.rows[id].label.text == "×1", "Purchased elements appear in the visible laboratory inventory")

func check_boss(main: Control) -> void:
	var arena = main.collection_map
	check(not is_instance_valid(arena.boss), "Buying Fe and completing the set never spawn a boss")
	main.laboratory.hide()
	main.map_page.show()
	arena.active = true
	for id in ["Mg", "S", "Fe"]:
		main.inventory.stock[id] = 0
		main._process(0.0)
		check(not main.boss_test_button.visible, "The start button is hidden when any required element is missing")
		main.boss_test_button.pressed.emit()
		check(not is_instance_valid(arena.boss), "The start action also checks the inventory")
		main.inventory.stock[id] = 1
	main._process(0.0)
	check(main.boss_test_button.visible and not is_instance_valid(arena.boss), "All three elements reveal the button without spawning the boss")
	main.boss_test_button.pressed.emit()
	var boss = arena.boss
	check(is_instance_valid(boss) and boss.hp == 1000 and not main.boss_test_button.visible, "Clicking the button starts one encounter and hides the button")
	check(main.inventory.stock.Mg == 1 and main.inventory.stock.S == 1 and main.inventory.stock.Fe == 1, "Starting the boss does not spend the three elements")
	if not is_instance_valid(boss):
		return
	main._process(0.0)
	check(main.boss_hud.visible, "The active encounter shows the Fe HUD")
	arena.ball_spawn_in = 10000.0
	check(is_equal_approx(arena.ball_speed_multiplier, 1.0), "The boss fight starts at the initial gamma speed")
	check_hooked_boss(arena)
	arena.collector.position = boss.position - Vector2(245, 0)
	arena.collector.aim_at(boss.position)
	var fired: Array[int] = []
	boss.fire_side.connect(func(side: int): fired.append(side))
	boss._advance_attack(5.99, arena.collector.position)
	check(boss.attack_phase == boss.AttackPhase.IDLE, "The boss waits six seconds before targeting")
	boss._advance_attack(0.02, arena.collector.position)
	check(boss.turn_left > 6.0 and boss.angular_velocity > 0.0 and boss.angular_velocity < 0.1 and fired.is_empty(), "The boss starts the full turn by accelerating gently")
	var volley_start: int = arena.balls.size()
	var volleys: Array[int] = []
	var last_ball_count := [volley_start]
	boss.fire_side.connect(func(_side: int):
		volleys.append(arena.balls.size() - last_ball_count[0])
		last_ball_count[0] = arena.balls.size()
	)
	for i in 35:
		boss._advance_attack(0.02, arena.collector.position)
	var initial_rate: float = boss.angular_velocity
	var player_dodge: Vector2 = arena.collector.position + Vector2(0, 40)
	boss._advance_attack(0.02, player_dodge)
	check(boss.spin_direction < 0.0 and boss.angular_velocity > 0.0 and boss.angular_velocity < initial_rate, "A lateral dodge starts braking instead of snapping to the opposite direction")
	for i in 35:
		boss._advance_attack(0.02, player_dodge)
	check(boss.angular_velocity < 0.0 and fired.is_empty(), "The same dodge smoothly reverses the ring once")
	for i in 500:
		boss._advance_attack(0.02, player_dodge)
		if boss.attack_phase == boss.AttackPhase.FOLLOW_UP_TURN:
			break
	check(boss.attack_phase == boss.AttackPhase.FOLLOW_UP_TURN and fired.is_empty(), "The boss finishes the first revolution before firing")
	for side in 3:
		var offset: float = boss.side_offset(side)
		check(boss._first_aligned_side(offset + 0.1, 0.12) == side, "Each group can be the first to align clockwise")
		check(boss._first_aligned_side(offset - 0.1, -0.12) == side, "Each group can be the first to align counterclockwise")
	var warning_seen := false
	for i in 500:
		boss._advance_attack(0.02, player_dodge)
		if boss.attack_phase == boss.AttackPhase.CHARGE:
			warning_seen = true
		if not fired.is_empty():
			break
	check(warning_seen, "A full turn must lead to a visible warning before any volley")
	check(fired.size() == 1 and volleys[0] == fired[0] + 1 and arena.balls.size() == volley_start + volleys[0], "The first group aligned in the second rotation fires one gamma per cannon")
	if not fired.is_empty():
		var aim_error := absf(angle_difference(boss.side_direction(fired[0]).angle(), boss.position.angle_to_point(player_dodge)))
		check(aim_error < 0.1 and boss.recoil[fired[0]][0] > 0.0, "The fired group is facing the player and recoils")
	var first_shot: int = arena.balls.size()
	arena._fire_boss_side(2)
	for barrel in 3:
		var gamma: Ball = arena.balls[first_shot + barrel]
		var heading: Vector2 = boss.position.direction_to(gamma.position)
		check(gamma.velocity.normalized().is_equal_approx(heading), "Each cannon fires outward along its own barrel instead of converging on the player")
	arena.boss_fight_time = 9.95
	arena._advance_boss(0.1)
	check(is_equal_approx(arena.ball_speed_multiplier, 1.08), "Gamma speed rises after ten seconds of the encounter")
	arena.boss_fight_time = 99.95
	arena._advance_boss(0.1)
	check(is_equal_approx(arena.ball_speed_multiplier, 1.5), "Gamma speed caps at 1.5× during the encounter")
	while not arena.balls.is_empty():
		arena._remove_ball_at(0)
	arena.clear_cargo()
	switch_water_mode(arena, false)
	load_boss_round(arena, 100, [0])
	check(arena.fire_selected_atom(), "An atom can be fired at the boss")
	arena._advance_shots(arena.SHOT_LOAD_TIME)
	arena._advance_shots(0.45)
	check(boss.hp == 999, "An atom removes one HP")
	switch_water_mode(arena, true)
	var previous_rust: float = boss.rust_fraction()
	for i in 10:
		load_boss_round(arena, 101 + i * 3, [0, 0, 1])
		check(arena.fire_selected_atom(), "A water round can be fired at the boss")
		arena._advance_water_projectiles(0.25)
		check(boss.hp == 999 - 3 * (i + 1), "Each water round removes three HP")
		check(is_equal_approx(boss.speed_fraction(), 1.0 - 0.1 * (i + 1)), "Rifle water removes exactly 10 percentage points of speed")
		if i < 9:
			boss.attack_phase = boss.AttackPhase.IDLE
			boss.next_attack = 100.0
			boss.advance(0.2, boss.position, arena.arena_size)
			check(boss.rust_fraction() > previous_rust and boss.rust_fraction() < 1.0, "Each water hit grows rust during combat")
			previous_rust = boss.rust_fraction()
		if i in [4, 5]:
			boss.next_attack = 0.0
			boss._advance_attack(0.001, arena.collector.position)
			if i == 4:
				for tick in 300:
					boss._advance_attack(0.02, arena.collector.position)
				check(boss.turn_left > 0.0 and boss.attack_phase == boss.AttackPhase.FIRST_TURN, "A slowed turn continues after the normal attack interval expires")
			else:
				check(is_zero_approx(boss.turn_left) and boss.attack_phase == boss.AttackPhase.AIM, "Above 50% slowdown the boss aims without a full turn")
				var first_slow_volley := fired.size()
				for tick in 2400:
					boss._advance_attack(0.02, arena.collector.position)
					if fired.size() == first_slow_volley + 4:
						break
				check(fired.slice(first_slow_volley) == [0, 1, 2, 0], "Direct aiming cycles through cannon groups 1, 2, 3")
				while not arena.balls.is_empty():
					arena._remove_ball_at(0)
	check(boss.wreck and main.boss_victory.visible and arena.controls_blocked and "C" in main.research.available_elements, "Full slowdown opens the victory card and unlocks carbon")
	check(is_equal_approx(arena.ball_speed_multiplier, 1.1), "Gamma speed drops to 1.1× immediately after victory")
	var wreck_at: Vector2 = boss.position
	arena._physics_process(4.0)
	main._process(0.0)
	check(not main.boss_card.visible and main.boss_skip.visible and not main.field_hud.visible, "The unobstructed rust animation precedes the victory card")
	check(boss.rust_elapsed == 4.0 and boss.rust_elapsed < boss.RUST_TIME, "Rust still animates after four seconds")
	arena._physics_process(1.0)
	main._process(0.0)
	check(main.boss_card.visible and arena.camera.position.is_zero_approx(), "The award appears after the camera returns to the player")
	check(boss.rust_elapsed == 5.0 and boss.rust_elapsed == boss.RUST_TIME, "Rust finishes in five seconds")
	var resume: Button = main.boss_victory.find_child("ContinueAfterBoss", true, false)
	resume.pressed.emit()
	check(main.field_hud.visible and not main.boss_hud.visible, "The normal field HUD returns without a boss meter")
	check(not main.boss_victory.visible and not arena.controls_blocked, "Continuing resumes the field")
	check_hooked_boss(arena)
	arena.collector.position = boss.position + Vector2(180, 0)
	var previous: Vector2 = arena.collector.position
	arena.collector.position = boss.position - Vector2(180, 0)
	arena._block_collector_at_boss(previous)
	check(arena.collector.position.x > boss.position.x, "Movement and Blink stop at the wreck")
	var carbon: Atom = arena.free_atoms[48]
	check(carbon.element_id == "C" and carbon.velocity.length() > 0.0, "New carbon atoms fly on the existing map")
	carbon.position = Vector2(220, 220)
	carbon.velocity = Vector2(50, 0)
	arena._advance_free_atoms(1.0)
	check(carbon.position == Vector2(270, 220) and carbon.velocity == Vector2(50, 0), "Carbon drifts without decelerating")
	carbon.position = Vector2(Atom.RADIUS + 5.0, 220.0)
	carbon.velocity = Vector2(-50, 0)
	arena._advance_free_atoms(0.2)
	check(carbon.velocity == Vector2(50, 0), "Carbon reflects from the wall without losing speed")
	carbon.position = boss.position + Vector2(50, 0)
	carbon.velocity = Vector2.LEFT * 40.0
	arena._bounce_free_atom_from_boss(carbon, boss.position + Vector2(160, 0))
	check(carbon.velocity.x > 0.0 and carbon.position.x > boss.position.x + boss.RADIUS, "Loose atoms bounce off the wreck")
	arena._advance_boss(59.0)
	check(arena.balls.is_empty(), "The wreck waits a minute for a gamma")
	arena._advance_boss(1.0)
	check(arena.balls.size() == 1, "The wreck gets one incoming gamma on schedule")
	for i in 100:
		arena._advance_balls(0.025)
		if arena.balls.size() == 5:
			break
	check(arena.balls.size() == 5, "A gamma striking the single cannon emits through the other five cannons")
	var checkpoint: Dictionary = main.save_service.validate(JSON.parse_string(JSON.stringify(main.save_service.snapshot(main.inventory, main.research))))
	check(checkpoint.boss_wreck.is_equal_approx(wreck_at) and "C" in checkpoint.available_elements and boss.position == wreck_at, "Save preserves the defeated boss location and carbon")
	check(arena.collect_atom(48), "Carbon can be collected into the bag")
	arena.finish_collection()
	check(main.preview_page.visible and main.preview_page.board.graph.atoms[48].element == "C", "Collected carbon reaches the assembly graph")
	main._start_new_collection()
	check(main.collection_map.boss.wreck and is_equal_approx(main.collection_map.ball_speed_multiplier, 1.1), "Reopening the field after victory restores the 1.1× multiplier")

func check_boss_warning_and_supplies() -> void:
	var arena = load("res://scenes/collection_map.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.start_boss()
	var boss = arena.boss
	var origin: Vector2 = boss.position
	boss.ring_angle = origin.angle_to_point(arena.collector.position) - boss.side_offset(2)
	var heading: float = boss.ring_angle
	boss._begin_charge(2)
	arena.collector.position.y += 200.0
	arena.controls_blocked = true
	arena._physics_process(2.0)
	check(boss.charge_left == boss.CHARGE_TIME, "Pausing freezes a pending attack")
	arena.controls_blocked = false
	arena._advance_boss(boss.CHARGE_TIME - 0.01)
	check(arena.balls.is_empty() and boss.position == origin and boss.ring_angle == heading, "Dodging during charge cannot move the marked lanes")
	arena._advance_boss(0.02)
	check(arena.balls.size() == 3, "The locked group fires a single volley at the end of the warning")
	for i in arena.balls.size():
		var ray := Vector2.from_angle(heading + boss.side_offset(2) + boss.BARREL_ANGLES[2][i])
		check(arena.balls[i].velocity.normalized().is_equal_approx(ray), "Gamma follows each previewed ray")
	for atom in arena.free_atoms.values():
		atom.queue_free()
	arena.free_atoms.clear()
	arena._advance_boss(arena.SUPPLY_INTERVAL)
	var counts := {"H": 0, "O": 0}
	for atom in arena.free_atoms.values():
		counts[atom.element_id] += 1
		check(atom.atom_id >= 72 and atom.velocity.length() > 0.0, "Extra atoms drift with IDs outside the carbon range")
	check(counts.H == 2 and counts.O == 1 and arena.cargo.is_empty(), "An exhausted field gets enough loose ingredients for one water shot")
	for i in 15:
		arena._replenish_boss_atoms()
	check(arena.free_atoms.size() == arena.SUPPLY_TARGET.H + arena.SUPPLY_TARGET.O, "The replenishment stops at its target")
	boss._begin_charge(1)
	boss.receive_hit(boss.hp)
	arena.clear_cargo()
	var removed: int = arena.free_atoms.keys()[0]
	arena.collect_atom(removed)
	arena._advance_boss(arena.SUPPLY_INTERVAL + 0.1)
	check(arena.balls.size() == 3 and not arena.free_atoms.has(removed) and arena.free_atoms.size() == 22, "Victory cancels the telegraphed attack and further resupply")
	arena.queue_free()

func check_hooked_boss(arena: Node2D) -> void:
	var boss = arena.boss
	var origin: Vector2 = boss.position - Vector2(310, 0)
	var boss_origin: Vector2 = boss.position
	var robot_origin: Vector2 = arena.collector.position
	var previous_module: String = arena.robot_module
	var saved_positions := {}
	for atom: Atom in arena.free_atoms.values():
		if absf(atom.position.y - boss_origin.y) < 70.0:
			saved_positions[atom] = atom.position
			atom.position.y += 140.0
	arena._advance_hook(2.0)
	arena.collector.position = origin
	arena.collector.aim_at(boss_origin)
	arena.robot_module = "water"
	arena.ability_cooldown = 0.0
	check(arena.activate_ability(), "The player can cast the hook at the boss")
	arena._advance_hook(0.8)
	check(arena.hook_target == boss, "The hook catches the boss whether it is active or wrecked")
	if arena.hook_target == boss:
		arena._advance_hook(arena.HOOK_GRIP_TIME)
		if not boss.wreck:
			boss.position.y += 24.0
		var anchor_position: Vector2 = boss.position
		arena._advance_hook(arena.HOOK_PULL_TIME * 0.5)
		check(arena.collector.position.x > origin.x and boss.position == anchor_position, "Retracting the hook pulls the robot instead of the boss")
		check(is_equal_approx(arena.hook_tip.distance_to(boss.position), boss.RADIUS), "The hook tip tracks the boss hull")
		arena._advance_hook(arena.HOOK_PULL_TIME * 0.5)
		var distance: float = arena.collector.position.distance_to(boss.position)
		check(arena.hook_target == null and distance > boss.RADIUS and distance < boss.RADIUS + 40.0, "The hook releases the robot outside the hull")
	arena._advance_hook(2.0)
	arena.collector.position = robot_origin
	boss.position = boss_origin
	arena.robot_module = previous_module
	for atom: Atom in saved_positions:
		atom.position = saved_positions[atom]

func load_boss_round(arena: Node2D, first_id: int, elements: Array) -> void:
	var catalog := Catalog.load_data()
	for i in elements.size():
		var atom := Atom.new()
		atom.configure(first_id + i, catalog.elements[elements[i]])
		arena.add_child(atom)
		arena.free_atoms[atom.atom_id] = atom
		arena.collect_atom(atom.atom_id)

func check_hooked_molecule(arena: Node2D, molecule: Node2D, origin: Vector2) -> void:
	molecule.position = origin + Vector2(215.0, 69.0)
	arena._advance_water_projectiles(0.0)
	arena.robot_module = "water"
	arena.ability_cooldown = 0.0
	arena.collector.aim_at(origin + Vector2.RIGHT * 100.0)
	check(arena.activate_ability(), "The hook casts towards the molecule")
	arena._advance_hook(0.9)
	check(arena.hook_target == molecule.atoms[2], "The hook catches an individual hydrogen atom in the molecule")
	var before := molecule.position
	var oxygen_before: Vector2 = molecule.atoms[0].global_position
	arena._advance_hook(0.14)
	arena._advance_hook(0.43)
	var pulled := molecule.position
	arena._advance_water_projectiles(0.43)
	check(pulled.x < before.x and molecule.position == pulled and (molecule.atoms[0].global_position - oxygen_before).is_equal_approx(pulled - before), "The entire molecule follows the hook instead of drifting independently")
	arena._advance_hook(0.45)
	check(arena.hook_target == null and molecule.speed == arena.HOOK_RELEASE_SPEED and molecule.bonds.all(func(bond): return bond), "The hook releases an intact drifting molecule")
	molecule.position = origin - Vector2.RIGHT * 230.0

func add_ball(arena: Node2D, location: Vector2) -> Ball:
	var ball := Ball.new()
	ball.position = location
	arena.add_child(ball)
	arena.balls.append(ball)
	return ball

func map_click(point: Vector2, pressed: bool, mouse_button := MOUSE_BUTTON_LEFT) -> void:
	var button := InputEventMouseButton.new()
	button.position = point
	button.button_index = mouse_button
	button.pressed = pressed
	root.push_input(button, true)

func screenshot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
