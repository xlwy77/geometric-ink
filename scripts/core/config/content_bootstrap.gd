class_name ContentBootstrap
extends RefCounted


static func start(tree: SceneTree) -> bool:
	if ContentCatalog.current() != null:
		return true
	var errors: Array[String] = []
	if not ContentCatalog.initialize(errors):
		for message: String in errors:
			push_error(message)
		tree.quit(1)
		return false
	RecipeBook.initialize(ContentCatalog.current())
	return true
