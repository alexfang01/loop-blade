extends RefCounted

const PATTERNS := {
	"warden": ["iron_cleave", "gate_thrust", "shield_bash", "forge_slam", "ember_wave"],
	"twin": ["crosscut", "backstep_cut", "mirror_thrust", "twin_flurry", "bell_rush"],
	"sentinel": ["vault_thrust", "frost_breath", "chain_sweep", "fault_line", "vault_drop"],
	"sovereign": ["crown_rend", "fire_breath", "royal_rush", "falling_star", "nova"],
}
const SOVEREIGN_PHASE_TWO := ["royal_rush", "falling_star", "crown_rend", "nova", "fire_breath"]

# Startup distance, windup, contact window, and recovery are in world metres and seconds.
const MOVES := {
	"iron_cleave": {"title": "Iron Cleave", "pose": "cleave", "reach": 2.35, "windup": 1.05, "active": 0.22, "recovery": 0.60, "parry": true, "damage": 1.06},
	"gate_thrust": {"title": "Gatekeeper's Thrust", "pose": "thrust", "reach": 3.00, "windup": 0.87, "active": 0.25, "recovery": 0.58, "parry": true, "damage": 1.0, "lunge": 5.0},
	"shield_bash": {"title": "Shield Bash", "pose": "bash", "shape": "shield", "reach": 1.95, "windup": 0.72, "active": 0.23, "recovery": 0.57, "parry": true, "damage": 0.90, "lunge": 4.0},
	"forge_slam": {"title": "Forge Slam", "pose": "slam", "reach": 2.35, "windup": 1.24, "active": 0.24, "recovery": 0.85, "parry": false, "damage": 1.24},
	"ember_wave": {"title": "Ember Wave", "pose": "slam", "shape": "wave", "effect": "ember_wave", "reach": 6.15, "windup": 1.14, "active": 0.68, "recovery": 0.76, "parry": false, "damage": 0.96, "range": 6.4, "width": 0.65},

	"crosscut": {"title": "Twin Crosscut", "pose": "slash", "reach": 2.25, "windup": 0.76, "active": 0.22, "recovery": 0.49, "parry": true, "damage": 1.0},
	"mirror_thrust": {"title": "Mirror Thrust", "pose": "thrust", "reach": 2.75, "windup": 0.81, "active": 0.23, "recovery": 0.51, "parry": true, "damage": 0.95, "lunge": 5.5},
	"backstep_cut": {"title": "Backstep Blades", "pose": "cleave", "shape": "fan", "effect": "ember_fan", "reach": 3.25, "windup": 1.06, "active": 0.60, "recovery": 0.68, "parry": false, "damage": 0.97, "range": 5.7, "width": 0.35},
	"twin_flurry": {"title": "Bell Flurry", "pose": "slash", "shape": "flurry", "reach": 2.3, "windup": 0.82, "active": 0.64, "recovery": 0.61, "parry": true, "damage": 0.81},
	"bell_rush": {"title": "Bell Rush", "pose": "rush", "reach": 4.5, "windup": 1.0, "active": 0.27, "recovery": 0.69, "parry": false, "damage": 1.18, "lunge": 7.0},

	"vault_thrust": {"title": "Vault Thrust", "pose": "thrust", "reach": 3.05, "windup": 0.87, "active": 0.24, "recovery": 0.56, "parry": true, "damage": 0.98, "lunge": 5.6},
	"chain_sweep": {"title": "Chain Sweep", "pose": "cleave", "reach": 2.55, "windup": 1.07, "active": 0.26, "recovery": 0.59, "parry": true, "damage": 1.03},
	"frost_breath": {"title": "Frost Breath", "pose": "breath", "shape": "cone", "effect": "frost_breath", "reach": 5.15, "windup": 1.15, "active": 0.72, "recovery": 0.81, "parry": false, "damage": 0.96, "range": 5.4, "angle": 35.0},
	"fault_line": {"title": "Fault Line", "pose": "slam", "shape": "line", "effect": "shock_line", "reach": 7.05, "windup": 1.18, "active": 0.59, "recovery": 0.67, "parry": false, "damage": 1.12, "range": 7.4, "width": 0.65},
	"vault_drop": {"title": "Vault Drop", "pose": "slam", "shape": "landing", "effect": "falling_star", "reach": 5.9, "windup": 1.30, "active": 0.37, "recovery": 0.91, "parry": false, "damage": 1.24, "range": 1.45},

	"crown_rend": {"title": "Crown Rend", "pose": "cleave", "reach": 2.6, "windup": 1.06, "active": 0.24, "recovery": 0.53, "parry": true, "damage": 1.05},
	"royal_rush": {"title": "Royal Rush", "pose": "rush", "reach": 4.5, "windup": 1.09, "active": 0.27, "recovery": 0.65, "parry": true, "damage": 1.07, "lunge": 7.5},
	"fire_breath": {"title": "Inferno Breath", "pose": "breath", "shape": "cone", "effect": "fire_breath", "reach": 5.9, "windup": 1.18, "active": 0.89, "recovery": 0.83, "parry": false, "damage": 1.12, "range": 6.3, "angle": 29.0},
	"falling_star": {"title": "Falling Star", "pose": "summon", "shape": "meteor", "effect": "falling_star", "reach": 7.8, "windup": 1.48, "active": 0.48, "recovery": 0.77, "parry": false, "damage": 1.24, "range": 1.45},
	"nova": {"title": "Crown Nova", "pose": "summon", "shape": "burst", "effect": "nova", "reach": 3.7, "windup": 1.13, "active": 0.55, "recovery": 0.80, "parry": false, "damage": 1.14, "range": 3.85},
}
