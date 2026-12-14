## Sound effects synthesised at start-up (no audio files), played from simulation events.
class_name Sfx
extends Node

const RATE := 22050
const VOICES := 20

var sounds: Dictionary = {}
var players: Array[AudioStreamPlayer] = []
var last_play: Dictionary = {}
var muted := false
var next := 0


func _ready() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	sounds["cannon"] = _make(0.12, func(t, i): return _noise(i) * 0.35 * _env(t, 0.12, 30.0) + sin(TAU * (220.0 - 900.0 * t) * t) * 0.5 * _env(t, 0.12, 25.0))
	sounds["flak"] = _make(0.18, func(t, i): return _noise(i) * 0.6 * _env(t, 0.18, 20.0))
	sounds["laser"] = _make(0.25, func(t, i): return _sq(TAU * (1400.0 - 4200.0 * t) * t) * 0.22 * _env(t, 0.25, 9.0))
	sounds["rail"] = _make(0.35, func(t, i): return (sin(TAU * (90.0 + 60.0 * t) * t) * 0.6 + _noise(i) * 0.25) * _env(t, 0.35, 10.0) + _sq(TAU * (2600.0 - 5000.0 * t) * t) * 0.08 * _env(t, 0.1, 40.0))
	sounds["missile"] = _make(0.4, func(t, i): return _noise(i) * 0.3 * sin(PI * t / 0.4) + sin(TAU * (300.0 + 300.0 * t) * t) * 0.15 * _env(t, 0.4, 5.0))
	sounds["station"] = _make(0.1, func(t, i): return sin(TAU * (660.0 - 1500.0 * t) * t) * 0.35 * _env(t, 0.1, 30.0))
	sounds["hit"] = _make(0.06, func(t, i): return _noise(i) * 0.4 * _env(t, 0.06, 60.0))
	sounds["shield"] = _make(0.15, func(t, i): return sin(TAU * 900.0 * t) * 0.25 * _env(t, 0.15, 25.0))
	sounds["boom"] = _make(0.6, func(t, i): return _lp_noise(i, 0.25) * 1.2 * _env(t, 0.6, 6.0))
	sounds["bigboom"] = _make(1.4, func(t, i): return (_lp_noise(i, 0.12) * 1.6 + sin(TAU * 45.0 * t) * 0.4) * _env(t, 1.4, 2.6))
	sounds["pickup"] = _make(0.09, func(t, i): return sin(TAU * (900.0 + 3000.0 * t) * t) * 0.25 * _env(t, 0.09, 20.0))
	sounds["blueprint"] = _make(0.7, func(t, i): return sin(TAU * [523.0, 659.0, 784.0, 1046.0][mini(3, int(t / 0.12))] * t) * 0.3 * _env(t, 0.7, 3.0))
	sounds["dock"] = _make(0.6, func(t, i): return (sin(TAU * 440.0 * t) + sin(TAU * 660.0 * t) * 0.6) * 0.25 * _env(t, 0.6, 4.0))
	sounds["launch"] = _make(0.7, func(t, i): return _noise(i) * 0.25 * sin(PI * t / 0.7) + sin(TAU * (120.0 + 200.0 * t) * t) * 0.3 * _env(t, 0.7, 3.0))
	sounds["alarm"] = _make(0.8, func(t, i): return _sq(TAU * (440.0 if fmod(t, 0.2) < 0.1 else 330.0) * t) * 0.15 * _env(t, 0.8, 1.5))
	sounds["radio"] = _make(0.16, func(t, i): return _noise(i) * 0.18 * _env(t, 0.16, 18.0) + (sin(TAU * 1250.0 * t) * 0.14 if t > 0.1 else 0.0))
	_make_engine()
	_make_tractor()
	# A hull-on-hull clang: a dull thud with a short metallic ring.
	sounds["clang"] = _make(0.45, func(t, i): return (_lp_noise(i, 0.3) * 0.7 * _env(t, 0.45, 30.0) + sin(TAU * 170.0 * t) * 0.35 * _env(t, 0.45, 9.0) + sin(TAU * 433.0 * t) * 0.15 * _env(t, 0.45, 12.0)))
	sounds["denied"] = _make(0.25, func(t, i): return _sq(TAU * 140.0 * t) * 0.2 * _env(t, 0.25, 6.0))
	# The full weapon and impact sounds take a while to synthesise: build one a frame
	# (the quick placeholders above stand in for the first moments).
	_synth = WeaponSounds.new()
	var ws := _synth
	_to_build = [
		["cannon", ws.cannon], ["rail", ws.rail], ["laser", ws.laser], ["flak", ws.flak],
		["rocket", ws.rocket.bind(0.6, 380.0)], ["missile", ws.rocket.bind(0.95, 240.0)], ["ion", ws.ion],
		["hit", ws.hit_kinetic], ["hit_heavy", ws.hit_heavy], ["hit_burn", ws.hit_burn],
		["boom", ws.boom.bind(0.8, 1.0)], ["bigboom", ws.boom.bind(1.8, 1.7)],
		["pickup", ws.thunk], ["snap", ws.snap], ["torch", ws.torch_loop],
	]


