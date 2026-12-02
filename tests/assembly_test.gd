extends SceneTree
const Graph = preload("res://scripts/assembly_graph.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run_checks")

func make_graph(symbols: Array):
	var graph = Graph.new()
	var records: Array[Dictionary] = []
	for i in symbols.size():
		records.append({"id": i + 10, "element": symbols[i]})
	graph.add_atoms(records)
	return graph

func run_checks() -> void:
	var graph = make_graph(["H", "H", "H", "O", "O", "O"])
	check(not graph.set_bond(10, 10, 1), "Self-bond rejected")
	check(not graph.set_bond(10, 99, 1), "Missing atom rejected")
	check(not graph.set_bond(10, 11, 4), "Unsupported order rejected")
	graph.set_bond(10, 13, 1)
	graph.set_bond(11, 13, 1)
	graph.set_bond(14, 15, 1)
	check(graph.preview().products == {"water": 1}, "Oxygen requires double bond")
	graph.set_bond(15, 14, 2)
	check(graph.bonds.size() == 3, "Order update does not duplicate edge")
	var result: Dictionary = graph.preview()
	check(result.products == {"water": 1, "oxygen": 1}, "HHHOOO yields water and oxygen")
	check(result.discarded_atoms == [{"id": 12, "element": "H"}], "Correct leftover atom identity")
	check(graph.set_bond(12, 13, 1), "Oxygen can display a third single bond")
	check(graph.invalid_bonds().size() == 3, "All bonds at overloaded oxygen are flagged")
	check(graph.preview().products == {"oxygen": 1}, "Invalid component is not recognized")
	graph.remove_bond(graph.edge_key(12, 13))
	check(graph.invalid_bonds().is_empty(), "Repair clears invalid flags")
	graph.pack_atom(10)
	graph.pack_atom(14)
	var finalized: Dictionary = graph.finalize()
	check(finalized.products == result.products and finalized.discarded_atoms == result.discarded_atoms, "Only packed molecules survive completion")
	check(graph.finalize().is_empty() and graph.atoms.is_empty(), "Finalize consumes atoms exactly once")
	check(not graph.set_bond(10, 11, 1), "Finalized graph cannot be edited")
	var wrong = make_graph(["H", "H", "O"])
	wrong.set_bond(10, 11, 2)
	check(wrong.invalid_bonds().has(wrong.edge_key(10, 11)), "Hydrogen double bond is flagged")
	wrong.set_bond(10, 11, 1)
	wrong.set_bond(11, 12, 1)
	check(wrong.preview().products.is_empty(), "H-H-O is not recognized")
	var draft = make_graph(["O", "O"])
	draft.set_bond(10, 11, 1)
	check(draft.invalid_bonds().is_empty() and not draft.pack_atom(10), "An unrecognized model stays off the inventory even without an overloaded atom")
	check(draft.packed_items.is_empty() and draft.atoms.size() == 2 and draft.order_between(10, 11) == 1, "An unsuccessful transfer preserves the model")
	draft.set_bond(10, 11, 2)
	check(draft.pack_atom(10) and draft.finalize().products == {"oxygen": 1}, "A repaired model transfers normally")
	for symbols in [["H", "O", "H"], ["O", "H", "H"], ["H", "H", "O"]]:
		var permutation = make_graph(symbols)
		var oxygen_id: int = symbols.find("O") + 10
		for id in permutation.atoms:
			if id != oxygen_id:
				permutation.set_bond(id, oxygen_id, 1)
		check(permutation.preview().products == {"water": 1}, "Recognition independent of ID order")
	var multiple = make_graph(["H", "H", "H", "H"])
	multiple.set_bond(10, 11, 1)
	multiple.set_bond(12, 13, 1)
	check(multiple.preview().products == {"hydrogen": 2}, "Two separate molecules yield two portions")
	var main = load("res://scenes/main.tscn").instantiate()
	main.persistence_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	main.collection_map.set_physics_process(false)
	for id in 6:
		main.collection_map.collect_atom(id)
	main.finish_button.pressed.emit()
	await process_frame
	await process_frame
	var panel = main.preview_page
	var board = panel.board
	check(board.graph.packed_items.is_empty() and board.graph.atoms.size() == 6 and board.graph.bonds.is_empty(), "Cargo arrives without collection attachments")
	# Real viewport mouse events exercise dragging and selecting bonds.
	var initial: Vector2 = board.positions[0]
	await drag_board(board, initial, initial + Vector2(0, 90))
	check(board.positions[0].distance_to(initial + Vector2(0, 90)) < 1, "Mouse drags atom")
	await click_board(board, board.positions[0])
	await drag_board(board, board.positions[0], initial)
	check(board.positions[0].distance_to(initial) < 1 and board.graph.bonds.is_empty(), "Move mode drags an inspected atom")
	var before_bonds: Dictionary = board.positions.duplicate()
	await click_board(board, board.positions[0])
	await drag_board(board, board.positions[0], board.positions[1], MOUSE_BUTTON_RIGHT)
	await click_board(board, board.positions[2])
	await drag_board(board, board.positions[2], board.positions[1], MOUSE_BUTTON_RIGHT)
	await click_board(board, board.positions[3])
	await drag_board(board, board.positions[3], board.positions[5], MOUSE_BUTTON_RIGHT)
	await drag_board(board, board.positions[3], board.positions[5], MOUSE_BUTTON_RIGHT)
	check(board.graph.preview().products == {"water": 1, "oxygen": 1} and board.positions == before_bonds, "Right drags build both molecules without moving atoms")
	await drag_board(board, board.positions[0], Vector2(20, 25), MOUSE_BUTTON_RIGHT)
	check(board.positions == before_bonds and board.graph.bonds.size() == 3, "Right release over empty space cancels the bond")
	await drag_board(board, board.positions[3], board.positions[5], MOUSE_BUTTON_RIGHT)
	await drag_board(board, board.positions[3], board.positions[5], MOUSE_BUTTON_RIGHT)
	check(board.graph.order_between(3, 5) == 3, "Repeated gestures stop at a triple bond")
	board.connect_atoms(3, 5, 2)
	await click_board(board, (board.positions[0] + board.positions[1]) / 2)
	check(panel.delete_button.visible, "Bond selection exposes the delete button")
	await click_control(panel.delete_button)
	check(board.graph.order_between(0, 1) == 0 and not panel.delete_button.visible, "Button removes bond and hides")
	board.connect_atoms(0, 1, 1)
	await click_board(board, (board.positions[0] + board.positions[1]) / 2)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_DELETE
	key.pressed = true
	root.push_input(key, true)
	key = InputEventKey.new()
	key.physical_keycode = KEY_DELETE
	key.pressed = false
	root.push_input(key, true)
	await process_frame
	check(board.graph.order_between(0, 1) == 0, "Delete removes selected bond through GUI")
	board.connect_atoms(0, 1, 1)
	# Separate molecules spatially to inspect green outlines, formulas and lines.
	board.positions = {0: Vector2(110, 125), 1: Vector2(200, 185), 2: Vector2(290, 125), 3: Vector2(400, 130), 4: Vector2(340, 236), 5: Vector2(505, 130)}
	board.queue_redraw()
	var to_tray: Vector2 = board.get_global_transform().affine_inverse() * board.inventory_target.get_global_rect().get_center()
	board.connect_atoms(0, 1, 2)
	var partial_start: Dictionary = board.positions.duplicate()
	await drag_board(board, board.positions[0], board.positions[0] + Vector2(0, 32))
	check(board.positions[2] == partial_start[2] + Vector2(0, 32), "Unrecognized connected atoms move together")
	partial_start = board.positions.duplicate()
	var draft_bonds: Dictionary = board.graph.bonds.duplicate(true)
	check(not panel.revision_dialog.visible, "Building and moving an unrecognized model on the board does not open the dialog")
	await drag_board(board, board.positions[0], to_tray)
	check(board.graph.packed_items.is_empty() and panel.stock.get_child_count() == 0, "An unsuccessful transfer leaves the inventory empty")
	check(board.positions == partial_start and board.graph.bonds == draft_bonds and board.drag_preview == null, "The model returns to its original position with its bonds")
	check(panel.revision_dialog.visible and panel.revision_dialog.dialog_text.contains("Skús s ňou ešte experimentovať."), "Trying to store an unrecognized model opens the revision dialog")
	panel.revision_dialog.get_ok_button().pressed.emit()
	await process_frame
	check(not panel.revision_dialog.visible and not panel.finish_button.disabled, "Closing the dialog allows editing or the usual confirmation")
	board.connect_atoms(0, 1, 1)
	board.positions = {0: Vector2(110, 125), 1: Vector2(200, 185), 2: Vector2(290, 125), 3: Vector2(400, 130), 4: Vector2(340, 236), 5: Vector2(505, 130)}
	await hold_drag(board, board.positions[0], to_tray, MOUSE_BUTTON_LEFT)
	check(board.drag_preview != null and board.drag_preview.is_visible_in_tree(), "The carried molecule stays visible over the inventory")
	if board.drag_preview:
		check(board.drag_preview.item.atoms.size() == 3 and board.drag_preview.item.bonds.size() == 2, "Preview carries the whole water model")
	check(board.graph.packed_items.is_empty(), "Hovering does not transfer the molecule")
	await release_drag(board, to_tray, MOUSE_BUTTON_LEFT)
	check(board.drag_preview == null, "Releasing clears the cursor preview")
	check(not panel.revision_dialog.visible, "Storing a recognized molecule does not open the revision dialog")
	check(board.graph.packed_items.has(0) and board.graph.atoms.size() == 3, "Dragging a molecule packs every member")
	if board.graph.packed_items.has(0):
		var card: Control = panel.stock.get_child(0)
		var drop_point: Vector2 = board.get_global_transform() * Vector2(110, 125)
		await drag_board(card, card.size / 2, card.get_global_transform().affine_inverse() * drop_point)
		check(board.graph.packed_items.is_empty() and board.graph.preview().products.has("water"), "Dragging a card back restores its bonds")
	board.pack_atom(0)
	board.pack_atom(4)
	main.garage.new_collection_requested.emit()
	check(panel.visible and not main.map_page.visible and board.graph.atoms.size() == 2 and board.graph.packed_items.size() == 2, "Assembly preserves inventory and cannot start another collection")
	await screenshot("res://artifacts/a2-assembly.png")
	await click_control(panel.finish_button)
	check(panel.confirmation.visible and not board.graph.finalized, "Leftovers require finish confirmation")
	panel.confirmation.canceled.emit()
	panel.confirmation.hide()
	check(board.graph.atoms.size() == 2 and board.graph.packed_items.size() == 2, "Cancel keeps both areas")
	panel.request_finish()
	panel.confirmation.confirmed.emit()
	check(main.last_assembly_result.products == {"water": 1, "H": 1} and main.inventory.stock.oxygen == 0, "Loose atom and packed water survive, oxygen left on the board is discarded")
	check(main.last_assembly_result.discarded_atoms.size() == 2, "Completion reports leftovers")
	check(main.laboratory.visible and not panel.visible and not main.map_page.visible, "Finishing assembly opens the laboratory directly")
	check(main.collection_map.cargo.is_empty() and board.graph.atoms.is_empty(), "No reusable spent cargo")
	var saved: Dictionary = main.last_assembly_result.duplicate(true)
	panel.finalize_assembly()
	check(main.last_assembly_result == saved, "Double finish cannot duplicate rewards")
	await screenshot("res://artifacts/a2-result.png")
	main.laboratory.garage_button.pressed.emit()
	main.garage.next_button.pressed.emit()
	await process_frame
	check(main.collection_map.cargo.is_empty() and main.collection_map.free_atoms.size() == 48, "Assembly alone does not unlock carbon")
	check(main.preview_page.board.graph.atoms.is_empty(), "New batch has no old atoms")
	for id in [0, 2]:
		main.collection_map.collect_atom(id)
	main.finish_button.pressed.emit()
	var empty_pack = main.preview_page
	empty_pack.board.connect_atoms(0, 2, 1)
	empty_pack.request_finish()
	check(empty_pack.confirmation.visible and main.research.researched.has("hydrogen"), "Empty inventory warns even for a recognized molecule")
	empty_pack.confirmation.confirmed.emit()
	check(main.last_assembly_result.products.is_empty() and main.last_assembly_result.discarded_atoms.size() == 2, "Finishing with an empty inventory discards the board")
	check_instability(main)
	main.queue_free()
	await process_frame
	if failures.is_empty():
		print("A2 PASS: graph matching, mouse editing, packing, ozone, shatter, rare discovery and handoff")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)

