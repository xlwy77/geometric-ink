extends RefCounted
## Endpoints share rows and columns, but cell gaps are free. Compare one
## ordered layout per drawing against pre-rotated, reflected predicates.
const Geometry = preload("../sketch_geometry.gd")

# Each entry is a list of segments [x1, y1, x2, y2] in relative grid order.
const LAYOUTS := {
	"TUNING": [[1,1,1,3],[1,3,3,3],[3,3,3,1]],
	"SHEARS": [[1,1,4,4],[4,4,3,4],[4,1,1,4],[1,4,0,4]],
	"HARPOON": [[2,4,2,0],[1,1,2,0],[2,0,3,1]],
	"FAN": [[2,3,0,1],[2,3,1,0],[2,3,2,0],[2,3,3,0],[2,3,4,1]],
	"STAIR": [[0,3,1,3],[1,3,1,1],[1,1,3,1],[3,1,3,0]],
	"RAKE": [[0,1,3,1],[0,1,0,0],[1,1,1,0],[2,1,2,0],[3,1,3,0]],
	"SNARE": [[0,1,1,2],[1,2,0,3],[4,1,3,2],[3,2,4,3]],
	"SPINDLE": [[1,1,3,1],[1,2,3,2],[2,1,2,2]],
	"SAW": [[0,1,1,3],[1,3,2,0],[2,0,3,3],[3,3,4,1]],
	"ROTOR": [[2,2,2,0],[2,0,3,0],[2,2,4,2],[4,2,4,3],[2,2,2,4],[2,4,1,4],[2,2,0,2],[0,2,0,1]],
	"SPUR": [[1,3,1,0],[1,0,3,0],[1,1,3,1]],
	"KITE": [[2,0,3,1],[3,1,2,2],[2,2,1,1],[1,1,2,0],[2,2,2,4]],
	"ENVELOPE": [[1,1,3,1],[3,1,3,3],[3,3,1,3],[1,3,1,1],[1,1,2,2],[2,2,3,1]],
	"WINDOW": [[1,1,3,1],[3,1,3,3],[3,3,1,3],[1,3,1,1],[1,2,3,2],[2,1,2,3]],
	"GEM": [[2,0,3,1],[3,1,2,2],[2,2,1,1],[1,1,2,0],[1,1,3,1]],
	"HOURGLASS": [[1,1,3,1],[3,1,3,3],[3,3,1,3],[1,3,1,1],[1,1,3,3],[3,1,1,3]],
	"LANTERN": [[1,1,3,1],[3,1,3,3],[3,3,1,3],[1,3,1,1],[2,0,2,1],[2,3,2,4]],
	"CROWN": [[0,3,0,1],[0,1,1,2],[1,2,2,0],[2,0,3,2],[3,2,4,1],[4,1,4,3],[4,3,0,3]],
	"SAIL": [[0,3,4,3],[4,3,3,4],[3,4,1,4],[1,4,0,3],[2,3,2,1],[2,1,3,2],[3,2,2,2]],
	"BANNER": [[1,4,1,1],[1,1,3,1],[3,1,3,0],[3,0,1,0],[1,0,1,1]],
	"PEAK": [[0,3,1,1],[1,1,2,2],[2,2,3,1],[3,1,4,3],[4,3,0,3]],
	"TWIN": [[0,1,1,0],[1,0,2,1],[2,1,1,2],[1,2,0,1],[2,1,3,0],[3,0,4,1],[4,1,3,2],[3,2,2,1]],
}

# For shared junctions, changing row or column gaps can turn a straight
# through-stroke into two non-collinear edges. Match the explicit junction
# too. Keys are the simplified graph's vertex, cycle and crossing counts.
const JUNCTION_LAYOUTS := {"TWIN": Vector3i(7, 2, 0)}


static func install(index: RefCounted) -> void:
	for name: String in LAYOUTS:
		var variants := {}
		var joined := {}
		var count := 0
		for swap: bool in [false, true]:
			for scale: Vector2i in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
				var lines: Array[BoardStroke] = []
				for item in LAYOUTS[name]:
					var a := Vector2i(item[0], item[1])
					var b := Vector2i(item[2], item[3])
					if swap:
						a = Vector2i(a.y, a.x)
						b = Vector2i(b.y, b.x)
					lines.append(BoardStroke.new(lines.size() + 1, a * scale, b * scale))
				if name in JUNCTION_LAYOUTS:
					joined[_key(lines)] = true
				var input := Geometry.new()
				input.read_parts(lines)
				count = input.parts.size()
				var signature := _key(input.parts)
				variants[signature] = true
		var geometry_id := StringName("geometry." + name.to_lower())
		index.parts(count, 0, 0, geometry_id, check.bind(variants, name))
		if name in JUNCTION_LAYOUTS:
			var key: Vector3i = JUNCTION_LAYOUTS[name]
			index.network(key.x, key.y, key.z, geometry_id, check.bind(joined, name))


static func check(input: Geometry, _rules: BoardRules, variants: Dictionary, name: String) -> Dictionary:
	if input.layout.is_empty():
		if input.graph.is_empty():
			input.layout = _key(input.parts)
		else:
			var edges: Array[BoardStroke] = []
			for a: Vector2i in input.graph:
				for b: Vector2i in input.graph[a]:
					if BoardStroke.before(a, b):
						edges.append(BoardStroke.new(0, a, b))
			input.layout = _key(edges)
	return {"name": name} if variants.has(input.layout) else {}


static func _key(parts: Array[BoardStroke]) -> String:
	var xs: Array[int] = []
	var ys: Array[int] = []
	for line in parts:
		for p: Vector2i in [line.a, line.b]:
			if p.x not in xs:
				xs.append(p.x)
			if p.y not in ys:
				ys.append(p.y)
	xs.sort()
	ys.sort()
	var edges := PackedStringArray()
	for line in parts:
		edges.append("%d,%d-%d,%d" % [xs.find(line.a.x), ys.find(line.a.y), xs.find(line.b.x), ys.find(line.b.y)])
	edges.sort()
	return "/".join(edges)
