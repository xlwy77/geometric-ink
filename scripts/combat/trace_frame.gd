extends RefCounted

var segments := PackedVector2Array()
var radii := PackedFloat32Array()
var window := 0
var slow := 0.0
var pull := false
var bypass := false
var collect_radius := 0.0

func line(a: Vector2, b: Vector2, radius: float) -> void:
	segments.append(a)
	segments.append(b)
	radii.append(maxf(0.01, radius))

func arc(center: Vector2, radius: float, start: float, end: float, width: float, count := 8) -> void:
	if radius <= 0.01:
		dot(center, width)
		return
	var previous := center + Vector2.from_angle(start) * radius
	for i in range(1, count + 1):
		var point := center + Vector2.from_angle(lerpf(start, end, float(i) / count)) * radius
		line(previous, point, width)
		previous = point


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
