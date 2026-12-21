extends RefCounted
## One pick per replay. Effects are additive seconds or multiplicative factors;
## all consumers can use the returned keys even with no selection.

const GRAVITY_WELL: StringName = &"gravity_well"
const MIRROR_EDGE: StringName = &"mirror_edge"
const PHASE_STEP: StringName = &"phase_step"

const _IDS: Array[StringName] = [GRAVITY_WELL, MIRROR_EDGE, PHASE_STEP]
const _NEUTRAL := {
	"push_cooldown_factor": 1.0,
	"push_impulse_factor": 1.0,
	"parry_window_bonus": 0.0,
	"reflected_damage_factor": 1.0,
	"reflected_chain_damage": 0,
	"dodge_cooldown_factor": 1.0,
	"dodge_evade_bonus": 0.0,
}
const _OVERRIDES := {
	GRAVITY_WELL: {"push_cooldown_factor": 0.60, "push_impulse_factor": 1.50},
	MIRROR_EDGE: {"parry_window_bonus": 0.07, "reflected_damage_factor": 1.60, "reflected_chain_damage": 12},
	PHASE_STEP: {"dodge_cooldown_factor": 0.70, "dodge_evade_bonus": 0.06},
}

static func has(id: StringName) -> bool:
	return id in _OVERRIDES


static func effects(id: StringName) -> Dictionary:
	var result := _NEUTRAL.duplicate()
	if has(id):
		result.merge(_OVERRIDES[id], true)
	return result


static func choices() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in _IDS:
		var mods := effects(id)
		match id:
			GRAVITY_WELL:
				result.append({
					"id": id,
					"title": "Gravity Well",
					"description": "Push cooldown −%d%%. Enemies are knocked back with %d%% more force." % [
						_percent(1.0 - float(mods["push_cooldown_factor"])),
						_percent(float(mods["push_impulse_factor"]) - 1.0),
					],
				})
			MIRROR_EDGE:
				result.append({
					"id": id,
					"title": "Mirror Edge",
					"description": "+%d ms parry window. Returned bolts hit %d%% harder and arc to one nearby foe." % [
						_millis(float(mods["parry_window_bonus"])),
						_percent(float(mods["reflected_damage_factor"]) - 1.0),
					],
				})
			PHASE_STEP:
				result.append({
					"id": id,
					"title": "Phase Step",
					"description": "Roll cooldown −%d%%. Each roll protects you for %d ms longer." % [
						_percent(1.0 - float(mods["dodge_cooldown_factor"])),
						_millis(float(mods["dodge_evade_bonus"])),
					],
				})
	return result


static func _percent(value: float) -> int:
	return roundi(value * 100.0)


static func _millis(seconds: float) -> int:
	return roundi(seconds * 1000.0)

