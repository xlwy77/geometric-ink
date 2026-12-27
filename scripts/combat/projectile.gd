class_name InkProjectile
extends Node2D

const FISH_TURN_RATE := 12.0 # radians per second
const FISH_SCATTER_TIME := 0.07

var axis: Vector2 = Vector2.RIGHT
var speed: float = 800.0
var distance_left: float = 0.0
var contacts_left: int = 1
var hostile: bool = false
var tint: Color = InkArt.TEAL
var confirmed_hit_spark: bool = false
enum Motif { DEFAULT, STAR, FISH, ARROW, BOLT, SPARK }
var motif := Motif.DEFAULT
var lead_star := false
var prey: Node2D
var _age := 0.0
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
	if motif == Motif.FISH:
		_age += delta
		if not is_instance_valid(prey) or prey.is_queued_for_deletion():
			prey = nearest_prey(null)
		if is_instance_valid(prey):
			# A full opening fan can leave a close target inside the fish's
			# turn circle, where it would orbit until the flight expires.
			var toward := prey.global_position - global_position
			if _age >= FISH_SCATTER_TIME or toward.length() <= speed / FISH_TURN_RATE:
				var turn := delta * FISH_TURN_RATE
				axis = axis.rotated(clampf(axis.angle_to(toward), -turn, turn))
				rotation = axis.angle()
		queue_redraw()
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
			var on_block: Callable = collider.get_meta(&"on_block", Callable())
			if on_block.is_valid():
				on_block.call()
			InkSpark.spawn(get_parent(), result["position"], InkArt.PAPER, 13.0)
			queue_free()
			return
		var hurtbox: HurtboxComponent = collider as HurtboxComponent
		if hurtbox != null:
			var impact_position: Vector2 = result["position"]
			var landed: bool = hitbox.strike(hurtbox, impact_position - axis * 24.0)
			if landed and confirmed_hit_spark:
				InkSpark.spawn(get_parent(), hurtbox.global_position, tint, 11.0)
			if landed and motif == Motif.BOLT:
				_split_bolt(impact_position, hurtbox)
			# A negative budget is the bow's unlimited pierce. Hitbox still
			# remembers each struck target for the entire arrow flight.
			if contacts_left >= 0 and (landed or hostile):
				contacts_left -= 1
				if contacts_left <= 0:
					queue_free()
					return
		excluded.append(collider.get_rid())
	global_position = destination
	distance_left -= step
	if distance_left <= 0.0 or not InkRules.ARENA.grow(22.0).has_point(global_position):
		queue_free()


func nearest_prey(skip: Node2D) -> Node2D:
	var best: Node2D
	var limit := INF
	for node in get_tree().get_nodes_in_group(&"ink_enemies"):
		if node == skip or node.is_queued_for_deletion() or not node is Node2D:
			continue
		var d := global_position.distance_squared_to(node.global_position)
		if d < limit:
			best = node
			limit = d
	return best


func _split_bolt(point: Vector2, source: HurtboxComponent) -> void:
	var scene := load(scene_file_path) as PackedScene
	for i in [-1, 0, 1]:
		var child := scene.instantiate() as InkProjectile
		child.motif = Motif.SPARK
		child.position = get_parent().to_local(point)
		child.confirmed_hit_spark = true
		child.setup(axis.rotated(0.54 * i), speed, 135.0, _damage * 0.65, _force, 1, false, tint)
		get_parent().add_child(child)
		child.hitbox.on_effect = hitbox.on_effect
		child.hitbox.hits[source.get_instance_id()] = true


func _draw() -> void:
	match motif:
		Motif.ARROW:
			InkArt.stroke(self, Vector2(-22, 0), Vector2(5, 0), tint, 2.6)
			draw_polyline(PackedVector2Array([Vector2(-3, -5), Vector2(5, 0), Vector2(-3, 5)]), tint, 2.4, true)
			return
		Motif.STAR:
			draw_colored_polygon(GridPatternRecognizer.Sketch.star_outline(10.0 if lead_star else 8.0).slice(0, 10), tint)
			if lead_star:
				draw_circle(Vector2.ZERO, 2.5, InkArt.PAPER)
			return
		Motif.FISH:
			var flap := sin(_age * 28.0) * 3.0
			draw_polyline(PackedVector2Array([Vector2(9, 0), Vector2(1, -5), Vector2(-11, 5 + flap), Vector2(-11, -5 + flap), Vector2(1, 5), Vector2(9, 0)]), tint, 2.5, true)
			return
		Motif.BOLT, Motif.SPARK:
			draw_polyline(PackedVector2Array([Vector2(-20, 5), Vector2(-5, -3), Vector2(-9, 3), Vector2(5, -4)]), tint, 3.6 if motif == Motif.BOLT else 2.1, true)
			return
	if hostile:
		InkArt.stroke(self, Vector2(-30.0, 0.0), Vector2(3.0, 0.0), tint, 4.0)
		InkArt.stroke(self, Vector2(-20.0, 0.0), Vector2(3.0, 0.0), Color("#ffd4b9"), 1.5)
	else:
		var dart: PackedVector2Array = PackedVector2Array([Vector2(7.0, 0.0), Vector2(-8.0, -4.5), Vector2(-8.0, 4.5)])
		draw_colored_polygon(dart, tint)
