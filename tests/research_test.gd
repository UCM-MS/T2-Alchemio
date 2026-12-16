extends SceneTree
var failures: Array[String] = []
var discoveries: Array[String] = []

func _initialize() -> void:
	call_deferred("run_checks")

func run_checks() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.persistence_enabled = false
	root.add_child(main)
	await process_frame
	main.collection_map.set_physics_process(false)
	main.research.discovered.connect(func(id: String): discoveries.append(id))
	for id in 6:
		main.collection_map.collect_atom(id)
	main.finish_button.pressed.emit()
	var board = main.preview_page.board
	board.connect_atoms(0,1,1)
	check(discoveries.is_empty(), "Incomplete model does not discover water")
	board.connect_atoms(2,1,1)
	check(discoveries == ["water"] and main.research.researched.has("water"), "Correct model discovers immediately before finish")
	check(main.inventory.stock.water == 0 and not board.graph.finalized, "Discovery does not grant portions or finalize graph")
	check(main.discovery_notice.visible and not main.laboratory.discovery.visible, "Notice is non-modal")
	if DisplayServer.get_name() != "headless":
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://artifacts/automatic-discovery-assembly.png")
	board.graph.remove_bond(board.graph.edge_key(0,1))
	board._refresh()
	board.connect_atoms(0,1,1)
	check(discoveries == ["water"], "Breaking and rebuilding does not repeat discovery")
	board.connect_atoms(3,5,2)
	check(discoveries == ["water","oxygen"] and "C" not in main.research.available_elements, "Two models do not unlock carbon")
	check(main.discovery_notice.pending.size() == 1, "Only the second substance was queued")
	main.preview_page.board.pack_atom(0)
	main.preview_page.board.pack_atom(3)
	main.preview_page.finalize_assembly()
	check(main.inventory.stock.water == 1 and discoveries.size() == 2, "Finish gives portions without repeating discoveries")
	main.laboratory._select_station("liquid")
	main.laboratory.rows.water.button.pressed.emit()
	main.laboratory.research_button.pressed.emit()
	check(main.laboratory.discovery.current_id == "water" and discoveries.size() == 2, "Optional button only displays known card")
	main.laboratory.discovery.hide()
	main.laboratory.return_button.pressed.emit()
	main.inventory.credit({"hydrogen_peroxide": 2})
	var lab = main.laboratory
	lab.set_process(false)
	lab._select_station("liquid")
	lab.rows.hydrogen_peroxide.button.pressed.emit()
	lab.rows.hydrogen_peroxide.button.pressed.emit()
	main.discovery_notice.clear()
	lab.action_buttons.catalyst.pressed.emit()
	lab.experiment.step(2, main.inventory.sample, main.inventory.outlets)
	check(discoveries == ["water", "oxygen"] and main.research.completed_experiments.has("peroxide_decomposition"), "A completed reaction is recorded when products are already known")
	check(main.inventory.outlets == {"water": 2, "oxygen": 1}, "Reaction product portions remain correct")
	lab._return_sample()
	lab._select_instrument("electrodes")
	lab.rows.water.button.pressed.emit()
	lab.rows.water.button.pressed.emit()
	await process_frame
	await process_frame
	var flask_frame: Rect2 = lab.flask.get_global_rect()
	lab.action_buttons.current.pressed.emit()
	lab.experiment.step(2, main.inventory.sample, main.inventory.outlets)
	await process_frame
	await process_frame
	check(lab.flask.get_global_rect().is_equal_approx(flask_frame), "Electrolysis products keep the apparatus framing fixed")
	check(discoveries == ["water", "oxygen", "hydrogen"], "Reaction discovers only the new product")
	await check_shop_experiments(main)
	await check_lab_extensions(main)
	main.queue_free()
	await process_frame
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("DISCOVERY PASS: immediate models, no premature portions, non-modal queue, deduplication, automatic unlock, reaction products")
	quit(0 if failures.is_empty() else 1)

