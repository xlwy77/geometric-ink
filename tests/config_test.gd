extends SceneTree

const LEGACY: String = "res://docs/specs/examples/"
const NEW_WAVE: String = "res://docs/specs/v1.2/examples/wave_timeline.json"
const NEW_FUSION: String = "res://tests/fixtures/config/fusion_v2.json"
const WEAPONS: String = "weapons/shapes.json"
const ENEMIES: String = "enemies/archetypes.json"
const FUSIONS: String = "recipes/fusion.json"
const TIMELINES: String = "waves/timelines.json"
const SLICE: String = "workshop/slice.json"
const PATTERNS: String = "weapons/patterns/slice.json"

var _root: String
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	_root = "user://m1-config-test-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	var production: ContentCatalog = ContentCatalog.current()
	_check(production != null, "startup publishes a content catalog")
	if production == null:
		quit(1)
		return
	var rifle: WeaponRecipe = production.weapon(&"triangle")
	_check(rifle.title == "三角步枪" and rifle.penetration == 2 and is_equal_approx(rifle.projectile_speed, 830.0), "MVP IDs and payload values survive conversion")
	rifle.damage = 987.0
	_check(is_equal_approx(production.weapon(&"triangle").damage, 15.0), "public weapon snapshots do not mutate the catalog")
	var bulwark: EnemyArchetype = production.enemy(&"enemy.bulwark")
	_check(is_equal_approx(bulwark.guard_dot, 0.45) and is_equal_approx(bulwark.guard_multiplier, 0.34), "guard geometry and multiplier match the MVP")
	bulwark.hp = 999.0
	_check(is_equal_approx(production.enemy(&"enemy.bulwark").hp, 66.0), "public enemy snapshots do not mutate the catalog")
	_check(production.fusion(&"fusion.inkhouse") == null and production.timeline(&"wave.draft_page_v12") == null, "design examples are not production content")
	var slice: WorkshopSliceConfig = production.workshop_slice()
	_check(production.weapon(&"shape.triangle").id == &"triangle" and production.weapon(&"shape.square").id == &"square",
		"formal shape IDs resolve the original weapon snapshots")
	_check(slice != null and slice.waves.size() == 4 and slice.board.grid_size == Vector2i(9, 7)
		and slice.starter_from == Vector2i(1, 2) and slice.starter_to == Vector2i(3, 2),
		"the slice starts on a nine-by-seven grid with the original two-unit staff")
	_check(is_equal_approx(slice.board.world_px_per_grid, 30.0) and is_equal_approx(BoardRules.new().world_px_per_grid, 30.0),
		"one grid unit covers 30 world pixels in the production config and in newly constructed rules")
	_check(slice.board.patterns[3].variant_id == &"variant.triangle_tip" and slice.board.patterns.any(
		func(rule: WorkshopPatternRule) -> bool: return rule.id == &"pattern.hammer" and rule.blueprint_id == &"blueprint.hammer"),
		"v2 rule templates connect the triangle variants and hammer blueprint")
	_check(slice.board.structure_ink_per_grid_centi == 400 and slice.board.structure_rounding_centi == 5
		and slice.board.thicken_price_centi == 500 and slice.board.refund_percent == 60 and slice.waves[0].clear_ink == 9,
		"M2 economy uses exact centi prices; authored wave rewards still use whole ink")
	slice.board.grid_size = Vector2i(7, 8)
	slice.board.world_px_per_grid = 42.5
	slice.board.patterns[3].priority = -1
	_check(is_equal_approx(slice.board.copy().world_px_per_grid, 42.5)
		and is_equal_approx(production.workshop_slice().board.world_px_per_grid, 30.0), "board copies preserve and isolate the world scale")
	_check(production.workshop_slice().board.grid_size == Vector2i(9, 7)
		and production.workshop_slice().board.patterns[3].priority == 100, "slice board and its nested rules are independent snapshots")

	var weapons: Array = DataLoader.read_json("res://data/" + WEAPONS, [])
	var enemies: Array = DataLoader.read_json("res://data/" + ENEMIES, [])
	var wave: Dictionary = DataLoader.read_json(NEW_WAVE, [])
	var fusion: Dictionary = DataLoader.read_json(NEW_FUSION, [])
	var profiles: Dictionary[StringName, Array] = _fixture_profiles()
	_add_fixture_definitions(weapons, enemies)
	_write_tables(weapons, enemies, [fusion], [wave])

	var errors: Array[String] = []
	var fixtures: ContentCatalog = ContentCatalog.load_directory(_root, errors, profiles)
	_check(fixtures != null, "v2 wave/fusion and v1 weapon/enemy definitions load together: %s" % str(errors))
	if fixtures != null:
		var timeline: WaveTimelineConfig = fixtures.timeline(&"wave.draft_page_v12")
		_check(timeline.waves.size() == 15 and is_equal_approx(timeline.normal_duration_s, 900.0) and timeline.waves[-1].kind == &"boss",
			"v2 wave model keeps the 900 seconds and separate boss")
		_check(timeline.waves[0].weight_gates[0].disabled and timeline.waves[2].weight_gates[0].available_from_s == 20.0
			and timeline.waves[12].events[1].color_ink == 1, "typed nested gates/events preserve null gates and pickup data")
		var recipe: FusionRecipeConfig = fixtures.fusion(&"fusion.inkhouse")
		_check(recipe.not_before_wave == 10 and recipe.color_ink == 2 and recipe.ingredients.size() == 2, "v2 recipe keeps the next-wave gate and materials")
		recipe.ingredients[0].count = 9
		timeline.waves[12].events[1].color_ink = 9
		_check(fixtures.fusion(&"fusion.inkhouse").ingredients[0].count == 1 and
			fixtures.timeline(&"wave.draft_page_v12").waves[12].events[1].color_ink == 1, "nested lookup values are deep snapshots")
		_verify_legacy_examples(fixtures, profiles)

	var historical_weapons := weapons.duplicate()
	historical_weapons.append(DataLoader.read_json(LEGACY + "weapon_shape.json", []))
	var alias_recipe := fusion.duplicate(true)
	alias_recipe.ingredients[0].shape_id = "triangle"
	alias_recipe.ingredients[1].shape_id = "shape.bend"
	_write_tables(historical_weapons, enemies, [alias_recipe], [])
	errors.clear()
	var mixed := ContentCatalog.load_directory(_root, errors, profiles)
	_check(mixed != null and mixed.weapon(&"triangle").id == &"triangle" and mixed.weapon(&"shape.triangle").id == &"shape.triangle"
		and mixed.fusion(&"fusion.inkhouse").ingredients[0].shape_id == &"shape.triangle"
		and mixed.fusion(&"fusion.inkhouse").ingredients[1].shape_id == &"shape.bend",
		"MVP alias, explicit historical definition, and workshop-only ingredient can coexist: %s" % str(errors))

	_verify_shared_profile_rules(profiles)
	_verify_workshop_scale(profiles)

	var bad_weapons: Array = weapons.duplicate(true)
	bad_weapons.append(bad_weapons[0].duplicate(true))
	bad_weapons[1]["combat"]["params"]["penetration"] = 2.5
	bad_weapons[1]["topology"]["strokes"][1]["to"] = 99
	bad_weapons[1]["typo"] = true
	var bad_enemies: Array = enemies.duplicate(true)
	bad_enemies[0]["stats"]["hp"] = "lots"
	bad_enemies[0]["mvp"]["drop"]["rare_chance"] = 1.01
	var cyclic: Dictionary = fusion.duplicate(true)
	cyclic["ingredients"][0]["shape_id"] = "construct.inkhouse"
	cyclic["ingredients"][1]["shape_id"] = "shape.not_found"
	var wrong_wave: Dictionary = wave.duplicate(true)
	wrong_wave["waves"][1]["index"] = 5
	wrong_wave["waves"][1]["events"][0]["at_s"] = wrong_wave["waves"][1]["duration_s"]
	wrong_wave["waves"][2]["events"][0]["id"] = wrong_wave["waves"][1]["events"][0]["id"]
	wrong_wave["waves"][14]["enemy_id"] = "enemy.dot"
	_write_tables(bad_weapons, bad_enemies, [cyclic], [wrong_wave])
	errors.clear()
	_check(ContentCatalog.load_directory(_root, errors, profiles) == null, "any invalid entry prevents publishing a partial catalog")
	_expect_error(errors, "shapes.json[1](triangle).combat.params.penetration", "integer")
	_expect_error(errors, "shapes.json[1](triangle).topology.strokes[1].to", "integer")
	_expect_error(errors, "shapes.json[1](triangle).typo", "unknown field")
	_expect_error(errors, "(stick).id", "duplicate ID")
	_expect_error(errors, "archetypes.json[0](enemy.dot).stats.hp", "number")
	_expect_error(errors, "archetypes.json[0](enemy.dot).mvp.drop.rare_chance", "number")
	_expect_error(errors, "fusion.json[0](fusion.inkhouse).ingredients[0].shape_id", "cycle")
	_expect_error(errors, "fusion.json[0](fusion.inkhouse).ingredients[1].shape_id", "unknown shape ID")
	_expect_error(errors, "timelines.json[0](wave.draft_page_v12).waves[1].index", "contiguous")
	_expect_error(errors, "waves[1].events[0](event.guide_ink).at_s", "strictly earlier")
	_expect_error(errors, "waves[2].events[0](event.guide_ink).id", "duplicate event")
	_expect_error(errors, "waves[14].enemy_id", "expected a boss enemy")
	_check(ContentCatalog.current() == production, "invalid loads do not replace the live catalog")

	var bad_slice: Dictionary = DataLoader.read_json("res://data/" + SLICE, [])
	bad_slice["schema_version"] = 1
	bad_slice["board"]["grid_size"] = [5.5, 5]
	bad_slice["economy"]["structure_rounding_centi"] = 7
	bad_slice["economy"]["thicken_price_centi"] = 2.5
	bad_slice["waves"][0]["groups"][0]["enemy_id"] = "enemy.not_found"
	bad_slice["waves"][0]["groups"][0]["start_s"] = 20
	_write_tables(weapons, enemies, [fusion], [wave])
	_write(SLICE, JSON.stringify(bad_slice))
	var bad_patterns: Array = DataLoader.read_json("res://data/" + PATTERNS, [])
	bad_patterns[0]["template"]["edges"][0]["to"] = 0
	var conflict: Dictionary = bad_patterns[3].duplicate(true)
	conflict["id"] = "pattern.conflict"
	conflict["variant_id"] = "variant.triangle_wide"
	bad_patterns.append(conflict)
	var duplicate_id: Dictionary = bad_patterns[3].duplicate(true)
	duplicate_id["priority"] = 90
	bad_patterns.append(duplicate_id)
	var wrong_topology: Dictionary = bad_patterns[2].duplicate(true)
	wrong_topology["id"] = "pattern.invalid_bend"
	wrong_topology["template"] = bad_patterns[3]["template"]
	bad_patterns.append(wrong_topology)
	_write(PATTERNS, JSON.stringify(bad_patterns))
	errors.clear()
	_check(ContentCatalog.load_directory(_root, errors, profiles) == null, "invalid M2 slice is rejected atomically")
	_expect_error(errors, "slice.json.schema_version", "[3, 4]")
	_expect_error(errors, "slice.json.board.grid_size[0]", "integer")
	_expect_error(errors, "slice.json.economy.structure_rounding_centi", "exact centi-ink refunds")
	_expect_error(errors, "slice.json.economy.thicken_price_centi", "integer")
	_expect_error(errors, "slice.json.waves[0].groups[0].enemy_id", "unknown enemy ID")
	_expect_error(errors, "slice.json.waves[0].groups[0].lanes[0]", "before wave end")
	_expect_error(errors, "slice.json[0](pattern.line).template.edges[0].to", "distinct endpoint")
	_expect_error(errors, "(pattern.conflict).priority", "different result")
	_expect_error(errors, "(pattern.triangle_tip).id", "duplicate ID")
	_expect_error(errors, "(pattern.invalid_bend).template", "declared topology and geometry")

	# Both v1 documents deliberately fail the production v2 gate.
	_write_tables(weapons, enemies, [DataLoader.read_json(LEGACY + "fusion_recipe.json", [])], [DataLoader.read_json(LEGACY + "wave_timeline.json", [])])
	errors.clear()
	_check(ContentCatalog.load_directory(_root, errors, profiles) == null, "v1 fusion and timeline are not silently reinterpreted")
	_expect_error(errors, "fusion.json[0](fusion.inkhouse).schema_version", "[2, 2]")
	_expect_error(errors, "timelines.json[0](wave.draft_page_standard).schema_version", "[2, 2]")

	_write_tables(weapons, enemies, [], [])
	_write(TIMELINES, "{ invalid JSON")
	DirAccess.remove_absolute(_root.path_join(FUSIONS))
	errors.clear()
	_check(ContentCatalog.load_directory(_root, errors, profiles) == null, "missing or corrupt JSON is fatal, not an empty table fallback")
	_expect_error(errors, "timelines.json:1", "JSON parse error")
	_expect_error(errors, "fusion.json", "could not open")
	_cleanup()
	print("INK CONFIG %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _verify_workshop_scale(profiles: Dictionary[StringName, Array]) -> void:
	var raw: Dictionary = DataLoader.read_json("res://data/" + SLICE, [])
	var legacy := raw.duplicate(true)
	legacy.schema_version = 3
	legacy.board.erase("world_px_per_grid")
	legacy.profiles.STICK.reach_px = 92
	legacy.profiles.FALLBACK_WHIP.reach_px = 104
	legacy.profiles.HAMMER.handle_px_per_grid = 15
	legacy.profiles.BEND.flight.contact_radius_px = 17
	for profile: Dictionary in legacy.profiles.values():
		if profile.has("size_curve"):
			profile.size_curve.merge({"reach_per_grid": 9, "min_reach_px": 32, "max_reach_px": 600})
	_write(SLICE, JSON.stringify(legacy))
	var errors: Array[String] = []
	var catalog := ContentCatalog.load_directory(_root, errors, profiles)
	_check(catalog != null, "v3 ranges and geometry overrides migrate at load: %s" % str(errors))
	if catalog != null:
		var slice := catalog.workshop_slice()
		_check(is_equal_approx(slice.board.world_px_per_grid, 30.0)
			and is_equal_approx(slice.profile(GridPatternRecognizer.Form.BEND).reach, 114.0)
			and is_equal_approx(slice.profile(GridPatternRecognizer.Form.STICK).cooldown_per_grid, 0.10),
			"v3 adopts the shared scale and retains authored effect distances and timing")

	raw.board.world_px_per_grid = 42.5
	_write(SLICE, JSON.stringify(raw))
	errors.clear()
	catalog = ContentCatalog.load_directory(_root, errors, profiles)
	_check(catalog != null and is_equal_approx(catalog.workshop_slice().board.world_px_per_grid, 42.5),
		"v4 reads a custom world scale from the file: %s" % str(errors))

	raw.board.world_px_per_grid = 0
	raw.profiles.HAMMER.handle_px_per_grid = 15
	raw.profiles.BEND.flight.contact_radius_px = 17
	raw.profiles.STICK.reach_px = 92
	raw.profiles.TIP_TRIANGLE.size_curve.max_reach_px = 505
	raw.profiles.WIDE_TRIANGLE.reach_px = 400
	_write(SLICE, JSON.stringify(raw))
	errors.clear()
	_check(ContentCatalog.load_directory(_root, errors, profiles) == null, "v4 rejects retired parameters and invalid effect scaling")
	_expect_error(errors, "board.world_px_per_grid", "finite number")
	_expect_error(errors, "HAMMER.handle_px_per_grid", "unknown field")
	_expect_error(errors, "BEND.flight.contact_radius_px", "unknown field")
	_expect_error(errors, "STICK.reach_px", "unknown field")
	_expect_error(errors, "TIP_TRIANGLE.size_curve.max_reach_px", "unknown field")
	_expect_error(errors, "WIDE_TRIANGLE.reach_px", "equal span")


func _verify_shared_profile_rules(profiles: Dictionary[StringName, Array]) -> void:
	var patterns: Array = DataLoader.read_json("res://data/" + PATTERNS, [])
	var alternate: Dictionary = patterns[3].duplicate(true)
	alternate.id = "pattern.fixture_alternate"
	alternate.blueprint_id = "blueprint.fixture_alternate"
	alternate.geometry_rule_id = patterns[4].geometry_rule_id
	alternate.template = patterns[4].template
	alternate.priority += 10
	patterns.append(alternate)
	_write(PATTERNS, JSON.stringify(patterns))
	var errors: Array[String] = []
	var catalog := ContentCatalog.load_directory(_root, errors, profiles)
	_check(catalog != null, "two different geometric predicates can target one attack profile: %s" % str(errors))
	if catalog == null:
		return
	var board := catalog.workshop_slice().board
	for row: Dictionary in [patterns[3], alternate]:
		var strokes: Array[BoardStroke] = []
		for edge: Dictionary in row.template.edges:
			var a: Array = row.template.points[int(edge.from)]
			var b: Array = row.template.points[int(edge.to)]
			strokes.append(BoardStroke.new(strokes.size() + 1, Vector2i(a[0], a[1]), Vector2i(b[0], b[1])))
		var hit := GridPatternRecognizer.recognize(strokes, board)
		_check(hit.form == GridPatternRecognizer.Form.TIP_TRIANGLE and hit.rule_id == StringName(row.id)
			and hit.blueprint_id == StringName(row.blueprint_id), "loaded rule %s keeps its own identity and blueprint" % row.id)


func _add_fixture_definitions(weapons: Array, enemies: Array) -> void:
	for i: int in 6:
		var alias: Dictionary = enemies[0].duplicate(true)
		alias["id"] = ["enemy.heavy_dot", "enemy.double_line", "enemy.open_square", "enemy.roving_edge",
			"enemy.crosspage_cutter", "enemy.massive_drop"][i]
		alias["population_class"] = "elite"
		enemies.append(alias)
	var closer: Dictionary = enemies[0].duplicate(true)
	closer["id"] = "enemy.closer"
	closer["population_class"] = "boss"
	enemies.append(closer)
	for id: String in ["enemy.flanker_ring", "enemy.line_copyist"]:
		var regular: Dictionary = enemies[0].duplicate(true)
		regular["id"] = id
		enemies.append(regular)
	var legacy_enemy: Dictionary = DataLoader.read_json(LEGACY + "enemy_archetype.json", [])
	# The old enemy fixture is parsed independently; the real MVP ID must not be overwritten.
	legacy_enemy["id"] = "enemy.fixture_bulwark"
	enemies.append(legacy_enemy)

	var result: Dictionary = weapons[1].duplicate(true)
	result["id"] = "construct.inkhouse"
	result["tier"] = 3
	result["slot_weight"] = 2
	result["required_strokes"] = null
	result["topology"] = {"mode": "parts", "closed": true, "parts": [
		{"shape_id": "shape.triangle", "offset": [0, -0.5], "rotation_deg": 0, "scale": 1},
		{"shape_id": "shape.square", "offset": [0, 0.5], "rotation_deg": 0, "scale": 1},
	]}
	weapons.append(result)


func _fixture_profiles() -> Dictionary[StringName, Array]:
	return {
		&"growth": ["growth.projectile"],
		&"visual": ["visual.teal_triangle", "visual.square_bulwark"],
		&"drop_table": ["drop.bulwark_basic"],
		&"arena": ["arena.draft_page"],
		&"difficulty": ["difficulty.draft_page"],
		&"budget": ["budget.draft_page"],
		&"spawn": ["spawn.learn", "spawn.choose", "spawn.press", "spawn.build", "spawn.remix", "spawn.exam"],
		&"placement": ["placement.bulwark_edge", "placement.fold_exposed_lane"],
		&"environment": ["rule.guide_ink", "rule.eraser_patch", "rule.compass_compact", "rule.blank_island", "rule.overwrite_corridor", "rule.fold_page"],
		&"reward": ["grant.ink_ticket_1", "grant.ink_ticket_2", "grant.ink_ticket_3", "grant.color_ink_one", "grant.open_square_rewards", "grant.crosspage_cutter_rewards"],
		&"boss_phase": ["boss.closer_three_phases"],
	}


func _verify_legacy_examples(catalog: ContentCatalog, profiles: Dictionary[StringName, Array]) -> void:
	var errors: Array[String] = []
	var links: ConfigLinks = ConfigLinks.new()
	var fixture: ConfigCheck = ConfigCheck.new(LEGACY + "fusion_recipe.json", errors)
	links.declare(&"inheritance", &"inherit.half_max_per_stat", fixture)
	var weapons: Dictionary[StringName, WeaponRecipe] = {}
	for id: StringName in [&"shape.triangle", &"shape.square", &"construct.inkhouse"]:
		links.declare(&"weapon", id, fixture)
		weapons[id] = catalog.weapon(id)
	links.register_shapes(weapons, fixture)
	var legacy: Dictionary = DataLoader.read_json(fixture.path, errors)
	var recipe: FusionRecipeConfig = FusionConfigLoader.parse(legacy, fixture, links, weapons, true)
	links.validate()
	_check(errors.is_empty() and recipe.not_before_wave == 0, "legacy fusion fixture is valid only through the explicit legacy path: %s" % str(errors))

	var legacy_wave: Dictionary = DataLoader.read_json(LEGACY + "wave_timeline.json", errors)
	_verify_legacy_timeline(legacy_wave, catalog, profiles, errors)
	_check(errors.is_empty(), "old timeline fixture covers its legacy clock without becoming a v2 timeline: %s" % str(errors))


func _verify_legacy_timeline(row: Dictionary, catalog: ContentCatalog, profiles: Dictionary[StringName, Array], errors: Array[String]) -> void:
	var at: ConfigCheck = ConfigCheck.new(LEGACY + "wave_timeline.json", errors)
	at.keys(row, ["schema_version", "id", "arena_id", "duration_s", "budget_profile_id", "difficulty_profile_id", "phases", "boss"])
	at.child("schema_version").integer(row.get("schema_version"), 1, 1)
	at.child("arena_id").text(row.get("arena_id"), profiles[&"arena"])
	at.child("difficulty_profile_id").text(row.get("difficulty_profile_id"), profiles[&"difficulty"])
	at.child("budget_profile_id").text(row.get("budget_profile_id"), profiles[&"budget"])
	var duration: float = at.child("duration_s").number(row.get("duration_s"), 0.000001)
	var phases: Array = at.child("phases").list(row.get("phases"), 1)
	var end: float = 0.0
	for i: int in phases.size():
		var phase: Dictionary = phases[i]
		var phase_at: ConfigCheck = at.child("phases").item(i, phase)
		phase_at.child("from_s").number(phase.get("from_s"), end, end)
		end = phase_at.child("to_s").number(phase.get("to_s"), end + 0.000001, duration)
		for event: Dictionary in phase_at.child("events").list(phase.get("events")):
			phase_at.child("events").child(str(event.get("id"))).child("at_s").number(event.get("at_s"), phase["from_s"], end - 0.000001)
	at.child("duration_s").number(end, duration, duration)
	var boss: Dictionary = at.child("boss").object(row.get("boss"))
	at.child("boss.at_s").number(boss.get("at_s"), duration, duration)
	var enemy: EnemyArchetype = catalog.enemy(StringName(boss.get("enemy_id", "")))
	if enemy == null or enemy.population_class != &"boss":
		at.error("boss.enemy_id", "expected a boss")
	at.child("boss.phase_profile_id").text(boss.get("phase_profile_id"), profiles[&"boss_phase"])


func _write_tables(weapons: Array, enemies: Array, fusions: Array, timelines: Array) -> void:
	_write(WEAPONS, JSON.stringify(weapons))
	_write(ENEMIES, JSON.stringify(enemies))
	_write(FUSIONS, JSON.stringify(fusions))
	_write(TIMELINES, JSON.stringify(timelines))
	_write(SLICE, FileAccess.get_file_as_string("res://data/" + SLICE))
	_write(PATTERNS, FileAccess.get_file_as_string("res://data/" + PATTERNS))


func _write(relative_path: String, text: String) -> void:
	var target: String = _root.path_join(relative_path)
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	var file: FileAccess = FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		_check(false, "write test fixture %s" % target)
		return
	file.store_string(text)


func _cleanup() -> void:
	for path: String in [PATTERNS, WEAPONS, ENEMIES, FUSIONS, TIMELINES, SLICE]:
		var target: String = _root.path_join(path)
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)
		DirAccess.remove_absolute(target.get_base_dir())
	DirAccess.remove_absolute(_root)


func _expect_error(errors: Array[String], field: String, detail: String) -> void:
	for error: String in errors:
		if field in error and detail in error:
			_check(true, field)
			return
	_check(false, "expected %s (%s) in %s" % [field, detail, str(errors)])


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
