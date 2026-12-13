extends SceneTree
const Catalog = preload("res://scripts/catalog.gd")
const Graph = preload("res://scripts/assembly_graph.gd")
var failures: Array[String] = []
var unlocks: Array[String] = []

func _initialize() -> void:
	call_deferred("run_checks")

func run_checks() -> void:
	test_models()
	var main = load("res://scenes/main.tscn").instantiate()
	main.persistence_enabled = false
	root.add_child(main)
	await process_frame
	main.collection_map.set_physics_process(false)
	main.laboratory.set_process(false)
	main.research.element_unlocked.connect(func(id: String): unlocks.append(id))
	check(main.collection_map.free_atoms.size() == 48, "Initial map only has H/O")
	for id in [0, 2, 4, 6, 1, 3]:
		main.collection_map.collect_atom(id)
	main.finish_button.pressed.emit()
	var board = main.preview_page.board
	board.connect_atoms(0, 2, 1)
	board.connect_atoms(4, 6, 1)
	board.connect_atoms(1, 3, 2)
	check(board.graph.preview().products == {"hydrogen": 2, "oxygen": 1}, "Assemble reagents from collected atoms")
	main.preview_page.board.pack_atom(0)
	main.preview_page.board.pack_atom(4)
	main.preview_page.board.pack_atom(1)
	main.preview_page.finalize_assembly()
	var lab = main.laboratory
	check(main.research.researched.size() == 2 and unlocks.is_empty(), "Collecting two substances does not advance reaction progression")
	check(not _select(lab, "solid_stand"), "Solid combustion apparatus hidden before unlock")
	lab._select_station("liquid")
	check(lab.station_buttons.liquid.button_pressed and not lab.station_buttons.combustion.button_pressed, "Only the current laboratory mode is active")
	check(_select(lab, "beaker"), "Physical comparison available in the beaker")
	main.inventory.credit({"water": 1, "hydrogen_peroxide": 2})
	lab.refresh()
	lab.rows.water.button.pressed.emit()
	lab.heat_button.button_pressed = true
	lab.heat_button.pressed.emit()
	lab.experiment.step(10, main.inventory.sample, main.inventory.outlets)
	check(lab.experiment.boiling and main.research.stage_progress() == Vector2i(0, 2), "Boiling gives no progress")
	lab.return_button.pressed.emit()
	check(main.inventory.stock.water == 1 and lab.experiment.instrument_id == "beaker", "Reuse the beaker after returning the boiling sample")
	_run(main, "catalyst", {"hydrogen_peroxide": 2}, {"water": 2, "oxygen": 1})
	check(main.research.stage_progress() == Vector2i(0, 2), "Optional peroxide does not replace core experiments")
	lab.outlet_buttons.water.pressed.emit()
	check(main.inventory.stock.water == 3 and main.inventory.outlets == {"oxygen": 1}, "Products are collected individually")
	lab._select_station("combustion")
	check(main.inventory.outlets.is_empty() and main.inventory.stock.oxygen == 2, "Changing station returns unclaimed products")
	_run(main, "ignite", {"hydrogen": 2, "oxygen": 1}, {"water": 2})
	check(main.research.stage_progress() == Vector2i(1, 2), "Reaction counts even when water is known")
	check(not main.research.complete_experiment("hydrogen_combustion"), "One completion per reaction")
	lab._select_station("liquid")
	check(_select(lab, "electrodes"), "Select electrolysis in liquid station")
	_run(main, "current", {"water": 2}, {"hydrogen": 2, "oxygen": 1})
	check(unlocks == ["C"] and main.research.stage_progress() == Vector2i(0, 3), "Core reactions open second stage")
	check(main.collection_map.free_atoms.size() == 42, "Current collection map is unchanged")
	check(main.discovery_notice.pending.filter(func(item): return item.id == "C").size() == 1, "One carbon notice")
	lab.garage_button.pressed.emit()
	main.garage.next_button.pressed.emit()
	await process_frame
	main.collection_map.set_physics_process(false)
	check(main.collection_map.free_atoms.size() == 72, "Next map includes carbon and only three elements")
	for id in [48, 49]:
		main.collection_map.collect_atom(id)
	main.finish_button.pressed.emit()
	check(main.preview_page.board.graph.preview().products == {"solid_carbon": 2}, "Carbon tokens become a solid sample")
	main.preview_page.board.pack_atom(48)
	main.preview_page.board.pack_atom(49)
	main.preview_page.finalize_assembly()
	lab._select_station("combustion")
	check(_select(lab, "solid_stand"), "The stand unlocks with carbon")
	_run(main, "heat_sample", {"solid_carbon": 2, "oxygen": 1}, {"carbon_monoxide": 2})
	check(main.research.stage_progress() == Vector2i(1, 3), "First carbon experiment counts")
	main.inventory.credit({"solid_carbon": 1, "oxygen": 3, "methane": 1})
	lab.return_button.pressed.emit()
	check(lab.experiment.instrument_id == "solid_stand", "Compare complete combustion on the same fixture")
	_run(main, "heat_sample", {"solid_carbon": 1, "oxygen": 1}, {"carbon_dioxide": 1})
	lab._select_station("liquid")
	check(_select(lab, "beaker"), "Carbonation unlocked")
	_run(main, "gas", {"carbon_dioxide": 1, "water": 1}, {"carbonated_water": 1})
	check(main.research.stage_progress() == Vector2i(3, 3) and lab.goals_label.text.begins_with("Etapa dokončená"), "Stage ends after three experiments")
	lab._select_station("combustion")
	check(_select(lab, "burner"), "Use the same burner for methane")
	_run(main, "ignite", {"methane": 1, "oxygen": 2}, {"water": 2, "carbon_dioxide": 1})
	lab.return_button.pressed.emit()
	main.inventory.credit({"oxygen": 1})
	_run(main, "ignite", {"carbon_monoxide": 2, "oxygen": 1}, {"carbon_dioxide": 2})
	check(lab.equation_label.text == "2 CO + O₂ → 2 CO₂", "Burn the CO from incomplete combustion without creating water")
	lab.outlet_buttons.carbon_dioxide.pressed.emit()
	check(lab.flask.last_products.is_empty() and lab.experiment.result.is_empty(), "Clear the burner after collection")
	check(_select(lab, "solid_stand"), "Return to the stand for another CO batch")
	main.inventory.credit({"solid_carbon": 2, "oxygen": 3})
	_run(main, "heat_sample", {"solid_carbon": 2, "oxygen": 1}, {"carbon_monoxide": 2})
	lab.outlet_buttons.carbon_monoxide.pressed.emit()
	lab.rows.oxygen.button.pressed.emit()
	lab.solid_stand.sample_target._drop_data(Vector2.ZERO, {"type": "laboratory_portion", "id": "carbon_monoxide", "inventory": main.inventory})
	check(lab.experiment.instrument_id == "burner" and main.inventory.sample == {"oxygen": 1, "carbon_monoxide": 1}
		and lab.action_buttons.ignite.disabled, "CO dropped on the stand switches to gas and keeps the oxygen")
	_run(main, "ignite", {"carbon_monoxide": 1, "oxygen": 1}, {"carbon_dioxide": 2})
	var old_oxygen: int = main.inventory.stock.oxygen
	lab.outlet_buttons.carbon_dioxide.pressed.emit()
	check(main.inventory.sample.is_empty() and main.inventory.stock.oxygen == old_oxygen + 1,
		"Collecting the last product returns excess oxygen once")
	check(main.research.available_elements == ["H", "O", "C"] and unlocks == ["C"], "No nitrogen progression")
	await check_weighing(main)
	main.queue_free()
	await process_frame
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("PROGRESSION PASS: playable models, two stages, station switching, products and carbon gating")
	quit(0 if failures.is_empty() else 1)

