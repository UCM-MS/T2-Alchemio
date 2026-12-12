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
	inventory.credit({"oxygen": 1, "hydrogen": 2, "hydrogen_peroxide": 2})
	lab.refresh()
	check(lab.balance.visible and not lab.flask.visible and not lab.solid_stand.visible, "Show the balance alone")
	var run: Button = lab.action_buttons.weigh
	var drop := {"type": "laboratory_portion", "id": "oxygen", "inventory": inventory}
	lab.balance._drop_data(Vector2.ZERO, drop)
	check(inventory.sample == {"oxygen": 1} and run.disabled, "Drop the oxygen first")
	check(not lab.balance.accepts("oxygen") and lab.rows.hydrogen_peroxide.button.disabled, "Reject excess and mixed samples")
	for i in 2:
		lab.rows.hydrogen.button.pressed.emit()
	check(run.disabled, "Wait for a prediction")
	lab.prediction.select(2)
	lab.prediction.item_selected.emit(2)
	check(not run.disabled, "Ready to weigh")
	run.pressed.emit()
	lab._process(1)
	await process_frame
	check(lab.prediction.disabled and inventory.outlets.is_empty() and lab.station_buttons.liquid.disabled, "Lock the sealed sample during weighing")
	lab._process(3)
	check(inventory.outlets == {"water": 2} and lab.process_notice.text.contains("Správny"), "Correct prediction and two waters")
	lab.outlet_buttons.water.pressed.emit()
	check(lab.balance.live_portions().is_empty() and lab.experiment.result.is_empty() and lab.prediction.selected == 0, "Reset the balance after the last product is collected")
	for i in 2:
		lab.rows.hydrogen_peroxide.button.pressed.emit()
	check(lab.prediction.selected == 0 and not lab.prediction.disabled and run.disabled, "Reset previous prediction for new sample")
	lab.prediction.select(1)
	lab.prediction.item_selected.emit(1)
	run.pressed.emit()
	lab._process(4)
	check(lab.process_notice.text.contains("Porovnaj") and inventory.outlets == {"water": 2, "oxygen": 1}, "A wrong prediction still gives the real products")
	lab.outlet_buttons.water.pressed.emit()
	check(lab.balance.live_portions() == {"oxygen": 1} and lab.experiment.result.after.atoms.O == 4, "Keep oxygen on the scale after water collection")
	var saved: Dictionary = main.save_service.validate(main.save_service.snapshot(inventory, main.research))
	check(saved.completed_experiments.has("balance_peroxide_uncatalyzed") and saved.completed_experiments.has("balance_hydrogen_combustion"), "Both measurements persist")
	var oxygen: int = inventory.stock.oxygen
	lab._select_station("liquid")
	check(inventory.stock.oxygen == oxygen + 1 and not lab.balance.visible and not lab.prediction.visible, "Switching stations returns the remaining gas once")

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
