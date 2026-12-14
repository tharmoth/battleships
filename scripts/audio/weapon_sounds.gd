## Weapon, impact and salvage sounds, synthesised in layers at start-up (no files).
## Each sound is built like a foley recording: a sharp transient, a body, a ring or
## rush, and a tail, each with its own filter and envelope.
class_name WeaponSounds
extends RefCounted

const RATE := 32000


## A state-variable filter (the trapezoidal form, stable at any setting): low, band
## and high outputs from one input sample.
class Svf:
	var low := 0.0
	var band := 0.0
	var high := 0.0
	var _ic1 := 0.0
	var _ic2 := 0.0

	func step(x: float, freq: float, q: float) -> void:
		var g := tan(PI * clampf(freq, 10.0, RATE * 0.45) / RATE)
		var k := 1.0 / q
		var a1 := 1.0 / (1.0 + g * (g + k))
		var a2 := g * a1
		var a3 := g * a2
		var v3 := x - _ic2
		var v1 := a1 * _ic1 + a2 * v3
		var v2 := _ic2 + a2 * _ic1 + a3 * v3
		_ic1 = 2.0 * v1 - _ic1
		_ic2 = 2.0 * v2 - _ic2
		low = v2
		band = v1
		high = x - k * v1 - v2


var _seed := 0x2545F
## Sparse random impulses (debris, shrapnel): how loud the current one still is.
var _imp := 0.0
var _imp_amp := 0.0


## A crackle of separate little impacts, `rate` of them a second on average.
func _impulses(rate: float, decay_s: float) -> float:
	if (_noise() + 1.0) * 0.5 < rate / RATE:
		_imp = 1.0
		_imp_amp = 0.35 + 0.65 * (_noise() + 1.0) * 0.5
	_imp *= exp(-1.0 / (decay_s * RATE))
	return _imp * _imp_amp


func _noise() -> float:
	_seed = (_seed * 1103515245 + 12345) & 0x7FFFFFFF
	return float(_seed) / float(0x3FFFFFFF) - 1.0


## Attack-then-exponential-decay envelope: ramps up over `atk` seconds, then falls
## at rate k (per second).
static func env(t: float, atk: float, k: float) -> float:
	if t < atk:
		return t / atk
	return exp(-k * (t - atk))


## Soft clipping, for weight without harsh distortion.
static func sat(x: float, drive: float) -> float:
	return tanh(x * drive) / tanh(drive)


static func wav(buf: PackedFloat32Array, peak := 0.92) -> AudioStreamWAV:
	var top := 0.0001
	for v in buf:
		top = maxf(top, absf(v))
	var g := peak / top
	var n := buf.size()
	# A short fade at the very end so nothing stops on a step.
	var fade := mini(n, 160)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := buf[i] * g
		if i >= n - fade:
			v *= float(n - i) / float(fade)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w


static func _buf(length: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(length * RATE))
	return b


## Inharmonic partials of struck metal: [freq, amp, decay] each.
static func ring(t: float, partials: Array) -> float:
	var v := 0.0
	for p in partials:
		v += sin(TAU * float(p[0]) * t) * float(p[1]) * exp(-float(p[2]) * t)
	return v


## Autocannon / mass driver: a hard click, a falling thump, the bolt cycling
## (band of noise), the barrel ringing, and a short rumble.
func cannon() -> AudioStreamWAV:
	var b := _buf(0.42)
	var bolt := Svf.new()
	var tail := Svf.new()
	var hp := Svf.new()
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		hp.step(n, 3500.0, 0.7)
		var click := hp.high * env(t, 0.0003, 900.0) * 0.9
		var f := 48.0 + 120.0 * exp(-t * 38.0)
		ph += TAU * f / RATE
		var thump := sin(ph) * env(t, 0.002, 16.0) * 1.1
		bolt.step(n, 1300.0, 5.0)
		var chunk := bolt.band * env(t, 0.001, 45.0) * 1.6
		var metal := ring(t, [[1870.0, 0.16, 22.0], [2730.0, 0.1, 28.0], [4110.0, 0.06, 35.0], [612.0, 0.12, 14.0]]) * env(t, 0.001, 0.0)
		tail.step(n, 380.0, 0.8)
		var rumble := tail.low * env(t, 0.004, 9.0) * 2.4
		b[i] = sat(click + thump + chunk + metal + rumble, 1.6)
	return wav(b)


