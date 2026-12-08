class_name InkProjectile
extends Node2D

var axis: Vector2 = Vector2.RIGHT
var speed: float = 800.0
var distance_left: float = 0.0
var contacts_left: int = 1
var hostile: bool = false
var tint: Color = InkArt.TEAL
var confirmed_hit_spark: bool = false
var _damage: float = 0.0
var _force: float = 0.0

@onready var hitbox: HitboxComponent = $Hitbox


func setup(direction: Vector2, velocity_scalar: float, limit: float, damage: float, force: float, penetration: int, is_hostile: bool, color: Color) -> void:
	axis = direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
	speed = velocity_scalar
	distance_left = limit
	_damage = damage
	_force = force
	contacts_left = penetration
	hostile = is_hostile
	tint = color


func _ready() -> void:
	rotation = axis.angle()
	hitbox.collision_layer = InkRules.ENEMY_SHOT if hostile else InkRules.PLAYER_HIT
	hitbox.collision_mask = (InkRules.PLAYER_HURT | InkRules.SHIELD) if hostile else InkRules.ENEMY_HURT
	hitbox.damage = _damage
	hitbox.knockback = _force
	if hostile:
		z_index = 2


func _physics_process(delta: float) -> void:
	var step: float = minf(distance_left, speed * delta)
	if step <= 0.0:
		queue_free()
		return
	var origin: Vector2 = global_position
	var destination: Vector2 = origin + axis * step
	var excluded: Array[RID] = []
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(origin, destination, hitbox.collision_mask)
	query.collide_with_bodies = false
	query.collide_with_areas = true
	query.hit_from_inside = true
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	while true:
		query.exclude = excluded
		var result: Dictionary = space.intersect_ray(query)
		if result.is_empty():
			break
		var collider: Area2D = result["collider"] as Area2D
		if collider == null:
			break
		if hostile and (collider.collision_layer & InkRules.SHIELD) != 0:
			InkSpark.spawn(get_parent(), result["position"], InkArt.PAPER, 13.0)
			queue_free()
			return
		var hurtbox: HurtboxComponent = collider as HurtboxComponent
		if hurtbox != null:
			var impact_position: Vector2 = result["position"]
			var landed: bool = hitbox.strike(hurtbox, impact_position - axis * 24.0)
			if landed and confirmed_hit_spark:
				InkSpark.spawn(get_parent(), hurtbox.global_position, tint, 11.0)
			if landed or hostile:
				contacts_left -= 1
				if contacts_left <= 0:
					queue_free()
					return
		excluded.append(collider.get_rid())
	global_position = destination
	distance_left -= step
	if distance_left <= 0.0 or not InkRules.ARENA.grow(22.0).has_point(global_position):
		queue_free()


func _draw() -> void:
	if hostile:
		InkArt.stroke(self, Vector2(-30.0, 0.0), Vector2(3.0, 0.0), tint, 4.0)
		InkArt.stroke(self, Vector2(-20.0, 0.0), Vector2(3.0, 0.0), Color("#ffd4b9"), 1.5)
	else:
		var dart: PackedVector2Array = PackedVector2Array([Vector2(7.0, 0.0), Vector2(-8.0, -4.5), Vector2(-8.0, 4.5)])
		draw_colored_polygon(dart, tint)
