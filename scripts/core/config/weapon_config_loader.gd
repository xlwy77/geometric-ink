class_name WeaponConfigLoader
extends RefCounted

const DAMAGE_KINDS: Array[String] = ["direct", "area", "contact"]
const KINDS: Dictionary[String, WeaponRecipe.Kind] = {
	"weapon.sweep_arc": WeaponRecipe.Kind.STICK,
	"weapon.fire_projectile": WeaponRecipe.Kind.RIFLE,
	"weapon.orbit_shield": WeaponRecipe.Kind.SHIELD,
	"weapon.place_field": WeaponRecipe.Kind.RUNE,
}


static func parse(row: Dictionary, check: ConfigCheck, links: ConfigLinks) -> WeaponRecipe:
	check.keys(row, ["schema_version", "id", "tier", "slot_weight", "topology", "combat", "upgrade_profile_id"],
		["required_strokes", "evolution_from_ids", "name_key", "description_key", "tags", "visual_profile_id", "title", "summary", "color"])
	check.child("schema_version").integer(row.get("schema_version"), 1, 1)
	var result: WeaponRecipe = WeaponRecipe.new()
	result.id = StringName(check.child("id").text(row.get("id")))
	links.declare(&"weapon", result.id, check.child("id"))
	result.tier = check.child("tier").integer(row.get("tier"), 1, 4)
	result.slot_weight = check.child("slot_weight").integer(row.get("slot_weight"), 1, 4)
	result.upgrade_profile_id = links.refer(&"growth", row.get("upgrade_profile_id"), check.child("upgrade_profile_id"))
	if row.has("title") or row.has("summary") or row.has("color"):
		result.title = check.child("title").text(row.get("title"))
		result.summary = check.child("summary").text(row.get("summary"))
		result.color = _color(row.get("color"), check.child("color"))
	else:
		result.title = check.child("name_key").text(row.get("name_key"))
		result.summary = check.child("description_key").text(row.get("description_key"))
		if not row.has("visual_profile_id"):
			check.error("visual_profile_id", "required when there is no inline presentation")
	if row.has("name_key"):
		result.name_key = check.child("name_key").text(row["name_key"])
	if row.has("description_key"):
		result.description_key = check.child("description_key").text(row["description_key"])
	if row.has("visual_profile_id"):
		result.visual_profile_id = links.refer(&"visual", row.get("visual_profile_id"), check.child("visual_profile_id"))
	if row.has("tags"):
		result.tags = check.child("tags").names(row["tags"])
	if row.has("evolution_from_ids"):
		var evolutions: ConfigCheck = check.child("evolution_from_ids")
		var entries: Array[StringName] = evolutions.names(row["evolution_from_ids"])
		for i: int in entries.size():
			var source: StringName = links.refer(&"weapon", String(entries[i]), evolutions.item(i))
			links.dependency(&"weapon", result.id, source, evolutions.item(i))
			result.evolution_from_ids.append(source)
	var strokes: Variant = row.get("required_strokes")
	var count: int = -1 if strokes == null else check.child("required_strokes").integer(strokes, 1, 16)
	_topology(row.get("topology"), check.child("topology"), links, result, count)
	_combat(row.get("combat"), check.child("combat"), result)
	return result


static func _color(value: Variant, check: ConfigCheck) -> Color:
	if value is String:
		if value.begins_with("#") and Color.html_is_valid(value):
			return Color.html(value)
		check.error("", "expected a hex color")
		return Color.BLACK
	var rgba: Array = check.list(value, 4, 4)
	var channels: Array[float] = [0.0, 0.0, 0.0, 1.0]
	for i: int in mini(rgba.size(), 4):
		channels[i] = check.item(i).number(rgba[i], 0.0, 1.0)
	return Color(channels[0], channels[1], channels[2], channels[3])


