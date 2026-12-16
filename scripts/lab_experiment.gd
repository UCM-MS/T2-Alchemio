extends RefCounted
signal process_changed(id: String)
signal reaction_completed(products: Dictionary, excess: Dictionary)

const INITIAL_TEMPERATURE := 20.0
const BOILING_TEMPERATURE := 100.0
const REACTION_DURATION := 1.3

var catalog := AlphaCatalog.load_data()
var formulas := {}
var phases := {}
var balance_atoms := {}
var molecule_bonds := {}
var burner_recipes := {}
var atomic_masses := {}
var instrument_id := "burner"
var instrument: Dictionary:
	get: return catalog.instruments[instrument_id]
var available_elements: Array[String] = ["H", "O"]
var shop_unlocked := false
var result := {}
var pending := {}
var temperature := INITIAL_TEMPERATURE
var mode := "off"
var boiling := false
var time_remaining := 0.0
var warmup_remaining := 0.0

func _init() -> void:
	for element in catalog.elements:
		atomic_masses[element.symbol] = element.relative_atomic_mass
	for symbol in catalog.shop_offers:
		atomic_masses[symbol] = catalog.shop_offers[symbol].relative_atomic_mass
	for substance in AlphaCatalog.stock_items(catalog):
		formulas[substance.id] = substance.display_formula
		phases[substance.id] = substance.phase
		balance_atoms[substance.id] = substance.atoms
		molecule_bonds[substance.id] = substance.get("bonds", [])
	for recipe in catalog.experiments.values():
		if recipe.apparatus == "burner":
			for id in recipe.reactants:
				if id != "oxygen":
					burner_recipes[id] = recipe

func connected_fuel(sample: Dictionary) -> String:
	for id in burner_recipes:
		if sample.has(id):
			return id
	return ""

func _candidates(sample: Dictionary, action := "") -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for id in catalog.experiments:
		var recipe: Dictionary = catalog.experiments[id]
		if recipe.apparatus != instrument_id or (not action.is_empty() and recipe.get("action", "") != action) or not is_available(recipe):
			continue
		var compatible := true
		for reagent in sample:
			if not recipe.reactants.has(reagent):
				compatible = false
				break
		if compatible and not recipe.products.is_empty():
			candidates.append({"id": id, "recipe": recipe})
	return candidates

# Only reveal an equation if the sample uniquely determines it. An actual run
# always wins over a preview, including batches with mixed carbon products.
func _preview_plan(sample: Dictionary) -> Dictionary:
	if not pending.is_empty():
		return pending
	if not result.is_empty():
		return result
	if sample.is_empty():
		return {}
	if instrument_id == "solid_stand" and sample.has("solid_carbon"):
		return _plan_carbon(sample)
	if can_heat_water(sample):
		return {"id": "boiling", "consumed": sample, "products": sample}
	var candidates := _candidates(sample)
	if candidates.is_empty():
		return {}
	var first: Dictionary = candidates[0].recipe
	for other in candidates:
		if other.recipe.reactants != first.reactants or other.recipe.products != first.products:
			return {}
	return {"id": candidates[0].id, "consumed": first.reactants, "products": first.products}

func atom_balance(sample: Dictionary) -> Dictionary:
	var plan := _preview_plan(sample)
	var reaction_id: String = plan.get("id", "")
	# Rebuild the original batch even after individual outlets have been emptied.
	var before := sample.duplicate()
	if not result.is_empty():
		for id in result.consumed:
			before[id] = before.get(id, 0) + int(result.consumed[id])
	var required: Dictionary = plan.get("consumed", {})
	var participating := {}
	var missing := {}
	var excess := {}
	for id in required:
		participating[id] = mini(int(before.get(id, 0)), int(required[id]))
		var delta := int(before.get(id, 0)) - int(required[id])
		if delta < 0:
			missing[id] = -delta
		elif delta > 0:
			excess[id] = delta
	var products: Dictionary = plan.get("products", {})
	var after := products.duplicate()
	for id in excess:
		after[id] = int(after.get(id, 0)) + int(excess[id])
	var closed := not reaction_id.is_empty() and reaction_id != "iron_rusting" and missing.is_empty()
	return {"id": reaction_id, "closed": closed, "sample": before, "required": required, "missing": missing, "participating": weigh(participating).atoms,
		"excess": excess, "products": products, "before": weigh(before), "after": weigh(after) if closed else {}}

# Physical compatibility is independent of whether the mixture has a recipe.
func accepts(id: String) -> bool:
	return phases.has(id) and (phases[id] in instrument.get("phases", []) or id in instrument.get("inputs", []))

