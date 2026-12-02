extends RefCounted
## Chemical graph only; collection attachments and screen positions never enter it.
const Catalog = preload("res://scripts/catalog.gd")
const TutorialContent = preload("res://scripts/tutorial_content.gd")
const VALENCE_LIMITS := {"H": 1, "O": 2, "N": 3, "C": 4}
var atoms: Dictionary = {}
var bonds: Dictionary = {}
# Packed entries keep their original atom IDs and internal bonds for a return trip.
var packed_items: Dictionary = {}
var finalized := false
var templates: Array = []
var tutorial_mode := false

func _init() -> void:
	configure_elements(["H", "O"])

func configure_elements(elements: Array) -> void:
	tutorial_mode = false
	templates.clear()
	for substance in Catalog.load_data()["substances"]:
		var available: bool = substance.get("assembly", true)
		for symbol in substance.atoms:
			if symbol not in elements:
				available = false
		if available:
			templates.append(substance)

func configure_tutorial() -> void:
	configure_elements(["O"])
	# The third atom is used to demonstrate overfilling in this exercise.
	templates = templates.filter(func(substance): return substance.id == TutorialContent.OXYGEN_ID)
	tutorial_mode = true

func add_atoms(records: Array[Dictionary]) -> void:
	if finalized:
		return
	var reserved := {}
	for item in packed_items.values():
		reserved.merge(item.atoms)
	for record in records:
		var id := int(record["id"])
		if not atoms.has(id) and not reserved.has(id):
			atoms[id] = record.duplicate(true)

func edge_key(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]

func set_bond(a: int, b: int, order: int) -> bool:
	if finalized or a == b or not atoms.has(a) or not atoms.has(b) or order not in [1, 2, 3]:
		return false
	var key := edge_key(a, b)
	bonds[key] = {"a": mini(a, b), "b": maxi(a, b), "order": order}
	return true

func invalid_bonds(matches: Variant = null) -> Dictionary:
	var totals: Dictionary = {}
	for bond in bonds.values():
		for id in [bond.a, bond.b]:
			totals[id] = int(totals.get(id, 0)) + int(bond.order)
	var invalid: Dictionary = {}
	var charged_atoms := {}
	for group in (recognize() if matches == null else matches):
		charged_atoms.merge(group.formal_charges)
	for key in bonds:
		var bond: Dictionary = bonds[key]
		for id in [bond.a, bond.b]:
			if not charged_atoms.has(id) and int(totals[id]) > int(VALENCE_LIMITS.get(atoms[id].element, 0)):
				invalid[key] = true
	return invalid

func remove_bond(key: String) -> bool:
	if finalized:
		return false
	return bonds.erase(key)

func order_between(a: int, b: int) -> int:
	return int(bonds.get(edge_key(a, b), {}).get("order", 0))

func bond_order_total(atom_id: int) -> int:
	var total := 0
	for bond in bonds.values():
		if bond.a == atom_id or bond.b == atom_id:
			total += int(bond.order)
	return total

func components() -> Array:
	var groups: Array = []
	var visited: Dictionary = {}
	for id in atoms:
		if visited.has(id):
			continue
		var group: Array = []
		var pending: Array = [id]
		visited[id] = true
		while not pending.is_empty():
			var current: int = pending.pop_back()
			group.append(current)
			for bond in bonds.values():
				var neighbor := -1
				if bond.a == current:
					neighbor = bond.b
				elif bond.b == current:
					neighbor = bond.a
				if neighbor >= 0 and not visited.has(neighbor):
					visited[neighbor] = true
					pending.append(neighbor)
		groups.append(group)
	return groups

func recognize() -> Array:
	var result: Array = []
	for group in components():
		var match_data: Dictionary = {}
		var charges: Dictionary = {}
		for template in templates:
			if group.size() == template["atoms"].size() and _match(group, template, [], charges):
				match_data = template
				break
		result.append({"atom_ids": group, "substance": match_data, "formal_charges": charges})
	return result

func _match(group: Array, template: Dictionary, mapping: Array, charges: Dictionary) -> bool:
	# Compare every edge, including absent edges, to distinguish structural isomers.
	var index := mapping.size()
	if index == group.size():
		var formal: Array = template.get("formal_charges", [])
		for i in formal.size():
			if int(formal[i]) != 0:
				charges[mapping[i]] = int(formal[i])
		return true
	for id in group:
		if id in mapping or atoms[id]["element"] != template["atoms"][index]:
			continue
		var compatible := true
		for previous in index:
			var expected := 0
			for bond in template["bonds"]:
				if (bond[0] == previous and bond[1] == index) or (bond[1] == previous and bond[0] == index):
					expected = int(bond[2])
			if order_between(id, mapping[previous]) != expected:
				compatible = false
				break
		if compatible:
			var next := mapping.duplicate()
			next.append(id)
			if _match(group, template, next, charges):
				return true
	return false

func preview() -> Dictionary:
	var products: Dictionary = {}
	var discarded: Array[Dictionary] = []
	var used: Array[int] = []
	for group in recognize():
		if group.substance.is_empty():
			for id in group.atom_ids:
				discarded.append(atoms[id].duplicate(true))
		elif not group.substance.get("transient", false):
			var id: String = group.substance["id"]
			products[id] = int(products.get(id, 0)) + 1
			for atom_id in group.atom_ids:
				used.append(atom_id)
	return {"products": products, "discarded_atoms": discarded, "used_atom_ids": used}

func transfer_item(id: int) -> Dictionary:
	if finalized or not atoms.has(id):
		return {}
	var members := [id]
	var stock_id: String = atoms[id].element
	var formula := stock_id
	for group in recognize():
		if id in group.atom_ids:
			members = group.atom_ids
			if not group.substance.is_empty():
				stock_id = "" if group.substance.get("transient", false) else group.substance.id
				formula = group.substance.display_formula
			elif members.size() > 1:
				stock_id = ""
				formula = "Nerozpoznaná zostava"
			break
	var records := {}
	var edges := {}
	for member in members:
		records[member] = atoms[member]
	for key in bonds:
		var bond: Dictionary = bonds[key]
		if records.has(bond.a) and records.has(bond.b):
			edges[key] = bond
	return {"stock_id": stock_id, "formula": formula, "atoms": records, "bonds": edges}

func pack_atom(id: int) -> bool:
	var item := transfer_item(id)
	if item.is_empty() or item.stock_id.is_empty():
		return false
	if tutorial_mode and item.stock_id != TutorialContent.OXYGEN_ID:
		return false
	for member in item.atoms:
		atoms.erase(member)
	for key in bonds.keys():
		var bond: Dictionary = bonds[key]
		if item.atoms.has(bond.a) or item.atoms.has(bond.b):
			bonds.erase(key)
	packed_items[id] = item
	return true

func unpack(id: int) -> bool:
	if finalized or not packed_items.has(id):
		return false
	var item: Dictionary = packed_items[id]
	atoms.merge(item.atoms)
	bonds.merge(item.bonds)
	packed_items.erase(id)
	return true

func finalize() -> Dictionary:
	if finalized:
		return {}
	var products := {}
	var used: Array[int] = []
	for item in packed_items.values():
		products[item.stock_id] = products.get(item.stock_id, 0) + 1
		used.append_array(item.atoms.keys())
	var discarded := atoms.values().duplicate(true)
	finalized = true
	atoms.clear()
	bonds.clear()
	packed_items.clear()
	return {"products": products, "discarded_atoms": discarded, "used_atom_ids": used}
