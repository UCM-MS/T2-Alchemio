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
	var co_stock: int = main.inventory.stock.carbon_monoxide
	check(lab.rows.carbon_monoxide.button.disabled, "CO is not a solid")
	lab.solid_stand.sample_target._drop_data(Vector2.ZERO, {"type": "laboratory_portion", "id": "carbon_monoxide", "inventory": main.inventory})
	lab.rows.carbon_monoxide.button.pressed.emit()
	check(lab.experiment.instrument_id == "solid_stand" and main.inventory.sample == {"oxygen": 1}
		and main.inventory.stock.carbon_monoxide == co_stock, "Reject CO on the stand without changing the sample or stock")
	check(_select(lab, "burner"), "Switch to the gas burner for CO")
	_run(main, "ignite", {"carbon_monoxide": 2, "oxygen": 2}, {"carbon_dioxide": 2})
	var old_oxygen: int = main.inventory.stock.oxygen
	lab.outlet_buttons.carbon_dioxide.pressed.emit()
	check(main.inventory.sample.is_empty() and main.inventory.stock.oxygen == old_oxygen + 1,
		"Collecting the last product returns excess oxygen once")
	check(main.research.available_elements == ["H", "O", "C"] and unlocks == ["C"], "No nitrogen progression")
	await check_weighing(main)
	check_instruments(main.laboratory)
	await check_stand(main.laboratory)
	check_burner(main.laboratory)
	main.queue_free()
	await process_frame
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("PROGRESSION PASS: playable models, two stages, station switching, products and carbon gating")
	quit(0 if failures.is_empty() else 1)

func check_burner(lab) -> void:
	var inventory = lab.inventory
	lab.notebook._clear()
	lab._select_station("combustion")
	_select(lab, "burner")
	inventory.credit({"oxygen": 8, "hydrogen": 4, "carbon_monoxide": 4, "methane": 3})
	lab.refresh()
	var burner = lab.burner
	var panel = lab.atom_panel
	var fuel: Dictionary = burner.ports[0]
	var oxygen: Dictionary = burner.ports[1]
	var initial: Dictionary = inventory.stock.duplicate()
	burner.oxygen._drop_data(Vector2.ZERO, {"type": "laboratory_portion", "id": "methane", "inventory": inventory})
	burner.fuel._drop_data(Vector2.ZERO, {"type": "laboratory_portion", "id": "oxygen", "inventory": inventory})
	check(inventory.stock == initial and inventory.sample.is_empty(), "Reject both crossed connections")
	lab._add("oxygen")
	lab._add("hydrogen")
	lab._add("methane")
	check(panel.model.missing == {"hydrogen": 1} and lab.action_buttons.ignite.disabled, "One fuel only, missing hydrogen")
	check(lab.rows.methane.button.disabled and not inventory.sample.has("methane"), "Fuel cannot be replaced without disconnecting")
	fuel.plus.pressed.emit()
	check(not lab.action_buttons.ignite.disabled and panel.model.before.atoms == {"H": 4, "O": 2}, "Two hydrogens enable ignition")
	fuel.minus.pressed.emit()
	fuel.remove.pressed.emit()
	check(inventory.stock.hydrogen == initial.hydrogen and inventory.sample == {"oxygen": 1}, "Disconnect fuel independently")
	lab._add("carbon_monoxide")
	var co: Dictionary = panel._layout_molecules(panel.model.required, 0, 300)
	check(co.atoms[2].ghost and co.atoms[3].ghost and not co.atoms[4].ghost, "Missing CO marks both atoms of CO, not the oxygen gas")
	fuel.plus.pressed.emit()
	oxygen.plus.pressed.emit()
	check(panel.model.excess == {"oxygen": 1}, "Highlight extra oxygen")
	lab._run_action("ignite")
	check(fuel.plus.disabled and oxygen.minus.disabled and not fuel.remove.visible, "Lock connected bottles during ignition")
	lab._unload_port("oxygen", true)
	lab.experiment.step(2, inventory.sample, inventory.outlets)
	check(panel.model.before == panel.model.after and panel.model.before.mg == 120016, "Count unreacted oxygen on both sides")
	check(not lab.balance_summary.text.contains("Časť"), "All products are present after ignition")
	lab.verify_button.pressed.emit()
	check(inventory.sample == {"carbon_dioxide": 2, "oxygen": 1} and lab.balance.reading.mg == 120016, "Move products and excess to the scale")
	lab._return_sample()
	lab._select_station("combustion")
	lab._add("methane")
	lab._add("oxygen")
	check(panel.model.missing == {"oxygen": 1}, "Methane needs two portions of oxygen")
	panel.preview.button_pressed = false
	panel.toggle.button_pressed = false
	check(not panel.canvas.visible and inventory.sample == {"methane": 1, "oxygen": 1}, "Collapsing the preview keeps both bottles")
	panel.toggle.button_pressed = true
	panel.preview.button_pressed = true
	oxygen.plus.pressed.emit()
	lab._run_action("ignite")
	lab.experiment.step(2, inventory.sample, inventory.outlets)
	check(panel.model.before == panel.model.after and panel.model.before.mg == 80039, "Full methane balance")
	lab._collect_outlet("water")
	var water: int = inventory.stock.water
	check(lab.balance_summary.text.contains("Časť") and panel.model.after.mg == 80039, "Preserve the full result after partial collection")
	lab.verify_button.pressed.emit()
	check(inventory.sample == {"carbon_dioxide": 1} and inventory.stock.water == water, "Do not duplicate a collected product on the scale")
	lab._return_sample()

