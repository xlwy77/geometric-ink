class_name SandboxDummy
extends Node2D

var health: HealthComponent
var _guard: EnemyArchetype
var _facing: Vector2
var _flash_left: float = 0.0


func setup(guard: EnemyArchetype, facing: Vector2) -> void:
	_guard = guard
	_facing = facing


func _ready() -> void:
	add_to_group(&"ink_enemies")
	health = HealthComponent.new()
	health.maximum = 1000.0
	add_child(health)
	health.damaged.connect(_on_damage)
	health.died.connect(_restore)

	var hurtbox: HurtboxComponent = HurtboxComponent.new()
	hurtbox.health = health
	hurtbox.collision_layer = InkRules.ENEMY_HURT
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = hurt_radius()
	if _guard != null:
		hurtbox.guard_facing = _facing
		hurtbox.guard_dot = _guard.guard_dot
		hurtbox.front_damage_scale = _guard.guard_multiplier
	var shape: CollisionShape2D = CollisionShape2D.new()
	shape.shape = circle
	hurtbox.add_child(shape)
	add_child(hurtbox)


func hurt_radius() -> float:
	return 10.0 if _guard == null else _guard.hurt_radius_px


func _on_damage(_amount: float) -> void:
	_flash_left = 0.13
	queue_redraw()


func _restore() -> void:
	# Keep the fixture in place for long comparisons. The fatal hit still
	# reports its actual applied damage before the dummy refills.
	health.current = health.maximum


func _physics_process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left = maxf(0.0, _flash_left - delta)
		queue_redraw()


func _draw() -> void:
	var color: Color = InkArt.RED if _flash_left > 0.0 else InkArt.MUTED
	if _guard == null:
		draw_circle(Vector2.ZERO, 12.0, InkArt.PAPER, true, -1.0, true)
		draw_circle(Vector2.ZERO, 12.0, color, false, 2.0, true)
		draw_circle(Vector2.ZERO, 3.0, color, true, -1.0, true)
	else:
		var radius: float = _guard.hurt_radius_px
		var outline: PackedVector2Array = InkArt.polygon(4, radius, _facing.angle() + PI * 0.25)
		draw_colored_polygon(outline, InkArt.PAPER)
		InkArt.path(self, outline, color, 2.5, true)
		var edge: Vector2 = _facing * radius * 0.72
		var width: Vector2 = _facing.orthogonal() * radius * 0.6
		InkArt.stroke(self, edge - width, edge + width, color, 4.0)
