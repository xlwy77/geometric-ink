class_name ContentCatalog
extends RefCounted

const ROOT: String = "res://data"
const MVP_WEAPONS: Dictionary[StringName, WeaponRecipe.Kind] = {
	&"stick": WeaponRecipe.Kind.STICK,
	&"triangle": WeaponRecipe.Kind.RIFLE,
	&"square": WeaponRecipe.Kind.SHIELD,
	&"octagon": WeaponRecipe.Kind.RUNE,
}

static var _active: ContentCatalog
var _weapons: Dictionary[StringName, WeaponRecipe] = {}
var _enemies: Dictionary[StringName, EnemyArchetype] = {}
var _fusions: Dictionary[StringName, FusionRecipeConfig] = {}
var _timelines: Dictionary[StringName, WaveTimelineConfig] = {}
var _workshop_slice: WorkshopSliceConfig


static func current() -> ContentCatalog:
	return _active


static func initialize(errors: Array[String]) -> bool:
	if _active != null:
		return true
	_active = load_directory(ROOT, errors)
	return _active != null


static func load_directory(root: String, errors: Array[String], profile_ids: Dictionary[StringName, Array] = {}) -> ContentCatalog:
	var catalog: ContentCatalog = ContentCatalog.new()
	var links: ConfigLinks = ConfigLinks.new()
	links.declare(&"growth", &"growth.mvp", ConfigCheck.new("MVP growth implementation", errors))
	links.declare(&"inheritance", &"inherit.half_max_per_stat", ConfigCheck.new("fusion inheritance contract", errors))
	# Profile providers can register their definitions here once they exist.
	for category: StringName in profile_ids:
		for id: Variant in profile_ids[category]:
			var profile: ConfigCheck = ConfigCheck.new("registered %s profiles" % category, errors)
			links.declare(category, StringName(profile.text(id)), profile)
	catalog._load_weapons(root.path_join("weapons/shapes.json"), errors, links)
	links.register_shapes(catalog._weapons, ConfigCheck.new(root.path_join("weapons/shapes.json"), errors))
	catalog._load_enemies(root.path_join("enemies/archetypes.json"), errors, links)
	catalog._load_prepared_content(root, errors, links)
	catalog._load_workshop(root, errors, links)
	links.validate()
	return catalog if errors.is_empty() else null


func _load_workshop(root: String, errors: Array[String], links: ConfigLinks) -> void:
	var slice_path: String = root.path_join("workshop/slice.json")
	var prior_errors: int = errors.size()
	var raw_slice: Variant = DataLoader.read_json(slice_path, errors)
	if errors.size() != prior_errors:
		return
	var slice_check: ConfigCheck = ConfigCheck.new(slice_path, errors)
	_workshop_slice = WorkshopConfigLoader.parse(raw_slice, slice_check, links, _enemies)
	var pattern_path: String = root.path_join("weapons/patterns/slice.json")
	prior_errors = errors.size()
	var raw_patterns: Variant = DataLoader.read_json(pattern_path, errors)
	if errors.size() == prior_errors:
		WorkshopPatternLoader.parse(raw_patterns, ConfigCheck.new(pattern_path, errors), links, _workshop_slice.board)
	var starter: Array[BoardStroke] = [BoardStroke.new(1, _workshop_slice.starter_from, _workshop_slice.starter_to)]
	if GridPatternRecognizer.recognize(starter, _workshop_slice.board).form != GridPatternRecognizer.Form.STICK:
		slice_check.error("board.starter", "must define one short starter stroke inside the board")


func _load_weapons(path: String, errors: Array[String], links: ConfigLinks) -> void:
	var rows: Array = _rows(path, errors)
	var check: ConfigCheck = ConfigCheck.new(path, errors)
	for i: int in rows.size():
		var at: ConfigCheck = check.item(i, rows[i])
		var weapon: WeaponRecipe = WeaponConfigLoader.parse(at.object(rows[i]), at, links)
		_weapons[weapon.id] = weapon
		if weapon.id in MVP_WEAPONS:
			_validate_mvp_weapon(weapon, at, rows[i])
	for id: StringName in MVP_WEAPONS:
		if not _weapons.has(id):
			check.error("id", "missing MVP weapon %s" % id)


