class_name WorkshopCombatLoader
extends RefCounted

const MODES: Dictionary[String, WorkshopSliceConfig.Mode] = {
	"polygon": WorkshopSliceConfig.Mode.POLYGON,
	"trace": WorkshopSliceConfig.Mode.TRACE,
	"canopy": WorkshopSliceConfig.Mode.CANOPY,
	"cleave": WorkshopSliceConfig.Mode.CLEAVE,
	"pulse": WorkshopSliceConfig.Mode.PULSE,
	"drift": WorkshopSliceConfig.Mode.DRIFT,
	"thrust": WorkshopSliceConfig.Mode.THRUST,
	"cane": WorkshopSliceConfig.Mode.CANE,
	"lob": WorkshopSliceConfig.Mode.LOB,
	"sweep": WorkshopSliceConfig.Mode.SWEEP, "split_sweep": WorkshopSliceConfig.Mode.SPLIT_SWEEP,
	"projectiles": WorkshopSliceConfig.Mode.PROJECTILES, "hammer": WorkshopSliceConfig.Mode.HAMMER,
	"boomerang": WorkshopSliceConfig.Mode.BOOMERANG,
}
const ACTIONS: Dictionary[String, WorkshopSliceConfig.Action] = {
	"open": WorkshopSliceConfig.Action.OPEN,
	"chop": WorkshopSliceConfig.Action.CHOP,
	"inscribe": WorkshopSliceConfig.Action.INSCRIBE,
	"swing": WorkshopSliceConfig.Action.SWING, "cross": WorkshopSliceConfig.Action.CROSS,
	"whip": WorkshopSliceConfig.Action.WHIP, "tip_cast": WorkshopSliceConfig.Action.TIP_CAST,
	"wide_cast": WorkshopSliceConfig.Action.WIDE_CAST, "slam": WorkshopSliceConfig.Action.SLAM,
	"throw": WorkshopSliceConfig.Action.THROW,
	"hammer_slam": WorkshopSliceConfig.Action.HAMMER_SLAM, "thrust": WorkshopSliceConfig.Action.THRUST,
}


static func parse(check: ConfigCheck, value: Variant, form_name: String) -> WorkshopSliceConfig.CombatProfile:
	var row: Dictionary = check.object(value)
	var result: WorkshopSliceConfig.CombatProfile = WorkshopSliceConfig.CombatProfile.new()
	var fields: Array = ["title", "summary", "color"]
	if form_name == "LONG_STICK":
		# This name describes a span bracket, not a second balance profile.
		check.keys(row, fields)
		_label(check, row, result)
		return result
	var profile: Dictionary = WorkshopForms.PROFILES[form_name]
	var mode_id: String = check.child("mode").text(row.get("mode"), [profile.mode])
	fields += ["mode", "damage", "cooldown_s", "knockback_px_s", "motion"]
	var handled_hammer: bool = profile.action == "hammer_slam"
	if handled_hammer:
		fields.append("radius_px_per_sqrt_area")
	else:
		fields.append("size_curve")
		if profile.mode not in ["sweep", "thrust", "canopy", "cleave"]:
			fields.append("reach_px")
	match mode_id:
		"sweep": fields += ["arc_deg", "sweep_s"]
		"pulse": fields.append("arc_deg")
		"polygon": fields.append("guard_s")
		"trace": fields.append("duration_s")
		"canopy": fields += ["arc_deg", "guard_s"]
		"cane": fields += ["slow_s", "pulse_gap_s"]
		"thrust": fields += ["sweep_s", "extension_grids"]
		"drift", "lob": fields.append("shot_speed_px_s")
		"boomerang":
			fields.append("flight")
			if form_name == "BEND":
				fields.append("comparison_sweep")
		"projectiles": fields += ["shot_speed_px_s", "penetration", "shot_count", "spread_deg"]
		"hammer":
			if not handled_hammer:
				fields.append("impact_offset_px")
	if form_name == "STAR":
		fields.append("side_damage")
	check.keys(row, fields)
	_label(check, row, result)
	result.mode = MODES.get(mode_id, WorkshopSliceConfig.Mode.SWEEP)
	result.damage = check.child("damage").number(row.get("damage"), 0.000001)
	result.cooldown = check.child("cooldown_s").number(row.get("cooldown_s"), 0.1)
	result.knockback = check.child("knockback_px_s").number(row.get("knockback_px_s"), 0.0)
	if handled_hammer:
		result.radius_px_per_sqrt_area = check.child("radius_px_per_sqrt_area").number(row.get("radius_px_per_sqrt_area"), 0.000001)
		result.min_cooldown = result.cooldown
	else:
		if profile.mode not in ["sweep", "thrust", "canopy", "cleave"]:
			result.reach = check.child("reach_px").number(row.get("reach_px"), 0.000001)
		_size_curve(check.child("size_curve"), row.get("size_curve"), result)
	_motion(check.child("motion"), row.get("motion"), result, profile.action)
	match mode_id:
		"drift", "lob":
			result.speed = check.child("shot_speed_px_s").number(row.get("shot_speed_px_s"), 1.0)
		"cane":
			result.slow_time = check.child("slow_s").number(row.get("slow_s"), 0.01)
			result.delay_s = check.child("pulse_gap_s").number(row.get("pulse_gap_s"), 0.01)
		"thrust":
			result.extension_grids = check.child("extension_grids").number(row.get("extension_grids"), 0.01)
			result.sweep_time = check.child("sweep_s").number(row.get("sweep_s"), 1.0 / 60.0)
		"trace":
			result.duration = check.child("duration_s").number(row.get("duration_s"), 0.05, result.cooldown)
		"polygon":
			result.guard_time = check.child("guard_s").number(row.get("guard_s"), 0.01)
		"pulse", "canopy":
			if mode_id == "canopy":
				result.guard_time = check.child("guard_s").number(row.get("guard_s"), 0.01)
			result.arc_deg = check.child("arc_deg").number(row.get("arc_deg"), 1.0, 360.0)
		"sweep":
			result.arc_deg = check.child("arc_deg").number(row.get("arc_deg"), 0.000001, 360.0)
			result.sweep_time = check.child("sweep_s").number(row.get("sweep_s"), 1.0 / 60.0)
		"boomerang":
			_flight(check.child("flight"), row.get("flight"), result)
			if form_name == "BEND":
				_comparison(check.child("comparison_sweep"), row.get("comparison_sweep"), result)
		"projectiles":
			result.speed = check.child("shot_speed_px_s").number(row.get("shot_speed_px_s"), 0.000001)
			if form_name == "BOW":
				result.penetration = check.child("penetration").integer(row.get("penetration"), -1, -1)
			else:
				result.penetration = check.child("penetration").integer(row.get("penetration"), 1)
			result.shot_count = check.child("shot_count").integer(row.get("shot_count"), 1, 9)
			var radial := form_name in ["STAR", "BRANCH"]
			if form_name == "STAR":
				result.side_damage = check.child("side_damage").number(row.get("side_damage"), 0.000001, result.damage)
			result.spread_deg = check.child("spread_deg").number(row.get("spread_deg"), 0.0, 360.0 if radial else 180.0)
			if form_name == "BRANCH" and (result.shot_count != 3 or result.spread_deg != 360.0):
				check.error("shot_count", "branch needs three evenly spaced rays")
			if form_name == "STAR" and (result.shot_count != 5 or result.spread_deg != 360.0 or result.penetration != 2):
				check.error("shot_count", "star needs five radial shots with one penetration each")
			if (result.shot_count == 1) != is_zero_approx(result.spread_deg):
				check.error("spread_deg", "one projectile needs zero spread and multiple projectiles need positive spread")
		"hammer":
			if not handled_hammer:
				result.impact_offset = check.child("impact_offset_px").number(row.get("impact_offset_px"), 0.000001, 64.0)
	var delay := result.guard_time if mode_id in ["canopy", "polygon"] else result.delay_s
	if result.windup + result.downswing + delay + result.sweep_time + result.recovery > result.min_cooldown:
		check.error("motion", "windup, active sweep, comparison beat and recovery must fit in the shortest interval")
	return result


