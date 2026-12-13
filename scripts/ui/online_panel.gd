## Lobby for online co-op: pick a relay, host or join a room by code, start.
class_name OnlinePanel
extends Control

signal start_requested(session: NetSession)
signal back_requested
signal relay_changed(url: String)

var relay_edit: LineEdit
var code_edit: LineEdit
var status_label: RichTextLabel
var host_button: Button
var join_button: Button
var start_button: Button
var session: NetSession
var t := 0.0
var copied := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(UiTheme.label("ONLINE CO-OP", 30, UiTheme.ACCENT))
	var help := UiTheme.label("Fly together: one shared bank, shared blueprints, one Dreadnought. Up to four captains. Everyone needs the same relay server (see README: tools/relay).", 14, UiTheme.MUTED)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(help)
	var r := HBoxContainer.new()
	r.add_child(UiTheme.label("Relay ", 15))
	relay_edit = LineEdit.new()
	relay_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	relay_edit.placeholder_text = "ws://localhost:8765"
	relay_edit.text_changed.connect(func(s): relay_changed.emit(s))
	r.add_child(relay_edit)
	v.add_child(r)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	host_button = UiTheme.button("Host a room  [H]", _host, 17)
	host_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(host_button)
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "CODE"
	code_edit.max_length = 4
	code_edit.custom_minimum_size = Vector2(90, 0)
	code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_edit.text_submitted.connect(func(_s): _join())
	row.add_child(code_edit)
	join_button = UiTheme.button("Join", _join, 17)
	row.add_child(join_button)
	v.add_child(row)
	status_label = RichTextLabel.new()
	status_label.bbcode_enabled = true
	status_label.fit_content = true
	status_label.custom_minimum_size = Vector2(0, 120)
	status_label.add_theme_font_size_override("normal_font_size", 15)
	v.add_child(status_label)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	bottom.add_child(UiTheme.button("Back", _back, 16))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(sp)
	mode_button = UiTheme.button("Mode: Campaign  [M]", _toggle_mode, 16)
	mode_button.visible = false
	bottom.add_child(mode_button)
	start_button = UiTheme.button("Start game  [Enter]", _start, 18)
	start_button.disabled = true
	bottom.add_child(start_button)
	v.add_child(bottom)


func open(relay_url: String) -> void:
	relay_edit.text = relay_url
	_reset()
	show()


## Joins a room straight away (from an invite link).
func join_room(code: String) -> void:
	code_edit.text = code.to_upper()
	_join()


## A link that opens the game and joins this room (web only).
func invite_link() -> String:
	if not OS.has_feature("web") or session == null:
		return ""
	var page := str(JavaScriptBridge.eval("location.origin + location.pathname"))
	return "%s?room=%s&relay=%s" % [page, session.code, _relay().uri_encode()]


func _copy_invite() -> void:
	var link := invite_link()
	if link != "":
		DisplayServer.clipboard_set(link)
		copied = 2.5


func _reset() -> void:
	if session != null and session.state != "playing":
		session.close()
	session = null
	host_button.disabled = false
	join_button.disabled = false
	start_button.disabled = true
	status_label.text = "[color=#8899aa]Host a room and send the code to a friend, or type their code and join.[/color]"


func _relay() -> String:
	var u := relay_edit.text.strip_edges()
	return u if u != "" else "ws://localhost:8765"


func _host() -> void:
	_reset()
	session = NetSession.new(WebSocketTransport.new(_relay()))
	session.host()
	host_button.disabled = true
	join_button.disabled = true


func _join() -> void:
	if code_edit.text.strip_edges().length() < 4:
		status_label.text = "[color=#ff7766]Type the four-letter room code first.[/color]"
		return
	_reset()
	session = NetSession.new(WebSocketTransport.new(_relay()))
	session.join(code_edit.text)
	host_button.disabled = true
	join_button.disabled = true


## The host picks what the room plays: their campaign, or an Arena run.
var arena := false
var mode_button: Button


func _toggle_mode() -> void:
	arena = not arena
	mode_button.text = "Mode: Arena  [M]" if arena else "Mode: Campaign  [M]"


func _start() -> void:
	if session != null and session.is_host() and session.state == "lobby":
		start_requested.emit(session)


func _back() -> void:
	_reset()
	back_requested.emit()


func _process(delta: float) -> void:
	t += delta
	copied -= delta
	if session == null or not visible:
		return
	session.poll()
	var lines: Array[String] = []
	match session.state:
		"connecting":
			lines.append("Connecting to %s%s" % [_relay(), ".".repeat(int(t * 3.0) % 4)])
		"lobby":
			if OS.has_feature("web"):
				# Lets automated browser tests read the code; harmless otherwise.
				JavaScriptBridge.eval("window.battleshipsRoom = '%s'" % session.code)
			lines.append("Room code  [font_size=34][color=#4de6ff][b]%s[/b][/color][/font_size]" % session.code)
			var names: Array[String] = []
			for s in session.seats:
				names.append(("You" if s == session.seat else "Captain %d" % (s + 1)))
			lines.append("Aboard: " + ", ".join(names))
			if session.is_host():
				lines.append("[color=#8899aa]Start when everyone is in. %s[/color]" % ("You'll play an Arena run together." if arena else "Your campaign is the one you'll play."))
				if OS.has_feature("web"):
					lines.append("[color=#8899aa]Or send an invite link: press L to copy it.%s[/color]" % ("  [color=#66ff99]Copied![/color]" if copied > 0.0 else ""))
			else:
				lines.append("[color=#8899aa]Waiting for the host to start%s[/color]" % ".".repeat(int(t * 3.0) % 4))
		"playing":
			start_requested.emit(session)
			session = null
			return
		"error", "closed":
			lines.append("[color=#ff7766]%s[/color]" % (session.error if session.error != "" else "Disconnected."))
			host_button.disabled = false
			join_button.disabled = false
	for m in session.messages.slice(-3):
		lines.append("[color=#667788]%s[/color]" % m)
	status_label.text = "\n".join(lines)
	start_button.disabled = not (session.state == "lobby" and session.is_host())
	mode_button.visible = session.state == "lobby" and session.is_host()


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if not visible or k == null or not k.pressed or k.echo:
		return
	if code_edit.has_focus() or relay_edit.has_focus():
		return
	match k.keycode:
		KEY_H:
			_host()
		KEY_J:
			code_edit.grab_focus()
		KEY_L:
			_copy_invite()
		KEY_M:
			if mode_button.visible:
				_toggle_mode()
		KEY_ENTER, KEY_SPACE:
			_start()
		KEY_ESCAPE:
			_back()
