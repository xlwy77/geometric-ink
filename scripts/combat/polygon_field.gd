extends Node2D
## One cast owns a shared hit list. Only the stationary octagon opens a new
## hit window on each pulse. The active outline is also the collision geometry.

const Form = GridPatternRecognizer.Form
const PANEL_DISTANCE := 60.0
const EDGE_RADIUS := 4.0
const OCTAGON_PULSES := 4
const OCTAGON_SLOW := 0.40

var attack: WorkshopAttack
var defensive := false
var _player: Node2D
var _center: Vector2
var _heading: float
var _age := 0.0
var _pulses := 0
var _outline := PackedVector2Array()
var _hitbox := HitboxComponent.new()
var _guard: Area2D
var _polygon := ConvexPolygonShape2D.new()


static func outline(form: Form, radius: float, heading := 0.0) -> PackedVector2Array:
	match form:
		Form.SQUARE:
			return InkArt.polygon(4, radius, PI * 0.25)
		Form.RECTANGLE:
			return PackedVector2Array([Vector2(PANEL_DISTANCE, -radius).rotated(heading),
				Vector2(PANEL_DISTANCE, radius).rotated(heading)])
		Form.HEXAGON:
			return InkArt.polygon(6, radius, heading)
		Form.OCTAGON:
			return InkArt.polygon(8, radius, heading + PI * 0.125)
	return PackedVector2Array()


func setup(resolved: WorkshopAttack, center: Vector2, axis: Vector2, defend: bool, player: Node2D) -> void:
	attack = resolved
	_center = center
	_player = player
	_heading = axis.angle()
	defensive = attack.form in [Form.SQUARE, Form.RECTANGLE] or (attack.form == Form.HEXAGON and defend)
	_hitbox.monitoring = false
	_hitbox.monitorable = false
	_hitbox.collision_layer = 0
	_hitbox.collision_mask = InkRules.ENEMY_HURT
	_hitbox.damage = attack.damage
	_hitbox.knockback = attack.knockback
	_hitbox.on_effect = attack.report_use
	if attack.form == Form.OCTAGON:
		_hitbox.bypass_guard = true
		_hitbox.slow_duration = OCTAGON_SLOW
	add_child(_hitbox)


func _ready() -> void:
	global_transform = Transform2D(0.0, _center)
	_outline = outline(attack.form, attack.effect_radius, _heading)
	if defensive:
		_open_guard()
	_apply()


func _open_guard() -> void:
	_guard = Area2D.new()
	_guard.monitoring = false
	_guard.collision_layer = InkRules.SHIELD
	_guard.collision_mask = 0
	_guard.set_meta(&"on_block", attack.report_use)
	add_child(_guard)
	# A hollow shield stops incoming fire at its rim. A shot already
	# between the rim and the player can still hit the player.
	for i in _edge_count():
		var start := _outline[i]
		var end := _outline[(i + 1) % _outline.size()]
		var shape := CapsuleShape2D.new()
		shape.radius = EDGE_RADIUS
		shape.height = start.distance_to(end) + EDGE_RADIUS * 2.0
		var edge := CollisionShape2D.new()
		edge.shape = shape
		edge.position = (start + end) * 0.5
		edge.rotation = start.angle_to_point(end) + PI * 0.5
		_guard.add_child(edge)


func _edge_count() -> int:
	return 1 if attack.form == Form.RECTANGLE else _outline.size()


func _physics_process(delta: float) -> void:
	_age += delta
	var follows := attack.form != Form.OCTAGON
	if _age >= attack.guard_time or (follows and (not is_instance_valid(_player) or _player.is_queued_for_deletion())):
		if _guard != null:
			_guard.collision_layer = 0
		queue_free()
		return
	if follows:
		global_position = _player.global_position
	_apply()
	queue_redraw()


func _apply() -> void:
	var progress := _age / attack.guard_time
	match attack.form:
		Form.SQUARE, Form.RECTANGLE:
			for i in _edge_count():
				var a := to_global(_outline[i])
				var b := to_global(_outline[(i + 1) % _outline.size()])
				_hitbox.strike_capsule(a, b, EDGE_RADIUS, global_position, _spark)
		Form.HEXAGON:
			if defensive:
				return
			var radius := lerpf(6.0, attack.effect_radius, minf(1.0, progress / 0.8))
			_outline = outline(attack.form, radius, _heading)
			_strike_polygon()
		Form.OCTAGON:
			_outline = outline(attack.form, attack.effect_radius, _heading + progress * PI * 0.5)
			if progress * OCTAGON_PULSES >= _pulses:
				_pulses += 1
				_hitbox.reset_hits()
				_strike_polygon()


func _strike_polygon() -> void:
	_polygon.points = _outline
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _polygon
	query.transform = global_transform
	query.collision_mask = _hitbox.collision_mask
	query.collide_with_bodies = false
	query.collide_with_areas = true
	for result in get_world_2d().direct_space_state.intersect_shape(query, 96):
		var target := result["collider"] as HurtboxComponent
		if target != null and _hitbox.strike(target, global_position):
			_spark(target.global_position)


func _spark(point: Vector2) -> void:
	InkSpark.spawn(get_parent(), point, attack.color, 12.0)


func _draw() -> void:
	var ink := attack.color
	var progress := _age / attack.guard_time
	if defensive:
		# The white line drains along each edge until the next gap.
		if attack.form == Form.RECTANGLE:
			# The panel has a paper core and two ink rails. Its long face
			# is perpendicular to the cast direction, even after moving.
			var normal := Vector2.from_angle(_heading) * (EDGE_RADIUS - 1.0)
			var corners := PackedVector2Array([_outline[0] + normal, _outline[1] + normal,
				_outline[1] - normal, _outline[0] - normal])
			draw_colored_polygon(corners, Color(ink, 0.52))
			InkArt.path(self, corners, ink, 2.0, true)
		else:
			InkArt.path(self, _outline, ink, EDGE_RADIUS * 2.0, true)
		for i in _edge_count():
			var a := _outline[i]
			var b := _outline[(i + 1) % _outline.size()]
			InkArt.stroke(self, a, a.lerp(b, 1.0 - progress), InkArt.PAPER, 2.0)
		for point in _outline:
			draw_circle(point, EDGE_RADIUS + 1.5, ink)
			draw_circle(point, EDGE_RADIUS - 1.5, InkArt.PAPER)
		return
	var glow := 1.0 - progress
	if attack.form == Form.OCTAGON:
		glow = 1.0 - fmod(progress * OCTAGON_PULSES, 1.0)
		var inner := InkArt.polygon(8, attack.effect_radius * 0.62, -progress * PI * 0.5)
		InkArt.path(self, inner, Color(ink, 0.28 + glow * 0.36), 1.7, true)
		for i in 8:
			draw_circle(_outline[i], 3.6, ink)
			InkArt.stroke(self, _outline[i], _outline[i] * 0.80, Color(ink, 0.68), 2.0)
	draw_colored_polygon(_outline, Color(ink, 0.07 + glow * 0.12))
	InkArt.path(self, _outline, Color(ink, 0.58 + glow * 0.42), 2.6 + glow * 2.0, true)
