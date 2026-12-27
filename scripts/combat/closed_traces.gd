extends RefCounted
## The cast axis points from the player at release toward the original target.
const Curves = preload("curve_traces.gd")
const Frame = preload("trace_frame.gd")
const Form = WorkshopForms.Form


static func sample(frame: Frame, weapon: WorkshopAttack, t: float, target: Vector2, hand: Vector2) -> void:
	var forward := Vector2.RIGHT * weapon.reach
	var side := Vector2.DOWN * weapon.reach
	match weapon.form:
		Form.KITE:
			var kite := target + Vector2.from_angle(t * TAU) * weapon.reach * 0.20
			frame.line(hand, kite, 4.5)
			frame.line(kite - Vector2.DOWN * 14.0, kite + Vector2.DOWN * 14.0, 7.0)
		Form.ENVELOPE:
			frame.window = int(t > 0.5)
			var flap := sin(t * PI)
			var center := forward * flap + hand * (1.0 - flap)
			for sign_y in [-1.0, 1.0]:
				frame.line(center, center + Vector2(-34, float(sign_y) * flap * 62.0), 5.0)
		Form.WINDOW:
			var width := weapon.reach * 0.25
			if t < 0.4:
				frame.line(target - Vector2.RIGHT * width, target + Vector2.RIGHT * width, 6.0)
				frame.line(target - Vector2.DOWN * width, target + Vector2.DOWN * width, 6.0)
			else:
				frame.slow = 0.74
				frame.window = 1
				var corner := Vector2.ONE * width * (1.0 - t) / 0.6
				for i in 4:
					frame.line(target + corner, target + corner.orthogonal(), 5.0)
					corner = corner.orthogonal()
		Form.GEM:
			frame.line(hand, target, 5.0)
			for sign_y in [-1.0, 1.0]:
				var split := forward.rotated(float(sign_y) * (0.25 + t * 1.2))
				frame.line(target, target + split * 0.48, 4.0)
		Form.HOURGLASS:
			frame.window = int(t > 0.52)
			frame.slow = 0.42
			var spread := side * (0.5 - t) * 0.8
			for sign_y in [-1.0, 1.0]:
				var end := forward * (0.30 * float(sign_y))
				frame.line(target + end - spread, target - end + spread, 5.5)
		Form.LANTERN:
			frame.window = mini(2, int(3.0 * t))
			var wick := hand + forward.rotated(t * TAU) * WorkshopAttack.LANTERN_ORBIT
			frame.dot(wick, weapon.reach * (WorkshopAttack.LANTERN_RADIUS + WorkshopAttack.LANTERN_FLARE * absf(cos(t * 3.0 * PI))))
		Form.CROWN:
			if t < 0.6:
				for sign_y in [-1.0, 1.0]:
					var start := hand + side * (0.13 * float(sign_y))
					frame.line(start, start + forward * t * 1.32, 9.0)
			else:
				frame.window = 1
				frame.line(hand, hand + forward * smoothstep(0.6, 0.9, t), 11.0)
		Form.SAIL:
			if t < 0.6:
				var prow := forward * t / 0.6
				for sign_y in [-1.0, 1.0]:
					frame.line(prow, prow + Vector2(-30.0, 35.0 * float(sign_y)), 7.0)
			else:
				frame.window = 1
				frame.slow = 0.65
				frame.line(Vector2.ZERO, forward, 16.0)
		Form.BANNER:
			frame.window = int(t >= 0.5)
			var flag := side * 0.34 * sin(t * TAU)
			frame.line(target, target + flag + forward * 0.12, 8.0)
			frame.line(target - forward * 0.14, target + forward * 0.14, 4.5)
		Form.PEAK:
			frame.window = int(t >= 0.45)
			var center := forward * (0.24 if frame.window == 0 else 0.72)
			var size := weapon.reach * (0.32 if frame.window == 0 else 0.38)
			frame.dot(center, size * sin(PI * (t / 0.45 if frame.window == 0 else (t - 0.45) / 0.55)))
		Form.TWIN:
			frame.window = int(t >= 0.5)
			var shift := forward * (0.79 - t * 1.58)
			for sign_x in [-1.0, 1.0]:
				var center := hand + shift * float(sign_x)
				var span := forward.rotated(t * PI) * 0.21
				for i in 4:
					frame.line(center + span, center + span.orthogonal(), 4.5)
					span = span.orthogonal()
		_:
			Curves.sample(frame, weapon, t, target, hand)
