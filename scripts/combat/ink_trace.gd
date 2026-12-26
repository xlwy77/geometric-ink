extends Node2D
## Shapes are sampled in the local axes of the cast. Both the battle and
## the workshop preview use these segments, including their thickness.
const Form = WorkshopForms.Form

class Frame:
	var segments := PackedVector2Array()
	var radii := PackedFloat32Array()
	var window := 0
	var slow := 0.0
	var pull := false
	var bypass := false

	func line(a: Vector2, b: Vector2, radius: float) -> void:
		segments.append(a)
		segments.append(b)
		radii.append(radius)

	func dot(point: Vector2, radius: float) -> void:
		line(point, point, radius)

	func paint(canvas: CanvasItem, origin: Vector2, scale: float, color: Color, detail := false) -> void:
		for i in radii.size():
			var a := origin + segments[2 * i] * scale
			var b := origin + segments[2 * i + 1] * scale
			var r := maxf(1.0, radii[i] * scale)
			if a.is_equal_approx(b):
				canvas.draw_circle(a, r, Color(color, color.a * 0.23))
				canvas.draw_circle(a, r, color, false, 1.7, true)
				if detail:
					canvas.draw_circle(a, 3.0, color)
			else:
				InkArt.stroke(canvas, a, b, color, 2.0 * r)
				if detail and r > 2.5:
					InkArt.stroke(canvas, a, b, Color(InkArt.PAPER, 0.8), 1.7)


var attack: WorkshopAttack
var _source: Node2D
var _distance: float
var _age := 0.0
var _frame: Frame
var _hitbox := HitboxComponent.new()


func setup(resolved: WorkshopAttack, source: Node2D, axis: Vector2, distance: float) -> void:
	attack = resolved
	_source = source
	_distance = clampf(distance, 0.0, attack.reach)
	global_transform = Transform2D(axis.angle(), source.global_position)
	_hitbox.monitoring = false
	_hitbox.monitorable = false
	_hitbox.collision_layer = 0
	_hitbox.collision_mask = InkRules.ENEMY_HURT
	_hitbox.damage = attack.damage
	_hitbox.knockback = attack.knockback
	_hitbox.on_effect = attack.report_use
	add_child(_hitbox)


func _ready() -> void:
	_advance(0.0)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_source) or _source.is_queued_for_deletion():
		queue_free()
		return
	# Bound displacement even for a greatly enlarged drawing.
	var steps := maxi(1, ceili(delta * attack.reach * 2.0 / (attack.duration * 16.0)))
	for i in steps:
		_age += delta / steps
		_advance(minf(1.0, _age / attack.duration))
		if _age >= attack.duration:
			queue_free()
			break
	queue_redraw()


func _advance(t: float) -> void:
	var frame := sample(attack, t, _distance, to_local(_source.global_position))
	if _frame == null or _frame.window != frame.window:
		_hitbox.reset_hits()
	_frame = frame
	_hitbox.bypass_guard = frame.bypass
	_hitbox.slow_duration = frame.slow
	for i in frame.radii.size():
		var a := to_global(frame.segments[i * 2])
		var b := to_global(frame.segments[i * 2 + 1])
		var origin := _source.global_position
		if frame.pull:
			origin = (a + b) - origin
		if a.is_equal_approx(b):
			_hitbox.strike_circle(a, frame.radii[i], Vector2.RIGHT, PI, 96, _spark)
		else:
			_hitbox.strike_capsule(a, b, frame.radii[i], origin, _spark)


func _spark(point: Vector2) -> void:
	InkSpark.spawn(get_parent(), point, attack.color, 10.0)


func _draw() -> void:
	if _frame != null:
		_frame.paint(self, Vector2.ZERO, 1.0, attack.color, true)


static func sample(weapon: WorkshopAttack, t: float, distance: float, hand: Vector2) -> Frame:
	var frame := Frame.new()
	var reach := weapon.reach
	var forward := Vector2.RIGHT * reach
	var target := Vector2.RIGHT * distance
	var tip := forward * t
	match weapon.form:
		Form.TUNING:
			var spread := sin(TAU * t) * reach * 0.12
			for sign_y in [-1.0, 1.0]:
				var offset := Vector2.DOWN * spread * float(sign_y)
				frame.line(tip + offset, tip * 0.83 - offset * 0.5, 4.0)
		Form.SHEARS:
			var opening := maxf(0.0, 0.88 - t) * 0.99
			frame.window = int(t > 0.88)
			for sign_y in [-1.0, 1.0]:
				frame.line(hand, hand + forward.rotated(opening * float(sign_y)), 6.0)
		Form.HARPOON:
			frame.window = int(t > 0.5)
			frame.pull = frame.window == 1
			var hook := forward * (1.0 - absf(2.0 * t - 1.0)) + hand * maxf(0.0, t * 2.0 - 1.0)
			frame.line(hook, hook + Vector2(-19, -12), 4.5)
			frame.line(hook, hook + Vector2(-19, 12), 4.5)
		Form.FAN:
			var index := mini(4, int(t * 5.0))
			var spoke := forward.rotated((index - 2) * PI / 5.0)
			frame.line(hand, hand + spoke, maxf(5.0, reach * 0.105))
		Form.STAIR:
			frame.window = mini(2, int(t * 3.0))
			frame.slow = 0.32
			frame.dot(forward * ((frame.window + 1.0) / 3.0), reach * 0.21)
		Form.RAKE:
			frame.pull = true
			var bar := forward.lerp(hand, t)
			for i in 4:
				var tooth := bar + Vector2.DOWN * (i - 1.5) * 27.0
				frame.line(tooth, tooth - Vector2.RIGHT * 25.0, 5.0)
		Form.SNARE:
			frame.slow = 0.52
			frame.window = int(t > 0.70)
			var gap := 45.0 * (1.0 - smoothstep(0.0, 0.60, t))
			for sign_x in [-1.0, 1.0]:
				var jaw := target + Vector2.RIGHT * gap * float(sign_x)
				for sign_y in [-1.0, 1.0]:
					frame.line(jaw, jaw + Vector2(22.0 * float(sign_x), 36.0 * float(sign_y)), 6.0)
		Form.SPINDLE:
			frame.window = int(t >= 0.5)
			var spool := forward * 0.95
			frame.line(hand, spool, 4.0)
			frame.line(spool - Vector2.DOWN * 24.0, spool + Vector2.DOWN * 24.0, 5.0)
		Form.SAW:
			var pivot := tip + Vector2.DOWN * sin(t * TAU * 1.5) * 33.0
			for i in 4:
				frame.line(pivot + Vector2((i % 2) * -18.0, (i - 2) * 20.0),
					pivot + Vector2(((i + 1) % 2) * -18.0, (i - 1) * 20.0), 5.0)
		Form.ROTOR:
			frame.window = int(t >= 0.5)
			for i in 4:
				var wing := forward.rotated((t + i * 0.25) * TAU)
				frame.line(hand + wing * 0.20, hand + wing, 4.5)
				frame.line(hand + wing, hand + wing + wing.orthogonal() * 0.32, 4.5)
		Form.SPUR:
			frame.window = int(t >= 0.5)
			var side := -1.0 if frame.window == 0 else 1.0
			var base := hand + Vector2.DOWN * 13.0 * side
			frame.line(base, base + forward * minf(1.0, (t - frame.window * 0.5) * 3.0), 5.0)
	return frame
