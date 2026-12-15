## The station's shipyard: refit the ship between sorties, then launch.
## Changes are priced against the ship you own: new parts cost scrap, removed parts refund in full.
class_name Shipyard
extends Control

signal launch_requested(design: Dictionary, mounts: Dictionary)
signal menu_requested
signal slots_changed(slots: Array)
signal skip_job_requested
signal license_requested
signal upgrade_requested(id: String)
signal wingman_requested
signal paint_requested(paint: int)
signal perk_requested(id: String)
signal rerun_requested

const SLOTS := 3

var world: SimWorld
var me: int = 0
var grid: GridEditor
var palette: VBoxContainer
var stats_label: RichTextLabel
var info_label: RichTextLabel
var launch_button: Button
## Loads the ship you lost into the editor (launching then pays for it).
var buyback_button: Button
var mirror_button: Button
var title_label: Label
var part_buttons: Dictionary = {}
var notice := ""
## How the last sortie went, shown in a calm colour until the next launch.
var report := ""
var goal_label: Label
var job_label: RichTextLabel
var job_button: Button
var license_button: Button
var upgrade_button: Button
var wing_button: Button
## Saved designs (Arrays of [x, y, id], or empty).
var slots: Array = [[], [], []]
## The layout of the last hulk towed home, as a design array (empty: none yet).
var hulk: Array = []
var slot_row: HBoxContainer


class PartButton extends Button:
	var part := ""
	var locked := false
	var t := 0.0

	func _process(d: float) -> void:
		t += d
		queue_redraw()

	func _draw() -> void:
		var h := size.y
		if locked:
			draw_rect(Rect2(Vector2(8, 6), Vector2(h - 12, h - 12)), Color(0.1, 0.12, 0.16))
			draw_string(get_theme_default_font(), Vector2(h * 0.5 - 4, h * 0.5 + 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.5, 0.6, 0.7))
		else:
			ShipArt.draw_part(self, part, Vector2(h * 0.5 + 2, h * 0.5), ShipArt.captain_tint(ShipArt.local_player), t, Vector2(0, -1), 0.0, 1.0, h - 10)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.02, 0.04, 0.82)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	margin.add_child(row)

	# Parts palette.
	var left := PanelContainer.new()
	left.custom_minimum_size = Vector2(240, 0)
	row.add_child(left)
	var lscroll := ScrollContainer.new()
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(lscroll)
	palette = VBoxContainer.new()
	palette.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lscroll.add_child(palette)

	# Grid.
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(mid)
	title_label = UiTheme.label("SHIPYARD", 26, UiTheme.ACCENT)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(title_label)
	var sub := UiTheme.label(HINT_KEYS, 12, UiTheme.MUTED)
	hint_label = sub
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(200, 0)
	mid.add_child(sub)
	goal_label = UiTheme.label("", 14, UiTheme.GOLD)
	goal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal_label.custom_minimum_size = Vector2(200, 0)
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(goal_label)
	grid = GridEditor.new()
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.changed.connect(_refresh)
	grid.hovered.connect(_on_hover_cell)
	grid.cycle_part.connect(_cycle_part)
	mid.add_child(grid)
	var tools := HBoxContainer.new()
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	tools.add_theme_constant_override("separation", 8)
	mid.add_child(tools)
	mirror_button = UiTheme.button("Mirror: ON", _toggle_mirror, 14)
	tools.add_child(mirror_button)
	var turn := UiTheme.button("Turn gun", func(): grid.rotate_mount(), 14)
	turn.tooltip_text = "Turns the gun under the pointer a quarter turn (or the next one you place). R does it too. Most guns only fire within an arc of the way they face."
	tools.add_child(turn)
	tools.add_child(UiTheme.button("Undo", func(): grid.undo_last(), 14))
	tools.add_child(UiTheme.button("Revert", _revert, 14))
	tools.add_child(UiTheme.button("Clear", _clear, 14))
	tools.add_child(UiTheme.button("Starter ship", _starter, 14))
	tools.add_child(UiTheme.button("Share", _open_share, 14))
	tools.add_child(UiTheme.button("Menu", func(): menu_requested.emit(), 14))
	slot_row = HBoxContainer.new()
	slot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	slot_row.add_theme_constant_override("separation", 6)
	mid.add_child(slot_row)

	# Stats and launch.
	var right := PanelContainer.new()
	right.custom_minimum_size = Vector2(300, 0)
	row.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	stats_label = RichTextLabel.new()
	stats_label.bbcode_enabled = true
	stats_label.fit_content = true
	stats_label.scroll_active = false
	stats_label.add_theme_font_size_override("normal_font_size", 15)
	stats_label.add_theme_font_size_override("bold_font_size", 15)
	# Stats and part notes scroll, so the buttons below always fit on short screens.
	var rscroll := ScrollContainer.new()
	rscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(rscroll)
	var rinfo := VBoxContainer.new()
	rinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rinfo.add_theme_constant_override("separation", 10)
	rscroll.add_child(rinfo)
	rinfo.add_child(stats_label)
	info_label = RichTextLabel.new()
	info_label.bbcode_enabled = true
	info_label.fit_content = true
	info_label.scroll_active = false
	info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_label.add_theme_font_size_override("normal_font_size", 14)
	info_label.add_theme_font_size_override("bold_font_size", 15)
	rinfo.add_child(info_label)
	paint_button = UiTheme.button("", _cycle_paint, 13)
	rv.add_child(paint_button)
	license_button = UiTheme.button("", func(): license_requested.emit(), 13)
	rv.add_child(license_button)
	upgrade_button = UiTheme.button("", _buy_upgrade, 13)
	rv.add_child(upgrade_button)
	wing_button = UiTheme.button("", func(): wingman_requested.emit(), 13)
	rv.add_child(wing_button)
	job_label = RichTextLabel.new()
	job_label.bbcode_enabled = true
	job_label.fit_content = true
	job_label.scroll_active = false
	job_label.add_theme_font_size_override("normal_font_size", 14)
	rv.add_child(job_label)
	job_button = UiTheme.button("Ask for another job", func(): skip_job_requested.emit(), 13)
	rv.add_child(job_button)
	buyback_button = UiTheme.button("", _buyback, 15)
	buyback_button.visible = false
	rv.add_child(buyback_button)
	deep_button = UiTheme.button("", _cycle_deep, 13)
	deep_button.visible = false
	rv.add_child(deep_button)
	launch_button = UiTheme.button("LAUNCH  [Space]", _launch, 22)
	launch_button.custom_minimum_size = Vector2(0, 56)
	rv.add_child(launch_button)


