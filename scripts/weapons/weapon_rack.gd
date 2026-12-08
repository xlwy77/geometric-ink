class_name WeaponRack
extends Node2D

const WEAPON_SCENE: PackedScene = preload("res://scenes/weapons/ink_weapon.tscn")

var slots: Array[InkWeapon] = []
var shots: Node2D


func add_slot() -> InkWeapon:
	if slots.size() >= InkRules.MAX_SLOTS or shots == null:
		return null
	var weapon: InkWeapon = WEAPON_SCENE.instantiate() as InkWeapon
	weapon.slot = slots.size()
	weapon.shots = shots
	add_child(weapon)
	slots.append(weapon)
	return weapon


func topological_recipe_for(slot_indices: Array[int]) -> WeaponRecipe:
	var ids: Array[StringName] = []
	var used: Dictionary[int, bool] = {}
	for index: int in slot_indices:
		if index < 0 or index >= slots.size() or used.has(index):
			return null
		var weapon: InkWeapon = slots[index]
		if weapon.state != InkWeapon.FormState.CLOSED:
			return null
		used[index] = true
		ids.append(weapon.recipe.id)
	return RecipeBook.find_combination(ids)
