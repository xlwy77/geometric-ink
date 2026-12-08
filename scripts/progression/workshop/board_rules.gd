class_name BoardRules
extends Resource

const MAX_AXIS: int = 64

@export_storage var grid_size: Vector2i
@export_storage var stroke_limit: int
@export_storage var tip_angle_deg: float
@export_storage var long_stick_length: float
@export_storage var thick_limit: int
@export_storage var base_price: int
@export_storage var price_step: int
@export_storage var max_price: int
@export_storage var refund_percent: int
@export_storage var patterns: Array[WorkshopPatternRule] = []


func contains(point: Vector2i) -> bool:
	return point.x >= 0 and point.y >= 0 and point.x < grid_size.x and point.y < grid_size.y


func price(purchase_count: int) -> int:
	return mini(base_price + purchase_count * price_step, max_price)


func refund(paid: int) -> int:
	@warning_ignore("integer_division")
	return paid * refund_percent / 100


func copy() -> BoardRules:
	return duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as BoardRules
