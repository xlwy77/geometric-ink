class_name UpgradeCard
extends Button

var ordinal: int = 1
var heading: String = ""
var detail_lines: PackedStringArray = PackedStringArray()
var tag: String = ""
var edges: PackedVector2Array = PackedVector2Array()
var hue: Color = InkArt.INK
var edge_width: float = 3.2
var ghost: PackedVector2Array = PackedVector2Array()


func present(new_title: String, description: String, new_tag: String, drawing: PackedVector2Array, tint: Color, width: float = 3.2, guide: PackedVector2Array = PackedVector2Array(), unavailable: bool = false) -> void:
	heading = new_title
	detail_lines = InkType.wrap(description, 15, 235.0, 3)
	tag = new_tag
	edges = drawing
	ghost = guide
	hue = tint
	edge_width = width
	disabled = unavailable
	tooltip_text = description
	queue_redraw()


func _draw() -> void:
	var font: Font = InkType.font()
	var main: Color = InkArt.MUTED if disabled else InkArt.INK
	var color: Color = Color(hue, 0.38) if disabled else hue
	var frame: Rect2 = Rect2(14.0, 12.0, size.x - 28.0, 72.0)
	draw_rect(frame, Color("#f1eddf"))
	draw_rect(frame, Color("#dcd2b8"), false, 1.0, true)
	draw_string(font, Vector2(23.0, 33.0), "%02d" % ordinal, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, InkArt.MUTED)
	var center: Vector2 = frame.get_center()
	for index: int in range(0, ghost.size(), 2):
		InkArt.dashed(self, center + ghost[index] * 25.0, center + ghost[index + 1] * 25.0, Color(hue, 0.35), 1.7, 3.0, 4.0)
	for index: int in range(0, edges.size(), 2):
		InkArt.stroke(self, center + edges[index] * 25.0, center + edges[index + 1] * 25.0, color, edge_width)
	draw_string(font, Vector2(15.0, 113.0), heading, HORIZONTAL_ALIGNMENT_LEFT, size.x - 30.0, 20, main)
	for index: int in range(detail_lines.size()):
		draw_string(font, Vector2(16.0, 140.0 + float(index) * 21.0), detail_lines[index], HORIZONTAL_ALIGNMENT_LEFT, size.x - 28.0, 15, main)
	draw_string(font, Vector2(16.0, size.y - 15.0), tag, HORIZONTAL_ALIGNMENT_LEFT, size.x - 28.0, 13, color)
