class_name WaveConfigLoader
extends RefCounted


static func parse(row: Dictionary, check: ConfigCheck, links: ConfigLinks, enemies: Dictionary[StringName, EnemyArchetype]) -> WaveTimelineConfig:
	var result: WaveTimelineConfig = WaveTimelineConfig.new()
	check.keys(row, ["schema_version", "id", "arena_id", "difficulty_profile_id", "budget_profile_id", "waves"])
	check.child("schema_version").integer(row.get("schema_version"), 2, 2)
	result.id = StringName(check.child("id").text(row.get("id")))
	links.declare(&"timeline", result.id, check.child("id"))
	result.arena_id = links.refer(&"arena", row.get("arena_id"), check.child("arena_id"))
	result.difficulty_profile_id = links.refer(&"difficulty", row.get("difficulty_profile_id"), check.child("difficulty_profile_id"))
	result.budget_profile_id = links.refer(&"budget", row.get("budget_profile_id"), check.child("budget_profile_id"))
	var at: ConfigCheck = check.child("waves")
	var rows: Array = at.list(row.get("waves"), 2, 65535)
	var event_ids: Dictionary[StringName, String] = {}
	for i: int in rows.size():
		var location: ConfigCheck = at.item(i, rows[i])
		var wave_row: Dictionary = location.object(rows[i])
		var wave: WaveTimelineConfig.Wave = WaveTimelineConfig.Wave.new()
		wave.index = location.child("index").integer(wave_row.get("index"), 1, 65535)
		if wave.index != i + 1:
			location.error("index", "waves must be contiguous; expected %d" % [i + 1])
		var expected_kind: String = "boss" if i == rows.size() - 1 else "normal"
		wave.kind = StringName(location.child("kind").text(wave_row.get("kind"), [expected_kind]))
		match wave.kind:
			&"normal":
				_normal(wave_row, location, links, enemies, event_ids, wave)
				result.normal_duration_s += wave.duration_s
			&"boss":
				_boss(wave_row, location, links, enemies, wave)
		result.waves.append(wave)
	return result


static func _normal(row: Dictionary, check: ConfigCheck, links: ConfigLinks, enemies: Dictionary[StringName, EnemyArchetype],
	event_ids: Dictionary[StringName, String], wave: WaveTimelineConfig.Wave) -> void:
	check.keys(row, ["index", "kind", "duration_s", "spawn_profile_id", "events", "clear_reward"], ["weight_gates"])
	wave.duration_s = check.child("duration_s").number(row.get("duration_s"), 0.000001)
	wave.spawn_profile_id = links.refer(&"spawn", row.get("spawn_profile_id"), check.child("spawn_profile_id"))
	if row.has("weight_gates"):
		var gate_list: ConfigCheck = check.child("weight_gates")
		var gates: Array = gate_list.list(row["weight_gates"])
		var seen: Dictionary[StringName, bool] = {}
		for i: int in gates.size():
			var at: ConfigCheck = gate_list.item(i)
			var gate_row: Dictionary = at.object(gates[i])
			at.keys(gate_row, ["enemy_id", "available_from_s"])
			var gate: WaveTimelineConfig.WeightGate = WaveTimelineConfig.WeightGate.new()
			gate.enemy_id = _enemy(gate_row.get("enemy_id"), at.child("enemy_id"), links, enemies, &"regular")
			if seen.has(gate.enemy_id):
				at.error("enemy_id", "duplicate weight gate")
			seen[gate.enemy_id] = true
			gate.disabled = gate_row.get("available_from_s") == null
			if not gate.disabled:
				gate.available_from_s = _time(gate_row["available_from_s"], at.child("available_from_s"), wave.duration_s)
			wave.weight_gates.append(gate)
	var event_list: ConfigCheck = check.child("events")
	var events: Array = event_list.list(row.get("events"))
	for i: int in events.size():
		var at: ConfigCheck = event_list.item(i, events[i])
		var event: WaveTimelineConfig.WaveEvent = _event(at.object(events[i]), at, links, enemies, wave.duration_s)
		if event_ids.has(event.id):
			at.error("id", "duplicate event ID %s (first declared at %s)" % [event.id, event_ids[event.id]])
		else:
			event_ids[event.id] = at.path
		wave.events.append(event)
	var reward_at: ConfigCheck = check.child("clear_reward")
	var reward: Dictionary = reward_at.object(row.get("clear_reward"))
	reward_at.keys(reward, ["black_ink", "color_ink"], ["ink_ticket_grant_id"])
	wave.black_ink = reward_at.child("black_ink").integer(reward.get("black_ink"))
	wave.color_ink = reward_at.child("color_ink").integer(reward.get("color_ink"))
	if reward.has("ink_ticket_grant_id"):
		wave.ink_ticket_grant_id = links.refer(&"reward", reward["ink_ticket_grant_id"], reward_at.child("ink_ticket_grant_id"))


