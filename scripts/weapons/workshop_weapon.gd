class_name WorkshopWeapon
extends Node2D

const InkTrace = preload("res://scripts/combat/ink_trace.gd")
const PolygonField = preload("res://scripts/combat/polygon_field.gd")
const Inkhouse = preload("res://scripts/combat/inkhouse.gd")
const Field = preload("res://scripts/combat/sketch_field.gd")
const PROJECTILE: PackedScene = preload("res://scenes/combat/projectile.tscn")
const TRAIL_S: float = 0.22
const CATCH_S: float = 0.13
const SECONDARY_OFFSET := Vector2(-3.0, -7.0)
const SECONDARY_READY_S := 0.14
const HAMMER_TURN_SPEED := PI # radians per second, only while lifting

class Trail extends RefCounted:
	var center: Vector2
	var angle: float
	var half: float
	var radius: float
	var sweep_trace: bool
	var left: float = TRAIL_S

class Flight extends RefCounted:
	var reference: Transform2D
	var position: Vector2
	var progress: float
	var spin: float
	var returning: bool
	var catch_spin: float
	var scale := 1.0

	func pose() -> Transform2D:
		return Transform2D(spin, position).scaled_local(Vector2.ONE * scale)

class FlightMark extends RefCounted:
	var from: Vector2
	var to: Vector2
	var returning: bool
	var left: float = TRAIL_S

var attack: WorkshopAttack
var equipped_form: GridPatternRecognizer.Form = GridPatternRecognizer.Form.EMPTY
var _target_distance: float
var _windup_target: Node2D
var _shots: Node2D
var _hitbox: HitboxComponent
var wielder: InkPlayer
var _cooldown: float
var _age: float = -1.0
var _next_beat: int
var _axis: Vector2 = Vector2.RIGHT
var _hammer_left := false
var _defensive := false
var _travel := 0.0
var _trails: Array[Trail] = []
var _flight: Flight
var _flight_marks: Array[FlightMark] = []
var _catch_left: float
var _hand: Transform2D
var _last_center: Vector2
var _secondary := false
var _mount := 0
var _delay_first_attack := false
var _guard: Area2D
var _guard_left := 0.0
var _grip := Vector2.ZERO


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
	_hitbox.on_effect = attack.report_use if attack != null else Callable()
	if attack != null:
		_hitbox.damage = attack.damage
		_hitbox.knockback = attack.knockback
		_hitbox.bypass_guard = attack.mode == WorkshopSliceConfig.Mode.HAMMER
	reset_attack()


func set_mount(index: int) -> void:
	_mount = index
	_secondary = index != 0
	_delay_first_attack = _secondary
	# Two hand grips, followed by floating ink sockets behind the shoulders.
	# Targeting, contact, muzzle, flight and return all use this same origin.
	position = [Vector2.ZERO, SECONDARY_OFFSET, Vector2(-23, -25), Vector2(23, -25)][index]
	z_index = 1 if index < 2 else 0


func grip_position() -> Vector2:
	return to_global(_grip)


