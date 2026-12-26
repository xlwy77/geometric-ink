class_name InkPlayer
extends CharacterBody2D

signal hit_feedback

enum WorkshopGesture { IDLE, SWEEP, SHOT, SLAM, THROW, CATCH, HAMMER_SLAM, THRUST }

# Same bone lengths for both hands, regardless of weapon size or aim.
const ARM_BONE := 11.0
const WALK_SPEED: float = 245.0
const ACCELERATION: float = 1550.0
const DECELERATION: float = 2020.0

var facing: float = 1.0
var gait: float = 0.0
var gait_blend: float = 0.0
var flash: float = 0.0
var impulse: Vector2 = Vector2.ZERO
var drive: Vector2 = Vector2.ZERO
var _workshop_hand: Vector2
var _workshop_shaft: Vector2
var _workshop_axis: Vector2 = Vector2.RIGHT
var _workshop_side: float = 1.0
var _workshop_gesture: WorkshopGesture = WorkshopGesture.IDLE
var _workshop_effort: float = 0.0
var _has_workshop_hand: bool = false

@onready var health: HealthComponent = $Health
@onready var hurtbox: HurtboxComponent = $Hurtbox
@onready var rack: WeaponRack = $WeaponRack


func _ready() -> void:
	health.damaged.connect(_on_damaged)
	hurtbox.impacted.connect(_on_impact)


func _on_damaged(_amount: float) -> void:
	flash = 0.16
	hit_feedback.emit()


func _on_impact(direction: Vector2, _slow_duration: float) -> void:
	impulse += direction


## The grip is a global point; axis is a direction in screen axes (right/down).
## Effort is clamped to [-1, 1]: -1 is anticipation, 0 neutral, +1 contact/release.
## Shaft is the world-space vector from the butt to the head joint for a two-handed grip.
func set_workshop_pose(point: Vector2, axis: Vector2, gesture: WorkshopGesture, effort: float,
		shaft: Vector2 = Vector2.ZERO) -> void:
	_workshop_hand = to_local(point)
	_workshop_shaft = to_local(point + shaft) - _workshop_hand
	_workshop_axis = Vector2(facing, 0.0) if axis.is_zero_approx() else axis.normalized()
	if not _has_workshop_hand:
		_workshop_side = facing
	# Keep the same leading shoulder while aiming nearly straight up or down.
	if absf(_workshop_axis.x) > 0.21:
		_workshop_side = signf(_workshop_axis.x)
	_workshop_gesture = gesture
	_workshop_effort = clampf(effort, -1.0, 1.0)
	_has_workshop_hand = true
	queue_redraw()


func clear_workshop_hand() -> void:
	_has_workshop_hand = false
	queue_redraw()


func _physics_process(delta: float) -> void:
	var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var acceleration: float = ACCELERATION if input != Vector2.ZERO else DECELERATION
	drive = drive.move_toward(input * WALK_SPEED, acceleration * delta)
	impulse = impulse.move_toward(Vector2.ZERO, 1050.0 * delta)
	velocity = drive + impulse
	move_and_slide()
	global_position = InkRules.clamp_to_arena(global_position, 18.0)
	if absf(input.x) > 0.05:
		facing = signf(input.x)
	gait_blend = move_toward(gait_blend, drive.length() / WALK_SPEED, delta * 8.0)
	gait += delta * 13.0 * gait_blend
	flash = maxf(0.0, flash - delta)
	queue_redraw()


func _draw() -> void:
	var color: Color = Color.WHITE if flash > 0.0 else InkArt.INK
	var shadow: PackedVector2Array = InkArt.polygon(16, 1.0, 0.0)
	for index: int in range(shadow.size()):
		shadow[index] = shadow[index] * Vector2(16.0, 4.0) + Vector2(0.0, 21.0)
	draw_colored_polygon(shadow, Color(InkArt.INK, 0.13))
	var cycle: float = sin(gait)
	var stride: float = cycle * 8.0 * gait_blend * facing
	var bounce: float = absf(cycle) * 2.3 * gait_blend
	var left_foot: Vector2 = Vector2(-5.0 + stride, 18.0 - maxf(0.0, -cycle * 5.0) * gait_blend)
	var right_foot: Vector2 = Vector2(5.0 - stride, 18.0 - maxf(0.0, cycle * 5.0) * gait_blend)
	if _has_workshop_hand:
		_draw_workshop_body(color, stride, bounce, left_foot, right_foot)
		return

	var skull: Vector2 = Vector2(2.0 * facing, -17.0 - bounce)
	var shoulder: Vector2 = Vector2(1.0 * facing, -7.0 - bounce)
	var hip: Vector2 = Vector2(0.0, 6.0 - bounce)
	_draw_skull(skull, color)
	InkArt.stroke(self, shoulder, hip, color, 3.6)
	InkArt.stroke(self, shoulder, shoulder + Vector2(-7.0 * facing - stride * 0.6, 8.0), color)
	InkArt.stroke(self, shoulder, shoulder + Vector2(8.0 * facing + stride * 0.6, 6.0), color)
	InkArt.stroke(self, hip, left_foot, color)
	InkArt.stroke(self, hip, right_foot, color)


