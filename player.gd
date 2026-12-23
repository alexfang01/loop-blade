extends Node3D

signal swing_started
signal strike(is_cut: bool, previous: Array[Vector3], current: Array[Vector3])
signal swing_finished

const KnightRig := preload("res://knight_rig.gd")
signal feedback(message: String, tint: Color, point: Vector3)

const GOLD := Color("#ffd089")
const TEAL := Color("#76ffdc")
const DODGE_DURATION := 0.37
const COMBO := [0.46, 0.48, 0.59]
const BLADE_BASE := Vector3(0, 0.20, 0)
const BLADE_TIP := Vector3(0, 1.66, 0)
const REST_HAND := Vector3(0.42, 0.98, -0.21)
const REST_ANGLE := 1.10
const REST_ELEVATION := 0.82

var max_hp := 120.0
var hp := 120.0
var max_stamina := 100.0
var stamina := 100.0
var attack := 24.0
var regen := 26.0
var move_speed := 5.35
var parry_window := 0.27
var flasks := 2
var max_flasks := 2
var flask_heal := 54.0
var state := "idle"
var elapsed := 0.0
var duration := 0.0
var cooldown := 0.0
var invulnerability := 0.0
var facing := Vector3.FORWARD
var dodge_direction := Vector3.FORWARD
var attack_index := 0
var combo_time := 0.0
var queued_attack := false
var did_strike := false
var parry_spent := false
var queued_action := ""
var queue_time := 0.0
var model := Node3D.new()
var knight: Node3D
var blade := Node3D.new()
var velocity := Vector3.ZERO
var previous_blade: Array[Vector3] = []
var hand := REST_HAND
var blade_angle := REST_ANGLE
var blade_elevation := REST_ELEVATION
var start_hand := REST_HAND
var start_angle := REST_ANGLE
var start_elevation := REST_ELEVATION
var torso_pitch := 0.0
var torso_twist := 0.0
var swing_live := false
var defeat_time := 0.0

func _ready() -> void:
	add_child(model)
	knight = KnightRig.new()
	knight.free_hand = true
	model.add_child(knight)
	var plate := material(Color("#c3d0d2"), 0.77)
	var leather := material(Color("#181d1c"), 0.08)
	var brass := material(Color("#ad8651"), 0.63)
	var glow := material(TEAL, 0.25, 0.75)
	model.add_child(blade)
	var pommel := SphereMesh.new()
	pommel.radius = 0.039
	pommel.height = 0.078
	mesh(blade, pommel, Vector3(0, -0.115, 0), brass)
	var grip := CylinderMesh.new()
	grip.top_radius = 0.034
	grip.bottom_radius = 0.039
	grip.height = 0.28
	grip.radial_segments = 10
	mesh(blade, grip, Vector3(0, 0.03, 0), leather)
	box(blade, Vector3(0, 0.17, 0), Vector3(0.12, 0.072, 0.099), brass)
	for side: float in [-1.0, 1.0]:
		var quillon := box(blade, Vector3(side * 0.112, 0.151, 0), Vector3(0.15, 0.044, 0.057), brass)
		quillon.rotation.z = side * -0.21
	mesh(blade, forge_blade(), Vector3.ZERO, plate)
	box(blade, Vector3(0, 0.53, -0.039), Vector3(0.012, 0.32, 0.007), glow)
	pose(1.0)