var paint_button: Button
## Deep launch: the charted room to launch out to ("" for the station's own tubes).
var deep_button: Button
var launch_room := ""


## Rooms a ship can be launched straight out to: every one visited, nearest first.
func deep_rooms() -> Array:
	var out: Array = [""]
	if world == null or not world.rooms_on or world.arena:
		return out
	var rs: Array = []
	for k in world.charted:
		var r := SimRooms.from_key(str(k))
		if r != SimRooms.HOME and int(world.charted[k]) >= 2:
			rs.append(r)
	rs.sort_custom(func(a, b): return SimRooms.ring(a) < SimRooms.ring(b) or (SimRooms.ring(a) == SimRooms.ring(b) and SimRooms.key(a) < SimRooms.key(b)))
	for r in rs:
		out.append(SimRooms.key(r))
	return out


func _cycle_deep() -> void:
	var opts := deep_rooms()
	var i := opts.find(launch_room)
	launch_room = opts[(i + 1) % opts.size()]
	_refresh()


func deep_fee() -> int:
	return SimRooms.deep_fee(world, SimRooms.from_key(launch_room)) if launch_room != "" else 0


func _refresh_deep() -> void:
	var opts := deep_rooms()
	if not (launch_room in opts):
		launch_room = ""
	deep_button.visible = opts.size() > 1
	if launch_room == "":
		deep_button.text = "Launch from: the station  (click for deep launch)"
		return
	var r := SimRooms.from_key(launch_room)
	var dn: String = SimWorld.DANGER[mini(int(SimRooms.room_tier(r, SimRooms.center(r))), SimWorld.DANGER.size() - 1)]
	deep_button.text = "Deep launch: %s  ·  %s  ·  %d gates out  ·  %d scrap" % [SimRooms.name(world.seed_value, r), dn, SimRooms.ring(r), deep_fee()]
	deep_button.modulate = Color(1, 1, 1) if deep_fee() <= world.bank else Color(1, 0.6, 0.55)
## The paint the game has asked for but the world may not have applied yet.
var chosen_paint := -1


## Paint cycles through the colours; the game turns it into a synced "paint" action.
func _cycle_paint() -> void:
	var cur := chosen_paint if chosen_paint >= 0 else int(world.players[me].get("paint", -1))
	if cur < 0:
		cur = me % ShipArt.CAPTAIN_TINTS.size()
	var next := (cur + 1) % ShipArt.PAINTS.size()
	chosen_paint = next
	paint_requested.emit(next)
	_show_paint(next)


func _show_paint(p: int) -> void:
	if paint_button == null:
		return
	var idx := clampi(p if p >= 0 else me % ShipArt.CAPTAIN_TINTS.size(), 0, ShipArt.PAINTS.size() - 1)
	paint_button.text = "Paint: %s  (click)" % ShipArt.PAINT_NAMES[idx]
	paint_button.add_theme_color_override("font_color", ShipArt.PAINTS[idx])
	paint_button.add_theme_color_override("font_hover_color", ShipArt.PAINTS[idx])
	queue_redraw()


