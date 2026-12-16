extends Node
## Original two-part score and short cues. Synthesis runs once, with no
## per-frame mixing in GDScript. All playback goes through the Master bus.

const RATE := 16000
var enabled := true
var _selected := "off"
var _music := AudioStreamPlayer.new()
var _cues := {}
var _songs := {}
var _thread := Thread.new()
var _composer := Composer.new()
var _fade: Tween


func _ready() -> void:
	add_child(_music)
	for id in ["move", "ok", "hit", "heal", "win", "catch"]:
		var effect := AudioStreamPlayer.new()
		effect.stream = _wav(_composer.effect(id), false)
		effect.volume_db = -3.0
		add_child(effect)
		_cues[id] = effect
	# The worker handles raw samples only. Audio resources stay on the main thread.
	if _thread.start(_composer.score, Thread.PRIORITY_LOW) != OK:
		_finish(_composer.score())


func _process(_delta: float) -> void:
	if _thread.is_started() and not _thread.is_alive():
		_finish(_thread.wait_to_finish())


func _exit_tree() -> void:
	if _fade:
		_fade.kill()
	_music.stop()
	for player in _cues.values():
		player.stop()
	if _thread.is_started():
		_thread.wait_to_finish()


func _finish(data: Dictionary) -> void:
	for id in data:
		_songs[id] = _wav(data[id], true)
	_composer = null
	set_process(false)
	_play_theme()


