## Procedural music: a calm ambient loop and a combat layer synced to it. Both are
## synthesised a little each frame (so start-up never stalls, even on the web), then
## loop forever. `intensity` (0..1) fades the combat layer in and out.
class_name Music
extends Node

const RATE := 16000
const BPM := 64.0
const BEAT := 60.0 / BPM
## Four chords, two bars each.
const BARS := 8
## Darker than it used to be: minor and suspended voicings over low roots.
const CHORDS := [
	[38, 45, 50, 53, 64],  # Dm(add9)
	[34, 46, 50, 53, 57],  # Bbmaj7
	[43, 50, 53, 58],      # Gm
	[45, 52, 55, 57, 62],  # A7sus4
]
const TABLE_SIZE := 1024
## Milliseconds of synthesis per frame.
const BUDGET_US := 3500

var intensity: float = 0.0
## 0..1: how deep in the black the captain is. Fades in a low drone and wind.
var depth: float = 0.0
var _depth_level := 0.0
var _wind := 0.0
var muted := false:
	set(v):
		muted = v
		_apply_volume()
var volume_db := -9.0

var _len: int
var _table := PackedFloat32Array()
var _rng := SimRng.new(2024)
## Each track: {buf, notes, note, off, done, player}
var _tracks: Array = []
var _level := 0.0


func _ready() -> void:
	_len = int(BARS * 4 * BEAT * RATE)
	_table.resize(TABLE_SIZE + 1)
	for i in TABLE_SIZE + 1:
		_table[i] = sin(TAU * float(i) / TABLE_SIZE)
	_tracks.append(_new_track(_calm_notes()))
	_tracks.append(_new_track(_combat_notes()))
	_tracks.append(_new_track(_deep_notes()))


func _new_track(notes: Array) -> Dictionary:
	var buf := PackedFloat32Array()
	buf.resize(_len)
	var p := AudioStreamPlayer.new()
	add_child(p)
	return {"buf": buf, "notes": notes, "note": 0, "off": 0, "conv": -1, "bytes": PackedByteArray(), "player": p, "ready": false}


func _process(delta: float) -> void:
	var pt := Probe.t()
	_process_body(delta)
	Probe.add("proc.music", pt)


