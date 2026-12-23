extends Node3D

signal attack_landed(enemy, damage: float, parryable: bool)
signal timing_cue(enemy, parryable: bool)
signal special_released(effect: String)
signal feedback(message: String, color: Color, world_position: Vector3)

const PARRY_COLOR := Color("f7bf74")
const DODGE_COLOR := Color("f87679")
const CORE_COLOR := Color("71ffe7")

enum State { APPROACH, WINDUP, RECOVER, STAGGER, FALLEN, ACTIVE }

const BladeHitbox := preload("res://blade_hitbox.gd")
const KnightRig := preload("res://knight_rig.gd")
const BossAttacks := preload("res://boss_attacks.gd")
const BossFx := preload("res://boss_fx.gd")
const KNIGHT_MODEL := preload("res://art/black-knight.glb")

const REST_BLADE := Vector3(-0.48, 0.04, 0.31)
const REST_HAND := Vector3(-0.53, 0.99, -0.12)
const ACTIVE_TIME := 0.22
const BODY_RADIUS := 0.39
const BLADE_RADIUS := 0.17
const FLURRY_SECOND := 0.37

var hp: float
var max_hp: float
var display_name: String
var is_boss: bool
var dead := false
var weak_open := 0.0
var kind: String
var radius: float

var _power: float
var _speed: float
var _paint: Color
var _target: Node3D
var _state := State.APPROACH
var _timer := 0.0
var _elapsed := 0.0
var _move_number := 0
var _phase := 1
var _pattern: Array[String]
var _move := "slash"
var _move_pose := "slash"
var _attack: Dictionary = {}
var _active_duration := ACTIVE_TIME
var _second_beat := false
var _second_cue := false
var _attack_origin := Vector3.ZERO
var _attack_point := Vector3.ZERO
var _launch_point := Vector3.ZERO
var _arena_limit := 10.42
var _fx: Node3D
var _windup := 1.0
var _parryable := true
var _cue_sent := false
var _cooldown := 0.0
var _hurt := 0.0
var _facing := Vector3.FORWARD
var _velocity := Vector3.ZERO
var _recovery := 0.62
var _stagger_duration := 0.0
var _stance_phase := 0.0
var _recovery_torso := Vector3.ZERO
var _blade_length := 1.13
var _weapon_pose := REST_BLADE
var _transition_pose := REST_BLADE
var _hand_pose := REST_HAND
var _transition_hand := REST_HAND
var _recovery_hand := REST_HAND
var _has_hit := false
var _weapon_light: StandardMaterial3D
var _knight: Node3D
var _shield: Node3D

var _rig := Node3D.new()
var _sword := Node3D.new()
var _left_sword: Node3D
var _pivot := Node3D.new()
var _core: MeshInstance3D
var _core_shell: MeshInstance3D
var _armor: StandardMaterial3D
var _core_material: StandardMaterial3D


func setup(data: Dictionary, target: Node3D) -> void:
	display_name = data["title"]
	kind = data["kind"]
	max_hp = data["hp"]
	hp = max_hp
	_power = data["power"]
	_speed = data["speed"]
	_paint = data["color"]
	_target = target
	is_boss = kind in ["warden", "twin", "sentinel", "sovereign"]
	radius = 0.54 if not is_boss else 1.05
	match kind:
		"skirmisher": _pattern = ["thrust", "slash"]
		"brute": _pattern = ["cleave", "slam"]
		_: _pattern = ["slash", "cleave"]
	if is_boss:
		_pattern.assign(BossAttacks.PATTERNS[kind])
		_fx = BossFx.new()
		add_child(_fx)
	_cooldown = 0.35 + fposmod(position.x * 0.31 + position.z * 0.11, 0.5)
	_stance_phase = TAU * fposmod(position.x * 0.29 + position.z * 0.37, 1.0)
	_build_model()
	_update_pose(0.0)


