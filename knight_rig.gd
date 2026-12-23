extends Node3D

const MODEL := preload("res://art/plate-armour-knight.glb")

var skeleton: Skeleton3D
var animator: AnimationPlayer
var character_model: PackedScene = MODEL
var arm_bones: Array[PackedInt32Array] = []
var leg_bones: Array[PackedInt32Array] = []
var rest_feet: Array[Vector3] = []
var free_hand := false
var hips := -1
var spine := -1
var chest := -1
var head := -1
var body_time := 0.0
var hips_shift := Vector3.ZERO
var hips_turn := Vector3.ZERO
var spine_turn := Vector3.ZERO
var chest_turn := Vector3.ZERO
var head_turn := Vector3.ZERO
var clip := ""
var playback_speed := 1.0

func _ready() -> void:
	var skin := character_model.instantiate() as Node3D
	add_child(skin)
	skin.rotation.y = PI
	skeleton = skin.find_children("*", "Skeleton3D", true, false)[0]
	animator = skin.find_children("*", "AnimationPlayer", true, false)[0]
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for animation_name in animator.get_animation_list():
		if animation_name != "RESET":
			animator.get_animation(animation_name).loop_mode = Animation.LOOP_LINEAR
	hips = skeleton.find_bone("Hips")
	spine = skeleton.find_bone("Spine")
	chest = skeleton.find_bone("Chest")
	head = skeleton.find_bone("Head")
	for side in ["R", "L"]:
		arm_bones.append(PackedInt32Array([
			skeleton.find_bone("UpperArm_" + side),
			skeleton.find_bone("LowerArm_" + side),
			skeleton.find_bone("Hand_" + side),
		]))
		var leg := PackedInt32Array([
			skeleton.find_bone("UpperLeg_" + side),
			skeleton.find_bone("LowerLeg_" + side),
			skeleton.find_bone("Foot_" + side),
		])
		leg_bones.append(leg)
		rest_feet.append(skeleton.get_bone_global_rest(leg[2]).origin)
	animate(0.0, 0.0, false)

func animate(delta: float, movement_speed: float, rolling: bool) -> void:
	var next := "Idle"
	var rate := 1.0
	if rolling:
		next = "Run"
		rate = 0.45
	elif movement_speed > 3.1 or (clip == "Run" and movement_speed > 2.8):
		next = "Run"
		rate = clampf(movement_speed / 4.75, 0.65, 1.22)
	elif movement_speed > 0.16 or (clip == "Walk" and movement_speed > 0.08):
		next = "Walk"
		rate = clampf(movement_speed / 2.0, 0.35, 1.50)
	if next != clip:
		animator.play(next, 0.18)
		clip = next
	playback_speed = lerpf(playback_speed, rate, 1.0 - exp(-delta * 16.0))
	# The authored clips supply locomotion. Clear only the overlay joints so pose offsets never accumulate on unkeyed bones.
	for joint in [hips, spine, chest, head]:
		skeleton.reset_bone_pose(joint)
	for leg in leg_bones:
		for joint in leg:
			skeleton.reset_bone_pose(joint)
	animator.advance(delta * playback_speed)

