class_name WeaponRack
extends Node2D

const WEAPON_SCENE: PackedScene = preload("res://scenes/weapons/ink_weapon.tscn")

var slots: Array[InkWeapon] = []
var shots: Node2D
var _equipped: Array[WorkshopWeapon] = []

var main_hand: WorkshopWeapon:
	get:
		return null if _equipped.is_empty() else _equipped[0]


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
		_equipped.append(child)


func _forget_weapon(child: Node) -> void:
	var weapon := child as WorkshopWeapon
	if weapon == null:
		return
	var was_main := main_hand == weapon
	_equipped.erase(weapon)
	if was_main and is_instance_valid(weapon.wielder):
		weapon.wielder.clear_workshop_hand()
