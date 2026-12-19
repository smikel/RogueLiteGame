extends Node
## Original short PCM cues for meaningful combat feedback; no external audio assets.
const SAMPLE_RATE := 22050
const VOICE_LIMIT := 3
const CUE_GAIN_DB := -7.0
const PRIORITY := {"guard": 1, "hit": 2, "parry": 3, "reflect": 3, "win": 4, "loss": 4, "whiff": 1, "steel": 3, "thump": 3}

var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			for voice in _voices:
				voice.stop()

var _clips: Dictionary = {}
var _last_ms: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _slots: Array[String] = []
var _serials: Array[int] = []
var _sequence := 0


func _ready() -> void:
	# Tonal success cues are higher and more open; blocked/hit are short and low.
	_clips["guard"] = _make_clip([[0.0, 0.13, 265.0, 187.0, 0.16, 0.23, 0.13]])
	_clips["hit"] = _make_clip([[0.0, 0.17, 145.0, 49.0, 0.29, 0.25, 0.23], [0.0, 0.078, 470.0, 168.0, 0.09, 0.17, 0.28]])
	_clips["parry"] = _make_clip([
		[0.0, 0.24, 744.0, 636.0, 0.18, 0.35, 0.02],
		[0.024, 0.19, 1130.0, 1030.0, 0.075, 0.15, 0.0],
	])
	_clips["reflect"] = _make_clip([
		[0.0, 0.21, 392.0, 990.0, 0.18, 0.23, 0.11],
		[0.10, 0.20, 987.77, 1174.66, 0.095, 0.12, 0.0],
	])
	_clips["whiff"] = _make_clip([[0.0, 0.14, 510.0, 148.0, 0.058, 0.18, 0.82]])
	_clips["steel"] = _make_clip([
		[0.0, 0.20, 1150.0, 690.0, 0.17, 0.50, 0.09],
		[0.0, 0.11, 220.0, 93.0, 0.12, 0.21, 0.22],
	])
	_clips["thump"] = _make_clip([
		[0.0, 0.17, 137.0, 47.0, 0.29, 0.28, 0.21],
		[0.0, 0.075, 475.0, 165.0, 0.09, 0.17, 0.28],
	])
	_clips["win"] = _make_clip([
		[0.0, 0.23, 392.0, 392.0, 0.15, 0.13, 0.0],
		[0.12, 0.23, 493.88, 493.88, 0.15, 0.11, 0.0],
		[0.24, 0.41, 587.33, 587.33, 0.17, 0.11, 0.0],
		[0.27, 0.40, 783.99, 783.99, 0.08, 0.09, 0.0],
	])
	_clips["loss"] = _make_clip([
		[0.0, 0.19, 349.23, 329.63, 0.13, 0.12, 0.0],
		[0.13, 0.23, 261.63, 246.94, 0.15, 0.11, 0.0],
		[0.28, 0.34, 196.0, 185.0, 0.17, 0.06, 0.0],
	])
	for index in VOICE_LIMIT:
		var voice := AudioStreamPlayer.new()
		voice.name = "Cue%d" % index
		voice.volume_db = CUE_GAIN_DB
		add_child(voice)
		_voices.append(voice)
		_slots.append("")
		_serials.append(0)


func play_cue(cue: String) -> void:
	## Safe to wire directly to the player's gameplay feedback signal.
	if not enabled or _voices.is_empty():
		return
	var key := _cue_key(cue)
	if key.is_empty():
		return
	var now := Time.get_ticks_msec()
	var debounce := 120 if key in ["guard", "hit"] else 180
	if now - int(_last_ms.get(key, -1000)) < debounce:
		return
	var slot := _choose_voice(key)
	if slot < 0:
		return
	_last_ms[key] = now
	_sequence += 1
	_slots[slot] = key
	_serials[slot] = _sequence
	var voice := _voices[slot]
	voice.stop()
	voice.stream = _clips[key] as AudioStreamWAV
	voice.play()


func _cue_key(cue: String) -> String:
	var label := cue.strip_edges().to_upper()
	if label.begins_with("HIT") or label == "MELEE HIT":
		return "hit"
	match label:
		"MELEE MISS":
			return "whiff"
		"HEAVY CONTACT", "PUSH CONTACT":
			return "thump"
		"BLADE CONTACT":
			return "steel"
		"GUARD", "GUARDED", "BLOCK", "BLOCKED", "MELEE BLOCK":
			return "guard"
		"PARRY", "PARRIED", "MELEE PARRY":
			return "parry"
		"BOLT RETURNED", "REFLECTED":
			return "reflect"
		"WON", "ROOM CLEARED", "VICTORY":
			return "win"
		"LOST", "DEFEAT", "RUN ENDED":
			return "loss"
	return ""


func _exit_tree() -> void:
	for voice in _voices:
		if is_instance_valid(voice):
			voice.stop()
			voice.stream = null


func _choose_voice(key: String) -> int:
	var slot := -1
	var least_priority := int(PRIORITY[key]) + 1
	for index in _voices.size():
		if not _voices[index].playing:
			return index
		var current_priority := int(PRIORITY[_slots[index]])
		if current_priority < least_priority or (
			current_priority == least_priority and slot >= 0 and _serials[index] < _serials[slot]
		):
			least_priority = current_priority
			slot = index
	return slot


func _make_clip(notes: Array) -> AudioStreamWAV:
	# Note format: start, length, start/end Hz, gain, harmonics, filtered texture.
	var duration := 0.0
	for note: Array in notes:
		duration = maxf(duration, float(note[0]) + float(note[1]))
	var mix := PackedFloat32Array()
	mix.resize(ceili(duration * SAMPLE_RATE))
	for note: Array in notes:
		var start := roundi(float(note[0]) * SAMPLE_RATE)
		var count := mini(roundi(float(note[1]) * SAMPLE_RATE), mix.size() - start)
		var phase := 0.0
		var gain := float(note[4])
		var harmonics := float(note[5])
		var grit := float(note[6])
		for index in count:
			var time := float(index) / SAMPLE_RATE
			var fraction := float(index) / float(count)
			phase += TAU * lerpf(float(note[2]), float(note[3]), fraction) / SAMPLE_RATE
			var envelope := minf(1.0, time / 0.011) * pow(1.0 - fraction, 1.7)
			var tone := sin(phase) + harmonics * (
				0.7 * sin(phase * 2.01) + 0.3 * sin(phase * 3.03)
			)
			var texture := 0.5 * (sin(phase * 5.71) + sin(phase * 7.13)) * (1.0 - fraction)
			mix[start + index] += gain * envelope * (tone + grit * texture)
	var bytes := PackedByteArray()
	bytes.resize(mix.size() * 2)
	for index in mix.size():
		bytes.encode_s16(index * 2, roundi(clampf(mix[index], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.mix_rate = SAMPLE_RATE
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.data = bytes
	return stream
