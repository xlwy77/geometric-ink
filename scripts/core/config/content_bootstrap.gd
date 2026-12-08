extends Node


func _enter_tree() -> void:
	var errors: Array[String] = []
	if not ContentCatalog.initialize(errors):
		for message: String in errors:
			push_error(message)
		get_tree().quit(1)
		return
	RecipeBook.initialize(ContentCatalog.current())
