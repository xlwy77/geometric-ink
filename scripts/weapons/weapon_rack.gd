class_name WeaponRack
extends Node2D

const WEAPON_SCENE: PackedScene = preload("res://scenes/weapons/ink_weapon.tscn")

var slots: Array[InkWeapon] = []
var shots: Node2D
var _equipped: Array[WorkshopWeapon] = []

var main_hand: WorkshopWeapon:
	get:
		return null if _equipped.is_empty() else _equipped[0]

var off_hand: WorkshopWeapon:
	get:
		return _equipped[1] if _equipped.size() > 1 else null


func _init() -> void:
	child_entered_tree.connect(_register_weapon)
	child_exiting_tree.connect(_forget_weapon)


func add_slot() -> InkWeapon:
	if slots.size() >= InkRules.MAX_SLOTS or shots == null:
		return null
	var weapon: InkWeapon = WEAPON_SCENE.instantiate() as InkWeapon
	weapon.slot = slots.size()
	weapon.shots = shots
	add_child(weapon)
	slots.append(weapon)
	return weapon


func equipped_weapons() -> Array[WorkshopWeapon]:
	return _equipped.duplicate()


func set_loadout(wielder: InkPlayer, attacks: Array[WorkshopAttack], effects: Node2D) -> void:
	var count := mini(attacks.size(), WorkshopDraft.WEAPON_COUNT)
	while _equipped.size() > count:
		unmount(_equipped.back())
	for i in count:
		if i == _equipped.size():
			mount(wielder, attacks[i], effects)
		else:
			_equipped[i].equip_attack(attacks[i], effects)


func loadout_summary(show_ranges := false) -> String:
	var parts := PackedStringArray()
	for i in _equipped.size():
		var attack := _equipped[i].attack
		if attack == null:
			continue
		var text := attack.title
		if _equipped.size() > 1:
			text = ("主手 " if i == 0 else "副手 ") + text
		if show_ranges:
			text += " · " + attack.range_label()
		parts.append(text)
	return " / ".join(parts)


func mount(wielder: InkPlayer, attack: WorkshopAttack, effects: Node2D) -> WorkshopWeapon:
	if attack == null or effects == null or wielder == null or wielder.rack != self:
		return null
	var weapon := WorkshopWeapon.new()
	weapon.wielder = wielder
	add_child(weapon)
	weapon.equip_attack(attack, effects)
	return weapon


func unmount(weapon: WorkshopWeapon) -> void:
	if weapon in _equipped:
		remove_child(weapon)
		weapon.queue_free()


func _register_weapon(child: Node) -> void:
	if child is WorkshopWeapon:
		child.set_secondary(not _equipped.is_empty())
		_equipped.append(child)


func _forget_weapon(child: Node) -> void:
	var weapon := child as WorkshopWeapon
	if weapon == null:
		return
	var was_main := main_hand == weapon
	_equipped.erase(weapon)
	if was_main and is_instance_valid(weapon.wielder):
		weapon.wielder.clear_workshop_hand()
		if main_hand != null:
			main_hand.set_secondary(false)
