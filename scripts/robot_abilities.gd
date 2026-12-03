extends RefCounted

const COOLDOWN := 5.0
const HOOK_COOLDOWN := 2.5
const MODULES := {
	"hydrogen": {"name": "Hák", "mode": "hook", "reach": 340.0, "width": 17.0, "description": "Pritiahne jeden atóm alebo gama časticu. K pritiahnutému atómu sa priblíž nasávacím otvorom."},
	"oxygen": {"name": "Blink", "mode": "blink", "reach": 205.0, "description": "Okamžite presunie robota smerom ku kurzoru."},
	"water": {"name": "Vodná bublina", "mode": "water_projectile", "cooldown": 8.0, "description": "Z vrecka spotrebuje 2 H a 1 O a vystrelí H₂O v bubline. Bublina pohltí jeden zásah. Ak molekula zostane nepoškodená, obal sa po 5 sekundách obnoví."},
	"hydrogen_peroxide": {"name": "Odrazový impulz", "mode": "barrier", "radius": 250.0, "cooldown": 12.0, "description": "Rozpínajúca sa bariéra prudko odhodí atómy a gama častice smerom od robota."},
	"carbon_dioxide": {"name": "Široký impulz", "mode": "pulse", "radius": 300.0, "turn": PI, "speed": 1.0, "description": "Obráti smer atómov a gama častíc vo väčšom okruhu."},
	"carbon_monoxide": {"name": "Ďaleký hák", "mode": "hook", "reach": 475.0, "width": 13.0, "description": "Užšia ruka s dlhším dosahom pritiahne jeden atóm alebo gama časticu. K pritiahnutému atómu sa priblíž nasávacím otvorom."},
	"methane": {"name": "Zrýchlenie", "mode": "boost", "duration": 1.5, "suction": 1.0, "description": "Na 1,5 sekundy zdvojnásobí rýchlosť robota."},
	"methanol": {"name": "Nasávacie zrýchlenie", "mode": "boost", "duration": 1.0, "suction": 1.65, "description": "Na sekundu zdvojnásobí rýchlosť a posilní nasávanie."},
	"ethanol": {"name": "Ochranný blink", "mode": "blink", "reach": 155.0, "shield": 0.85, "description": "Presunie robota a na chvíľu ochráni vrecko pred zásahom."},
	"formic_acid": {"name": "Vírový impulz", "mode": "pulse", "radius": 230.0, "turn": PI / 2.0, "speed": 1.0, "description": "Odkloní dráhu blízkych atómov a gama častíc o 90 stupňov."},
	"acetic_acid": {"name": "Brzdiaci impulz", "mode": "pulse", "radius": 245.0, "turn": PI, "speed": 0.55, "description": "Obráti smer atómov a gama častíc a spomalí ich."},
}

static func cooldown_for(ability: Dictionary) -> float:
	return ability.get("cooldown", HOOK_COOLDOWN if ability.get("mode") == "hook" else COOLDOWN)
