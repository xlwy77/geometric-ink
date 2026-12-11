class_name InkEnemy
extends CharacterBody2D

signal defeated(point: Vector2, definition: EnemyArchetype)

enum Kind { DOT, SNIPER, BULWARK }
enum Action { MOVE, AIM, RECOVER }

const BEHAVIOR_KINDS: Dictionary[StringName, Kind] = {
	&"ai.dot_chase": Kind.DOT,
	&"ai.sniper_keep_distance": Kind.SNIPER,
	&"ai.bulwark_chase": Kind.BULWARK,
}

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/combat/projectile.tscn")

var kind: Kind = Kind.DOT
var action: Action = Action.MOVE
var target: Node2D
var shots: Node2D
var speed: float = 0.0
var strength: float = 0.0
var facing: Vector2 = Vector2.RIGHT
var aim: Vector2 = Vector2.RIGHT
var action_left: float = 0.0
var aim_delay: float = 0.0
var flash: float = 0.0
var slow_left: float = 0.0
var impulse: Vector2 = Vector2.ZERO
var _dead: bool = false
var _archetype: EnemyArchetype

@onready var health: HealthComponent = $Health
@onready var hurtbox: HurtboxComponent = $Hurtbox
@onready var contact: HitboxComponent = $Contact
@onready var body_shape: CollisionShape2D = $BodyShape
@onready var hurt_shape: CollisionShape2D = $Hurtbox/Shape
@onready var contact_shape: CollisionShape2D = $Contact/Shape


func setup(definition: EnemyArchetype, player: Node2D, shot_layer: Node2D, wave: int, variation: float) -> void:
	kind = BEHAVIOR_KINDS[definition.behavior_id]
	target = player
	shots = shot_layer
	_archetype = definition
	var hp: HealthComponent = $Health
	var escalation: float = float(wave - 1)
	hp.maximum = _archetype.hp + escalation * _archetype.hp_per_wave
	speed = _archetype.move_speed_px_s + variation * _archetype.speed_variation + escalation * _archetype.speed_per_wave
	strength = _archetype.contact_damage + escalation * _archetype.damage_per_wave
	aim_delay = _archetype.initial_aim_delay_s + variation * _archetype.aim_delay_variation_s


func _ready() -> void:
	if _archetype == null:
		set_physics_process(false)
		return
	add_to_group(&"ink_enemies")
	(body_shape.shape as CircleShape2D).radius = _archetype.body_radius_px
	(hurt_shape.shape as CircleShape2D).radius = hurt_radius()
	(contact_shape.shape as CircleShape2D).radius = _archetype.contact_radius_px
	health.damaged.connect(_on_damage)
	health.died.connect(_on_died)
	hurtbox.impacted.connect(_on_impact)
	hurtbox.front_damage_scale = _archetype.guard_multiplier
	hurtbox.guard_dot = _archetype.guard_dot
	if is_instance_valid(target):
		var initial: Vector2 = global_position.direction_to(target.global_position)
		if initial != Vector2.ZERO:
			facing = initial
	hurtbox.guard_facing = facing
	contact.damage = strength
	contact.knockback = _archetype.contact_knockback_px_s


func hurt_radius() -> float:
	return _archetype.hurt_radius_px


func _on_damage(_amount: float) -> void:
	flash = 0.105


func _on_impact(force: Vector2, slow_duration: float) -> void:
	impulse = (impulse + force * _archetype.knockback_received_scale).limit_length(275.0)
	slow_left = maxf(slow_left, slow_duration)


func _on_died() -> void:
	if _dead:
		return
	_dead = true
	remove_from_group(&"ink_enemies")
	defeated.emit(global_position, _archetype)
	queue_free()


