class_name WorkshopForms
extends RefCounted

## Metadata connecting a recognized shape to its combat profile in workshop/slice.json.
## A profile without a named topology is a fallback. The extended stick inherits the stick's combat values.
const PROFILES: Dictionary[String, Dictionary] = {
	"STICK": {"shape_id": &"shape.line", "topology": GridPatternRecognizer.Shape.LINE, "mode": "sweep", "action": "swing"},
	"LONG_STICK": {"shape_id": &"shape.line", "variant_id": &"variant.line_extended", "topology": GridPatternRecognizer.Shape.LINE},
	"BEND": {"shape_id": &"shape.bend", "topology": GridPatternRecognizer.Shape.BEND, "mode": "boomerang", "action": "throw"},
	"TIP_TRIANGLE": {"shape_id": &"shape.triangle", "variant_id": &"variant.triangle_tip", "topology": GridPatternRecognizer.Shape.TRIANGLE, "mode": "projectiles", "action": "tip_cast"},
	"WIDE_TRIANGLE": {"shape_id": &"shape.triangle", "variant_id": &"variant.triangle_wide", "topology": GridPatternRecognizer.Shape.TRIANGLE, "mode": "projectiles", "action": "wide_cast"},
	"FALLBACK_WHIP": {"shape_id": &"shape.fallback_whip", "mode": "sweep", "action": "whip"},
	"FALLBACK_HAMMER": {"shape_id": &"shape.fallback_hammer", "mode": "hammer", "action": "slam"},
	"HAMMER": {"shape_id": &"shape.hammer", "topology": GridPatternRecognizer.Shape.HAMMER, "mode": "hammer", "action": "hammer_slam"},
	"STAR": {"shape_id": &"shape.star", "topology": GridPatternRecognizer.Shape.STAR, "mode": "projectiles", "action": "tip_cast"},
	"FISH": {"shape_id": &"shape.fish", "topology": GridPatternRecognizer.Shape.FISH, "mode": "projectiles", "action": "wide_cast"},
	"EYE": {"shape_id": &"shape.eye", "topology": GridPatternRecognizer.Shape.EYE, "mode": "pulse", "action": "tip_cast"},
	"MORNING_STAR": {"shape_id": &"shape.morning_star", "topology": GridPatternRecognizer.Shape.MORNING_STAR, "mode": "drift", "action": "throw"},
	"UMBRELLA": {"shape_id": &"shape.umbrella", "topology": GridPatternRecognizer.Shape.UMBRELLA, "mode": "canopy", "action": "open"},
	"BLADE": {"shape_id": &"shape.blade", "topology": GridPatternRecognizer.Shape.BLADE, "mode": "cleave", "action": "chop"},
	"FORK": {"shape_id": &"shape.fork", "topology": GridPatternRecognizer.Shape.FORK, "mode": "thrust", "action": "thrust"},
	"CANE": {"shape_id": &"shape.cane", "topology": GridPatternRecognizer.Shape.CANE, "mode": "cane", "action": "inscribe"},
	"LIGHTNING": {"shape_id": &"shape.lightning", "topology": GridPatternRecognizer.Shape.LIGHTNING, "mode": "projectiles", "action": "tip_cast"},
	"BOMB": {"shape_id": &"shape.bomb", "topology": GridPatternRecognizer.Shape.BOMB, "mode": "lob", "action": "throw"},
	"BOW": {"shape_id": &"shape.bow", "topology": GridPatternRecognizer.Shape.BOW, "mode": "projectiles", "action": "tip_cast"},
	"ANCHOR": {"shape_id": &"shape.anchor", "topology": GridPatternRecognizer.Shape.ANCHOR, "mode": "boomerang", "action": "throw"},
}

const LEGACY_SHAPE_IDS: Dictionary[StringName, StringName] = {
	&"stick": &"shape.line", &"triangle": &"shape.triangle", &"square": &"shape.square", &"octagon": &"shape.octagon",
}


static func named_form(shape_id: StringName, variant_id: StringName) -> int:
	for name: String in PROFILES:
		var profile: Dictionary = PROFILES[name]
		if profile.has("topology") and profile.shape_id == shape_id and profile.get("variant_id", &"") == variant_id:
			return GridPatternRecognizer.Form[name]
	return GridPatternRecognizer.Form.EMPTY


static func canonical_shape_id(id: StringName) -> StringName:
	return LEGACY_SHAPE_IDS.get(id, id)
