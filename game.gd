extends Node3D

const Arena := preload("res://arena.gd")
const Player := preload("res://player.gd")
const Enemy := preload("res://enemy.gd")
const Hud := preload("res://hud.gd")
const RunData := preload("res://run_data.gd")
const Sound := preload("res://sound.gd")
const BladeHitbox := preload("res://blade_hitbox.gd")
const RECORD_PATH := "user://loop_blade.cfg"
const LIMIT := 10.42
const MINT := Color("#79e0bf")
const GOLD := Color("#f2bc78")
const RED := Color("#ff867e")
const IVORY := Color("#f3e8d3")

var arena: Node3D
var player: Node3D
var menu_hero: Node3D
var hud: CanvasLayer
var camera: Camera3D
var sound: Node
var boss: Node3D
var enemies: Array[Node3D] = []
var rng := RandomNumberGenerator.new()
var mode := "menu"
var controls_return := "menu"
var stage := 0
var cleared := 0
var record := 0
var perfects := 0
var cuts := 0
var draft_options: Array[Dictionary] = []
var transition := -1.0
var screen_shake := 0.0
var mouse_aim := false
var aim_plane := Plane(Vector3.UP, 0.0)
var pending_actions: Array[String] = []
var menu_time := 0.0
var swing_hits := {}
var pending_cut_target: Node3D
var use_interpolated_camera := false

func _ready() -> void:
	rng.randomize()
	read_record()
	bind_inputs()
	arena = Arena.new()
	add_child(arena)
	arena.setup()
	camera = Camera3D.new()
	camera.fov = 48.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	hud = Hud.new()
	add_child(hud)
	hud.command.connect(handle_command)
	hud.upgrade_selected.connect(select_upgrade)
	sound = Sound.new()
	add_child(sound)
	menu_hero = Player.new()
	menu_hero.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(menu_hero)
	menu_hero.position = Vector3(-0.45, 0.0, 7.75)
	menu_hero.scale = Vector3.ONE * 1.98
	menu_hero.facing = Vector3(-0.34, 0.0, 0.94).normalized()
	menu_hero.pose(1.0)
	show_menu()

func _process(delta: float) -> void:
	menu_time += delta
	if mode == "menu" or (mode == "controls" and controls_return == "menu"):
		var orbit := sin(menu_time * 0.30)
		camera.position = Vector3(-4.2 + orbit * 1.3, 8.0, 15.8)
		camera.look_at(Vector3(-4.3, 0.5, 0.0))
		menu_hero.pose(delta)
	if mode == "fight":
		update_camera(delta)
		hud.update_minion_bars(enemies, camera)
	hud.update_popups(delta, camera)

func _physics_process(delta: float) -> void:
	if mode == "end" and is_instance_valid(player) and player.hp <= 0.0:
		player.pose_defeat(delta)
		return
	if mode != "fight":
		return
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var movement := Vector3(input.x, 0.0, input.y)
	var aim := combat_aim(movement)
	for action in pending_actions:
		player.act(action, movement, aim)
	pending_actions.clear()
	separate_actors()
	player.step(delta, movement, aim, LIMIT)
	for enemy in enemies:
		if mode != "fight":
			break
		enemy.step(delta, LIMIT)
	if mode != "fight":
		return
	var alive := living_count()
	hud.update_combat(player, alive, boss if is_instance_valid(boss) and not boss.dead else null)
	if alive == 0:
		if transition < 0.0:
			transition = 0.66
		transition -= delta
		if transition <= 0.0:
			finish_stage()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		match mode:
			"fight":
				handle_command("pause")
			"pause":
				handle_command("resume")
			"controls":
				handle_command("back")
			_:
				return
		get_viewport().set_input_as_handled()
		return
	if mode == "draft" and event is InputEventKey and event.pressed and not event.echo:
		var index: int = int(event.physical_keycode) - KEY_1
		if index >= 0 and index < draft_options.size():
			select_upgrade(index)
			get_viewport().set_input_as_handled()
		return
	if mode != "fight":
		return
	if event is InputEventMouseMotion and event.relative.length() > 2.0:
		mouse_aim = true
	elif event.is_action_pressed("move_left") or event.is_action_pressed("move_right") or event.is_action_pressed("move_up") or event.is_action_pressed("move_down"):
		mouse_aim = false
	for action: String in ["attack", "parry", "dodge", "cut", "heal"]:
		if event.is_action_pressed(action):
			if event is InputEventMouseButton:
				mouse_aim = true
			pending_actions.append(action)
			get_viewport().set_input_as_handled()
			return