func pose_body(delta: float, action: String, progress: float, movement: Vector3, intensity: float = 1.0) -> void:
	body_time += delta
	var cycle := body_time * TAU
	var sway := sin(cycle * 0.58)
	var breath := sin(cycle * 0.85 + 0.4)
	var speed := Vector2(movement.x, movement.z).length()
	var travel := smoothstep(0.14, 2.45, speed)
	var still := 1.0 - travel
	var phase := clampf(progress, 0.0, 1.0)
	var exertion := sin(phase * PI)
	var lateral := clampf(-movement.x / 5.0, -1.0, 1.0)
	var forward := clampf(-movement.z / 5.0, -1.0, 1.0)
	var target_shift := Vector3(0.058 * sway * still, (-0.082 + 0.018 * breath) * still, (0.04 + 0.024 * breath) * still)
	var target_hips := Vector3(0.04 + forward * 0.10, 0.12 * still + lateral * 0.24, -sway * 0.10 * still - lateral * 0.08)
	var target_spine := Vector3(0.065 + breath * 0.035 + forward * 0.08, -target_hips.y * 0.72, sway * 0.08 * still - lateral * 0.055)
	var target_chest := Vector3(breath * 0.065 * still, sway * 0.12 * still, -sway * 0.11 * still)
	var target_head := Vector3(-0.07 + breath * 0.03, sin(cycle * 0.31) * 0.12 * still, sway * 0.03 * still)
	var support_hand := Vector3(-0.36, 1.11 + 0.045 * breath, -0.28 + 0.035 * sway)
	var step := 0.0
	match action:
		"windup":
			var load_weight := smoothstep(0.0, 0.78, phase)
			target_shift += Vector3(0.04, -0.082, -0.07) * load_weight
			target_hips.y -= 0.19 * load_weight
			target_chest += Vector3(-0.16, -0.27, -0.12) * load_weight
			step = -0.06 * load_weight
		"attack", "backhand", "overhead", "cut":
			var direction := -1.0 if action == "backhand" else 1.0
			var coil := sin(clampf(phase / 0.43, 0.0, 1.0) * PI)
			var follow := smoothstep(0.23, 0.59, phase) * (1.0 - smoothstep(0.70, 1.0, phase))
			var turn := (follow - coil * 0.63) * direction
			target_shift += Vector3(turn * 0.05, -0.068 * exertion, follow * 0.095 - coil * 0.048)
			target_hips += Vector3(follow * 0.18, turn * 0.26, turn * 0.11)
			target_chest += Vector3((follow - coil) * 0.22, turn * 0.33, -turn * 0.14)
			target_head.y -= turn * 0.20
			support_hand += Vector3(-0.13 * follow, 0.12 * coil, 0.20 * follow)
			step = follow * 0.13
		"recovery":
			var settle := 1.0 - smoothstep(0.0, 1.0, phase)
			target_shift += Vector3(-0.045, -0.070, 0.07) * settle
			target_chest += Vector3(0.25, 0.24, -0.09) * settle
			step = 0.09 * settle
		"parry":
			target_shift += Vector3(-0.035, -0.09, 0.055) * exertion
			target_chest += Vector3(0.19, -0.20, 0.10) * exertion
			support_hand = support_hand.lerp(Vector3(-0.19, 1.28, -0.42), exertion)
			step = 0.075 * exertion
		"heal":
			target_shift.y -= 0.055 * exertion
			target_head.x += 0.18 * exertion
			support_hand = support_hand.lerp(Vector3(-0.16, 1.59, -0.25), exertion)
		"dodge":
			target_shift += Vector3(0.0, -0.18, 0.07) * exertion
			target_hips.x += 0.38 * exertion
			target_spine.x += 0.31 * exertion
			target_chest.x += 0.37 * exertion
			support_hand = support_hand.lerp(Vector3(-0.21, 1.10, -0.31), exertion)
		"hurt":
			var recoil := exp(-2.8 * phase)
			target_shift += Vector3(-0.09, -0.11, -0.10) * recoil
			target_chest += Vector3(-0.36, 0.28, -0.20) * recoil
			target_head += Vector3(0.17, -0.12, 0.13) * recoil
			support_hand += Vector3(-0.16, 0.12, 0.10) * recoil

	var blend := 1.0 - exp(-delta * 16.0)
	hips_shift = hips_shift.lerp(target_shift * intensity, blend)
	hips_turn = hips_turn.lerp(target_hips * intensity, blend)
	spine_turn = spine_turn.lerp(target_spine * intensity, blend)
	chest_turn = chest_turn.lerp(target_chest * intensity, blend)
	head_turn = head_turn.lerp(target_head * intensity, blend)
	var feet: Array[Transform3D] = []
	for leg in leg_bones:
		feet.append(skeleton.get_bone_global_pose(leg[2]))
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + hips_shift)
	add_rotation(hips, hips_turn)
	add_rotation(spine, spine_turn)
	add_rotation(chest, chest_turn)
	add_rotation(head, head_turn)
	for i in range(leg_bones.size()):
		var side := -1.0 if i == 0 else 1.0
		var anchor := rest_feet[i] + Vector3(side * 0.056, 0.0, -side * (0.13 + step))
		var walk_yaw := clampf(atan2(lateral, maxf(absf(forward), 0.2)), -1.30, 1.30)
		var gait_offset := feet[i].origin - rest_feet[i]
		var walk_origin := rest_feet[i] + gait_offset.rotated(Vector3.UP, walk_yaw)
		var foot_point := anchor.lerp(walk_origin, travel)
		if action == "dodge":
			foot_point += Vector3(side * 0.02, 0.28, 0.23) * exertion
		var leg := leg_bones[i]
		solve_limb(leg, foot_point, Vector3(side * 0.13, -0.08, 1.0))
		var shin := skeleton.get_bone_global_pose(leg[1]).basis.get_rotation_quaternion()
		var foot_turn := Quaternion(Vector3.UP, side * 0.13 + walk_yaw * travel * 0.34)
		var authored_foot := feet[i].basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(leg[2], shin.inverse() * foot_turn.slerp(authored_foot, travel * 0.64))
	if free_hand:
		place_grip(to_global(support_hand), false)

func add_rotation(joint: int, offset: Vector3) -> void:
	var rotation := skeleton.get_bone_pose_rotation(joint)
	skeleton.set_bone_pose_rotation(joint, rotation * Quaternion.from_euler(offset))

func place_grip(point: Vector3, right: bool = true) -> Vector3:
	var arm := arm_bones[0 if right else 1]
	var pole := Vector3(-0.52 if right else 0.52, -1.0, -0.16)
	return skeleton.to_global(solve_limb(arm, skeleton.to_local(point), pole))

func solve_limb(joints: PackedInt32Array, target: Vector3, pole: Vector3) -> Vector3:
	var upper_offset := skeleton.get_bone_rest(joints[1]).origin
	var lower_offset := skeleton.get_bone_rest(joints[2]).origin
	var upper_length := upper_offset.length()
	var lower_length := lower_offset.length()
	var origin := skeleton.get_bone_global_pose(joints[0]).origin
	var offset := target - origin
	var forward := offset.normalized() if offset.length_squared() > 0.0001 else Vector3.DOWN
	var distance := clampf(offset.length(), absf(upper_length - lower_length) + 0.045, upper_length + lower_length - 0.012)
	var end := origin + forward * distance
	var side := (pole - forward * pole.dot(forward)).normalized()
	if side.length_squared() < 0.001:
		side = forward.cross(Vector3.FORWARD).normalized()
	var along := (upper_length * upper_length - lower_length * lower_length + distance * distance) / (2.0 * distance)
	var bend := sqrt(maxf(0.0, upper_length * upper_length - along * along))
	var middle := origin + forward * along + side * bend
	aim_bone(joints[0], upper_offset, middle - origin)
	aim_bone(joints[1], lower_offset, end - middle)
	return skeleton.get_bone_global_pose(joints[2]).origin

func aim_bone(index: int, rest_direction: Vector3, destination: Vector3) -> void:
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(index))
	var local_direction := (parent.basis.inverse() * destination).normalized()
	skeleton.set_bone_pose_rotation(index, Quaternion(rest_direction.normalized(), local_direction))