const HINT_KEYS := "Click: place · Right click: remove · R: turn a gun · 1-9: pick part · M: mirror · Ctrl+Z: undo"
const HINT_TOUCH := "Tap or drag: place · Tap the part you hold to rub it out · Mirror: both sides"
const HINT_PAD := "Right stick: move cursor · RT: place · LT: remove · LB / RB: pick part"
var hint_label: Label


func open(w: SimWorld, player: int, saved: Array = []) -> void:
	world = w
	me = player
	if saved.size() == SLOTS:
		slots = saved.duplicate(true)
	_build_slots()
	grid.set_design(w.players[player].design, w.players[player].get("mounts", {}))
	_build_palette()
	hint_label.text = HINT_KEYS if Input.get_connected_joypads().is_empty() else HINT_PAD
	if Input.get_connected_joypads().is_empty() and DisplayServer.is_touchscreen_available():
		hint_label.text = HINT_TOUCH
	if not (grid.selected in w.usable_parts(player)):
		grid.selected = "hull"
	_refresh()
	_show_part(grid.selected)
	var wp := int(w.players[player].get("paint", -1))
	_show_paint(wp if wp >= 0 else chosen_paint)
	prize_later = false
	refresh_prize()
	opened_ms = Time.get_ticks_msec()


func set_goal(text: String) -> void:
	goal_label.text = ("GOAL: " + text) if text != "" else ""


## The cheapest station upgrade not yet bought, or "".
func _next_upgrade() -> String:
	for id in SimWorld.UPGRADE_ORDER:
		if not (id in world.upgrades):
			return id
	return ""


func _buy_upgrade() -> void:
	var id := _next_upgrade()
	if id != "":
		upgrade_requested.emit(id)


## The merc board: shown once the captain has a few kills to their name.
func _refresh_wing() -> void:
	var hired: bool = int(world.players[me].get("wing", 0)) > 0
	wing_button.visible = not world.arena and (hired or int(world.totals.get("kills", 0)) >= 5)
	if not wing_button.visible:
		return
	if hired:
		wing_button.text = "Wingman hired: flies with you on launch"
		wing_button.disabled = true
		return
	var f := SimWingman.fee(world, me)
	wing_button.text = "Hire a wingman for one sortie  ·  %d scrap" % f
	wing_button.tooltip_text = "A merc launches beside you, joins your fights (your missile lock first) and flies home when you dock."
	wing_button.disabled = world.bank < f


func _refresh_upgrade() -> void:
	var id := _next_upgrade()
	# Shown once the bank could nearly pay for it, so it doesn't clutter the early game.
	upgrade_button.visible = id != "" and not world.arena and (not world.upgrades.is_empty() or world.bank >= int(SimWorld.UPGRADES[id].cost) * 6 / 10)
	if not upgrade_button.visible:
		return
	var u: Dictionary = SimWorld.UPGRADES[id]
	upgrade_button.text = "Station: %s  ·  %d scrap" % [u.name, int(u.cost)]
	upgrade_button.tooltip_text = u.desc
	upgrade_button.disabled = world.bank < int(u.cost)


func _refresh_license() -> void:
	var top := world.license >= SimWorld.LICENSE_CELLS.size() - 1
	license_button.visible = not top and (world.license > 0 or grid.design.size() >= world.max_cells() - 12)
	if top:
		return
	var cost := int(SimWorld.LICENSE_COST[world.license + 1])
	var more := int(SimWorld.LICENSE_CELLS[world.license + 1]) - world.max_cells()
	license_button.text = "Hull license: +%d parts  ·  %d scrap" % [more, cost]
	license_button.disabled = world.bank < cost


func _refresh_job() -> void:
	var c: Dictionary = world.contract
	job_label.visible = not c.is_empty()
	job_button.visible = not c.is_empty() and int(c.have) == 0 and world.escort.is_empty()
	var fee := mini(SimContracts.skip_fee(world), maxi(world.bank, 0))
	job_button.text = "Ask for another job" + ("  (costs %d)" % fee if fee > 0 else "")
	if c.is_empty():
		return
	var head := "[color=#9fc9c6][b]STATION JOB[/b][/color]   pays [color=#ffd95a]%d[/color] scrap" % SimContracts.payout(world)
	var body := SimWorld.contract_text(c)
	if int(c.need) > 1:
		body += "   (%d / %d)" % [int(c.have), int(c.need)]
	job_label.text = head + "\n" + body


func set_report(text: String) -> void:
	report = text
	_refresh()


func set_notice(text: String) -> void:
	notice = text
	_refresh()