## Railgun: the capacitor dump cracks, an electric zap falls away (FM), the slug's
## shove thumps the deck, and the air in the barrel hisses out.
func rail() -> AudioStreamWAV:
	var b := _buf(1.1)
	var hiss := Svf.new()
	var sub := 0.0
	var car := 0.0
	var mod := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		var crack := n * env(t, 0.0002, 260.0) * 1.2
		var fc := 160.0 + 2400.0 * exp(-t * 14.0)
		mod += TAU * fc * 1.414 / RATE
		car += TAU * fc / RATE + sin(mod) * 5.0 * exp(-t * 9.0) * TAU * fc / RATE * 0.25
		var zap := sin(car) * env(t, 0.001, 7.5) * 0.55
		sub += TAU * (48.0 + 70.0 * exp(-t * 12.0)) / RATE
		var thump := sin(sub) * env(t, 0.003, 7.0) * 0.6
		hiss.step(n, 5200.0, 0.6)
		var air := hiss.high * env(t, 0.01, 3.2) * 0.22
		# A stutter of sparks as the rails discharge.
		var spit := n * _impulses(160.0 * exp(-t * 14.0), 0.002) * 0.3
		b[i] = sat(crack + zap + thump + air + spit, 1.8)
	return wav(b)


## Laser: a buzzing FM tone that sags in pitch, over a sizzle.
func laser() -> AudioStreamWAV:
	var b := _buf(0.32)
	var siz := Svf.new()
	var car := 0.0
	var mod := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		var fc := 520.0 - 160.0 * t
		mod += TAU * fc * 0.5 / RATE
		car += TAU * fc / RATE * (1.0 + sin(mod) * 2.2)
		var buzz := sin(car) * env(t, 0.004, 8.0) * 0.5
		siz.step(n, 6000.0, 0.7)
		var sizzle := siz.high * env(t, 0.002, 11.0) * 0.35 * (0.6 + 0.4 * sin(TAU * 73.0 * t))
		b[i] = sat(buzz + sizzle, 1.4)
	return wav(b, 0.8)


## Rocket: a tube pop, then the motor lights and roars up as it pulls away.
func rocket(length: float, low: float) -> AudioStreamWAV:
	var b := _buf(length)
	var pop := Svf.new()
	var rush := Svf.new()
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		pop.step(n, 700.0, 1.2)
		ph += TAU * (70.0 + 80.0 * exp(-t * 60.0)) / RATE
		var tube := (pop.low * 2.0 + sin(ph) * 0.8) * env(t, 0.001, 40.0)
		var k := clampf((t - 0.05) / (length - 0.05), 0.0, 1.0)
		rush.step(n, low + low * 2.5 * k, 1.6)
		var swell := sin(PI * k) * (0.4 + 0.6 * (1.0 - k)) if t > 0.05 else 0.0
		var roar := (rush.band * 1.4 + rush.low * 0.6) * swell
		b[i] = sat(tube + roar, 1.5)
	return wav(b)


## Flak: a crunching bang with shrapnel ticking off into the dark.
func flak() -> AudioStreamWAV:
	var b := _buf(0.38)
	var body := Svf.new()
	var ticks := Svf.new()
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		body.step(n, 900.0, 0.9)
		ph += TAU * (60.0 + 90.0 * exp(-t * 30.0)) / RATE
		var bang := (body.low * 2.2 + sin(ph) * 0.7) * env(t, 0.0015, 18.0)
		ticks.step(n, 3200.0, 3.0)
		var shards := ticks.band * _impulses(110.0 * exp(-t * 7.0), 0.003) * 0.7
		b[i] = sat(bang + shards, 2.2)
	return wav(b)


## Ion bolt: a wobbling plasma tone with crackle.
func ion() -> AudioStreamWAV:
	var b := _buf(0.4)
	var crk := Svf.new()
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		ph += TAU * (240.0 + 90.0 * sin(TAU * 26.0 * t) + 200.0 * exp(-t * 20.0)) / RATE
		var tone := (sin(ph) + 0.35 * sin(ph * 2.01)) * env(t, 0.006, 7.0) * 0.6
		crk.step(n, 2400.0, 2.0)
		var crackle := crk.band * (1.0 if _noise() > 0.55 else 0.15) * env(t, 0.003, 9.0) * 0.9
		b[i] = sat(tone + crackle, 1.5)
	return wav(b, 0.85)


## A round striking plating: a clank with a short inharmonic ring.
func hit_kinetic() -> AudioStreamWAV:
	var b := _buf(0.2)
	var lp := Svf.new()
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		lp.step(n, 2500.0, 0.8)
		var knock := lp.low * env(t, 0.0005, 70.0) * 1.6
		var metal := ring(t, [[930.0, 0.35, 30.0], [1460.0, 0.25, 38.0], [2380.0, 0.15, 45.0], [3310.0, 0.08, 55.0]])
		b[i] = sat(knock + metal * env(t, 0.0008, 0.0), 1.4)
	return wav(b)


