extends Node3D
## The ring and its backdrop are built from reusable stone and metal primitives.

const FLOOR_RADIUS := 10.7
const DIVISIONS := 48

var random := RandomNumberGenerator.new()
var obsidian: StandardMaterial3D
var basalt: StandardMaterial3D
var trim: StandardMaterial3D
var engraving: StandardMaterial3D
var accent: StandardMaterial3D
var coal: StandardMaterial3D
var stone_albedo: NoiseTexture2D
var stone_normal: NoiseTexture2D
var key_light: DirectionalLight3D
var rim_light: DirectionalLight3D
var fill_light: DirectionalLight3D
var atmosphere: Environment
var embers: MultiMesh
var ember_origins := PackedVector3Array()
var animation_time := 0.0


func setup() -> void:
	random.seed = 6119
	_build_stone_textures()
	obsidian = _stone_material(Color("#25323b"), 0.83)
	basalt = _stone_material(Color("#3e4a53"), 0.90)
	trim = _material(Color("#61574b"), 0.6, 0.34)
	engraving = _material(Color("#686456"), 0.66, 0.26)
	accent = _material(Color("#67ddd0"), 0.53, 0.18)
	accent.emission_enabled = true
	coal = _material(Color("#dc8146"), 0.75)
	coal.emission_enabled = true
	coal.emission = Color("#df6d44")
	coal.emission_energy_multiplier = 0.65
	_build_atmosphere()
	_build_floor()
	_build_ruins()
	_build_embers()
	set_stage(1, false)


func set_stage(number: int, boss: bool) -> void:
	var stage_colors: Array[Color] = [
		Color("#6ecabb"), Color("#d79858"), Color("#a995db"), Color("#ed684c")
	]
	var tier := clampi(floori((number - 1) / 3.0), 0, 3)
	var color := stage_colors[tier]
	accent.albedo_color = color
	accent.emission = color
	accent.emission_energy_multiplier = 0.55 if boss else 0.28
	key_light.light_color = Color("#fae5d2").lerp(color, 0.17)
	rim_light.light_color = color.lerp(Color("#91b9e6"), 0.38)
	rim_light.light_energy = 0.88 if boss else 0.68
	fill_light.light_color = Color("#cbdfff").lerp(color, 0.10)
	atmosphere.fog_light_color = Color("#26313d").lerp(color.darkened(0.66), 0.27)


func _build_atmosphere() -> void:
	var world := WorldEnvironment.new()
	atmosphere = Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#172745")
	sky_material.sky_horizon_color = Color("#697789")
	sky_material.ground_bottom_color = Color("#10131c")
	sky_material.ground_horizon_color = Color("#4d515a")
	sky_material.sun_angle_max = 5.0
	sky.sky_material = sky_material
	atmosphere.sky = sky
	atmosphere.background_mode = Environment.BG_SKY
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.ambient_light_color = Color("#9bb3c9")
	atmosphere.ambient_light_energy = 0.55
	atmosphere.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	atmosphere.fog_enabled = true
	atmosphere.fog_density = 0.011
	world.environment = atmosphere
	add_child(world)

	key_light = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-48, -34, -12)
	key_light.light_energy = 1.16
	key_light.light_specular = 0.68
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = 40.0
	add_child(key_light)

	rim_light = DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-31, 131, 0)
	rim_light.light_specular = 0.72
	add_child(rim_light)

	fill_light = DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-24, 26, 0)
	fill_light.light_energy = 0.42
	fill_light.light_specular = 0.48
	add_child(fill_light)