func _build_palette() -> void:
	for c in palette.get_children():
		c.queue_free()
	part_buttons.clear()
	palette.add_child(UiTheme.label("PARTS", 18, UiTheme.ACCENT))
	var n := 0
	var usable := world.usable_parts(me)
	for id in Parts.ORDER:
		n += 1
		var b := PartButton.new()
		b.part = id
		b.locked = not (id in usable)
		b.custom_minimum_size = Vector2(0, 40)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.add_theme_constant_override("h_separation", 0)
		b.add_theme_font_size_override("font_size", 14)
		var d := Parts.get_def(id)
		if b.locked and id in world.banned:
			b.text = "        %s: banned" % Parts.display_name(id)
			b.disabled = true
			b.tooltip_text = "Struck off by today's rule."
		elif b.locked:
			b.text = "        %s: find plans" % Parts.display_name(id)
			b.disabled = true
			b.tooltip_text = "Destroy enemies carrying its blueprint to unlock."
		else:
			var held := int(world.stock.get(id, 0))
			b.text = "        %s%s   %s" % ["" if n > 9 else "%d " % n, d.name, ("%d +%d salvaged" % [int(d.cost), held]) if held > 0 else str(int(d.cost))]
			b.tooltip_text = d.desc
			if held > 0:
				b.tooltip_text += "\n%d in store, cut from wrecks: fitting one costs nothing." % held
			if not (id in world.unlocks):
				b.tooltip_text += "\nNo blueprint yet: only what you have on hand."
		b.pressed.connect(_select.bind(id))
		b.mouse_entered.connect(_show_part.bind(id))
		palette.add_child(b)
		part_buttons[id] = b
	_mark_selected()


func _mark_selected() -> void:
	for id in part_buttons:
		part_buttons[id].button_pressed = id == grid.selected


func _select(id: String) -> void:
	grid.selected = id
	_mark_selected()
	_show_part(id)


## LB / RB on a gamepad step through the parts you can build.
func _cycle_part(dir: int) -> void:
	var have: Array = []
	var usable := world.usable_parts(me)
	for id in Parts.ORDER:
		if id in usable:
			have.append(id)
	if have.is_empty():
		return
	var i := have.find(grid.selected)
	_select(have[posmod(i + dir, have.size())])


func _toggle_mirror() -> void:
	grid.mirror = not grid.mirror
	mirror_button.text = "Mirror: ON" if grid.mirror else "Mirror: OFF"


func _revert() -> void:
	grid.push_undo()
	grid.design = world.players[me].design.duplicate()
	grid.mounts = world.players[me].get("mounts", {}).duplicate()
	grid._update_bad()
	_refresh()


var share_panel: PanelContainer
var share_edit: LineEdit
var share_note: Label


## A small dialog with the current design's code, and a field to paste someone else's.
func _open_share() -> void:
	if share_panel == null:
		share_panel = PanelContainer.new()
		share_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		share_panel.custom_minimum_size = Vector2(620, 0)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.03, 0.05, 0.09, 0.97)
		sb.border_color = Color(0.45, 0.8, 0.78, 0.6)
		sb.set_border_width_all(2)
		sb.set_content_margin_all(18)
		share_panel.add_theme_stylebox_override("panel", sb)
		add_child(share_panel)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		share_panel.add_child(v)
		v.add_child(UiTheme.label("SHARE A DESIGN", 20, UiTheme.ACCENT))
		v.add_child(UiTheme.label("Copy this code to share your ship, or paste a friend's code and load it.", 14, UiTheme.MUTED))
		share_edit = LineEdit.new()
		share_edit.add_theme_font_size_override("font_size", 14)
		share_edit.custom_minimum_size = Vector2(580, 36)
		v.add_child(share_edit)
		share_note = UiTheme.label("", 13, UiTheme.GOLD)
		v.add_child(share_note)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(row)
		row.add_child(UiTheme.button("Copy code", func():
			DisplayServer.clipboard_set(share_edit.text)
			share_note.text = "Copied."
		, 14))
		row.add_child(UiTheme.button("Load code", _load_code, 14))
		row.add_child(UiTheme.button("Close", func(): share_panel.hide(), 14))
		share_panel.position = (get_viewport_rect().size - share_panel.get_combined_minimum_size()) * 0.5
	share_edit.text = ShipDesign.to_code(grid.design, grid.mounts)
	share_note.text = ""
	share_panel.show()
	share_panel.position = (get_viewport_rect().size - share_panel.get_combined_minimum_size()) * 0.5
	share_edit.grab_focus()
	share_edit.select_all()


## Dreadnought prize: three refits on offer, pick one for the crew to keep.
var prize_panel: PanelContainer
var prize_box: VBoxContainer
## "Decide later" hides the offer until the yard opens again.
var prize_later := false


