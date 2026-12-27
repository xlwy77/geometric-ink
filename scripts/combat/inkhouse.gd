extends Node2D
## Left on the paper. One projectile can spend the shield. The door remains
## active until the house fades or the game clears all effects at wave end.

const SHOT = preload("res://scenes/combat/projectile.tscn")
const HOUSE = preload("res://scripts/progression/crafting/inkhouse_recipe.gd")

var attack: WorkshopAttack
var _guard := Area2D.new()
var _life: float
var _wait := 0.0
var _wall := PackedVector2Array()
var _aim := Vector2.RIGHT


func _ready() -> void:
	# Expire just before a third placement could coexist.
	_life = attack.cooldown * 2 - 0.10
	for i in 5:
		_wall.append((Vector2(HOUSE.WALL[i]) - Vector2(0, 0.5)) * WorkshopAttack.HOUSE_UNIT)
	var polygon := CollisionPolygon2D.new()
	polygon.polygon = _wall
	_guard.monitoring = false
	_guard.collision_layer = InkRules.SHIELD
	_guard.collision_mask = 0
	_guard.set_meta(&"on_block", _intercept)
	_guard.add_child(polygon)
	add_child(_guard)


func _intercept() -> void:
	if _guard.collision_layer == 0:
		return
	_guard.collision_layer = 0
	attack.report_use()
	queue_redraw()


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		_guard.collision_layer = 0
		queue_free()
		return
	_wait -= delta
	if _wait <= 0.0:
		var door := to_global(WorkshopAttack.HOUSE_DOOR)
		var best := attack.reach * attack.reach
		var target: Node2D
		for enemy in get_tree().get_nodes_in_group(&"ink_enemies"):
			if enemy is Node2D and not enemy.is_queued_for_deletion():
				var distance := door.distance_squared_to(enemy.global_position)
				if distance <= best:
					best = distance
					target = enemy
		if target != null:
			_wait = attack.pulse_gap
			# The caster is already moving away. Lead a crossing pursuer a
			# little, without tracking or changing direction after release.
			var aim_at := target.global_position
			if target is CharacterBody2D:
				aim_at += target.velocity * minf(0.22, sqrt(best) / attack.speed * 0.75)
			_aim = door.direction_to(aim_at)
			for ray in attack.rays:
				var bolt := SHOT.instantiate() as InkProjectile
				bolt.position = position + WorkshopAttack.HOUSE_DOOR
				bolt.confirmed_hit_spark = true
				bolt.setup(ray.rotated(_aim.angle()), attack.speed, attack.reach, attack.damage,
						attack.knockback, attack.penetration, false, attack.color)
				get_parent().add_child(bolt)
				bolt.hitbox.on_effect = attack.report_use
	modulate.a = minf(1.0, _life * 3)
	queue_redraw()


func _draw() -> void:
	var shield := _guard.collision_layer != 0
	draw_colored_polygon(_wall, Color("#cce5d4") if shield else Color(InkArt.PAPER, 0.8))
	for i in attack.widths.size():
		InkArt.stroke(self, attack.endpoints[2 * i], attack.endpoints[2 * i + 1],
				attack.color if shield else InkArt.MUTED, attack.widths[i])
	draw_rect(Rect2(-4, 5, 8, 12), attack.color)
	if _wait > attack.pulse_gap - 0.12:
		InkArt.stroke(self, WorkshopAttack.HOUSE_DOOR, WorkshopAttack.HOUSE_DOOR + _aim * 12, InkArt.TEAL, 4)