func step(delta: float, arena_radius: float) -> void:
	_elapsed += delta
	_hurt = maxf(0.0, _hurt - delta)
	if dead:
		_rig.rotation.z = lerpf(_rig.rotation.z, -PI * 0.47, 1.0 - exp(-5.5 * delta))
		_rig.position.y = lerpf(_rig.position.y, -0.16, 1.0 - exp(-5.5 * delta))
		return
	if not is_instance_valid(_target):
		return
	_arena_limit = arena_radius
	var previous_blade: Array[Vector3] = []
	var previous_offhand: Array[Vector3] = []
	var previous_shield := Vector3.ZERO
	if _state in [State.WINDUP, State.ACTIVE]:
		previous_blade = _blade_segment(_sword)
		if is_instance_valid(_left_sword):
			previous_offhand = _blade_segment(_left_sword)
		if is_instance_valid(_shield):
			previous_shield = _shield.global_position
	weak_open = maxf(weak_open - delta, 0.0)
	_timer -= delta
	var offset := _target.global_position - global_position
	offset.y = 0.0
	var distance := offset.length()
	var lock_time := 0.32 if _attack.is_empty() else 0.39
	if distance > 0.01 and (_state == State.APPROACH or (_state == State.WINDUP and _timer > lock_time)):
		var heading := atan2(-offset.x, -offset.z)
		rotation.y = lerp_angle(rotation.y, heading, 1.0 - exp(-12.0 * delta))
		_facing = -transform.basis.z.normalized()
	var shape: String = _attack.get("shape", "blade")
	var travel := 0.0
	var jump_height := 0.0
	var jump_motion := false
	var jump_position := position
	match _state:
		State.APPROACH:
			_cooldown -= delta
			var reach := _startup_range(_pattern[_move_number % _pattern.size()])
			if distance <= reach and _cooldown <= 0.0:
				_begin_move()
			else:
				travel = minf(_speed, maxf(distance - reach + 0.10, 0.0) * 9.0)
		State.WINDUP:
			var progress := windup_progress()
			var follow := _facing.dot(offset.normalized()) > 0.65
			if shape == "landing":
				if progress < 0.35:
					_attack_point = _target.position.limit_length(arena_radius - radius)
				var leap := smoothstep(0.30, 0.98, progress)
				jump_height = sin(leap * PI) * 1.80
				jump_position = _launch_point.lerp(_attack_point, leap)
				jump_motion = true
			elif shape == "fan":
				var leap := smoothstep(0.14, 0.78, progress)
				jump_height = sin(leap * PI) * 1.17
				jump_position = _launch_point - _facing * (2.35 * leap)
				jump_motion = true
			elif shape == "meteor" and _timer > 0.57:
				_attack_point = _target.position.limit_length(arena_radius - 0.25)
			elif _move_pose == "rush" and follow:
				travel = minf(6.1 * smoothstep(0.42, 0.90, progress), maxf(distance - radius - 0.48, 0.0) * 10.0)
			elif shape in ["blade", "shield", "flurry"] and follow:
				travel = minf(_speed * 0.55, maxf(distance - radius - 0.92, 0.0) * 7.0)
			if not _cue_sent and _timer <= 0.045:
				_cue_sent = true
				timing_cue.emit(self, _parryable)
			if _timer <= 0.0:
				_state = State.ACTIVE
				_timer += _active_duration
				_attack_origin = jump_position if jump_motion else position
				_attack_origin = _attack_origin.limit_length(arena_radius - radius)
				var effect: String = _attack.get("effect", "")
				if not effect.is_empty():
					special_released.emit(effect)
		State.ACTIVE:
			if shape == "flurry":
				var age := _active_duration - _timer
				if not _second_cue and age >= FLURRY_SECOND - 0.045:
					_second_cue = true
					timing_cue.emit(self, true)
				if not _second_beat and age >= FLURRY_SECOND:
					_second_beat = true
					_has_hit = false
			if shape in ["blade", "shield", "flurry"] and _facing.dot(offset.normalized()) > 0.55:
				var default_lunge := 6.0 if _move_pose == "rush" else 2.8
				travel = minf(float(_attack.get("lunge", default_lunge)), maxf(distance - radius - 0.60, 0.0) * 10.0)
		State.RECOVER, State.STAGGER:
			if _timer <= 0.0:
				_state = State.APPROACH
				_cooldown = 0.14 if _phase == 2 else (0.21 if is_boss else 0.32)
	if jump_motion:
		_velocity = Vector3.ZERO
		position = jump_position
	else:
		_velocity = _velocity.lerp(_facing * travel, 1.0 - exp(-13.0 * delta))
		position += _velocity * delta
	position = Vector3(position.x, 0.0, position.z).limit_length(arena_radius - radius)
	_rig.position.y = lerpf(_rig.position.y, jump_height, 1.0 - exp(-30.0 * delta))
	_update_pose(delta)
	_update_special_effect()
	if _state == State.ACTIVE:
		var progress := active_progress()
		var previous_progress := maxf(0.0, progress - delta / _active_duration)
		if not _has_hit and _attack_connects(shape, previous_progress, progress, previous_blade, previous_offhand, previous_shield):
			_has_hit = true
			var fallback := 1.0 if _parryable else 1.2
			attack_landed.emit(self, _power * float(_attack.get("damage", fallback)), _parryable)
		if _state == State.ACTIVE and _timer <= 0.0:
			_state = State.RECOVER
			var fallback := 0.72 if _move_pose in ["slam", "quake"] else 0.48
			_recovery = float(_attack.get("recovery", fallback)) * (0.83 if _phase == 2 else 1.0)
			_timer = _recovery
			_transition_pose = _weapon_pose
			_recovery_hand = _hand_pose
			_recovery_torso = _pivot.rotation
			_update_special_effect()


