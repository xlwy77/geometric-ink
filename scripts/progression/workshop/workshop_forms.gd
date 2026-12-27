class_name WorkshopForms
extends RefCounted

# Append new entries to keep the existing form numbers stable.
enum Form { EMPTY, STICK, LONG_STICK, BEND, TIP_TRIANGLE, WIDE_TRIANGLE, FALLBACK_WHIP, FALLBACK_HAMMER, HAMMER, STAR, FISH, EYE, MORNING_STAR, UMBRELLA, BLADE, FORK, CANE, LIGHTNING, BOMB, BOW, ANCHOR, BRANCH, SQUARE, RECTANGLE, HEXAGON, OCTAGON, TUNING, SHEARS, HARPOON, FAN, STAIR, RAKE, SNARE, SPINDLE, SAW, ROTOR, SPUR, KITE, ENVELOPE, WINDOW, GEM, HOURGLASS, LANTERN, CROWN, SAIL, BANNER, PEAK, TWIN, RING, ARC_BLADE, ECLIPSE, ROLLERS, SIGHT, SUN, MOON, WAVE, BELL, PLANET, WAND, INKHOUSE }
enum Shape { NONE, LINE, BEND, TRIANGLE, SQUARE, RECTANGLE, PENTAGON, STAR, HAMMER, FISH, EYE, MORNING_STAR, UMBRELLA, BLADE, FORK, CANE, LIGHTNING, BOMB, BOW, ANCHOR, BRANCH, HEXAGON, OCTAGON, TUNING, SHEARS, HARPOON, FAN, STAIR, RAKE, SNARE, SPINDLE, SAW, ROTOR, SPUR, KITE, ENVELOPE, WINDOW, GEM, HOURGLASS, LANTERN, CROWN, SAIL, BANNER, PEAK, TWIN, RING, ARC_BLADE, ECLIPSE, ROLLERS, SIGHT, SUN, MOON, WAVE, BELL, PLANET, WAND }