func handle_command(action: String) -> void:
	match action:
		"start":
			start_run()
		"menu":
			show_menu()
		"pause":
			mode = "pause"
			pending_actions.clear()
			hud.show_pause()
		"resume":
			mode = "fight"
			hud.show_combat()
		"controls":
			controls_return = mode
			mode = "controls"
			hud.show_controls()
		"back":
			if controls_return == "pause":
				handle_command("pause")
			else:
				show_menu()
		"next":
			if mode == "interlude":
				enter_stage(stage + 1)

func show_menu() -> void:
	mode = "menu"
	clear_encounter()
	if is_instance_valid(player):
		player.queue_free()
		player = null
	arena.set_stage(1, false)
	menu_hero.show()
	hud.show_menu(record)

func start_run() -> void:
	menu_hero.hide()
	clear_encounter()
	if is_instance_valid(player):
		player.queue_free()
	player = Player.new()
	add_child(player)
	player.swing_started.connect(begin_swing)
	player.strike.connect(perform_strike)
	player.swing_finished.connect(finish_swing)
	player.feedback.connect(show_feedback)
	use_interpolated_camera = player.has_method("get_global_transform_interpolated")
	cleared = 0
	perfects = 0
	cuts = 0
	enter_stage(1)

func enter_stage(number: int) -> void:
	clear_encounter()
	stage = number
	mode = "fight"
	mouse_aim = false
	if stage > 1:
		player.hp = minf(player.max_hp, player.hp + 13.0)
	player.reset_position()
	player.reset_physics_interpolation()
	var info: Array = RunData.STAGES[stage - 1]
	var kinds: Array = info[1]
	var boss_stage := RunData.is_boss(stage)
	arena.set_stage(stage, boss_stage)
	for i in range(kinds.size()):
		var enemy := Enemy.new()
		var spread := float(i) - float(kinds.size() - 1) * 0.5
		enemy.position = Vector3(spread * 2.65, 0.0, -2.4 - absf(spread) * 0.75)
		add_child(enemy)
		enemy.setup(RunData.enemy(kinds[i], stage), player)
		enemy.attack_landed.connect(enemy_attack)
		enemy.timing_cue.connect(enemy_cue)
		enemy.feedback.connect(show_feedback)
		enemies.append(enemy)
		if boss_stage:
			boss = enemy
	hud.show_combat()
	hud.set_stage(stage, info[0], info[2])
	hud.update_combat(player, enemies.size(), boss)
	update_camera(1.0)
	sound.play("start")

func clear_encounter() -> void:
	for enemy in enemies:
		enemy.queue_free()
	enemies.clear()
	boss = null
	draft_options.clear()
	pending_actions.clear()
	transition = -1.0
	screen_shake = 0.0
	swing_hits.clear()
	pending_cut_target = null
	hud.clear_popups()

func finish_stage() -> void:
	cleared = stage
	save_record()
	sound.play("clear")
	if stage == 10:
		mode = "end"
		hud.show_end(true, cleared, cuts, perfects)
	elif RunData.is_boss(stage):
		mode = "interlude"
		player.hp = minf(player.max_hp, player.hp + 58.0)
		player.flasks = player.max_flasks
		hud.update_combat(player, 0, null)
		hud.show_continue(stage, boss.display_name + " Defeated")
	else:
		mode = "draft"
		draft_options = RunData.draft(rng, player.hp / player.max_hp, player.parry_window, player.flasks, player.max_flasks)
		hud.show_draft(draft_options, stage)

