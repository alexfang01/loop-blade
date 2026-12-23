extends CanvasLayer

signal command(action: String)
signal upgrade_selected(index: int)

const IVORY := Color("#f3e8d3")
const GOLD := Color("#f2bc78")
const MINT := Color("#79e0bf")
const DIM := Color("#a6acac")
const RED := Color("#c75355")
const PANEL := Color("#10191e")
const INK := Color("#080e12")
const LINE := Color("#756045")

var root: Control
var play_ui: Control
var overlay: Control
var combat_top: Control
var player_health: ProgressBar
var player_stamina: ProgressBar
var health_value: Label
var stamina_value: Label
var stage_value: Label
var stage_name: Label
var remaining: Label
var boss_panel: Control
var boss_health: ProgressBar
var boss_name: Label
var core_note: Label
var combat_hint: Label
var banner: Label
var banner_tween: Tween
var display_font: SystemFont
var body_font: SystemFont
var floated: Array[Dictionary] = []
var minion_bars := {}

func _ready() -> void:
	display_font = SystemFont.new()
	display_font.font_names = PackedStringArray(["Georgia", "Liberation Serif", "DejaVu Serif"])
	body_font = SystemFont.new()
	body_font.font_names = PackedStringArray(["Inter", "Segoe UI", "DejaVu Sans"])
	root = Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	play_ui = Control.new()
	play_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(play_ui)
	play_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	build_combat()
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func build_combat() -> void:
	combat_top = panel(play_ui, Vector2(30, 27), Vector2(332, 114), Color("#111a1eec"))
	label(combat_top, "VESSEL", Vector2(17, 9), 13, GOLD)
	health_value = label(combat_top, "", Vector2(201, 8), 14, IVORY, false, Vector2(114, 24))
	health_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	player_health = bar(combat_top, Vector2(17, 33), Vector2(298, 15), RED)
	label(combat_top, "STAMINA", Vector2(17, 60), 11, MINT)
	stamina_value = label(combat_top, "", Vector2(164, 58), 12, DIM, false, Vector2(151, 22))
	stamina_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	player_stamina = bar(combat_top, Vector2(17, 83), Vector2(298, 7), MINT)

	var status := Control.new()
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_ui.add_child(status)
	status.set_anchors_preset(Control.PRESET_TOP_RIGHT, true)
	status.position += Vector2(-331, 28)
	stage_value = label(status, "", Vector2(0, 0), 13, GOLD, false, Vector2(300, 20))
	stage_name = label(status, "", Vector2(0, 21), 34, IVORY, true, Vector2(300, 41))
	remaining = label(status, "", Vector2(0, 65), 13, DIM, false, Vector2(300, 22))
	for item: Label in [stage_value, stage_name, remaining]:
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	boss_panel = panel(play_ui, Vector2.ZERO, Vector2(560, 87), Color("#111a1eea"))
	boss_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM, true)
	boss_panel.position += Vector2(-280, -126)
	boss_name = label(boss_panel, "", Vector2(18, 5), 24, IVORY, true, Vector2(524, 31))
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_health = bar(boss_panel, Vector2(18, 40), Vector2(524, 9), GOLD)
	core_note = label(boss_panel, "", Vector2(18, 55), 12, MINT, false, Vector2(524, 21))
	core_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	combat_hint = label(play_ui, "", Vector2.ZERO, 13, IVORY, false, Vector2(850, 20))
	combat_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM, true)
	combat_hint.position += Vector2(-425, -30)
	combat_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combat_hint.add_theme_color_override("font_shadow_color", INK)
	combat_hint.add_theme_constant_override("shadow_offset_y", 2)

	banner = label(play_ui, "", Vector2.ZERO, 38, IVORY, true, Vector2(940, 56))
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP, true)
	banner.position += Vector2(-470, 104)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_color_override("font_shadow_color", INK)
	banner.add_theme_constant_override("shadow_offset_y", 3)
	banner.hide()

