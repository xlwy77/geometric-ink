extends RefCounted

const Frame = preload("trace_frame.gd")
const Form = WorkshopForms.Form


static func sample(frame: Frame, weapon: WorkshopAttack, t: float, target: Vector2, hand: Vector2) -> void:
	var reach := weapon.reach
	var forward := Vector2.RIGHT * reach
	var side := Vector2.DOWN * reach
	match weapon.form:
		Form.RING:
			# The outer half of the animation draws in pickup ink, never
			# granting a second hit against the same enemy.
			var size := reach * (1.0 - absf(2.0 * t - 1.0))
			frame.collect_radius = reach * 1.18 if t >= 0.5 else 0.0
			frame.arc(hand, size, 0.0, TAU, 4.5, 18)
		Form.ARC_BLADE:
			var radius := 24.0 + 0.48 * reach * t
			frame.arc(forward * t - Vector2.RIGHT * radius, radius, -0.96, 0.96, 5.5)
		Form.ECLIPSE:
			if t < 0.7:
				frame.arc(target, (1.0 - t / 0.7) * 0.31 * reach, 0.0, TAU, 7.0, 14)
			else:
				frame.window = 1
				frame.bypass = true
				frame.dot(target, 0.145 * reach)
		Form.ROLLERS:
			frame.window = int(t > 0.50)
			for sign_y in [-1.0, 1.0]:
				var wheel := forward * t + side * sin(PI * t) * 0.095 * float(sign_y)
				frame.dot(wheel, 0.107 * reach)
		Form.SIGHT:
			if t < 0.68:
				var beam := forward * (0.36 - 0.35 * t / 0.68)
				frame.line(target - beam, target + beam, 4.0)
				frame.line(target - beam.orthogonal(), target + beam.orthogonal(), 4.0)
			else:
				frame.window = 1
				frame.bypass = true
				frame.line(hand, forward, 5.0)
		Form.SUN:
			for i in 4:
				var ray := forward.rotated((t + i * 0.25) * TAU)
				frame.line(hand + ray * 0.16, hand + ray * (0.58 + 0.42 * sin(PI * t)), 6.0)
		Form.MOON:
			frame.window = int(t > 0.50)
			frame.slow = 0.50 if absf(t - 0.5) < 0.22 else 0.0
			var phase := -PI * 0.5 * cos(t * TAU)
			var center := Vector2.from_angle(phase) * reach * WorkshopAttack.MOON_CORE
			var length := 1.0 - WorkshopAttack.MOON_CORE
			frame.arc(center, length * reach, phase - 1.6, phase + 1.6, 6.0)
			frame.line(center, center + forward.rotated(phase) * length, WorkshopAttack.MOON_RIB)
		Form.WAVE:
			frame.window = int(t > 0.50)
			frame.pull = frame.window == 1
			var front := forward * (1.0 - absf(2.0 * t - 1.0))
			for i in 8:
				var a := (i - 4.0) * 0.25
				var b := a + 0.25
				frame.line(front + Vector2(14.0 * sin(a * PI), a * 52.0),
					front + Vector2(14.0 * sin(b * PI), b * 52.0), 5.5)
		Form.BELL:
			frame.window = int(t >= 0.5)
			var pulse := t * 2.0 - frame.window
			frame.arc(target, reach * pulse * (0.20 + frame.window * 0.2), 0.0, TAU, 7.0, 14)
		Form.PLANET:
			frame.window = int(t >= 0.5)
			var orbit := Vector2.from_angle(t * TAU) * Vector2(0.12, 0.41) * reach
			frame.dot(target + orbit, reach * 0.135)
		Form.WAND:
			if t < 0.8:
				frame.dot(forward * t, reach * (0.075 + 0.17 * t))
			else:
				frame.window = 1
				frame.dot(forward * 0.80, reach * 0.345)
		_:
			push_error("Missing trace for " + weapon.title)