func reset_attack() -> void:
	_travel = 0.0
	_defensive = false
	_close_guard()
	_windup_target = null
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
	if _guard != null:
		_guard_left -= delta
		if _guard_left <= 0.0:
			_close_guard()
	_cooldown = maxf(0.0, _cooldown - delta)
	_catch_left = maxf(0.0, _catch_left - delta)
	if _flight != null:
		_advance_flight(delta)
	var pose_age: float = -1.0
	if _age >= 0.0:
		var before: float = _age
		if attack.action == WorkshopSliceConfig.Action.HAMMER_SLAM and before < attack.hammer_raised_at:
			# Prefer enemies near the projected head, never extend the handle.
			# The downswing locks the bearing, leaving time to steer the blow.
			var prey := _nearest(attack.acquisition_reach(), _impact_offset())
			if prey != null:
				var aim := prey.global_position - global_position
				var turn := HAMMER_TURN_SPEED * minf(delta, attack.hammer_raised_at - before)
				if not aim.is_zero_approx():
					_axis = Vector2.from_angle(rotate_toward(_axis.angle(), aim.angle(), turn))
		if has_pending_beat() and is_instance_valid(_windup_target) and not _windup_target.is_queued_for_deletion():
			var toward := _windup_target.global_position - global_position
			_target_distance = toward.length()
			if not toward.is_zero_approx():
				_axis = toward.normalized()
		_age += delta
		pose_age = _age
		if attack.mode in [WorkshopSliceConfig.Mode.SWEEP, WorkshopSliceConfig.Mode.THRUST]:
			_sweep_step(before, _age, delta)
			var end := attack.beats[0].at + attack.sweep_time
			if attack.mode == WorkshopSliceConfig.Mode.THRUST and before < end and _age >= end:
				pose_age = end
		while attack.mode not in [WorkshopSliceConfig.Mode.SWEEP, WorkshopSliceConfig.Mode.THRUST] and has_pending_beat() and _age >= attack.beats[_next_beat].at:
			var beat: WorkshopAttack.Beat = attack.beats[_next_beat]
			_strike(beat)
			# Draw the exact contact pose on the frame that generated the hit.
			pose_age = beat.at
			_next_beat += 1
		if _age >= attack.action_duration():
			_age = -1.0
	var building := attack.form == GridPatternRecognizer.Form.INKHOUSE
	if building:
		_travel = minf(_travel + global_position.distance_to(_last_center), WorkshopAttack.HOUSE_STEP)
	if _age < 0.0 and _cooldown <= 0.0 and _flight == null and _catch_left <= 0.0 \
			and (not building or (_travel >= WorkshopAttack.HOUSE_STEP and not global_position.is_equal_approx(_last_center))):
		var guarding := attack.mode == WorkshopSliceConfig.Mode.POLYGON and attack.form != GridPatternRecognizer.Form.OCTAGON
		var target: Node2D = _nearest(520.0 if guarding else attack.acquisition_reach())
		if target == null and not guarding and not building and attack.form != GridPatternRecognizer.Form.RING:
			_delay_first_attack = _secondary
		elif _delay_first_attack:
			_delay_first_attack = false
			_cooldown = minf(SECONDARY_READY_S * _mount, attack.cooldown * (0.2 + _mount * 0.2))
		else:
			if attack.form in [GridPatternRecognizer.Form.CANE, GridPatternRecognizer.Form.STAR]:
				_windup_target = target
			var toward := target.global_position - global_position if target != null else Vector2.ZERO
			_target_distance = toward.length()
			var direction := toward.normalized()
			if not direction.is_zero_approx():
				_axis = direction
			_hammer_left = _axis.x < 0.0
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


func ink_in_hand() -> bool:
	return attack != null and _flight == null and not (
		attack.mode in [WorkshopSliceConfig.Mode.LOB, WorkshopSliceConfig.Mode.DRIFT]
		and _cooldown > 0.0 and _next_beat > 0)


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
				rest += smoothstep(attack.beats[-1].at + attack.sweep_time + attack.guard_time, attack.action_duration(), age)
			rest_angle = (-0.72 if _mount == 2 else 0.72) * rest * (1.0 - catch_weight)
		var aim := Transform2D(_axis.angle() + rest_angle, Vector2.ZERO)
		# Do not flip the raised head when assisted aim crosses vertical.
		var faces_left := _hammer_left if attack.action == WorkshopSliceConfig.Action.HAMMER_SLAM and age >= 0.0 else _axis.x < 0.0
		if attack.action in [WorkshopSliceConfig.Action.HAMMER_SLAM, WorkshopSliceConfig.Action.CHOP] and faces_left:
			aim *= Transform2D.FLIP_Y
		_hand = aim * grip
		_grip = _hand * attack.grip_local
		if attack.mode == WorkshopSliceConfig.Mode.THRUST:
			# The telescoping shaft advances independently of the fist.
			_grip = _hand.origin.limit_length(WorkshopAttack.GRIP_RADIUS)
		if _guard != null:
			_guard.transform = _hand
		if is_instance_valid(wielder) and wielder.rack.main_hand == self:
			var gesture: InkPlayer.WorkshopGesture = InkPlayer.WorkshopGesture.IDLE
			if attack.action == WorkshopSliceConfig.Action.HAMMER_SLAM:
				gesture = InkPlayer.WorkshopGesture.HAMMER_SLAM
			elif catch:
				gesture = InkPlayer.WorkshopGesture.CATCH
			elif age >= 0.0 and age < attack.action_duration():
				match attack.action:
					WorkshopSliceConfig.Action.TIP_CAST, WorkshopSliceConfig.Action.WIDE_CAST, WorkshopSliceConfig.Action.INSCRIBE:
						gesture = InkPlayer.WorkshopGesture.SHOT
					WorkshopSliceConfig.Action.THRUST, WorkshopSliceConfig.Action.OPEN:
						gesture = InkPlayer.WorkshopGesture.THRUST
					WorkshopSliceConfig.Action.SLAM, WorkshopSliceConfig.Action.CHOP:
						gesture = InkPlayer.WorkshopGesture.SLAM
					WorkshopSliceConfig.Action.THROW:
						gesture = InkPlayer.WorkshopGesture.THROW
					_:
						gesture = InkPlayer.WorkshopGesture.SWEEP
			var hand_point := grip_position()
			var handle_vector := to_global(_hand * attack.hammer_handle) - to_global(_hand.origin)
			wielder.set_workshop_pose(hand_point, _axis, gesture, effort, handle_vector)
	elif is_instance_valid(wielder) and wielder.rack.main_hand == self:
		wielder.clear_workshop_hand()
	queue_redraw()


