class_name HitboxComponent
extends Area2D

var damage: float = 1.0
var knockback: float = 0.0
var slow_duration: float = 0.0
var bypass_guard: bool = false
var hits: Dictionary[int, bool] = {}
var _circle: CircleShape2D = CircleShape2D.new()


func reset_hits() -> void:
	hits.clear()


func strike(target: HurtboxComponent, source: Vector2, remember: bool = true) -> bool:
	var token: int = target.get_instance_id()
	if hits.has(token):
		return false
	if not target.receive_hit(damage, source, knockback, slow_duration, bypass_guard):
		return false
	if remember:
		hits[token] = true
	return true


func strike_contacts() -> void:
	for area: Area2D in get_overlapping_areas():
		var target: HurtboxComponent = area as HurtboxComponent
		if target != null:
			strike(target, global_position, false)


func strike_circle(center: Vector2, radius: float, axis: Vector2, half_angle: float = PI, query_limit: int = 96) -> void:
	_circle.radius = radius
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = _circle
	query.transform = Transform2D(0.0, center)
	query.collision_mask = collision_mask
	query.collide_with_bodies = false
	query.collide_with_areas = true
	var threshold: float = cos(half_angle)
	var results: Array[Dictionary] = get_world_2d().direct_space_state.intersect_shape(query, query_limit)
	for result: Dictionary in results:
		var target: HurtboxComponent = result["collider"] as HurtboxComponent
		if target == null:
			continue
		var direction: Vector2 = center.direction_to(target.global_position)
		if half_angle >= PI or direction == Vector2.ZERO or axis.dot(direction) >= threshold:
			strike(target, center)