func show_menu(record: int) -> void:
	clear_overlay()
	play_ui.hide()
	shade_overlay(0.19, true)
	var menu := Control.new()
	overlay.add_child(menu)
	menu.set_anchors_preset(Control.PRESET_CENTER_LEFT, true)
	menu.position += Vector2(76, -252)
	label(menu, "THE OBSIDIAN CIRCUIT", Vector2(2, 0), 15, GOLD)
	block(menu, Vector2(3, 34), Vector2(72, 2), GOLD)
	label(menu, "Loop", Vector2(-3, 38), 112, IVORY, true)
	label(menu, "Blade", Vector2(-3, 132), 112, IVORY, true)
	label(menu, "Ten arenas. One blade.", Vector2(3, 254), 23, DIM, true)
	action_button(menu, "Begin Run", "start", Vector2(3, 326), Vector2(251, 54), true).grab_focus()
	action_button(menu, "Controls", "controls", Vector2(3, 392), Vector2(251, 44))
	var best := "NO RUNS CLEARED YET" if record == 0 else "BEST RUN   %02d / 10 CLEARED" % record
	label(menu, best, Vector2(4, 462), 12, GOLD)

func show_combat() -> void:
	clear_overlay()
	play_ui.show()

func set_stage(number: int, title: String, hint: String) -> void:
	stage_value.text = "ARENA   %02d / 10" % number
	stage_name.text = title
	combat_hint.text = hint
	announce(title, IVORY)

func update_combat(player: Node3D, count: int, boss: Node3D) -> void:
	player_health.max_value = player.max_hp
	player_health.value = player.hp
	health_value.text = "%d / %d" % [ceilf(player.hp), player.max_hp]
	player_stamina.max_value = player.max_stamina
	player_stamina.value = player.stamina
	stamina_value.text = "FLASKS   %d / %d" % [player.flasks, player.max_flasks]
	remaining.text = ""
	boss_panel.visible = is_instance_valid(boss)
	if boss_panel.visible:
		boss_health.max_value = boss.max_hp
		boss_health.value = boss.hp
		boss_name.text = boss.display_name
		core_note.text = "CORE EXPOSED  ·  R / MIDDLE MOUSE TO CUT" if boss.weak_open > 0.0 else "PERFECT PARRY TO EXPOSE THE CORE"
	else:
		remaining.text = "%d CONSTRUCTS REMAIN" % count if count != 1 else "1 CONSTRUCT REMAINS"

func announce(message: String, tint: Color) -> void:
	if banner_tween and banner_tween.is_running():
		banner_tween.kill()
	banner.text = message
	banner.modulate = tint
	banner.show()
	banner_tween = create_tween()
	banner_tween.tween_interval(0.72)
	banner_tween.tween_property(banner, "modulate:a", 0.0, 0.48)
	banner_tween.tween_callback(banner.hide)

func popup(message: String, color: Color, point: Vector3) -> void:
	var item := label(play_ui, message, Vector2.ZERO, 17, color, false, Vector2(200, 25))
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.add_theme_color_override("font_shadow_color", INK)
	item.add_theme_constant_override("shadow_offset_x", 1)
	item.add_theme_constant_override("shadow_offset_y", 2)
	floated.append({"label": item, "point": point, "time": 0.0})

func update_popups(delta: float, camera: Camera3D) -> void:
	for i in range(floated.size() - 1, -1, -1):
		var info := floated[i]
		var item: Label = info.label
		var point: Vector3 = info.point
		info.time += delta
		if info.time >= 0.95:
			item.queue_free()
			floated.remove_at(i)
			continue
		if camera.is_position_behind(point):
			item.hide()
			continue
		item.show()
		item.position = camera.unproject_position(point) - Vector2(100, info.time * 45.0)
		item.modulate.a = clampf((0.95 - info.time) * 3.5, 0.0, 1.0)

func update_minion_bars(enemies: Array[Node3D], camera: Camera3D) -> void:
	for enemy in enemies:
		if enemy.is_boss or enemy.dead or enemy.hp >= enemy.max_hp:
			if minion_bars.has(enemy):
				minion_bars[enemy].hide()
			continue
		if not minion_bars.has(enemy):
			minion_bars[enemy] = bar(play_ui, Vector2.ZERO, Vector2(44, 5), GOLD)
		var health: ProgressBar = minion_bars[enemy]
		var point := enemy.position + Vector3.UP * (2.3 if enemy.kind == "brute" else 1.97)
		health.visible = not camera.is_position_behind(point)
		health.position = camera.unproject_position(point) - Vector2(22.0, 0.0)
		health.max_value = enemy.max_hp
		health.value = enemy.hp

