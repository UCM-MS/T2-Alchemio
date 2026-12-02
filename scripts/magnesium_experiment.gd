extends "res://scripts/lab_experiment.gd"

const TutorialContent = preload("res://scripts/tutorial_content.gd")
const RECIPE_ID := "magnesium_combustion"
const ACTION_ID := "heat_magnesium"
const REACTANTS := {TutorialContent.MAGNESIUM_ID: 2, TutorialContent.OXYGEN_ID: 1}
const PRODUCTS := {TutorialContent.MAGNESIUM_OXIDE_ID: 2}
const EQUATION := "2 Mg + O₂ → 2 MgO"
# The game's temperature scale is relative to the modeled ignition point.
const IGNITION_LEVEL := 100.0
const HEAT_RATE := 45.0
const GLOW_DURATION := 2.4

func _init() -> void:
	super()
	instrument_id = "magnesium_stand"
	formulas[TutorialContent.MAGNESIUM_ID] = "Mg"
	formulas[TutorialContent.MAGNESIUM_OXIDE_ID] = "MgO"
	catalog.instruments[instrument_id] = {"actions": [ACTION_ID]}
	catalog.actions[ACTION_ID] = {"name": "Nahriať"}
	catalog.experiments[RECIPE_ID] = {
		"apparatus": instrument_id,
		"action": ACTION_ID,
		"reactants": REACTANTS,
		"products": PRODUCTS,
		"equation": EQUATION,
	}
	reset()

func reset() -> void:
	super.reset()
	temperature = 0.0

func set_burner(enabled: bool) -> void:
	if not is_running() and result.is_empty():
		mode = "heat" if enabled else "off"

func is_glowing(sample: Dictionary) -> bool:
	return is_running() and temperature >= IGNITION_LEVEL and has_reactants(sample)

func has_reactants(sample: Dictionary) -> bool:
	return sample.get(TutorialContent.MAGNESIUM_ID, 0) >= 2 and sample.get(TutorialContent.OXYGEN_ID, 0) >= 1

func heat_level() -> float:
	return temperature / IGNITION_LEVEL

func start(action: String, sample: Dictionary, outlets: Dictionary) -> bool:
	if mode != "heat" or temperature < IGNITION_LEVEL or not has_reactants(sample) or not super.start(action, sample, outlets):
		return false
	time_remaining = GLOW_DURATION
	process_changed.emit("magnesium_ignited")
	return true

func step(delta: float, sample: Dictionary, outlets: Dictionary = {}) -> void:
	if is_running():
		super.step(delta, sample, outlets)
	elif mode == "heat" and sample.get(TutorialContent.MAGNESIUM_ID, 0) > 0:
		temperature = minf(IGNITION_LEVEL, temperature + HEAT_RATE * delta)
		if temperature >= IGNITION_LEVEL:
			start(ACTION_ID, sample, outlets)
	else:
		temperature = move_toward(temperature, 0.0, HEAT_RATE * delta)
