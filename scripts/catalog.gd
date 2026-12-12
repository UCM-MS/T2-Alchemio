class_name AlphaCatalog
extends RefCounted
## Static alpha content. Does not hold inventory or research progress.

const PATH := "res://data/catalog.json"

static func load_data() -> Dictionary:
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		push_error("Cannot open alpha catalog: %s" % FileAccess.get_open_error())
		return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		push_error("Catalog JSON error: %s" % parser.get_error_message())
		return {}
	if not parser.data is Dictionary:
		push_error("Catalog root must be a dictionary")
		return {}
	var catalog: Dictionary = parser.data
	# Reuse the chemistry, but record weighing separately from the original stage goals.
	for source_id in catalog.instruments.balance.models:
		var model: Dictionary = catalog.experiments[source_id].duplicate(true)
		model.apparatus = "balance"
		model.action = "weigh"
		model.duration = 3.0
		# Compare the sealed sample and the remaining portions against integer inventory counts.
		for amounts in [model.reactants, model.products]:
			for id in amounts:
				amounts[id] = int(amounts[id])
		catalog.experiments["balance_" + source_id] = model
	for oxygen_count in range(3, int(catalog.collection.capacity) - 1):
		catalog.substances.append(_polyoxide(oxygen_count))
	return catalog

static func _polyoxide(oxygen_count: int) -> Dictionary:
	var atoms := PackedStringArray(["H"])
	for index in oxygen_count:
		atoms.append("O")
	atoms.append("H")
	var bonds: Array = []
	for index in range(atoms.size() - 1):
		bonds.append([index, index + 1, 1])
	var digits := "₀₁₂₃₄₅₆₇₈₉"
	var subscript := ""
	for digit in str(oxygen_count):
		subscript += digits[int(digit)]
	var formula := "H₂O" + subscript
	var name := "Polyoxid vodíka"
	var fact := "Poskladal si logický model reťazca s %d kyslíkmi. Pri dlhších reťazcoch je to herná hypotéza. Správne zapojený model sám osebe nedokazuje, že taká molekula v prírode existuje." % oxygen_count
	var source := ""
	match oxygen_count:
		3:
			name = "Trioxid divodíka"
			fact = "H₂O₃ vedci zachytili spektroskopicky aj v štúdiách pri nízkych teplotách. Je reaktívny a jeho životnosť závisí od prostredia."
			source = "https://pubs.acs.org/doi/10.1021/ja0556530"
		4:
			name = "Tetraoxid divodíka"
			fact = "Spektroskopické merania priniesli dôkazy o H₂O₄ v tuhom kondenzáte pri nízkej teplote. Ide o reaktívny polyoxid."
			source = "https://chemistry-europe.onlinelibrary.wiley.com/doi/10.1002/ejic.201100767"
		5:
			name = "Pentaoxid divodíka"
			fact = "H₂O₅ skúmali chemici teoretickými výpočtami. Správne poskladaný model ukazuje možnú stavbu, ktorej existenciu treba overovať meraním."
			source = "https://onlinelibrary.wiley.com/doi/10.1002/qua.24432"
	fact += "\n\nV hre prasknú väzby O–O. Atómy aj koncové väzby O–H ostanú na ploche a môžeš ich použiť ďalej."
	return {
		"id": "hydrogen_polyoxide_%d" % oxygen_count,
		"name": name, "formula": "H2O%d" % oxygen_count, "display_formula": formula,
		"atoms": Array(atoms), "bonds": bonds, "model": "–".join(atoms),
		"fact": fact, "source": source, "transient": true,
	}

# Single atoms with no substance model have their own stock ID (H versus H₂).
static func stock_items(catalog: Dictionary) -> Array:
	var items: Array = []
	var modeled := {}
	for substance in catalog.substances:
		if substance.get("transient", false):
			continue
		items.append(substance)
		if substance.atoms.size() == 1 and substance.get("assembly", true):
			modeled[substance.atoms[0]] = true
	for element in catalog.elements:
		if element.symbol not in modeled:
			items.append({"id": element.symbol, "name": element.name, "display_formula": element.symbol, "atoms": [element.symbol], "is_atom": true})
	for symbol in catalog.shop_offers:
		items.append({"id": symbol, "name": catalog.shop_offers[symbol].name, "display_formula": symbol, "atoms": [symbol], "is_atom": true})
	return items

static func is_substance_available(substance: Dictionary, elements: Array, shop_offers: Dictionary) -> bool:
	var uses_shop_materials: bool = not substance.get("assembly", true) or substance.get("is_atom", false)
	for symbol in substance.atoms:
		if symbol not in elements and not (uses_shop_materials and shop_offers.has(symbol)):
			return false
	return true

static func unlocked_elements(progression: Dictionary, completed: Dictionary, legacy_carbon := false) -> Array[String]:
	var result: Array[String] = []
	result.assign(progression.water.elements)
	var can_unlock_carbon := true
	for id in progression.water.required:
		if not completed.has(id):
			can_unlock_carbon = false
	if legacy_carbon or can_unlock_carbon:
		result.append_array(progression.carbon.elements)
	return result
