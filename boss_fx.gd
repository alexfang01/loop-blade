extends Node3D
## Pooled sparks and embers that follow the live volume of each special attack.

const PARTICLES := 78
const FIRE := Color("#ff4210")
const FROST := Color("#70ddff")
const EMBER := Color("#ff8d30")
const VIOLET := Color("#bd78ff")
const GOLD := Color("#ffc272")

var _particles: MultiMesh
var _light: OmniLight3D
var _used := 0
var _phase := 0.0
var _yaw := Basis.IDENTITY


func _ready() -> void:
	var ember := SphereMesh.new()
	ember.radius = 0.5
	ember.height = 1.0
	ember.radial_segments = 7
	ember.rings = 3
	var pigment := StandardMaterial3D.new()
	pigment.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pigment.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pigment.vertex_color_use_as_albedo = true
	ember.material = pigment

	_particles = MultiMesh.new()
	_particles.transform_format = MultiMesh.TRANSFORM_3D
	_particles.use_colors = true
	_particles.mesh = ember
	_particles.instance_count = PARTICLES
	_particles.visible_instance_count = 0
	var display_mesh := MultiMeshInstance3D.new()
	display_mesh.multimesh = _particles
	display_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(display_mesh)

	_light = OmniLight3D.new()
	_light.omni_range = 4.0
	add_child(_light)
	hide()


func update_effect(move: String, origin: Vector3, direction: Vector3, progress: float, active: bool, tint: Color) -> void:
	if move.is_empty():
		hide()
		return
	show()
	global_transform = Transform3D(Basis.IDENTITY, origin)
	var facing := Vector3(direction.x, 0.0, direction.z).normalized()
	_yaw = Basis.looking_at(facing) if facing.length_squared() > 0.1 else Basis.IDENTITY
	_used = 0
	_phase = clampf(progress, 0.0, 1.0)
	var color := _palette(move).lerp(tint, 0.20)

	if not active:
		_gather(color, move == "falling_star")
	else:
		match move:
			"fire_breath":
				_breath(color, 6.3, deg_to_rad(29.0), false)
			"frost_breath":
				_breath(color, 5.4, deg_to_rad(35.0), true)
			"ember_wave":
				_bolt(color, 0.0, 0.6 + _phase * 6.4, 0.65, 28)
			"ember_fan":
				for lane in [-1.0, 0.0, 1.0]:
					_bolt(color, deg_to_rad(23.0) * lane, 0.6 + _phase * 5.7, 0.53, 23)
			"shock_line":
				_line(color)
			"falling_star", "vault_drop":
				_impact(color)
			"nova", "shadow_burst":
				_burst(color)
			_:
				hide()
	_particles.visible_instance_count = _used
	_light.light_color = color
	_light.light_energy = (1.2 - _phase * 0.55) if active else (_phase * _phase * 0.42)


func _palette(move: String) -> Color:
	match move:
		"fire_breath", "nova":
			return FIRE
		"frost_breath":
			return FROST
		"ember_fan", "shadow_burst":
			return VIOLET
		"falling_star", "vault_drop", "shock_line":
			return GOLD
		_:
			return EMBER


func _gather(color: Color, overhead: bool) -> void:
	for i in range(16):
		var spin := float(i) * 2.40 + _phase * 9.0
		var spread := (1.0 - _phase) * (0.62 if overhead else 0.38) + 0.08
		var height := (1.0 - _phase) * 4.0 if overhead else sin(spin * 2.0) * spread
		var center := Vector3(cos(spin) * spread, height + 0.24, -0.25 + sin(spin) * spread)
		var fade := smoothstep(0.10, 0.70, _phase) * 0.88
		_spark(center, Vector3(0.08, 0.13, 0.08) * (0.7 + 0.5 * _phase), _hot(color, i, fade), PI * _phase)


