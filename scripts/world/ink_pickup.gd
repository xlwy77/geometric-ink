class_name InkPickup
extends Area2D

signal collected(value: int)

var target: Node2D
var rare: bool = false
var amount: int = 1
var age: float = 0.0
var magnetized: bool = false
var claimed: bool = false


func setup(player: Node2D, is_rare: bool, value: int) -> void:
	target = player
	rare = is_rare
	amount = value
	age = 0.0


func _ready() -> void:
	add_to_group(&"ink_pickups")
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	age += delta
	if not is_instance_valid(target) or claimed:
		return
	var distance: float = global_position.distance_to(target.global_position)
	if magnetized or distance <= (146.0 if rare else 108.0):
		magnetized = true
		global_position = global_position.move_toward(target.global_position, delta * (290.0 + minf(age * 88.0, 170.0)))
	if rare or age < 0.18:
		queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	if not claimed and body == target:
		claimed = true
		collected.emit(amount)
		queue_free()


func _draw() -> void:
	var size: float = lerpf(0.55, 1.0, clampf(age / 0.15, 0.0, 1.0))
	if rare:
		var radius: float = 7.0 + sin(age * 7.0)
		var diamond: PackedVector2Array = InkArt.polygon(4, radius * size, -PI * 0.5)
		draw_colored_polygon(diamond, InkArt.VIOLET)
		InkArt.path(self, diamond, InkArt.TEAL, 1.4, true)
		draw_circle(Vector2.ZERO, 2.0, Color.WHITE, true, -1.0, true)
	else:
		draw_circle(Vector2.ZERO, 3.8 * size, InkArt.INK, true, -1.0, true)
		InkArt.stroke(self, Vector2(-1.7, -2.0) * size, Vector2(0.0, -5.2) * size, InkArt.INK, 2.0)