func refresh_prize() -> void:
	var show_it := world != null and not world.perk_offer.is_empty() and not prize_later
	if not show_it:
		if prize_panel != null:
			prize_panel.hide()
		return
	if prize_panel == null:
		prize_panel = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.04, 0.035, 0.03, 0.97)
		sb.border_color = Color(UiTheme.GOLD, 0.7)
		sb.set_border_width_all(2)
		sb.set_content_margin_all(18)
		prize_panel.add_theme_stylebox_override("panel", sb)
		prize_panel.custom_minimum_size = Vector2(560, 0)
		add_child(prize_panel)
		prize_box = VBoxContainer.new()
		prize_box.add_theme_constant_override("separation", 10)
		prize_panel.add_child(prize_box)
	for c in prize_box.get_children():
		prize_box.remove_child(c)
		c.queue_free()
	prize_box.add_child(UiTheme.label("DREADNOUGHT PRIZE", 22, UiTheme.GOLD))
	var sub := UiTheme.label("Kestrel-9's yard will refit every captain's ship, for good. Pick one.", 14, UiTheme.MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(520, 0)
	prize_box.add_child(sub)
	for id in world.perk_offer:
		var d: Dictionary = SimPerks.ALL[id]
		var b := UiTheme.button("%s  ·  %s" % [d.name, d.desc], func(): perk_requested.emit(str(id)), 14)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 44)
		prize_box.add_child(b)
	if not world.perks.is_empty():
		var have: Array = []
		for id in world.perks:
			have.append(SimPerks.name_of(id))
		var fitted := UiTheme.label("Already fitted: " + ", ".join(have), 12, UiTheme.MUTED)
		fitted.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fitted.custom_minimum_size = Vector2(520, 0)
		prize_box.add_child(fitted)
	prize_box.add_child(UiTheme.button("Decide later", func():
		prize_later = true
		refresh_prize()
	, 13))
	prize_panel.show()
	_center_prize()
	# With a gamepad, start on the first prize rather than the Launch button underneath.
	if not Input.get_connected_joypads().is_empty():
		var first := prize_box.get_child(2) as Button
		if first != null:
			first.focus_mode = Control.FOCUS_ALL
			first.grab_focus()


func prize_open() -> bool:
	return prize_panel != null and prize_panel.visible


func _center_prize() -> void:
	if prize_panel == null:
		return
	prize_panel.reset_size()
	prize_panel.position = ((get_viewport_rect().size - prize_panel.get_combined_minimum_size()) * 0.5).floor()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and prize_open():
		_center_prize()


func _load_code() -> void:
	var d := ShipDesign.from_code(share_edit.text)
	if d.is_empty():
		share_note.text = "That isn't a design code. Codes start with BS1:"
		return
	grid.push_undo()
	grid.design = d
	grid.mounts = ShipDesign.mounts_from_code(share_edit.text)
	grid._update_bad()
	_refresh()
	var locked := 0
	var usable := world.usable_parts(me)
	for c in d:
		if not (d[c] in usable):
			locked += 1
	share_note.text = "Loaded." if locked == 0 else "Loaded, but %d part(s) need blueprints you haven't found." % locked
	share_panel.hide()
	if locked > 0:
		set_notice("This design uses parts you haven't unlocked yet.")


func _clear() -> void:
	grid.push_undo()
	grid.design = {Vector2i(0, 0): "bridge"}
	grid.mounts = {}
	grid._update_bad()
	_refresh()


func _buyback() -> void:
	var lost: Dictionary = world.players[me].get("lost", {})
	if lost.is_empty():
		return
	grid.push_undo()
	grid.design = lost.duplicate()
	grid.mounts = world.players[me].get("lost_mounts", {}).duplicate()
	grid._update_bad()
	_refresh()


func _starter() -> void:
	grid.push_undo()
	grid.design = ShipDesign.starter()
	grid.mounts = {}
	grid._update_bad()
	_refresh()


## Offline, a finished arena run turns Launch into "New run".
var can_rerun := false
var opened_ms := 0


func _run_over() -> bool:
	return world != null and world.arena and world.lives <= 0


func _launch() -> void:
	if _run_over():
		if can_rerun:
			rerun_requested.emit()
		return
	if not launch_button.disabled:
		launch_requested.emit(grid.design.duplicate(), ShipDesign.clean_mounts(grid.design, grid.mounts))


func _on_hover_cell(c: Vector2i) -> void:
	if grid.design.has(c):
		_show_part(grid.design[c], c)