func check_stand(lab) -> void:
	var stock = lab.inventory
	var stand = lab.solid_stand
	var panel = lab.atom_panel
	lab._select_station("combustion")
	_select(lab, "solid_stand")
	stock.credit({"Fe": 2, "S": 3, "oxygen": 5, "Mg": 3, "solid_carbon": 5})
	lab.refresh()
	var initial: Dictionary = stock.stock.duplicate()
	var sulfur := {"type": "laboratory_portion", "id": "S", "inventory": stock}
	var dish = stand.sample_target
	dish._drop_data(Vector2.ZERO, sulfur)
	check(dish.solids == {"S": 1} and panel.model.products.is_empty(), "Sulfur alone leaves both reaction choices open")
	dish._drop_data(Vector2.ZERO, sulfur)
	check(dish.solids == {"S": 2} and dish.rows.S.count.text == "2", "Repeated drops share a row")
	dish.rows.S.minus.pressed.emit()
	var popup: PopupMenu = dish.picker.get_popup()
	for i in popup.item_count:
		if popup.get_item_metadata(i) == "Fe":
			popup.index_pressed.emit(i)
			break
	check(panel.model.id == "iron_sulfur_reaction" and dish.solids == {"S": 1, "Fe": 1}, "Add iron via the dish menu")
	lab._add("Mg")
	check(dish.solids.size() == 3 and stand.heat_button.disabled and panel.model.products.is_empty(), "Keep a third solid without starting a partial reaction")
	for id in dish.accepted_substances:
		if not stock.sample.has(id):
			lab._add(id)
	check(dish.solids.size() == dish.accepted_substances.size() and stand.heat_button.disabled, "All solids fit together")
	await process_frame
	await process_frame
	var last: Control = dish.rows[dish.solids.keys().back()].row
	check(dish.scroll.scroll_vertical > 0 and dish.scroll.get_global_rect().encloses(last.get_global_rect()), "Newly added solid stays in view")
	for id in dish.accepted_substances:
		if id not in ["S", "Fe"]:
			dish.rows[id].remove.pressed.emit()
	check(panel.model.id == "iron_sulfur_reaction" and not stand.heat_button.disabled and not stand.oxygen_target.visible, "Removing extra solids restores the iron and sulfur experiment")
	dish.rows.Fe.plus.pressed.emit()
	check(panel.model.excess == {"Fe": 1}, "Changing a solid count updates the excess")
	dish.rows.Fe.minus.pressed.emit()
	dish.rows.Fe.remove.pressed.emit()
	check(dish.solids == {"S": 1} and stand.oxygen_target.visible, "Removing iron leaves sulfur and restores the oxygen inlet")
	lab._add("oxygen")
	check(panel.model.id == "sulfur_combustion", "The remaining sulfur can burn instead")
	dish.rows.S.remove.pressed.emit()
	lab._add("Fe")
	check(stand.oxygen_target.visible and stand.oxygen_port.plus.disabled, "Oxygen placed first remains removable")
	stand.oxygen_port.remove.pressed.emit()
	lab._return_sample()
	check(stock.stock == initial, "All independent removals preserve stock")
	lab._add("Mg")
	lab._add("oxygen")
	check(panel.model.missing == {"Mg": 1} and stand.heat_button.disabled, "One magnesium portion is missing")
	lab._return_sample()
	lab._add("solid_carbon")
	var oxygen_before: int = stock.stock.oxygen
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	stand.oxygen_target.gui_input.emit(click)
	check(stock.stock.oxygen == oxygen_before - 1 and stock.sample.oxygen == 1, "Empty bottle loads one portion from stock")
	stand.oxygen_target.gui_input.emit(click)
	check(stock.sample.oxygen == 1, "A loaded bottle only changes through its controls")
	check(panel.model.products == {"carbon_dioxide": 1}, "Equal C and O2 yield CO2")
	dish.rows.solid_carbon.plus.pressed.emit()
	check(panel.model.products == {"carbon_monoxide": 2}, "Extra C changes the preview to CO")
	dish.rows.solid_carbon.plus.pressed.emit()
	check(panel.model.excess == {"solid_carbon": 1}, "Preview predicts unreacted carbon")
	stand.oxygen_port.plus.pressed.emit()
	check(panel.model.products == {"carbon_monoxide": 2, "carbon_dioxide": 1} and panel.model.before == panel.model.after, "Mixed carbon preview is balanced")
	check(not panel._compact(panel.model.required, 300), "Draw all atoms for the mixed batch")
	stand.heat_button.pressed.emit()
	check(dish.rows.solid_carbon.plus.disabled and stand.oxygen_port.minus.disabled, "Lock both sides while heating")
	lab.experiment.step(8, stock.sample, stock.outlets)
	check(lab.equation_label.text == "3 C + 2 O₂ → 2 CO + CO₂" and panel.model.before == panel.model.after, "Show exact mixed batch after heating")
	lab._collect_outlet("carbon_monoxide")
	var co: int = stock.stock.carbon_monoxide
	lab.verify_button.pressed.emit()
	check(stock.sample == {"carbon_dioxide": 1} and stock.stock.carbon_monoxide == co, "Weigh only uncollected gas from the stand")
	lab._return_sample()

