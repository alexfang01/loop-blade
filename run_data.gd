extends RefCounted

const STAGES := [
	["The First Seal", ["guard"], "WASD to move  ·  Mouse or J to strike  ·  Right Mouse or K to parry at impact"],
	["Ash Patrol", ["guard", "skirmisher"], "Space to dodge clear  ·  Q to heal  ·  Watch each windup"],
	["The Iron Gate", ["warden"], "Perfect parry, then press R or Middle Mouse to cut the exposed core."],
	["Sunken Court", ["brute", "guard"], "Dodge attacks marked DODGE. Parry the other attacks at impact."],
	["Glass March", ["skirmisher", "guard", "skirmisher"], "Make space before healing. Stamina recovers between actions."],
	["The Split Bell", ["twin"], "Watch for fast follow-up attacks and save stamina for a dodge."],
	["Hollow Watch", ["brute", "skirmisher", "guard"], "Keep moving and protect your recovery time."],
	["Last Procession", ["brute", "guard", "brute", "skirmisher"], "Thin the crowd before committing to a full combo."],
	["The Red Vault", ["sentinel"], "Step close after a Perfect Parry to sever the exposed core."],
	["Heart of the Loop", ["sovereign"], "Read the windups again when the Sovereign enters its second phase."],
]
const ENEMIES := {
	"guard": ["Seal Guard", 54.0, 16.0, 2.7, Color("#f0a06f")],
	"skirmisher": ["Ash Runner", 41.0, 14.0, 3.6, Color("#efd18a")],
	"brute": ["Hollow Maul", 82.0, 24.0, 2.3, Color("#ea8799")],
	"warden": ["Iron Warden", 214.0, 22.0, 2.5, Color("#f6af69")],
	"twin": ["Split Bell", 324.0, 28.0, 3.1, Color("#bca5ff")],
	"sentinel": ["Vault Sentinel", 460.0, 34.0, 2.8, Color("#ff957c")],
	"sovereign": ["Loop Sovereign", 690.0, 38.0, 3.05, Color("#ff7d8e")],
}
const BLESSINGS := [
	{"id": "health", "group": "VITALITY", "title": "Iron Heart", "detail": "+24 max health. Restore 24 health."},
	{"id": "stamina", "group": "ENDURANCE", "title": "Deep Breath", "detail": "+22 max stamina."},
	{"id": "attack", "group": "POWER", "title": "Honed Edge", "detail": "+6 damage on every swing and core cut."},
	{"id": "regen", "group": "ENDURANCE", "title": "Second Wind", "detail": "+8 stamina recovered per second."},
	{"id": "parry", "group": "GUARD", "title": "Still Hand", "detail": "+45 ms to the Good Parry window."},
	{"id": "mend", "group": "RECOVERY", "title": "Blood Resin", "detail": "Restore 42 health and gain one flask charge."},
	{"id": "flask", "group": "RECOVERY", "title": "Amber Flask", "detail": "+1 flask capacity and +8 healing per flask."},
]

static func is_boss(stage: int) -> bool:
	return stage % 3 == 0 or stage == 10

static func enemy(kind: String, stage: int) -> Dictionary:
	var base: Array = ENEMIES[kind]
	var scale_factor := 1.0 if is_boss(stage) else 1.0 + float(stage - 1) * 0.062
	return {"kind": kind, "title": base[0], "hp": base[1] * scale_factor, "power": base[2] * scale_factor, "speed": base[3], "color": base[4]}

static func draft(rng: RandomNumberGenerator, health_fraction: float, parry_window: float, flasks: int, max_flasks: int) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for blessing: Dictionary in BLESSINGS:
		if blessing.id == "parry" and parry_window >= 0.40:
			continue
		if blessing.id == "mend" and health_fraction >= 0.99 and flasks >= max_flasks:
			continue
		pool.append(blessing)
	var choices: Array[Dictionary] = []
	if health_fraction < 0.50:
		var survival: Dictionary = BLESSINGS[0] if rng.randi_range(0, 1) == 0 else BLESSINGS[5]
		choices.append(survival)
		pool.erase(survival)
	while choices.size() < 3:
		var index := rng.randi_range(0, pool.size() - 1)
		choices.append(pool.pop_at(index))
	return choices

static func apply(id: String, player: Node3D) -> void:
	match id:
		"health":
			player.max_hp += 24.0
			player.hp += 24.0
		"stamina":
			player.max_stamina += 22.0
		"attack":
			player.attack += 6.0
		"regen":
			player.regen += 8.0
		"parry":
			player.parry_window += 0.045
		"mend":
			player.hp = minf(player.max_hp, player.hp + 42.0)
			player.flasks = mini(player.max_flasks, player.flasks + 1)
		"flask":
			player.max_flasks += 1
			player.flasks += 1
			player.flask_heal += 8.0