func _show_part(id: String, at := Vector2i(999, 999)) -> void:
	if world == null:
		return
	var d := Parts.get_def(id)
	if not (id in world.usable_parts(me)):
		info_label.text = "[b]Unknown part[/b]\n[color=#8899aa]Destroy enemies that carry its blueprint. Blueprints show as a cyan ? when the ship breaks apart.[/color]"
		return
	var lines: Array[String] = []
	lines.append("[b][color=#%s]%s[/color][/b]   cost [color=#ffd95a]%d[/color]" % [Color(d.color).to_html(false), d.name, int(d.cost)])
	lines.append("[color=#aabbcc]%s[/color]" % d.desc)
	var bits: Array[String] = ["mass %.1f" % float(d.mass), "hp %d" % int(d.hp)]
	if d.has("thrust"):
		bits.append("thrust %d" % int(d.thrust))
	if d.has("torque"):
		bits.append("torque %.0f" % float(d.torque))
	if d.has("gen"):
		bits.append("+%.0f energy/s" % float(d.gen))
	if d.has("cap"):
		bits.append("stores %.0f energy" % float(d.cap))
	if d.has("shield"):
		bits.append("shield %.0f" % float(d.shield))
	if d.has("weapon"):
		var w: Dictionary = d.weapon
		bits.append("%.0f dmg every %.2fs" % [float(w.damage) * float(w.get("pellets", 1)), float(w.cooldown)])
		bits.append("range %d" % int(w.range))
		bits.append("%.1f energy/shot" % float(w.energy))
	if d.has("drain"):
		bits.append("uses %.1f energy/s" % float(d.drain))
	lines.append("[color=#8899aa]" + "  ·  ".join(bits) + "[/color]")
	# Where it sits: what its neighbours give it, and whether it is linked.
	if grid.design.has(at):
		var m: Dictionary = Adjacency.mods(grid.design).get(at, {})
		if not m.is_empty():
			lines.append("[color=#88ff99]Here: %s[/color]" % Adjacency.describe(m))
		if Adjacency.unlinked(grid.design).has(at):
			lines.append("[color=#ff7766]Not linked: %s[/color]" % {"cargo": "no Intake reaches this hold", "arm": "no Intake reaches this arm",
				"engine": "no Fuel Tank feeds this engine: it won't fire"}.get(id, "no Engine reaches this tank"))
		if d.get("lever", false):
			lines.append("[color=#88ff99]Turning leverage here: ×%.1f[/color]" % ShipDesign.lever(at, ShipDesign.center_of_mass(grid.design)))
		if d.has("boost"):
			var n := 0
			for k in Adjacency.N4:
				if grid.design.has(at + k) and Adjacency.accepts(id, grid.design[at + k]):
					n += 1
			lines.append(("[color=#88ff99]Boosting %d part%s.[/color]" % [n, "" if n == 1 else "s"]) if n > 0 else "[color=#ffd95a]Boosting nothing: put it against what it lifts.[/color]")
	elif d.has("boost"):
		lines.append("[color=#8899aa]Boosts: %s, for each %s it touches.[/color]" % [Adjacency.describe(d.boost), {"weapon": "weapon", "engine": "engine", "power": "weapon, shield or battery", "any": "part"}.get(str(d.get("boosts", "")), "part")])
	info_label.text = "\n".join(lines)


## A full tank's worth of velocity change, empty hold.
func _dv(st: Dictionary) -> float:
	return float(st.get("fuel", 0.0)) * SimWorld.EXHAUST / maxf(float(st.get("mass", 1.0)), 0.5)


## Whether no intake has its front face clear (scrap could never get in).
func _intake_buried(d: Dictionary) -> bool:
	return ShipDesign.count(d, "intake") > 0 and ShipDesign.open_intakes(d) == 0


## "  +12" in green (or red when worse) for a stat that changed, else "".
## lower_better flips the colours (mass).
func _delta(st: Dictionary, was: Dictionary, key: String, scale := 1.0, lower_better := false) -> String:
	if was.is_empty():
		return ""
	var dv := (float(st[key]) - float(was[key])) * scale
	if absf(dv) < (0.05 if key == "dv" else 0.5):
		return ""
	var good := (dv > 0.0) != lower_better
	var txt := ("%+.1f" if key == "mass" or key == "dv" else "%+.0f") % dv
	return "  [color=#%s]%s[/color]" % ["88ff99" if good else "ff7766", txt]