func _build_floor() -> void:
	_cylinder(self, Vector3(0, -0.68, 0), 13.0, 13.8, 0.42, obsidian, DIVISIONS)
	_cylinder(self, Vector3(0, -0.41, 0), 11.8, 12.25, 0.31, basalt, DIVISIONS)
	_cylinder(self, Vector3(0, -0.21, 0), 11.2, 11.65, 0.19, trim, DIVISIONS)
	_cylinder(self, Vector3(0, -0.10, 0), FLOOR_RADIUS, 11.18, 0.18, obsidian, DIVISIONS)
	_cylinder(self, Vector3(0, -0.10, 0), 2.48, 2.48, 0.20, basalt, DIVISIONS)

	var stone_colors: Array[Color] = [
		Color("#354550"), Color("#3b4750"), Color("#424a50"),
		Color("#4c5257"), Color("#3d494e"), Color("#37464a")
	]
	for tint in stone_colors:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(_stone_material(tint, 0.91))
		var color_index := stone_colors.find(tint)
		for row in 4:
			var count := 16 + row * 8
			var width := TAU / count
			var inner := 2.5 + float(row) * 2.03
			var outer := inner + 2.0
			for slot in count:
				if (slot * 13 + row * 19 + slot / 3) % stone_colors.size() != color_index:
					continue
				var angle := (slot + row * 0.28) * width
				_annular_quad(surface, inner, outer, angle + 0.004, angle + width - 0.004, 0.0)
		_mesh(self, surface.commit(), Vector3.ZERO, null)

	_band(2.46, 0.038, engraving, 0.009)
	_band(2.22, 0.020, engraving, 0.009)
	_band(8.68, 0.018, engraving, 0.009)
	_band(10.35, 0.037, engraving, 0.009)
	_band(10.52, 0.022, engraving, 0.009)

	for spoke in 8:
		var angle := spoke * TAU / 8.0
		_line(_polar(0.35, angle, 0.015), _polar(1.84, angle, 0.015), 0.028, engraving)
		_line(_polar(1.84, angle, 0.015), _polar(1.12, angle + 0.22, 0.015), 0.022, engraving)
		_line(_polar(1.84, angle, 0.015), _polar(1.12, angle - 0.22, 0.015), 0.022, engraving)
		_line(_polar(10.0, angle, 0.015), _polar(10.36, angle, 0.015), 0.075, accent)

	var stitches := SurfaceTool.new()
	stitches.begin(Mesh.PRIMITIVE_TRIANGLES)
	stitches.set_material(engraving)
	for index in DIVISIONS * 2:
		var angle := index * TAU / (DIVISIONS * 2)
		var inner := 9.96 if index % 4 == 0 else 10.13
		_annular_quad(stitches, inner, 10.25, angle, angle + 0.007, 0.009)
	_mesh(self, stitches.commit(), Vector3.ZERO, null)


func _build_ruins() -> void:
	for index in 16:
		var angle := index * TAU / 16.0
		var at := _polar(12.12, angle, -0.45)
		var tower := Node3D.new()
		add_child(tower)
		tower.position = at
		tower.rotation.y = PI * 0.5 - angle
		var near_camera := sin(angle) > 0.30
		if index % 4 == 0 and not near_camera:
			_build_gate(tower)
		elif near_camera:
			_build_pier(tower, random.randf_range(0.62, 1.08))
		else:
			_build_pier(tower, random.randf_range(1.75, 3.55))

	for index in 38:
		var angle := random.randf_range(0.0, TAU)
		var radius := random.randf_range(11.5, 17.0)
		var stone := _box(self, _polar(radius, angle, -0.44), Vector3(
			random.randf_range(0.38, 1.65), random.randf_range(0.22, 0.54), random.randf_range(0.35, 1.18)
		), basalt if index % 5 == 0 else obsidian)
		stone.rotation = Vector3(random.randf_range(-0.22, 0.22), angle, random.randf_range(-0.23, 0.23))

	for index in 24:
		var angle := lerpf(PI * 0.82, TAU * 1.04, float(index) / 23.0)
		var radius := random.randf_range(22.0, 37.0)
		var height := random.randf_range(4.0, 13.0)
		var rock := _cylinder(self, _polar(radius, angle, height * 0.35 - 4.0),
			random.randf_range(0.3, 1.9), random.randf_range(1.3, 3.5), height, obsidian, 5)
		rock.rotation_degrees = Vector3(random.randf_range(-16, 14), rad_to_deg(angle), random.randf_range(-13, 17))


func _build_pier(parent: Node3D, height: float) -> void:
	_box(parent, Vector3(0, 0.08, 0), Vector3(1.53, 0.28, 1.2), obsidian)
	_box(parent, Vector3(0, 0.27, 0), Vector3(1.31, 0.16, 1.02), trim)
	var shaft := _cylinder(parent, Vector3(0, 0.34 + height * 0.5, 0), 0.49, 0.59, height, basalt, 8)
	shaft.rotation.y = PI / 8.0
	_box(parent, Vector3(0, height + 0.37, 0), Vector3(1.10, 0.14, 0.99), trim)
	_box(parent, Vector3(0, height + 0.45, 0), Vector3(1.22, 0.08, 1.10), obsidian)
	_brazier(parent, Vector3(0, height + 0.58, 0))


func _build_gate(parent: Node3D) -> void:
	var spring := 2.5
	var radius := 1.12
	for side in [-1.0, 1.0]:
		_box(parent, Vector3(side * radius, 0.14, 0), Vector3(1.49, 0.30, 1.63), obsidian)
		_box(parent, Vector3(side * radius, 0.31, 0), Vector3(1.28, 0.12, 1.44), trim)
		for course in 5:
			var y := 0.58 + course * 0.415
			_box(parent, Vector3(side * radius, y, 0), Vector3(0.82, 0.395, 1.06), basalt)
		_box(parent, Vector3(side * radius, 2.48, 0), Vector3(1.03, 0.15, 1.20), trim)
		_box(parent, Vector3(side * 1.75, 1.25, 0.0), Vector3(0.11, 1.29, 0.1), engraving)
		_brazier(parent, Vector3(side * 1.92, 0.54, -0.58))

	for index in 9:
		var angle := (index + 0.5) * PI / 9.0
		var block := _box(parent, Vector3(radius * cos(angle), spring + radius * sin(angle), 0),
			Vector3(0.44, 0.69 if index == 4 else 0.50, 1.13),
			trim if index == 4 else basalt)
		block.rotation.z = angle - PI * 0.5
	_box(parent, Vector3(0, 3.67, -0.57), Vector3(0.09, 0.39, 0.05), accent).rotation.z = PI / 4.0


