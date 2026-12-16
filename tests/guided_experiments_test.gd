extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var lab = load("res://scenes/laboratory.tscn").instantiate()
	root.add_child(lab)
	var inventory = load("res://scripts/inventory.gd").new()
	var research = load("res://scripts/research.gd").new()
	lab.setup(inventory, research)
	inventory.credit({"water": 2})
	lab.stock_filter.button_pressed = true
	check(lab.empty_label.visible and not lab.sections.liquid.visible, "Empty filter hides empty groups")
	inventory.credit({"oxygen": 2, "hydrogen": 2, "methane": 1, "Fe": 2})
	research.unlock_carbon()
	lab.refresh()
	check(lab.sections.gas.count.text == "3" and not lab.rows.water.button.visible, "Only gas burner inputs count")
	lab._add("hydrogen")
	check(not lab.rows.methane.button.visible and lab.sections.gas.count.text == "2", "Connected fuel limits inputs")
	lab._select_instrument("solid_stand")
	check(lab.rows.oxygen.button.visible and lab.rows.Fe.button.visible, "Filter follows the instrument")
	lab._add("Fe")
	check(not lab.rows.oxygen.button.visible, "Closed oxygen inlet")
	lab.stock_filter.button_pressed = false
	check(lab.rows.oxygen.button.visible and lab.rows.oxygen.button.disabled, "Restore incompatible cards")
	var original: Dictionary = inventory.stock.duplicate()
	var guide = lab.practice
	lab.experiments_button.pressed.emit()
	check(guide.menu.is_visible_in_tree() and not lab.workspace.visible, "Choices replace the workbench")
	check(guide.get_window() == lab.get_window(), "Practice stays in the laboratory window")
	lab.refresh()
	check(lab.experiments_button.button_pressed and not lab.station_buttons.combustion.button_pressed, "Keep active tab during refresh")
	var expected := {
		"magnesium_combustion": {"magnesium_oxide": 2},
		"iron_sulfur_reaction": {"iron_sulfide": 1},
		"peroxide_decomposition": {"water": 2, "oxygen": 1},
		"iron_rusting": {"rust": 1},
	}
	check(guide.choices.keys() == expected.keys(), "Four selected lessons")
	for id in guide.choices:
		guide.choices[id].pressed.emit()
		await process_frame
		await process_frame
		check(guide.work.is_visible_in_tree() and not guide.menu.visible, "Visible lesson " + id)
		check(guide.action.disabled, "Cannot start with an empty sample")
		if id == "magnesium_combustion":
			guide.cards.Mg.pressed.emit()
			check(guide.inventory.sample.is_empty(), "Oxygen before magnesium")
			var data := {"type": "laboratory_portion", "id": "oxygen", "inventory": guide.inventory}
			check(not guide.magnesium.sample_target._can_drop_data(Vector2.ZERO, data), "Reject oxygen on stand")
			guide.magnesium.oxygen_target._drop_data(Vector2.ZERO, data)
			check(guide.inventory.sample == {"oxygen": 1}, "Drop oxygen into atmosphere")
		for reagent in guide.cards:
			for i in int(guide.inventory.stock[reagent]):
				check(not guide.cards[reagent].disabled, "Guide enables " + reagent)
				guide.cards[reagent].pressed.emit()
		check(not guide.action.disabled, "Ready to start " + id)
		guide.action.pressed.emit()
		check(guide.experiment.pending.get("id") == id, "Correct reaction " + id)
		guide._process(20.0)
		check(guide.inventory.outlets == expected[id], "Products for " + id)
		check(guide.retry.visible and not guide.action.visible, "Finish without collecting products " + id)
		for product in expected[id]:
			check(guide.inventory.stock[product] == 0, "Display only " + product)
		guide.retry.pressed.emit()
		check(guide.inventory.sample.is_empty() and guide.action.disabled, "Fresh retry")
		guide.back.pressed.emit()
		check(guide.menu.visible, "Return to choices")
	guide.choices.iron_rusting.pressed.emit()
	guide.cards.Fe.pressed.emit()
	guide.cards.water.pressed.emit()
	guide.action.pressed.emit()
	lab.station_buttons.combustion.pressed.emit()
	check(not guide.is_processing() and not guide.visible and lab.workspace.visible, "Return to workbench during a reaction")
	lab.experiments_button.pressed.emit()
	check(guide.menu.visible and not guide.experiment.is_running(), "Reopen at menu")
	lab.close_dialogs()
	check(inventory.stock == original and inventory.sample == {"Fe": 1} and inventory.outlets.is_empty(), "Campaign stock and sample preserved")
	check(research.completed_experiments.is_empty(), "Campaign progress preserved")
	lab.experiments_button.pressed.emit()
	lab.station_buttons.liquid.pressed.emit()
	check(lab.station == "liquid" and lab.workspace.visible and not guide.visible, "Switch directly to a different station")
	lab.experiments_button.pressed.emit()
	guide.choices.magnesium_combustion.pressed.emit()
	lab.hide()
	lab.show()
	check(not guide.visible and lab.workspace.visible and not guide.is_processing(), "Leaving the lab ends practice")
	lab.queue_free()
	await process_frame
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("GUIDED EXPERIMENTS PASS")
	quit(0 if failures.is_empty() else 1)

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