func _refresh() -> void:
	if world == null:
		return
	var d := grid.design
	var st := ShipDesign.stats(d)
	var owned: Dictionary = world.players[me].design
	var diff := world.refit_price(me, d)
	var errs := world.build_errors(me, d)
	var lines: Array[String] = []
	lines.append("[b][color=#73ccc7]SHIP[/color][/b]   %d / %d parts" % [d.size(), world.max_cells()])
	# Against the ship you own now: a small green or red change after each stat.
	var was := ShipDesign.stats(owned) if not owned.is_empty() and owned != d else {}
	lines.append("Cruise      [b]%d[/b]%s" % [int(st.top_speed), _delta(st, was, "top_speed")])
	lines.append("Δv          [b]%.1f km/s[/b]%s" % [_dv(st) / 1000.0, _delta({"dv": _dv(st)}, {"dv": _dv(was)} if not was.is_empty() else {}, "dv", 0.001)])
	lines.append("Turn rate   [b]%d°/s[/b]%s" % [int(rad_to_deg(st.turn)), _delta(st, was, "turn", rad_to_deg(1.0))])
	lines.append("Mass        %.1f%s" % [st.mass, _delta(st, was, "mass", 1.0, true)])
	lines.append("Hull points %d%s" % [int(st.hp), _delta(st, was, "hp")])
	var use: float = st.upkeep + st.engine_drain
	var ecol := "88ff99" if st.gen >= use else ("ffd95a" if st.gen >= use * 0.6 else "ff7766")
	lines.append("Energy      [color=#%s]+%.0f / -%.0f per s[/color]" % [ecol, st.gen, use])
	lines.append("Storage     %.0f" % st.cap)
	if st.shield > 0.0:
		lines.append("Shield      %.0f" % st.shield)
	lines.append("Firepower   %.0f dps%s" % [st.dps, _delta(st, was, "dps")])
	var hcol := "88ff99" if st.hold > 0 and st.intakes > 0 else "ff7766"
	lines.append("Cargo hold  [color=#%s]%d scrap[/color]%s" % [hcol, st.hold, _delta(st, was, "hold")])
	if st.track > 0.0:
		lines.append("Turrets     +%d%% turn speed" % int(st.track * 100.0))
	if st.drones > 0:
		lines.append("Drones      %d escort%s" % [st.drones, "" if st.drones == 1 else "s"])
	if st.sensor > 0.0:
		lines.append("Radar       %.1f km" % (Hud.RADAR_RANGE * (1.0 + 0.35 * st.sensor) / 1000.0))
	var cost := ShipDesign.cost(d)
	var fit := SimWorld.fit_tier(cost)
	var fcols := ["88ff99", "b8ff88", "e6f07a", "ffd95a", "ffaa55", "ff7766", "ff5577"]
	var fit_text := "[color=#%s]%s space[/color]" % [fcols[fit], SimWorld.DANGER[fit]]
	if cost >= 900:
		fit_text += "  ·  [color=#ff9a4d]Dreadnought[/color]"
	lines.append("Fit for     " + fit_text)
	lines.append("")
	lines.append("Banked scrap  [color=#ffd95a]%d[/color]" % world.bank)
	var from_store := world.stock_use(me, d)
	if not from_store.is_empty():
		var names: Array[String] = []
		for id in from_store:
			names.append("%s x%d" % [Parts.display_name(id), int(from_store[id])] if int(from_store[id]) > 1 else Parts.display_name(id))
		lines.append("From store    [color=#9fd8ff]%s[/color]" % ", ".join(names))
	if diff > 0:
		var col := "ffd95a" if diff <= world.bank else "ff7766"
		lines.append("Refit cost    [color=#%s]%d[/color]" % [col, diff])
	elif diff < 0:
		lines.append("Refund        [color=#88ff99]+%d[/color]" % -diff)
	else:
		lines.append("Refit cost    0")
	for e in errs:
		lines.append("[color=#ff7766]• %s[/color]" % e)
	if diff > world.bank:
		lines.append("[color=#ff7766]• Not enough scrap: remove parts or go salvage.[/color]")
	if errs.is_empty() and st.intakes == 0:
		lines.append("[color=#ffd95a]• No Intake: this ship can't pick up scrap.[/color]")
	elif errs.is_empty() and st.hold == 0 and int(st.unlinked_holds) == 0:
		lines.append("[color=#ffd95a]• No Cargo Hold: this ship can't carry scrap.[/color]")
	elif errs.is_empty() and st.burn > 0.0 and _dv(st) < 4000.0:
		lines.append("[color=#ffd95a]• Little reaction mass for this much ship: every start and every stop burns it. Add a Fuel Tank.[/color]")
	elif errs.is_empty() and _intake_buried(d):
		lines.append("[color=#ffd95a]• Your intake's front face is covered: scrap only goes in through the front, so leave the cell ahead of it empty.[/color]")
	if errs.is_empty() and int(st.unlinked_holds) > 0:
		lines.append("[color=#ffd95a]• %d cargo hold%s not linked to an Intake: scrap can't reach %s. Put them against the intake, against another linked hold, or run a Conduit.[/color]" % [st.unlinked_holds, "s" if int(st.unlinked_holds) > 1 else "", "them" if int(st.unlinked_holds) > 1 else "it"])
	if errs.is_empty() and int(st.unfed_engines) > 0:
		lines.append("[color=#ffd95a]• %d engine%s with no Fuel Tank feeding %s: dead weight. Put a tank against %s, or run a Conduit from one.[/color]" % [st.unfed_engines, "s" if int(st.unfed_engines) > 1 else "", "them" if int(st.unfed_engines) > 1 else "it", "them" if int(st.unfed_engines) > 1 else "it"])
	if errs.is_empty() and ShipDesign.count(d, "rcs") == 0 and ShipDesign.count(d, "gyro") == 0:
		lines.append("[color=#ffd95a]• No Thrusters: only the bridge's jets turn this ship. Put a pair out on the flanks.[/color]")
	if errs.is_empty() and int(st.unlinked_tanks) > 0:
		lines.append("[color=#ffd95a]• %d fuel tank%s not linked to an Engine: no use. Put them against an engine or another linked tank, or run a Conduit.[/color]" % [st.unlinked_tanks, "s" if int(st.unlinked_tanks) > 1 else ""])
	if int(world.players[me].get("credit", 0)) > 0 and diff < 0:
		lines.append("[color=#8a9a9a]The starter's parts are on loan: they refund nothing.[/color]")
	if st.gen < use * 0.6 and errs.is_empty():
		lines.append("[color=#ffd95a]• Weapons and engines use more energy than you make. Add a reactor or battery.[/color]")
	if report != "":
		lines.append("")
		lines.append("[color=#a8cfcc]%s[/color]" % report)
	if notice != "":
		lines.append("[color=#ff7766]%s[/color]" % notice)
	if world.rule_text != "":
		lines.append("")
		lines.append("[color=#ffd95a]%s[/color]" % world.rule_text)
	if not world.perks.is_empty():
		var names: Array = []
		for id in world.perks:
			names.append(SimPerks.name_of(id))
		lines.append("")
		lines.append("[color=#ffd95a]Prizes fitted: %s[/color] [color=#8a9a9a](on top of these numbers)[/color]" % ", ".join(names))
	stats_label.text = "\n".join(lines)
	_refresh_job()
	_refresh_license()
	_refresh_upgrade()
	_refresh_wing()
	var bb := world.buyback_price(me)
	var lost: Dictionary = world.players[me].get("lost", {})
	buyback_button.visible = bb >= 0 and not world.arena and not ShipDesign.same(lost, d)
	if buyback_button.visible:
		buyback_button.text = "Buy back your lost ship  (%d scrap)" % bb
		buyback_button.modulate = Color(1, 1, 1) if bb <= world.bank else Color(1, 0.6, 0.55)
	_refresh_deep()
	diff += deep_fee()
	launch_button.disabled = not errs.is_empty() or diff > world.bank
	var label := "LAUNCH  [Space]"
	if diff > 0 and diff <= world.bank:
		label = "PAY %d & LAUNCH" % diff
	if _run_over():
		launch_button.disabled = not can_rerun
		label = "NEW RUN  [Space]"
	launch_button.text = label


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible:
		return
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if share_panel != null and share_panel.visible:
		if k.keycode == KEY_ESCAPE:
			share_panel.hide()
			get_viewport().set_input_as_handled()
		return
	# A Space held down for firing as the ship docks mustn't launch straight back out.
	if (k.keycode == KEY_SPACE or k.keycode == KEY_ENTER) and not prize_open() and Time.get_ticks_msec() - opened_ms > 900:
		_launch()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_M:
		_toggle_mirror()
	elif k.keycode == KEY_R:
		grid.rotate_mount()
	elif k.keycode == KEY_Z and k.ctrl_pressed:
		grid.undo_last()
	elif k.keycode >= KEY_1 and k.keycode <= KEY_9:
		var idx := k.keycode - KEY_1
		if idx < Parts.ORDER.size() and Parts.ORDER[idx] in world.usable_parts(me):
			_select(Parts.ORDER[idx])