var _to_build: Array = []
## Kept alive until every sound is built (the queued callables only point at it).
var _synth: WeaponSounds


func _process(_delta: float) -> void:
	if _to_build.is_empty():
		_synth = null
		set_process(false)
		return
	var job: Array = _to_build.pop_front()
	var w: AudioStreamWAV = (job[1] as Callable).call()
	if job[0] == "torch":
		torch_player = AudioStreamPlayer.new()
		torch_player.stream = w
		torch_player.volume_db = -80.0
		add_child(torch_player)
	else:
		sounds[job[0]] = w


## The cutting torch's hiss while it bites, mixed by torch().
var torch_player: AudioStreamPlayer
var torch_level := 0.0


## Sets the torch: 0 off, 1 cutting; in between it sputters.
func torch(level: float, delta: float) -> void:
	if torch_player == null:
		return
	if muted:
		level = 0.0
	torch_level = move_toward(torch_level, clampf(level, 0.0, 1.0), delta * 8.0)
	if torch_level < 0.02:
		if torch_player.playing:
			torch_player.stop()
		return
	if not torch_player.playing:
		torch_player.play()
	torch_player.volume_db = linear_to_db(torch_level * 0.22)
	torch_player.pitch_scale = 0.8 + torch_level * 0.25


## A looping low rumble for the local ship's drive, mixed by engine().
var engine_player: AudioStreamPlayer
var engine_level := 0.0


