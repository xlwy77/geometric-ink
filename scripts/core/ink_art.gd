class_name InkArt
extends RefCounted

const PAPER: Color = Color("#f4efe1")
const INK: Color = Color("#22262d")
const MUTED: Color = Color("#5d646a")
const RED: Color = Color("#ad353d")
const TEAL: Color = Color("#196e67")
const VIOLET: Color = Color("#6647a3")


static func stroke(canvas: CanvasItem, a: Vector2, b: Vector2, color: Color, width: float = 3.0) -> void:
	canvas.draw_line(a, b, color, width, true)
	canvas.draw_circle(a, width * 0.5, color, true, -1.0, true)
	canvas.draw_circle(b, width * 0.5, color, true, -1.0, true)


static func path(canvas: CanvasItem, points: PackedVector2Array, color: Color, width: float, closed: bool = false) -> void:
	for index: int in range(1, points.size()):
		stroke(canvas, points[index - 1], points[index], color, width)
	if closed and points.size() > 2:
		stroke(canvas, points[points.size() - 1], points[0], color, width)


static func polygon(sides: int, radius: float, angle: float = 0.0, center: Vector2 = Vector2.ZERO) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for index: int in range(sides):
		points.append(center + Vector2.from_angle(angle + TAU * float(index) / float(sides)) * radius)
	return points


static func dashed(canvas: CanvasItem, a: Vector2, b: Vector2, color: Color, width: float, dash: float = 10.0, gap: float = 7.0) -> void:
	var length: float = a.distance_to(b)
	var axis: Vector2 = a.direction_to(b)
	var offset: float = 0.0
	while offset < length:
		canvas.draw_line(a + axis * offset, a + axis * minf(offset + dash, length), color, width, true)
		offset += dash + gap