func _build_slots() -> void:
	for c in slot_row.get_children():
		c.queue_free()
	slot_row.add_child(UiTheme.label("Designs:", 13, UiTheme.MUTED))
	for i in SLOTS:
		var has: bool = not (slots[i] as Array).is_empty()
		var save := UiTheme.button("Save %d" % (i + 1), _save_slot.bind(i), 13)
		slot_row.add_child(save)
		var load := UiTheme.button("Load %d" % (i + 1), _load_slot.bind(i), 13)
		load.disabled = not has
		if has:
			var d := ShipDesign.from_array(slots[i])
			load.tooltip_text = "%d parts, worth %d scrap" % [d.size(), ShipDesign.cost(d)]
		slot_row.add_child(load)
	if not hulk.is_empty():
		var hb := UiTheme.button("Load hulk", _load_hulk, 13)
		hb.tooltip_text = "The layout of the last derelict you towed home. Parts you can't build yet become hull."
		slot_row.add_child(hb)


## Loads the last towed hulk's layout: unknown parts become hull, and it gets a bridge.
func _load_hulk() -> void:
	var d := ShipDesign.from_array(hulk)
	if d.is_empty():
		return
	for c in d.keys():
		# Deep hulks can sprawl past the grid; trim them to what the yard can hold.
		if absi(c.x) > ShipDesign.HALF or absi(c.y) > ShipDesign.HALF:
			d.erase(c)
		elif not (d[c] in world.usable_parts(me)):
			d[c] = "hull"
	d[Vector2i.ZERO] = "bridge"
	grid.push_undo()
	grid.design = d
	grid.mounts = {}
	grid._update_bad()
	notice = ""
	_refresh()
	set_notice("Loaded the hulk's layout. Fix anything marked in red, then launch.")


func _save_slot(i: int) -> void:
	slots[i] = ShipDesign.to_array(grid.design, grid.mounts)
	_build_slots()
	slots_changed.emit(slots)
	set_notice("Saved to slot %d." % (i + 1))


func _load_slot(i: int) -> void:
	var d := ShipDesign.from_array(slots[i])
	if d.is_empty():
		return
	grid.push_undo()
	grid.design = d
	grid.mounts = ShipDesign.mounts_from_array(slots[i])
	grid._update_bad()
	notice = ""
	_refresh()