func _draw_workshop_body(color: Color, stride: float, bounce: float, left_foot: Vector2, right_foot: Vector2) -> void:
	var aim: Vector2 = _workshop_axis
	var side: float = _workshop_side
	var windup: float = maxf(0.0, -_workshop_effort)
	var contact: float = maxf(0.0, _workshop_effort)
	var strength: float = 0.0 if _workshop_gesture == WorkshopGesture.IDLE else windup + contact
	var lean: Vector2 = Vector2.ZERO
	var counter: Vector2 = Vector2.ZERO
	var tuck: Vector2 = Vector2.ZERO
	var roll: float = 0.0
	var compression: float = 0.0
	var spread: float = 0.0
	var step: float = 0.0
	var lead_lift: float = 0.0
	var rear_lift: float = 0.0

	match _workshop_gesture:
		WorkshopGesture.SWEEP:
			# Twist with the grip's travel across the aim line, including reverse sweeps.
			var cross_axis: Vector2 = aim.orthogonal()
			var cross_body: float = clampf(_workshop_hand.dot(cross_axis) / 12.0, -1.0, 1.0)
			lean = aim * (7.0 * contact - 5.0 * windup) + cross_axis * (5.0 * cross_body * strength)
			counter = aim * (7.0 * windup - 10.0 * contact) - cross_axis * (7.0 * cross_body * strength)
			roll = 3.0 * cross_axis.y * cross_body * strength
			compression = 1.5 * windup + 2.0 * contact
			spread = 4.5 * strength
			step = 3.0 * contact - 2.0 * windup
			rear_lift = 3.0 * contact
		WorkshopGesture.THRUST:
			lean = aim * (11.0 * contact - 5.0 * windup)
			counter = -lean * 0.7
			compression = 3.0 * contact
			step = 8.0 * contact
			spread = 4.0 * strength
		WorkshopGesture.SHOT:
			# Set the shoulder into the shot, then let recoil travel back up the torso.
			var recoil: float = contact * contact
			lean = aim * (3.0 * windup + 5.0 * contact - 12.0 * recoil) + Vector2.UP * (2.0 * recoil)
			counter = aim * (4.0 * windup - 7.0 * recoil) + Vector2.UP * (4.0 * windup)
			tuck = -aim * (2.5 * recoil) + Vector2.DOWN * (1.5 * windup)
			roll = 2.0 * recoil - 1.5 * windup
			compression = 2.0 * windup + 1.0 * recoil
			spread = 3.5 * strength
			step = -2.0 * recoil
		WorkshopGesture.SLAM:
			# Load tall with the off-arm up, then bend deeply over a planted stance.
			lean = aim * (5.0 * contact - 3.0 * windup) + Vector2.UP * (5.5 * windup)
			counter = aim * (5.0 * windup - 5.0 * contact) + Vector2.UP * (10.0 * windup) + Vector2.DOWN * (4.0 * contact)
			tuck = Vector2.DOWN * (2.5 * contact)
			roll = 3.0 * contact - 3.0 * windup
			compression = 7.0 * contact - 1.5 * windup
			spread = 6.0 * strength
			step = 3.0 * contact
		WorkshopGesture.HAMMER_SLAM:
			# Plant the rear foot as the shaft rises, then transfer weight over
			# the leading knee. Both hand positions follow the moving shaft.
			lean = -aim * (5.0 * windup) + aim * (9.0 * contact)
			lean.y -= 4.0 * windup
			tuck = -aim * (2.0 * windup) + Vector2.DOWN * (3.0 * contact)
			roll = -4.0 * windup + 5.0 * contact
			compression = 1.0 - 3.0 * windup + 7.0 * contact
			spread = 2.0 + 5.0 * strength
			step = -3.0 * windup + 4.0 * contact
			lead_lift = 3.0 * windup
			rear_lift = 2.0 * contact
		WorkshopGesture.THROW:
			# Rock onto the rear foot, then reach through the release with a trailing foot.
			lean = aim * (11.0 * contact - 8.0 * windup)
			counter = aim * (9.0 * windup - 13.0 * contact) + Vector2.UP * (4.0 * windup + 4.0 * contact)
			tuck = aim * (2.0 * contact)
			roll = 4.0 * windup - 3.0 * contact
			compression = 2.5 * windup + 1.5 * contact
			spread = 4.5 * strength
			step = 6.0 * contact - 3.0 * windup
			lead_lift = 4.0 * windup
			rear_lift = 5.0 * contact
		WorkshopGesture.CATCH:
			# Meet the return before contact, then fold the elbows and sink to absorb it.
			lean = aim * (8.0 * windup - 7.0 * contact)
			counter = aim * (9.0 * windup + 3.0 * contact) + Vector2.UP * (6.0 * windup + 8.0 * contact)
			tuck = -aim * (2.5 * contact) + Vector2.DOWN * (2.0 * contact)
			roll = 2.5 * contact - 2.0 * windup
			compression = 5.0 * contact
			spread = 3.0 * windup + 5.0 * contact
			step = 3.0 * windup - 4.0 * contact
			lead_lift = 2.0 * windup

	var chest: Vector2 = Vector2(side, -7.0 - bounce + 0.68 * compression) + lean
	var hips: Vector2 = Vector2(lean.x * 0.33 + side * step * 0.28, 6.0 - bounce + compression)
	var shoulder_span: Vector2 = Vector2(3.4 * side, roll)
	var lead_shoulder: Vector2 = chest + shoulder_span
	var rear_shoulder: Vector2 = chest - shoulder_span
	var skull: Vector2 = Vector2(2.0 * side, -17.0 - bounce)
	skull += Vector2(lean.x * 0.53, lean.y * 0.36 + compression * 0.32) + tuck
	skull = skull.limit_length(21.5)

	# Retain the walk phase; at strong accents the feet settle into the gesture.
	var lead_rest: Vector2 = Vector2(5.0 * side, 18.0)
	var rear_rest: Vector2 = Vector2(-5.0 * side, 18.0)
	var lead_foot: Vector2 = (right_foot if side > 0.0 else left_foot).lerp(lead_rest, strength * 0.65)
	var rear_foot: Vector2 = (left_foot if side > 0.0 else right_foot).lerp(rear_rest, strength * 0.65)
	lead_foot += Vector2(side * (spread + step), -lead_lift)
	rear_foot += Vector2(side * (step * 0.65 - spread), -rear_lift)
	var knee_bend: float = 1.5 + maxf(compression, 0.0) * 0.55

	var off_hand: Vector2 = rear_shoulder + Vector2(-7.0 * side - stride * 0.45, 8.0) + counter
	var lead_hand := _workshop_hand
	if rack.off_hand != null:
		# With two weapons each hand follows its own grip, even during a slam.
		off_hand = to_local(rack.off_hand.grip_position())
	elif _workshop_gesture == WorkshopGesture.HAMMER_SLAM:
		off_hand = _workshop_hand
		lead_hand += (_workshop_shaft * 0.6).limit_length(9.0 + 2.0 * windup)
	var supporting := rack.off_hand == null and _workshop_gesture == WorkshopGesture.HAMMER_SLAM
	_draw_arm(rear_shoulder, off_hand, -side, color, 2.7, rack.off_hand if not supporting else rack.main_hand)
	_draw_bent_limb(hips - Vector2(1.5 * side, 0.0), rear_foot, 0.54, Vector2(side * knee_bend, 1.0), color, 2.7)
	_draw_bent_limb(hips + Vector2(1.5 * side, 0.0), lead_foot, 0.54, Vector2(side * knee_bend, 1.0), color, 3.0)
	InkArt.stroke(self, hips, chest, color, 3.6)
	InkArt.stroke(self, rear_shoulder, lead_shoulder, color)
	InkArt.stroke(self, chest, skull + Vector2(0.0, 4.0), color)
	_draw_arm(lead_shoulder, lead_hand, side, color, 3.0, rack.main_hand)
	_draw_skull(skull, color)


