extends RefCounted
var max_stamina := 100.0
var stamina := 100.0
var max_magic := 100.0
var magic := 100.0
var _stamina_delay := 0.0
var _magic_delay := 0.0

func spend_stamina(amount: float) -> bool:
	if amount < 0.0 or stamina + 0.0001 < amount:
		return false
	stamina = maxf(0.0, stamina - amount)
	_stamina_delay = 0.20
	return true

func spend_magic(amount: float) -> bool:
	if amount < 0.0 or magic + 0.0001 < amount:
		return false
	magic = maxf(0.0, magic - amount)
	_magic_delay = 0.75
	return true

func tick(delta: float, can_recover_stamina: bool = true) -> void:
	_stamina_delay = maxf(0.0, _stamina_delay - delta)
	_magic_delay = maxf(0.0, _magic_delay - delta)
	if can_recover_stamina and _stamina_delay <= 0.0:
		stamina = minf(max_stamina, stamina + 34.0 * delta)
	if _magic_delay <= 0.0:
		magic = minf(max_magic, magic + 4.0 * delta)

func restore(stamina_amount: float, magic_amount: float) -> void:
	set_totals(stamina + stamina_amount, magic + magic_amount)

func set_totals(stamina_value: float, magic_value: float) -> void:
	stamina = clampf(stamina_value, 0.0, max_stamina)
	magic = clampf(magic_value, 0.0, max_magic)
