class_name WorkshopWeapon
extends Node2D

const PROJECTILE: PackedScene = preload("res://scenes/combat/projectile.tscn")
const TRAIL_S: float = 0.22
const CATCH_S: float = 0.13
const SECONDARY_OFFSET := Vector2(-3.0, -7.0)
const SECONDARY_READY_S := 0.14

class Trail extends RefCounted:
	var center: Vector2
	var angle: float
	var half: float
	var sweep_trace: bool
	var left: float = TRAIL_S

class Flight extends RefCounted:
	var reference: Transform2D
	var position: Vector2
	var progress: float
	var spin: float
	var returning: bool
	var catch_spin: float

class FlightMark extends RefCounted:
	var from: Vector2
	var to: Vector2
	var returning: bool
	var left: float = TRAIL_S

var attack: WorkshopAttack
var equipped_form: GridPatternRecognizer.Form = GridPatternRecognizer.Form.EMPTY
var _shots: Node2D
var _hitbox: HitboxComponent
var wielder: InkPlayer
var _cooldown: float
var _age: float = -1.0
var _next_beat: int
var _axis: Vector2 = Vector2.RIGHT
var _trails: Array[Trail] = []
var _flight: Flight
var _flight_marks: Array[FlightMark] = []
var _catch_left: float
var _hand: Transform2D
var _last_center: Vector2
var _secondary := false
var _delay_first_attack := false


func _ready() -> void:
	z_index = 1
	_hitbox = HitboxComponent.new()
	_hitbox.collision_layer = InkRules.PLAYER_HIT
	_hitbox.collision_mask = InkRules.ENEMY_HURT
	_hitbox.monitoring = false
	_hitbox.monitorable = false
	add_child(_hitbox)


func equip(config: WorkshopSliceConfig, identified: GridPatternRecognizer.MatchResult, strokes: Array[BoardStroke], shots: Node2D) -> void:
	equip_attack(WorkshopAttack.resolve(config, identified, strokes), shots)


func equip_attack(resolved: WorkshopAttack, shots: Node2D) -> void:
	attack = resolved
	_shots = shots
	equipped_form = attack.form if attack != null else GridPatternRecognizer.Form.EMPTY
	if attack != null:
		_hitbox.damage = attack.damage
		_hitbox.knockback = attack.knockback
		_hitbox.bypass_guard = attack.mode == WorkshopSliceConfig.Mode.HAMMER
	reset_attack()


func set_secondary(value: bool) -> void:
	_secondary = value
	_delay_first_attack = value
	# A second grip shifts the weapon node itself. Targeting, swept ink,
	# muzzle, hammer impact and returning ink all use this same origin.
	position = SECONDARY_OFFSET if value else Vector2.ZERO


func grip_position() -> Vector2:
	return to_global(_hand.origin)


func reset_attack() -> void:
	_cooldown = 0.0
	_delay_first_attack = _secondary
	_age = -1.0
	_next_beat = 0
	_trails.clear()
	_flight = null
	_flight_marks.clear()
	_catch_left = 0.0
	_last_center = global_position
	_hitbox.reset_hits()
	_set_pose(-1.0)


func _physics_process(delta: float) -> void:
	if attack == null:
		return
	for i: int in range(_trails.size() - 1, -1, -1):
		var trail: Trail = _trails[i]
		trail.left -= delta
		if trail.left <= 0.0:
			_trails.remove_at(i)
	for i: int in range(_flight_marks.size() - 1, -1, -1):
		var mark: FlightMark = _flight_marks[i]
		mark.left -= delta
		if mark.left <= 0.0:
			_flight_marks.remove_at(i)
	_cooldown = maxf(0.0, _cooldown - delta)
	_catch_left = maxf(0.0, _catch_left - delta)
	if _flight != null:
		_advance_flight(delta)
	var pose_age: float = -1.0
	if _age >= 0.0:
		var before: float = _age
		_age += delta
		pose_age = _age
		if attack.mode == WorkshopSliceConfig.Mode.SWEEP:
			_sweep_step(before, _age, delta)
		while attack.mode != WorkshopSliceConfig.Mode.SWEEP and has_pending_beat() and _age >= attack.beats[_next_beat].at:
			var beat: WorkshopAttack.Beat = attack.beats[_next_beat]
			_strike(beat)
			# Draw the exact contact pose on the frame that generated the hit.
			pose_age = beat.at
			_next_beat += 1
		if _age >= attack.action_duration():
			_age = -1.0
	if _age < 0.0 and _cooldown <= 0.0 and _flight == null and _catch_left <= 0.0:
		var target: Node2D = _nearest(attack.acquisition_reach())
		if target == null:
			_delay_first_attack = _secondary
		elif _delay_first_attack:
			_delay_first_attack = false
			_cooldown = minf(SECONDARY_READY_S, attack.cooldown * 0.4)
		else:
			var direction: Vector2 = global_position.direction_to(target.global_position)
			if not direction.is_zero_approx():
				_axis = direction
			_hitbox.reset_hits()
			_next_beat = 0
			_age = 0.0
			pose_age = 0.0
			_cooldown = attack.cooldown
	if _age < 0.0 and _flight == null and _catch_left <= 0.0 and is_instance_valid(wielder) and not wielder.drive.is_zero_approx():
		_axis = wielder.drive.normalized()
	_last_center = global_position
	_set_pose(pose_age)