func _impact_offset() -> Vector2:
	return attack.beats[0].origin.rotated(_axis.angle())


func _nearest(reach: float, preferred_offset := Vector2.ZERO) -> Node2D:
	var best: Node2D
	var return_target: Node2D
	var return_score := INF
	var nearest_squared := INF
	var inner := attack.minimum_reach()
	for node: Node in get_tree().get_nodes_in_group(&"ink_enemies"):
		var enemy: Node2D = node as Node2D
		if enemy == null or enemy.is_queued_for_deletion():
			continue
		var offset := enemy.global_position - global_position
		var score := preferred_offset.distance_squared_to(offset)
		if score >= nearest_squared:
			continue
		var squared := offset.length_squared()
		var hurt_radius: float = enemy.call(&"hurt_radius") if enemy.has_method(&"hurt_radius") else 0.0
		# A fish travels along a curve, so its path budget cannot also
		# promise a hit on a target just grazing the outer range circle.
		var outer := reach if attack.form == GridPatternRecognizer.Form.FISH else reach + hurt_radius
		if squared > outer * outer:
			continue
		if inner > hurt_radius and squared < (inner - hurt_radius) * (inner - hurt_radius):
			# Prefer a target in front of the release point. The rotating
			# return can still clip a closer target as the thrower moves.
			if attack.mode == WorkshopSliceConfig.Mode.BOOMERANG and score < return_score:
				return_target = enemy
				return_score = score
			continue
		if attack.mode in [WorkshopSliceConfig.Mode.HAMMER, WorkshopSliceConfig.Mode.PROJECTILES, WorkshopSliceConfig.Mode.PULSE]:
			var impact := attack.beats[0].origin.length()
			var minimum := impact - attack.reach if attack.mode == WorkshopSliceConfig.Mode.HAMMER else impact + attack.star_radius
			# A pulse tests the direction to the hurtbox center. A target
			# behind the pupil cannot be hit even if its rim overlaps it.
			var margin := 0.0 if attack.mode == WorkshopSliceConfig.Mode.PULSE else hurt_radius
			if sqrt(squared) + margin < minimum:
				continue
		best = enemy
		nearest_squared = score
	return best if best != null else return_target


