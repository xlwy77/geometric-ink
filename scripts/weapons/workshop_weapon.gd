class_name WorkshopWeapon
extends Node2D

const PROJECTILE: PackedScene = preload("res://scenes/combat/projectile.tscn")
const EFFECT_S: float = 0.19

var equipped_form: GridPatternRecognizer.Form = GridPatternRecognizer.Form.EMPTY
var _config: WorkshopSliceConfig
var _profile: WorkshopSliceConfig.CombatProfile
var _shots: Node2D
var _hitbox: HitboxComponent
var _glyph: PackedVector2Array = []
var _sweep_half: float
var _cooldown: float
var _second_left: float
var _fold_axis: Vector2
var _effect_left: float
var _effect_axis: Vector2
var _effect_center: Vector2
var _thickness: int


func _ready() -> void:
	z_index = 1
	_hitbox = HitboxComponent.new()
	_hitbox.collision_layer = InkRules.PLAYER_HIT
	_hitbox.collision_mask = InkRules.ENEMY_HURT
	_hitbox.monitoring = false
	_hitbox.monitorable = false
	add_child(_hitbox)


func equip(config: WorkshopSliceConfig, identified: GridPatternRecognizer.MatchResult, strokes: Array[BoardStroke], shots: Node2D) -> void:
	_config = config
	_shots = shots
	_profile = _config.profile(identified.form)
	equipped_form = identified.form
	_thickness = identified.thickness
	_sweep_half = _config.half_angle(_profile, identified)
	_hitbox.damage = _profile.damage * (1.0 + _config.thick_damage_bonus * _thickness)
	_hitbox.knockback = _profile.knockback * (1.0 + _config.thick_knockback_bonus * _thickness)
	_hitbox.bypass_guard = _profile.mode == WorkshopSliceConfig.Mode.HAMMER
	_glyph = _make_glyph(strokes, identified)
	reset_attack()


func reset_attack() -> void:
	_cooldown = 0.0
	_second_left = 0.0
	_effect_left = 0.0
	_hitbox.reset_hits()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _profile == null:
		return
	var redraw: bool = _effect_left > 0.0
	_effect_left = maxf(0.0, _effect_left - delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	if _second_left > 0.0:
		_second_left -= delta
		if _second_left <= 0.0:
			_sweep(_fold_axis.rotated(deg_to_rad(_profile.offset_deg)), _sweep_half)
	if redraw:
		queue_redraw()
	if _cooldown > 0.0:
		return
	var target: Node2D = _nearest(_profile.reach)
	if target == null:
		return
	var axis: Vector2 = global_position.direction_to(target.global_position)
	if axis == Vector2.ZERO:
		axis = Vector2.RIGHT
	_hitbox.reset_hits()
	match _profile.mode:
		WorkshopSliceConfig.Mode.SWEEP:
			_sweep(axis, _sweep_half)
		WorkshopSliceConfig.Mode.SPLIT_SWEEP:
			_fold_axis = axis
			_second_left = _profile.delay_s
			_sweep(axis.rotated(-deg_to_rad(_profile.offset_deg)), _sweep_half)
		WorkshopSliceConfig.Mode.PROJECTILES:
			_fire(axis)
		WorkshopSliceConfig.Mode.HAMMER:
			_sweep(axis, PI)
	_cooldown = _profile.cooldown


func _nearest(reach: float) -> Node2D:
	var best: Node2D
	var nearest_squared: float = reach * reach
	for node: Node in get_tree().get_nodes_in_group(&"ink_enemies"):
		var enemy: Node2D = node as Node2D
		var squared: float = global_position.distance_squared_to(enemy.global_position)
		if squared < nearest_squared:
			best = enemy
			nearest_squared = squared
	return best


func _sweep(axis: Vector2, half_angle: float) -> void:
	_hitbox.strike_circle(global_position, _profile.reach, axis, half_angle)
	_effect_axis = axis
	_effect_center = global_position
	_effect_left = EFFECT_S
	queue_redraw()


func _fire(axis: Vector2) -> void:
	var degrees: float = 0.0
	for i: int in _profile.shot_count:
		if _profile.shot_count > 1:
			degrees = lerpf(-_profile.spread_deg * 0.5, _profile.spread_deg * 0.5, float(i) / float(_profile.shot_count - 1))
		var direction: Vector2 = axis.rotated(deg_to_rad(degrees))
		var shot: InkProjectile = PROJECTILE.instantiate() as InkProjectile
		shot.position = _shots.to_local(global_position + direction * 11.0)
		shot.setup(direction, _profile.speed, _profile.reach, _hitbox.damage, _hitbox.knockback, _profile.penetration, false, _profile.color)
		_shots.add_child(shot)


func _make_glyph(strokes: Array[BoardStroke], identified: GridPatternRecognizer.MatchResult) -> PackedVector2Array:
	var points: PackedVector2Array = []
	for line: BoardStroke in strokes:
		if line.id in identified.usable_strokes:
			points.append(Vector2(line.a))
			points.append(Vector2(line.b))
	if points.is_empty():
		return points
	var extent: Rect2 = Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		extent = extent.expand(point)
	var center: Vector2 = extent.get_center()
	var scale_factor: float = 22.0 / maxf(maxf(extent.size.x, extent.size.y), 1.0)
	for i: int in points.size():
		points[i] = (points[i] - center) * scale_factor
	return points


func _draw() -> void:
	if _profile == null:
		return
	if _effect_left > 0.0:
		var center: Vector2 = to_local(_effect_center)
		var fade: float = _effect_left / EFFECT_S
		var half_angle: float = PI if _profile.mode == WorkshopSliceConfig.Mode.HAMMER else _sweep_half
		var axis: float = _effect_axis.angle()
		draw_arc(center, _profile.reach, axis - half_angle, axis + half_angle, 48, Color(_profile.color, fade * 0.8), 3.0 + _thickness, true)
		draw_arc(center, _profile.reach * 0.82, axis - half_angle, axis + half_angle, 40, Color(_profile.color, fade * 0.33), 1.5, true)
	var glyph_origin: Vector2 = Vector2(0, 40)
	draw_rect(Rect2(glyph_origin - Vector2(16, 15), Vector2(32, 30)), Color(InkArt.PAPER, 0.95))
	draw_rect(Rect2(glyph_origin - Vector2(16, 15), Vector2(32, 30)), Color(InkArt.MUTED, 0.65), false, 1.0)
	for i: int in range(0, _glyph.size(), 2):
		InkArt.stroke(self, glyph_origin + _glyph[i], glyph_origin + _glyph[i + 1], _profile.color, 2.0 + _thickness * 0.6)
