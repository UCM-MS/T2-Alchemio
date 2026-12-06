extends SceneTree

const SAVE_PATH := "user://tutorial-test.json"
const MagnesiumExperiment = preload("res://scripts/magnesium_experiment.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	check_ignition_conditions()
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(SAVE_PATH + suffix)
	var game = new_main("res://scenes/new_game.tscn")
	await process_frame
	check(game.tutorial_active and game.collection_map.controls_blocked, "New game starts with the controls prompt")
	check(game.save_service.load_progress().data.entry_stage == "tutorial", "An interrupted tutorial has a restart checkpoint")
	game.queue_free()
	await process_frame
	game = new_main("res://scenes/main.tscn")
	await process_frame
	var arena = game.collection_map
	var guide = game.tutorial
	check(game.map_page.visible and arena.controls_blocked, "Continuing an interrupted tutorial restarts its map")
	check(arena.free_atoms.values().map(func(atom): return atom.element_id) == ["O", "O", "O"], "Tutorial map contains only three oxygen atoms")
	check(arena.pickups.is_empty(), "Campaign pickups do not spawn on the tutorial map")
	check(arena.free_atoms.values().all(func(atom): return not atom.velocity.is_zero_approx()), "Every tutorial atom drifts")
	var card := guide.prompt_title.get_parent().get_parent() as Control
	check(card.get_global_rect().get_center().distance_to(root.get_visible_rect().get_center()) <= 2.0, "Tutorial cards are centered")
	await capture("intro")
	await next(guide)
	check(guide.prompt_title.text.contains("tri atómy kyslíka") and arena.controls_blocked, "Second prompt explains the goal before starting play")
	await next(guide)
	check(not arena.controls_blocked and game.finish_button.disabled, "Play starts with the handoff locked")
	arena._advance_balls(1000.0)
	check(arena.balls.is_empty(), "No gamma particle can spawn from the normal timer")
	arena.collect_atom(0)
	check(arena.balls.is_empty() and guide.prompt_title.text == "Prvý výstrel", "The first oxygen starts shooting practice before gamma appears")
	await next(guide)
	var target := root.get_visible_rect().get_center() + Vector2.UP * 200.0
	click_point(target)
	check(arena.shots.size() == 1 and arena.cargo.is_empty() and arena.balls.is_empty(), "A map click fires the collected atom with the real rifle")
	for tick in 25:
		arena._advance_shots(0.1)
	check(arena.free_atoms.has(0) and arena.shots.is_empty(), "The practice shot returns to the map as a collectible atom")
	arena.free_atoms[0].suction_cooldown = 0.0
	arena.collect_atom(0)
	arena.collect_atom(1)
	check(arena.balls.size() == 1 and arena.controls_blocked and guide.prompt_title.text.contains("gama časticu"), "Second atom spawns a gamma particle and stops play for the warning")
	await capture("gamma-particle")
	await next(guide)
	var bag = arena.collector.bag
	arena.balls[0].position = arena.to_local(bag.global_position + Vector2.UP * 30)
	arena._advance_balls(0.0)
	check(not bag.tears.is_empty(), "Tutorial gamma particle uses the real bag collision")
	var escaping = bag.atoms[0]
	escaping.position = bag.tears[0] * (bag.INNER_RADIUS + 2.0)
	escaping.velocity = bag.tears[0] * 100.0
	arena._advance_bag(0.0)
	check(arena.cargo.size() == 1 and arena.free_atoms.has(escaping.atom_id), "Escaped atom can be collected again")
	game.finish_button.pressed.emit()
	check(not game.preview_page.visible, "Partial cargo cannot enter phase two")
	escaping.suction_cooldown = 0.0
	arena.collect_atom(escaping.atom_id)
	arena.collect_atom(2)
	check(guide.is_blocking() and guide.prompt_text.text.contains("K skladaniu"), "Full cargo prompts the player to open assembly")
	await next(guide)
	click(game.finish_button)
	await process_frame
	var assembly = game.preview_page
	var board = assembly.board
	var elements: Array = board.graph.atoms.values().map(func(atom): return atom.element)
	check(assembly.visible and elements == ["O", "O", "O"] and not board.bond_editing_enabled, "Phase two uses the same three oxygen atoms")
	await next(guide)
	click_atom(board, 1)
	check(guide.is_blocking() and board.inspected_atom == 1 and not board.show_all_shells, "Clicking oxygen shows its outer shell and prompts the explanation")
	await capture("oxygen")
	await next(guide)
	click_atom(board, 0)
	check(not guide.is_blocking(), "A single click does not skip the full-shell step")
	click_atom(board, 0)
	check(guide.is_blocking() and board.show_all_shells, "A second ordinary click on the same oxygen shows both shells")
	await capture("oxygen-layers")
	await next(guide)
	click_atom(board, 0)
	check(board.inspected_atom == -1 and not board.show_all_shells, "A third click closes the electron shells")
	drag(board_point(board, 0), board_point(board, 1), MOUSE_BUTTON_RIGHT)
	check(guide.is_blocking() and board.graph.preview().products.is_empty(), "One bond triggers the seven-electron lesson without producing O2")
	await next(guide)
	drag(board_point(board, 0), board_point(board, 1), MOUSE_BUTTON_RIGHT)
	check(guide.is_blocking() and board.graph.preview().products == {"oxygen": 1} and board.graph.bond_order_total(1) == 2, "Two bonds give each oxygen a filled outer shell")
	await capture("oxygen-pair")
	await next(guide)
	drag(board_point(board, 2), board_point(board, 1), MOUSE_BUTTON_RIGHT)
	check(guide.is_blocking() and board.graph.bond_order_total(1) == 3, "The third oxygen triggers the overfill lesson")
	check(board.graph.invalid_bonds().size() == 2 and board.graph.preview().products.is_empty(), "The overfilled group does not create a product")
	check(board.unstable_group.is_empty() and not game.research.researched.has("ozone"), "The tutorial keeps the extra oxygen as a repair exercise instead of discovering ozone")
	await capture("overfill")
	await next(guide)
	click_point(board_point(board, 1).lerp(board_point(board, 2), 0.5))
	var delete := InputEventKey.new()
	delete.keycode = KEY_DELETE
	delete.physical_keycode = KEY_DELETE
	delete.pressed = true
	root.push_input(delete, true)
	check(board.graph.invalid_bonds().is_empty() and board.graph.preview().products == {"oxygen": 1} and guide.prompt_title.text.contains("O₂"), "Removing the extra bond repairs O2 and unlocks inventory")
	await next(guide)
	var stock: Vector2 = board.inventory_target.get_global_rect().get_center()
	drag(board_point(board, 2), stock, MOUSE_BUTTON_LEFT)
	check(board.graph.atoms.has(2) and assembly.finish_button.disabled, "A surplus oxygen cannot be carried into the tutorial inventory")
	drag(board_point(board, 0), stock, MOUSE_BUTTON_LEFT)
	check(assembly.tutorial_stock() == {"oxygen": 1} and guide.prompt_title.text.contains("tretím kyslíkom"), "Packing O2 triggers the surplus lesson")
	await capture("surplus")
	await next(guide)
	check(not assembly.finish_button.disabled, "O2 in inventory and the free atom enable finishing")
	click(assembly.finish_button)
	check(guide.is_blocking() and guide.next_button.text == "Do laboratória", "Finishing assembly leads to the laboratory")
	check(board.graph.atoms.is_empty() and assembly.result.discarded_atoms.map(func(atom): return atom.id) == [2], "Finishing discards only the leftover oxygen")
	await next(guide)
	var lab = game.tutorial_laboratory
	lab.set_process(false)
	check(lab.visible and not game.laboratory.visible and lab.inventory.stock == {"oxygen": 1, "Mg": 2, "magnesium_oxide": 0}, "Laboratory receives O2 from assembly and two Mg on a dedicated shelf")
	check(game.research.researched.has("oxygen") and game.inventory.stock.oxygen == 0, "Tutorial assembly discovers O2 without granting extra stock")
	check(not lab.collection_hint.visible, "The collection highlight stays hidden while the opening prompt is active")
	await next(guide)
	var collection = game.laboratory.discovery
	var book: Button = lab.find_child("CollectionButton", true, false)
	check(lab.collection_hint.is_visible_in_tree() and lab.collection_hint.get_parent() == book, "The guide highlights the actual collection button")
	click(book)
	await process_frame
	check(collection.visible and collection.selected_buttons.has("oxygen"), "The discovered O2 appears in the shared collection")
	check(not lab.collection_hint.visible, "Opening the collection hides the book highlight")
	click(collection.get_ok_button())
	await process_frame
	check(lab.collection_hint.is_visible_in_tree(), "Closing the collection before viewing O2 restores the highlight")
	click(book)
	await process_frame
	click(collection.selected_buttons["O"])
	check(guide.step == guide.Step.COLLECTION_CARD, "Selecting the element O does not satisfy the O2 lesson")
	click(collection.selected_buttons.oxygen)
	check(guide.step == guide.Step.CLOSE_COLLECTION, "Selecting the substance O2 completes the collection task")
	click(collection.get_ok_button())
	await process_frame
	check(guide.prompt_title.text == "Prvý pokus v laboratóriu" and not lab.collection_hint.visible, "Viewing O2 clears the highlight and advances to the experiment")
	await capture("lab-intro")
	await next(guide)
	drag_between(lab.oxygen_card, lab.apparatus.magnesium_target)
	check(lab.inventory.sample.is_empty(), "The stand rejects O2")
	drag_between(lab.oxygen_card, lab.apparatus.oxygen_target)
	check(lab.inventory.sample == {"oxygen": 1} and guide.prompt_title.text.contains("vzorke"), "Dropping O2 into the atmosphere marks oxygen as present")
	await next(guide)
	drag_between(lab.magnesium_card, lab.apparatus.oxygen_target)
	check(not lab.inventory.sample.has("Mg"), "The atmosphere rejects Mg")
	drag_between(lab.magnesium_card, lab.apparatus.magnesium_target)
	check(lab.inventory.sample == {"oxygen": 1, "Mg": 1} and lab.inventory.stock.Mg == 1, "First drag puts one Mg portion on the stand")
	drag_between(lab.magnesium_card, lab.apparatus.magnesium_target)
	check(lab.inventory.sample == {"oxygen": 1, "Mg": 2} and lab.magnesium_card.disabled, "Second drag fills the stand and empties the teaching shelf")
	check(guide.is_blocking() and not lab.experiment.is_glowing(lab.inventory.sample), "A full cold stand shows the heating lesson before glowing")
	await capture("lab-ready")
	await next(guide)
	click(lab.burner)
	lab._process(0.5)
	check(lab.experiment.temperature > 0.0 and not lab.experiment.is_glowing(lab.inventory.sample), "Heating alone below the threshold does not make the magnesium glow")
	await capture("lab-heating")
	lab._process(3.0)
	check(lab.experiment.is_glowing(lab.inventory.sample) and lab.inventory.outlets.is_empty(), "The heated Mg glows before the reaction finishes")
	await capture("lab-glow")
	lab._process(3.0)
	check(lab.inventory.sample.is_empty() and lab.inventory.outlets == {"magnesium_oxide": 2} and not lab.experiment.is_glowing(lab.inventory.sample), "Reaction consumes two Mg and one O2, produces two MgO and stops glowing")
	check(lab.experiment.result_equation() == "2 Mg + O₂ → 2 MgO" and guide.is_blocking(), "The balanced reaction opens the collection lesson")
	await capture("lab-product")
	await next(guide)
	click(lab.output_button)
	check(lab.inventory.stock.magnesium_oxide == 2 and lab.inventory.outlets.is_empty() and guide.is_blocking(), "Taking the product opens the garage lesson")
	await next(guide)
	var garage = game.garage
	check(garage.visible and not garage.next_button.visible and not lab.visible, "The tutorial opens the real garage without a campaign shortcut")
	click(garage.back_button)
	check(guide.is_blocking() and guide.next_button.text == "Otvoriť garáž", "Returning with an empty slot leaves the lesson available")
	await next(guide)
	drag_between(garage.tiles.oxygen.button, garage.slot)
	check(garage.slot_icon.module_id == "oxygen" and game.inventory.robot_module == "oxygen", "Dragging O2 into the slot equips Blink")
	click(garage.back_button)
	check(guide.is_blocking() and lab.visible and not garage.visible, "Returning with Blink prepares the player for regular collection")
	await next(guide)
	check(not game.tutorial_active and game.map_page.visible and game.collection_map.free_atoms.size() == 48, "Tutorial leads into the normal H/O campaign")
	check(game.tutorial_laboratory == null and game.research.researched == {"oxygen": true} and not game.inventory.stock.has("magnesium_oxide"), "Only the earned discovery carries over from the practice laboratory")
	check(guide.objective.visible and guide.objective_text.text.contains("Blink"), "The field reminds the player to use Blink")
	arena = game.collection_map
	arena.set_physics_process(false)
	var origin: Vector2 = arena.collector.position
	mouse_motion(root.get_visible_rect().get_center() + Vector2.RIGHT * 220.0, Vector2.ZERO)
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.physical_keycode = KEY_SPACE
	space.pressed = true
	root.push_input(space, true)
	check(arena.ability_cooldown > 0.0 and arena.collector.position.distance_to(origin) > 200.0 and guide.is_blocking(), "Space activates Blink and opens the survival lesson")
	await next(guide)
	check(not guide.is_blocking() and not guide.objective.visible and not arena.controls_blocked, "Closing the last lesson resumes the same collection")
	game.queue_free()
	await process_frame
	game = new_main("res://scenes/main.tscn")
	check(not game.tutorial_active and game.map_page.visible and game.research.researched.has("oxygen") and game.inventory.robot_module == "oxygen", "Continuing restores O2 and the equipped module on the normal map")
	game._request_new_game()
	game.reset_confirmation.get_ok_button().pressed.emit()
	check(game.tutorial_active and game.tutorial.is_blocking(), "New game from pause also restarts the tutorial")
	await process_frame
	click(game.tutorial.skip_button)
	check(not game.tutorial_active and not game.tutorial.is_blocking() and game.map_page.visible, "Skipping from the first prompt opens the campaign")
	check(game.save_service.load_progress().data.entry_stage == "collection", "Skipping writes the normal collection checkpoint")
	game.queue_free()
	await process_frame
	game = new_main("res://scenes/main.tscn")
	check(not game.tutorial_active and game.map_page.visible and game.collection_map.free_atoms.size() == 48, "Continuing after skipping opens the normal map")
	game._reset_game()
	await process_frame
	guide = game.tutorial
	await next(guide)
	await next(guide)
	game.collection_map.collect_atom(0)
	await next(guide)
	click(guide.objective_skip_button)
	check(not game.tutorial_active and not guide.objective.visible and game.collection_map.cargo.is_empty(), "Skipping from the active lesson starts with an empty campaign collection")
	check(game.research.researched.is_empty() and game.inventory.stock.values().all(func(count): return count == 0), "Skipping does not grant tutorial materials or discoveries")
	game.queue_free()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(SAVE_PATH + suffix)
	for message in failures:
		push_error(message)
	if failures.is_empty():
		print("TUTORIAL PASS: aiming and shooting, collection, assembly, O2 discovery, laboratory, garage, Blink, survival, skip and reload")
	quit(0 if failures.is_empty() else 1)

func new_main(path: String):
	var game = load(path).instantiate()
	game.save_service.path = SAVE_PATH
	root.add_child(game)
	game.collection_map.set_physics_process(false)
	return game

func check_ignition_conditions() -> void:
	for sample in [{}, {"Mg": 1, "oxygen": 1}, {"Mg": 2}, {"oxygen": 1}]:
		var model := MagnesiumExperiment.new()
		var outlets := {}
		model.set_burner(true)
		model.step(20.0, sample, outlets)
		check(not model.is_glowing(sample) and outlets.is_empty(), "Missing reactants must prevent glow and products")
	var unheated := MagnesiumExperiment.new()
	var full_sample := {"Mg": 2, "oxygen": 1}
	unheated.step(20.0, full_sample, {})
	check(not unheated.is_glowing(full_sample), "A complete but unheated sample must not glow")

func next(guide: Control) -> void:
	click(guide.next_button)
	await process_frame

func click(target: Control) -> void:
	click_point(target.get_global_rect().get_center())

func click_atom(board: Control, id: int) -> void:
	var point := board_point(board, id)
	mouse_button(point, MOUSE_BUTTON_LEFT, true)
	mouse_button(point, MOUSE_BUTTON_LEFT, false)

func board_point(board: Control, id: int) -> Vector2:
	return board.get_global_transform() * board.positions[id]

func click_point(point: Vector2) -> void:
	mouse_button(point, MOUSE_BUTTON_LEFT, true)
	mouse_button(point, MOUSE_BUTTON_LEFT, false)

func drag_between(source: Control, target: Control) -> void:
	var from := source.get_global_rect().get_center()
	var to := target.get_global_rect().get_center()
	mouse_motion(from, Vector2.ZERO)
	mouse_button(from, MOUSE_BUTTON_LEFT, true)
	var start := from.move_toward(to, 18.0)
	mouse_motion(start, start - from, MOUSE_BUTTON_MASK_LEFT)
	mouse_motion(to, to - start, MOUSE_BUTTON_MASK_LEFT)
	mouse_button(to, MOUSE_BUTTON_LEFT, false)

func mouse_motion(point: Vector2, delta: Vector2, mask := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = delta
	event.button_mask = mask
	root.push_input(event, true)

func drag(from: Vector2, to: Vector2, button: MouseButton) -> void:
	mouse_button(from, button, true)
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.global_position = to
	motion.relative = to - from
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	root.push_input(motion, true)
	mouse_button(to, button, false)

func mouse_button(point: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = pressed
	root.push_input(event, true)

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless" or "--capture" not in OS.get_cmdline_user_args():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/tutorial-" + name + ".png")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