func check_weighing(main) -> void:
	var lab = main.laboratory
	var inventory = main.inventory
	lab._select_station("weighing")
	inventory.credit({"oxygen": 3, "methane": 1})
	lab.refresh()
	var book = lab.notebook
	check(lab.balance.visible and book.visible and not lab.flask.visible and lab.record_button.disabled, "Empty scale")
	var drop := {"type": "laboratory_portion", "id": "oxygen", "inventory": inventory}
	for i in 3:
		lab.balance._drop_data(Vector2.ZERO, drop)
	lab._remove_portion("oxygen")
	lab._add("methane")
	check(lab.balance.reading.mg == 80039 and not lab.record_button.disabled, "Weigh a mixture with two portions of oxygen")
	lab.record_button.pressed.emit()
	lab.record_button.pressed.emit()
	check(not book.comparison().verified and lab.record_button.disabled, "Repeated measurements are not proof")
	book.cards[1].erase.pressed.emit()
	lab._select_station("combustion")
	lab.notebook_button.pressed.emit()
	await process_frame
	check(book.dialog.visible and not book.visible and inventory.sample.is_empty(), "Read notes at another instrument")
	book.dialog.hide()
	_run(main, "ignite", {"methane": 1, "oxygen": 2}, {"water": 2, "carbon_dioxide": 1})
	lab._select_station("weighing")
	lab._add("water")
	lab._add("water")
	lab.record_button.pressed.emit()
	book.compare.pressed.emit()
	var partial: Dictionary = book.comparison()
	check(book.dialog.visible and not partial.verified and partial.delta == -44009 and partial.feedback.contains("CO₂"), "Identify the missing gas")
	book.retry.pressed.emit()
	lab._add("carbon_dioxide")
	lab.record_button.pressed.emit()
	var complete: Dictionary = book.comparison()
	check(complete.verified and complete.delta == 0 and complete.before.atoms == complete.after.atoms, "Verify real methane combustion")
	var stock: Dictionary = inventory.stock.duplicate()
	book.clear.pressed.emit()
	check(inventory.stock == stock and inventory.measurements == [{}, {}] and inventory.expected_products.is_empty(), "Clear notes without changing stock")
	lab.unload_button.pressed.emit()
	check(lab.balance.reading.mg == 0 and inventory.stock.water == stock.water + 2, "Return everything from the scale once")
	lab._add("water")
	lab._record()
	lab._return_sample()
	inventory.credit({"H": 2, "O": 1})
	for id in ["H", "H", "O"]:
		lab._add(id)
	lab._record()
	check(book.comparison().delta == 0 and not book.comparison().verified, "Equal masses and atoms without a reaction are insufficient")
	book.clear.pressed.emit()
	lab._return_sample()
	inventory.credit({"oxygen": 2, "hydrogen": 2})
	for id in ["hydrogen", "hydrogen", "oxygen", "oxygen"]:
		lab._add(id)
	lab._record()
	lab._select_station("combustion")
	_run(main, "ignite", {"hydrogen": 2, "oxygen": 2}, {"water": 2})
	lab._select_station("weighing")
	for id in ["water", "water"]:
		lab._add(id)
	lab._record()
	check(book.comparison().feedback.contains("O₂") and book.comparison().delta == -31998, "Include unreacted oxygen")
	book.cards[1].erase.pressed.emit()
	lab._add("oxygen")
	lab._record()
	check(book.comparison().verified, "Count unreacted portions exactly once")
	lab._select_station("liquid")