static func _topology(value: Variant, check: ConfigCheck, links: ConfigLinks, result: WeaponRecipe, count: int) -> void:
	var row: Dictionary = check.object(value)
	var mode: String = check.child("mode").text(row.get("mode"), ["path", "parts"])
	var closed: bool = check.child("closed").boolean(row.get("closed"))
	result.closed_topology = closed
	if mode == "parts":
		check.keys(row, ["mode", "closed", "parts"])
		var part_list: ConfigCheck = check.child("parts")
		var parts: Array = part_list.list(row.get("parts"), 2, 4)
		for i: int in parts.size():
			var at: ConfigCheck = part_list.item(i)
			var part: Dictionary = at.object(parts[i])
			at.keys(part, ["shape_id", "offset", "rotation_deg", "scale"])
			var source: StringName = links.refer(&"weapon", part.get("shape_id"), at.child("shape_id"))
			links.dependency(&"weapon", result.id, source, at.child("shape_id"))
			var data: WeaponRecipe.TopologyPart = WeaponRecipe.TopologyPart.new()
			data.shape_id = source
			data.offset = _point(part.get("offset"), at.child("offset"))
			data.rotation_deg = at.child("rotation_deg").number(part.get("rotation_deg"))
			data.scale = at.child("scale").number(part.get("scale"), 0.000001)
			result.topology_parts.append(data)
		if count != -1:
			check.error("parts", "composite topology cannot declare a legacy stroke count")
		if not closed:
			check.error("closed", "composite weapon topology must be marked closed")
		return
	if mode != "path":
		return
	check.keys(row, ["mode", "closed", "points", "strokes"])
	var point_list: ConfigCheck = check.child("points")
	var entries: Array = point_list.list(row.get("points"), 2, 128)
	var points: PackedVector2Array = []
	for i: int in entries.size():
		var point: Vector2 = _point(entries[i], point_list.item(i))
		if point in points:
			point_list.item(i).error("", "duplicate point")
		points.append(point)
	result.topology_points = points
	var stroke_list: ConfigCheck = check.child("strokes")
	var strokes: Array = stroke_list.list(row.get("strokes"), 1, 128)
	if count != -1 and count != strokes.size():
		stroke_list.error("", "stroke count differs from required_strokes")
	result.required_strokes = strokes.size()
	var first: int = -1
	var previous: int = -1
	var used: Dictionary = {}
	var edges: Dictionary = {}
	var preview: PackedVector2Array = []
	for i: int in strokes.size():
		var at: ConfigCheck = stroke_list.item(i)
		var edge: Dictionary = at.object(strokes[i])
		var type: String = at.child("type").text(edge.get("type"), ["segment", "arc"])
		at.keys(edge, ["type", "from", "to"] + (["center", "sweep_deg"] if type == "arc" else []))
		if points.size() < 2:
			continue
		var from: int = at.child("from").integer(edge.get("from"), 0, points.size() - 1)
		var to: int = at.child("to").integer(edge.get("to"), 0, points.size() - 1)
		if from == to:
			at.error("to", "edge endpoints must be distinct")
		if closed and previous != -1 and previous != from:
			at.error("from", "closed path must connect to the previous edge")
		if first == -1:
			first = from
		previous = to
		used[from] = true
		used[to] = true
		var signature: String = "%s:%d:%d" % [type, mini(from, to), maxi(from, to)]
		var data: WeaponRecipe.TopologyStroke = WeaponRecipe.TopologyStroke.new()
		data.kind = StringName(type)
		data.from_index = from
		data.to_index = to
		if type == "arc":
			var center: int = at.child("center").integer(edge.get("center"), 0, points.size() - 1)
			var sweep: float = at.child("sweep_deg").number(edge.get("sweep_deg"), -360.0, 360.0)
			var start_radius: Vector2 = points[from] - points[center]
			var end_radius: Vector2 = points[to] - points[center]
			used[center] = true
			data.center_index = center
			data.sweep_deg = sweep
			if start_radius.is_zero_approx() or is_zero_approx(sweep) or not start_radius.rotated(deg_to_rad(sweep)).is_equal_approx(end_radius):
				at.error("sweep_deg", "arc must connect both endpoints about its center")
			signature += ":%d:%s" % [center, sweep if from < to else -sweep]
		if edges.has(signature):
			at.error("to", "duplicate undirected stroke")
		edges[signature] = true
		result.topology_strokes.append(data)
		preview.append(points[from])
		preview.append(points[to])
	if closed and first != previous:
		stroke_list.error("", "closed path does not return to its first point")
	if used.size() != points.size():
		point_list.error("", "contains points not referenced by any stroke")
	result.composition_edges = preview


