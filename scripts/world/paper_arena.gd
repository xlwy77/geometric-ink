class_name PaperArena
extends Node2D

const BOARD_FILL: Color = Color("#f9f5e9")
const GRID: Color = Color("#e6dfcd")


func _draw() -> void:
	var area: Rect2 = InkRules.ARENA
	draw_rect(area.grow(20.0), InkArt.PAPER)
	draw_rect(area, BOARD_FILL)
	for x: int in range(int(area.position.x) + 32, int(area.end.x), 32):
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), GRID, 1.0, true)
	for y: int in range(int(area.position.y) + 28, int(area.end.y), 28):
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), GRID, 1.0, true)
	draw_rect(area, Color("#c4b895"), false, 1.5, true)
	var signs: Array[Vector2] = [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, -1.0)]
	for corner: Vector2 in signs:
		var anchor: Vector2 = area.get_center() - area.size * corner * 0.5
		InkArt.stroke(self, anchor, anchor + Vector2(corner.x * 17.0, 0.0), InkArt.MUTED, 2.4)
		InkArt.stroke(self, anchor, anchor + Vector2(0.0, corner.y * 17.0), InkArt.MUTED, 2.4)