func has_pending_beat() -> bool:
	return attack != null and _age >= 0.0 and _next_beat < attack.beats.size()


func has_trails() -> bool:
	return not _trails.is_empty() or not _flight_marks.is_empty()


func is_in_flight() -> bool:
	return _flight != null


func is_returning() -> bool:
	return _flight != null and _flight.returning


func _set_pose(age: float) -> void:
	if attack != null:
		var catch_distance: float = _flight.position.distance_to(_catch_point()) if is_returning() else INF
		var catch: bool = _catch_left > 0.0 or catch_distance < 72.0
		var grip: Transform2D = attack.reference_pose(age)
		var effort: float = attack.effort_at(age)
		var catch_weight := 0.0
		if catch:
			var blend: float = _catch_left / CATCH_S if _catch_left > 0.0 else 1.0 - catch_distance / 72.0
			catch_weight = smoothstep(0.0, 1.0, blend)
			grip = grip.interpolate_with(attack.catch_pose(), catch_weight)
			effort = blend if _catch_left > 0.0 else -blend
		var rest_angle := 0.0
		if _secondary:
			# Separate even identical idle silhouettes. Fade the angle away
			# before the first contact and restore it only during recovery.
			var rest := 1.0
			if age >= 0.0 and age < attack.action_duration():
				rest = 1.0 - smoothstep(0.0, attack.beats[0].at, age)
				rest += smoothstep(attack.beats[-1].at + attack.sweep_time, attack.action_duration(), age)
			rest_angle = 0.72 * rest * (1.0 - catch_weight)
		var aim := Transform2D(_axis.angle() + rest_angle, Vector2.ZERO)
		if attack.action == WorkshopSliceConfig.Action.HAMMER_SLAM and _axis.x < 0.0:
			aim *= Transform2D.FLIP_Y
		_hand = aim * grip
		if is_instance_valid(wielder) and wielder.rack.main_hand == self:
			var gesture: InkPlayer.WorkshopGesture = InkPlayer.WorkshopGesture.IDLE
			if attack.action == WorkshopSliceConfig.Action.HAMMER_SLAM:
				gesture = InkPlayer.WorkshopGesture.HAMMER_SLAM
			elif catch:
				gesture = InkPlayer.WorkshopGesture.CATCH
			elif age >= 0.0 and age < attack.action_duration():
				match attack.action:
					WorkshopSliceConfig.Action.TIP_CAST, WorkshopSliceConfig.Action.WIDE_CAST:
						gesture = InkPlayer.WorkshopGesture.SHOT
					WorkshopSliceConfig.Action.SLAM:
						gesture = InkPlayer.WorkshopGesture.SLAM
					WorkshopSliceConfig.Action.THROW:
						gesture = InkPlayer.WorkshopGesture.THROW
					_:
						gesture = InkPlayer.WorkshopGesture.SWEEP
			var hand_point := to_global(_hand.origin)
			var handle_vector := to_global(_hand * attack.hammer_handle) - hand_point
			wielder.set_workshop_pose(hand_point, _axis, gesture, effort, handle_vector)
	elif is_instance_valid(wielder) and wielder.rack.main_hand == self:
		wielder.clear_workshop_hand()
	queue_redraw()