func check_shop_experiments(main) -> void:
	var lab = main.laboratory
	var inventory = main.inventory
	inventory.water_rifle_unlocked = true
	inventory.cart_quest_started = true
	inventory.cart_delivery = {"H": 2, "O": 2, "water": 2}
	inventory.credit({"Mg": 2, "Fe": 2, "S": 1})
	lab._select_instrument("beaker")
	var accelerate: Button = lab.action_buttons.accelerate_time
	check(accelerate.visible and accelerate.disabled and accelerate.get_index() == lab.cool_button.get_index() + 1,
		"The beaker puts time acceleration beside the temperature controls")
	lab.rows.Fe.button.pressed.emit()
	check(accelerate.disabled, "Dry iron cannot start the accelerated reaction")
	lab.rows.water.button.pressed.emit()
	check(not accelerate.disabled and lab.heat_button.disabled and lab.cool_button.disabled,
		"Wet iron enables the time control without a stock portion of oxygen")
	accelerate.pressed.emit()
	lab.experiment.step(2, inventory.sample, inventory.outlets)
	lab._update_experiment()
	check(lab.temperature_label.text.contains("2 dni"), "Rust time-lapse reaches two days at the halfway point")
	check(lab.experiment.is_running() and inventory.outlets.is_empty() and not main.research.researched.has("rust"),
		"The iron darkens before the rust is awarded")
	lab.experiment.step(2, inventory.sample, inventory.outlets)
	check(inventory.outlets == {"rust": 1} and main.research.researched.has("rust"),
		"Rust is collected and discovered using only iron and water")
	lab.outlet_buttons.rust.pressed.emit()
	check(lab.experiment.result.is_empty() and lab.flask.last_products.is_empty() and not lab.temperature_label.text.contains("Časozber"), "Collecting rust clears the beaker and time-lapse")
	lab._select_station("combustion")
	var stand_index := -1
	for index in lab.instrument_select.item_count:
		var instrument_id: String = lab.instrument_select.get_item_metadata(index)
		check(instrument_id != "tube", "The furnace is no longer listed")
		if instrument_id == "solid_stand":
			stand_index = index
	check(stand_index >= 0 and "C" not in main.research.available_elements, "Opening the shop lists the stand before carbon unlocks")
	if stand_index < 0:
		return
	lab.instrument_select.select(stand_index)
	lab.instrument_select.item_selected.emit(stand_index)
	check(lab.solid_stand.visible and not lab.flask.visible, "The campaign displays the tutorial stand")
	check(lab.experiment.prepare("heat_sample", {"solid_carbon": 1, "oxygen": 1}).has("issue"),
		"Carbon combustion still requires carbon to be unlocked")
	check(not accelerate.visible, "Time acceleration is specific to the beaker")
	var oxygen_drop := {"type": "laboratory_portion", "id": "oxygen", "inventory": inventory}
	check(not lab.solid_stand.sample_target._can_drop_data(Vector2.ZERO, oxygen_drop), "The stand rejects oxygen in the solid zone")
	lab.solid_stand.oxygen_target._drop_data(Vector2.ZERO, oxygen_drop)
	for _portion in 2:
		lab.solid_stand.sample_target._drop_data(Vector2.ZERO, {"type": "laboratory_portion", "id": "Mg", "inventory": inventory})
	await process_frame
	await process_frame
	var stand_frame: Rect2 = lab.solid_stand.get_global_rect()
	var heater: Button = lab.action_buttons.heat_sample
	heater.pressed.emit()
	check(lab.experiment.is_preheating() and heater.text == "Vypnúť horák", "Magnesium heats before it glows")
	heater.pressed.emit()
	check(not lab.experiment.is_running() and inventory.sample == {"Mg": 2, "oxygen": 1},
		"Turning off the burner early preserves the sample")
	heater.pressed.emit()
	lab.experiment.step(2.4, inventory.sample, inventory.outlets)
	check(not lab.experiment.is_preheating() and lab.experiment.reaction_progress() > 0.0 and inventory.outlets.is_empty(),
		"Magnesium glows only after heating, before it awards the product")
	lab.experiment.step(3, inventory.sample, inventory.outlets)
	await process_frame
	await process_frame
	check(lab.solid_stand.get_global_rect().is_equal_approx(stand_frame), "Magnesium keeps the stand in place when its product appears")
	check(inventory.outlets == {"magnesium_oxide": 2} and main.research.researched.has("magnesium_oxide"),
		"The shared stand discovers magnesium oxide")
	lab.outlet_buttons.magnesium_oxide.pressed.emit()
	await process_frame
	await process_frame
	check(lab.solid_stand.get_global_rect().is_equal_approx(stand_frame), "Collecting the product keeps the stand in place")
	for id in ["Fe", "S"]:
		lab.solid_stand.sample_target._drop_data(Vector2.ZERO, {"type": "laboratory_portion", "id": id, "inventory": inventory})
	check(not lab.solid_stand.oxygen_target.visible, "The iron and sulfur tube leaves out the oxygen zone")
	heater.pressed.emit()
	lab.experiment.step(1.5, inventory.sample, inventory.outlets)
	check(not lab.experiment.is_preheating() and lab.experiment.reaction_progress() > 0.0 and inventory.outlets.is_empty(),
		"The glow in the iron and sulfur mixture continues beyond the heating phase")
	lab.experiment.step(3, inventory.sample, inventory.outlets)
	check(inventory.outlets == {"iron_sulfide": 1} and main.research.researched.has("iron_sulfide"),
		"The same stand heats iron and sulfur without added oxygen")
	var snapshot: Dictionary = main.save_service.snapshot(inventory, main.research)
	var saved: Dictionary = main.save_service.validate(JSON.parse_string(JSON.stringify(snapshot)))
	check(not saved.is_empty() and saved.inventory.rust == 1 and saved.inventory.magnesium_oxide == 2
		and saved.inventory.iron_sulfide == 1 and saved.researched.has("iron_sulfide"),
		"Discovered shop products survive validation in stock and at the outlet")
	snapshot.cart_delivery = {}
	check(main.save_service.validate(snapshot).is_empty(), "Shop products require the shop to be unlocked")