static func _event(row: Dictionary, check: ConfigCheck, links: ConfigLinks, enemies: Dictionary[StringName, EnemyArchetype],
	duration: float) -> WaveTimelineConfig.WaveEvent:
	var event: WaveTimelineConfig.WaveEvent = WaveTimelineConfig.WaveEvent.new()
	check.keys(row, ["id", "at_s", "kind", "payload"])
	event.id = StringName(check.child("id").text(row.get("id")))
	event.at_s = _time(row.get("at_s"), check.child("at_s"), duration)
	event.kind = StringName(check.child("kind").text(row.get("kind"), ["spawn", "environment", "pickup", "regular_cutoff"]))
	var at: ConfigCheck = check.child("payload")
	var payload: Dictionary = at.object(row.get("payload"))
	match event.kind:
		&"spawn":
			at.keys(payload, ["enemy_id", "count", "telegraph_s"], ["reward_profile_id"])
			event.enemy_id = _enemy(payload.get("enemy_id"), at.child("enemy_id"), links, enemies)
			var archetype: EnemyArchetype = enemies.get(event.enemy_id)
			if archetype != null and archetype.population_class == &"boss":
				at.error("enemy_id", "a normal wave event cannot spawn a boss-class enemy")
			event.count = at.child("count").integer(payload.get("count"), 1)
			event.telegraph_s = at.child("telegraph_s").number(payload.get("telegraph_s"), 0.0)
			if payload.has("reward_profile_id"):
				event.reward_profile_id = links.refer(&"reward", payload["reward_profile_id"], at.child("reward_profile_id"))
		&"environment":
			at.keys(payload, ["rule_profile_id", "telegraph_s", "duration_s"])
			event.rule_profile_id = links.refer(&"environment", payload.get("rule_profile_id"), at.child("rule_profile_id"))
			event.telegraph_s = at.child("telegraph_s").number(payload.get("telegraph_s"), 0.0)
			event.duration_s = at.child("duration_s").number(payload.get("duration_s"), 0.000001)
		&"pickup":
			at.keys(payload, ["placement_profile_id"], ["black_ink", "color_ink"])
			event.placement_profile_id = links.refer(&"placement", payload.get("placement_profile_id"), at.child("placement_profile_id"))
			event.black_ink = at.child("black_ink").integer(payload.get("black_ink", 0))
			event.color_ink = at.child("color_ink").integer(payload.get("color_ink", 0))
			if event.black_ink + event.color_ink <= 0:
				at.error("color_ink", "pickup must award at least one black or color ink")
		&"regular_cutoff":
			at.keys(payload, ["flush_pending"])
			event.flush_pending = at.child("flush_pending").boolean(payload.get("flush_pending"))
	return event


static func _boss(row: Dictionary, check: ConfigCheck, links: ConfigLinks, enemies: Dictionary[StringName, EnemyArchetype],
	wave: WaveTimelineConfig.Wave) -> void:
	check.keys(row, ["index", "kind", "enemy_id", "phase_profile_id", "target_duration_s"])
	wave.boss_enemy_id = _enemy(row.get("enemy_id"), check.child("enemy_id"), links, enemies, &"boss")
	wave.boss_phase_profile_id = links.refer(&"boss_phase", row.get("phase_profile_id"), check.child("phase_profile_id"))
	var at: ConfigCheck = check.child("target_duration_s")
	var duration: Dictionary = at.object(row.get("target_duration_s"))
	at.keys(duration, ["min", "max"])
	wave.min_target_duration_s = at.child("min").number(duration.get("min"), 0.000001)
	wave.max_target_duration_s = at.child("max").number(duration.get("max"), wave.min_target_duration_s)


static func _time(value: Variant, check: ConfigCheck, duration: float) -> float:
	var result: float = check.number(value, 0.0)
	if result >= duration:
		check.error("", "must be strictly earlier than the end of the wave (%s s)" % duration)
	return result


static func _enemy(value: Variant, check: ConfigCheck, links: ConfigLinks, enemies: Dictionary[StringName, EnemyArchetype],
	required_class: StringName = &"") -> StringName:
	var id: StringName = links.refer(&"enemy", value, check)
	var archetype: EnemyArchetype = enemies.get(id)
	if archetype != null and required_class != &"" and archetype.population_class != required_class:
		check.error("", "expected a %s enemy, got %s" % [required_class, archetype.population_class])
	return id