func _nearest(reach: float) -> Node2D:
	var best: Node2D
	var nearest_squared := INF
	for node: Node in get_tree().get_nodes_in_group(&"ink_enemies"):
		var enemy: Node2D = node as Node2D
		if enemy == null or enemy.is_queued_for_deletion():
			continue
		var squared: float = global_position.distance_squared_to(enemy.global_position)
		if squared >= nearest_squared:
			continue
		var hurt_radius: float = enemy.call(&"hurt_radius") if enemy.has_method(&"hurt_radius") else 0.0
		if squared > (reach + hurt_radius) * (reach + hurt_radius):
			continue
		if attack.mode == WorkshopSliceConfig.Mode.HAMMER or attack.mode == WorkshopSliceConfig.Mode.PROJECTILES:
			var impact := attack.beats[0].origin.length()
			var minimum := impact - attack.reach if attack.mode == WorkshopSliceConfig.Mode.HAMMER else impact
			if sqrt(squared) + hurt_radius < minimum:
				continue
		best = enemy
		nearest_squared = squared
	return best


func _strike(beat: WorkshopAttack.Beat) -> void:
	var center: Vector2 = global_position + beat.origin.rotated(_axis.angle())
	if attack.mode == WorkshopSliceConfig.Mode.PROJECTILES:
		_fire(center)
		return
	if attack.mode == WorkshopSliceConfig.Mode.BOOMERANG:
		_flight = Flight.new()
		_flight.reference = Transform2D(_axis.angle(), global_position)
		_flight.position = center
		_flight.spin = _axis.angle()
		_strike_ink(Transform2D(_flight.spin, center), attack.flight_ink, center)
		return
	var sweep_axis: Vector2 = _axis.rotated(beat.offset)
	_hitbox.strike_circle(center, attack.reach, sweep_axis, beat.half_angle, 96, _spark)
	var trail: Trail = Trail.new()
	trail.center = center
	trail.angle = sweep_axis.angle()
	trail.half = beat.half_angle
	_trails.append(trail)


func _sweep_step(before: float, after: float, delta: float) -> void:
	var start: float = attack.beats[0].at
	var end: float = start + attack.sweep_time
	if after < start or before >= end:
		return
	_next_beat = 1
	var t0: float = maxf(before, start)
	var t1: float = minf(after, end)
	var c0: Vector2 = _last_center.lerp(global_position, clampf((t0 - before) / delta, 0.0, 1.0))
	var c1: Vector2 = _last_center.lerp(global_position, clampf((t1 - before) / delta, 0.0, 1.0))
	var angle0: float = attack.sweep_angle(t0) + _axis.angle()
	var angle1: float = attack.sweep_angle(t1) + _axis.angle()
	# Substep fast tip travel (and player translation) using the transformed
	# live strokes, so the interior is not an invisible full-radius sector.
	var samples: int = maxi(1, ceili((absf(angle1 - angle0) * attack.reach + c0.distance_to(c1)) / 5.0))
	for i: int in range(samples + 1):
		var fraction: float = float(i) / float(samples)
		var angle: float = lerpf(angle0, angle1, fraction)
		var center: Vector2 = c0.lerp(c1, fraction)
		var pose: Transform2D = Transform2D(angle, center + Vector2.from_angle(angle) * WorkshopAttack.GRIP_RADIUS)
		_strike_ink(pose, attack.endpoints, center)
	var trail: Trail = Trail.new()
	trail.center = c1
	trail.angle = (angle0 + angle1) * 0.5 + attack.sweep_edge_angle
	trail.half = absf(angle1 - angle0) * 0.5
	trail.sweep_trace = true
	_trails.append(trail)


func _catch_point() -> Vector2:
	return global_position + attack.flight_point(0.0).rotated(_axis.angle())


func _advance_flight(delta: float) -> void:
	var old: Vector2 = _flight.position
	var old_spin := _flight.spin
	var old_progress := _flight.progress
	var returning: bool = _flight.returning
	var catch_point := _catch_point()
	if not returning:
		_flight.progress = minf(1.0, _flight.progress + attack.speed * delta / (attack.reach - attack.flight_radius))
		_flight.position = _flight.reference * attack.flight_point(_flight.progress)
		_flight.spin = _axis.angle() + attack.flight_spin(_flight.progress)
		_flight.returning = _flight.progress >= 1.0
		if _flight.returning:
			var return_time := _flight.position.distance_to(catch_point) / attack.return_speed
			_flight.catch_spin = WorkshopAttack.spin_to_bearing(_flight.spin, _axis.angle(), return_time)
	else:
		# Track the live hand. The last airborne pose and the new held pose
		# coincide at every endpoint, even if the player moved after release.
		var distance := old.distance_to(catch_point)
		var fraction := minf(1.0, attack.return_speed * delta / distance) if distance > 0.0 else 1.0
		_flight.position = old.lerp(catch_point, fraction)
		_flight.spin = lerpf(old_spin, _flight.catch_spin, fraction)
	var travel := old.distance_to(_flight.position) + attack.flight_radius * absf(_flight.spin - old_spin)
	if not returning:
		travel += TAU * absf(attack.flight_bend) * (_flight.progress - old_progress)
	# Substep the rotating strokes themselves so gaps in a fold stay open.
	var samples := maxi(1, ceili(travel / 3.0))
	for i: int in range(1, samples + 1):
		var t := float(i) / float(samples)
		var pose: Transform2D
		if returning:
			pose = Transform2D(lerpf(old_spin, _flight.spin, t), old.lerp(_flight.position, t))
		else:
			pose = _flight.reference * attack.flight_pose(lerpf(old_progress, _flight.progress, t))
		_strike_ink(pose, attack.flight_ink, pose.origin)
	var mark: FlightMark = FlightMark.new()
	mark.from = old
	mark.to = _flight.position
	mark.returning = returning
	_flight_marks.append(mark)
	if returning and _flight.position.is_equal_approx(catch_point):
		_flight = null
		_catch_left = CATCH_S