# One mole per portion. Use integer milligrams so equal compositions compare exactly.
func weigh(portions: Dictionary) -> Dictionary:
	var counts := {}
	for id in portions:
		for symbol in balance_atoms[id]:
			counts[symbol] = int(counts.get(symbol, 0)) + int(portions[id])
	var mg := 0
	for symbol in counts:
		mg += roundi(atomic_masses[symbol] * 1000) * int(counts[symbol])
	return {"mg": mg, "atoms": counts}

func grams(mg: int) -> String:
	return ("%.3f g" % (mg / 1000.0)).replace(".", ",")

func atom_summary(counts: Dictionary) -> String:
	var parts := PackedStringArray()
	for symbol in atomic_masses:
		if counts.has(symbol):
			parts.append("%s × %d" % [symbol, counts[symbol]])
	return "    ".join(parts)

func quantities(portions: Dictionary) -> String:
	var parts := PackedStringArray()
	for id in portions:
		var count := int(portions[id])
		parts.append(("%d " % count if count > 1 else "") + str(formulas[id]))
	return " + ".join(parts)

func result_equation() -> String:
	if result.is_empty():
		return ""
	var recipe: Dictionary = catalog.experiments[result.id]
	if recipe.apparatus == "solid_stand" and result.consumed.has("solid_carbon"):
		return quantities(result.consumed) + " → " + quantities(result.products)
	return recipe.get("equation", quantities(recipe.reactants) + " → " + quantities(recipe.products))

func reset() -> void:
	temperature = INITIAL_TEMPERATURE
	mode = "off"
	boiling = false
	time_remaining = 0.0
	warmup_remaining = 0.0
	pending.clear()
	result.clear()

func is_running() -> bool:
	return time_remaining > 0.0

func is_preheating() -> bool:
	return warmup_remaining > 0.0

func heat_level() -> float:
	if not is_running():
		return 0.0
	var warmup := float(catalog.experiments[pending.id].get("warmup", 0.0))
	return 1.0 - warmup_remaining / warmup if warmup > 0.0 else 1.0

func reaction_progress() -> float:
	if pending.is_empty():
		return 0.0 if result.is_empty() else 1.0
	var duration := float(catalog.experiments[pending.id].get("duration", REACTION_DURATION))
	return 1.0 - time_remaining / duration

# These are observation windows for specific examples, independent of animation seconds.
func observation_time(id: String, fraction := 1.0) -> String:
	var minutes := int(catalog.experiments[id].get("observation_minutes", 0))
	if minutes <= 0:
		return ""
	var seconds := floori(minutes * 60 * clampf(fraction, 0.0, 1.0))
	@warning_ignore("integer_division")
	var days := seconds / 86400
	@warning_ignore("integer_division")
	var hours := seconds / 3600 % 24
	@warning_ignore("integer_division")
	var mins := seconds / 60 % 60
	if days > 0:
		var unit := "deň" if days == 1 else ("dni" if days < 5 else "dní")
		return "%d %s" % [days, unit] + (" %d h" % hours if hours else "")
	if hours > 0:
		return "%d h %02d min" % [hours, mins]
	if minutes < 60:
		return "%d min %02d s" % [mins, seconds % 60]
	return "%d min" % mins

func is_available(tool: Dictionary) -> bool:
	return not tool.has("requires_element") or tool.requires_element in available_elements \
		or (tool.get("unlocks_with_shop", false) and shop_unlocked)

func can_heat_water(sample: Dictionary) -> bool:
	return instrument_id == "beaker" and sample.size() == 1 and sample.get("water", 0) > 0

func set_mode(value: String, sample: Dictionary) -> void:
	if not is_running() and can_heat_water(sample) and value in ["heat", "cool", "off"]:
		mode = value
		if value != "off":
			result.clear()

