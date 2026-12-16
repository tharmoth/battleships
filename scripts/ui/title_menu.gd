## Title screen and pause menu.
class_name TitleMenu
extends Control

signal continue_pressed
signal new_game_pressed
signal resume_pressed
signal quit_to_title
signal controls_toggled
signal online_pressed
signal sound_toggled
signal difficulty_toggled
signal help_pressed
signal shake_toggled
signal records_pressed
## "Report lag": the game writes (or, on the web, downloads) a report to send.
signal report_pressed
signal arena_pressed
signal daily_pressed
signal abandon_pressed

var buttons: VBoxContainer
var title: Label
var subtitle: Label
var footer: Label
var card: PanelContainer
var showcase_scale := 0.75
var t := 0.0
var showcase: Dictionary = {}
var paused_mode := false
var online := false
## Paused in an Arena run (nothing to save, no campaign records).
var arena := false
var has_save := false
## "New campaign" was pressed once over a save: the next press really starts over.
var confirm_new := false
## A daily challenge result to copy from the pause menu, or "".
var share_text := ""
var new_button: Button
## Today's daily challenge button text.
var daily_label := "Daily challenge"
var controls_label := "Controls: ΔV"
var sound_label := "Sound: music and effects"
var difficulty_label := "Difficulty: Normal"
var shake_label := "Screen shake: On"
## A line about the saved campaign, shown under the buttons.
var summary := ""


var spacer: Control
## The pause menu offers "Abandon ship" (the ship has lost every engine).
var can_abandon := false
## Short screens (phones held sideways): smaller title, no showcase gap.
var compact := false