## Metadata connecting a recognized shape to its combat profile in workshop/slice.json.
## A profile without a named topology is a fallback. The extended stick inherits the stick's combat values.
const PROFILES: Dictionary[String, Dictionary] = {
	"STICK": {"shape_id": &"shape.line", "topology": Shape.LINE, "mode": "sweep", "action": "swing"},
	"LONG_STICK": {"shape_id": &"shape.line", "variant_id": &"variant.line_extended", "topology": Shape.LINE},
	"BEND": {"shape_id": &"shape.bend", "topology": Shape.BEND, "mode": "boomerang", "action": "throw"},
	"TIP_TRIANGLE": {"shape_id": &"shape.triangle", "variant_id": &"variant.triangle_tip", "topology": Shape.TRIANGLE, "mode": "projectiles", "action": "tip_cast"},
	"WIDE_TRIANGLE": {"shape_id": &"shape.triangle", "variant_id": &"variant.triangle_wide", "topology": Shape.TRIANGLE, "mode": "projectiles", "action": "wide_cast"},
	"FALLBACK_WHIP": {"shape_id": &"shape.fallback_whip", "mode": "sweep", "action": "whip"},
	"FALLBACK_HAMMER": {"shape_id": &"shape.fallback_hammer", "mode": "hammer", "action": "slam"},
	"HAMMER": {"shape_id": &"shape.hammer", "topology": Shape.HAMMER, "mode": "hammer", "action": "hammer_slam"},
	"STAR": {"shape_id": &"shape.star", "topology": Shape.STAR, "mode": "projectiles", "action": "tip_cast"},
	"FISH": {"shape_id": &"shape.fish", "topology": Shape.FISH, "mode": "projectiles", "action": "wide_cast"},
	"EYE": {"shape_id": &"shape.eye", "topology": Shape.EYE, "mode": "pulse", "action": "tip_cast"},
	"MORNING_STAR": {"shape_id": &"shape.morning_star", "topology": Shape.MORNING_STAR, "mode": "drift", "action": "throw"},
	"UMBRELLA": {"shape_id": &"shape.umbrella", "topology": Shape.UMBRELLA, "mode": "canopy", "action": "open"},
	"BLADE": {"shape_id": &"shape.blade", "topology": Shape.BLADE, "mode": "cleave", "action": "chop"},
	"FORK": {"shape_id": &"shape.fork", "topology": Shape.FORK, "mode": "thrust", "action": "thrust"},
	"CANE": {"shape_id": &"shape.cane", "topology": Shape.CANE, "mode": "cane", "action": "inscribe"},
	"LIGHTNING": {"shape_id": &"shape.lightning", "topology": Shape.LIGHTNING, "mode": "projectiles", "action": "tip_cast"},
	"BOMB": {"shape_id": &"shape.bomb", "topology": Shape.BOMB, "mode": "lob", "action": "throw"},
	"BOW": {"shape_id": &"shape.bow", "topology": Shape.BOW, "mode": "projectiles", "action": "tip_cast"},
	"ANCHOR": {"shape_id": &"shape.anchor", "topology": Shape.ANCHOR, "mode": "boomerang", "action": "throw"},
	"BRANCH": {"shape_id": &"shape.branch", "topology": Shape.BRANCH, "mode": "projectiles", "action": "tip_cast"},
	"SQUARE": {"shape_id": &"shape.square", "topology": Shape.SQUARE, "mode": "polygon", "action": "tip_cast"},
	"RECTANGLE": {"shape_id": &"shape.rectangle", "topology": Shape.RECTANGLE, "mode": "polygon", "action": "tip_cast"},
	"HEXAGON": {"shape_id": &"shape.hexagon", "topology": Shape.HEXAGON, "mode": "polygon", "action": "tip_cast"},
	"OCTAGON": {"shape_id": &"shape.octagon", "topology": Shape.OCTAGON, "mode": "polygon", "action": "tip_cast"},
	"TUNING": {"shape_id": &"shape.tuning", "topology": Shape.TUNING, "mode": "trace", "action": "tip_cast"},
	"SHEARS": {"shape_id": &"shape.shears", "topology": Shape.SHEARS, "mode": "trace", "action": "tip_cast"},
	"HARPOON": {"shape_id": &"shape.harpoon", "topology": Shape.HARPOON, "mode": "trace", "action": "tip_cast"},
	"FAN": {"shape_id": &"shape.fan", "topology": Shape.FAN, "mode": "trace", "action": "tip_cast"},
	"STAIR": {"shape_id": &"shape.stair", "topology": Shape.STAIR, "mode": "trace", "action": "tip_cast"},
	"RAKE": {"shape_id": &"shape.rake", "topology": Shape.RAKE, "mode": "trace", "action": "tip_cast"},
	"SNARE": {"shape_id": &"shape.snare", "topology": Shape.SNARE, "mode": "trace", "action": "tip_cast"},
	"SPINDLE": {"shape_id": &"shape.spindle", "topology": Shape.SPINDLE, "mode": "trace", "action": "tip_cast"},
	"SAW": {"shape_id": &"shape.saw", "topology": Shape.SAW, "mode": "trace", "action": "tip_cast"},
	"ROTOR": {"shape_id": &"shape.rotor", "topology": Shape.ROTOR, "mode": "trace", "action": "tip_cast"},
	"SPUR": {"shape_id": &"shape.spur", "topology": Shape.SPUR, "mode": "trace", "action": "tip_cast"},
	"KITE": {"shape_id": &"shape.kite", "topology": Shape.KITE, "mode": "trace", "action": "tip_cast"},
	"ENVELOPE": {"shape_id": &"shape.envelope", "topology": Shape.ENVELOPE, "mode": "trace", "action": "tip_cast"},
	"WINDOW": {"shape_id": &"shape.window", "topology": Shape.WINDOW, "mode": "trace", "action": "tip_cast"},
	"GEM": {"shape_id": &"shape.gem", "topology": Shape.GEM, "mode": "trace", "action": "tip_cast"},
	"HOURGLASS": {"shape_id": &"shape.hourglass", "topology": Shape.HOURGLASS, "mode": "trace", "action": "tip_cast"},
	"LANTERN": {"shape_id": &"shape.lantern", "topology": Shape.LANTERN, "mode": "trace", "action": "tip_cast"},
	"CROWN": {"shape_id": &"shape.crown", "topology": Shape.CROWN, "mode": "trace", "action": "tip_cast"},
	"SAIL": {"shape_id": &"shape.sail", "topology": Shape.SAIL, "mode": "trace", "action": "tip_cast"},
	"BANNER": {"shape_id": &"shape.banner", "topology": Shape.BANNER, "mode": "trace", "action": "tip_cast"},
	"PEAK": {"shape_id": &"shape.peak", "topology": Shape.PEAK, "mode": "trace", "action": "tip_cast"},
	"TWIN": {"shape_id": &"shape.twin", "topology": Shape.TWIN, "mode": "trace", "action": "tip_cast"},
	"RING": {"shape_id": &"shape.ring", "topology": Shape.RING, "mode": "trace", "action": "tip_cast"},
	"ARC_BLADE": {"shape_id": &"shape.arc_blade", "topology": Shape.ARC_BLADE, "mode": "trace", "action": "tip_cast"},
	"ECLIPSE": {"shape_id": &"shape.eclipse", "topology": Shape.ECLIPSE, "mode": "trace", "action": "tip_cast"},
	"ROLLERS": {"shape_id": &"shape.rollers", "topology": Shape.ROLLERS, "mode": "trace", "action": "tip_cast"},
	"SIGHT": {"shape_id": &"shape.sight", "topology": Shape.SIGHT, "mode": "trace", "action": "tip_cast"},
	"SUN": {"shape_id": &"shape.sun", "topology": Shape.SUN, "mode": "trace", "action": "tip_cast"},
	"MOON": {"shape_id": &"shape.moon", "topology": Shape.MOON, "mode": "trace", "action": "tip_cast"},
	"WAVE": {"shape_id": &"shape.wave", "topology": Shape.WAVE, "mode": "trace", "action": "tip_cast"},
	"BELL": {"shape_id": &"shape.bell", "topology": Shape.BELL, "mode": "trace", "action": "tip_cast"},
	"PLANET": {"shape_id": &"shape.planet", "topology": Shape.PLANET, "mode": "trace", "action": "tip_cast"},
	"WAND": {"shape_id": &"shape.wand", "topology": Shape.WAND, "mode": "trace", "action": "tip_cast"},
}

const LEGACY_SHAPE_IDS: Dictionary[StringName, StringName] = {
	&"stick": &"shape.line", &"triangle": &"shape.triangle", &"square": &"shape.square", &"octagon": &"shape.octagon",
}


static func named_form(shape_id: StringName, variant_id: StringName) -> int:
	for name: String in PROFILES:
		var profile: Dictionary = PROFILES[name]
		if profile.has("topology") and profile.shape_id == shape_id and profile.get("variant_id", &"") == variant_id:
			return Form[name]
	return Form.EMPTY


static func canonical_shape_id(id: StringName) -> StringName:
	return LEGACY_SHAPE_IDS.get(id, id)
