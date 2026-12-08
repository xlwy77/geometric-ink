class_name DataLoader
extends RefCounted


static func read_json(path: String, errors: Array[String]) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("%s: could not open JSON (%s)" % [path, error_string(FileAccess.get_open_error())])
		return null
	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK:
		errors.append("%s:%d: JSON parse error: %s" % [path, json.get_error_line() + 1, json.get_error_message()])
		return null
	return json.data