func check_instability(main: Control) -> void:
	main.laboratory.garage_button.pressed.emit()
	main.garage.next_button.pressed.emit()
	main.collection_map.set_physics_process(false)
	for id in [0, 1, 3, 5, 2, 7, 9, 11]:
		main.collection_map.collect_atom(id)
	main.finish_button.pressed.emit()
	var panel = main.preview_page
	var board = panel.board
	board.set_process(false)
	board.connect_atoms(7, 9, 1)
	board.connect_atoms(9, 11, 2)
	var ozone: Array = board.graph.recognize().filter(func(group): return group.substance.get("id") == "ozone")
	check(ozone.size() == 1 and ozone[0].formal_charges == {7: -1, 9: 1} and board.graph.invalid_bonds().is_empty(), "Ozone recognizes the reversed resonance drawing and assigns the charges by position")
	for edge in [[0, 1], [1, 3], [3, 5], [5, 2]]:
		board.connect_atoms(edge[0], edge[1], 1)
	const SECRET := "hydrogen_polyoxide_3"
	check(board.unstable_group.substance.id == SECRET and board.shatter == null and panel.finish_button.disabled, "Completing the chain shows a valid model before any bonds break")
	check(board.graph.preview().products == {"ozone": 1} and not board.graph.pack_atom(0), "The transient chain does not become stock")
	board._step_instability(board.FORMULA_HOLD - 0.1)
	check(board.graph.bonds.size() == 6 and not main.research.researched.has(SECRET), "Formula holds before the rare discovery")
	board._step_instability(0.11)
	check(board.shatter.shards.size() >= 24 and board.shatter_sound.stream != null, "Both oxygen bonds split into several glass shards with an audio stream")
	check(board.graph.order_between(0, 1) == 1 and board.graph.order_between(5, 2) == 1 and board.graph.order_between(1, 3) == 0 and board.graph.order_between(3, 5) == 0, "Only the oxygen–oxygen bonds break")
	var positions: Dictionary = board.positions.duplicate()
	board._step_instability(board.SHARDS_HOLD + board.SHATTER_FADE + 0.05)
	check(board.shatter == null and board.positions == positions and board.graph.atoms.size() == 8 and main.collection_map.cargo.size() == 8, "The shards fade while all atoms remain at their original positions")
	check(board.graph.order_between(0, 1) == 1 and board.graph.order_between(5, 2) == 1 and board.graph.bonds.size() == 4, "Both O–H bonds survive the fade")
	check(panel.instability_dialog.visible and main.research.researched.has(SECRET) and not main.inventory.stock.has(SECRET), "The explanation appears and the secret is recorded separately from stock")
	panel.instability_dialog.hide()
	main._open_discovery(SECRET)
	var book = main.laboratory.discovery
	check(book.visible and book.current_id == book.POLYOXIDE_CARD and book.selected_buttons.has(book.POLYOXIDE_CARD), "The first polyoxide unlocks the shared collection card")
	main.research.discover("hydrogen_polyoxide_6")
	var card_count: int = book.selected_buttons.size()
	main._open_discovery("hydrogen_polyoxide_6")
	check(book.current_id == book.POLYOXIDE_CARD and book.selected_buttons.size() == card_count and not book.selected_buttons.has(SECRET), "Additional polyoxides open the same card without adding a row")
	main.laboratory.discovery.hide()
	var save: Dictionary = main.save_service.snapshot(main.inventory, main.research)
	var restored: Dictionary = main.save_service.validate(save)
	check(restored.researched.has(SECRET) and not restored.inventory.has(SECRET), "The secret survives save validation without a portion")
	save.inventory[SECRET] = 1
	check(main.save_service.validate(save).is_empty(), "A transient portion is rejected")
	check(board.graph.atoms.size() == 8 and board.graph.pack_atom(9), "The preserved atoms remain available and ozone can be packed")

