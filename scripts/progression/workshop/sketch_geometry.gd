extends RefCounted
## Read-only input for one round of geometry checks. All points stay in board
## coordinates. A parts query and a graph query use separate instances.

var parts: Array[BoardStroke] = []
var circles: Array[BoardStroke] = []
var arcs: Array[BoardStroke] = []
var graph: Dictionary[Vector2i, Array] = {}
var loop: Array[Vector2i] = []
var ends: Array[Vector2i] = []
var rings := 0
var crossings := 0
var line_length := 0.0
var min_angle_deg := 0.0
var whole := true
var layout := "" # Lazy cache of the ordered rows and columns of straight parts.


func read_parts(strokes: Array[BoardStroke]) -> void:
	for stroke in strokes:
		match stroke.kind:
			BoardStroke.Kind.CIRCLE: circles.append(stroke)
			BoardStroke.Kind.ARC: arcs.append(stroke)
	parts = _straight_parts(strokes)


static func pose(name: String, grip: Vector2, tip: Vector2, radius := 0.0) -> Dictionary:
	return {"name": name, "grip": grip, "tip": tip, "radius": radius}


static func convex(points: Array) -> bool:
	var side := 0.0
	for i in points.size():
		var a := Vector2(points[i])
		var cross := signf((Vector2(points[i - 1]) - a).cross(Vector2(points[(i + 1) % points.size()]) - a))
		if cross == 0 or (side != 0 and side != cross):
			return false
		side = cross
	return true


static func area(points: Array) -> float:
	var area := 0.0
	for i in points.size():
		area += Vector2(points[i - 1]).cross(points[i])
	return area * 0.5


const STAR_RATIO := 0.38196601125


static func star_outline(radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 11:
		out.append(Vector2.from_angle(i * PI / 5.0) * radius * (1.0 if i % 2 == 0 else STAR_RATIO))
	return out


# Merge straight subdivisions for the independent parts (a bowstring,
# a fork's central shaft, etc.). Preserve all paid strokes in the ledger.
static func _straight_parts(strokes: Array[BoardStroke]) -> Array[BoardStroke]:
	var parts: Array[BoardStroke] = []
	for stroke in strokes:
		if stroke.kind != BoardStroke.Kind.LINE:
			continue
		var current := stroke
		for i in range(parts.size() - 1, -1, -1):
			var prev := parts[i]
			if BoardStroke.cross(prev.b - prev.a, current.b - current.a) != 0:
				continue
			if prev.b == current.a:
				current = BoardStroke.new(0, prev.a, current.b)
			elif current.b == prev.a:
				current = BoardStroke.new(0, current.a, prev.b)
			else:
				continue
			parts.remove_at(i)
		parts.append(current)
	return parts


static func other(line: BoardStroke, point: Vector2i) -> Vector2i:
	return line.b if line.a == point else line.a


static func along(point: Vector2, a: Vector2, b: Vector2) -> float:
	return (point - a).dot(b - a) / (b - a).length_squared()


static func central(t: float) -> bool:
	return t >= 0.19999 and t <= 0.80001


static func grid_axis(delta: Vector2i) -> bool:
	return delta.x == 0 or delta.y == 0


## Strictly between the two perpendiculars through a and b, excluding the ends.
static func between(point: Vector2i, a: Vector2i, b: Vector2i) -> bool:
	var axis := Vector2(b - a)
	return axis.dot(point - a) > 0 and axis.dot(point - b) < 0