func _attack_connects(shape: String, previous: float, progress: float, blade: Array[Vector3], offhand: Array[Vector3], shield: Vector3) -> bool:
	match shape:
		"blade":
			if _move == "mirror_thrust":
				return _swept_blade_hits(_left_sword, offhand)
			return _swept_blade_hits(_sword, blade) or _swept_blade_hits(_left_sword, offhand)
		"flurry":
			var age := _active_duration * progress
			if age <= 0.22:
				return _swept_blade_hits(_sword, blade)
			return age >= FLURRY_SECOND + 0.035 and _swept_blade_hits(_left_sword, offhand)
		"shield":
			var body := _target_body()
			var contact := Geometry3D.get_closest_points_between_segments(shield, _shield.global_position, body[0], body[1])
			return contact[0].distance_squared_to(contact[1]) <= 0.77 * 0.77
		_:
			return _special_connects(shape, previous, progress)


func _special_connects(shape: String, previous: float, progress: float) -> bool:
	var point := _target.position
	var offset := point - _attack_origin
	offset.y = 0.0
	var attack_range: float = _attack.get("range", 0.0)
	match shape:
		"cone":
			var depth := offset.dot(_facing)
			var width := absf(offset.dot(_facing.cross(Vector3.UP)))
			var length := attack_range * minf(1.0, 0.28 + progress * 3.8)
			var taper := tan(deg_to_rad(float(_attack.angle)))
			return depth >= -0.06 and depth <= length + 0.24 and width <= maxf(depth, 0.15) * taper + 0.30
		"wave", "line":
			var start := _attack_origin + _facing * (0.55 + previous * attack_range)
			var end := _attack_origin + _facing * (0.62 + progress * attack_range)
			return _in_projectile_path(point, start, end, float(_attack.width) + 0.27)
		"fan":
			for angle: float in [-23.0, 0.0, 23.0]:
				var heading := _facing.rotated(Vector3.UP, deg_to_rad(angle))
				var start := _attack_origin + heading * (0.60 + previous * attack_range)
				var end := _attack_origin + heading * (0.60 + progress * attack_range)
				if _in_projectile_path(point, start, end, float(_attack.width) + 0.25):
					return true
		"meteor":
			return progress >= 0.37 and progress <= 0.64 and point.distance_squared_to(_attack_point) <= attack_range * attack_range
		"landing":
			return progress <= 0.50 and offset.length_squared() <= attack_range * attack_range
		"burst":
			var distance := offset.length()
			var inner := lerpf(0.24, attack_range, previous) - 0.56
			var outer := lerpf(0.24, attack_range, progress) + 0.54
			return distance >= inner and distance <= outer
	return false