func select_upgrade(index: int) -> void:
	if mode != "draft" or index < 0 or index >= draft_options.size():
		return
	RunData.apply(draft_options[index].id, player)
	enter_stage(stage + 1)

func begin_swing() -> void:
	swing_hits.clear()
	pending_cut_target = null
	sound.play("swing")

func perform_strike(is_cut: bool, previous: Array[Vector3], current: Array[Vector3]) -> void:
	if mode != "fight" or (is_cut and not swing_hits.is_empty()):
		return
	if is_cut and is_instance_valid(boss) and not boss.dead and boss.weak_open > 0.0:
		var core: Vector3 = boss.weak_point()
		if BladeHitbox.sweeps_capsule(previous, current, core - Vector3.UP * 0.08, core + Vector3.UP * 0.08, 0.47):
			apply_strike(boss, true, true)
			pending_cut_target = null
			return
	for enemy in enemies:
		if enemy.dead or swing_hits.has(enemy):
			continue
		var hurtbox: Array[Vector3] = enemy.hurtbox()
		var thickness: float = enemy.radius * (0.65 if enemy.is_boss else 0.72) + 0.12
		if not BladeHitbox.sweeps_capsule(previous, current, hurtbox[0], hurtbox[1], thickness):
			continue
		if is_cut and enemy.weak_open > 0.0:
			pending_cut_target = enemy
			continue
		apply_strike(enemy, is_cut, false)
		if is_cut:
			return

func finish_swing() -> void:
	if mode == "fight" and is_instance_valid(pending_cut_target) and not pending_cut_target.dead and swing_hits.is_empty():
		apply_strike(pending_cut_target, true, false)
	pending_cut_target = null

func apply_strike(enemy: Node3D, is_cut: bool, hits_core: bool) -> void:
	swing_hits[enemy] = true
	var combo_bonus := 1.25 if player.attack_index == 2 and not is_cut else 1.0
	var damage: float = player.attack * (1.17 if is_cut else combo_bonus)
	var before: float = enemy.hp
	if enemy.hit(damage, hits_core):
		cuts += 1
		screen_shake = 0.26
		sound.play("cut")
	elif before > enemy.hp:
		hud.popup(str(ceili(before - enemy.hp)), IVORY, enemy.position + Vector3.UP * (2.5 if enemy.is_boss else 1.9))
		screen_shake = 0.11
		sound.play("strike")

func enemy_cue(enemy: Node3D, parryable: bool) -> void:
	if enemy.position.distance_squared_to(player.position) < 28.0:
		sound.play("parry_tell" if parryable else "dodge_tell")

func enemy_attack(enemy: Node3D, damage: float, parryable: bool) -> void:
	if mode != "fight":
		return
	var outcome: String = player.defend(damage, parryable, enemy.position)
	var point: Vector3 = player.position + Vector3.UP * 2.1
	match outcome:
		"perfect":
			perfects += 1
			enemy.stagger(true)
			hud.popup("PERFECT PARRY", MINT, point)
			screen_shake = 0.2
			sound.play("perfect")
		"good":
			enemy.stagger(false)
			hud.popup("GOOD PARRY", GOLD, point)
			sound.play("parry")
		"dodge":
			hud.popup("DODGED", IVORY, point)
			sound.play("swing")
		"hit":
			hud.popup("−%d" % ceili(damage), RED, point)
			sound.play("hit")
			screen_shake = 0.2
			if player.hp <= 0.0:
				mode = "end"
				hud.update_combat(player, living_count(), boss)
				hud.show_end(false, cleared, cuts, perfects)

func show_feedback(message: String, color: Color, world_position: Vector3) -> void:
	hud.popup(message, color, world_position)
	if message == "FLASK":
		sound.play("heal")

