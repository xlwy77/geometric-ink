class_name HealthComponent
extends Node

signal changed(current_hp: float, maximum_hp: float)
signal damaged(amount: float)
signal died

@export_range(1.0, 1000.0) var maximum: float = 100.0
@export_range(0.0, 3.0) var invulnerability: float = 0.0

var current: float = 0.0
var immunity_left: float = 0.0


func _ready() -> void:
	current = maximum


func _physics_process(delta: float) -> void:
	immunity_left = maxf(0.0, immunity_left - delta)


func take_damage(amount: float) -> bool:
	if current <= 0.0 or immunity_left > 0.0 or amount <= 0.0:
		return false
	var applied: float = minf(amount, current)
	current -= applied
	immunity_left = invulnerability
	changed.emit(current, maximum)
	damaged.emit(applied)
	if current <= 0.0:
		died.emit()
	return true


func heal(amount: float) -> void:
	if current <= 0.0 or amount <= 0.0:
		return
	current = minf(maximum, current + amount)
	changed.emit(current, maximum)
