class_name FusionRecipeConfig
extends Resource

@export_storage var id: StringName
@export_storage var tier: int
@export_storage var name_key: String
@export_storage var description_key: String
@export_storage var hint_key: String
@export_storage var result_id: StringName
@export_storage var ingredients: Array[Ingredient] = []
@export_storage var black_ink: int
@export_storage var color_ink: int
@export_storage var not_before_wave: int
@export_storage var run_flag_ids: Array[StringName] = []
@export_storage var visibility: StringName
@export_storage var inheritance_policy_id: StringName
@export_storage var max_completions_per_run: int


class Ingredient extends Resource:
	@export_storage var shape_id: StringName
	@export_storage var count: int
