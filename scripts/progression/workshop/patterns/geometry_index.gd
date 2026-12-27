extends RefCounted
## A signature narrows the search but never awards a weapon. Each predicate
## returns {} on failure, or board-space geometry for a single candidate.

const Geometry = preload("../sketch_geometry.gd")
const Basic = preload("basic.gd")
const Fish = preload("fish.gd")
const Outlines = preload("outlines.gd")
const Handles = preload("handles.gd")
const Parts = preload("parts.gd")
const Curves = preload("curves.gd")
const Ranked = preload("ranked.gd")
const Polygons = preload("polygons.gd")
const Eye = preload("eye.gd")

var ids: Array[StringName] = []
var _graph: Dictionary[Vector3i, Array] = {}
var _parts: Dictionary[Vector3i, Array] = {}


class Predicate:
	var id: StringName
	var test: Callable
	var whole_only: bool

	func _init(key: StringName, check: Callable, whole: bool) -> void:
		id = key
		test = check
		whole_only = whole


func _init() -> void:
	# Graph key = simplified vertices, independent cycles, proper crossings.
	# Only the basic rules accept a selected component or pruned core.
	network(2, 0, 0, &"geometry.line_standard", Basic.standard, false)
	network(2, 0, 0, &"geometry.line_extended", Basic.extended, false)
	network(3, 0, 0, &"geometry.bend", Basic.bend, false)
	network(3, 1, 0, &"geometry.triangle_tip", Basic.tip, false)
	network(3, 1, 0, &"geometry.triangle_wide", Basic.wide, false)
	network(6, 1, 0, &"geometry.hammer", Basic.hammer, false)
	network(5, 1, 1, &"geometry.fish", Fish.crossed)
	network(6, 2, 0, &"geometry.fish", Fish.joined)
	network(5, 1, 5, &"geometry.star", Outlines.crossed_star)
	network(10, 1, 0, &"geometry.star", Outlines.outlined_star)
	network(8, 1, 0, &"geometry.morning_star", Outlines.morning_star)
	network(6, 1, 0, &"geometry.lightning", Outlines.lightning)
	network(5, 0, 0, &"geometry.cane", Handles.cane)
	network(4, 1, 0, &"geometry.blade", Handles.blade)
	network(6, 1, 0, &"geometry.umbrella", Handles.umbrella)

	network(4, 0, 0, &"geometry.branch", Polygons.branch)
	network(4, 1, 0, &"geometry.square", Polygons.quadrilateral.bind(true))
	network(4, 1, 0, &"geometry.rectangle", Polygons.quadrilateral.bind(false))
	network(6, 1, 0, &"geometry.hexagon", Polygons.convex.bind(6))
	network(8, 1, 0, &"geometry.octagon", Polygons.convex.bind(8))

	Ranked.install(self)
	Curves.install(self)
	# Parts key = merged straight lines, circles, three-point arcs.
	parts(4, 0, 0, &"geometry.fork", Parts.fork)
	parts(4, 1, 0, &"geometry.eye", Eye.check)
	parts(1, 1, 0, &"geometry.bomb", Parts.bomb)
	parts(2, 0, 1, &"geometry.bow", Parts.bow)
	parts(2, 1, 1, &"geometry.anchor", Parts.anchor)


func network(vertices: int, rings: int, crossings: int, id: StringName, test: Callable, whole_only := true) -> void:
	var key := Vector3i(vertices, rings, crossings)
	_register(_graph.get_or_add(key, []), Predicate.new(id, test, whole_only))


func parts(lines: int, circles: int, arcs: int, id: StringName, test: Callable) -> void:
	var key := Vector3i(lines, circles, arcs)
	_register(_parts.get_or_add(key, []), Predicate.new(id, test, true))


func _register(bucket: Array, predicate: Predicate) -> void:
	bucket.append(predicate)
	if predicate.id not in ids:
		ids.append(predicate.id)


func collect(input: Geometry, rules: BoardRules, hits: Dictionary[StringName, Dictionary]) -> void:
	var bucket: Array
	if input.graph.is_empty():
		bucket = _parts.get(Vector3i(input.parts.size(), input.circles.size(), input.arcs.size()), [])
	else:
		bucket = _graph.get(Vector3i(input.graph.size(), input.rings, input.crossings), [])
	for predicate: Predicate in bucket:
		if (predicate.whole_only and not input.whole) or hits.has(predicate.id):
			continue
		var data: Dictionary = predicate.test.call(input, rules)
		if not data.is_empty():
			hits[predicate.id] = data
