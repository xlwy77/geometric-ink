class_name ConfigCheck
extends RefCounted

var path: String
var errors: Array[String]


func _init(location: String, messages: Array[String]) -> void:
	path = location
	errors = messages


func error(field: String, message: String) -> void:
	errors.append("%s%s: %s" % [path, "" if field.is_empty() else "." + field, message])


func child(field: String) -> ConfigCheck:
	return ConfigCheck.new(path + "." + field, errors)


func item(index: int, value: Variant = null) -> ConfigCheck:
	var label: String = "%s[%d]" % [path, index]
	if value is Dictionary and value.get("id") is String:
		label += "(%s)" % value["id"]
	return ConfigCheck.new(label, errors)


func keys(row: Dictionary, required: Array, optional: Array = []) -> void:
	for key: String in required:
		if not row.has(key):
			error(key, "missing required field")
	for key: Variant in row:
		if key not in required and key not in optional:
			error(str(key), "unknown field")


func object(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value
	error("", "expected an object")
	return {}


func list(value: Variant, min_size: int = 0, max_size: int = 2147483647) -> Array:
	if value is Array:
		if value.size() < min_size or value.size() > max_size:
			error("", "expected %d–%d entries" % [min_size, max_size])
		return value
	error("", "expected an array")
	return []


func text(value: Variant, choices: Array = []) -> String:
	if value is String and not value.strip_edges().is_empty():
		if not choices.is_empty() and value not in choices:
			error("", "expected one of %s, got %s" % [str(choices), value])
		return value
	error("", "expected a non-empty string")
	return ""


func names(value: Variant, choices: Array = []) -> Array[StringName]:
	var result: Array[StringName] = []
	var entries: Array = list(value)
	for index: int in entries.size():
		var check: ConfigCheck = item(index)
		var name: StringName = StringName(check.text(entries[index], choices))
		if name in result:
			check.error("", "duplicate value %s" % name)
		else:
			result.append(name)
	return result


func number(value: Variant, minimum: float = -INF, maximum: float = INF) -> float:
	if (value is float or value is int) and is_finite(float(value)):
		var parsed: float = float(value)
		if parsed >= minimum and parsed <= maximum:
			return parsed
	error("", "expected a finite number in [%s, %s]" % [minimum, maximum])
	return 0.0


func integer(value: Variant, minimum: int = 0, maximum: int = 2147483647) -> int:
	# Godot's JSON parser represents numbers as floats; reject fractional values.
	if (value is float or value is int) and is_finite(float(value)):
		var parsed: float = float(value)
		if parsed == floorf(parsed) and parsed >= minimum and parsed <= maximum:
			return int(parsed)
	error("", "expected an integer in [%d, %d]" % [minimum, maximum])
	return minimum


func boolean(value: Variant) -> bool:
	if value is bool:
		return value
	error("", "expected a boolean")
	return false
