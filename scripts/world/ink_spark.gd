class_name InkSpark
extends Node2D

var tint: Color = InkArt.INK
var radius: float = 15.0
var age: float = 0.0
var lifetime: float = 0.24


static func spawn(parent: Node, point: Vector2, color: Color, size: float) -> void:
	var spark: InkSpark = InkSpark.new()
	spark.tint = color
	spark.radius = size
	spark.z_index = 4
	parent.add_child(spark)
	spark.global_position = point


func _process(delta: float) -> void:
	age += delta
	if age >= lifetime:
		queue_free()
	else:
		queue_redraw()


func _draw() -> void:
	var ratio: float = age / lifetime
	var faded: Color = Color(tint, 1.0 - ratio)
	for index: int in range(6):
		var ray: Vector2 = Vector2.from_angle(float(index) * TAU / 6.0 + 0.3)
		InkArt.stroke(self, ray * radius * (0.25 + ratio), ray * radius * (0.65 + ratio), faded, 2.0)