func _physics_process(delta: float) -> void:
	if _dead or not is_instance_valid(target):
		return
	var direction: Vector2 = global_position.direction_to(target.global_position)
	var distance: float = global_position.distance_to(target.global_position)
	var motion: Vector2 = direction
	if kind == Kind.SNIPER:
		motion = _sniper_motion(direction, distance, delta)
	else:
		if direction != Vector2.ZERO:
			facing = Vector2.from_angle(rotate_toward(facing.angle(), direction.angle(), delta * _archetype.turn_rate_rad_s))
		if kind == Kind.BULWARK:
			motion = facing
		hurtbox.guard_facing = facing
	slow_left = maxf(0.0, slow_left - delta)
	flash = maxf(0.0, flash - delta)
	impulse = impulse.move_toward(Vector2.ZERO, 500.0 * delta)
	velocity = motion * speed * (0.50 if slow_left > 0.0 else 1.0) + impulse
	move_and_slide()
	global_position = InkRules.clamp_to_arena(global_position, _archetype.arena_margin_px)
	contact.strike_contacts()
	queue_redraw()


func _sniper_motion(direction: Vector2, distance: float, delta: float) -> Vector2:
	if action == Action.AIM:
		action_left -= delta
		if action_left <= 0.0:
			_fire()
			action = Action.RECOVER
			action_left = _archetype.recover_s
		return Vector2.ZERO
	if action == Action.RECOVER:
		action_left -= delta
		if action_left > 0.0:
			return Vector2.ZERO
		action = Action.MOVE
		aim_delay = _archetype.repeat_aim_delay_s
	if direction != Vector2.ZERO:
		facing = direction
	aim_delay = maxf(0.0, aim_delay - delta)
	if distance < _archetype.near_px:
		return -direction
	if distance > _archetype.far_px:
		return direction
	if aim_delay <= 0.0:
		action = Action.AIM
		aim = facing
		action_left = _archetype.windup_s
		return Vector2.ZERO
	if distance > _archetype.creep_from_px:
		return direction * _archetype.creep_speed_factor
	return Vector2.ZERO


func _fire() -> void:
	var shot: InkProjectile = PROJECTILE_SCENE.instantiate() as InkProjectile
	shot.position = shots.to_local(global_position + aim * 14.0)
	shot.setup(aim, _archetype.shot_speed_px_s, _archetype.shot_range_px, strength + _archetype.shot_bonus_damage,
		_archetype.shot_knockback_px_s, 1, true, InkArt.RED)
	shots.add_child(shot)


func _draw() -> void:
	var color: Color = Color.WHITE if flash > 0.0 else (InkArt.RED if kind == Kind.SNIPER else InkArt.INK)
	if kind == Kind.DOT:
		draw_circle(Vector2.ZERO, 6.0, color, true, -1.0, true)
		InkArt.stroke(self, -facing * 12.0, -facing * 3.0, color, 3.6)
	elif kind == Kind.SNIPER:
		var polygon: PackedVector2Array = InkArt.polygon(3, 15.0, facing.angle())
		draw_colored_polygon(polygon, InkArt.PAPER)
		InkArt.path(self, polygon, color, 3.0, true)
		if action == Action.AIM:
			var progress: float = 1.0 - clampf(action_left / _archetype.windup_s, 0.0, 1.0)
			var bounds: Rect2 = InkRules.ARENA
			var length: float = _archetype.shot_range_px
			if absf(aim.x) > 0.001:
				length = minf(length, ((bounds.end.x if aim.x > 0.0 else bounds.position.x) - global_position.x) / aim.x)
			if absf(aim.y) > 0.001:
				length = minf(length, ((bounds.end.y if aim.y > 0.0 else bounds.position.y) - global_position.y) / aim.y)
			var end: Vector2 = aim * maxf(0.0, length)
			InkArt.dashed(self, aim * 15.0, end, Color(InkArt.RED, 0.43 + progress * 0.45), 1.6 + progress)
	else:
		var shape: PackedVector2Array = InkArt.polygon(4, 20.0, facing.angle() + PI * 0.25)
		draw_colored_polygon(shape, Color("#eadbbd"))
		InkArt.path(self, shape, color, 3.2, true)
		var normal: Vector2 = facing.orthogonal()
		var edge: Vector2 = facing * 15.0
		InkArt.stroke(self, edge + normal * 12.0, edge - normal * 12.0, Color.WHITE if flash > 0.0 else Color("#a16b20"), 5.0)