func prepare(action: String, sample: Dictionary) -> Dictionary:
	if action not in instrument.actions or not is_available(instrument) or not is_available(catalog.actions[action]):
		return {"issue": "Tento nástroj nie je dostupný."}
	for id in sample:
		if not accepts(id):
			return {"issue": "Táto látka nepatrí do zvoleného prístroja."}
	if action == "heat_sample" and sample.has("solid_carbon"):
		return _plan_carbon(sample)
	if sample.is_empty():
		return {"issue": catalog.actions[action].get("instruction", "Najprv vlož vzorku.")}
	var candidates := _candidates(sample, action)
	if candidates.is_empty():
		return {"issue": catalog.actions[action].get("instruction", "Táto vzorka sa na zvolený postup nehodí.")}
	if candidates.size() > 1:
		if action == "heat_sample":
			if sample.has("S"):
				return {"issue": "K síre pridaj kyslík (O₂) alebo železo (Fe)."}
			return {"issue": "Ku kyslíku pridaj síru (S), horčík (Mg) alebo uhlík (C)."}
		if action == "accelerate_time":
			return {"issue": "K vode pridaj železo (Fe) alebo oxid horečnatý (MgO)."}
		return {"issue": "Pridaj jeden druh plynného paliva."}
	var candidate: Dictionary = candidates[0]
	var shortage := {}
	for reagent in candidate.recipe.reactants:
		var deficit := int(candidate.recipe.reactants[reagent]) - int(sample.get(reagent, 0))
		if deficit > 0:
			shortage[reagent] = deficit
	if not shortage.is_empty():
		return {"issue": "Ešte pridaj: %s." % quantities(shortage)}
	return {"id": candidate.id, "consumed": candidate.recipe.reactants, "products": candidate.recipe.products}

func _plan_carbon(sample: Dictionary) -> Dictionary:
	if not is_available(catalog.experiments.carbon_combustion):
		return {"issue": "Najprv odomkni uhlík (C)."}
	var carbon: int = sample.get("solid_carbon", 0)
	var oxygen: int = sample.get("oxygen", 0)
	var supported_count := int(carbon > 0) + int(oxygen > 0)
	if sample.size() > supported_count:
		return {"issue": "Pri spaľovaní uhlíka použi iba tuhý uhlík a kyslík."}
	if carbon <= 0 or oxygen <= 0:
		return {"issue": "Vlož tuhý uhlík (C) a kyslík (O₂)."}
	# Balance the products in whole portions. Leave surplus reactants in the sample.
	if oxygen >= carbon:
		return {"id": "carbon_combustion", "consumed": {"solid_carbon": carbon, "oxygen": carbon}, "products": {"carbon_dioxide": carbon}}
	var consumed_carbon := mini(carbon, 2 * oxygen)
	var dioxide := 2 * oxygen - consumed_carbon
	var products := {"carbon_monoxide": consumed_carbon - dioxide}
	if dioxide > 0:
		products["carbon_dioxide"] = dioxide
	return {"id": "carbon_incomplete", "consumed": {"solid_carbon": consumed_carbon, "oxygen": oxygen}, "products": products}

func start(action: String, sample: Dictionary, outlets: Dictionary) -> bool:
	if is_running() or not outlets.is_empty():
		return false
	var plan := prepare(action, sample)
	if plan.has("issue"):
		return false
	result.clear()
	pending = plan
	mode = "off"
	boiling = false
	var recipe: Dictionary = catalog.experiments[plan.id]
	time_remaining = float(recipe.get("duration", REACTION_DURATION))
	warmup_remaining = float(recipe.get("warmup", 0.0))
	return true

func step(delta: float, sample: Dictionary, outlets: Dictionary = {}) -> void:
	if is_running():
		var heating := minf(warmup_remaining, delta)
		warmup_remaining -= heating
		time_remaining = maxf(0, time_remaining - (delta - heating))
		if not is_running():
			_finish_reaction(sample, outlets)
	elif instrument_id == "beaker":
		_step_boiling(delta, sample)

func _step_boiling(delta: float, sample: Dictionary) -> void:
	if not can_heat_water(sample):
		return
	match mode:
		"heat":
			temperature = minf(BOILING_TEMPERATURE, temperature + delta * 20.0)
		"cool":
			temperature = maxf(INITIAL_TEMPERATURE, temperature - delta * 20.0)
		_:
			temperature = maxf(INITIAL_TEMPERATURE, temperature - delta * 2.0)
	var now_boiling := temperature >= BOILING_TEMPERATURE
	if now_boiling != boiling:
		boiling = now_boiling
		process_changed.emit("boiling" if boiling else "cooled")
	if temperature <= INITIAL_TEMPERATURE and mode == "cool":
		mode = "off"

func _finish_reaction(sample: Dictionary, outlets: Dictionary) -> void:
	var plan := pending
	pending = {}
	if not outlets.is_empty():
		return
	for id in plan.consumed:
		if sample.get(id, 0) < plan.consumed[id]:
			return
	for id in plan.consumed:
		sample[id] -= int(plan.consumed[id])
		if sample[id] == 0:
			sample.erase(id)
	outlets.merge(plan.products)
	for id in outlets:
		outlets[id] = int(outlets[id])
	result = plan
	reaction_completed.emit(outlets.duplicate(), sample.duplicate())