func step(delta: float, movement: Vector3, aim: Vector3, limit: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	invulnerability = maxf(0.0, invulnerability - delta)
	combo_time = maxf(0.0, combo_time - delta)
	queue_time = maxf(0.0, queue_time - delta)
	if cooldown == 0.0 and state != "dodge":
		stamina = minf(max_stamina, stamina + regen * delta)
	if state == "idle":
		var buffered := queued_action
		queued_action = ""
		if queue_time > 0.0 and not buffered.is_empty():
			act(buffered, movement, aim)

	var prior_time := elapsed
	elapsed += delta
	var swinging := state == "attack" or state == "cut"
	var contact := active_window() if swinging else Vector2.ZERO
	var aim_speed := 13.0 if state == "idle" else 0.0
	if swinging and elapsed < contact.x:
		aim_speed = 4.0
	if aim_speed > 0.0 and aim.length_squared() > 0.0:
		var current_yaw := atan2(facing.x, -facing.z)
		var aim_yaw := atan2(aim.x, -aim.z)
		var yaw := rotate_toward(current_yaw, aim_yaw, delta * aim_speed)
		facing = Vector3(sin(yaw), 0.0, -cos(yaw))

	var desired_velocity := movement * move_speed
	match state:
		"dodge":
			desired_velocity = dodge_direction * lerpf(13.5, 5.1, clampf(elapsed / duration, 0.0, 1.0))
		"attack", "cut":
			var pulse := sin(clampf((elapsed - contact.x + 0.06) / 0.25, 0.0, 1.0) * PI)
			var drive := 3.5 if state == "cut" else 1.35
			desired_velocity = desired_velocity * 0.73 + facing * pulse * drive
		"parry", "heal":
			desired_velocity *= 0.53
		"hurt":
			desired_velocity *= 0.24
	velocity = velocity.move_toward(desired_velocity, delta * (95.0 if state == "dodge" else 34.0))
	position = (position + velocity * delta).limit_length(limit)

	pose(delta)
	if swinging:
		var current := blade_points()
		if elapsed >= contact.x and prior_time <= contact.y:
			if not swing_live:
				swing_live = true
				swing_started.emit()
			var start_fraction := clampf((contact.x - prior_time) / delta, 0.0, 1.0)
			var end_fraction := clampf((contact.y - prior_time) / delta, 0.0, 1.0)
			var start_edge: Array[Vector3] = [
				previous_blade[0].lerp(current[0], start_fraction),
				previous_blade[1].lerp(current[1], start_fraction),
			]
			var end_edge: Array[Vector3] = [
				previous_blade[0].lerp(current[0], end_fraction),
				previous_blade[1].lerp(current[1], end_fraction),
			]
			strike.emit(state == "cut", start_edge, end_edge)
		if swing_live and elapsed > contact.y:
			close_swing()
		previous_blade = current
		if state == "attack" and queued_attack and elapsed >= duration - 0.055 and stamina >= 15.0:
			spend(15.0)
			_start_attack((attack_index + 1) % COMBO.size())
	elif state == "heal" and not did_strike and elapsed >= 0.48:
		did_strike = true
		flasks -= 1
		hp = minf(max_hp, hp + flask_heal)
		feedback.emit("FLASK", TEAL, position + Vector3.UP * 1.8)
	if state != "idle" and elapsed >= duration:
		state = "idle"

func blade_points() -> Array[Vector3]:
	return [blade.to_global(BLADE_BASE), blade.to_global(BLADE_TIP)]

func hurtbox() -> Array[Vector3]:
	return [to_global(Vector3(0, 0.48, 0)), to_global(Vector3(0, 1.49, 0))]

func active_window() -> Vector2:
	if state == "cut":
		return Vector2(0.24, 0.49)
	if attack_index == 2:
		return Vector2(0.17, 0.38)
	return Vector2(0.13, 0.31)

func close_swing() -> void:
	if swing_live:
		swing_live = false
		swing_finished.emit()

func act(action: String, movement: Vector3, aim: Vector3) -> void:
	if state != "idle":
		if action == "attack" and state == "attack" and elapsed >= 0.12:
			queued_attack = true
		elif state != "hurt" and elapsed >= duration - 0.16:
			queued_action = action
			queue_time = 0.20
		return
	if aim.length_squared() > 0.0 and action in ["attack", "cut", "parry"]:
		facing = aim
	match action:
		"attack":
			if spend(15.0):
				_start_attack((attack_index + 1) % COMBO.size() if combo_time > 0.0 else 0)
		"cut":
			if spend(24.0):
				begin("cut", 0.70)
				combo_time = 0.0
		"parry":
			if spend(14.0):
				begin("parry", 0.46)
				parry_spent = false
				combo_time = 0.0
		"dodge":
			if spend(21.0):
				begin("dodge", DODGE_DURATION)
				dodge_direction = movement if movement.length_squared() > 0.0 else -facing
				facing = dodge_direction
				combo_time = 0.0
		"heal":
			if flasks > 0 and hp < max_hp:
				begin("heal", 0.76)
				combo_time = 0.0

func defend(damage: float, parryable: bool, attacker: Vector3) -> String:
	if invulnerability > 0.0:
		return ""
	if state == "dodge" and elapsed >= 0.025 and elapsed <= 0.27:
		invulnerability = 0.12
		return "dodge"
	var direction := (attacker - position).normalized()
	if state == "parry" and not parry_spent and parryable and elapsed <= parry_window and facing.dot(direction) > -0.12:
		parry_spent = true
		invulnerability = 0.18
		if elapsed <= 0.105:
			stamina = minf(max_stamina, stamina + 18.0)
			cooldown = 0.11
			begin("parry", 0.16)
			return "perfect"
		begin("parry", 0.23)
		return "good"
	hp = maxf(0.0, hp - damage)
	invulnerability = 0.45
	combo_time = 0.0
	queue_time = 0.0
	begin("hurt", 0.30)
	return "hit"

func reset_position() -> void:
	position = Vector3(0, 0, 4)
	facing = Vector3.FORWARD
	state = "idle"
	elapsed = 0.0
	duration = 0.0
	defeat_time = 0.0
	cooldown = 0.0
	invulnerability = 0.0
	stamina = max_stamina
	combo_time = 0.0
	queue_time = 0.0
	velocity = Vector3.ZERO
	hand = REST_HAND
	blade_angle = REST_ANGLE
	blade_elevation = REST_ELEVATION
	torso_pitch = 0.0
	torso_twist = 0.0
	model.rotation = Vector3.ZERO
	model.position = Vector3.ZERO
	swing_live = false
	pose(1.0)

func spend(cost: float) -> bool:
	if stamina < cost:
		feedback.emit("LOW STAMINA", GOLD, position + Vector3.UP * 1.75)
		return false
	stamina -= cost
	cooldown = 0.55
	return true

func _start_attack(index: int) -> void:
	attack_index = index
	begin("attack", COMBO[index])
	combo_time = 0.90

func begin(action: String, time: float) -> void:
	close_swing()
	start_hand = hand
	start_angle = blade_angle
	start_elevation = blade_elevation
	previous_blade = blade_points()
	state = action
	elapsed = 0.0
	duration = time
	did_strike = false
	queued_attack = false

func pose_defeat(delta: float) -> void:
	defeat_time = minf(defeat_time + delta, 0.85)
	elapsed = minf(elapsed + delta, duration)
	velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-delta * 12.0))
	pose(delta)