func _make_engine() -> void:
	var n := RATE
	var fade := RATE / 10
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	_lp = 0.0
	var lp2 := 0.0
	for i in n + fade:
		lp2 += (_lp_noise(i, 0.08) - lp2) * 0.2
		raw[i] = lp2
	var looped := PackedFloat32Array()
	looped.resize(n)
	for i in n:
		var v := raw[i]
		if i < fade:
			# Cross-fade the tail into the head so the loop has no seam. Equal power:
			# the two stretches of noise are unrelated, so a straight fade would dip.
			var k := float(i) / float(fade)
			v = raw[i] * sqrt(k) + raw[n + i] * sqrt(1.0 - k)
		looped[i] = v
	# The resampler reads a few samples past the loop's end: give it the loop's own
	# start there, not silence, or each pass clicks.
	var pad := 64
	var data := PackedByteArray()
	data.resize((n + pad) * 2)
	for i in n + pad:
		data.encode_s16(i * 2, int(clampf(looped[i % n], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	engine_player = AudioStreamPlayer.new()
	engine_player.stream = w
	engine_player.volume_db = -80.0
	add_child(engine_player)


## The intake tractor's hum: two low tones and a slow throb, whole cycles in one second
## so the loop meets itself.
var tractor_player: AudioStreamPlayer
var tractor_level := 0.0


func _make_tractor() -> void:
	var n := RATE
	var pad := 64
	var data := PackedByteArray()
	data.resize((n + pad) * 2)
	for i in n + pad:
		var t := float(i % n) / RATE
		var v := (sin(TAU * 98.0 * t) * 0.5 + sin(TAU * 147.0 * t) * 0.3 + sin(TAU * 392.0 * t) * 0.08) * (0.75 + 0.25 * sin(TAU * 6.0 * t))
		data.encode_s16(i * 2, int(clampf(v * 0.6, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	tractor_player = AudioStreamPlayer.new()
	tractor_player.stream = w
	tractor_player.volume_db = -80.0
	add_child(tractor_player)


## Sets the tractor hum: 0 for silence, 1 with a chunk or two in the beam.
func tractor(level: float, delta: float) -> void:
	if tractor_player == null:
		return
	if muted:
		level = 0.0
	tractor_level = move_toward(tractor_level, clampf(level, 0.0, 1.0), delta * 3.0)
	if tractor_level < 0.02:
		if tractor_player.playing:
			tractor_player.stop()
		return
	if not tractor_player.playing:
		tractor_player.play()
	tractor_player.volume_db = linear_to_db(tractor_level * 0.16)
	tractor_player.pitch_scale = 0.9 + tractor_level * 0.15


## Sets the drive rumble: 0 for silence, 1 for full burn, a little more on boost.
func engine(level: float, delta: float) -> void:
	if engine_player == null:
		return
	if muted:
		level = 0.0
	engine_level = move_toward(engine_level, level, delta * 4.0)
	if engine_level < 0.02:
		if engine_player.playing:
			engine_player.stop()
		return
	if not engine_player.playing:
		engine_player.play()
	engine_player.volume_db = linear_to_db(engine_level * 0.3)
	engine_player.pitch_scale = 0.8 + engine_level * 0.35


func _env(t: float, length: float, k: float) -> float:
	return exp(-k * t) * clampf((length - t) * 30.0, 0.0, 1.0) * clampf(t * 600.0, 0.0, 1.0)


func _sq(x: float) -> float:
	return 1.0 if sin(x) >= 0.0 else -1.0


var _seed := 12345


func _noise(_i: int) -> float:
	_seed = (_seed * 1103515245 + 12345) & 0x7FFFFFFF
	return float(_seed) / float(0x3FFFFFFF) - 1.0


var _lp := 0.0


func _lp_noise(i: int, k: float) -> float:
	_lp += (_noise(i) - _lp) * k
	return _lp * 2.0


func _make(length: float, f: Callable) -> AudioStreamWAV:
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	_lp = 0.0
	for i in n:
		var v: float = f.call(float(i) / RATE, i)
		var s := int(clampf(v, -1.0, 1.0) * 32000.0)
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func play(name: String, volume_db := 0.0, pitch := 1.0, min_gap := 0.04) -> void:
	if muted or not sounds.has(name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(last_play.get(name, -1.0)) < min_gap:
		return
	last_play[name] = now
	var p := players[next]
	next = (next + 1) % VOICES
	p.stream = sounds[name]
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.play()


## Plays the sound for a simulation event, quieter the farther it is from the camera.
func on_event(e: Dictionary, listener: Vector2, my: SimShip) -> void:
	var p: Vector2 = e.get("pos", e.get("from", listener))
	var d := (p - listener).length()
	if d > 1600.0:
		return
	var vol := -18.0 * clampf(d / 1600.0, 0.0, 1.0) - 4.0
	var mine: bool = my != null and (e.get("ship", -2) == my.id or e.get("other", -2) == my.id)
	match e.t:
		"fire":
			match e.kind:
				"cannon":
					play("cannon", vol - (7.0 if not mine else 4.0), 1.0, 0.05)
				"flak":
					play("flak", vol - 5.0, 1.0, 0.05)
				"missile":
					play("missile", vol - 5.0, 1.0, 0.08)
				"rocket":
					play("rocket", vol - 6.0, 1.0, 0.06)
				"rail":
					play("rail", vol - (1.0 if mine else 3.0), 1.0, 0.08)
				"ion":
					play("ion", vol - 6.0, 1.0, 0.06)
				"station":
					play("station", vol - 6.0, 1.0, 0.1)
		"laser":
			play("laser", vol - 6.0, 1.0, 0.06)
		"hit":
			var hk := str(e.get("kind", ""))
			if hk == "rail" or hk == "missile" or hk == "rocket" or hk == "ram":
				play("hit_heavy", vol - 6.0, 1.0, 0.06)
			elif hk == "laser" or hk == "ion":
				play("hit_burn", vol - 10.0, 1.0, 0.05)
			else:
				play("hit", vol - 11.0, 1.0, 0.04)
		"shield":
			play("shield", vol - 6.0, 1.0, 0.08)
		"explode":
			var size: float = e.get("size", 1.0)
			if size >= 2.0:
				play("bigboom", vol - 1.0, 1.0, 0.15)
			else:
				play("boom", vol - 7.0, 1.35 - minf(size, 1.0) * 0.35, 0.05)
		"pickup":
			# A thunk through the deck, deeper for something heavier; ice rings a little higher.
			var heft := clampf(1.5 - float(e.get("mass", 0.3)) * 0.5, 0.55, 1.5) * (1.25 if e.has("fuel") else 1.0)
			play("pickup", -16.0 if e.get("player", -1) == (my.owner if my != null else -2) else vol - 10.0, heft, 0.03)
		"stolen":
			play("pickup", vol - 12.0, 1.1, 0.05)
		"cut_free":
			play("snap", vol - 4.0, 1.0, 0.1)
		"bump":
			play("clang", vol - (0.0 if mine else 4.0), 0.9, 0.15)
		"clang":
			var hard := clampf(float(e.get("speed", 60.0)) / 300.0, 0.0, 1.0)
			play("clang", vol - 10.0 + 8.0 * hard - (0.0 if mine else 4.0), 1.7 - 0.5 * hard, 0.08)
		"blueprint":
			play("blueprint", -2.0, 1.0, 0.5)
		"dock":
			play("dock", -4.0)
		"launch":
			play("launch", -4.0)
		"drone":
			play("launch", vol - 8.0, 1.9, 0.2)
		"boss":
			play("alarm", -2.0, 1.0, 2.0)
		"died":
			play("bigboom", 0.0, 0.7, 0.5)
		"launch_failed":
			play("denied", -6.0)
		"victory":
			play("blueprint", 0.0, 0.8, 1.0)