func _strike(beat: WorkshopAttack.Beat) -> void:
	_windup_target = null
	if attack.form == GridPatternRecognizer.Form.INKHOUSE:
		_travel = 0.0
		var house := Inkhouse.new()
		house.attack = attack
		house.position = _shots.to_local(global_position)
		_shots.add_child(house)
		return
	var center: Vector2 = global_position + beat.origin.rotated(_axis.angle())
	if attack.mode == WorkshopSliceConfig.Mode.TRACE:
		var trace := InkTrace.new()
		trace.setup(attack, self, _axis, _target_distance)
		_shots.add_child(trace)
		return
	if attack.mode == WorkshopSliceConfig.Mode.POLYGON:
		var field := PolygonField.new()
		field.setup(attack, center, _axis, _defensive, self)
		_shots.add_child(field)
		_defensive = not _defensive
		return
	if attack.mode == WorkshopSliceConfig.Mode.PROJECTILES:
		_fire(center)
		return
	if attack.mode == WorkshopSliceConfig.Mode.BOOMERANG:
		_flight = Flight.new()
		_flight.reference = Transform2D(_axis.angle(), global_position)
		_flight.position = center
		_flight.spin = _axis.angle()
		_flight.scale = attack.held_scale
		_strike_ink(_flight.pose(), attack.flight_ink, center)
		return
	if attack.mode in [WorkshopSliceConfig.Mode.LOB, WorkshopSliceConfig.Mode.DRIFT, WorkshopSliceConfig.Mode.CANE]:
		var field := Field.new()
		var distance := attack.reach
		if attack.mode == WorkshopSliceConfig.Mode.LOB:
			distance = clampf(_target_distance - beat.origin.x, -beat.origin.x, attack.reach)
		if attack.mode == WorkshopSliceConfig.Mode.CANE:
			center += _axis * minf(_target_distance, attack.reach)
			distance = 0.0
		field.setup(attack, center, _axis, distance)
		_shots.add_child(field)
		return
	if attack.mode == WorkshopSliceConfig.Mode.CANOPY:
		_open_guard()
	if attack.mode == WorkshopSliceConfig.Mode.CLEAVE:
		var end := center + _axis * attack.cleave_end.x
		var start := center + _axis * WorkshopAttack.GRIP_RADIUS
		_hitbox.strike_capsule(start, end, attack.effect_radius, center, _spark)
		var cut := Trail.new()
		cut.center = start
		cut.angle = _axis.angle()
		cut.radius = start.distance_to(end)
		_trails.append(cut)
		return
	var sweep_axis: Vector2 = _axis.rotated(beat.offset)
	_hitbox.strike_circle(center, beat.radius, sweep_axis, beat.half_angle, 96, _spark)
	var trail: Trail = Trail.new()
	trail.center = center
	trail.radius = beat.radius
	trail.angle = sweep_axis.angle()
	trail.half = beat.half_angle
	_trails.append(trail)


func _open_guard() -> void:
	_close_guard()
	_guard = Area2D.new()
	_guard.set_meta(&"on_block", attack.report_use)
	_guard.collision_layer = InkRules.SHIELD
	_guard.collision_mask = 0
	_guard.monitoring = false
	var face := CollisionPolygon2D.new()
	face.polygon = attack.canopy
	_guard.add_child(face)
	add_child(_guard)
	_guard_left = attack.guard_time


