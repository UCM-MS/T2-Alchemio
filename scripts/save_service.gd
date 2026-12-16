extends RefCounted
const Catalog = preload("res://scripts/catalog.gd")
const RobotAbilities = preload("res://scripts/robot_abilities.gd")
const Inventory = preload("res://scripts/inventory.gd")
const VERSION := 5
const REMOVED_SUBSTANCES := ["nitrogen", "ammonia"]
const MAX_PORTIONS := 1000000000
var path := "user://progress.json"
var write_blocked := false
var entry_stage := ""
var field_position := Vector2.INF

func snapshot(inventory: RefCounted, research: RefCounted) -> Dictionary:
	var totals: Dictionary = inventory.stock.duplicate(true)
	for container in [inventory.sample, inventory.outlets]:
		for id in container:
			totals[id] += container[id]
	var data := {
		"version": VERSION,
		"inventory": totals,
		"measurements": inventory.measurements.duplicate(true),
		"expected_products": inventory.expected_products.duplicate(),
		"robot_module": inventory.robot_module,
		"robot_weapon": inventory.robot_weapon,
		"water_rifle_unlocked": inventory.water_rifle_unlocked,
		"water_quest_started": inventory.water_quest_started,
		"cart_quest_started": inventory.cart_quest_started,
		"cart_delivery": inventory.cart_delivery.duplicate(),
		"researched": research.researched.keys(),
		"completed_experiments": research.completed_experiments.keys(),
		"legacy_carbon_unlocked": research.legacy_carbon_unlocked,
	}
	if not entry_stage.is_empty():
		data["entry_stage"] = entry_stage
	if research.boss_wreck.is_finite():
		data["boss_wreck"] = [research.boss_wreck.x, research.boss_wreck.y]
	if field_position.is_finite():
		data["field_position"] = [field_position.x, field_position.y]
	return data

