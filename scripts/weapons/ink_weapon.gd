class_name InkWeapon
extends Node2D

enum FormState { OPEN, CLOSING, CLOSED }

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/combat/projectile.tscn")

var recipe: WeaponRecipe = RecipeBook.STICK
var blueprint: WeaponRecipe = null
var state: FormState = FormState.OPEN
var stroke_count: int = 1
var heavy_level: int = 0
var tempo_level: int = 0
var reach_level: int = 0
var slot: int = 0
var shots: Node2D

var _cooldown_left: float = 0.0
var _orbit_angle: float = 0.0
var _field_left: float = 0.0
var _field_tick: float = 0.0
var _field_angle: float = 0.0
var _field_center: Vector2 = Vector2.ZERO
var _arc_age: float = 0.0
var _arc_axis: Vector2 = Vector2.RIGHT
var _arc_center: Vector2 = Vector2.ZERO
var _morph: Tween
var _progress: float = 1.0
var _from: PackedVector2Array = PackedVector2Array()
var _to: PackedVector2Array = PackedVector2Array()

@onready var hitbox: HitboxComponent = $Hitbox
@onready var interceptor: Area2D = $ShieldInterceptor
@onready var shield_shape: CollisionShape2D = $ShieldInterceptor/Shape


func _ready() -> void:
	_to = recipe.preview()
	_from = _to.duplicate()
	_cooldown_left = float(slot) * 0.11
	_orbit_angle = float(slot) * TAU / float(InkRules.MAX_SLOTS)


func can_draw() -> bool:
	return state == FormState.OPEN


func thicken() -> void:
	heavy_level += 1
	_refresh_hitbox()


func add_parallel() -> void:
	tempo_level += 1
	queue_redraw()


func extend_strokes() -> void:
	reach_level += 1
	_sync_shield_size()
	queue_redraw()


func add_structural_stroke(target: WeaponRecipe) -> bool:
	if not can_draw() or target == null or target.kind == WeaponRecipe.Kind.STICK or stroke_count >= target.required_strokes:
		return false
	blueprint = target
	stroke_count += 1
	var completed: bool = stroke_count == target.required_strokes
	if completed:
		recipe = target
		state = FormState.CLOSING
	_morph_to(target.preview(stroke_count), completed)
	return true


func _morph_to(next_edges: PackedVector2Array, completed: bool) -> void:
	if _morph != null and _morph.is_valid():
		_morph.kill()
	var previous: PackedVector2Array = _visible_edges()
	_from = previous
	_to = next_edges
	while _from.size() < _to.size():
		var anchor: Vector2 = _from[_from.size() - 1]
		_from.append(anchor)
		_from.append(anchor)
	_progress = 0.0
	_morph = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_morph.tween_method(_animate_edges, 0.0, 1.0, 0.48)
	if completed:
		_morph.tween_callback(_finish_closure)


func _animate_edges(value: float) -> void:
	_progress = value
	queue_redraw()


func _finish_closure() -> void:
	state = FormState.CLOSED
	_cooldown_left = 0.0
	_refresh_hitbox()
	if recipe.kind == WeaponRecipe.Kind.SHIELD:
		_sync_shield_size()
		_sync_shield_pose()
		interceptor.collision_layer = InkRules.SHIELD if recipe.intercepts_projectiles else 0


func _visible_edges() -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for index: int in range(_to.size()):
		points.append(_from[index].lerp(_to[index], _progress))
	return points


func _sync_shield_size() -> void:
	var shape: RectangleShape2D = shield_shape.shape as RectangleShape2D
	shape.size = Vector2.ONE * (22.0 + 16.0 * _extension())


func _refresh_hitbox() -> void:
	hitbox.damage = recipe.damage * (1.0 + float(heavy_level) * 0.25)
	hitbox.knockback = recipe.knockback * (1.0 + float(heavy_level) * 0.13)
	hitbox.bypass_guard = recipe.kind == WeaponRecipe.Kind.RUNE
	hitbox.slow_duration = recipe.slow_duration


func _reach() -> float:
	return recipe.reach * (1.0 + 0.8 * _extension())


func _extension() -> float:
	return 1.0 - pow(0.82, float(reach_level))


func _tempo() -> float:
	return 0.35 + 0.65 * pow(0.82, float(tempo_level))


func _nearest(limit: float) -> Node2D:
	var best: Node2D = null
	var best_distance: float = limit * limit
	for node: Node in get_tree().get_nodes_in_group(&"ink_enemies"):
		var enemy: Node2D = node as Node2D
		var distance: float = global_position.distance_squared_to(enemy.global_position)
		if distance < best_distance:
			best = enemy
			best_distance = distance
	return best


func _physics_process(delta: float) -> void:
	_arc_age = maxf(0.0, _arc_age - delta)
	_cooldown_left = maxf(0.0, _cooldown_left - delta)
	if state != FormState.CLOSING:
		match recipe.kind:
			WeaponRecipe.Kind.STICK:
				_tick_stick()
			WeaponRecipe.Kind.RIFLE:
				_tick_rifle()
			WeaponRecipe.Kind.SHIELD:
				_tick_shield(delta)
			WeaponRecipe.Kind.RUNE:
				_tick_rune(delta)
	queue_redraw()


func _tick_stick() -> void:
	if _cooldown_left > 0.0:
		return
	var enemy: Node2D = _nearest(_reach() + 8.0)
	if enemy == null:
		return
	_arc_axis = global_position.direction_to(enemy.global_position)
	if _arc_axis == Vector2.ZERO:
		_arc_axis = Vector2.RIGHT
	_arc_age = 0.17
	_arc_center = global_position
	_refresh_hitbox()
	hitbox.reset_hits()
	hitbox.strike_circle(global_position, _reach(), _arc_axis, recipe.sweep_half_angle, recipe.sweep_max_hits)
	_cooldown_left = recipe.cooldown * _tempo()