func _breath(color: Color, length: float, angle: float, ice: bool) -> void:
	var plume := minf(1.0, 0.28 + _phase * 3.8)
	for i in range(PARTICLES):
		var seed := _noise(i, 0.0)
		var drift := fposmod(seed + _phase * 0.76, 1.0)
		var distance := lerpf(0.14, length * plume, drift)
		var spread := tan(angle) * distance
		var width := (_noise(i, 1.6) * 2.0 - 1.0) * spread * drift
		var ripple := sin(_phase * 21.0 + float(i) * 1.4)
		var fall := minf(maxf(global_position.y - 0.35, 0.0), distance * 0.42)
		var height := -fall + (0.14 + drift * 0.60) * ripple
		var size := (0.13 + drift * 0.52) * lerpf(0.7, 1.3, _noise(i, 4.3))
		var stretch := 2.4 if ice else 1.7
		var visible_alpha := lerpf(0.92, 0.38, drift) * (1.0 - smoothstep(0.85, 1.10, _phase))
		_spark(Vector3(width, height, -distance), Vector3(size, size * 0.76, size * stretch), _hot(color, i, visible_alpha), width * 0.14)


func _bolt(color: Color, angle: float, distance: float, width: float, count: int) -> void:
	var lane := Basis(Vector3.UP, angle)
	for i in range(count):
		var trail := _noise(i, 0.3) * (0.48 + _phase * 1.1)
		var swell := 1.0 - 0.65 * trail
		var offset := (_noise(i, 1.1) * 2.0 - 1.0) * width * swell
		var height := 0.16 + _noise(i, 2.8) * width
		var position_in_lane := lane * Vector3(offset, height, -distance + trail)
		var size := (0.15 + _noise(i, 3.9) * 0.38) * swell
		_spark(position_in_lane, Vector3(size, size * 0.8, size * 1.90), _hot(color, i, swell * 0.94), angle)


func _line(color: Color) -> void:
	var front := 0.5 + _phase * 7.4
	for i in range(54):
		var trail := _noise(i, 0.4) * minf(3.2, front)
		var offset := (_noise(i, 0.8) * 2.0 - 1.0) * 0.65
		var height := _noise(i, 2.1) * 0.34 + 0.06
		var size := 0.09 + _noise(i, 3.9) * 0.30
		_spark(Vector3(offset, height, -front + trail), Vector3(size, size, size * 3.8), _hot(color, i, 0.9 - trail * 0.15))


func _impact(color: Color) -> void:
	for i in range(PARTICLES):
		var spin := float(i) * 2.40
		var weight := _noise(i, 2.9)
		var spread := weight * 1.45 * smoothstep(0.0, 0.78, _phase)
		var rise := (1.0 - _phase) * lerpf(0.2, 4.4, weight)
		var position_local := Vector3(cos(spin) * spread, 0.05 + rise, sin(spin) * spread)
		var size := lerpf(0.10, 0.43, _noise(i, 3.8)) * (1.0 - _phase * 0.37)
		_spark(position_local, Vector3(size, size * lerpf(4.0, 1.25, _phase), size), _hot(color, i, 1.0 - _phase * 0.48), spin)


func _burst(color: Color) -> void:
	for i in range(PARTICLES):
		var spin := float(i) * 2.40 + _phase * 0.68
		var weight := _noise(i, 4.6)
		var spread := (0.24 + _phase * 3.61) * lerpf(0.28, 1.0, weight)
		var rise := sin(_phase * PI) * lerpf(0.15, 1.0, _noise(i, 2.8))
		var size := lerpf(0.13, 0.51, _noise(i, 3.3)) * (1.0 - _phase * 0.60)
		_spark(Vector3(cos(spin) * spread, 0.14 + rise, sin(spin) * spread), Vector3(size, size * 1.40, size * 1.22), _hot(color, i, 1.0 - _phase * 0.50), spin)


func _spark(center: Vector3, scale_vector: Vector3, color: Color, yaw: float = 0.0) -> void:
	var shape := _yaw * Basis(Vector3.UP, yaw) * Basis.from_scale(scale_vector)
	_particles.set_instance_transform(_used, Transform3D(shape, _yaw * center))
	_particles.set_instance_color(_used, color)
	_used += 1


func _hot(color: Color, index: int, alpha: float) -> Color:
	var shade := color.lerp(Color("#fff1c2"), pow(_noise(index, 5.9), 1.4) * 0.68)
	shade.a = clampf(alpha, 0.0, 1.0)
	return shade


func _noise(index: int, salt: float) -> float:
	return fposmod(sin(float(index) * 12.9898 + salt * 78.233) * 43758.5453, 1.0)