func validate(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var version: Variant = value.get("version")
	if not (version is int or version is float) or version < 1 or version > VERSION or version != floorf(float(version)):
		return {}
	if not value.get("inventory") is Dictionary or not value.get("researched") is Array:
		return {}
	var legacy: bool = version < 3
	var known: Dictionary = {}
	var catalog := Catalog.load_data()
	for substance in Catalog.stock_items(catalog):
		known[substance.id] = substance
	var totals: Dictionary = {}
	for id in known:
		totals[id] = 0
	for substance in catalog.substances:
		known[substance.id] = substance
	for id in value.inventory:
		var count: Variant = value.inventory[id]
		if not (count is int or count is float):
			return {}
		if not is_finite(float(count)) or count < 0 or count > MAX_PORTIONS or float(count) != floorf(float(count)):
			return {}
		if legacy and id in REMOVED_SUBSTANCES:
			continue
		if not totals.has(id):
			return {}
		totals[id] = int(count)
	var researched: Dictionary = {}
	var old_discoveries := {}
	for id in value.researched:
		if legacy and id in REMOVED_SUBSTANCES:
			old_discoveries[id] = true
			continue
		if not id is String or not known.has(id) or known[id].get("is_atom", false):
			return {}
		researched[id] = true
		old_discoveries[id] = true
	var completed := {}
	var legacy_carbon: bool = old_discoveries.size() >= 2 if legacy else value.get("legacy_carbon_unlocked", false) == true
	if not legacy:
		if not value.get("completed_experiments") is Array or not value.get("legacy_carbon_unlocked", false) is bool:
			return {}
		for id in value.completed_experiments:
			if id in ["balance_hydrogen_combustion", "balance_peroxide_uncatalyzed"]:
				continue
			if not id is String or not catalog.experiments.has(id) or catalog.experiments[id].products.is_empty():
				return {}
			completed[id] = true
	var available := Catalog.unlocked_elements(catalog.progression, completed, legacy_carbon)
	var boss_wreck := _read_position(value.get("boss_wreck"))
	if boss_wreck.is_finite() and "C" not in available:
		available.append("C")
	for id in completed:
		var required: String = catalog.experiments[id].get("requires_element", "")
		if not required.is_empty() and required not in available:
			return {}
	var saved_entry: Variant = value.get("entry_stage", "")
	var water_unlocked: bool = value.get("water_rifle_unlocked", false) == true
	var cart_started: bool = water_unlocked and value.get("cart_quest_started", false) == true
	var cart_delivery := {"H": 0, "O": 0, "water": 0}
	var recorded_cart: Variant = value.get("cart_delivery", {})
	if cart_started and recorded_cart is Dictionary:
		for id in Inventory.CART_QUOTA:
			var count: Variant = recorded_cart.get(id, 0)
			if (count is int or count is float) and is_finite(float(count)):
				cart_delivery[id] = int(clampf(float(count), 0.0, Inventory.CART_QUOTA[id]))
	var shop_offers: Dictionary = catalog.shop_offers if Inventory.cart_quota_met(cart_delivery) else {}
	# Measurements are copies, never additional stock. Older saves have no notebook.
	var measurements: Variant = value.get("measurements", [{}, {}])
	if not measurements is Array or measurements.size() != 2:
		return {}
	var notes := []
	for sample in [measurements[0], measurements[1], value.get("expected_products", {})]:
		if not sample is Dictionary:
			return {}
		var portions := {}
		for id in sample:
			var count: Variant = sample[id]
			if not totals.has(id) or not (count is int or count is float) or not is_finite(count) or count < 1 or count > MAX_PORTIONS or count != floorf(count):
				return {}
			if not Catalog.is_substance_available(known[id], available, shop_offers):
				return {}
			portions[id] = int(count)
		notes.append(portions)
	for id in known:
		if (totals.get(id, 0) > 0 or researched.has(id)) and not Catalog.is_substance_available(known[id], available, shop_offers):
			return {}
	var module: Variant = value.get("robot_module", "")
	if not module is String:
		return {}
	# Pre-garage saves used peroxide for Double Hook and already include it in stock.
	if version < 5 and module == "hydrogen_peroxide":
		module = ""
	if known.has(module) and known[module].get("hidden_discovery", false):
		module = ""
	if not module.is_empty():
		if not RobotAbilities.MODULES.has(module):
			return {}
		if not researched.has(module):
			module = ""
	# Legacy saves stored the vacuum's built-in intake as "atom_rifle".
	var weapon := Inventory.WATER_RIFLE if water_unlocked and value.get("robot_weapon") == Inventory.WATER_RIFLE else ""
	return {
		"inventory": totals,
		"measurements": [notes[0], notes[1]],
		"expected_products": notes[2],
		"robot_module": module,
		"robot_weapon": weapon,
		"water_rifle_unlocked": water_unlocked,
		"boss_wreck": boss_wreck,
		"water_quest_started": water_unlocked or value.get("water_quest_started", false) == true,
		"cart_quest_started": cart_started,
		"cart_delivery": cart_delivery,
		"researched": researched,
		"available_elements": available,
		"completed_experiments": completed,
		"legacy_carbon_unlocked": legacy_carbon,
		"field_position": _read_position(value.get("field_position")),
		"entry_stage": saved_entry if saved_entry in ["tutorial", "collection"] else "",
	}

func _read_position(value: Variant) -> Vector2:
	if not value is Array or value.size() != 2:
		return Vector2.INF
	for coordinate in value:
		if not (coordinate is float or coordinate is int) or not is_finite(float(coordinate)):
			return Vector2.INF
	return Vector2(value[0], value[1])

func _read(file_path: String) -> Variant:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null or file.get_length() > 1048576:
		return null
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return null
	return parser.data

func load_progress() -> Dictionary:
	if not FileAccess.file_exists(path):
		if not FileAccess.file_exists(path + ".bak"):
			return {"status": "missing"}
	else:
		var raw: Variant = _read(path)
		var data := validate(raw)
		if not data.is_empty():
			return {"status": "loaded", "data": data}
		# Never downgrade or overwrite a save created by a future game version.
		if raw is Dictionary and (raw.get("version") is int or raw.get("version") is float) and raw.version > VERSION:
			write_blocked = true
			return {"status": "invalid"}
	var backup := validate(_read(path + ".bak"))
	if not backup.is_empty():
		# Preserve the valid backup while replacing a damaged primary on next write.
		return {"status": "recovered", "data": backup}
	write_blocked = true
	return {"status": "invalid"}

func save_progress(inventory: RefCounted, research: RefCounted, rotate_backup := true) -> bool:
	if write_blocked:
		return false
	var data := snapshot(inventory, research)
	if validate(data).is_empty():
		return false
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return false
	if rotate_backup and FileAccess.file_exists(path) and not validate(_read(path)).is_empty():
		if DirAccess.copy_absolute(path, path + ".bak") != OK:
			return false
	return DirAccess.rename_absolute(temporary, path) == OK

func reset_progress(inventory: RefCounted, research: RefCounted) -> bool:
	# Save a valid empty checkpoint before changing the live game.
	var old_blocked := write_blocked
	write_blocked = false
	var backup := FileAccess.open(path + ".bak", FileAccess.WRITE)
	if backup == null:
		write_blocked = old_blocked
		return false
	backup.store_string(JSON.stringify(snapshot(inventory, research)))
	backup.flush()
	var error := backup.get_error()
	backup.close()
	if error != OK or not save_progress(inventory, research, false):
		write_blocked = old_blocked
		return false
	return true