func _in_projectile_path(point: Vector3, start: Vector3, end: Vector3, width: float) -> bool:
	var floor_point := Vector3(point.x, start.y, point.z)
	var nearest := Geometry3D.get_closest_point_to_segment(floor_point, start, end)
	return floor_point.distance_squared_to(nearest) <= width * width


func windup_progress() -> float:
	return 1.0 - clampf(_timer / _windup, 0.0, 1.0)


func active_progress() -> float:
	return 1.0 - clampf(_timer / _active_duration, 0.0, 1.0)


func is_airborne() -> bool:
	return _rig.position.y > 0.32


func attack_title() -> String:
	if _state != State.WINDUP and _state != State.ACTIVE:
		return ""
	return _attack.get("title", "")


func attack_is_parryable() -> bool:
	return _parryable


func _update_special_effect() -> void:
	if not is_instance_valid(_fx):
		return
	var effect: String = _attack.get("effect", "")
	var active := _state == State.ACTIVE
	if effect.is_empty() or (not active and _state != State.WINDUP):
		_fx.hide()
		return
	var origin := _attack_origin if active else position
	match effect:
		"fire_breath", "frost_breath":
			origin = _pivot.to_global(Vector3(0, 1.60, -0.16))
		"falling_star":
			origin = _attack_origin if _move == "vault_drop" and active else _attack_point
			if _move == "vault_drop":
				if not active:
					_fx.hide()
					return
				effect = "vault_drop"
		"nova":
			origin.y = 0.12
		_:
			origin.y = 0.08
	_fx.update_effect(effect, origin, _facing, active_progress() if active else windup_progress(), active, _paint)

func hit(damage: float, cut: bool) -> bool:
	if dead:
		return false
	var severed := cut and is_boss and weak_open > 0.0
	_hurt = 0.14
	if severed:
		weak_open = 0.0
		damage = damage * 1.9 + max_hp * 0.18
		_enter_stagger(0.8)
		feedback.emit("CORE SEVERED", CORE_COLOR, global_position + Vector3.UP * 2.8)
	elif is_boss and weak_open <= 0.0:
		damage *= 0.79
	hp = maxf(0.0, hp - damage)
	if hp <= 0.0:
		dead = true
		_state = State.FALLEN
		_core.hide()
		_update_special_effect()
	elif kind == "sovereign" and _phase == 1 and hp <= max_hp * 0.52:
		_phase = 2
		_pattern.assign(BossAttacks.SOVEREIGN_PHASE_TWO)
		_move_number = 0
		_speed *= 1.16
		_power *= 1.16
		_paint = _paint.lerp(Color("ed777d"), 0.55)
		_enter_stagger(1.1)
		feedback.emit("THE CROWN IGNITES", DODGE_COLOR, global_position + Vector3.UP * 3.1)
	elif not is_boss and _state == State.APPROACH:
		_enter_stagger(0.14)
	return severed


func stagger(perfect: bool) -> void:
	if dead:
		return
	_enter_stagger(1.16 if perfect else 0.49)
	if perfect and is_boss:
		weak_open = 2.25


func _enter_stagger(duration: float) -> void:
	_state = State.STAGGER
	_timer = duration
	_stagger_duration = duration
	_update_special_effect()


func _startup_range(move: String) -> float:
	if BossAttacks.MOVES.has(move):
		return BossAttacks.MOVES[move].reach
	match move:
		"rush": return 4.3
		"thrust": return 1.50 + radius
		"slam", "quake": return 1.35 + radius
		_: return 1.20 + radius


