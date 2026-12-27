class_name BoardRules
extends Resource

const MAX_AXIS: int = 64
const CENTI_PER_INK: int = 100
const DEFAULT_WORLD_PX_PER_GRID: float = 30.0

@export_storage var grid_size: Vector2i
@export_storage var world_px_per_grid: float = DEFAULT_WORLD_PX_PER_GRID
@export_storage var stroke_limit: int
@export_storage var tip_angle_deg: float
@export_storage var long_stick_length: float
@export_storage var thick_limit: int
@export_storage var structure_ink_per_grid_centi: int
@export_storage var structure_rounding_centi: int
@export_storage var thicken_price_centi: int
@export_storage var refund_percent: int
@export_storage var weapon_expansion_centi := Vector2i(1200, 1800)
@export_storage var reserve_expansion_centi := Vector2i(400, 600)
@export_storage var slot_weights: Dictionary[StringName, int] = {}
@export_storage var patterns: Array[WorkshopPatternRule] = []


func contains(point: Vector2i) -> bool:
	return point.x >= 0 and point.y >= 0 and point.x < grid_size.x and point.y < grid_size.y


func structure_cost(a: Vector2i, b: Vector2i) -> int:
	var delta: Vector2i = b - a
	var steps: int = _gcd(absi(delta.x), absi(delta.y))
	if steps == 0:
		return 0
	var step: Vector2i = delta / steps
	var step_length: float = sqrt(float(step.length_squared()))
	var increments: int = roundi(step_length * structure_ink_per_grid_centi / float(structure_rounding_centi))
	return increments * structure_rounding_centi * steps


func stroke_cost(line: BoardStroke) -> int:
	if line.kind == BoardStroke.Kind.LINE:
		return structure_cost(line.a, line.b)
	var circle := line.circle_data()
	var angle := TAU
	if line.kind == BoardStroke.Kind.ARC:
		angle = 2.0 * (PI - absf(Vector2(line.a - line.via).angle_to(Vector2(line.b - line.via))))
	return roundi(angle * circle.z * structure_ink_per_grid_centi / structure_rounding_centi) * structure_rounding_centi


func refund(paid: int) -> int:
	@warning_ignore("integer_division")
	return paid * refund_percent / 100


func copy() -> BoardRules:
	return duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as BoardRules


static func format_ink(centi: int) -> String:
	var magnitude: int = absi(centi)
	@warning_ignore("integer_division")
	var whole: int = magnitude / CENTI_PER_INK
	var fraction: int = magnitude % CENTI_PER_INK
	var sign_text: String = "-" if centi < 0 else ""
	if fraction == 0:
		return "%s%d" % [sign_text, whole]
	if fraction % 10 == 0:
		@warning_ignore("integer_division")
		return "%s%d.%d" % [sign_text, whole, fraction / 10]
	return "%s%d.%02d" % [sign_text, whole, fraction]


static func _gcd(a: int, b: int) -> int:
	while b != 0:
		var remainder: int = a % b
		a = b
		b = remainder
	return a
