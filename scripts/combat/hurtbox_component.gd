class_name HurtboxComponent
extends Area2D

signal impacted(impulse: Vector2, slow_duration: float)

@export var health: HealthComponent

var guard_facing: Vector2 = Vector2.RIGHT
var front_damage_scale: float = 1.0
var guard_dot: float = 0.45


func receive_hit(amount: float, source: Vector2, knockback: float, slow_duration: float, bypass_guard: bool) -> bool:
	var toward_source: Vector2 = global_position.direction_to(source)
	var multiplier: float = 1.0
	if not bypass_guard and toward_source.dot(guard_facing) >= guard_dot:
		multiplier = front_damage_scale
	if not health.take_damage(amount * multiplier):
		return false
	impacted.emit(-toward_source * knockback * multiplier, slow_duration)
	return true