func _begin_move() -> void:
	_move = _pattern[_move_number % _pattern.size()]
	_move_number += 1
	_attack = BossAttacks.MOVES.get(_move, {})
	_move_pose = _attack.get("pose", _move)
	_parryable = _attack.get("parry", _move not in ["slam", "rush", "quake"])
	_active_duration = _attack.get("active", ACTIVE_TIME)
	match _move_pose:
		"slash": _windup = 0.86
		"thrust": _windup = 0.82
		"cleave": _windup = 1.16
		"rush": _windup = 1.13
		"quake": _windup = 1.36
		_: _windup = 1.18
	_windup = _attack.get("windup", _windup)
	if kind == "skirmisher":
		_windup *= 0.91
	if _phase == 2:
		_windup *= 0.81
	_state = State.WINDUP
	_timer = _windup
	_cue_sent = false
	_has_hit = false
	_second_beat = false
	_second_cue = false
	_launch_point = position
	_attack_point = _target.position.limit_length(_arena_limit - 0.25)
	_transition_pose = _weapon_pose
	_transition_hand = _hand_pose
	if not _parryable:
		feedback.emit("DODGE", DODGE_COLOR, global_position + Vector3.UP * (3.0 if is_boss else 2.0))


func hurtbox() -> Array[Vector3]:
	return [_rig.to_global(Vector3.UP * 0.43), _pivot.to_global(Vector3.UP * 1.68)]


func weak_point() -> Vector3:
	return _core.global_position


func _blade_segment(weapon: Node3D) -> Array[Vector3]:
	return [
		weapon.to_global(Vector3.UP * 0.17),
		weapon.to_global(Vector3.UP * (_blade_length + 0.29))
	]


func _swept_blade_hits(weapon: Node3D, previous: Array[Vector3]) -> bool:
	if not is_instance_valid(weapon):
		return false
	var current := _blade_segment(weapon)
	var body := _target_body()
	return BladeHitbox.sweeps_capsule(
		previous if not previous.is_empty() else current,
		current, body[0], body[1], BODY_RADIUS + BLADE_RADIUS
	)

func _target_body() -> Array[Vector3]:
	if _target.has_method("hurtbox"):
		return _target.hurtbox()
	return [_target.to_global(Vector3.UP * 0.48), _target.to_global(Vector3.UP * 1.49)]


