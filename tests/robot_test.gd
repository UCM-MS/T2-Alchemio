extends SceneTree

const Abilities = preload("res://scripts/robot_abilities.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.persistence_enabled = false
	root.add_child(game)
	var arena = game.collection_map
	arena.set_physics_process(false)
	arena.ball_spawn_in = 100.0
	await process_frame

	var names := {}
	for substance in game.research.catalog.substances:
		if substance.atoms.size() < 2 or not substance.get("assembly", true) or substance.get("transient", false) or substance.id == "ozone":
			check(not Abilities.MODULES.has(substance.id), "Atoms, mixtures, ozone and transient records have no module")
			continue
		var ability: Dictionary = Abilities.MODULES.get(substance.id, {})
		check(not ability.is_empty() and not names.has(ability.get("name")), "Each molecule has a distinct module")
		names[ability.get("name")] = true

	game.inventory.credit({"oxygen": 1, "water": 1, "H": 1})
	game._open_menu()
	for button in game.pause_menu.find_children("*", "Button", true, false):
		if button.text == "Robot":
			button.pressed.emit()
			break
	var garage = game.garage
	check(garage.visible and garage.tiles.keys() == ["hydrogen", "oxygen", "water", "hydrogen_peroxide"] and not garage.next_button.visible, "The garage shows only the four H/O abilities")
	await process_frame
	var first_page: Array = garage.cards.get_children().filter(func(card): return card.visible)
	check(first_page.has(garage.cards.get_node("hydrogen_peroxide")), "Peroxide has its own garage card")
	garage.cards.get_node("hydrogen_peroxide").pressed.emit()
	check(garage.detail_name.text == "Odrazový impulz" and garage.tiles.hydrogen_peroxide.icon.locked, "Peroxide displays its barrier ability behind a discovery lock")
	garage.cards.get_node("water").pressed.emit()
	check(garage.detail_name.text == "Hák", "H₂O displays the hook")
	garage.cards.get_node("hydrogen").pressed.emit()
	check(garage.detail_name.text == "Vodná bublina", "H₂ displays the bubble projectile")
	check(garage.weapon_buttons.keys() == ["water_rifle"] and garage.weapon_buttons.water_rifle.disabled, "Only the locked water rifle appears on the weapon shelf")
	check(garage.weapon_slot_label.text == "Prázdny slot" and game.inventory.robot_weapon == "", "The built-in vacuum takes no weapon slot")
	var water_card: Button = garage.weapon_buttons.water_rifle
	var weapon_drag := {"garage": garage, "weapon_id": "water_rifle"}
	check(garage.weapon_icons.water_rifle.locked and garage._drag_weapon(Vector2.ZERO, "water_rifle", water_card) == null, "A locked rifle displays a padlock and cannot be dragged")
	game.inventory.water_rifle_unlocked = true
	garage._refresh()
	check(not garage.weapon_icons.water_rifle.locked and not garage._can_drop_module(Vector2.ZERO, weapon_drag), "An unlocked rifle can only go into the weapon slot")
	check(not garage._can_drop_weapon(Vector2.ZERO, {"garage": garage, "id": "hydrogen"}), "The weapon slot rejects ability cards")
	water_card.pressed.emit()
	check(game.inventory.robot_weapon == "", "Clicking the rifle card does not equip it")
	await drag_to_slot(water_card, garage.weapon_slot)
	check(game.inventory.robot_weapon == "water_rifle" and garage.robot.water_cannon_equipped, "Dropping the water rifle equips it and updates the robot")
	check(not arena.toggle_weapon() and not arena.weapon_active, "The garage preview cannot activate the field attachment")
	garage.remove_weapon_button.pressed.emit()
	check(game.inventory.robot_weapon == "" and not garage.robot.water_cannon_equipped and garage.weapon_slot_label.text == "Prázdny slot", "Removing the attachment restores the vacuum and leaves the slot empty")
	game.inventory.water_rifle_unlocked = false
	garage._refresh()
	var drag := {"garage": garage, "id": "H"}
	check(arena.controls_blocked and not garage._can_drop_module(Vector2.ZERO, drag), "The garage pauses collection and rejects an atom")
	drag.id = "hydrogen"
	var bubble_card: Button = garage.cards.get_node("hydrogen")
	check(not garage._can_drop_module(Vector2.ZERO, drag) and garage.tiles.hydrogen.icon.locked, "An undiscovered molecule displays a lock")
	check(garage._drag_ability(Vector2.ZERO, "hydrogen", bubble_card) == null, "A locked card cannot start a drag")
	check(not game.inventory.equip_robot_module("oxygen", game.research.researched), "Stock alone does not unlock an ability")
	game.research.discover("hydrogen")
	game.research.discover("oxygen")
	game.research.discover("water")
	garage._refresh()
	check(garage._can_drop_module(Vector2.ZERO, drag) and not garage.tiles.hydrogen.icon.locked, "A discovered molecule is available without stock")
	await process_frame
	await drag_to_slot(bubble_card, garage.slot)
	check(game.inventory.robot_module == "hydrogen" and game.inventory.stock.hydrogen == 0, "Equipping the unlocked ability consumes no stock")
	var save: Dictionary = game.save_service.snapshot(game.inventory, game.research)
	var restored: Dictionary = game.save_service.validate(JSON.parse_string(JSON.stringify(save)))
	check(restored.get("robot_module") == "hydrogen" and restored.inventory.hydrogen == 0, "Save restores the module without duplicating stock")
	save.robot_weapon = "atom_rifle"
	restored = game.save_service.validate(save)
	check(restored.get("robot_weapon") == "", "Legacy atom rifle saves load with an empty attachment slot")
	save.version = 4
	save.inventory.hydrogen = 1
	restored = game.save_service.validate(save)
	check(restored.get("robot_module") == "hydrogen" and restored.inventory.hydrogen == 1, "Legacy equipped portion returns to the available stock")
	save.robot_module = "hydrogen_peroxide"
	save.inventory.hydrogen_peroxide = 1
	save.researched.append("hydrogen_peroxide")
	restored = game.save_service.validate(save)
	check(restored.get("robot_module") == "" and restored.inventory.hydrogen_peroxide == 1, "An old double-hook module returns its peroxide to stock")
	check(not game.inventory.equip_robot_module("hydrogen_peroxide", game.research.researched), "Barrier requires the peroxide discovery")
	game.research.discover("hydrogen_peroxide")
	garage._refresh()
	check(garage._can_drop_module(Vector2.ZERO, {"garage": garage, "id": "hydrogen_peroxide"}) and not garage.tiles.hydrogen_peroxide.icon.locked, "Discovering peroxide unlocks its module")
	check(game.inventory.equip_robot_module("hydrogen_peroxide", game.research.researched), "Barrier equips")
	restored = game.save_service.validate(game.save_service.snapshot(game.inventory, game.research))
	check(restored.get("robot_module") == "hydrogen_peroxide", "A modern save restores the barrier")
	await drag_to_slot(garage.cards.get_node("water"), garage.slot)
	garage.back_button.pressed.emit()
	check(not arena.controls_blocked and game.map_page.visible, "Closing the garage restores the same collection")
	check(not arena.toggle_weapon() and not arena.weapon_active, "The empty attachment slot cannot be activated")

	arena.collector.aim_at(arena.collector.position + Vector2.RIGHT * 100.0)
	var atom = arena.free_atoms[0]
	atom.position = arena.collector.position + Vector2.RIGHT * 220.0
	atom.velocity = Vector2.ZERO
	for id in [1, 2]:
		arena.free_atoms[id].position = arena.collector.position + Vector2(-270.0, 185.0)
	var before: Vector2 = atom.position
	arena._refresh_ability_effects()
	check(arena.collector.hook_equipped and not arena.collector.hook_casting, "Equipped hook displays the resting hand")
	check(arena.activate_ability() and arena.ability_cooldown == 2.5, "Hook starts a 2.5-second cooldown")
	game._process(0.0)
	check(game.ability_icon.module_id == "water" and game.ability_icon.seconds == 2.5 and game.ability_icon.remaining_fraction == 1.0, "Hook timer starts with a fully shaded icon")
	check(not arena.activate_ability(), "Cannot cast twice during cooldown")
	arena._advance_hook(0.25)
	check(arena.hook_target == null and arena.hook_tip.distance_to(arena.collector.position) < 120.0, "The hand extends gradually")
	arena._advance_hook(0.55)
	check(arena.hook_target == atom, "Traveling hook grips an atom along its path")
	check(not arena.collect_atom(0), "A held atom cannot enter the bag")
	arena._advance_hook(0.15)
	arena._advance_hook(0.5)
	check(atom.position.x < before.x, "The hand pulls the held atom toward the robot")
	arena._advance_hook(0.6)
	var drop: Vector2 = atom.position
	arena._advance_free_atoms(0.1)
	check(arena.hook_target == null and absf(drop.x - atom.position.x - 3.2) < 0.001 and not arena.collect_atom(0), "Released atom drifts along the pull instead of being collected by a stationary robot")
	check(not arena.collector.suction_trails.has(0), "Drift alone does not produce suction particles")
	arena.collector.aim_at(arena.collector.position + Vector2.UP * 100.0)
	var robot_motion := Vector2.RIGHT * 10.0
	arena.collector.position += robot_motion
	arena._advance_free_atoms(0.04, robot_motion)
	check(atom.needs_suction_approach and not arena.collector.suction_trails.has(0), "Approaching with the intake facing away does not vacuum the atom")
	arena.collector.aim_at(atom.position)
	arena.collector.position += robot_motion
	arena._advance_free_atoms(0.04, robot_motion)
	check(not atom.needs_suction_approach and arena.collector.suction_trails.has(0), "Approaching with the intake aimed at the atom starts normal suction")
	var intake: Vector2 = arena.collector.intake_position()
	var trail = arena.collector.suction_trails[0]
	var particle_start: Vector2 = trail.particles[0]
	arena._advance_free_atoms(1.0 / 60.0)
	check(trail.particles[0].distance_to(intake) < particle_start.distance_to(intake), "Particles travel into the intake")
	for tick in 60:
		arena._advance_free_atoms(1.0 / 60.0)
		if arena.collector.reaches_intake(atom.position, atom.RADIUS):
			break
	check(arena.collector.reaches_intake(atom.position, atom.RADIUS) and arena.collect_atom(0), "Normal suction takes the atom into the bag after approach")
	check(not arena.collector.suction_trails.has(0), "Suction particles vanish when the atom reaches the intake")
	arena._advance_hook(0.5)
	arena._refresh_ability_effects()
	check(arena.collector.hook_equipped and not arena.collector.hook_casting, "The hand folds back next to the robot")

	arena._spawn_ball()
	var ball = arena.balls[0]
	arena.collector.aim_at(arena.collector.position + Vector2.RIGHT * 100.0)
	ball.position = arena.collector.position + Vector2.RIGHT * 220.0
	ball.velocity = Vector2.LEFT * 160.0
	var ball_start: Vector2 = ball.position
	atom = arena.free_atoms[3]
	atom.position = arena.collector.position + Vector2.RIGHT * 290.0
	atom.velocity = Vector2.ZERO
	var behind_ball: Vector2 = atom.position
	arena.ability_cooldown = 0.0
	check(arena.activate_ability(), "Hook can be cast toward a gamma particle")
	arena._advance_hook(0.8)
	check(arena.hook_target == ball, "The first gamma particle shields the atom behind it from the hook")
	arena._advance_balls(0.1)
	check(ball.position == ball_start, "A gripped gamma particle is suspended")
	arena._advance_hook(0.15)
	arena._advance_hook(1.1)
	var ball_drop: Vector2 = ball.position
	arena._advance_hook(0.5)
	arena._advance_balls(0.1)
	check(arena.balls.has(ball) and ball_drop.x < ball_start.x and absf(ball_drop.x - ball.position.x - 3.2) < 0.001, "A released gamma particle keeps drifting in the direction of the pull")
	check(atom.position == behind_ball and arena.cargo.size() == 1, "Each cast moves only one target and adds nothing to the bag")

	for id in [1, 2]:
		arena.free_atoms[id].position = arena.collector.position + Vector2(-270.0, 185.0)
		arena.free_atoms[id].velocity = Vector2.ZERO
	arena._advance_free_atoms(0.01)
	check(arena.free_atoms[1].position.distance_to(arena.free_atoms[2].position) < atom.RADIUS, "Free particles pass through each other")
	arena.collect_atom(1)
	arena.collect_atom(2)
	var first = arena.collector.bag.atoms[1]
	var second = arena.collector.bag.atoms[2]
	first.position = Vector2.ZERO
	second.position = Vector2.ZERO
	arena._advance_bag(0.01)
	check(first.position.distance_to(second.position) < arena.collector.bag.ATOM_RADIUS, "Bag particles pass through each other")

	check(game.inventory.equip_robot_module("hydrogen_peroxide", game.research.researched) and game.inventory.stock.hydrogen == 0, "Switching modules preserves stock")
	game._robot_module_changed()
	arena._refresh_ability_effects()
	check(arena.collector.barrier_cap_visible, "Equipped peroxide shows the crystals on the chassis")
	check(not arena.activate_ability(), "Swapping modules keeps the current cooldown")
	arena.ability_cooldown = 0.0
	atom.position = arena.collector.position + Vector2.RIGHT * 120.0
	atom.velocity = Vector2(-65.0, 18.0)
	ball.position = arena.collector.position + Vector2.LEFT * 160.0
	ball.velocity = Vector2(150.0, 25.0)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.pressed = true
	arena._unhandled_key_input(key)
	check(is_instance_valid(arena.water_barrier) and arena.pulse_left == 0.0, "Space casts the purple peroxide barrier")
	check(not arena.collector.barrier_cap_visible, "The expanding barrier replaces the resting hexagons")
	game._process(0.0)
	check(game.ability_icon.seconds == 12.0 and game.ability_icon.remaining_fraction == 1.0, "The HUD displays the barrier's full 12-second cooldown")
	arena._advance_water_barrier(0.05)
	check(atom.velocity == Vector2(-65.0, 18.0) and ball.velocity == Vector2(150.0, 25.0), "Particles beyond the expanding barrier keep their original paths")
	arena._advance_water_barrier(0.43)
	check(atom.velocity.is_equal_approx(Vector2.RIGHT * 560.0) and ball.velocity.is_equal_approx(Vector2.LEFT * 560.0), "The barrier strongly repels atoms and gamma particles away from its center")
	check(atom.suction_cooldown > 0.0, "Repelled atoms temporarily ignore suction")
	atom.velocity = Vector2.RIGHT * 170.0
	ball.position = arena.water_barrier.position + Vector2.UP * 260.0
	var cast_origin: Vector2 = arena.water_barrier.position
	arena.collector.position += Vector2.DOWN * 40.0
	arena._advance_water_barrier(0.08)
	check(atom.velocity == Vector2.RIGHT * 170.0 and ball.velocity == Vector2.LEFT * 560.0 and arena.water_barrier.position == arena.collector.position, "The barrier follows the robot, does not hit twice, and ignores targets outside its rim")
	arena.collector.position = cast_origin
	arena._advance_water_barrier(0.2)
	arena._refresh_ability_effects()
	check(not is_instance_valid(arena.water_barrier), "The barrier is removed after fading")
	check(arena.collector.barrier_cap_visible, "The hexagons return when the wave fades")

	arena.robot_module = "methane"
	arena.ability_cooldown = 0.0
	var origin: Vector2 = arena.collector.position
	check(arena.activate_ability(), "Speed module activates")
	Input.action_press("move_right")
	arena._physics_process(0.1)
	Input.action_release("move_right")
	check(is_equal_approx(arena.collector.position.x - origin.x, arena.collector.SPEED * 0.2), "Speed module doubles steering speed")
	check(is_equal_approx(arena.ability_cooldown, 4.9), "Cooldown ticks down while collecting")

	check(game.inventory.equip_robot_module("oxygen", game.research.researched) and game.inventory.stock.water == 1, "Equipping oxygen preserves water stock")
	game._robot_module_changed()
	arena.ability_cooldown = 0.0
	origin = arena.collector.position
	arena.collector.aim_at(origin + Vector2.RIGHT * 100.0)
	check(arena.activate_ability() and is_equal_approx(arena.collector.position.x - origin.x, 205.0), "Oxygen blink displaces the robot immediately")
	check(arena.collector.blink_equipped and not arena.collector.barrier_cap_visible, "Blink equips the blade and hides the barrier cap")
	game._process(0.0)
	check(game.ability_label.text.contains("Blink"), "The HUD displays Blink for oxygen")
	check(arena.collector.blink_origin == origin and arena.collector.blink_elapsed == 0.0 and arena.collector.bag.modulate.a < 1.0, "Blink starts a ghost exchange from the old position")
	arena._physics_process(0.21)
	check(is_equal_approx(arena.collector.blink_elapsed, 0.21) and arena.collector.bag.modulate.a > 0.22 and arena.collector.bag.modulate.a < 1.0, "The same exchange timer drives the fade while the map runs")
	arena._physics_process(0.21)
	check(is_equal_approx(arena.collector.blink_elapsed, 0.42) and arena.collector.bag.modulate.a == 1.0, "The exchange ends with a fully visible robot")
	check(game.inventory.unequip_robot_module() and game.inventory.stock.oxygen == 1, "Unequipping preserves oxygen stock")

	arena.robot_module = "ethanol"
	arena.ability_cooldown = 0.0
	origin = arena.collector.position
	arena.collector.aim_at(origin + Vector2.RIGHT * 100.0)
	check(arena.activate_ability() and is_equal_approx(arena.collector.position.x - origin.x, 155.0) and arena.collector.shielded and arena.collector.blink_elapsed == 0.0, "Protective blink uses the same animation and still shields the bag")
	arena.collector.advance_blink(0.42)

	arena.robot_module = "carbon_monoxide"
	arena.ability_cooldown = 0.0
	arena.collector.aim_at(arena.collector.position + Vector2.RIGHT)
	var far_atom = arena.free_atoms[3]
	for loose_atom in arena.free_atoms.values():
		loose_atom.position = arena.collector.position + Vector2(-210.0, 130.0)
		loose_atom.velocity = Vector2.ZERO
		loose_atom.suction_cooldown = 0.0
	far_atom.position = arena.collector.position + Vector2(488.0, 29.0)
	ball.position = arena.collector.position + Vector2(-280.0, 0.0)
	check(arena.activate_ability() and arena.ability_cooldown == 2.5, "Long hook also starts a 2.5-second cooldown")
	for tick in 150:
		arena._advance_hook(1.0 / 60.0)
	arena._refresh_ability_effects()
	check(far_atom.needs_suction_approach and not arena.collector.hook_casting, "A maximum-range pull finishes within the cooldown")

	arena.finish_collection()
	game.preview_page.finalize_assembly()
	game.laboratory._add("oxygen")
	game.laboratory.garage_button.pressed.emit()
	check(garage.visible and garage.next_button.visible and not game.laboratory.visible, "The laboratory leads to the garage without resetting the lab")
	await process_frame
	await drag_to_slot(garage.cards.get_node("oxygen"), garage.slot)
	check(garage.slot_icon.module_id == "oxygen", "The one slot shows the installed module")
	garage.back_button.pressed.emit()
	check(game.laboratory.visible and game.inventory.sample == {"oxygen": 1}, "Returning from the garage restores the same sample")
	game.laboratory.garage_button.pressed.emit()
	garage.next_button.pressed.emit()
	check(game.map_page.visible and not garage.visible and game.collection_map != arena, "New collection from the garage opens a fresh map")
	check(game.collection_map.robot_module == "oxygen" and game.inventory.stock.oxygen == 1, "The run receives the equipped module and the laboratory returns the sample to stock")

	game.research.record_boss_defeat(Vector2(1000, 800))
	game._open_garage()
	await process_frame
	check(garage.tiles.size() == Abilities.MODULES.size() and garage.page_count > 1, "Unlocking C reveals all carbon ability cards across pages")
	for id in Abilities.MODULES:
		check(garage.tiles.has(id), "The garage exposes every supported ability after unlocking C")
	var methane_card: Button = garage.tiles.methane.button
	check(garage.tiles.methane.icon.locked and garage._drag_ability(Vector2.ZERO, "methane", methane_card) == null, "Carbon cards remain locked until their molecule is discovered")
	game.research.discover("methane")
	garage._refresh()
	for page in garage.page_count:
		if methane_card.visible:
			break
		garage.next_cards.pressed.emit()
	await process_frame
	check(methane_card.is_visible_in_tree() and not garage.tiles.methane.icon.locked, "Paging reaches the unlocked methane card")
	await drag_to_slot(methane_card, garage.slot)
	check(game.inventory.robot_module == "methane" and game.collection_map.robot_module == "methane", "An unlocked carbon ability equips through the garage")

	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("ROBOT PASS: modules, drag/drop, save, Space, hook, pulse, boost, blink, cooldown, pass-through")
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func drag_to_slot(card: Control, slot: Control) -> void:
	var origin := card.get_global_transform_with_canvas() * (card.size / 2.0)
	var target := slot.get_global_transform_with_canvas() * (slot.size / 2.0)
	var start := InputEventMouseButton.new()
	start.position = origin
	start.button_index = MOUSE_BUTTON_LEFT
	start.pressed = true
	root.push_input(start, true)
	for point in [origin + Vector2.UP * 16.0, target]:
		var move := InputEventMouseMotion.new()
		move.position = point
		move.relative = point - origin
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(move, true)
		await process_frame
	var finish := InputEventMouseButton.new()
	finish.position = target
	finish.button_index = MOUSE_BUTTON_LEFT
	root.push_input(finish, true)
	await process_frame

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