func clear_popups() -> void:
	for health: ProgressBar in minion_bars.values():
		health.queue_free()
	minion_bars.clear()
	for info in floated:
		info.label.queue_free()
	floated.clear()

func show_draft(options: Array[Dictionary], number: int) -> void:
	clear_overlay()
	shade_overlay(0.69)
	var frame := centered(Vector2(935, 370))
	var overline := label(frame, "ARENA %02d CLEARED" % number, Vector2(0, 0), 14, GOLD, false, Vector2(935, 25))
	overline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var heading := label(frame, "Temper your blade", Vector2(0, 28), 60, IVORY, true, Vector2(935, 80))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := label(frame, "Choose one blessing for this run.", Vector2(0, 114), 18, DIM, false, Vector2(935, 32))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var first: Button
	for i in range(options.size()):
		var option := options[i]
		var at := Vector2(0, 175) + Vector2(i * 317, 0)
		var card := action_button(frame, "", "", at, Vector2(300, 179))
		card.pressed.connect(func(): upgrade_selected.emit(i))
		label(card, "[ %d ]    %s" % [i + 1, option.group], Vector2(20, 17), 12, MINT)
		label(card, option.title, Vector2(20, 48), 31, IVORY, true)
		var detail := label(card, option.detail, Vector2(21, 107), 14, DIM, false, Vector2(254, 52))
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if i == 0:
			first = card
	first.grab_focus()

func show_continue(number: int, title: String) -> void:
	simple_dialog("ARENA %02d CLEARED" % number, title, "Recover up to 58 health. Flasks refilled.", "Enter Next Arena", "next", "Main Menu", "menu")

func show_end(won: bool, number: int, cuts: int, perfects: int) -> void:
	var detail := "%02d / 10 arenas cleared    ·    %d perfect parries    ·    %d core cuts" % [number, perfects, cuts]
	simple_dialog("THE CIRCUIT" if won else "THE VESSEL FELL", "Loop Broken" if won else "Run Ended", detail, "Begin New Run", "start", "Main Menu", "menu")

func show_pause() -> void:
	simple_dialog("THE OBSIDIAN CIRCUIT", "Paused", "Your current run is suspended.", "Resume", "resume", "Main Menu", "menu", "Controls", "controls")

func show_controls() -> void:
	clear_overlay()
	shade_overlay(0.85)
	var frame := centered(Vector2(610, 522))
	panel(frame, Vector2.ZERO, Vector2(610, 522), PANEL)
	label(frame, "FIELD GUIDE", Vector2(30, 21), 13, GOLD)
	label(frame, "Controls", Vector2(30, 43), 44, IVORY, true)
	var inputs := [
		["Move", "W A S D / Arrow keys"],
		["Aim", "Mouse or movement direction"],
		["Swing", "Left Mouse / J"],
		["Parry", "Right Mouse / K"],
		["Dodge", "Space"],
		["Core Cut", "Middle Mouse / R"],
		["Heal", "Q"],
		["Pause", "Esc"],
	]
	for i in range(inputs.size()):
		label(frame, inputs[i][0], Vector2(32, 115 + 33 * i), 16, IVORY)
		label(frame, inputs[i][1], Vector2(186, 115 + 33 * i), 16, DIM)
	label(frame, "Watch the blade flash. Parry as it reaches you, or dodge clear.", Vector2(32, 390), 15, GOLD)
	label(frame, "Plate Armour Knight and Black Knight by vinish.dev  ·  CC BY 4.0", Vector2(32, 420), 12, DIM)
	action_button(frame, "Back", "back", Vector2(32, 451), Vector2(180, 43), true)