func _close_guard() -> void:
	if _guard != null:
		_guard.collision_layer = 0
		_guard.queue_free()
		_guard = null
	_guard_left = 0.0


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
	if attack.mode == WorkshopSliceConfig.Mode.THRUST:
		var a := attack.reference_pose(t0).origin.rotated(_axis.angle()) + c0
		var b := attack.reference_pose(t1).origin.rotated(_axis.angle()) + c1
		var steps := maxi(1, ceili(a.distance_to(b) / 4.0))
		for i in range(steps + 1):
			_strike_ink(Transform2D(_axis.angle(), a.lerp(b, float(i) / steps)), attack.endpoints, c1)
		return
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
	var old_scale := _flight.scale
	var old_progress := _flight.progress
	var returning: bool = _flight.returning
	var catch_point := _catch_point()
	if not returning:
		_flight.progress = minf(1.0, _flight.progress + attack.speed * delta / (attack.reach - attack.flight_radius))
		_flight.position = _flight.reference * attack.flight_point(_flight.progress)
		_flight.spin = _axis.angle() + attack.flight_spin(_flight.progress)
		_flight.scale = attack.flight_pose(_flight.progress).x.length()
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
		_flight.scale = minf(old_scale, lerpf(attack.held_scale, 1.0, smoothstep(0.0, 42.0, _flight.position.distance_to(catch_point))))
	var travel := old.distance_to(_flight.position) + attack.flight_radius * absf(_flight.spin - old_spin)
	travel += attack.flight_radius * absf(_flight.scale - old_scale)
	if not returning:
		travel += TAU * absf(attack.flight_bend) * (_flight.progress - old_progress)
	# Substep the rotating strokes themselves so gaps in a fold stay open.
	var samples := maxi(1, ceili(travel / 3.0))
	for i: int in range(1, samples + 1):
		var t := float(i) / float(samples)
		var pose: Transform2D
		if returning:
			pose = Transform2D(lerpf(old_spin, _flight.spin, t), old.lerp(_flight.position, t)).scaled_local(Vector2.ONE * lerpf(old_scale, _flight.scale, t))
		else:
			pose = _flight.reference * attack.flight_pose(lerpf(old_progress, _flight.progress, t))
		_strike_ink(pose, attack.flight_ink, pose.origin)
	if not returning and _flight.returning and attack.form == GridPatternRecognizer.Form.ANCHOR:
		_hitbox.reset_hits()
		_hitbox.strike_circle(_flight.position, attack.effect_radius, _axis, PI, 96, _spark)
		var shock := Trail.new()
		shock.center = _flight.position
		shock.half = PI
		shock.radius = attack.effect_radius
		_trails.append(shock)
		_hitbox.reset_hits()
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
	var first_prey: Node2D
	for ray: Vector2 in attack.rays:
		var direction: Vector2 = ray.rotated(_axis.angle())
		var shot: InkProjectile = PROJECTILE.instantiate() as InkProjectile
		shot.position = _shots.to_local(center + direction * attack.star_radius)
		var damage := attack.damage
		match attack.form:
			GridPatternRecognizer.Form.BOW:
				shot.motif = InkProjectile.Motif.ARROW
			GridPatternRecognizer.Form.FISH:
				shot.motif = InkProjectile.Motif.FISH
			GridPatternRecognizer.Form.LIGHTNING:
				shot.motif = InkProjectile.Motif.BOLT
			GridPatternRecognizer.Form.STAR:
				shot.motif = InkProjectile.Motif.STAR
				shot.lead_star = ray.is_equal_approx(Vector2.RIGHT)
				if not shot.lead_star:
					damage = attack.side_damage
		shot.confirmed_hit_spark = true
		shot.setup(direction, attack.speed, attack.reach, damage, attack.knockback, attack.penetration, false, attack.color)
		_shots.add_child(shot)
		shot.hitbox.on_effect = attack.report_use
		if shot.motif == InkProjectile.Motif.FISH:
			shot.prey = shot.nearest_prey(first_prey)
			if shot.prey == null:
				shot.prey = first_prey
			first_prey = shot.prey