func _update_pose(delta: float) -> void:
	var smoothing := 1.0 - exp(-12.0 * delta)
	_knight.animate(delta, _velocity.length(), false)
	var phase := _elapsed * (2.6 if is_boss else 3.2) + _stance_phase
	var breath := sin(phase)
	var shift := sin(phase * 0.63)
	var moving := smoothstep(0.0, _speed, _velocity.length())
	var guard_torso := Vector3(-0.055 + breath * 0.043, shift * 0.075, -shift * 0.054) * (1.0 - moving * 0.75)
	var guard_hand := REST_HAND + Vector3(0.03 * shift, 0.046 * breath, -0.035 * shift)
	var guard_blade := REST_BLADE + Vector3(breath * 0.14, shift * 0.16, breath * 0.06)
	var torso := guard_torso
	var body_action := "ready"
	var body_progress := 0.0
	var cue_weight := 0.0
	var ready := Vector3(-1.73, 1.27, 0.04)
	var follow_through := Vector3(-1.85, -1.46, 0.05)
	var ready_hand := REST_HAND + Vector3(-0.10, 0.18, 0.16)
	var follow_hand := REST_HAND + Vector3(0.28, 0.04, -0.45)
	match _move_pose:
		"thrust", "rush":
			ready = Vector3(-1.59, 0.14, 0.07)
			follow_through = Vector3(-1.93, -0.08, 0.02)
			ready_hand = REST_HAND + Vector3(-0.03, 0.09, 0.44)
			follow_hand = REST_HAND + Vector3(0.41, 0.01, -0.63)
		"slam", "quake":
			ready = Vector3(0.48, 0.20, 0.05)
			follow_through = Vector3(-2.23, -0.20, 0.04)
			ready_hand = REST_HAND + Vector3(0.30, 0.54, 0.11)
			follow_hand = REST_HAND + Vector3(0.30, -0.04, -0.50)
		"bash":
			ready = Vector3(-0.56, 0.66, 0.42)
			follow_through = Vector3(-0.80, 0.48, 0.52)
			ready_hand = REST_HAND + Vector3(-0.06, 0.10, 0.22)
			follow_hand = REST_HAND + Vector3(0.10, 0.06, 0.09)
		"breath":
			ready = Vector3(-0.25, 0.92, 0.58)
			follow_through = Vector3(-0.87, 1.05, 0.53)
			ready_hand = REST_HAND + Vector3(-0.01, -0.08, 0.07)
			follow_hand = REST_HAND + Vector3(0.04, -0.16, 0.04)
		"summon":
			ready = Vector3(0.38, 0.60, 0.42)
			follow_through = Vector3(-1.04, -0.87, 0.42)
			ready_hand = REST_HAND + Vector3(0.26, 0.45, 0.05)
			follow_hand = REST_HAND + Vector3(0.14, 0.16, -0.25)
		"cleave":
			ready.y += 0.3
			ready_hand.y += 0.20
	if _state == State.WINDUP:
		var progress := 1.0 - clampf(_timer / _windup, 0.0, 1.0)
		var draw := smoothstep(0.0, 0.78, progress)
		body_action = "windup"
		body_progress = progress
		_weapon_pose = _transition_pose.lerp(ready, draw)
		_hand_pose = _transition_hand.lerp(ready_hand, draw)
		torso = guard_torso.lerp(Vector3(-0.17, ready.y * 0.19, -0.10), draw)
		cue_weight = 0.22 * progress + 0.72 * smoothstep(0.07, 0.0, _timer)
	elif _state == State.ACTIVE:
		var progress := active_progress()
		if _move == "twin_flurry":
			var age := _active_duration * progress
			progress = clampf(age / 0.22, 0.0, 1.0)
			if age > 0.22 and age < FLURRY_SECOND:
				progress = 1.0 - smoothstep(0.22, FLURRY_SECOND, age)
			elif age >= FLURRY_SECOND:
				progress = clampf((age - FLURRY_SECOND) / (_active_duration - FLURRY_SECOND), 0.0, 1.0)
		var sweep := 1.0 - pow(1.0 - progress, 2.6)
		body_action = "attack"
		body_progress = progress
		_weapon_pose = ready.lerp(follow_through, sweep)
		_hand_pose = ready_hand.lerp(follow_hand, sweep)
		torso = Vector3(lerpf(-0.17, 0.35, sweep), _weapon_pose.y * 0.22, lerpf(-0.1, 0.11, sweep))
		if _move_pose in ["thrust", "rush"]:
			torso.x = lerpf(-0.17, -0.34, sweep)
		elif _move_pose == "breath":
			torso = Vector3(-0.38, sin(_elapsed * 18.0) * 0.035, 0.0)
		elif _move_pose == "bash":
			torso.x = -0.21 * sweep
		cue_weight = 1.0 - progress * 0.75
	elif _state == State.RECOVER:
		var progress := 1.0 - clampf(_timer / _recovery, 0.0, 1.0)
		var release := smoothstep(0.0, 1.0, progress)
		body_action = "recovery"
		body_progress = progress
		_weapon_pose = _transition_pose.lerp(guard_blade, release)
		_hand_pose = _recovery_hand.lerp(guard_hand, release)
		torso = _recovery_torso.lerp(guard_torso, release)
		torso.z += sin(progress * PI) * -0.085
	elif _state == State.STAGGER:
		var progress := 1.0 - clampf(_timer / maxf(0.01, _stagger_duration), 0.0, 1.0)
		var recoil := smoothstep(0.0, 0.19, progress) * (1.0 - smoothstep(0.37, 1.0, progress))
		body_action = "hurt"
		body_progress = progress
		torso += Vector3(0.31, -0.18, 0.17) * recoil
		_weapon_pose = _weapon_pose.lerp(guard_blade + Vector3(0.35, 0.23, 0.20) * recoil, smoothing)
		_hand_pose = _hand_pose.lerp(guard_hand + Vector3(-0.07, -0.095, 0.12) * recoil, smoothing)
	else:
		_weapon_pose = _weapon_pose.lerp(guard_blade, smoothing)
		_hand_pose = _hand_pose.lerp(guard_hand, smoothing)
	_pivot.rotation = _pivot.rotation.lerp(torso, smoothing)
	var body_intensity := 0.70 if _state == State.ACTIVE else 1.0
	_knight.pose_body(delta, body_action, body_progress, _pivot.global_basis.inverse() * _velocity, body_intensity)
	_sword.rotation = _weapon_pose
	_sword.position = _hand_pose
	_sword.global_position = _knight.place_grip(_sword.global_position, false)
	if is_instance_valid(_left_sword):
		_left_sword.position = _hand_pose * Vector3(-1.0, 1.0, 1.0)
		_left_sword.rotation = _weapon_pose * Vector3(1.0, -1.0, -1.0)
		if _move == "twin_flurry" and _state in [State.WINDUP, State.ACTIVE]:
			var age := _active_duration * active_progress()
			if not _second_beat:
				_left_sword.position = guard_hand * Vector3(-1.0, 1.0, 1.0)
				_left_sword.rotation = guard_blade * Vector3(1.0, -1.0, -1.0)
			elif age > FLURRY_SECOND:
				_sword.position = guard_hand
				_sword.rotation = guard_blade
				_sword.global_position = _knight.place_grip(_sword.global_position, false)
		_left_sword.global_position = _knight.place_grip(_left_sword.global_position)
	elif is_instance_valid(_shield):
		var brace := 0.0
		if _state == State.WINDUP:
			brace = smoothstep(0.0, 0.58, body_progress)
		elif _state == State.ACTIVE:
			brace = 1.0 - smoothstep(0.0, 1.0, body_progress)
		var shield_hand := Vector3(0.45 + shift * 0.035, 1.06 + 0.16 * brace + breath * 0.04, -0.14 - 0.09 * brace)
		if _move == "shield_bash" and _state == State.ACTIVE:
			var drive := smoothstep(0.0, 0.35, active_progress())
			shield_hand = Vector3(0.26, 1.10, -0.22 - drive * 0.38)
		_shield.global_position = _knight.place_grip(_pivot.to_global(shield_hand))
		_shield.rotation = _shield.rotation.lerp(Vector3(-0.07 - 0.19 * brace, 0.16 - 0.31 * brace, shift * 0.10), smoothing)
	var cue_color := PARRY_COLOR if _parryable else DODGE_COLOR
	_weapon_light.albedo_color = Color("#62717a").lerp(cue_color, cue_weight)
	_weapon_light.emission = _paint.lerp(cue_color, cue_weight)
	_weapon_light.emission_energy_multiplier = 0.12 + cue_weight * 2.9
	_core_shell.visible = is_boss and weak_open <= 0.0
	_core.visible = is_boss and weak_open > 0.0
	var pulse := 0.5 + sin(_elapsed * 12.0) * 0.5
	_core.scale = Vector3.ONE * (1.1 + pulse * 0.17 if weak_open > 0.0 else 1.0)
	_core_material.albedo_color = CORE_COLOR if weak_open > 0.0 else _paint
	_core_material.emission = _core_material.albedo_color
	_core_material.emission_energy_multiplier = 2.7 + pulse * 3.5 if weak_open > 0.0 else 0.8
	var warm := Color("#34404a").lerp(_paint, 0.22 + cue_weight * 0.30)
	_armor.albedo_color = warm.lerp(Color.WHITE, minf(0.68, _hurt * 4.8))

