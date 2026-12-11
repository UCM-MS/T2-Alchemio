extends "res://scripts/lab_experiment.gd"

const TutorialContent = preload("res://scripts/tutorial_content.gd")
const RECIPE_ID := "magnesium_combustion"
const ACTION_ID := "heat_sample"
const IGNITION_LEVEL := 100.0
var recipe: Dictionary
var heat_rate: float

func _init() -> void:
	super()
	recipe = catalog.experiments[RECIPE_ID]
	instrument_id = recipe.apparatus
	shop_unlocked = true
	heat_rate = IGNITION_LEVEL / float(recipe.warmup)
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
	for id in recipe.reactants:
		if sample.get(id, 0) < recipe.reactants[id]:
			return false
	return true

func heat_level() -> float:
	return temperature / IGNITION_LEVEL

func start(action: String, sample: Dictionary, outlets: Dictionary) -> bool:
	if mode != "heat" or temperature < IGNITION_LEVEL or not has_reactants(sample) or not super.start(action, sample, outlets):
		return false
	warmup_remaining = 0.0
	process_changed.emit("magnesium_ignited")
	return true

func step(delta: float, sample: Dictionary, outlets: Dictionary = {}) -> void:
	if is_running():
		super.step(delta, sample, outlets)
	elif mode == "heat" and sample.get(TutorialContent.MAGNESIUM_ID, 0) > 0:
		temperature = minf(IGNITION_LEVEL, temperature + heat_rate * delta)
		if temperature >= IGNITION_LEVEL:
			start(ACTION_ID, sample, outlets)
	else:
		temperature = move_toward(temperature, 0.0, heat_rate * delta)