func _strike_ink(pose: Transform2D, ink: PackedVector2Array, source: Vector2) -> void:
	for i: int in attack.widths.size():
		_hitbox.strike_capsule(pose * ink[2 * i], pose * ink[2 * i + 1], attack.widths[i] * 0.5, source, _spark)


func _spark(point: Vector2) -> void:
	InkSpark.spawn(_shots, point, attack.color, 12.0)


func _fire(center: Vector2) -> void:
	for ray: Vector2 in attack.rays:
		var direction: Vector2 = ray.rotated(_axis.angle())
		var shot: InkProjectile = PROJECTILE.instantiate() as InkProjectile
		shot.position = _shots.to_local(center)
		shot.confirmed_hit_spark = true
		shot.setup(direction, attack.speed, attack.reach, attack.damage, attack.knockback, attack.penetration, false, attack.color)
		_shots.add_child(shot)


func _draw() -> void:
	if attack == null:
		return
	for trail: Trail in _trails:
		var center: Vector2 = to_local(trail.center)
		var fade: float = clampf(trail.left / TRAIL_S, 0.0, 1.0)
		var from: float = trail.angle - trail.half
		var to: float = trail.angle + trail.half
		if trail.sweep_trace:
			if trail.half > 0.0001:
				draw_arc(center, attack.reach, from, to, 12, Color(attack.color, fade * 0.75), 2.6, true)
				if attack.action == WorkshopSliceConfig.Action.WHIP:
					draw_arc(center, attack.reach * 0.86, from, to, 10, Color(attack.color, fade * 0.28), 1.6, true)
			continue
		draw_arc(center, attack.reach, from, to, 48, Color(attack.color, fade * 0.85), 2.8, true)
		draw_arc(center, attack.reach * 0.80, from, to, 36, Color(attack.color, fade * 0.30), 1.5, true)
		if attack.action == WorkshopSliceConfig.Action.WHIP:
			draw_arc(center, attack.reach * 0.63, from, to, 28, Color(attack.color, fade * 0.22), 1.5, true)
		if trail.half < PI:
			for angle: float in [from, to]:
				InkArt.stroke(self, center, center + Vector2.from_angle(angle) * attack.reach, Color(attack.color, fade * 0.25), 1.2)
		else:
			draw_circle(center, 4.0, Color(attack.color, fade * 0.65), false, 1.8, true)
	for mark: FlightMark in _flight_marks:
		var fade: float = clampf(mark.left / TRAIL_S, 0.0, 1.0)
		InkArt.stroke(self, to_local(mark.from), to_local(mark.to),
			Color(attack.color, fade * (0.32 if mark.returning else 0.58)), 2.6 if mark.returning else 4.0)
	if _flight != null:
		if _flight.returning:
			InkArt.dashed(self, to_local(_flight.position), to_local(_catch_point()), Color(attack.color, 0.54), 1.5, 5.0, 4.0)
		_draw_ink(Transform2D(_flight.spin, to_local(_flight.position)), attack.flight_ink)
		return
	_draw_ink(_hand, attack.endpoints)
	draw_circle(_hand.origin, 2.8, InkArt.INK, true, -1.0, true)


func _draw_ink(pose: Transform2D, points: PackedVector2Array) -> void:
	for i: int in attack.widths.size():
		InkArt.stroke(self, pose * points[i * 2], pose * points[i * 2 + 1], InkArt.PAPER, attack.widths[i] + WorkshopAttack.PAPER_RIM)
	for i: int in attack.widths.size():
		InkArt.stroke(self, pose * points[i * 2], pose * points[i * 2 + 1], attack.color, attack.widths[i])
