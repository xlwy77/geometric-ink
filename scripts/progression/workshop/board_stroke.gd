class_name BoardStroke
extends RefCounted

var id: int
var a: Vector2i
var b: Vector2i
## Actual structure payment in centi-ink; reinforcement is never included.
var paid_black_ink: int
var thickness: int


func _init(stroke_id: int, from: Vector2i, to: Vector2i, paid: int = 0, heavy: int = 0) -> void:
	id = stroke_id
	a = from if before(from, to) else to
	b = to if before(from, to) else from
	paid_black_ink = paid
	thickness = heavy


func copy() -> BoardStroke:
	return BoardStroke.new(id, a, b, paid_black_ink, thickness)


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
	if cross(left.b - left.a, right.a - left.a) != 0 or cross(left.b - left.a, right.b - left.a) != 0:
		return false
	# All endpoints are lexicographically sorted; equality is only a shared endpoint.
	return before(left.a, right.b) and before(right.a, left.b)


static func touches(left: BoardStroke, right: BoardStroke) -> bool:
	return on_segment(left.a, right.a, right.b) or on_segment(left.b, right.a, right.b) \
		or on_segment(right.a, left.a, left.b) or on_segment(right.b, left.a, left.b)