static func _point(value: Variant, check: ConfigCheck) -> Vector2:
	var pair: Array = check.list(value, 2, 2)
	if pair.size() != 2:
		return Vector2.ZERO
	return Vector2(check.item(0).number(pair[0], -1000000.0, 1000000.0), check.item(1).number(pair[1], -1000000.0, 1000000.0))


static func _combat(value: Variant, check: ConfigCheck, result: WeaponRecipe) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["behavior_id", "target_policy_id", "damage_kind", "damage", "cooldown_s", "reach_px", "knockback_px_s", "params"])
	var id: String = check.child("behavior_id").text(row.get("behavior_id"), KINDS.keys())
	result.kind = KINDS.get(id, WeaponRecipe.Kind.STICK)
	result.target_policy_id = StringName(check.child("target_policy_id").text(row.get("target_policy_id"), ["target.self", "target.nearest_in_range"]))
	result.damage_kind = StringName(check.child("damage_kind").text(row.get("damage_kind"), DAMAGE_KINDS))
	result.damage = check.child("damage").number(row.get("damage"), 0.0)
	result.cooldown = check.child("cooldown_s").number(row.get("cooldown_s"), 0.10)
	result.reach = check.child("reach_px").number(row.get("reach_px"), 0.000001)
	result.knockback = check.child("knockback_px_s").number(row.get("knockback_px_s"), 0.0)
	var at: ConfigCheck = check.child("params")
	var params: Dictionary = at.object(row.get("params"))
	match id:
		"weapon.sweep_arc":
			at.keys(params, ["arc_deg", "max_hits"])
			result.sweep_half_angle = deg_to_rad(at.child("arc_deg").number(params.get("arc_deg"), 0.000001, 360.0) * 0.5)
			result.sweep_max_hits = at.child("max_hits").integer(params.get("max_hits"), 1)
		"weapon.fire_projectile":
			at.keys(params, ["speed_px_s", "penetration", "spread_deg", "projectiles_per_fire"])
			result.projectile_speed = at.child("speed_px_s").number(params.get("speed_px_s"), 0.000001)
			result.penetration = at.child("penetration").integer(params.get("penetration"), 1)
			result.spread_deg = at.child("spread_deg").number(params.get("spread_deg"), 0.0, 360.0)
			result.projectiles_per_fire = at.child("projectiles_per_fire").integer(params.get("projectiles_per_fire"), 1)
			if result.id == &"triangle":
				if not is_zero_approx(result.spread_deg):
					at.error("spread_deg", "the MVP rifle supports zero spread")
				if result.projectiles_per_fire != 1:
					at.error("projectiles_per_fire", "the MVP rifle supports exactly one projectile")
		"weapon.orbit_shield":
			at.keys(params, ["orbit_radius_px", "angular_speed_deg_s", "intercepts_projectiles"])
			result.orbit_radius = at.child("orbit_radius_px").number(params.get("orbit_radius_px"), 0.000001)
			result.orbit_speed = deg_to_rad(at.child("angular_speed_deg_s").number(params.get("angular_speed_deg_s"), 0.0))
			result.intercepts_projectiles = at.child("intercepts_projectiles").boolean(params.get("intercepts_projectiles"))
		"weapon.place_field":
			at.keys(params, ["duration_s", "tick_s", "slow_factor"], ["slow_duration_s"])
			result.field_duration = at.child("duration_s").number(params.get("duration_s"), 0.000001)
			result.tick_interval = at.child("tick_s").number(params.get("tick_s"), 0.000001, result.field_duration)
			result.slow_factor = at.child("slow_factor").number(params.get("slow_factor"), 0.0, 1.0)
			if result.id == &"octagon" and result.slow_factor != 0.5:
				at.error("slow_factor", "the MVP slow effect has a fixed factor of 0.5")
			if params.has("slow_duration_s") or result.id == &"octagon":
				result.slow_duration = at.child("slow_duration_s").number(params.get("slow_duration_s"), 0.0)