func _build_model() -> void:
	var scale_factor := 1.0
	match kind:
		"skirmisher": scale_factor = 0.86
		"brute": scale_factor = 1.14
		"warden", "twin": scale_factor = 1.59
		"sentinel": scale_factor = 1.72
		"sovereign": scale_factor = 1.94
	add_child(_rig)
	_rig.scale = Vector3.ONE * scale_factor
	_rig.add_child(_pivot)
	_knight = KnightRig.new()
	_knight.character_model = KNIGHT_MODEL
	_pivot.add_child(_knight)
	_armor = _material(_paint, 0.62, 0.33)
	var trim := _material(Color("#75624e").lerp(_paint, 0.37), 0.68, 0.42)
	var metal := _material(Color("9dadb9"), 0.71, 0.29)
	_weapon_light = _material(_paint.lightened(0.18), 0.28, 0.26, true)
	_core_material = _material(_paint, 0.1, 0.25, true)
	_core = _cylinder(_pivot, Vector3(0, 1.34, -0.37), 0.04, 0.22, 0.28, 5, _core_material)
	_core.rotation.x = -PI * 0.5
	_core_shell = _cylinder(_pivot, Vector3(0, 1.32, -0.265), 0.112, 0.170, 0.19, 8, _armor)
	_core_shell.rotation.x = -PI * 0.5
	_pivot.add_child(_sword)
	_sword.position = Vector3(-0.53, 0.99, -0.12)
	_build_blade(_sword, trim, metal, _weapon_light)
	if kind in ["twin", "sovereign"]:
		_left_sword = Node3D.new()
		_pivot.add_child(_left_sword)
		_left_sword.position = Vector3(0.53, 0.99, -0.12)
		_build_blade(_left_sword, trim, metal, _weapon_light)
	elif kind in ["guard", "warden", "sentinel"]:
		_shield = Node3D.new()
		_pivot.add_child(_shield)
		_shield.position = Vector3(0.48, 1.07, -0.14)
		var shield := _cylinder(_shield, Vector3(0.06, 0.0, -0.13), 0.35, 0.35, 0.12, 8, trim)
		shield.rotation.x = PI * 0.5
		var inset := _cylinder(_shield, Vector3(0.06, 0.0, -0.20), 0.29, 0.29, 0.06, 8, _armor)
		inset.rotation.x = PI * 0.5
		var boss := _cylinder(_shield, Vector3(0.06, 0.0, -0.24), 0.045, 0.105, 0.086, 8, metal)
		boss.rotation.x = -PI * 0.5