func _brazier(parent: Node3D, at: Vector3) -> void:
	_cylinder(parent, at, 0.34, 0.17, 0.18, trim, 8)
	_cylinder(parent, at + Vector3.UP * 0.093, 0.27, 0.22, 0.025, coal, 8)
	var flame := _cylinder(parent, at + Vector3.UP * 0.21, 0.015, 0.13, 0.28, accent, 5)
	flame.rotation_degrees.z = 13


func _build_embers() -> void:
	var ember_mesh := SphereMesh.new()
	ember_mesh.radius = 0.026
	ember_mesh.height = 0.052
	ember_mesh.radial_segments = 5
	ember_mesh.rings = 2
	ember_mesh.material = coal
	embers = MultiMesh.new()
	embers.transform_format = MultiMesh.TRANSFORM_3D
	embers.mesh = ember_mesh
	embers.instance_count = 55
	for index in embers.instance_count:
		var angle := random.randf_range(0.0, TAU)
		ember_origins.append(_polar(random.randf_range(7.8, 17.5), angle, random.randf_range(0.15, 4.7)))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = embers
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	_process(0.0)


func _process(delta: float) -> void:
	if embers == null:
		return
	animation_time += delta
	for index in embers.instance_count:
		var phase := animation_time * 0.73 + index * 1.47
		var at := ember_origins[index] + Vector3(sin(phase * 0.61), sin(phase) * 0.57, cos(phase * 0.72)) * 0.53
		var size := 0.73 + 0.38 * sin(phase * 1.66)
		embers.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * size), at))


func _band(radius: float, width: float, material: Material, height: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	for index in DIVISIONS:
		_annular_quad(surface, radius - width, radius, index * TAU / DIVISIONS,
			(index + 1) * TAU / DIVISIONS, height)
	_mesh(self, surface.commit(), Vector3.ZERO, null)


func _annular_quad(surface: SurfaceTool, inner: float, outer: float, start: float, end: float, y: float) -> void:
	var first := _polar(inner, start, y)
	var second := _polar(outer, start, y)
	var third := _polar(outer, end, y)
	var fourth := _polar(inner, end, y)
	for point in [first, second, third, first, third, fourth]:
		surface.set_normal(Vector3.UP)
		surface.add_vertex(point)


func _polar(radius: float, angle: float, y: float) -> Vector3:
	return Vector3(cos(angle) * radius, y, sin(angle) * radius)


func _build_stone_textures() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 61841
	noise.frequency = 0.044
	noise.fractal_octaves = 4
	var tones := Gradient.new()
	tones.colors = PackedColorArray([Color("#84888e"), Color("#fcfcfc")])
	stone_albedo = NoiseTexture2D.new()
	stone_albedo.width = 256
	stone_albedo.height = 256
	stone_albedo.seamless = true
	stone_albedo.color_ramp = tones
	stone_albedo.noise = noise
	stone_normal = NoiseTexture2D.new()
	stone_normal.width = 256
	stone_normal.height = 256
	stone_normal.seamless = true
	stone_normal.as_normal_map = true
	stone_normal.bump_strength = 1.4
	stone_normal.noise = noise


func _stone_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := _material(color, roughness)
	material.albedo_texture = stone_albedo
	material.normal_enabled = true
	material.normal_texture = stone_normal
	material.normal_scale = 0.36
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.36
	return material


func _material(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _line(from: Vector3, to: Vector3, width: float, material: Material) -> void:
	var segment := to - from
	var shape := _box(self, (from + to) * 0.5, Vector3(width, 0.009, segment.length()), material)
	shape.rotation.y = atan2(segment.x, segment.z)


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return _mesh(parent, shape, at, material)


func _cylinder(parent: Node3D, at: Vector3, top: float, bottom: float, height: float,
		material: Material, sides: int) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = height
	shape.radial_segments = sides
	shape.rings = 0
	return _mesh(parent, shape, at, material)


func _mesh(parent: Node3D, shape: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	if shape is PrimitiveMesh:
		shape.material = material
	instance.mesh = shape
	parent.add_child(instance)
	instance.position = at
	return instance