func pose(delta: float) -> void:
	var progress := clampf(elapsed / maxf(duration, 0.01), 0.0, 1.0)
	var blend := 1.0 - exp(-delta * 19.0)
	var weight := minf(1.0, velocity.length() / move_speed)
	var target_pitch := -weight * 0.05
	var target_twist := 0.0
	var lift := 0.0
	var action := state
	var rest := REST_HAND + Vector3(0.022 * sin(knight.body_time * 3.6), 0.035 * sin(knight.body_time * 5.1), 0.026 * sin(knight.body_time * 4.3))
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-facing.x, -facing.z), blend)
	if state == "attack" or state == "cut":
		var contact := active_window()
		var release := smoothstep(contact.x, contact.y, elapsed)
		var windup := smoothstep(0.0, contact.x, elapsed)
		var recovery := smoothstep(contact.y, duration, elapsed)
		var direction := -1.0 if state == "attack" and attack_index == 1 else 1.0
		var cutting := state == "cut"
		var overhead := state == "attack" and attack_index == 2
		if overhead:
			action = "overhead"
		elif state == "attack" and attack_index == 1:
			action = "backhand"
		var wind_angle := direction * (1.18 if cutting else (0.72 if overhead else 1.66))
		var end_angle := -direction * (0.87 if cutting or overhead else 1.40)
		var wind_elevation := 1.23 if cutting or overhead else 0.19
		var end_elevation := 0.19 if cutting else (-0.51 if overhead else -0.08)
		var angle := lerpf(wind_angle, end_angle, release)
		var elevation := lerpf(wind_elevation, end_elevation, release)
		var extension := lerpf(0.23, 0.47, sin(release * PI))
		var aim_vector := Vector3(sin(angle), 0.0, -cos(angle))
		var attack_origin := Vector3(0.15, 1.46, -0.08) if cutting else Vector3(0.37, 1.05, -0.03)
		var attack_hand := attack_origin + aim_vector * extension
		blade_angle = lerp_angle(lerp_angle(start_angle, angle, windup), REST_ANGLE, recovery)
		blade_elevation = lerpf(lerpf(start_elevation, elevation, windup), REST_ELEVATION, recovery)
		hand = start_hand.lerp(attack_hand, windup).lerp(rest, recovery)
		target_twist += angle * windup * (1.0 - recovery) * 0.20
		target_pitch -= sin(release * PI) * 0.20
	else:
		var guard := smoothstep(0.0, 0.14, progress) * (1.0 - smoothstep(0.60, 1.0, progress))
		var desired_angle := REST_ANGLE
		var desired_elevation := REST_ELEVATION
		var desired_hand := rest
		match state:
			"parry":
				desired_angle = lerpf(REST_ANGLE, -1.11, guard)
				desired_elevation = lerpf(REST_ELEVATION, 0.35, guard)
				desired_hand = rest.lerp(Vector3(0.28, 1.25, -0.50), guard)
			"heal":
				desired_hand = rest.lerp(Vector3(0.24, 1.46, -0.27), guard)
			"hurt":
				target_pitch += sin(progress * PI) * 0.32
			"dodge":
				target_pitch -= sin(progress * PI) * 0.72
				lift += sin(progress * PI) * 0.24
				desired_hand = rest.lerp(Vector3(0.25, 1.04, -0.22), guard)
				desired_angle = lerpf(REST_ANGLE, 1.92, guard)
				desired_elevation = lerpf(REST_ELEVATION, 0.04, guard)
		blade_angle = lerp_angle(blade_angle, desired_angle, blend)
		blade_elevation = lerpf(blade_elevation, desired_elevation, blend)
		hand = hand.lerp(desired_hand, blend)
	torso_pitch = lerpf(torso_pitch, target_pitch, blend)
	torso_twist = lerpf(torso_twist, target_twist, blend)
	model.rotation.x = torso_pitch - (TAU * smoothstep(0.0, 1.0, progress) if state == "dodge" else 0.0)
	var fallen := smoothstep(0.12, 0.82, defeat_time)
	model.rotation.z = torso_twist - 1.36 * fallen
	var pivot_shift := Vector3.ZERO
	if state == "dodge":
		var roll_center := Vector3.UP * 0.86
		pivot_shift = roll_center - model.basis * roll_center
	model.position = pivot_shift + Vector3.UP * (lift + 0.31 * fallen)
	knight.animate(delta, velocity.length(), state == "dodge")
	knight.pose_body(delta, action, progress, model.global_basis.inverse() * velocity)
	blade.global_position = knight.place_grip(model.to_global(hand))
	var horizontal := cos(blade_elevation)
	var direction_vector := Vector3(sin(blade_angle) * horizontal, sin(blade_elevation), -cos(blade_angle) * horizontal)
	blade.quaternion = Quaternion(Vector3.UP, direction_vector)