func simple_dialog(kicker: String, title: String, detail: String, primary: String, action: String, secondary: String, secondary_action: String, extra: String = "", extra_action: String = "") -> void:
	clear_overlay()
	shade_overlay(0.73)
	var frame := centered(Vector2(680, 321))
	panel(frame, Vector2.ZERO, Vector2(680, 321), PANEL)
	label(frame, kicker, Vector2(35, 27), 14, GOLD)
	label(frame, title, Vector2(35, 51), 57, IVORY, true)
	label(frame, detail, Vector2(36, 143), 17, DIM)
	var main := action_button(frame, primary, action, Vector2(35, 222), Vector2(231, 51), true)
	action_button(frame, secondary, secondary_action, Vector2(282, 222), Vector2(160, 51))
	if not extra.is_empty():
		action_button(frame, extra, extra_action, Vector2(457, 222), Vector2(168, 51))
	main.grab_focus()

func clear_overlay() -> void:
	for child in overlay.get_children():
		overlay.remove_child(child)
		child.queue_free()

func shade_overlay(opacity: float, gradient: bool = false) -> void:
	var background := ColorRect.new()
	background.color = Color(0.018, 0.028, 0.036, opacity)
	overlay.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if gradient:
		var texture := GradientTexture2D.new()
		texture.fill_to = Vector2(0.76, 0.0)
		texture.gradient = Gradient.new()
		texture.gradient.colors = PackedColorArray([Color("#070d12"), Color("#070d1200")])
		var left := TextureRect.new()
		left.texture = texture
		left.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		left.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.add_child(left)
		left.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func centered(size_value: Vector2) -> Control:
	var item := Control.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(item)
	item.set_anchors_preset(Control.PRESET_CENTER, true)
	item.position -= size_value * 0.5
	item.size = size_value
	return item

func panel(parent: Control, at: Vector2, size_value: Vector2, tint: Color) -> Panel:
	var item := Panel.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)
	item.position = at
	item.size = size_value
	item.add_theme_stylebox_override("panel", style(tint, LINE))
	return item

func block(parent: Control, at: Vector2, size_value: Vector2, tint: Color) -> void:
	var item := ColorRect.new()
	item.color = tint
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)
	item.position = at
	item.size = size_value

func label(parent: Control, value: String, at: Vector2, points: int, tint: Color, serif: bool = false, size_value: Vector2 = Vector2.ZERO) -> Label:
	var item := Label.new()
	parent.add_child(item)
	item.position = at
	item.text = value
	item.add_theme_font_override("font", display_font if serif else body_font)
	item.add_theme_font_size_override("font_size", points)
	item.add_theme_color_override("font_color", tint)
	if size_value != Vector2.ZERO:
		item.size = size_value
	return item

func bar(parent: Control, at: Vector2, size_value: Vector2, tint: Color) -> ProgressBar:
	var item := ProgressBar.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.show_percentage = false
	item.step = 0
	item.add_theme_stylebox_override("background", style(INK, Color("#453b32")))
	item.add_theme_stylebox_override("fill", style(tint, tint))
	parent.add_child(item)
	item.position = at
	item.size = size_value
	return item

func action_button(parent: Control, title: String, action: String, at: Vector2, size_value: Vector2, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = title
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", body_font)
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", INK if primary else IVORY)
	button.add_theme_color_override("font_hover_color", INK if primary else IVORY)
	button.add_theme_color_override("font_pressed_color", INK if primary else IVORY)
	button.add_theme_color_override("font_focus_color", INK if primary else IVORY)
	button.add_theme_stylebox_override("normal", style(GOLD if primary else PANEL, LINE))
	button.add_theme_stylebox_override("hover", style(Color("#ffdba8") if primary else Color("#263034"), GOLD))
	button.add_theme_stylebox_override("pressed", style(Color("#dab27c") if primary else Color("#352d26"), GOLD))
	var focus := style(Color.TRANSPARENT, MINT)
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	parent.add_child(button)
	button.position = at
	button.size = size_value
	if not action.is_empty():
		button.pressed.connect(func(): command.emit(action))
	return button

func style(tint: Color, edge: Color) -> StyleBoxFlat:
	var item := StyleBoxFlat.new()
	item.bg_color = tint
	item.border_color = edge
	item.set_border_width_all(1)
	item.set_corner_radius_all(3)
	return item

