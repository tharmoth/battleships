## F3: how fast the game is drawing, in the corner: frames a second, the last second's
## mean and worst frame, draw calls, and what's in the world. It counts whether shown or
## not, so a Report (F8, or the pause menu) carries the numbers from the player's own
## machine: every frame of the flight in a histogram, the slowest frames with where the
## ship was and what was on screen, and a sample every few seconds (a timeline).
class_name PerfMeter
extends Label

## The last frames kept for the report (about ten seconds).
const KEEP := 600
## The slowest frames of the flight kept, each with where the game stood.
const WORST_KEPT := 25
## The histogram: a bucket a millisecond, the last holding every frame past it.
const HIST_MS := 250
## Seconds between timeline samples, and how many are kept (an hour's worth).
const SAMPLE_EVERY := 5.0
const SAMPLES_KEPT := 720

## Where the game stands ({} when not flying: those frames aren't counted).
var context_source: Callable = Callable()

var _last_us := 0
var _recent: Array = []
var _next := 0
var frames := 0
var over_20 := 0
var over_33 := 0
var over_50 := 0
var over_100 := 0
var hist := PackedInt32Array()
var worst: Array = []
var timeline: Array = []
var _sample_t := 0.0
var _sample_ms: Array = []
var _sample_dc: Array = []
var _shown_t := 0.0
var _sec_ms: Array = []


func _ready() -> void:
	hist.resize(HIST_MS + 1)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(330, 34)
	add_theme_font_size_override("font_size", 13)
	add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	add_theme_constant_override("outline_size", 3)
	hide()


func toggle() -> void:
	visible = not visible


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_us > 0:
		_count((now - _last_us) / 1000.0, delta)
	_last_us = now


func _count(ms: float, delta: float) -> void:
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var row := [snappedf(ms, 0.01), dc]
	if _recent.size() < KEEP:
		_recent.append(row)
	else:
		_recent[_next] = row
	_next = (_next + 1) % KEEP
	_sec_ms.append(ms)
	_shown_t += delta
	if visible and _shown_t >= 0.5:
		_refresh(dc)
	if _shown_t >= 0.5:
		_shown_t = 0.0
		_sec_ms.clear()
	var ctx: Dictionary = context_source.call() if context_source.is_valid() else {}
	if ctx.is_empty():
		return
	frames += 1
	hist[mini(int(ms), HIST_MS)] += 1
	over_20 += 1 if ms > 20.0 else 0
	over_33 += 1 if ms > 33.0 else 0
	over_50 += 1 if ms > 50.0 else 0
	over_100 += 1 if ms > 100.0 else 0
	if worst.size() < WORST_KEPT or ms > float(worst[-1].ms):
		var w := ctx.duplicate()
		w["ms"] = snappedf(ms, 0.01)
		w["draw_calls"] = dc
		worst.append(w)
		worst.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.ms) > float(b.ms))
		if worst.size() > WORST_KEPT:
			worst.resize(WORST_KEPT)
	_sample_ms.append(ms)
	_sample_dc.append(dc)
	_sample_t += delta
	if _sample_t >= SAMPLE_EVERY:
		var smp := ctx.duplicate()
		var total := 0.0
		var top := 0.0
		for m in _sample_ms:
			total += m
			top = maxf(top, m)
		var dct := 0
		for d in _sample_dc:
			dct += d
		smp["mean_ms"] = snappedf(total / _sample_ms.size(), 0.01)
		smp["max_ms"] = snappedf(top, 0.01)
		smp["draw_calls"] = int(dct / _sample_dc.size())
		timeline.append(smp)
		if timeline.size() > SAMPLES_KEPT:
			timeline.pop_front()
		_sample_t = 0.0
		_sample_ms.clear()
		_sample_dc.clear()


func _refresh(dc: int) -> void:
	var total := 0.0
	var top := 0.0
	for m in _sec_ms:
		total += m
		top = maxf(top, m)
	var mean := total / maxf(1.0, _sec_ms.size())
	var ctx: Dictionary = context_source.call() if context_source.is_valid() else {}
	text = "%d fps   frame %.1f ms (worst %.1f)   draw calls %d" % [Engine.get_frames_per_second(), mean, top, dc]
	if not ctx.is_empty():
		text += "\nships %d  cells %d  shots %d  rocks %d  zoom %.2f" % [ctx.ships, ctx.cells, ctx.shots, ctx.rocks, ctx.zoom]
	text += "\nslow frames this flight: %d over 33 ms, %d over 50 ms (of %d)   F8: report" % [over_33, over_50, frames]


## A centile of the counted frames, in ms (from the histogram).
func centile(p: float) -> float:
	if frames == 0:
		return 0.0
	var want := int(ceil(frames * p))
	var seen := 0
	for i in hist.size():
		seen += hist[i]
		if seen >= want:
			return float(i)
	return float(HIST_MS)


## Everything a report carries about speed.
func snapshot() -> Dictionary:
	var recent: Array = []
	for i in _recent.size():
		recent.append(_recent[(_next + i) % _recent.size()] if _recent.size() == KEEP else _recent[i])
	var h := {}
	for i in hist.size():
		if hist[i] > 0:
			h[str(i)] = hist[i]
	var info := {
		"frames": frames, "over_20ms": over_20, "over_33ms": over_33, "over_50ms": over_50, "over_100ms": over_100,
		"p50": centile(0.5), "p90": centile(0.9), "p99": centile(0.99), "hist_ms": h,
		"worst": worst, "timeline": timeline, "recent_ms_drawcalls": recent,
		"fps_now": Engine.get_frames_per_second(),
		"os": OS.get_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"gpu": RenderingServer.get_video_adapter_name(), "gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"window": [get_viewport_rect().size.x, get_viewport_rect().size.y],
		"screen_scale": DisplayServer.screen_get_scale(), "processors": OS.get_processor_count(),
	}
	if OS.has_feature("web"):
		info["browser"] = str(JavaScriptBridge.eval("navigator.userAgent", true))
		info["device_pixel_ratio"] = float(JavaScriptBridge.eval("window.devicePixelRatio", true))
	return info