func material(color: Color, metal: float, emission: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = 0.45
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	return mat

func mesh(parent: Node3D, geometry: Mesh, at: Vector3, surface: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = geometry
	if geometry is PrimitiveMesh:
		geometry.material = surface
	else:
		geometry.surface_set_material(0, surface)
	parent.add_child(instance)
	instance.position = at
	return instance

func box(parent: Node3D, at: Vector3, size: Vector3, surface: Material) -> MeshInstance3D:
	var geometry := BoxMesh.new()
	geometry.size = size
	return mesh(parent, geometry, at, surface)

func forge_blade() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var heel := blade_section(0.20, 0.071, 0.039)
	var taper := blade_section(1.43, 0.048, 0.026)
	var point := Vector3(0.0, BLADE_TIP.y, 0.0)
	for i in range(4):
		var j := (i + 1) % 4
		for vertex: Vector3 in [heel[i], taper[i], heel[j], heel[j], taper[i], taper[j], taper[i], point, taper[j]]:
			surface.add_vertex(vertex)
	surface.generate_normals()
	return surface.commit()

func blade_section(height: float, width: float, ridge: float) -> Array[Vector3]:
	return [
		Vector3(-width, height, 0.0), Vector3(0.0, height, ridge),
		Vector3(width, height, 0.0), Vector3(0.0, height, -ridge),
	]
