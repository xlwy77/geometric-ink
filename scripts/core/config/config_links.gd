class_name ConfigLinks
extends RefCounted

var _ids: Dictionary[StringName, Dictionary] = {}
var _references: Array[Reference] = []
var _graphs: Dictionary[StringName, Dictionary] = {}
var shape_weights: Dictionary[StringName, int] = {}


class Reference:
	var category: StringName
	var id: StringName
	var at: ConfigCheck

	func _init(group: StringName, target: StringName, location: ConfigCheck) -> void:
		category = group
		id = target
		at = location


func declare(category: StringName, id: StringName, at: ConfigCheck) -> bool:
	if id == &"":
		return false
	for segment: String in String(id).split("."):
		if not segment.is_valid_ascii_identifier() or segment != segment.to_lower():
			at.error("", "expected a lowercase ID with non-empty dot-separated identifiers")
			return false
	var group: Dictionary = _ids.get_or_add(category, {})
	if group.has(id):
		at.error("", "duplicate ID %s (first declared at %s)" % [id, group[id]])
		return false
	group[id] = at.path
	return true


func refer(category: StringName, value: Variant, at: ConfigCheck) -> StringName:
	var id: StringName = StringName(at.text(value))
	if category == &"shape":
		id = WorkshopForms.canonical_shape_id(id)
	if id != &"":
		_references.append(Reference.new(category, id, at))
	return id


func register_shapes(weapons: Dictionary[StringName, WeaponRecipe], at: ConfigCheck) -> void:
	# All single-frame M2 shapes use one slot. Authored weapon definitions supply explicit weights.
	for profile: Dictionary in WorkshopForms.PROFILES.values():
		shape_weights[profile.shape_id] = 1
	for weapon_id: StringName in weapons:
		var shape_id := WorkshopForms.canonical_shape_id(weapon_id)
		# A catalog may include both an old playable weapon and a newer definition of the same shape.
		var definition: WeaponRecipe = weapons.get(shape_id, weapons[weapon_id])
		shape_weights[shape_id] = definition.slot_weight
	for shape_id: StringName in shape_weights:
		declare(&"shape", shape_id, at)


func dependency(graph: StringName, origin: StringName, to: StringName, at: ConfigCheck) -> void:
	if origin == &"" or to == &"":
		return
	if graph == &"weapon":
		origin = WorkshopForms.canonical_shape_id(origin)
		to = WorkshopForms.canonical_shape_id(to)
	var nodes: Dictionary = _graphs.get_or_add(graph, {})
	var edges: Dictionary = nodes.get_or_add(origin, {})
	edges[to] = at


func validate() -> void:
	for reference: Reference in _references:
		var group: Dictionary = _ids.get(reference.category, {})
		if not group.has(reference.id):
			reference.at.error("", "unknown %s ID %s" % [reference.category, reference.id])
	for graph: StringName in _graphs:
		_check_cycles(_graphs[graph])


func _check_cycles(nodes: Dictionary) -> void:
	# Iterative DFS to avoid exhausting GDScript's stack on long dependency chains.
	var state: Dictionary[StringName, int] = {}
	for start: StringName in nodes:
		if state.has(start):
			continue
		var stack: Array[StringName] = [start]
		while not stack.is_empty():
			var source: StringName = stack.back()
			if not state.has(source):
				state[source] = 1
				var next: Dictionary = nodes.get(source, {})
				for target: StringName in next:
					if state.get(target, 0) == 1:
						var at: ConfigCheck = next[target]
						at.error("", "dependency cycle from %s to %s" % [source, target])
					elif not state.has(target):
						stack.append(target)
			else:
				state[source] = 2
				stack.pop_back()