func check_lab_extensions(main) -> void:
	var lab = main.laboratory
	var inventory = main.inventory
	var stand = lab.solid_stand
	lab._return_sample()
	inventory.credit({"S": 1, "oxygen": 1, "hydrogen_peroxide": 2, "water": 1})
	lab.refresh()
	var heater: Button = lab.action_buttons.heat_sample
	stand.sample_target._drop_data(Vector2.ZERO, {"type": "laboratory_portion", "id": "S", "inventory": inventory})
	check(stand.oxygen_target.visible and heater.disabled, "Sulfur alone keeps both Fe and oxygen available")
	stand.oxygen_target._drop_data(Vector2.ZERO, {"type": "laboratory_portion", "id": "oxygen", "inventory": inventory})
	check(not heater.disabled, "Sulfur accepts O2 on the stand")
	heater.pressed.emit()
	lab._process(2)
	await process_frame
	lab._process(3)
	check(inventory.outlets == {"sulfur_dioxide": 1} and main.research.researched.has("sulfur_dioxide"), "Sulfur produces SO2 before carbon unlocks")
	lab.outlet_buttons.sulfur_dioxide.pressed.emit()
	lab._select_station("liquid")
	var timer: Button = lab.action_buttons.accelerate_time
	lab.rows.water.button.pressed.emit()
	check(timer.disabled, "Water alone cannot choose between rusting and hydration")
	lab.rows.magnesium_oxide.button.pressed.emit()
	check(not timer.disabled and not lab.heat_button.button_pressed, "Oxide from magnesium combustion can react with water")
	timer.pressed.emit()
	lab._process(1)
	await process_frame
	lab._process(3)
	check(inventory.outlets == {"magnesium_hydroxide": 1}, "Hydration produces one hydroxide")
	check(lab.temperature_label.text.contains("1 deň"), "The hydration observation takes one day in the model")
	lab.discovery.show_collection()
	for i in 4:
		await process_frame
	var collection_size: Vector2i = lab.discovery.size
	var list_width: float = lab.discovery.entries.size.x
	lab.discovery.selected_buttons.magnesium_hydroxide.pressed.emit()
	for i in 6:
		await process_frame
	check(lab.discovery.size == collection_size and lab.discovery.entries.size.x == list_width,
		"The hydroxide detail keeps the collection and sidebar at the same width")
	lab.discovery.hide()
	var snapshot: Dictionary = main.save_service.snapshot(inventory, main.research)
	var saved: Dictionary = main.save_service.validate(JSON.parse_string(JSON.stringify(snapshot)))
	check(not saved.is_empty() and saved.inventory.sulfur_dioxide == 1 and saved.inventory.magnesium_hydroxide == 1
		and saved.researched.has("magnesium_hydroxide"), "Both new discoveries and unclaimed products survive a save")
	lab._select_station("combustion")
	stand.sample_target._drop_data(Vector2.ZERO, {"type": "laboratory_portion", "id": "magnesium_hydroxide", "inventory": inventory})
	check(not stand.oxygen_target.visible and not heater.disabled, "Hydroxide requires no added oxygen")
	check(lab.rows.oxygen.button.disabled, "Clicks cannot bypass the closed oxygen inlet")
	heater.pressed.emit()
	lab._process(2.5)
	await process_frame
	lab._process(3)
	check(inventory.outlets == {"magnesium_oxide": 1, "water": 1}, "Recover both starting substances")
	lab.outlet_buttons.water.pressed.emit()
	check(inventory.outlets == {"magnesium_oxide": 1} and lab.flask.last_products == inventory.outlets
		and not lab.experiment.result.is_empty(), "Keep only MgO after collecting the water")
	lab.outlet_buttons.magnesium_oxide.pressed.emit()
	check(stand._displayed_reaction().is_empty() and stand.oxygen_target.visible and lab.experiment.result.is_empty()
		and not lab.equation_label.visible and lab.return_button.disabled, "Last outlet returns the stand to its initial state")
	lab._select_station("liquid")
	for i in 2:
		lab.rows.hydrogen_peroxide.button.pressed.emit()
	check(timer.text == "Bez katalyzátora" and not timer.disabled and not lab.action_buttons.catalyst.disabled, "Both peroxide variants are available")
	timer.pressed.emit()
	lab._process(2)
	await process_frame
	check(lab.experiment.is_running() and inventory.outlets.is_empty(), "Without catalyst the same portions take longer")
	lab._process(5)
	check(lab.temperature_label.text.contains("33 dní 8 h"), "Uncatalyzed peroxide uses its own observation scale")
	check(inventory.outlets == {"water": 2, "oxygen": 1} and lab.process_notice.text.contains("v oboch pokusoch"), "Compare identical yields after both runs")
	lab._return_sample()
	check(timer.text == "Zrýchliť čas" and main.research.completed_experiments.has("peroxide_uncatalyzed"), "Time control resets while comparison persists")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
