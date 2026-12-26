class_name BoardStroke
extends RefCounted

const Geometry = preload("res://scripts/core/shape_geometry.gd")
enum Kind { LINE, CIRCLE, ARC }

var kind := Kind.LINE
var via: Vector2i
var id: int
var a: Vector2i
var b: Vector2i
## Actual structure payment in centi-ink; reinforcement is never included.
var paid_black_ink: int
var thickness: int


func _init(stroke_id: int, from: Vector2i, to: Vector2i, paid: int = 0, heavy: int = 0, tool := Kind.LINE, through := Vector2i.ZERO) -> void:
	kind = tool
	via = through
	id = stroke_id
	a = from if kind == Kind.CIRCLE or before(from, to) else to
	b = to if kind == Kind.CIRCLE or before(from, to) else from
	paid_black_ink = paid
	thickness = heavy


func copy() -> BoardStroke:
	return BoardStroke.new(id, a, b, paid_black_ink, thickness, kind, via)


func ink_width(pixels_per_grid: float) -> float:
	return (3.4 + thickness * 1.15) * pixels_per_grid / BoardRules.DEFAULT_WORLD_PX_PER_GRID


static func copies(strokes: Array[BoardStroke]) -> Array[BoardStroke]:
	var result: Array[BoardStroke] = []
	for line: BoardStroke in strokes:
		result.append(line.copy())
	return result


static func before(left: Vector2i, right: Vector2i) -> bool:
	return left.x < right.x or (left.x == right.x and left.y < right.y)


static func by_age(left: BoardStroke, right: BoardStroke) -> bool:
	# History precedes trials; committed IDs grow while draft IDs descend.
	if left.id < 0 and right.id < 0:
		return left.id > right.id
	if left.id < 0 or right.id < 0:
		return left.id >= 0
	return left.id < right.id


static func cross(left: Vector2i, right: Vector2i) -> int:
	return left.x * right.y - left.y * right.x


static func on_segment(point: Vector2i, start: Vector2i, end: Vector2i) -> bool:
	return cross(end - start, point - start) == 0 \
		and point.x >= mini(start.x, end.x) and point.x <= maxi(start.x, end.x) \
		and point.y >= mini(start.y, end.y) and point.y <= maxi(start.y, end.y)


static func overlap(left: BoardStroke, right: BoardStroke) -> bool:
	if left.kind != Kind.LINE or right.kind != Kind.LINE:
		if left.same_path(right):
			return true
		if left.kind == Kind.LINE or right.kind == Kind.LINE:
			return false
		# Coincident circles overlap if one sweep contains an interior point of the other.
		var x := left.circle_data()
		var y := right.circle_data()
		if not x.is_equal_approx(y):
			return false
		if left.kind == Kind.CIRCLE or right.kind == Kind.CIRCLE:
			return true
		return left.contains_inside(right.a) or left.contains_inside(right.b) or left.contains_inside(right.via) \
			or right.contains_inside(left.a) or right.contains_inside(left.b) or right.contains_inside(left.via)
	if cross(left.b - left.a, right.a - left.a) != 0 or cross(left.b - left.a, right.b - left.a) != 0:
		return false
	# All endpoints are lexicographically sorted; equality is only a shared endpoint.
	return before(left.a, right.b) and before(right.a, left.b)


static func touches(left: BoardStroke, right: BoardStroke) -> bool:
	if left.kind != Kind.LINE or right.kind != Kind.LINE:
		for point in left.anchors():
			if right.contains_point(point):
				return true
		for point in right.anchors():
			if left.contains_point(point):
				return true
		return false
	return on_segment(left.a, right.a, right.b) or on_segment(left.b, right.a, right.b) \
		or on_segment(right.a, left.a, left.b) or on_segment(right.b, left.a, left.b)


func path() -> PackedVector2Array:
	if kind == Kind.LINE:
		return PackedVector2Array([Vector2(a), Vector2(b)])
	var points := [[a.x, a.y], [b.x, b.y]]
	if kind == Kind.ARC:
		points.insert(1, [via.x, via.y])
	return Geometry.stroke_path({"kind":"circle" if kind == Kind.CIRCLE else "arc", "points":points})


func circle_data() -> Vector3:
	var origin := Vector2(a)
	if kind == Kind.ARC:
		var u := Vector2(via - a)
		var v := Vector2(b - a)
		origin += (v.orthogonal() * u.length_squared() - u.orthogonal() * v.length_squared()) / (2.0 * u.cross(v))
	return Vector3(origin.x, origin.y, origin.distance_to(b))


func same_path(other: BoardStroke) -> bool:
	if other.kind != kind or a != other.a:
		return false
	if kind == Kind.CIRCLE:
		return (b - a).length_squared() == (other.b - a).length_squared()
	if kind == Kind.ARC:
		return b == other.b and circle_data().is_equal_approx(other.circle_data()) and contains_inside(other.via)
	return b == other.b


func contains_inside(point: Vector2i) -> bool:
	return point != a and point != b and contains_point(point)


func contains_point(point: Vector2i) -> bool:
	if kind == Kind.LINE:
		return on_segment(point, a, b)
	if kind == Kind.CIRCLE:
		return (point - a).length_squared() == (b - a).length_squared()
	return distance_to_path(Vector2(point)) < 0.005


func distance_to_path(point: Vector2) -> float:
	var pts := path()
	var best := INF
	for i in range(1, pts.size()):
		best = minf(best, point.distance_to(Geometry2D.get_closest_point_to_segment(point, pts[i - 1], pts[i])))
	return best


func bounds() -> Rect2:
	var rect := Rect2(Vector2(a), Vector2.ZERO)
	for point in path():
		rect = rect.expand(point)
	return rect


func fits(size: Vector2i) -> bool:
	if a == b:
		return false
	if kind == Kind.LINE:
		return mini(a.x, b.x) >= 0 and mini(a.y, b.y) >= 0 and maxi(a.x, b.x) < size.x and maxi(a.y, b.y) < size.y
	if kind == Kind.ARC and cross(b - a, via - a) == 0:
		return false
	var box := bounds().grow(-0.0001)
	return box.position.x >= 0 and box.position.y >= 0 and box.end.x < size.x - 1 and box.end.y < size.y - 1


func anchors() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if kind != Kind.CIRCLE:
		out.assign([a, b])
	if kind != Kind.LINE:
		var box := bounds()
		for x in range(ceili(box.position.x - 0.0001), floori(box.end.x + 0.0001) + 1):
			for y in range(ceili(box.position.y - 0.0001), floori(box.end.y + 0.0001) + 1):
				var point := Vector2i(x, y)
				if point not in out and contains_point(point):
					out.append(point)
	return out


func draw_on(canvas: CanvasItem, origin: Vector2, spacing: float, ink: Color, width: float) -> void:
	if kind == Kind.LINE:
		InkArt.stroke(canvas, origin + Vector2(a) * spacing, origin + Vector2(b) * spacing, ink, width)
		return
	var pts := path()
	if pts.size() > 1:
		canvas.draw_polyline(Transform2D(0.0, Vector2.ONE * spacing, 0.0, origin) * pts, ink, width, true)
