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