func _build_blade(mount: Node3D, trim: StandardMaterial3D, metal: StandardMaterial3D, light: StandardMaterial3D) -> void:
	_blade_length = 1.45 if kind in ["brute", "warden", "sentinel", "sovereign"] else 1.13
	var length := _blade_length
	_cylinder(mount, Vector3(0, -0.050, 0), 0.053, 0.053, 0.22, 8, metal)
	_cylinder(mount, Vector3(0, -0.17, 0), 0.063, 0.050, 0.07, 8, trim)
	_box(mount, Vector3(0, 0.10, 0), Vector3(0.43, 0.10, 0.13), trim)
	_box(mount, Vector3(0, 0.18 + length * 0.5, 0), Vector3(0.18, length, 0.065), metal)
	_box(mount, Vector3(0, 0.17 + length * 0.49, -0.034), Vector3(0.048, length * 0.91, 0.017), light)
	_cylinder(mount, Vector3(0, 0.24 + length, 0), 0.0, 0.09, 0.13, 4, metal)


func _material(color: Color, metalness: float, roughness: float, glowing := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metalness
	material.roughness = roughness
	material.emission_enabled = glowing
	material.emission = color
	material.emission_energy_multiplier = 0.72
	return material


func _box(parent: Node3D, offset: Vector3, size: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var geometry := BoxMesh.new()
	geometry.size = size
	return _shape(parent, offset, geometry, material)


func _cylinder(parent: Node3D, offset: Vector3, top: float, bottom: float, height: float, sides: int, material: StandardMaterial3D) -> MeshInstance3D:
	var geometry := CylinderMesh.new()
	geometry.top_radius = top
	geometry.bottom_radius = bottom
	geometry.height = height
	geometry.radial_segments = sides
	geometry.rings = 0
	return _shape(parent, offset, geometry, material)


func _shape(parent: Node3D, offset: Vector3, geometry: Mesh, material: StandardMaterial3D) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	if geometry is PrimitiveMesh:
		geometry.material = material
	model.mesh = geometry
	parent.add_child(model)
	model.position = offset
	return model
