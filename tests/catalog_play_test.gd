extends SceneTree

## Draw every registered, named example from an empty slot in the formal
## workshop. Geometry, billing, loadout and combat all go through game code.
const FORMAL := preload("res://scenes/workshop_game.tscn")
const Store := preload("res://scripts/shape_library/shape_store.gd")
const Identity := preload("res://scripts/shape_library/shape_identity.gd")
const Form = WorkshopForms.Form
const Mode = WorkshopSliceConfig.Mode
const TARGET_HP := 1000.0
const TIMEOUT_TICKS := 150

var checks := 0
var failures := 0
var _profile := "user://catalog-play-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var board := ContentCatalog.current().workshop_slice().board
	var library := Store.new()
	var originals := library.load_all()
	_check(library.last_error.is_empty(), library.last_error)
	var patterns := {}
	var forms := {}
	var shapes := {}
	var outlines := {}
	var blueprints := {}
	var bindings := {}
	var paid := 0
	var effective := 0
	for rule in board.patterns:
		var key: String = Form.keys()[rule.form]
		_check(not patterns.has(rule.id), "duplicate rule %s" % rule.id)
		patterns[rule.id] = key
		forms[key] = true
		shapes[rule.shape_id] = true
		var outline := _outline_key(rule.example(board.grid_size))
		_check(not outline.is_empty() and outlines.get(outline, rule.shape_id) == rule.shape_id,
			"%s does not present a rescaled existing shape as a new silhouette" % rule.id)
		outlines[outline] = rule.shape_id
		blueprints[rule.blueprint_id] = true
		_check(not rule.blueprint_id.is_empty(), "%s has a discovery key" % rule.id)
		for entry: Dictionary in originals:
			var link: Dictionary = entry.get("binding", {})
			if link.get("pattern_id", "") == rule.id and link.get("form", "") == key:
				bindings[rule.id] = true
				break
		_check(bindings.has(rule.id), "%s / %s is represented in the shape library" % [rule.id, key])
		var game := FORMAL.instantiate() as WorkshopGame
		game.blueprint_path = _profile
		root.add_child(game)
		if _equip(game, rule):
			paid += 1
			if await _fight(game, rule):
				effective += 1
		paused = false
		game.queue_free()
		await process_frame
	var named := 0
	for name in WorkshopForms.PROFILES:
		if WorkshopForms.PROFILES[name].has("topology"):
			named += 1
			_check(forms.has(name), "named combat profile without playable template: " + name)
	_check(forms.size() == named and named >= 56, "all named forms are covered, excluding fallbacks")
	_check(shapes.size() >= 54 and outlines.size() >= shapes.size(), "distinct shape IDs and visible templates")
	_check(paid == board.patterns.size() and effective == paid, "every paid example caused a real hit or block")
	# A second authoring variant, a fallback drawing or an unbound original
	# must not inflate the playable total. A shape may have several forms.
	print("CATALOG templates=%d forms=%d shapes=%d outlines=%d blueprints=%d originals=%d extra_originals=%d paid=%d effective=%d" % [
		patterns.size(), forms.size(), shapes.size(), outlines.size(), blueprints.size(), originals.size(),
		originals.size() - bindings.size(), paid, effective])
	if FileAccess.file_exists(_profile):
		DirAccess.remove_absolute(_profile)
	print("INK CATALOG PLAY %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _outline_key(lines: Array[BoardStroke]) -> String:
	var strokes := []
	for line in lines:
		var points := [[line.a.x, line.a.y], [line.b.x, line.b.y]]
		if line.kind == BoardStroke.Kind.ARC:
			points.insert(1, [line.via.x, line.via.y])
		strokes.append({"kind": ["line", "circle", "arc"][line.kind], "points": points})
	return Identity.key(strokes)


func _equip(game: WorkshopGame, rule: WorkshopPatternRule) -> bool:
	var before := failures
	var board := game.config.board
	var lines := rule.example(board.grid_size)
	var expected := 0
	for line in lines:
		expected += board.stroke_cost(line)
	game.ledger.credit(expected)
	game._finish_battle(1)
	var editor := game.editor
	var draft := editor._draft
	# Store rather than erase the starter. Re-drawing an erased historical
	# line in the same slot could otherwise restore its free ID and payment.
	draft.swap_slots(0, 2)
	draft.edit_slot(0)
	_check(draft.strokes().is_empty() and draft.slot_strokes(2)[0].id == 1, "%s starts empty" % rule.id)
	for line in lines:
		if line.kind == BoardStroke.Kind.LINE:
			editor._edit_line(line.a, line.b)
		else:
			editor._edit_curve(line)
	var price := game.ledger.quote(draft)
	var wallet := game.ledger.balance
	_check(price.error.is_empty() and expected > 0 and price.spent == expected and price.refunded == 0
			and price.new_costs.size() == lines.size(), "%s gets a complete paid quote" % rule.id)
	_check(price.match_result.rule_id == rule.id and price.match_result.form == rule.form
			and price.match_result.usable_strokes.size() == lines.size(), "%s recognizes the complete example" % rule.id)
	if failures != before:
		return false
	var preview := editor._resolved
	editor._request_departure()
	game._next_spawn = game.config.waves[1].spawns.size()
	_check(game.phase == WorkshopGame.Phase.BATTLE and game.wave == 2 and not paused
			and wallet - game.ledger.balance == expected, "%s pays at departure" % rule.id)
	var actual := 0
	for line in game.ledger.slot_strokes(0):
		if line.id > 1:
			actual += line.paid_black_ink
	_check(actual == expected and game.ledger.slot_strokes(2)[0].id == 1, "%s owns paid strokes, starter stays in reserve" % rule.id)
	var attack := game.combat_weapon.attack
	_check(game.player.rack.equipped_weapons().size() == 1 and attack == preview
			and attack.form == rule.form and attack.blueprint_id == rule.blueprint_id,
		"%s equips only its previewed weapon" % rule.id)
	return failures == before


func _fight(game: WorkshopGame, rule: WorkshopPatternRule) -> bool:
	var attack := game.combat_weapon.attack
	var uses: Array[int] = []
	attack.effective_use.connect(func(source: WorkshopAttack): uses.append(source.get_instance_id()), CONNECT_ONE_SHOT)
	var guard := rule.form in [Form.SQUARE, Form.RECTANGLE]
	var targets: Array[InkEnemy] = []
	var incoming: InkProjectile
	var player_hp := game.player.health.current
	if guard:
		# No actors on the rim. Only interception can trigger effective_use.
		incoming = WorkshopWeapon.PROJECTILE.instantiate() as InkProjectile
		incoming.position = game.shots.to_local(game.player.global_position + Vector2.RIGHT * (attack.effect_radius + 125.0))
		incoming.setup(Vector2.LEFT, 580.0, 900.0, 10.0, 0, 1, true, InkArt.RED)
		game.shots.add_child(incoming)
	else:
		var distance := clampf(attack.acquisition_reach() * 0.54, 46.0, 160.0)
		if attack.mode == Mode.HAMMER:
			distance = attack.beats[0].origin.x
		if attack.mode in [Mode.PROJECTILES, Mode.PULSE]:
			distance = maxf(distance, attack.beats[0].origin.length() + attack.star_radius + 25.0)
		# A frontal anchor and two slightly farther flankers also cover split
		# shots, offset tines and attacks whose center line is deliberately safe.
		for offset in [Vector2(distance, 0), Vector2(distance + 14, 22), Vector2(distance + 14, -22)]:
			game._spawn_enemy_at(&"enemy.dot", game.player.global_position + offset, 0.0)
			var enemy := game.enemies.get_child(-1) as InkEnemy
			enemy.health.maximum = TARGET_HP
			enemy.health.current = TARGET_HP
			enemy.set_physics_process(false)
			targets.append(enemy)
	for tick in TIMEOUT_TICKS:
		await physics_frame
		if uses.is_empty():
			continue
		var effective := false
		if guard:
			effective = not is_instance_valid(incoming) and game.player.health.current == player_hp
		else:
			for enemy in targets:
				if enemy.health.current < TARGET_HP:
					effective = true
		if effective:
			var valid: bool = uses.front() == attack.get_instance_id() and game.blueprints.knows(rule.blueprint_id)
			_check(valid, "%s records the equipped source and a real discovery" % rule.id)
			return valid
	_check(false, "%s never produced a verified hit or block within %d ticks" % [rule.id, TIMEOUT_TICKS])
	return false