func _fit() -> void:
	if spacer == null or size.y <= 0.0:
		return
	var c := size.y < 680.0
	if c != compact:
		compact = c
		spacer.custom_minimum_size.y = 0.0 if compact else 100.0
		title.add_theme_font_size_override("font_size", 40 if compact else 64)
		for b in buttons.get_children():
			if b is Button and b.custom_minimum_size.y >= 40.0:
				b.custom_minimum_size.y = 40.0 if compact else 48.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.custom_minimum_size = Vector2(520, 0)
	center.add_child(v)
	title = UiTheme.label("BATTLESHIPS", 64, UiTheme.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	subtitle = UiTheme.label("Build it. Fly it. Break them. Haul the scrap home.", 17, UiTheme.MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(subtitle)
	spacer = Control.new()
	spacer.custom_minimum_size = Vector2(0, 100)
	v.add_child(spacer)
	# A dark card behind the buttons so the station and showcase ship don't fight them.
	card = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.06, 0.82)
	sb.border_color = Color(UiTheme.ACCENT, 0.25)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	card.add_theme_stylebox_override("panel", sb)
	v.add_child(card)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	card.add_child(inner)
	buttons = VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	inner.add_child(buttons)
	footer = UiTheme.label("", 13, UiTheme.MUTED)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(footer)
	var r := SimRng.new(Time.get_ticks_usec())
	showcase = EnemyDesigner.build(r, 260, 3.0, "raider")
	# Fit the ship in the gap above the menu card (about 110 px tall, drawn sideways).
	var com := ShipDesign.center_of_mass(showcase)
	var across := 1.0
	var along := 1.0
	for cell in showcase:
		across = maxf(across, absf(float(cell.x) - com.x) + 0.5)
		along = maxf(along, absf(float(cell.y) - com.y) + 0.5)
	showcase_scale = clampf(minf(50.0 / (across * Parts.CELL), 190.0 / (along * Parts.CELL)), 0.35, 1.0)


func show_title(save_exists: bool) -> void:
	paused_mode = false
	confirm_new = false
	has_save = save_exists
	title.text = "BATTLESHIPS"
	subtitle.visible = true
	_rebuild()
	show()


func show_pause(is_online := false, is_arena := false) -> void:
	paused_mode = true
	online = is_online
	arena = is_arena
	title.text = "MENU" if is_online else "PAUSED"
	subtitle.visible = false
	_rebuild()
	show()


func set_difficulty_label(text: String) -> void:
	difficulty_label = text
	if visible:
		_rebuild()


func set_sound_label(text: String) -> void:
	sound_label = text
	if visible:
		_rebuild()


func set_shake_label(text: String) -> void:
	shake_label = text
	if visible:
		_rebuild()


func set_controls_label(text: String) -> void:
	controls_label = text
	if visible:
		_rebuild()


func _rebuild() -> void:
	for c in buttons.get_children():
		c.queue_free()
	if paused_mode:
		buttons.add_child(_big("Resume", func(): resume_pressed.emit()))
		if arena and share_text != "":
			buttons.add_child(_pair_fn("How to play", func(): help_pressed.emit(), "Copy today's result", _copy_share))
		elif arena:
			buttons.add_child(_small("How to play", func(): help_pressed.emit()))
		else:
			buttons.add_child(_pair("How to play", help_pressed, "Records", records_pressed))
		buttons.add_child(_settings_grid())
		if can_abandon:
			var ab := _small("Abandon ship: the pod flies home, the hold stays in the wreck", func(): abandon_pressed.emit())
			ab.add_theme_color_override("font_color", Color(1.0, 0.55, 0.4))
			buttons.add_child(ab)
		buttons.add_child(_small("Report lag or a bug: saves a file to send  [F8]", func(): report_pressed.emit()))
		var leave := "Leave game" if online else ("End the run" if arena else "Save and quit to title")
		buttons.add_child(_big(leave, func(): quit_to_title.emit()))
		footer.text = "ΔV: W/S/A/D fire the thrusters (ahead, astern, to the sides), Q/E turn (it keeps spinning until you counter-turn, unless a gyro holds it), Shift lights the main engine, Space fires at the mouse. Left click targets, left-drag sets a velocity, right button points the ship. G docks.\nTwin-stick: WASD moves the way you press, the ship turns to follow; left click fires, Shift boosts, E docks."
	else:
		if has_save:
			buttons.add_child(_big("Continue campaign  [C]", func(): continue_pressed.emit()))
		new_button = _big("Really start over? Press again  [N]" if confirm_new else "New campaign  [N]", _new_pressed)
		buttons.add_child(new_button)
		buttons.add_child(_big("Online co-op  [O]", func(): online_pressed.emit()))
		buttons.add_child(_pair("Arena: survive the waves", arena_pressed, daily_label, daily_pressed))
		if has_save:
			buttons.add_child(_pair("How to play  [H]", help_pressed, "Records  [R]", records_pressed))
		else:
			buttons.add_child(_small("How to play  [H]", func(): help_pressed.emit()))
		buttons.add_child(_settings_grid())
		footer.text = ("WASD thrusters · Q/E turn · Shift engine · Space fire · G dock" if controls_label.begins_with("Controls: ΔV") else "WASD fly · Mouse aim · Click fire · Shift boost · E dock · Esc pause") + "\n" + (summary if summary != "" else "A Dreadnought waits in the dark. Build a ship that can kill it.")


## Starting over replaces the saved campaign, so with a save it takes two presses.
func _new_pressed() -> void:
	if has_save and not confirm_new:
		var pad := get_viewport().gui_get_focus_owner() != null
		confirm_new = true
		_rebuild()
		# A gamepad stays on the button, so pressing again confirms.
		if pad and new_button != null:
			new_button.focus_mode = Control.FOCUS_ALL
			new_button.grab_focus.call_deferred()
		summary_note("Starting over replaces your saved campaign.")
		return
	new_game_pressed.emit()


func summary_note(text: String) -> void:
	footer.text = footer.text.get_slice("\n", 0) + "\n" + text


func _copy_share() -> void:
	DisplayServer.clipboard_set(share_text)
	footer.text = "Copied to the clipboard:\n" + share_text


## Two small buttons side by side, each with its own callback.
func _pair_fn(a: String, fa: Callable, b: String, fb: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	for pr in [[a, fa], [b, fb]]:
		var btn := _small(pr[0], pr[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(btn)
	return h


## Two small buttons side by side.
func _pair(a: String, sa: Signal, b: String, sb: Signal) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	for pr in [[a, sa], [b, sb]]:
		var sig: Signal = pr[1]
		var btn := _small(pr[0], func(): sig.emit())
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(btn)
	return h


## The four settings, two to a row.
func _settings_grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	for pair in [[controls_label.replace("Controls: ", ""), controls_toggled], [sound_label, sound_toggled],
			[difficulty_label, difficulty_toggled], [shake_label, shake_toggled]]:
		var sig: Signal = pair[1]
		var b := _small(pair[0], func(): sig.emit())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 13)
		g.add_child(b)
	return g


## Settings: quieter than the main actions.
func _small(text: String, cb: Callable) -> Button:
	var b := UiTheme.button(text, cb, 15)
	b.custom_minimum_size = Vector2(0, 32)
	return b


func _big(text: String, cb: Callable) -> Button:
	var b := UiTheme.button(text, cb, 20)
	b.custom_minimum_size = Vector2(0, 40 if compact else 48)
	return b


func _process(delta: float) -> void:
	t += delta
	_fit()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45 if paused_mode else 0.4))
	if paused_mode or compact:
		return
	# Float the showcase ship in the gap between the subtitle and the menu card.
	var c := Vector2(size.x * 0.5, card.get_global_rect().position.y - 62.0)
	# A soft dark pool so the gunmetal hull reads over the station behind.
	for i in 6:
		draw_circle(c, 120.0 - 16.0 * i, Color(0, 0, 0, 0.12))
	ShipArt.xf = Transform2D(PI * 0.5 + sin(t * 0.4) * 0.12, Vector2.ONE * showcase_scale, 0.0, c)
	draw_set_transform_matrix(ShipArt.xf)
	ShipArt.draw_design(self, showcase, Vector2.ZERO, 1.0, t, 1)
	ShipArt.xf = Transform2D.IDENTITY
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if not visible or paused_mode or k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_N:
			_new_pressed()
		KEY_C:
			if has_save:
				continue_pressed.emit()
		KEY_O:
			online_pressed.emit()
		KEY_H:
			help_pressed.emit()
		KEY_R:
			if has_save:
				records_pressed.emit()
		KEY_ENTER, KEY_SPACE:
			if has_save:
				continue_pressed.emit()
			else:
				new_game_pressed.emit()