func click_control(control: Control) -> void:
	await click_at(control.get_global_transform_with_canvas() * (control.size / 2))

func click_board(board: Control, point: Vector2) -> void:
	await click_at(board.get_global_transform_with_canvas() * point)

func click_at(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame

func drag_board(board: Control, from: Vector2, to: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await hold_drag(board, from, to, button)
	await release_drag(board, to, button)

func hold_drag(board: Control, from: Vector2, to: Vector2, button: MouseButton) -> void:
	var transform := board.get_global_transform_with_canvas()
	var down := InputEventMouseButton.new()
	down.position = transform * from
	down.button_index = button
	down.pressed = true
	root.push_input(down, true)
	await process_frame
	var motion := InputEventMouseMotion.new()
	var start := transform * from
	for point in [start.lerp(transform * to, 0.2), transform * to]:
		motion = InputEventMouseMotion.new()
		motion.position = point
		motion.relative = point - start
		motion.button_mask = MOUSE_BUTTON_MASK_RIGHT if button == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
		await process_frame

func release_drag(board: Control, to: Vector2, button: MouseButton) -> void:
	var up := InputEventMouseButton.new()
	up.position = board.get_global_transform_with_canvas() * to
	up.button_index = button
	up.pressed = false
	root.push_input(up, true)
	await process_frame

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