func _wav(pcm: PackedByteArray, loop: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = pcm
	if loop:
		wav.loop_begin = 0
		wav.loop_end = pcm.size() >> 1
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return wav


func theme(id: String) -> void:
	if _selected == id:
		return
	_selected = id
	_play_theme()


func _play_theme() -> void:
	if not is_inside_tree() or _songs.is_empty():
		return
	if _fade:
		_fade.kill()
	if not _music.playing and (not enabled or not _songs.has(_selected)):
		return
	_fade = create_tween()
	if _music.playing:
		_fade.tween_property(_music, "volume_db", -42.0, 0.14)
		_fade.tween_callback(_music.stop)
	if enabled and _songs.has(_selected):
		_fade.tween_callback(_start_song)
		_fade.tween_property(_music, "volume_db", -6.0, 0.3)


func _start_song() -> void:
	_music.volume_db = -34.0
	_music.stream = _songs[_selected]
	_music.play()


func cue(id: String) -> void:
	if enabled and _cues.has(id):
		_cues[id].play()


func toggle() -> bool:
	enabled = not enabled
	if not enabled:
		for effect in _cues.values():
			effect.stop()
	_play_theme()
	return enabled


class Composer:
	# Each bar has eight eighth notes. Positive notes are MIDI pitches,
	# zero is a rest, and a negative entry extends the preceding pitch.
	# The left hand is a bass note plus three chord tones.
	const SHORE := [
		[43, 59, 62, 69, 71, -1, 74, 76, 79, -1, 76, 74],
		[42, 57, 62, 66, 69, -1, -1, 66, 69, -1, 74, 0],
		[40, 55, 59, 62, 71, -1, 74, 76, 78, 76, 74, 71],
		[36, 55, 59, 64, 67, -1, -1, 0, 64, 67, 69, 71],
		[45, 60, 64, 67, 72, -1, 71, 69, 64, -1, 67, 69],
		[38, 57, 60, 66, 74, -1, 72, 71, 69, -1, 66, 0],
		[43, 55, 59, 62, 67, -1, 71, 74, 76, -1, 74, 71],
		[38, 57, 60, 66, 69, -1, -1, 0, 0, 66, 69, 74],
		[36, 55, 59, 64, 76, -1, -1, 79, 83, -1, 79, 76],
		[47, 55, 59, 62, 74, -1, 71, 69, 67, -1, 69, 71],
		[45, 60, 64, 67, 72, -1, 76, 79, 81, -1, 79, 76],
		[43, 59, 62, 67, 74, -1, -1, 71, 74, -1, -1, 0],
		[36, 55, 60, 64, 76, 74, 72, 71, 67, -1, 64, 67],
		[38, 57, 60, 66, 69, -1, 72, 74, 78, -1, 76, 74],
		[43, 55, 59, 64, 71, -1, 69, 67, 67, -1, -1, 0],
		[38, 57, 62, 66, 0, 0, 62, 66, 69, -1, 74, 69],
	]
	const DUEL := [
		[40, 55, 59, 64, 76, -1, 71, 74, 76, 0, 79, 78],
		[36, 55, 60, 64, 76, -1, 72, 71, 67, 0, 71, 72],
		[38, 57, 62, 66, 74, -1, 69, 72, 74, 0, 78, 76],
		[35, 54, 59, 63, 75, -1, 71, 66, 63, 66, 71, 75],
		[40, 55, 59, 64, 76, -1, 79, 83, 81, -1, 79, 78],
		[36, 55, 60, 64, 79, 76, 72, 76, 79, 0, 76, 72],
		[45, 57, 60, 64, 69, -1, 72, 76, 81, 79, 78, 76],
		[35, 54, 59, 63, 75, -1, -1, 0, 71, 75, 78, 83],
		[36, 55, 60, 64, 84, -1, 83, 79, 76, -1, 79, 83],
		[38, 57, 62, 66, 81, -1, 78, 74, 69, 74, 78, 81],
		[40, 55, 59, 64, 83, -1, 79, 76, 71, -1, 74, 76],
		[43, 55, 59, 62, 79, -1, -1, 0, 74, 71, 67, 71],
		[45, 57, 60, 64, 72, 76, 81, 79, 76, -1, 72, 69],
		[36, 55, 60, 64, 67, -1, 72, 76, 79, -1, 76, 72],
		[35, 54, 59, 64, 71, -1, 76, 78, 83, -1, 78, 76],
		[35, 54, 59, 63, 75, -1, -1, 71, 0, 66, 71, 75],
	]
	var cache := {}
	var samples := PackedFloat32Array()
	var noise := RandomNumberGenerator.new()

	func score() -> Dictionary:
		var result := {"field": _song(SHORE, 109, false)}
		result["battle"] = _song(DUEL, 158, true)
		return result

	func effect(id: String) -> PackedByteArray:
		var melody: Array = {
			"move": [81], "ok": [76, 83], "heal": [67, 71, 74, 79, 83],
			"catch": [74, 78, 81, 86], "win": [67, 71, 74, 79, 0, 76, 79, 83],
			"hit": [1],
		}[id]
		var step := 0.045 if id in ["move", "ok"] else 0.095
		var length := 0.07 if id == "move" else (0.13 if id == "ok" else 0.32)
		samples.resize(0)
		samples.resize(int((melody.size() * step + length) * RATE))
		for i in melody.size():
			if melody[i]:
				_note(i * step, melody[i], length, 0.2 if id == "move" else 0.36, "hit" if id == "hit" else "bell")
		return _pcm()

	func _song(bars: Array, tempo: float, battle: bool) -> PackedByteArray:
		var beat := 30.0 / tempo
		samples.resize(0)
		samples.resize(roundi(8 * bars.size() * beat * RATE))
		for bar in bars.size():
			var row: Array = bars[bar]
			for i in 8:
				var start := (bar * 8 + i) * beat
				if not battle and i % 2:
					start += beat * 0.11
				var pitch: int = row[4 + i]
				if pitch > 0:
					var duration := 1
					while i + duration < 8 and row[4 + i + duration] < 0:
						duration += 1
					var span := beat * (duration + 0.32)
					_note(start, pitch, span, 0.24, "lead" if battle else "bell")
					_note(start + 3 * beat, pitch, span, 0.044, "lead" if battle else "bell")
				if battle or i in [0, 4]:
					var bass: int = row[0]
					if battle and i in [2, 6, 7]:
						bass += 12
					_note(start, bass, beat * (0.91 if battle else 2.65), 0.23, "bass")
				if battle:
					_note(start, row[1 + i % 3], beat * 0.82, 0.11, "pluck")
					if i in [0, 3, 4]:
						_note(start, 0, 0.145, 0.29, "kick")
					if i in [2, 6]:
						_note(start, 0, 0.114, 0.13, "snare")
				elif i in [1, 3, 6]:
					for j in 3:
						_note(start + 0.009 * j, row[j + 1], 0.48, 0.093, "pluck")
				if i % 2 or battle:
					_note(start, 0, 0.064, 0.039 if battle else 0.022, "hat")
		return _pcm()

	func _note(time: float, pitch: int, duration: float, gain: float, voice: String) -> void:
		var n := int(RATE * duration)
		var key := "%s:%d:%d" % [voice, pitch, n]
		if not cache.has(key):
			cache[key] = _synth(pitch, n, voice)
		var sound: PackedFloat32Array = cache[key]
		var offset := roundi(time * RATE)
		var size := samples.size()
		for i in n:
			samples[(offset + i) % size] += gain * sound[i]

	func _synth(pitch: int, n: int, voice: String) -> PackedFloat32Array:
		var result := PackedFloat32Array()
		result.resize(n)
		noise.seed = 7589
		var hz := 440.0 * pow(2.0, (pitch - 69.0) / 12.0)
		for i in n:
			var t := float(i) / RATE
			var p := TAU * hz * t
			var attack := minf(1.0, t * 220.0)
			var release := minf(1.0, float(n - i - 1) / (RATE * 0.045))
			var wave := 0.0
			match voice:
				"bass":
					wave = (sin(p) + 0.28 * sin(2 * p)) * exp(-3.2 * t)
				"bell":
					wave = (sin(p) + 0.3 * sin(2 * p) * exp(-12 * t) + 0.11 * sin(3 * p)) * exp(-5 * t)
				"pluck":
					wave = (sin(p) + 0.35 * sin(2 * p) + 0.17 * sin(3 * p)) * exp(-7.8 * t)
				"lead":
					wave = (sin(p) + 0.26 * sin(3 * p) + 0.16 * sin(5 * p)) * exp(-2.5 * t)
				"kick":
					wave = sin(330 * t + 14 * (1 - exp(-60 * t))) * exp(-19 * t)
				"snare", "hat", "hit":
					wave = noise.randf_range(-1.0, 1.0)
					if voice == "hit":
						wave = wave * 0.55 + sin(540 * t + 27 * (1 - exp(-45 * t)))
					elif voice == "snare":
						wave += sin(1140 * t) * 0.4
					wave *= exp((-19 if voice == "hit" else -36) * t)
			result[i] = wave * attack * release
		return result

	func _pcm() -> PackedByteArray:
		var pcm := PackedByteArray()
		pcm.resize(samples.size() * 2)
		for i in samples.size():
			pcm.encode_s16(i * 2, clampi(roundi(samples[i] * 27400.0), -32767, 32767))
		return pcm