func _tick_rifle() -> void:
	if _cooldown_left > 0.0:
		return
	var enemy: Node2D = _nearest(_reach())
	if enemy == null:
		return
	_refresh_hitbox()
	var bullet: InkProjectile = PROJECTILE_SCENE.instantiate() as InkProjectile
	var direction: Vector2 = global_position.direction_to(enemy.global_position)
	bullet.position = shots.to_local(global_position + direction * 11.0)
	bullet.setup(direction, recipe.projectile_speed, _reach(), hitbox.damage, hitbox.knockback, recipe.penetration, false, recipe.color)
	shots.add_child(bullet)
	_cooldown_left = recipe.cooldown * _tempo()


func _tick_shield(delta: float) -> void:
	_orbit_angle = fposmod(_orbit_angle + delta * recipe.orbit_speed / _tempo(), TAU)
	_sync_shield_pose()
	if _cooldown_left > 0.0:
		return
	_refresh_hitbox()
	hitbox.reset_hits()
	hitbox.strike_circle(interceptor.global_position, _reach(), Vector2.RIGHT)
	_cooldown_left = recipe.cooldown


func _sync_shield_pose() -> void:
	interceptor.position = Vector2.from_angle(_orbit_angle) * recipe.orbit_radius
	interceptor.rotation = _orbit_angle


func _tick_rune(delta: float) -> void:
	if _cooldown_left <= 0.0:
		_field_left = recipe.field_duration
		_field_center = global_position
		_field_tick = 0.0
		_cooldown_left = recipe.cooldown
	if _field_left > 0.0:
		_field_left = maxf(0.0, _field_left - delta)
		_field_angle += delta * 0.73
		_field_tick -= delta
		if _field_tick <= 0.0:
			_refresh_hitbox()
			hitbox.reset_hits()
			hitbox.strike_circle(_field_center, _reach(), Vector2.RIGHT)
			_field_tick = recipe.tick_interval * _tempo()


func _draw() -> void:
	if _arc_age > 0.0:
		var center: Vector2 = to_local(_arc_center)
		var angle: float = _arc_axis.angle()
		var alpha: float = 0.7 * (_arc_age / 0.17)
		draw_arc(center, _reach() - 3.0, angle - recipe.sweep_half_angle, angle + recipe.sweep_half_angle, 26, Color(InkArt.INK, alpha), 3.0 + minf(float(heavy_level), 4.0), true)
		draw_arc(center, _reach() * 0.74, angle - 1.05, angle + 1.05, 18, Color(InkArt.MUTED, alpha * 0.48), 1.5, true)
		var edge: Vector2 = Vector2.from_angle(angle + lerpf(1.34, -1.34, _arc_age / 0.17))
		InkArt.stroke(self, center + edge * 19.0, center + edge * (_reach() * 0.79), Color(InkArt.INK, minf(alpha + 0.24, 1.0)), 4.0 + minf(float(heavy_level), 3.0))
	if state == FormState.CLOSED and recipe.kind == WeaponRecipe.Kind.SHIELD:
		var radius: float = (shield_shape.shape as RectangleShape2D).size.x * sqrt(0.5)
		var corners: PackedVector2Array = InkArt.polygon(4, radius, PI * 0.25 + _orbit_angle, interceptor.position)
		draw_colored_polygon(corners, Color(recipe.color, 0.22))
		InkArt.path(self, corners, recipe.color, 3.5 + minf(float(heavy_level), 3.0), true)
	if _field_left > 0.0:
		var center: Vector2 = to_local(_field_center)
		var alpha: float = minf(_field_left * 2.0, 1.0)
		var corners: PackedVector2Array = InkArt.polygon(8, _reach(), _field_angle, center)
		draw_colored_polygon(corners, Color(recipe.color, alpha * 0.10))
		InkArt.path(self, corners, Color(recipe.color, alpha * 0.65), 2.0, true)
		InkArt.path(self, InkArt.polygon(8, _reach() * 0.82, -_field_angle, center), Color(recipe.color, alpha * 0.28), 1.4, true)
	var frame_center: Vector2 = Vector2((float(slot) - 1.0) * 29.0, 37.0)
	var frame: Rect2 = Rect2(frame_center - Vector2(12.0, 10.0), Vector2(24.0, 20.0))
	draw_rect(frame, Color(InkArt.PAPER, 0.91))
	draw_rect(frame, Color(InkArt.MUTED, 0.75), false, 1.0, true)
	var edges: PackedVector2Array = _visible_edges()
	var icon_color: Color = blueprint.color if blueprint != null else recipe.color
	var width: float = 1.8 + minf(float(heavy_level) * 0.35, 2.0)
	var sketch_scale: Vector2 = Vector2(8.0 + 1.25 * _extension(), 8.0)
	for index: int in range(0, edges.size(), 2):
		var a: Vector2 = frame_center + edges[index] * sketch_scale
		var b: Vector2 = frame_center + edges[index + 1] * sketch_scale
		InkArt.stroke(self, a, b, icon_color, width)
		if tempo_level > 0 and recipe.kind == WeaponRecipe.Kind.STICK and stroke_count == 1:
			InkArt.stroke(self, a + Vector2.UP * 4.0, b + Vector2.UP * 4.0, icon_color, 1.2)