func _process_body(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	for tr in _tracks:
		if tr.ready:
			continue
		while Time.get_ticks_usec() - t0 < BUDGET_US and not tr.ready:
			_work(tr)
		break
	# The calm loop starts as soon as it exists; the combat layer joins on its beat.
	var calm: AudioStreamPlayer = _tracks[0].player
	if _tracks[0].ready and not calm.playing:
		calm.play()
	for k in range(1, _tracks.size()):
		if _tracks[k].ready and calm.playing and not _tracks[k].player.playing:
			_tracks[k].player.play(calm.get_playback_position())
	_level = lerpf(_level, clampf(intensity, 0.0, 1.0), minf(1.0, delta * 0.8))
	_depth_level = lerpf(_depth_level, clampf(depth, 0.0, 1.0), minf(1.0, delta * 0.25))
	_apply_volume()


func _apply_volume() -> void:
	if _tracks.size() < 3:
		return
	var calm: AudioStreamPlayer = _tracks[0].player
	var combat: AudioStreamPlayer = _tracks[1].player
	var deep: AudioStreamPlayer = _tracks[2].player
	deep.volume_db = -80.0 if muted else volume_db + linear_to_db(maxf(_depth_level * 0.9, 0.0001))
	calm.volume_db = -80.0 if muted else volume_db - 3.0 * _level - 4.0 * _depth_level
	combat.volume_db = -80.0 if muted else volume_db + linear_to_db(maxf(_level, 0.0001))


const LOOP_PAD := 64


## Renders one slice of the next note, or converts a slice of the finished buffer.
func _work(tr: Dictionary) -> void:
	var notes: Array = tr.notes
	if tr.note < notes.size():
		var n: Array = notes[tr.note]
		var count: int = n[2]
		var stop := mini(count, tr.off + 2000)
		_render(tr.buf, n, tr.off, stop)
		tr.off = stop
		if stop >= count:
			tr.note += 1
			tr.off = 0
		return
	# Past the loop's end the resampler reads a few more samples: give it the loop's own
	# start there (LOOP_PAD), not silence, so the seam doesn't click.
	if tr.conv < 0:
		tr.bytes.resize((_len + LOOP_PAD) * 2)
		tr.conv = 0
	var stop2 := mini(_len + LOOP_PAD, tr.conv + 8000)
	var buf: PackedFloat32Array = tr.buf
	var bytes: PackedByteArray = tr.bytes
	for i in range(tr.conv, stop2):
		bytes.encode_s16(i * 2, int(clampf(buf[i % _len], -1.0, 1.0) * 30000.0))
	tr.conv = stop2
	if stop2 >= _len + LOOP_PAD:
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = RATE
		w.stereo = false
		w.data = bytes
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = _len
		tr.player.stream = w
		tr.ready = true
		tr.buf = PackedFloat32Array()


# ---------------------------------------------------------------- the score

## A note: [kind, start sample, length in samples, freq, amp]
func _note(kind: String, beat: float, secs: float, freq: float, amp: float) -> Array:
	return [kind, int(beat * BEAT * RATE), int(secs * RATE), freq, amp]


## A bass note an octave under the root, but never so low small speakers lose it.
static func _low(root: int) -> int:
	return root - 12 if root - 12 >= 31 else root


static func _hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


func _calm_notes() -> Array:
	var out: Array = []
	var seg := 8.0  # beats per chord
	for ci in CHORDS.size():
		var chord: Array = CHORDS[ci]
		var start := ci * seg
		var dur := seg * BEAT + 2.0
		out.append(_note("bass", start, dur, _hz(_low(chord[0])), 0.12))
		for m in chord:
			out.append(_note("pad", start, dur, _hz(m) * 0.9975, 0.035))
			out.append(_note("pad", start, dur, _hz(m) * 1.0025, 0.035))
		# A sparse arpeggio an octave up, with echoes.
		for k in 16:
			if _rng.chance(0.45):
				continue
			var m2: int = chord[_rng.range_i(0, chord.size() - 1)] + 12
			var b := start + k * 0.5
			out.append(_note("pluck", b, 1.6, _hz(m2), 0.07))
			out.append(_note("pluck", b + 0.75, 1.6, _hz(m2), 0.028))
			out.append(_note("pluck", b + 1.5, 1.6, _hz(m2), 0.011))
	return out


func _combat_notes() -> Array:
	var out: Array = []
	var seg := 8.0
	for ci in CHORDS.size():
		var chord: Array = CHORDS[ci]
		var start := ci * seg
		for k in int(seg * 2):
			var b := start + k * 0.5
			var root: int = _low(chord[0])
			out.append(_note("pulse", b, 0.3, _hz(root + (12 if k % 4 == 3 else 0)), 0.16))
			if k % 2 == 0:
				out.append(_note("kick", b, 0.35, 0.0, 0.55))
			else:
				out.append(_note("hat", b, 0.06, 0.0, 0.09))
			if k % 4 == 2:
				out.append(_note("snare", b, 0.25, 0.0, 0.22))
			if k % 8 == 7:
				out.append(_note("hat", b + 0.25, 0.06, 0.0, 0.06))
	return out


## Deep space: an open fifth far down, slowly beating, and a wash of wind.
func _deep_notes() -> Array:
	var out: Array = []
	var seg := 8.0
	for ci in CHORDS.size():
		var chord: Array = CHORDS[ci]
		var start := ci * seg
		var dur := seg * BEAT + 2.5
		var root := _low(chord[0])
		out.append(_note("drone", start, dur, _hz(root), 0.09))
		out.append(_note("drone", start, dur, _hz(root + 7) * 1.003, 0.05))
		out.append(_note("wind", start, dur, 0.0, 0.05))
	return out


func _sine(phase: float) -> float:
	var x := fposmod(phase, 1.0) * TABLE_SIZE
	var i := int(x)
	return lerpf(_table[i], _table[i + 1], x - float(i))


var _noise_state := 99991


func _noise() -> float:
	_noise_state = (_noise_state * 1103515245 + 12345) & 0x7FFFFFFF
	return float(_noise_state) / float(0x3FFFFFFF) - 1.0


func _render(buf: PackedFloat32Array, n: Array, from: int, to: int) -> void:
	var kind: String = n[0]
	var start: int = n[1]
	var count: int = n[2]
	var f: float = n[3]
	var amp: float = n[4]
	var secs := float(count) / RATE
	for i in range(from, to):
		var t := float(i) / RATE
		var v := 0.0
		match kind:
			"pad":
				var env := minf(1.0, t / 1.8) * minf(1.0, (secs - t) / 2.0)
				v = (_sine(f * t) + 0.25 * _sine(2.0 * f * t + 0.3 * _sine(0.2 * t))) * env
			"bass":
				var env2 := minf(1.0, t / 1.0) * minf(1.0, (secs - t) / 2.0)
				v = _sine(f * t) * env2
			"pluck":
				v = (_sine(f * t) * exp(-3.5 * t) + 0.3 * _sine(2.0 * f * t) * exp(-7.0 * t)) * minf(1.0, t * 150.0)
			"pulse":
				var e := exp(-7.0 * t) * minf(1.0, t * 300.0) * minf(1.0, (secs - t) * 100.0)
				v = (_sine(f * t) + 0.5 * _sine(2.0 * f * t) + 0.3 * _sine(3.0 * f * t)) * e
			"kick":
				v = _sine((50.0 * t + 2.4 * (1.0 - exp(-30.0 * t)))) * exp(-7.0 * t) * minf(1.0, (secs - t) * 100.0)
			"hat":
				v = _noise() * exp(-60.0 * t)
			"drone":
				var env3 := minf(1.0, t / 3.0) * minf(1.0, (secs - t) / 2.5)
				v = (_sine(f * t) + 0.35 * _sine(2.0 * f * t + 0.5 * _sine(0.07 * t)) + 0.2 * _sine(3.0 * f * t)) * env3
			"wind":
				_wind += (_noise() - _wind) * 0.02
				var env4 := minf(1.0, t / 3.0) * minf(1.0, (secs - t) / 2.5)
				v = _wind * 4.0 * (0.6 + 0.4 * _sine(0.11 * t)) * env4
			"snare":
				v = (_noise() * 0.8 * exp(-18.0 * t) + _sine(185.0 * t) * 0.5 * exp(-25.0 * t)) * minf(1.0, (secs - t) * 100.0)
		var at := (start + i) % _len
		buf[at] += v * amp