static func arm_joints(shoulder: Vector2, target: Vector2, side: float) -> PackedVector2Array:
	var axis := shoulder.direction_to(target)
	if axis.is_zero_approx():
		axis = Vector2(side, 0.0)
	var half := minf(shoulder.distance_to(target) * 0.5, ARM_BONE)
	var height := sqrt(maxf(0.0, ARM_BONE * ARM_BONE - half * half))
	var elbow := shoulder + axis * half - axis.orthogonal() * height * side
	return PackedVector2Array([elbow, shoulder + axis * (2.0 * half)])


func _draw_arm(shoulder: Vector2, target: Vector2, side: float, color: Color, width: float, weapon: WorkshopWeapon) -> void:
	var joints := arm_joints(shoulder, target, side)
	var palm := joints[1]
	# A wrapped grip spans any remaining clearance. It has no hitbox.
	if weapon != null and weapon.ink_in_hand() and palm.distance_to(target) > 1.0:
		var grip_color := weapon.attack.color.lightened(0.25)
		InkArt.stroke(self, palm, target, InkArt.PAPER, 6.4)
		InkArt.stroke(self, palm, target, grip_color, 4.0)
		var crossbar := palm.direction_to(target).orthogonal() * 3.5
		InkArt.stroke(self, target - crossbar, target + crossbar, grip_color, 2.0)
	InkArt.stroke(self, shoulder, joints[0], color, width)
	InkArt.stroke(self, joints[0], palm, color, width)
	draw_circle(palm, width, color, true, -1.0, true)


func _draw_bent_limb(start: Vector2, end: Vector2, portion: float, bend: Vector2, color: Color, width: float) -> void:
	# Only bend across the limb; the hand/foot stays pinned to its supplied endpoint.
	var along: Vector2 = start.direction_to(end)
	var joint: Vector2 = start.lerp(end, portion) + bend - along * bend.dot(along)
	InkArt.stroke(self, start, joint, color, width)
	InkArt.stroke(self, joint, end, color, width)


func _draw_skull(skull: Vector2, color: Color) -> void:
	draw_circle(skull, 6.8, InkArt.PAPER, true, -1.0, true)
	draw_circle(skull, 7.0, color, false, 3.2, true)