func check_instruments(lab) -> void:
	var inventory = lab.inventory
	var model = lab.experiment
	inventory.cart_delivery = {"H": 2, "O": 2, "water": 2}
	for id in inventory.stock:
		inventory.credit({id: 10})
	lab.refresh()
	for tool in model.catalog.instruments:
		lab._select_station(model.catalog.instruments[tool].station)
		check(_select(lab, tool), "Available instrument: " + tool)
		for id in inventory.stock:
			var phase: String = model.phases[id]
			var card: Button = lab.rows[id].button
			check(card.get_parent() == lab.sections[phase].items, "Stock group: " + id)
			var allowed := false
			match tool:
				"balance": allowed = true
				"burner": allowed = id in ["oxygen", "hydrogen", "methane", "carbon_monoxide"]
				"solid_stand": allowed = phase == "solid" or id == "oxygen"
				"beaker": allowed = phase != "atom"
				"electrodes": allowed = phase == "liquid"
			var drop := {"type": "laboratory_portion", "id": id, "inventory": inventory}
			var target = _drop_target(lab, id)
			check(card.disabled != allowed and target._can_drop_data(Vector2.ZERO, drop) == allowed, "Input rules: %s / %s" % [tool, id])
			if not allowed:
				var stock: int = inventory.stock[id]
				card.pressed.emit()
				target._drop_data(Vector2.ZERO, drop)
				check(inventory.stock[id] == stock and inventory.sample.is_empty(), "Reject incompatible item: " + id)
		for key in model.catalog.experiments:
			var recipe: Dictionary = model.catalog.experiments[key]
			if recipe.apparatus != tool:
				continue
			for drag in [false, true]:
				var inputs: Array = recipe.reactants.keys()
				if drag:
					inputs.reverse()
				for id in inputs:
					for i in int(recipe.reactants[id]):
						if drag:
							var target = _drop_target(lab, id)
							check(target.visible, "Visible drop area: " + key)
							target._drop_data(Vector2.ZERO, {"type": "laboratory_portion", "id": id, "inventory": inventory})
						else:
							check(not lab.rows[id].button.disabled, "Enabled ingredient: " + key)
							lab.rows[id].button.pressed.emit()
				var preview: Dictionary = lab.atom_panel.model
				check(lab.atom_panel.visible and preview.before == model.weigh(inventory.sample), "Panel shows the actual sample for " + key)
				if key == "iron_rusting":
					check(not preview.closed and preview.after.is_empty(), "Open system has no closed-system comparison")
				else:
					check(preview.closed and preview.before == preview.after, "Conserve atoms in the preview for " + key)
				if key == "boiling":
					lab._set_tool("heat")
					model.step(20, inventory.sample, inventory.outlets)
					check(model.boiling, "Can boil water")
				else:
					var run: Button = lab.action_buttons[recipe.action]
					check(run.visible and not run.disabled, "Ready after loading: " + key)
					run.pressed.emit()
					model.step(60, inventory.sample, inventory.outlets)
					check(model.result.get("id") == key, "Completed with both input methods: " + key)
					check(lab.atom_panel.model.id == key and lab.atom_panel.model.before == preview.before, "Preserve the full batch for " + key)
					if key != "iron_rusting":
						check(lab.atom_panel.model.after == model.weigh(inventory.outlets), "Match measured products for " + key)
				lab._return_sample()

func _drop_target(lab, id: String) -> Control:
	match lab.experiment.instrument_id:
		"burner": return lab.burner.oxygen if id == "oxygen" else lab.burner.fuel
		"balance": return lab.balance
		"solid_stand":
			if id == "oxygen":
				return lab.solid_stand.oxygen_target
			return lab.solid_stand.sample_target
		_: return lab.flask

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
