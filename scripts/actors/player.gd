class_name InkPlayer
extends CharacterBody2D

signal hit_feedback

const WALK_SPEED: float = 245.0
const ACCELERATION: float = 1550.0
const DECELERATION: float = 2020.0

var facing: float = 1.0
var gait: float = 0.0
var gait_blend: float = 0.0
var flash: float = 0.0
var impulse: Vector2 = Vector2.ZERO
var drive: Vector2 = Vector2.ZERO

@onready var health: HealthComponent = $Health
@onready var hurtbox: HurtboxComponent = $Hurtbox
@onready var rack: WeaponRack = $WeaponRack


func _ready() -> void:
	health.damaged.connect(_on_damaged)
	hurtbox.impacted.connect(_on_impact)


func _on_damaged(_amount: float) -> void:
	flash = 0.16
	hit_feedback.emit()


func _on_impact(direction: Vector2, _slow_duration: float) -> void:
	impulse += direction


func _physics_process(delta: float) -> void:
	var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var acceleration: float = ACCELERATION if input != Vector2.ZERO else DECELERATION
	drive = drive.move_toward(input * WALK_SPEED, acceleration * delta)
	impulse = impulse.move_toward(Vector2.ZERO, 1050.0 * delta)
	velocity = drive + impulse
	move_and_slide()
	global_position = InkRules.clamp_to_arena(global_position, 18.0)
	if absf(input.x) > 0.05:
		facing = signf(input.x)
	gait_blend = move_toward(gait_blend, drive.length() / WALK_SPEED, delta * 8.0)
	gait += delta * 13.0 * gait_blend
	flash = maxf(0.0, flash - delta)
	queue_redraw()


func _draw() -> void:
	var color: Color = Color.WHITE if flash > 0.0 else InkArt.INK
	var shadow: PackedVector2Array = InkArt.polygon(16, 1.0, 0.0)
	for index: int in range(shadow.size()):
		shadow[index] = shadow[index] * Vector2(16.0, 4.0) + Vector2(0.0, 21.0)
	draw_colored_polygon(shadow, Color(InkArt.INK, 0.13))
	var stride: float = sin(gait) * 8.0 * gait_blend * facing
	var bounce: float = absf(sin(gait)) * 2.3 * gait_blend
	var skull: Vector2 = Vector2(2.0 * facing, -17.0 - bounce)
	var shoulder: Vector2 = Vector2(1.0 * facing, -7.0 - bounce)
	var hip: Vector2 = Vector2(0.0, 6.0 - bounce)
	draw_circle(skull, 6.8, InkArt.PAPER, true, -1.0, true)
	draw_circle(skull, 7.0, color, false, 3.2, true)
	InkArt.stroke(self, shoulder, hip, color, 3.6)
	InkArt.stroke(self, shoulder, shoulder + Vector2(-7.0 * facing - stride * 0.6, 8.0), color)
	InkArt.stroke(self, shoulder, shoulder + Vector2(8.0 * facing + stride * 0.6, 6.0), color)
	InkArt.stroke(self, hip, Vector2(-5.0 + stride, 18.0 - maxf(0.0, -sin(gait) * 5.0) * gait_blend), color)
	InkArt.stroke(self, hip, Vector2(5.0 - stride, 18.0 - maxf(0.0, sin(gait) * 5.0) * gait_blend), color)
