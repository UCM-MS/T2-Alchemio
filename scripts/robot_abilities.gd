extends RefCounted

const COOLDOWN := 5.0
const HOOK_COOLDOWN := 2.5
const GARAGE_MODULES := ["hydrogen", "oxygen", "water", "hydrogen_peroxide"]
const MODULES := {
	"water": {"name": "Hák", "mode": "hook", "reach": 340.0, "width": 17.0, "description": "Pritiahne atóm, molekulu alebo gama časticu. K voľnému atómu sa potom priblíž nasávacím otvorom."},
	"oxygen": {"name": "Blink", "mode": "blink", "reach": 205.0, "description": "Okamžite presunie robota smerom ku kurzoru."},
	"hydrogen": {"name": "Vodná bublina", "mode": "bubble", "cooldown": 8.0, "description": "Vypustí samostatnú bublinu. Bublina pohltí jeden zásah gama častice a praskne."},
	"hydrogen_peroxide": {"name": "Odrazový impulz", "mode": "barrier", "radius": 250.0, "cooldown": 12.0, "description": "Rozpínajúca sa bariéra prudko odhodí atómy a gama častice smerom od robota."},
	"carbon_dioxide": {"name": "Široký impulz", "mode": "pulse", "radius": 300.0, "turn": PI, "speed": 1.0, "description": "Obráti smer atómov a gama častíc vo väčšom okruhu."},
	"carbon_monoxide": {"name": "Ďaleký hák", "mode": "hook", "reach": 475.0, "width": 13.0, "description": "Užšia ruka s dlhším dosahom pritiahne atóm, molekulu alebo gama časticu. K voľnému atómu sa potom priblíž nasávacím otvorom."},
}

static func cooldown_for(ability: Dictionary) -> float:
	return ability.get("cooldown", HOOK_COOLDOWN if ability.get("mode") == "hook" else COOLDOWN)