static func _flight(check: ConfigCheck, value: Variant, result: WorkshopSliceConfig.CombatProfile) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["out_speed_px_s", "return_speed_px_s", "bend_px"])
	result.speed = check.child("out_speed_px_s").number(row.get("out_speed_px_s"), 1.0)
	result.return_speed = check.child("return_speed_px_s").number(row.get("return_speed_px_s"), InkPlayer.WALK_SPEED + 1.0)
	result.flight_bend = check.child("bend_px").number(row.get("bend_px"), 1.0, result.reach)


static func _comparison(check: ConfigCheck, value: Variant, result: WorkshopSliceConfig.CombatProfile) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["arc_deg", "offset_deg", "delay_s"])
	result.arc_deg = check.child("arc_deg").number(row.get("arc_deg"), 0.000001, 360.0)
	result.offset_deg = check.child("offset_deg").number(row.get("offset_deg"), 0.000001, 90.0)
	if result.offset_deg >= result.arc_deg * 0.5 or result.offset_deg + result.arc_deg * 0.5 > 180.0:
		check.error("offset_deg", "both comparison sweeps must overlap the aim axis and cover distinct wings")
	result.delay_s = check.child("delay_s").number(row.get("delay_s"), 0.000001)


static func _label(check: ConfigCheck, row: Dictionary, result: WorkshopSliceConfig.CombatProfile) -> void:
	result.title = check.child("title").text(row.get("title"))
	result.summary = check.child("summary").text(row.get("summary"))
	var html: String = check.child("color").text(row.get("color"))
	if not html.begins_with("#") or not Color.html_is_valid(html):
		check.error("color", "expected a hex color")
	else:
		result.color = Color.html(html)


static func _size_curve(check: ConfigCheck, value: Variant, result: WorkshopSliceConfig.CombatProfile) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["base_span", "cooldown_per_grid", "min_cooldown_s", "max_cooldown_s"])
	result.base_span = check.child("base_span").number(row.get("base_span"), 1.0)
	result.cooldown_per_grid = check.child("cooldown_per_grid").number(row.get("cooldown_per_grid"), 0.0)
	result.min_cooldown = check.child("min_cooldown_s").number(row.get("min_cooldown_s"), 0.1, result.cooldown)
	result.max_cooldown = check.child("max_cooldown_s").number(row.get("max_cooldown_s"), result.cooldown)


static func _motion(check: ConfigCheck, value: Variant, result: WorkshopSliceConfig.CombatProfile, expected: String) -> void:
	var row: Dictionary = check.object(value)
	var fields: Array = ["action", "windup_s", "recovery_s"]
	if expected == "hammer_slam":
		fields.append("downswing_s")
		result.downswing = check.child("downswing_s").number(row.get("downswing_s"), 1.0 / 60.0)
	check.keys(row, fields)
	var key: String = check.child("action").text(row.get("action"), [expected])
	result.action = ACTIONS.get(key, WorkshopSliceConfig.Action.SWING)
	result.windup = check.child("windup_s").number(row.get("windup_s"), 1.0 / 60.0)
	result.recovery = check.child("recovery_s").number(row.get("recovery_s"), 1.0 / 60.0)