## A slug or shell punching through: a heavier crunch, the hull groaning.
func hit_heavy() -> AudioStreamWAV:
	var b := _buf(0.45)
	var lp := Svf.new()
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		lp.step(n, 1200.0, 0.8)
		ph += TAU * (85.0 + 40.0 * exp(-t * 25.0)) / RATE
		var crunch := lp.low * env(t, 0.001, 24.0) * 2.0 + sin(ph) * env(t, 0.002, 12.0) * 0.8
		var metal := ring(t, [[410.0, 0.3, 9.0], [655.0, 0.2, 12.0], [1210.0, 0.12, 18.0]])
		b[i] = sat(crunch + metal * env(t, 0.002, 0.0), 1.8)
	return wav(b)


## A beam or bolt burning into the hull: a hiss and spit.
func hit_burn() -> AudioStreamWAV:
	var b := _buf(0.22)
	var hp := Svf.new()
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		hp.step(n, 4200.0, 0.9)
		var spit := hp.high * env(t, 0.002, 14.0) * (0.5 + 0.5 * (1.0 if _noise() > 0.2 else 0.0))
		b[i] = spit
	return wav(b, 0.7)


## An explosion: a punch, a rolling rumble, and debris rattling away.
func boom(length: float, deep: float) -> AudioStreamWAV:
	var b := _buf(length)
	var lp := Svf.new()
	var lp2 := Svf.new()
	var deb := Svf.new()
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		lp.step(n, 260.0 / deep, 0.7)
		lp2.step(n, 1600.0, 0.8)
		ph += TAU * (30.0 + 70.0 * exp(-t * 7.0)) / deep / RATE
		var punch := lp2.low * env(t, 0.001, 30.0) * 1.4
		var rumble := lp.low * env(t, 0.01, 3.2 / length) * 4.0 + sin(ph) * env(t, 0.004, 4.0 / length) * 0.9
		deb.step(n, 2200.0, 2.5)
		var debris := deb.band * _impulses(110.0 * exp(-t * 3.0 / length), 0.004) * 0.4 * minf(t * 20.0, 1.0)
		b[i] = sat(punch + rumble + debris, 2.0)
	return wav(b)


## Something solid sliding home into the intake: a deep thunk through the deck.
func thunk() -> AudioStreamWAV:
	var b := _buf(0.3)
	var lp := Svf.new()
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		lp.step(n, 600.0, 0.9)
		ph += TAU * (70.0 + 60.0 * exp(-t * 40.0)) / RATE
		var body := sin(ph) * env(t, 0.002, 18.0) + lp.low * env(t, 0.001, 50.0) * 1.5
		var tick := ring(t, [[1320.0, 0.12, 40.0], [2090.0, 0.06, 50.0]])
		b[i] = sat(body + tick, 1.5)
	return wav(b, 0.85)


## A part tearing free of a hulk: a sharp metallic snap and a groan.
func snap() -> AudioStreamWAV:
	var b := _buf(0.6)
	var lp := Svf.new()
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		lp.step(n, 3000.0, 1.0)
		var crack := lp.low * env(t, 0.0004, 60.0) * 1.5
		ph += TAU * (140.0 - 50.0 * t) / RATE
		var groan := (sin(ph) + 0.4 * sin(ph * 2.7)) * env(t, 0.03, 5.0) * 0.4
		var metal := ring(t, [[780.0, 0.25, 10.0], [1190.0, 0.18, 13.0], [1975.0, 0.1, 18.0]])
		b[i] = sat(crack + groan + metal, 1.4)
	return wav(b)


## The cutting torch: a fierce one-second hiss with crackle, padded to loop cleanly.
func torch_loop() -> AudioStreamWAV:
	var n := RATE
	var pad := 64
	var raw := PackedFloat32Array()
	var fade := RATE / 8
	raw.resize(n + fade)
	var hp := Svf.new()
	var bp := Svf.new()
	for i in n + fade:
		var x := _noise()
		hp.step(x, 3000.0, 0.7)
		bp.step(x, 1100.0, 3.0)
		var t := float(i) / RATE
		var pops := bp.band * (1.0 if _noise() > 0.86 else 0.2) * 1.4
		raw[i] = hp.high * (0.75 + 0.25 * sin(TAU * 11.0 * t)) * 0.6 + pops
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var v := raw[i]
		if i < fade:
			var k := float(i) / float(fade)
			v = raw[i] * sqrt(k) + raw[n + i] * sqrt(1.0 - k)
		buf[i] = v
	var top := 0.0001
	for v in buf:
		top = maxf(top, absf(v))
	var data := PackedByteArray()
	data.resize((n + pad) * 2)
	for i in n + pad:
		data.encode_s16(i * 2, int(clampf(buf[i % n] / top * 0.8, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w
