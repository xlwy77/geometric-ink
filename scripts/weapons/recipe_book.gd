class_name RecipeBook
extends RefCounted

# The legacy three-choice UI relies on these identities and this display order.
static var STICK: WeaponRecipe
static var TRIANGLE: WeaponRecipe
static var SQUARE: WeaponRecipe
static var OCTAGON: WeaponRecipe
static var FORMULAS: Array[WeaponRecipe] = []
const COMBINATIONS: Array[WeaponRecipe] = []


static func initialize(catalog: ContentCatalog) -> void:
	STICK = catalog.weapon(&"stick")
	TRIANGLE = catalog.weapon(&"triangle")
	SQUARE = catalog.weapon(&"square")
	OCTAGON = catalog.weapon(&"octagon")
	FORMULAS = [TRIANGLE, SQUARE, OCTAGON]
	FORMULAS.make_read_only()


static func closure_options(strokes: int) -> Array[WeaponRecipe]:
	var options: Array[WeaponRecipe] = []
	for recipe: WeaponRecipe in FORMULAS:
		if strokes < recipe.required_strokes:
			options.append(recipe)
	return options


static func find_combination(ids: Array[StringName]) -> WeaponRecipe:
	for recipe: WeaponRecipe in COMBINATIONS:
		if recipe.matches_components(ids):
			return recipe
	return null
