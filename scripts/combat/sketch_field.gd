extends Node2D
## A world-space effect owns its launch snapshot. Clearing the shot container
## on a wave transition or re-equip also cancels any delayed damage.
var attack: WorkshopAttack
var launch: Vector2
var finish: Vector2
var heading: float
var elapsed := 0.0
var duration: float
var next_tick := 0.0
var exploded := false
var hitbox := HitboxComponent.new()


func setup(resolved: WorkshopAttack, start: Vector2, axis: Vector2, distance: float) -> void:
	attack = resolved
	launch = start
	heading = axis.angle()
	finish = start + axis * distance
	if attack.mode == WorkshopSliceConfig.Mode.CANE:
		duration = attack.pulse_gap
		hitbox.slow_duration = attack.slow_time
	else:
		duration = absf(distance) / attack.speed
	hitbox.monitoring = false
	hitbox.monitorable = false
	hitbox.collision_mask = InkRules.ENEMY_HURT
	hitbox.damage = attack.damage
	hitbox.on_effect = attack.report_use
	hitbox.knockback = attack.knockback
	add_child(hitbox)


func _ready() -> void:
	global_position = launch
	z_index = 2
	if attack.mode == WorkshopSliceConfig.Mode.CANE:
		_pulse()


func _pulse() -> void:
	hitbox.reset_hits()
	hitbox.strike_circle(global_position, attack.effect_radius, Vector2.RIGHT, PI, 96,
		func(point: Vector2): InkSpark.spawn(get_parent(), point, attack.color, 12))


func _physics_process(delta: float) -> void:
	elapsed += delta
	global_position = launch.lerp(finish, clampf(elapsed / maxf(duration, 0.001), 0.0, 1.0))
	if attack.mode == WorkshopSliceConfig.Mode.CANE:
		if elapsed >= duration and not exploded:
			exploded = true
			_pulse()
		if elapsed >= duration + 0.18:
			queue_free()
	elif attack.mode == WorkshopSliceConfig.Mode.DRIFT:
		if elapsed >= next_tick:
			_pulse()
			next_tick = elapsed + 0.24
		if elapsed >= duration:
			queue_free()
	else:
		if not exploded and elapsed >= duration + attack.fuse_time:
			exploded = true
			_pulse()
			InkSpark.spawn(get_parent(), global_position, attack.color, attack.effect_radius)
		if elapsed >= duration + attack.fuse_time + 0.21:
			queue_free()
	queue_redraw()


func _draw() -> void:
	var radius := attack.effect_radius
	var ink := attack.color
	if attack.mode == WorkshopSliceConfig.Mode.CANE:
		var phase := (elapsed - duration) / 0.18 if exploded else elapsed / duration
		var fade := 1.0 - phase if exploded else 1.0
		draw_circle(Vector2.ZERO, radius, Color(ink, 0.16 * fade))
		draw_circle(Vector2.ZERO, radius, Color(ink, 0.75 * fade), false, 2.5, true)
		draw_circle(Vector2.ZERO, radius * (phase if exploded else 1.0 - phase), Color(ink, fade), false, 2.0, true)
		draw_arc(Vector2.ZERO, radius * 0.36, heading + 0.5, heading + TAU - 0.5, 32, Color(ink, fade), 3.0, true)
		return
	var spin := heading + elapsed * 2.7
	var offset := Vector2.ZERO
	if attack.mode == WorkshopSliceConfig.Mode.LOB:
		if exploded:
			var t := clampf((elapsed - duration - attack.fuse_time) / 0.21, 0.0, 1.0)
			draw_circle(Vector2.ZERO, radius, Color(ink, 0.24 * (1 - t)))
			draw_circle(Vector2.ZERO, radius, Color(ink, 1 - t), false, 4.0, true)
			draw_circle(Vector2.ZERO, radius * t, Color(ink, 1 - t), false, 2.0, true)
			return
		var progress := clampf(elapsed / maxf(duration, 0.001), 0.0, 1.0)
		draw_circle(to_local(finish), radius, Color(ink, 0.1))
		draw_circle(to_local(finish), radius, Color(ink, 0.65), false, 1.8, true)
		draw_arc(to_local(finish), radius, -PI / 2, TAU * elapsed / (duration + attack.fuse_time) - PI / 2, 56, ink, 3.0, true)
		offset.y -= 48.0 * sin(PI * progress)
		spin = heading + TAU * progress
	else:
		draw_circle(Vector2.ZERO, radius, Color(ink, 0.12))
		draw_circle(Vector2.ZERO, radius, Color(ink, 0.75), false, 2.0, true)
		draw_circle(Vector2.ZERO, radius * clampf(1.0 - (next_tick - elapsed) / 0.24, 0.0, 1.0), Color(ink, 0.4), false, 1.8, true)
	var pose := Transform2D(spin, offset)
	for i in attack.widths.size():
		InkArt.stroke(self, pose * attack.endpoints[i * 2], pose * attack.endpoints[i * 2 + 1], ink, attack.widths[i])