func _select(lab: Control, id: String) -> bool:
	for index in lab.instrument_select.item_count:
		if lab.instrument_select.get_item_metadata(index) == id:
			lab.instrument_select.select(index)
			lab.instrument_select.item_selected.emit(index)
			return true
	return false

func _run(main: Control, action: String, reagents: Dictionary, products: Dictionary) -> void:
	var lab = main.laboratory
	lab.refresh()
	for id in reagents:
		for portion in reagents[id]:
			lab.rows[id].button.pressed.emit()
	check(not lab.action_buttons[action].disabled, "Ready to run: " + action)
	lab.action_buttons[action].pressed.emit()
	lab.experiment.step(2, main.inventory.sample, main.inventory.outlets)
	check(main.inventory.outlets == products, "Visible output from " + action)

func test_models() -> void:
	for template in Catalog.load_data().substances:
		var graph = Graph.new()
		graph.configure_elements(["H", "O", "C"])
		var records: Array[Dictionary] = []
		for i in template.atoms.size():
			records.push_front({"id": 100 - i * 3, "element": template.atoms[i]})
		graph.add_atoms(records)
		for bond in template.bonds:
			graph.set_bond(100 - int(bond[0]) * 3, 100 - int(bond[1]) * 3, int(bond[2]))
		if not template.get("assembly", true):
			check(not graph.preview().products.has(template.id), "Lab-only product cannot be assembled: " + template.id)
			continue
		if template.get("transient", false):
			check(graph.recognize()[0].substance.id == template.id and graph.preview().products.is_empty(), "Recognize the full transient chain without a stock portion")
		else:
			check(graph.preview().products == {template.id: 1}, "Recognize permuted " + template.id)
		if not template.bonds.is_empty():
			var first_bond: Array = template.bonds[0]
			graph.remove_bond(graph.edge_key(100 - int(first_bond[0]) * 3, 100 - int(first_bond[1]) * 3))
			check(graph.recognize().all(func(group): return group.substance.get("id") != template.id), "Reject incomplete " + template.id)

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