func _draw() -> void:
	if attack == null:
		return
	if attack.form == GridPatternRecognizer.Form.INKHOUSE:
		var progress := minf(_travel / WorkshopAttack.HOUSE_STEP, 1.0 - _cooldown / attack.cooldown)
		draw_arc(Vector2.ZERO, 21.0, -PI / 2, -PI / 2 + TAU * progress, 40, attack.color, 2.0, true)
	if _mount >= 2:
		# A resting support is a seal, so four large weapons never obscure
		# the character at rest. During a strike the full-size ink returns.
		draw_circle(Vector2.ZERO, 9.0, InkArt.PAPER, true, -1.0, true)
		draw_circle(Vector2.ZERO, 8.0, attack.color, false, 1.5, true)
		draw_string(InkType.font(), Vector2(-8, 4), str(_mount + 1), HORIZONTAL_ALIGNMENT_CENTER, 16, 11, attack.color)
	if attack.action == WorkshopSliceConfig.Action.HAMMER_SLAM and has_pending_beat():
		var landing := _impact_offset()
		var locked := _age >= attack.hammer_raised_at
		draw_circle(landing, attack.reach, Color(attack.color, 0.10 if locked else 0.045))
		draw_arc(landing, attack.reach, 0.0, TAU, 48, Color(attack.color, 0.65 if locked else 0.32), 1.8, true)
	for trail: Trail in _trails:
		var center: Vector2 = to_local(trail.center)
		var fade: float = clampf(trail.left / TRAIL_S, 0.0, 1.0)
		var from: float = trail.angle - trail.half
		var to: float = trail.angle + trail.half
		if attack.mode == WorkshopSliceConfig.Mode.CLEAVE:
			var axis := Vector2.from_angle(trail.angle)
			var tip := center + axis * trail.radius
			var normal := axis.orthogonal() * attack.effect_radius
			InkArt.stroke(self, center, tip, Color(attack.color, 0.19 * fade), attack.effect_radius * 2.0)
			InkArt.stroke(self, center, tip, Color(attack.color, fade), 4.0)
			for side in [-1.0, 1.0]:
				InkArt.stroke(self, center + normal * side, tip, Color(attack.color, 0.8 * fade), 1.7)
			continue
		if trail.sweep_trace:
			if trail.half > 0.0001:
				draw_arc(center, attack.reach, from, to, 12, Color(attack.color, fade * 0.75), 2.6, true)
				if attack.action == WorkshopSliceConfig.Action.WHIP:
					draw_arc(center, attack.reach * 0.86, from, to, 10, Color(attack.color, fade * 0.28), 1.6, true)
			continue
		if attack.mode in [WorkshopSliceConfig.Mode.PULSE, WorkshopSliceConfig.Mode.CANOPY]:
			var fan := PackedVector2Array([center])
			for i in 33:
				fan.append(center + Vector2.from_angle(lerpf(from, to, i / 32.0)) * trail.radius)
			draw_colored_polygon(fan, Color(attack.color, 0.26 * fade))
		draw_arc(center, trail.radius, from, to, 48, Color(attack.color, fade * 0.85), 2.8, true)
		draw_arc(center, trail.radius * 0.80, from, to, 36, Color(attack.color, fade * 0.30), 1.5, true)
		if attack.action == WorkshopSliceConfig.Action.WHIP:
			draw_arc(center, attack.reach * 0.63, from, to, 28, Color(attack.color, fade * 0.22), 1.5, true)
		if trail.half < PI:
			for angle: float in [from, to]:
				InkArt.stroke(self, center, center + Vector2.from_angle(angle) * trail.radius, Color(attack.color, fade * 0.25), 1.2)
		else:
			draw_circle(center, 4.0, Color(attack.color, fade * 0.65), false, 1.8, true)
	for mark: FlightMark in _flight_marks:
		var fade: float = clampf(mark.left / TRAIL_S, 0.0, 1.0)
		InkArt.stroke(self, to_local(mark.from), to_local(mark.to),
			Color(attack.color, fade * (0.32 if mark.returning else 0.58)), 2.6 if mark.returning else 4.0)
	if _flight != null:
		if _flight.returning:
			InkArt.dashed(self, to_local(_flight.position), to_local(_catch_point()), Color(attack.color, 0.54), 1.5, 5.0, 4.0)
		_draw_ink(global_transform.affine_inverse() * _flight.pose(), attack.flight_ink)
		return
	if not ink_in_hand() or (_mount >= 2 and _age < 0.0 and _catch_left <= 0.0 and _guard == null):
		return
	if _mount >= 2:
		InkArt.dashed(self, Vector2.ZERO, _grip, Color(attack.color, 0.65), 1.5, 4.0, 3.0)
	if attack.mode == WorkshopSliceConfig.Mode.THRUST and _hand.origin.distance_to(_grip) > 0.1:
		InkArt.stroke(self, _grip, _hand.origin, InkArt.PAPER, 6.0)
		InkArt.stroke(self, _grip, _hand.origin, attack.color, 3.4)
		draw_circle(_hand.origin, 3.2, attack.color)
	if _guard != null:
		draw_colored_polygon(_hand * attack.canopy, Color(attack.color, 0.36))
		InkArt.stroke(self, _hand * attack.canopy[0], _hand * attack.canopy[1], attack.color, 5.0)
	if not attack.grip_socket.is_equal_approx(attack.grip_local):
		InkArt.stroke(self, _grip, _hand * attack.grip_socket, attack.color, 2.2)
	_draw_ink(_hand, attack.endpoints)
	if attack.mode == WorkshopSliceConfig.Mode.PULSE and _age >= 0.0:
		draw_circle(_hand * attack._tip, 6.0, Color(attack.color, 0.86))
	draw_circle(_grip, 2.8, InkArt.INK, true, -1.0, true)


func _draw_ink(pose: Transform2D, points: PackedVector2Array) -> void:
	var weight := sqrt(pose.x.length())
	for i: int in attack.widths.size():
		InkArt.stroke(self, pose * points[i * 2], pose * points[i * 2 + 1], InkArt.PAPER, maxf(1.65, attack.widths[i] * weight) + WorkshopAttack.PAPER_RIM)
	for i: int in attack.widths.size():
		InkArt.stroke(self, pose * points[i * 2], pose * points[i * 2 + 1], attack.color, maxf(1.65, attack.widths[i] * weight))