func combat_aim(movement: Vector3) -> Vector3:
	if mouse_aim:
		var cursor := get_viewport().get_mouse_position()
		var intersection: Variant = aim_plane.intersects_ray(camera.project_ray_origin(cursor), camera.project_ray_normal(cursor))
		if intersection != null:
			var offset: Vector3 = intersection - player.position
			if offset.length_squared() > 0.30:
				return offset.normalized()
	if movement.length_squared() > 0.0:
		return movement.normalized()
	var nearest := 5.0
	var direction: Vector3 = player.facing
	for enemy in enemies:
		if not enemy.dead:
			var offset: Vector3 = enemy.position - player.position
			var distance := offset.length()
			if distance < nearest:
				nearest = distance
				direction = offset.normalized()
	return direction

func separate_actors() -> void:
	for i in range(enemies.size()):
		var first := enemies[i]
		if first.dead:
			continue
		push_apart(player, first, 0.41 + first.radius, 0.66)
		for j in range(i + 1, enemies.size()):
			var second := enemies[j]
			if not second.dead:
				push_apart(first, second, first.radius + second.radius + 0.13, 0.5)

func push_apart(first: Node3D, second: Node3D, clearance: float, weight: float) -> void:
	var diff := first.position - second.position
	var distance := diff.length()
	if distance >= clearance:
		return
	var direction := diff / distance if distance > 0.001 else Vector3.RIGHT
	var separation := direction * (clearance - distance) * 0.65
	first.position = (first.position + separation * weight).limit_length(LIMIT)
	second.position = (second.position - separation * (1.0 - weight)).limit_length(LIMIT)

func living_count() -> int:
	var count := 0
	for enemy in enemies:
		if not enemy.dead:
			count += 1
	return count

func update_camera(delta: float) -> void:
	var base := Vector3(0.0, 11.3, 13.4)
	var player_position: Vector3 = player.position
	if use_interpolated_camera:
		var visual_transform: Transform3D = player.call("get_global_transform_interpolated")
		player_position = visual_transform.origin
	var focus := player_position * 0.46
	var target_position := base + focus
	screen_shake = maxf(0.0, screen_shake - delta * 1.7)
	if screen_shake > 0.0:
		target_position.x += sin(menu_time * 105.0) * screen_shake
		target_position.y += cos(menu_time * 83.0) * screen_shake * 0.6
	camera.position = camera.position.lerp(target_position, minf(1.0, delta * 6.0))
	camera.look_at(camera.position - base + Vector3(0, 0.3, -0.5))

func read_record() -> void:
	var config := ConfigFile.new()
	if config.load(RECORD_PATH) == OK:
		record = clampi(int(config.get_value("run", "furthest_clear", 0)), 0, 10)

func save_record() -> void:
	if cleared <= record:
		return
	record = cleared
	var config := ConfigFile.new()
	config.set_value("run", "furthest_clear", record)
	config.save(RECORD_PATH)

func bind_inputs() -> void:
	keyboard("move_left", [KEY_A, KEY_LEFT])
	keyboard("move_right", [KEY_D, KEY_RIGHT])
	keyboard("move_up", [KEY_W, KEY_UP])
	keyboard("move_down", [KEY_S, KEY_DOWN])
	keyboard("attack", [KEY_J])
	keyboard("parry", [KEY_K])
	keyboard("dodge", [KEY_SPACE])
	keyboard("cut", [KEY_R])
	keyboard("heal", [KEY_Q])
	keyboard("pause", [KEY_ESCAPE])
	mouse("attack", MOUSE_BUTTON_LEFT)
	mouse("parry", MOUSE_BUTTON_RIGHT)
	mouse("cut", MOUSE_BUTTON_MIDDLE)

func keyboard(action: String, codes: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
		for code: int in codes:
			var event := InputEventKey.new()
			event.physical_keycode = code
			InputMap.action_add_event(action, event)

func mouse(action: String, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)