func _validate_mvp_weapon(weapon: WeaponRecipe, at: ConfigCheck, row: Dictionary) -> void:
	var kind: WeaponRecipe.Kind = MVP_WEAPONS[weapon.id]
	if weapon.kind != kind:
		at.error("combat.behavior_id", "cannot change the behavior of an MVP weapon ID")
	var starter: bool = kind == WeaponRecipe.Kind.STICK
	var aimed: bool = starter or kind == WeaponRecipe.Kind.RIFLE
	var damage_kind: StringName = &"area" if kind == WeaponRecipe.Kind.RUNE else (&"contact" if kind == WeaponRecipe.Kind.SHIELD else &"direct")
	if weapon.target_policy_id != (&"target.nearest_in_range" if aimed else &"target.self"):
		at.error("combat.target_policy_id", "target policy does not match the MVP attack behavior")
	if weapon.damage_kind != damage_kind:
		at.error("combat.damage_kind", "damage class does not match the MVP attack behavior")
	if weapon.slot_weight != 1:
		at.error("slot_weight", "MVP weapons each occupy exactly one slot")
	if weapon.upgrade_profile_id != &"growth.mvp":
		at.error("upgrade_profile_id", "MVP weapons use the existing growth behavior")
	for field: String in ["title", "summary", "color"]:
		if not row.has(field):
			at.error(field, "required for the MVP's inline presentation")
	var path_size: int = weapon.topology_strokes.size()
	if not (path_size == 1 if starter else path_size >= 3 and path_size <= 16):
		at.error("topology.strokes", "requires one starter stroke or 3–16 upgrade strokes")
	if weapon.closed_topology == starter:
		at.error("topology.closed", "the starter path must be open and the upgrade paths closed")
	for stroke: WeaponRecipe.TopologyStroke in weapon.topology_strokes:
		if stroke.kind != &"segment":
			at.error("topology.strokes", "the MVP path only supports straight line segments")
			break


func _load_enemies(path: String, errors: Array[String], links: ConfigLinks) -> void:
	var rows: Array = _rows(path, errors)
	var check: ConfigCheck = ConfigCheck.new(path, errors)
	for i: int in rows.size():
		var at: ConfigCheck = check.item(i, rows[i])
		var enemy_def: EnemyArchetype = EnemyConfigLoader.parse(at.object(rows[i]), at, links)
		_enemies[enemy_def.id] = enemy_def
		if enemy_def.id in EnemyArchetype.MVP_IDS:
			if not enemy_def.has_mvp_parameters:
				at.error("mvp", "MVP enemy requires its scaling, contact and drop parameters")
			if enemy_def.behavior_id != EnemyConfigLoader.MVP_BEHAVIORS[enemy_def.id]:
				at.error("ai.behavior_id", "cannot change the behavior of an MVP enemy ID")
			if enemy_def.population_class != &"regular":
				at.error("population_class", "MVP enemies are regular")
	for id: StringName in EnemyArchetype.MVP_IDS:
		if not _enemies.has(id):
			check.error("id", "missing MVP enemy %s" % id)


func _load_prepared_content(root: String, errors: Array[String], links: ConfigLinks) -> void:
	var path: String = root.path_join("recipes/fusion.json")
	var rows: Array = _rows(path, errors)
	var check: ConfigCheck = ConfigCheck.new(path, errors)
	for i: int in rows.size():
		var at: ConfigCheck = check.item(i, rows[i])
		var definition: FusionRecipeConfig = FusionConfigLoader.parse(at.object(rows[i]), at, links, _weapons)
		_fusions[definition.id] = definition
	path = root.path_join("waves/timelines.json")
	rows = _rows(path, errors)
	check = ConfigCheck.new(path, errors)
	for i: int in rows.size():
		var at: ConfigCheck = check.item(i, rows[i])
		var definition: WaveTimelineConfig = WaveConfigLoader.parse(at.object(rows[i]), at, links, _enemies)
		_timelines[definition.id] = definition


static func _rows(path: String, errors: Array[String]) -> Array:
	var before: int = errors.size()
	var content: Variant = DataLoader.read_json(path, errors)
	return ConfigCheck.new(path, errors).list(content) if errors.size() == before else []


func weapon(id: StringName) -> WeaponRecipe:
	var definition: WeaponRecipe = _weapons.get(id)
	if definition == null:
		var legacy_id: Variant = WorkshopForms.LEGACY_SHAPE_IDS.find_key(id)
		if legacy_id != null:
			definition = _weapons.get(legacy_id)
	# Return a snapshot; callers cannot mutate the authoritative catalog.
	return definition.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as WeaponRecipe if definition != null else null


func enemy(id: StringName) -> EnemyArchetype:
	var definition: EnemyArchetype = _enemies.get(id)
	return definition.duplicate(true) as EnemyArchetype if definition != null else null


func fusion(id: StringName) -> FusionRecipeConfig:
	var definition: FusionRecipeConfig = _fusions.get(id)
	return definition.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as FusionRecipeConfig if definition != null else null


func timeline(id: StringName) -> WaveTimelineConfig:
	var definition: WaveTimelineConfig = _timelines.get(id)
	return definition.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as WaveTimelineConfig if definition != null else null


func workshop_slice() -> WorkshopSliceConfig:
	return _workshop_slice.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as WorkshopSliceConfig if _workshop_slice != null else null
