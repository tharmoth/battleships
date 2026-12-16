## Entry point: wires the simulation to the screen, keyboard and mouse.
## Steps the world at a fixed 60 Hz in _physics_process.
extends Node

const SAVE_PATH := "user://battleships_save.json"
const SETTINGS_PATH := "user://battleships_settings.json"

enum Mode { TITLE, PLAYING }

var mode := Mode.TITLE
var world: SimWorld
var me := 0
var paused := false
var menu_open := false
var pending_actions: Array = []
## The ΔV layout (WASD thrusters, Q/E turn, Shift main engine, mouse helm): the default.
var tank_controls := true
var muted := false
var music_on := true
var shake_on := true
## Tick before which faction pilots keep quiet on the comms (so the feed isn't spam).
var chatter_quiet := 0
## Warned about minelayers this sortie.
var mine_warned := false
## Set when a towed hulk is sold, shown in the sortie report.
var salvage_note := ""
## Effects level: 0 = shake and film grade, 1 = film grade only, 2 = neither.
var fx_level := 0
var post: ColorRect
## Best arena wave reached on this device.
var arena_best := 0
## The day number of the daily challenge being flown, or -1.
var daily_day := -1
## Best wave in a daily challenge, and the day it was flown.
var daily_best_day := -1
var daily_best_wave := 0
## The captain's chosen paint (index into ShipArt.PAINTS, -1 for the seat's colour).
var paint := -1
## 0 relaxed, 1 normal, 2 hard (applies to every campaign you host).
var difficulty := 1

var starfield: Starfield
var view: WorldView
var ui_root: Control
var hud: Hud
var shipyard: Shipyard
var menu: TitleMenu
var online_panel: OnlinePanel
var net: NetSession = null
var relay_url := "ws://localhost:8765"
var net_wait := 0.0
var sfx: Sfx
var last_state := ""
var design_slots: Array = [[], [], []]


## Small screens (phones held sideways, tiny windows) get a smaller design size,
## so text stays readable instead of shrinking to a few pixels.
var rotate_note: ColorRect = null
## When the last "clamps locked" note showed (it repeats while autopilot keeps trying).
var refused_ms := -100000


func _fit_screen() -> void:
	var root := get_tree().root
	var px := Vector2(DisplayServer.window_get_size())
	var dpr := maxf(1.0, DisplayServer.screen_get_scale())
	var css := px / dpr
	# The yard needs about 1070 design pixels across, so small sizes stay 1088 wide
	# and only lose height (expand aspect adds width back on wide phones).
	var want := Vector2i(1280, 720)
	if css.y < 470.0 or css.x < 720.0:
		want = Vector2i(1088, 540)
	elif css.y < 600.0 or css.x < 1000.0:
		want = Vector2i(1088, 612)
	if root.content_scale_size != want:
		root.content_scale_size = want
	# A phone held upright can't fit the yard or the HUD: ask for it sideways.
	var upright := css.y > css.x * 1.1 and css.x < 700.0
	if upright and rotate_note == null:
		var layer := CanvasLayer.new()
		layer.layer = 100
		add_child(layer)
		rotate_note = ColorRect.new()
		rotate_note.color = Color(0.01, 0.015, 0.03, 0.96)
		rotate_note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(rotate_note)
		rotate_note.visible = false
		var l := Label.new()
		l.text = "BATTLESHIPS\n\nTurn your phone sideways to play"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_override("font", UiTheme.font())
		l.add_theme_font_size_override("font_size", 44)
		l.add_theme_color_override("font_color", Color(0.95, 0.68, 0.3))
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		rotate_note.add_child(l)
	if rotate_note != null:
		if upright and not rotate_note.visible and mode == Mode.PLAYING and not menu_open and world != null:
			_open_pause()
		rotate_note.visible = upright


func _ready() -> void:
	# Everything drawn by hand (HUD, map, labels in space) uses the terminal face too.
	ThemeDB.fallback_font = UiTheme.font()
	get_tree().root.size_changed.connect(_fit_screen)
	_fit_screen()
	_load_settings()
	_setup_input()
	var bg := CanvasLayer.new()
	bg.layer = -10
	add_child(bg)
	starfield = Starfield.new()
	bg.add_child(starfield)
	view = WorldView.new()
	add_child(view)
	starfield.view = view
	# A film grade over the world (not over the menus and HUD).
	var post_layer := CanvasLayer.new()
	post_layer.layer = 5
	add_child(post_layer)
	post = ColorRect.new()
	post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = preload("res://assets/shaders/post.gdshader")
	post.material = pm
	post_layer.add_child(post)
	var ui := CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	ui_root = Control.new()
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.theme = UiTheme.build()
	ui.add_child(ui_root)
	hud = Hud.new()
	ui_root.add_child(hud)
	perf_meter = PerfMeter.new()
	ui_root.add_child(perf_meter)
	perf_meter.context_source = _perf_context
	map_view = MapView.new()
	ui_root.add_child(map_view)
	hud.map = map_view
	touch = TouchControls.new()
	ui_root.add_child(touch)
	touch.hide()
	touch.pressed_button.connect(_on_touch_button)
	touch.helm_gesture.connect(_on_touch_helm)
	shipyard = Shipyard.new()
	ui_root.add_child(shipyard)
	shipyard.hide()
	shipyard.launch_requested.connect(_on_launch)
	shipyard.menu_requested.connect(_open_pause)
	shipyard.license_requested.connect(func(): pending_actions.append({"type": "buy_license", "player": me}))
	shipyard.wingman_requested.connect(func(): pending_actions.append({"type": "hire_wingman", "player": me}))
	shipyard.rerun_requested.connect(func(): _start_arena(daily_day >= 0))
	shipyard.perk_requested.connect(func(id): pending_actions.append({"type": "pick_perk", "player": me, "id": id}))
	shipyard.upgrade_requested.connect(func(id): pending_actions.append({"type": "buy_upgrade", "player": me, "id": id}))
	shipyard.paint_requested.connect(func(pn: int):
		paint = pn
		_save_settings()
		pending_actions.append({"type": "paint", "player": me, "paint": pn}))
	shipyard.skip_job_requested.connect(func(): pending_actions.append({"type": "skip_contract", "player": me}))
	shipyard.slots_changed.connect(func(sl: Array):
		design_slots = sl.duplicate(true)
		_save())
	menu = TitleMenu.new()
	ui_root.add_child(menu)
	menu.continue_pressed.connect(func(): _start(true))
	menu.new_game_pressed.connect(func(): _start(false))
	menu.arena_pressed.connect(_start_arena)
	menu.daily_pressed.connect(func(): _start_arena(true))
	menu.resume_pressed.connect(_resume)
	menu.abandon_pressed.connect(func():
		pending_actions.append({"type": "eject", "player": me})
		_resume())
	menu.quit_to_title.connect(_quit_to_title)
	menu.controls_toggled.connect(_toggle_controls)
	menu.sound_toggled.connect(_cycle_sound)
	menu.difficulty_toggled.connect(_cycle_difficulty)
	menu.shake_toggled.connect(func():
		fx_level = (fx_level + 1) % 3
		_apply_fx()
		_save_settings())
	menu.online_pressed.connect(func():
		menu.hide()
		online_panel.open(relay_url))
	help_panel = HelpPanel.new()
	ui_root.add_child(help_panel)
	help_panel.hide()
	menu.help_pressed.connect(func():
		menu.hide()
		help_panel.open())
	menu.report_pressed.connect(write_report)
	menu.records_pressed.connect(func():
		menu.hide()
		help_panel.open_records(world.profile() if paused_mode_menu() else _read_save(), not paused_mode_menu()))
	help_panel.export_requested.connect(_export_save)
	help_panel.import_requested.connect(_import_save)
	help_panel.closed.connect(func():
		help_panel.hide()
		if paused_mode_menu():
			menu.show_pause(net != null, world.arena)
		else:
			_show_title(FileAccess.file_exists(SAVE_PATH)))
	online_panel = OnlinePanel.new()
	ui_root.add_child(online_panel)
	online_panel.hide()
	online_panel.back_requested.connect(func():
		online_panel.hide()
		_show_title(FileAccess.file_exists(SAVE_PATH)))
	online_panel.relay_changed.connect(func(u: String):
		relay_url = u
		_save_settings())
	online_panel.start_requested.connect(_start_online)
	menu.set_controls_label(_controls_text())
	menu.set_sound_label(_sound_text())
	menu.set_difficulty_label(_difficulty_text())
	_apply_fx()
	_web_params()
	sfx = Sfx.new()
	add_child(sfx)
	sfx.muted = muted
	music = Music.new()
	add_child(music)
	music.muted = muted or not music_on
	# A quiet world turning behind the title screen.
	world = SimWorld.new(1)
	world.add_player("Captain")
	view.set_world(world, 0)
	hud.hide()
	_show_title(FileAccess.file_exists(SAVE_PATH))
	_debug_args()


# ---------------------------------------------------------------- debug hooks

var shot_path := ""
var shot_frame := -1
var bot := false
## --hulk: the torch stays on the nearest part of a hulk spawned ahead (debug).
var hulk_demo := false
var pilot: BotPilot = null
var goals: Goals = null
var music: Music = null
var map_view: MapView = null
var touch: TouchControls = null
var help_panel: HelpPanel = null
var was_critical := false
## The sortie in flight: when it left, kills and blueprints at launch. Shown as a report on docking.
var sortie := {}
## Aces that have already taunted this captain (once a session each).
var taunted: Array = []
var medals_seen: Array = []
## The world whose captain has had the first-launch briefing.
var briefed: SimWorld = null
var sortie_report := ""
var frames := 0


## Command-line hooks for automated screenshots and playtests:
##   -- --autostart --launch --bot --shot=out.png --shot-frame=300 --pos=x,y
## Others: --near-boss, --kill-boss (the boss dies at frame 100), --tow (a hulk to tow
## at frame 60), --scrap-field (loose scrap around the ship at frame 60), --hulk (a hulk ahead, torch held on it), --ice (an ice field, one rock cracked, tanks low), --distress, --map, --hurt, --records, --arena, --unlock-all. These
## poke the world directly, so never use them in a co-op game.
func _debug_args() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--shot-frame="):
			shot_frame = int(a.substr(13))
		elif a.begins_with("--paint="):
			paint = int(a.substr(8))
		elif a.begins_with("--dock-at="):
			dock_frame = int(a.substr(10))
		elif a.begins_with("--frame-check="):
			fc_name = a.substr(14)
		elif a.begins_with("--frames="):
			fc_frames = int(a.substr(9))
		elif a.begins_with("--frame-out="):
			fc_out = a.substr(12)
		elif a.begins_with("--fc-hide="):
			fc_hide = a.substr(10).split(",")
		elif a.begins_with("--replay="):
			replay_path = a.substr(9)
		elif a.begins_with("--from="):
			fc_from = int(a.substr(7))
		elif a.begins_with("--report-at="):
			report_frame = int(a.substr(12))
	if replay_path != "":
		if not _replay_setup(replay_path):
			get_tree().quit(2)
			return
		if fc_out != "":
			fc_name = "replay"
			_fps_checked = true
		return
	if fc_name != "":
		_frame_check_setup(args)
		return
	bot = "--bot" in args
	if "--records" in args:
		menu.hide()
		help_panel.open_records(world.profile())
	if "--help-page" in args:
		menu.hide()
		help_panel.open()
	if "--pad" in args:
		pad_mode = true
		_make_focusable(ui_root)
	if "--autostart" in args or "--arena" in args or "--daily" in args:
		if "--arena" in args or "--daily" in args:
			_start_arena("--daily" in args)
		else:
			_start(false)
		for a in args:
			if a.begins_with("--bank="):
				world.bank = int(a.substr(7))
			elif a == "--unlock-all":
				world.unlocks = Parts.ORDER.duplicate()
				world.totals.kills = maxi(int(world.totals.kills), 5)
			elif a == "--hulk":
				shipyard.hulk = ShipDesign.to_array(EnemyDesigner.build(world.rng, 260, 1.5, "raider"))
			elif a.begins_with("--job="):
				for k in 40:
					if str(world.contract.kind) == a.substr(6):
						break
					SimContracts.skip(world, me)
		if "--wingman" in args:
			world.players[me]["wing"] = SimWingman.budget(world, me)
		_sync_screens(true)
		if "--yard-demo" in args:
			# Every adjacency rule on show: linked and unlinked holds, a conduit, boosters.
			var dd := {}
			for e in [[0, 0, "bridge"], [0, -1, "intake"], [-1, -1, "cargo"], [1, -1, "cargo"],
					[-2, -1, "conduit"], [-3, -1, "cargo"], [3, 1, "cargo"],
					[-1, 0, "cannon"], [1, 0, "cannon"], [-2, 0, "rangefinder"], [2, 0, "coolant"], [-1, 1, "overcharger"], [1, 1, "coupling"],
					[-1, 2, "engine"], [1, 2, "engine"], [0, 2, "injector"], [0, 1, "reactor"], [-2, 1, "tank"], [-2, 2, "tank"],
					[2, 1, "bulkhead"], [3, 0, "plate"], [4, 0, "plate"], [3, -1, "laser"], [-3, 0, "shield"], [-4, 0, "battery"]]:
				dd[Vector2i(e[0], e[1])] = e[2]
			world.unlocks = Parts.ORDER.duplicate()
			shipyard.grid.set_design(dd)
			shipyard.grid.changed.emit()
		if "--yard-mounts" in args:
			# Fixed guns turned at placement: a broadside pair, a bow railgun, a hovered arc.
			var dd := {}
			for e in [[0, 0, "bridge"], [0, -1, "hull"], [0, -2, "rail"], [-1, 0, "cannon"], [1, 0, "cannon"],
					[-1, -1, "laser"], [1, -1, "laser"], [0, 1, "reactor"], [-1, 1, "tank"], [1, 1, "tank"],
					[-1, 2, "engine"], [1, 2, "engine"], [0, 2, "missile"], [-2, 0, "flak"], [2, 0, "flak"], [-2, 1, "rcs"], [2, 1, "rcs"]]:
				dd[Vector2i(e[0], e[1])] = e[2]
			world.unlocks = Parts.ORDER.duplicate()
			shipyard.grid.set_design(dd, {Vector2i(-1, 0): 3, Vector2i(1, 0): 1, Vector2i(-2, 0): 3, Vector2i(2, 0): 1})
			shipyard.grid.hover = Vector2i(1, 0)
			shipyard.grid.changed.emit()
		if "--yard-fuel" in args:
			# A dry engine (no tank reaches it) and thrusters with and without leverage.
			var df := {}
			for e in [[0, 0, "bridge"], [0, -1, "intake"], [-1, 0, "cannon"], [1, 0, "cannon"], [0, 1, "reactor"],
					[-1, 1, "engine"], [1, 1, "engine"], [-2, 1, "tank"], [-3, 0, "rcs"], [3, 0, "rcs"], [-2, 0, "hull"], [2, 0, "hull"]]:
				df[Vector2i(e[0], e[1])] = e[2]
			world.unlocks = Parts.ORDER.duplicate()
			shipyard.grid.set_design(df)
			shipyard.grid.hover = Vector2i(1, 1)
			shipyard.grid.changed.emit()
		if "--load-hulk" in args and not shipyard.hulk.is_empty():
			shipyard._load_hulk.call_deferred()
		if "--share" in args:
			shipyard._open_share.call_deferred()
		if "--launch" in args:
			var ld := []
			if "--armed" in args:
				# A manipulator arm and a pair of haul drones on the starter.
				var dd := ShipDesign.starter()
				dd[Vector2i(-2, -1)] = "arm"
				dd[Vector2i(2, -1)] = "haul"
				world.unlocks = Parts.ORDER.duplicate()
				world.bank = maxi(world.bank, 300)
				ld = ShipDesign.to_array(dd)
			if "--yard-mounts" in args:
				world.bank = maxi(world.bank, 600)
				ld = ShipDesign.to_array(shipyard.grid.design, shipyard.grid.mounts)
			if "--drones" in args:
				var dd := ShipDesign.starter()
				dd[Vector2i(0, -2)] = "drone_bay"
				dd[Vector2i(0, -3)] = "drone_bay"
				world.unlocks = Parts.ORDER.duplicate()
				world.bank = maxi(world.bank, 200)
				ld = ShipDesign.to_array(dd)
			if "--deep-parts" in args:
				var dd := ShipDesign.starter()
				dd[Vector2i(0, -2)] = "fusion"
				dd[Vector2i(-1, -2)] = "ion"
				dd[Vector2i(1, -2)] = "ion"
				dd[Vector2i(-2, 0)] = "plate"
				dd[Vector2i(2, 0)] = "plate"
				world.unlocks = Parts.ORDER.duplicate()
				world.bank = maxi(world.bank, 400)
				ld = ShipDesign.to_array(dd)
			pending_actions.append({"type": "launch", "player": me, "design": ld})
		if "--near-boss" in args:
			_debug_pos = world.boss_pos - world.boss_pos.normalized() * 1000.0
		if "--distress" in args:
			# A call comes in two seconds after launch, a few km out.
			world.distress_next = world.tick + 120
			if _debug_pos == Vector2.INF:
				_debug_pos = Vector2(0, -3200)
		if "--escort" in args:
			world.contract = {"kind": "escort", "need": 1, "have": 0, "reward": 150, "x": 900.0, "y": -2300.0, "ace": -1}
		if "--near-mines" in args:
			for r in range(1, 12):
				for x in range(-r, r + 1):
					for y in range(-r, r + 1):
						if _debug_pos == Vector2.INF and world.has_minefield(Vector2i(x, y)):
							_debug_pos = (Vector2(x, y) + Vector2(0.5, 0.5)) * SimWorld.SECTOR + Vector2(0, 500)
		if "--near-storm" in args:
			for r in range(1, 14):
				for x in range(-r, r + 1):
					for y in range(-r, r + 1):
						if _debug_pos == Vector2.INF and world.storm_at(Vector2i(x, y)):
							_debug_pos = (Vector2(x, y) + Vector2(0.5, 0.5)) * SimWorld.SECTOR
		if "--near-fort" in args:
			for r in range(1, 12):
				for x in range(-r, r + 1):
					for y in range(-r, r + 1):
						if _debug_pos == Vector2.INF and world.has_fort(Vector2i(x, y)):
							_debug_pos = (Vector2(x, y) + Vector2(0.5, 0.5)) * SimWorld.SECTOR + Vector2(0, 420)
		if "--near-job" in args:
			var jp := Vector2(float(world.contract.x), float(world.contract.y))
			_debug_pos = jp - jp.normalized() * 450.0
		if "--near-ace" in args:
			_debug_pos = world.ace_pos[0] - world.ace_pos[0].normalized() * 500.0
		for a in args:
			if a.begins_with("--waypoint="):
				var wxy := a.substr(11).split(",")
				map_view.waypoint = Vector2(float(wxy[0]), float(wxy[1]))
			if a.begins_with("--pos="):
				var xy := a.substr(6).split(",")
				_debug_pos = Vector2(float(xy[0]), float(xy[1]))
			if a.begins_with("--room=") and world.rooms_on:
				# The middle of a room (lattice x,y), charted along with the way there.
				var rxy := a.substr(7).split(",")
				var rr := Vector2i(int(rxy[0]), int(rxy[1]))
				_debug_pos = SimRooms.center(rr) + Vector2(0, 300)
				var cur := rr
				for k in 16:
					SimRooms.chart(world, cur, 2)
					if cur == SimRooms.HOME:
						break
					cur = SimRooms.next_hop(world, cur, SimRooms.HOME)


var _debug_pos := Vector2.INF
var dock_frame := -1
var perf := "--perf" in OS.get_cmdline_user_args()
var perf_draw := 0
var perf_n := 0


func _process(_d: float) -> void:
	var pt := Probe.t()
	_process_body(_d)
	Probe.add("proc.main", pt)


func _process_body(_d: float) -> void:
	frames += 1
	_watch_frame_rate(_d)
	if world != null:
		ShipArt.local_player = me
		ShipArt.paints.resize(world.players.size())
		for i in world.players.size():
			ShipArt.paints[i] = int(world.players[i].get("paint", -1))
	_pad_focus()
	shipyard.grid.pad_enabled = not menu_open and not help_panel.visible and not online_panel.visible and not shipyard.prize_open()
	var flying: bool = mode == Mode.PLAYING and not menu_open and world.players[me].state == "flying"
	if mode == Mode.PLAYING and not map_view.visible and not hud.visible and world.players[me].state != "docked" and not fc_hide.has("hud"):
		hud.visible = true
	if touch.visible != flying:
		touch.visible = flying
		touch.release_all()
	if flying:
		var ts := world.player_ship(me)
		_note_storm(ts)
		_note_engines(ts)
		_note_fuel(ts)
		touch.show_dock = ts != null and ts.pos.length() < SimWorld.DOCK_RADIUS and hud.dock_worth
		touch.show_cut = ts != null and ts.tow >= 0
		touch.show_torch = ts != null and not world.cut_target(ts).is_empty()
		if not touch.show_torch:
			touch.cutting = false
		if ts != null:
			var burn := clampf(absf(ts.thrust) + absf(ts.strafe) * 0.6, 0.0, 1.0)
			sfx.engine(burn * (1.3 if ts.boost and ts.energy > 1.0 else 1.0), _d)
			sfx.torch(0.0 if ts.cut.is_empty() else (1.0 if ts.cut.get("on", false) else 0.3 + 0.3 * float(randf() < 0.3)), _d)
		else:
			sfx.engine(0.0, _d)
			sfx.torch(0.0, _d)
	else:
		sfx.engine(0.0, _d)
		sfx.torch(0.0, _d)
	hud.touch = touch.active
	hud.classic = tank_controls
	if _debug_pos != Vector2.INF and world != null and world.player_ship(me) != null:
		world.player_ship(me).pos = _debug_pos
		if "--map" in OS.get_cmdline_user_args():
			map_view.world = world
			map_view.me = me
			map_view.show()
		if "--hurt" in OS.get_cmdline_user_args():
			var hs := world.player_ship(me)
			for c in hs.cells:
				hs.cells[c].hp = hs.cells[c].max * 0.25
		view.camera.position = _debug_pos
		view.camera.reset_smoothing()
		_debug_pos = Vector2.INF
	if frames == 90 and "--ping" in OS.get_cmdline_user_args() and world.player_ship(me) != null:
		var pp := world.player_ship(me).pos
		pending_actions.append({"type": "ping", "player": me, "x": int(pp.x + 250), "y": int(pp.y - 120)})
		pending_actions.append({"type": "ping", "player": me, "x": int(pp.x - 2500), "y": int(pp.y)})
	if frames == 60 and net == null and "--rammer" in OS.get_cmdline_user_args() and world.player_ship(me) != null:
		var rs := world.player_ship(me)
		var rd := EnemyDesigner.build(world.rng, 200, 2.2, "raider", "scrappers")
		var top := 0
		for c in rd:
			if c.x == 0:
				top = mini(top, c.y)
		rd[Vector2i(0, top - 1)] = "prow"
		var rr := world._spawn_enemy(rd, rs.pos + Vector2(600, -300), "raider", 2.2, Vector2i(999, 999))
		rr.faction = "scrappers"
		rr.ai["target"] = rs.id
		rr.ai["hunt"] = true
	if frames == 1300 and "--pause" in OS.get_cmdline_user_args() and mode == Mode.PLAYING:
		_open_pause()
	if frames == 60 and net == null and "--raid" in OS.get_cmdline_user_args() and world.player_ship(me) != null:
		world.totals.kills = maxi(int(world.totals.kills), 8)
		world.raid_next = world.tick + 1
	if frames == 70 and "--autopilot" in OS.get_cmdline_user_args() and world.player_ship(me) != null:
		_toggle_autopilot()
	if frames == 60 and net == null and "--minelayer" in OS.get_cmdline_user_args() and world.player_ship(me) != null:
		var ms := world.player_ship(me)
		var ml := world._spawn_enemy(EnemyDesigner.build(world.rng, 220, 2.4, "raider", "bastion"), ms.pos + Vector2(400, -200), "raider", 2.4, Vector2i(999, 999))
		ml.faction = "bastion"
		ml.ai["layer"] = true
		ml.ai["target"] = ms.id
		ml.ai["hunt"] = true
	if frames == 60 and net == null and "--scrap-field" in OS.get_cmdline_user_args() and world.player_ship(me) != null:
		# A spread of loose chunks at all sorts of speeds, to see how they handle.
		var ss := world.player_ship(me)
		for k in 14:
			var at := ss.pos + VMath.rotate(Vector2(0, -1), k * 0.45) * (120.0 + k * 22.0)
			world._drop_scrap(at, VMath.rotate(Vector2(1, 0), k * 1.7) * float(k * 18), 6 + k % 7)
	if frames == 70 and net == null and "--lock" in OS.get_cmdline_user_args() and world.player_ship(me) != null:
		# Lock the nearest chunk and close in on it, as if W were held.
		_helm_lock(Vector2.INF)
		helm_debug_close = 1.0
	if net == null and frames >= 75 and frames <= 95 and world.player_ship(me) != null:
		_debug_rdrag()
	if frames == 60 and net == null and "--hulk" in OS.get_cmdline_user_args() and world.player_ship(me) != null:
		# A raider dies right ahead, drifting with us: hold the torch on what's left.
		var hs := world.player_ship(me)
		var hr := world._spawn_enemy(EnemyDesigner.build(world.rng, 260, 1.5, "raider"), hs.pos + hs.f * 150.0, "raider", 1.5, Vector2i(999, 999))
		hr.vel = hs.vel
		world._kill(hr)
		hulk_demo = true
	if frames == 60 and net == null and "--ice" in OS.get_cmdline_user_args() and world.player_ship(me) != null:
		# Jump to the nearest ice field and crack one rock open, with the tanks half empty.
		var is_ := world.player_ship(me)
		for yy in range(-6, 7):
			for xx in range(-6, 7):
				world._ensure_sector(Vector2i(xx, yy))
		var best: SimRock = null
		for rk in world.rocks:
			if rk.ice and (best == null or rk.pos.length() < best.pos.length()):
				best = rk
		if best != null:
			is_.pos = best.pos + Vector2(0, best.radius + 170.0)
			is_.vel = Vector2.ZERO
			is_.f = Vector2(0, -1)
			is_.fuel = float(is_.stats.fuel) * 0.15
			world._damage_rock(best, 1.0e6, best.pos, is_.id)
			world._flush_rocks()
	if frames == 60 and "--tow" in OS.get_cmdline_user_args() and world.player_ship(me) != null:
		var ts := world.player_ship(me)
		ts.stats.magnet = 170.0
		var wr := world._spawn_enemy(EnemyDesigner.build(world.rng, 200, 1.5, "raider"), ts.pos + Vector2(140, -60), "wreck", 1.5, Vector2i(999, 999))
		wr.ai = {"spin": 0.1}
		wr.blueprint = "laser"
	if frames == 60 and net == null and "--engines-off" in OS.get_cmdline_user_args() and world.player_ship(me) != null:
		var es := world.player_ship(me)
		for c in es.cells.keys():
			if es.cells.has(c) and es.cells[c].id == "engine":
				world._destroy_cell(es, c, -1)
	if frames == 60 and net == null and world != null and world.player_ship(me) != null:
		# --fuel=P: start the sortie with P% of a tank (to see the fuel alarms).
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--fuel="):
				var fs := world.player_ship(me)
				fs.fuel = float(fs.stats.get("fuel", 0.0)) * float(a.substr(7)) / 100.0
	if frames == 30 and net == null and "--prize" in OS.get_cmdline_user_args() and world != null:
		SimPerks.earn(world)
		shipyard.refresh_prize()
	if frames == 100 and "--kill-boss" in OS.get_cmdline_user_args() and world.get_ship(world.boss_id) != null:
		# Debug only (it bypasses the step, so it would desync a co-op game): show its events too.
		var n0 := world.events.size()
		world._kill(world.get_ship(world.boss_id))
		var fresh := world.events.slice(n0)
		view.on_events(fresh)
		_handle_events(fresh)
	if dock_frame > 0 and frames == dock_frame and world.players[me].state == "flying":
		world.player_ship(me).pos = Vector2.ZERO
		world.player_ship(me).scrap = 137
		pending_actions.append({"type": "dock", "player": me})
	if perf and world != null:
		perf_draw += view.draw_us
		perf_n += 1
		if perf_n == 120:
			var cells := 0
			for o in world.ships:
				cells += o.cells.size()
			print("perf: draw %.2f ms avg, fps %d, ships %d, cells %d, shots %d" % [perf_draw / 120000.0, Engine.get_frames_per_second(), world.ships.size(), cells, world.shots.size()])
			perf_draw = 0
			perf_n = 0
	if report_frame > 0 and frames == report_frame:
		write_report()
		get_tree().quit()
	if shot_frame > 0 and frames == shot_frame:
		var img := get_viewport().get_texture().get_image()
		img.save_png(shot_path)
		print("saved ", shot_path)
		get_tree().quit()


# ---------------------------------------------------------------- reports

var perf_meter: PerfMeter
## The flight so far, for a report: the seed and save the session began from, and each
## tick's input (as co-op sends it: NetSession.encode_input) and actions, kept only
## when they change. The game is deterministic, so this plays the flight again exactly
## (--replay, tools/frame_check.py --report). Solo campaigns only.
var rec: Dictionary = {}
var _rec_enc := {}
var _rec_zoom := -1.0
## A report being played again (--replay=FILE): its replay, and how far through.
var replay: Dictionary = {}
var _replay_i := 0
var _replay_enc := {}
const REPORT_DIR := "user://reports"
## Rows kept at most (several hours of flying); past that a report has no replay end.
const REC_MAX := 2000000


func _rec_begin(world_seed: int, prof: Dictionary, resume: bool) -> void:
	rec = {}
	if world.arena or net != null:
		return
	rec = {"seed": world_seed, "profile": prof.duplicate(true), "resume": resume, "difficulty": world.difficulty, "start_tick": world.tick, "rooms": world.rooms_on,
		"window": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y], "ticks": PackedStringArray()}
	_rec_enc = {}
	_rec_zoom = -1.0


## A change between ticks that isn't input (difficulty): played back at the same tick.
func _rec_note(key: String, value) -> void:
	if not rec.is_empty():
		rec.ticks.append(JSON.stringify([world.tick, null, null, null, {key: value}]))


## Records this tick and returns the input as the world will get it (rounded as co-op rounds
## it, so the recording plays back the same).
func _rec_tick(inp: Dictionary, acts: Array) -> Dictionary:
	var enc := NetSession.encode_input(inp)
	var z := snappedf(view.zoom_target, 0.001)
	var row := [world.tick, null, null, null]
	var keep := false
	if enc != _rec_enc:
		row[1] = enc
		_rec_enc = enc
		keep = true
	if not acts.is_empty():
		row[2] = var_to_str(acts)
		keep = true
	if z != _rec_zoom:
		row[3] = z
		_rec_zoom = z
		keep = true
	# Each row as compact JSON text: an hour's flight is a few hundred thousand of them.
	if keep and rec.ticks.size() < REC_MAX:
		rec.ticks.append(JSON.stringify(row))
	return NetSession.decode_input(enc)


## Where things stand, to tell whether a replay kept to the recording.
func _replay_check() -> Dictionary:
	var s := world.player_ship(me)
	return {"tick": world.tick, "ships": world.ships.size(), "bank": world.bank, "kills": int(world.totals.get("kills", 0)),
		"x": snappedf(s.pos.x, 0.01) if s != null else 0.0, "y": snappedf(s.pos.y, 0.01) if s != null else 0.0,
		"scrap": s.scrap if s != null else -1}


func _replay_row(i: int) -> Array:
	var row = replay.ticks[i]
	if row is String:
		row = JSON.parse_string(row)
		replay.ticks[i] = row
	return row


## The next tick of the report being played: [input, actions].
func _replay_tick() -> Array:
	var end: Dictionary = replay.get("end", {})
	if not end.is_empty() and world.tick == int(end.tick):
		var now := _replay_check()
		var same := true
		for k in end:
			if str(end[k]) != str(now[k]) and not (end[k] is float and absf(float(end[k]) - float(now[k])) < 0.02):
				same = false
		print("replay: %s at tick %d" % ["matches the recording" if same else "PARTED from the recording %s vs %s" % [now, end], world.tick])
	var acts: Array = []
	var ticks: Array = replay.ticks
	while _replay_i < ticks.size() and int(_replay_row(_replay_i)[0]) <= world.tick:
		var row: Array = _replay_row(_replay_i)
		_replay_i += 1
		if int(row[0]) < world.tick:
			continue
		if row[1] != null:
			_replay_enc = row[1]
		if row[2] != null:
			acts.append_array(str_to_var(row[2]))
		if row[3] != null:
			view.zoom_target = float(row[3])
		if row.size() > 4 and row[4] is Dictionary and row[4].has("d"):
			world.difficulty = int(row[4].d)
	if fc_name == "" and _replay_i >= ticks.size() and world.tick == int(replay.get("end", {}).get("tick", -1)):
		hud.message("Replay finished: from here the ship is yours.")
	return [NetSession.decode_input(_replay_enc), acts]


## What the frame meter notes with a slow frame: where the ship was and what was around.
func _perf_context() -> Dictionary:
	if mode != Mode.PLAYING or world == null or world.players[me].state != "flying":
		return {}
	var s := world.player_ship(me)
	if s == null:
		return {}
	var cells := 0
	for o in world.ships:
		cells += o.cells.size()
	return {"tick": world.tick, "x": int(s.pos.x), "y": int(s.pos.y), "km": snappedf(s.pos.length() / 1000.0, 0.1),
		"danger": snappedf(world.danger_at(s.pos), 0.1), "zoom": snappedf(view.camera.zoom.x, 0.01),
		"ships": world.ships.size(), "cells": cells, "my_cells": s.cells.size(), "shots": world.shots.size(),
		"pickups": world.pickups.size(), "rocks": world.rocks.size(), "smoke": view.smoke.puffs.size(),
		"fx": fx_level, "grade": post.visible}


## F8 or the pause menu: writes what an agent needs to see the lag (or bug) the player saw,
## gzipped JSON: the frame meter's numbers and the flight's replay. On the web it downloads.
func write_report() -> void:
	if not rec.is_empty():
		rec["end"] = _replay_check() if rec.ticks.size() < REC_MAX else {}
	var info := {
		"format": 1, "written": Time.get_datetime_string_from_system(true),
		"version": str(ProjectSettings.get_setting("application/config/version", "")),
		"engine": Engine.get_version_info().string,
		"settings": {"fx": fx_level, "grade": post.visible, "shake": view.shake_scale, "classic": tank_controls, "difficulty": difficulty},
		"perf": perf_meter.snapshot(),
		"replay": rec,
	}
	var bytes := JSON.stringify(info).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "-")
	var name := "battleships-report-%s.json.gz" % stamp
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, name, "application/gzip")
		_report_note("Report downloaded: %s. Send it over and the flight can be played back." % name)
		return
	DirAccess.make_dir_recursive_absolute(REPORT_DIR)
	var path := REPORT_DIR + "/" + name
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		hud.message("Couldn't write the report.", UiTheme.MUTED)
		return
	f.store_buffer(bytes)
	f.close()
	print("report written: ", ProjectSettings.globalize_path(path))
	_report_note("Report saved: %s" % ProjectSettings.globalize_path(path))


func _report_note(text: String) -> void:
	hud.message(text, UiTheme.GOLD, 6.0)
	if menu.visible:
		menu.summary_note(text)


## --replay=FILE: plays a report's flight again from the start (with the frame check's
## timing if --frame-out is given too).
func _replay_setup(path: String) -> bool:
	var raw := FileAccess.get_file_as_bytes(path)
	if raw.is_empty():
		push_error("can't read report " + path)
		return false
	var text := raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8() if path.ends_with(".gz") else raw.get_string_from_utf8()
	var info = JSON.parse_string(text)
	if not info is Dictionary or not info.get("replay", {}) is Dictionary or info.replay.is_empty():
		push_error("no replay in report " + path)
		return false
	var r: Dictionary = info.replay
	world = SimWorld.new(int(r.seed))
	me = world.add_player("Captain")
	var prof: Dictionary = r.get("profile", {})
	var resume := bool(r.get("resume", not prof.is_empty()))
	if resume:
		world.load_profile(prof)
	if bool(r.get("rooms", false)):
		world.use_rooms(prof)
	world.difficulty = int(r.get("difficulty", 1))
	net = null
	_enter_game(prof, resume)
	# _enter_game queues the save's paint; the recording has it already.
	pending_actions.clear()
	replay = r
	_replay_i = 0
	_replay_enc = {}
	return true


## --frame-check=NAME (tools/frame_check.py): a scripted flight, the bot at the helm and
## its ship kept whole, that records each frame's time and where it went (Probe) to JSON.
## Run with --fixed-fps 60 so every frame is one tick and a run is the same every time.
const FRAME_CHECKS := {
	# The first minutes: the starter ship by the station.
	"home": {"pos": Vector2(0, 700), "far": false, "big": false},
	"home_far": {"pos": Vector2(0, 700), "far": true, "big": false},
	# High danger (tier 3) in a late-game ship, at the usual zoom and zoomed right out.
	# (In rooms, the middle of a room that deep.)
	"high": {"pos": Vector2(0, -6100), "room": Vector2i(1, -3), "far": false, "big": true},
	"high_far": {"pos": Vector2(0, -6100), "room": Vector2i(1, -3), "far": true, "big": true},
	# Severe (tier 4), zoomed out.
	"severe_far": {"pos": Vector2(4400, -6200), "room": Vector2i(2, -3), "far": true, "big": true},
	# A gunship with one of every weapon against a few raiders: to see the guns.
	"guns": {"pos": Vector2(0, -6100), "room": Vector2i(1, -3), "far": false, "big": true, "ship": "guns"},
}
const FC_GUNS := [
	"...WJKW...",
	"..LCCCCL..",
	".ACRCRCRA.",
	"AIRSTBTRIA",
	"AFOMTRMOFA",
	".PCTGTGCP.",
	"..EfEfEfE.",
]
const FC_SHIP := [
	"...CCJCC...",
	".ACCCCCCCA.",
	"ACRCRCRCRCA",
	"ACRSTBTSRCA",
	"ACOOTRTOOCA",
	"..CTGTGTC..",
	"..EfEfEfE..",
]
const FC_WARMUP := 300
var fc_name := ""
var fc_frames := 1800
var fc_out := ""
var fc_n := -1
## The raiders the "guns" scene keeps alive, to watch the guns on.
var fc_foes: Array = []
var fc_last := 0
var fc_rows: Array = []
var replay_path := ""
## --report-at=N: write a report at frame N and quit (to test reports and replays).
var report_frame := -1
## --from=TICK: a replay runs the world alone (not drawn) up to this tick, then is timed.
var fc_from := -1
## Layers to hide (to see what each costs): world, fx, smoke, dust, stars, hud, post,
## layers (every canvas layer), or parts of the world (station, rocks, ships, debris, flash).
var fc_hide := PackedStringArray()


func _frame_check_setup(_args: PackedStringArray) -> void:
	var sc: Dictionary = FRAME_CHECKS.get(fc_name, {})
	if sc.is_empty():
		push_error("unknown frame check: " + fc_name)
		get_tree().quit(2)
		return
	bot = true
	# The film grade stays as set: the frame-rate watch would turn it off mid-run.
	_fps_checked = true
	_start(false)
	world.unlocks = Parts.ORDER.duplicate()
	world.bank = 5000
	world.license = SimWorld.LICENSE_CELLS.size() - 1
	_sync_screens(true)
	var rows: Array = FC_GUNS if sc.get("ship", "") == "guns" else FC_SHIP
	var ld := ShipDesign.to_array(EnemyDesigner.from_rows(rows)) if sc.big else []
	pending_actions.append({"type": "launch", "player": me, "design": ld})


func _frame_check_tick() -> void:
	var now := Time.get_ticks_usec()
	if fc_name == "replay":
		_frame_check_replay(now)
		return
	var sc: Dictionary = FRAME_CHECKS[fc_name]
	var s := world.player_ship(me) if world != null else null
	if s == null:
		return
	if fc_n < 0:
		# Launched: off to the scene, and start counting.
		s.pos = sc.pos
		if world.rooms_on and sc.has("room"):
			s.pos = SimRooms.center(sc.room) + Vector2(0, 300)
		fc_n = 0
		Probe.on = true
		if sc.get("ship", "") == "guns":
			var k := 0
			for fac in ["corsairs", "bastion", "scrappers"]:
				var at: Vector2 = s.pos + VMath.rotate(Vector2(0, -1), -0.9 + 0.9 * k) * (560.0 + 90.0 * k)
				var e := world._spawn_enemy(EnemyDesigner.build(world.rng, 240, 2.4, "raider", fac), at, "raider", 2.4, Vector2i(999, 999))
				e.faction = fac
				e.ai["target"] = s.id
				e.ai["hunt"] = true
				fc_foes.append(e.id)
				k += 1
	# Kept whole and light, so the bot keeps fighting all run (parts knocked off
	# grow back: a lost ship would mean a death screen and a refit, not a fight).
	var whole: Dictionary = world.players[me].design
	if s.cells.size() < whole.size():
		var keep_vel := s.vel
		var keep_spin := s.spin
		s.setup(whole, s.pos, s.f)
		s.vel = keep_vel
		s.spin = keep_spin
	for c in s.cells:
		s.cells[c].hp = s.cells[c].max
	s.fuel = float(s.stats.get("fuel", 0.0))
	for id in fc_foes:
		var foe := world.get_ship(int(id))
		if foe != null:
			for c in foe.cells:
				foe.cells[c].hp = foe.cells[c].max
	s.scrap = mini(s.scrap, 10)
	_fc_hides()
	if sc.far:
		view.zoom_target = 0.0
		view.zoom_by(1.0)
	fc_n += 1
	_frame_check_row(now, fc_n > FC_WARMUP)
	if fc_n >= FC_WARMUP + fc_frames:
		_frame_check_finish()


## Leaves out the layers --fc-hide names, to see what each costs.
func _fc_hides() -> void:
	var layers := {"fx": view.fx, "smoke": view.smoke, "dust": view.backdrop, "stars": starfield, "hud": hud, "post": post}
	for k in fc_hide:
		if layers.has(k):
			layers[k].visible = false
		elif k == "world":
			view.paint_world = false
		elif k in ["station", "rocks", "ships", "debris", "flash"]:
			view.skip[k] = true
		elif k == "layers":
			for n in get_children():
				if n is CanvasLayer:
					n.visible = false


## A replay under the frame check: fast-forward to --from, then time every frame until
## the recording (or --frames) runs out.
func _frame_check_replay(now: int) -> void:
	if fc_n < 0:
		var ticks: Array = replay.ticks
		var to := fc_from if fc_from >= 0 else int(replay.get("start_tick", 0))
		while world.tick < to and _replay_i < ticks.size():
			var r := _replay_tick()
			var inputs := []
			inputs.resize(world.players.size())
			inputs[me] = r[0]
			world.step(inputs, r[1])
		print("replay: timing from tick ", world.tick)
		fc_n = 0
		Probe.on = true
		fc_last = now
		return
	fc_n += 1
	_fc_hides()
	_frame_check_row(now, true)
	if fc_n >= fc_frames or _replay_done():
		_frame_check_finish()


## Every row played and the recording's last tick reached.
func _replay_done() -> bool:
	var end: Dictionary = replay.get("end", {})
	return _replay_i >= replay.ticks.size() and world.tick > int(end.get("tick", -1))


func _frame_check_row(now: int, keep: bool) -> void:
	var took := Probe.take()
	if keep:
		var cells := 0
		for o in world.ships:
			cells += o.cells.size()
		took["frame"] = now - fc_last
		took["eng.process"] = int(Performance.get_monitor(Performance.TIME_PROCESS) * 1000000.0)
		took["eng.physics"] = int(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000000.0)
		took["eng.objects"] = int(Performance.get_monitor(Performance.OBJECT_COUNT))
		took["eng.nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		took["draw_calls"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		took["primitives"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		took["gpu_us"] = int(RenderingServer.get_frame_setup_time_cpu() * 1000.0)
		took["ships"] = world.ships.size()
		took["cells"] = cells
		took["shots"] = world.shots.size()
		took["pickups"] = world.pickups.size()
		took["rocks"] = world.rocks.size()
		took["puffs"] = view.smoke.puffs.size()
		took["tick"] = world.tick
		took["zoom"] = snappedf(view.camera.zoom.x, 0.01)
		fc_rows.append(took)
	fc_last = now


func _frame_check_finish() -> void:
	if "--fc-tree" in OS.get_cmdline_user_args():
		_fc_dump(get_tree().root)
	var f := FileAccess.open(fc_out if fc_out != "" else "user://frame_check.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"name": fc_name, "frames": fc_rows}))
	f.close()
	get_tree().quit()


func _fc_dump(n: Node) -> void:
	if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
		return
	if n is CanvasItem:
		print("visible: ", n.get_path(), " ", n.get_class())
	for k in n.get_children():
		_fc_dump(k)


## The headless playtest pilot flies (and refits) the local ship.
func _bot_input() -> Dictionary:
	var pt := Probe.t()
	var r := _bot_input_body()
	Probe.add("bot", pt)
	return r


func _bot_input_body() -> Dictionary:
	if pilot == null:
		pilot = BotPilot.new(me)
		pilot.wingmen = true
		pilot.stay_out = fc_name != ""
	var r: Array = pilot.think(world)
	pending_actions.append_array(r[1])
	var inp: Dictionary = r[0]
	if inp.has("aim"):
		view.aim_world = inp["aim"]
	return inp


# ---------------------------------------------------------------- input

## The keyboard in the ΔV layout (the default): W/S/A/D fire the thrusters
## (ahead, astern, to port and starboard), Q/E turn, Shift lights the main engine,
## Space fires, and the mouse flies the helm: left click targets, left-drag sets a
## velocity, right button points the ship.
const KEYS_DV := {
	"move_up": [KEY_W], "move_down": [KEY_S], "move_left": [KEY_A], "move_right": [KEY_D],
	"turn_left": [KEY_Q, KEY_LEFT], "turn_right": [KEY_E, KEY_RIGHT], "main_engine": [KEY_SHIFT],
	"speed_up": [KEY_UP], "speed_down": [KEY_DOWN],
	"boost": [KEY_CTRL], "dock": [KEY_G], "ping": [KEY_V], "salvage": [KEY_B],
	"strafe_left": [], "strafe_right": [], "helm_lock": [KEY_F, KEY_R],
}
## Twin-stick: WASD sets the velocity you want, the mouse aims and the left button fires.
const KEYS_TWIN := {
	"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN], "move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
	"turn_left": [], "turn_right": [], "main_engine": [], "speed_up": [], "speed_down": [],
	"boost": [KEY_SHIFT], "dock": [KEY_E], "ping": [KEY_Q], "salvage": [KEY_F],
	"strafe_left": [KEY_Z], "strafe_right": [KEY_C], "helm_lock": [KEY_R],
}
## The same in both.
const KEYS_ALL := {
	"pause": [KEY_ESCAPE, KEY_P], "fire_key": [KEY_SPACE], "mute": [KEY_F2], "photo": [KEY_F9], "map": [KEY_TAB],
	"cut_tow": [KEY_T], "autopilot": [KEY_H], "perf_meter": [KEY_F3], "report": [KEY_F8], "helm_stop": [KEY_X],
}


## (Re)binds the keyboard, and the left mouse button, for the layout in use.
func _bind_keys() -> void:
	var keys := KEYS_ALL.duplicate()
	keys.merge(KEYS_DV if tank_controls else KEYS_TWIN)
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey:
				InputMap.action_erase_event(action, ev)
		for k in keys[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
	if not InputMap.has_action("fire"):
		InputMap.add_action("fire")
	for ev in InputMap.action_get_events("fire"):
		if ev is InputEventMouseButton:
			InputMap.action_erase_event("fire", ev)
	if not tank_controls:
		# In the ΔV layout the left button is the helm's, and Space fires.
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("fire", mb)


func _setup_input() -> void:
	_bind_keys()
	var rt := InputEventJoypadMotion.new()
	rt.axis = JOY_AXIS_TRIGGER_RIGHT
	rt.axis_value = 1.0
	InputMap.action_add_event("fire", rt)
	var lt := InputEventJoypadMotion.new()
	lt.axis = JOY_AXIS_TRIGGER_LEFT
	lt.axis_value = 1.0
	InputMap.action_add_event("boost", lt)
	var a := InputEventJoypadButton.new()
	a.button_index = JOY_BUTTON_A
	InputMap.action_add_event("dock", a)
	var st := InputEventJoypadButton.new()
	st.button_index = JOY_BUTTON_START
	InputMap.action_add_event("pause", st)
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_BACK
	InputMap.action_add_event("map", back)
	var rs := InputEventJoypadButton.new()
	rs.button_index = JOY_BUTTON_RIGHT_STICK
	InputMap.action_add_event("ping", rs)
	var yb := InputEventJoypadButton.new()
	yb.button_index = JOY_BUTTON_Y
	InputMap.action_add_event("cut_tow", yb)
	var xb := InputEventJoypadButton.new()
	xb.button_index = JOY_BUTTON_X
	InputMap.action_add_event("autopilot", xb)
	var rb := InputEventJoypadButton.new()
	rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	InputMap.action_add_event("salvage", rb)
	var mmb := InputEventMouseButton.new()
	mmb.button_index = MOUSE_BUTTON_MIDDLE
	InputMap.action_add_event("helm_lock", mmb)
	var lb := InputEventJoypadButton.new()
	lb.button_index = JOY_BUTTON_LEFT_SHOULDER
	InputMap.action_add_event("helm_lock", lb)
	var bb := InputEventJoypadButton.new()
	bb.button_index = JOY_BUTTON_B
	InputMap.action_add_event("helm_stop", bb)
	for pair in [["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0],
			["move_up", JOY_AXIS_LEFT_Y, -1.0], ["move_down", JOY_AXIS_LEFT_Y, 1.0]]:
		var j := InputEventJoypadMotion.new()
		j.axis = pair[1]
		j.axis_value = pair[2]
		InputMap.action_add_event(pair[0], j)


func _local_input() -> Dictionary:
	var s := world.player_ship(me)
	if s == null:
		return {}
	if hulk_demo:
		var tg := world.cut_target(s)
		var at: Vector2 = (tg[0] as SimShip).cell_world(tg[1]) if not tg.is_empty() else s.pos + s.f * 200.0
		view.aim_world = at
		# Hold station on the hulk.
		var hold := {"aim": at, "salvage": true}
		if not tg.is_empty():
			var rel: Vector2 = SimWorld.point_vel(tg[0], at) - s.vel
			hold["thrust"] = clampf(rel.dot(s.f) / 15.0, -1.0, 1.0)
			hold["strafe"] = clampf(rel.dot(VMath.right_of(s.f)) / 15.0, -1.0, 1.0)
		return hold
	if touch.active:
		# Not aiming: the ship looks where it is flying.
		var look := s.f
		if touch.firing and touch.aim != Vector2.ZERO:
			look = touch.aim
		elif touch.move != Vector2.ZERO:
			look = touch.move.normalized()
		var t_aim := s.pos + look * 400.0
		view.aim_world = t_aim
		return {"aim": t_aim, "fire": touch.firing, "boost": touch.boosting, "move": touch.move, "salvage": touch.cutting}
	var mouse := view.get_global_mouse_position()
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	var aim := mouse
	if stick.length() > 0.3:
		aim = s.pos + stick.normalized() * 400.0
	view.aim_world = aim
	var inp := {
		"aim": aim,
		"fire": Input.is_action_pressed("fire") or Input.is_action_pressed("fire_key"),
		"boost": Input.is_action_pressed("boost"),
		"salvage": Input.is_action_pressed("salvage"),
	}
	var mv := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var side := Input.get_axis("strafe_left", "strafe_right")
	if side != 0.0:
		inp["strafe"] = side
	# A gamepad's left stick always flies twin-stick: push where you want to go.
	var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if pad.length() > 0.25:
		inp["move"] = pad.limit_length(1.0)
	elif tank_controls:
		# ΔV: the keys are the thrusters themselves, and the main engine is its own key.
		if mv.y != 0.0:
			inp["fwd"] = -mv.y
		if mv.x != 0.0:
			inp["strafe"] = mv.x
		var turn := Input.get_axis("turn_left", "turn_right")
		if turn != 0.0:
			inp["turn"] = turn
		if Input.is_action_pressed("main_engine"):
			inp["thrust"] = 1.0
		elif inp.boost:
			inp["thrust"] = 1.0
	else:
		inp["move"] = mv
	return inp


# ---------------------------------------------------------------- autopilot

## Flying itself to the map waypoint, or home (where it docks). It only ever steers
## through the same inputs a captain would give, so online play is unaffected.
## Flying into an ion storm gets a crackle and, the first few times, a warning.
var in_storm := false
var storm_warnings := 0


## When the next "a scavenger stole that" note may show (sim ticks).
var clang_note := 0
var stolen_note := 0


## Which ship last had engines (so "engines gone" is said once per ship).
var engines_ship := -1


func _note_engines(ts: SimShip) -> void:
	if ts == null:
		return
	var has := float(ts.stats.get("burn", 0.0)) > 0.0
	if has:
		engines_ship = ts.id
	elif engines_ship == ts.id:
		engines_ship = -1
		var what := "Fuel line cut: no tank feeds your engines!" if ShipDesign.count(ts.design(), "engine") > 0 else "All engines gone!"
		hud.message("%s Limp home on the bridge's jets, or pause (%s) and abandon ship." % [what, "II" if touch.active else "Esc"], Color(1.0, 0.55, 0.4), 7.0)
		sfx.play("alarm", -8.0, 1.3, 2.0)


## The fuel warning given for this ship: 0 none, 1 low, 2 bingo, 3 dry (SimWorld.fuel_state).
var fuel_note := 0
var fuel_ship := -1


func _note_fuel(ts: SimShip) -> void:
	if ts == null:
		return
	if ts.id != fuel_ship:
		fuel_ship = ts.id
		fuel_note = 0
	var level := world.fuel_state(ts)
	if level == 0:
		# Topped up again (ice, or the station): warn afresh next time.
		if ts.fuel > float(ts.stats.get("fuel", 0.0)) * (SimWorld.FUEL_LOW + 0.1):
			fuel_note = 0
		return
	if level <= fuel_note:
		return
	fuel_note = level
	hud.fuel_alert(level)
	match level:
		1:
			sfx.play("alarm", -12.0, 1.6, 2.0)
		2:
			sfx.play("alarm", -7.0, 1.3, 2.0)
			sfx.play("denied", -10.0)
		_:
			sfx.play("alarm", -6.0, 1.1, 2.0)


func _note_storm(ts: SimShip) -> void:
	var now := ts != null and world.storm_at_pos(ts.pos)
	if now == in_storm:
		return
	in_storm = now
	if now:
		sfx.play("shield", -6.0, 0.5)
		if storm_warnings < 3:
			storm_warnings += 1
			var shielded := float(ts.stats.get("shield", 0.0)) > 0.0
			hud.message("Ion storm! Shields won't hold in here and reactors run at 60%%.%s" % ("  Your bubble is going down." if shielded else "  Bastion shields fail too."), Color(0.6, 0.7, 1.0), 6.0)
			_comm("ENGINEERING", Chatter.pick(Chatter.STORM), Color(0.6, 0.7, 1.0))


var photo_mode := false
var autopilot := false
var auto_target := Vector2.ZERO
var auto_home := true
# Stuck watch: the best distance so far and the frame it was reached.
var auto_best := INF
var auto_best_frame := 0
var auto_dock_frame := -1000


func _toggle_autopilot() -> void:
	if autopilot:
		_stop_autopilot("Autopilot off.")
		return
	if world == null or world.players[me].state != "flying" or mode != Mode.PLAYING:
		return
	if map_view.waypoint == Vector2.INF and SimRooms.can_jump_home(world, me):
		# The Jump beacon: straight home from a swept room.
		pending_actions.append({"type": "jump_home", "player": me})
		hud.message("Jump beacon: Kestrel-9 pulls you home.", UiTheme.ACCENT, 4.0)
		return
	_helm_release("")
	autopilot = true
	auto_home = map_view.waypoint == Vector2.INF
	auto_target = Vector2.ZERO if auto_home else map_view.waypoint
	auto_best = INF
	auto_best_frame = world.tick
	auto_dock_frame = -1000
	hud.message("Autopilot engaged: %s. Move to take the helm." % ("heading home to dock" if auto_home else "flying to your waypoint"), UiTheme.ACCENT, 4.0)
	sfx.play("blueprint", -14.0, 1.6)


func _stop_autopilot(note: String) -> void:
	autopilot = false
	hud.autopilot = ""
	if note != "":
		hud.message(note, UiTheme.MUTED, 3.0)


## Replaces the movement part of this frame's input while the autopilot flies.
func _autopilot(inp: Dictionary) -> void:
	if not autopilot:
		return
	var s := world.player_ship(me)
	if s == null:
		_stop_autopilot("")
		return
	var mv: Vector2 = inp.get("move", Vector2.ZERO)
	if mv.length() > 0.25 or absf(float(inp.get("thrust", 0.0))) > 0.25 or absf(float(inp.get("turn", 0.0))) > 0.25:
		_stop_autopilot("You have the helm.")
		return
	var st := s.stats
	if float(st.get("thrust", 0.0)) <= 0.0:
		_stop_autopilot("Autopilot: no engines left. You have the helm.")
		return
	# Follow the waypoint if it moves. The HUD clears it on arrival, so keep the last
	# one when it vanishes close by; cleared from far away means the trip is off.
	if not auto_home:
		if map_view.waypoint != Vector2.INF:
			if map_view.waypoint != auto_target:
				auto_target = map_view.waypoint
				auto_best = INF
				auto_best_frame = world.tick
		elif (auto_target - s.pos).length() > 400.0:
			_stop_autopilot("Waypoint cleared. You have the helm.")
			return
	# In rooms the way runs through gates: steer for the next one, and count the
	# rest of the trip as a few km a gate.
	var steer := SimRooms.nav_point(world, s.pos, auto_target)
	var via_gate := steer != auto_target
	var hops := SimRooms.hops(world, SimRooms.room_of(s.pos), SimRooms.room_of(auto_target)) if via_gate else 0
	var off := steer - s.pos
	var leg := off.length()
	var dist := leg + float(maxi(hops, 0)) * 4000.0
	# Timed in sim ticks, so a fast display or a long pause can't trip it.
	if dist < auto_best - 50.0:
		auto_best = dist
		auto_best_frame = world.tick
	elif world.tick - auto_best_frame > 600:
		_stop_autopilot("Autopilot: can't find a way through. You have the helm.")
		return
	if auto_home and dist < SimWorld.DOCK_RADIUS * 0.8:
		# Ask to dock, and ask again if it hasn't happened in a moment; the autopilot
		# stays on until the yard takes the ship.
		if world.tick - auto_dock_frame > 45:
			auto_dock_frame = world.tick
			auto_best_frame = world.tick
			pending_actions.append({"type": "dock", "player": me})
	if not auto_home and dist < 160.0 and s.vel.length() < 80.0:
		_stop_autopilot("")
		_helm_stop("Autopilot: arrived at your waypoint. Holding still; move to take the helm.")
		_helm(inp)
		return
	# Cruise at the rated speed (slower when reaction mass is short: it has to stop
	# again), then come in at a speed it can still shed by flipping and burning.
	var acc := float(st.get("thrust", 1.0)) * SimWorld.PLAYER_ACCEL / maxf(float(st.get("mass", 1.0)), 0.5)
	var cruise := float(st.get("top_speed", 400.0)) * 0.97
	if s.fuel > 0.0:
		cruise = minf(cruise, maxf(SimWorld.dv_left(s) * 0.3, 60.0))
	var speed := minf(cruise, sqrt(2.0 * acc * 0.45 * maxf(dist - 60.0, 0.0)))
	if via_gate:
		# Through the gate at a fair clip: there's no stopping at it.
		speed = minf(cruise, maxf(sqrt(2.0 * acc * 0.45 * maxf(leg - 60.0, 0.0)), 220.0))
	# The stick asks for a velocity and the ship burns to match it (killing drift on
	# the way); the smallest it can ask for is a crawl toward the target.
	var top := maxf(float(st.get("top_speed", 400.0)), 50.0)
	# Look ahead along the way it means to fly and bend round rocks in good time.
	var want_v := FlightComputer.clear_path(world, s, off / maxf(leg, 1.0) * maxf(speed, top * 0.12))
	var dir := want_v.normalized() if want_v.length_squared() > 0.01 else off / maxf(leg, 1.0)
	inp["move"] = dir * clampf(want_v.length() / top, 0.12, 1.0)
	inp.erase("thrust")
	inp.erase("turn")
	inp["boost"] = bool(inp.get("boost", false)) or (leg > 2500.0 and s.energy > float(st.get("cap", 30.0)) * 0.6 and s.f.dot(dir) > 0.95)
	var how_far := "%.1f km" % (dist / 1000.0) if not via_gate else "%d gate%s" % [hops, "" if hops == 1 else "s"]
	hud.autopilot = "AUTOPILOT  ·  %s %s  ·  move to take the helm" % ["HOME" if auto_home else "WAYPOINT", how_far]


# ---------------------------------------------------------------- flight computer

## The flight computer at the helm: "stop" brings the ship to rest and holds it
## there; "lock" holds on a target (a chunk, a rock, a wreck), and with W/S closes
## in or backs off and with A/D circles it. A chunk it closes on goes into the
## intake at a safe speed, and the lock moves on to the next one.
var helm_mode := ""
var helm_kind := ""
var helm_id := -1
## The range a lock holds when not closing or backing off (-1: take it from now).
var helm_hold := -1.0
## What the HUD draws: the velocity against the target, the one wanted, range...
var helm_info := {}
## --lock: close in as if W were held (for screenshots).
var helm_debug_close := 0.0
## The mouse helm (right button): a click points the ship ("point", or the heading
## any other mode keeps), a drag sets a velocity to hold ("vel"): against still
## space, or against the thing the drag started on.
var helm_face := Vector2.ZERO
var helm_rel := Vector2.ZERO
## A velocity set against a target keeps the bow on that target (ΔV-style) until the
## captain points the ship somewhere else.
var helm_face_target := false
## The right button held in the ΔV layout: the bow follows the mouse.
var facing_drag := false
## How fast the arrow keys raise or lower the held speed (m/s per second).
const SPEED_STEP := 80.0
## The target's drift last frame, so a hold outlives the target.
var helm_ref := Vector2.ZERO
## A right-button press in progress: {press (the mouse against the camera), kind, id, moved}.
var drag := {}
## How far (screen px) the mouse must move before a click becomes a drag.
const DRAG_START := 10.0
## The fastest velocity a drag sets (m/s), and how slow counts as matching.
const DRAG_MAX := 600.0
const DRAG_SNAP := 6.0


func _helm_stop(note := "Stopping. Move to take the helm.") -> void:
	if autopilot:
		_stop_autopilot("")
	helm_mode = "stop"
	helm_kind = ""
	helm_id = -1
	helm_info = {}
	helm_face = Vector2.ZERO
	hud.message(note, UiTheme.ACCENT, 3.0)
	sfx.play("blueprint", -16.0, 1.8)


## Locks the thing nearest `at` (Vector2.INF: the nearest chunk to the ship, else
## whatever is ahead), or `on` ([kind, id]) if given. Locking again on the same
## thing lets go.
func _helm_lock(at: Vector2, on: Array = []) -> void:
	var s := world.player_ship(me)
	if s == null:
		return
	var got: Array = on
	if not on.is_empty():
		pass
	elif at == Vector2.INF:
		if helm_mode == "lock":
			_helm_release("Lock released. You have the helm.")
			return
		var nid := FlightComputer.next_chunk(world, s, 600.0)
		got = ["pickup", nid] if nid >= 0 else FlightComputer.pick(world, s.pos + s.f * 300.0, 400.0, s)
	else:
		got = FlightComputer.pick(world, at, 160.0 / maxf(view.zoom_target, 0.3), s)
	if got.is_empty():
		hud.message("Nothing to lock there. Point at a chunk, a rock or a wreck.", UiTheme.MUTED, 3.0)
		return
	if helm_mode == "lock" and got[0] == helm_kind and int(got[1]) == helm_id:
		_helm_release("Lock released. You have the helm.")
		return
	if autopilot:
		_stop_autopilot("")
	helm_mode = "lock"
	helm_kind = got[0]
	helm_id = int(got[1])
	helm_hold = -1.0
	helm_face = Vector2.ZERO
	var what := "chunk" if helm_kind == "pickup" else helm_kind
	hud.message("Locked on the %s: matching its drift, facing it. W closes in, S backs off, A/D circle; %s lets go." % [what, "LB" if pad_mode else Keys.of("helm_lock")], UiTheme.ACCENT, 4.0)
	sfx.play("blueprint", -14.0, 2.0)


func _helm_release(note: String) -> void:
	if helm_mode == "":
		return
	helm_mode = ""
	helm_kind = ""
	helm_id = -1
	helm_info = {}
	helm_face = Vector2.ZERO
	helm_rel = Vector2.ZERO
	helm_face_target = false
	hud.autopilot = ""
	if note != "":
		hud.message(note, UiTheme.MUTED, 3.0)


var _rdrag_from := Vector2.ZERO


## --rdrag=x0,y0,x1,y1[,hold] (or rock,dx,dy[,hold]); --tdrag= the same by touch, after HELM: a right-button drag across the screen, made of real
## input events (frames 75 to 92; with hold, the button stays down for a screenshot).
func _debug_rdrag() -> void:
	var arg := ""
	var by_touch := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rdrag=") or a.begins_with("--tdrag="):
			arg = a.substr(8)
			by_touch = a.begins_with("--tdrag=")
	if arg == "":
		return
	if by_touch and (frames == 75 or frames == 77):
		# Wake the touch controls (a frame for them to show), then tap HELM.
		for down in [true, false]:
			var w := InputEventScreenTouch.new()
			w.index = 3
			w.pressed = down
			w.position = Vector2(4, 4) if frames == 75 else (touch.buttons()["helm"][0] as Vector2)
			Input.parse_input_event(w)
	var n := arg.split(",")
	if n[0] == "rock":
		# rock,dx,dy[,hold]: from the nearest rock, wherever it shows on screen.
		if frames == 75:
			var s := world.player_ship(me)
			var best := Vector2.ZERO
			var bd := INF
			for rk in world.rocks_near(s.pos, 900.0):
				if (rk.pos - s.pos).length() < bd:
					bd = (rk.pos - s.pos).length()
					best = rk.pos
			_rdrag_from = view.get_canvas_transform() * best
		n = PackedStringArray([str(_rdrag_from.x), str(_rdrag_from.y), str(_rdrag_from.x + float(n[1])), str(_rdrag_from.y + float(n[2]))] + (["hold"] if n.size() > 3 else []))
	var p0 := Vector2(float(n[0]), float(n[1]))
	var p1 := Vector2(float(n[2]), float(n[3]))
	var at := p0.lerp(p1, clampf((frames - 76) / 12.0, 0.0, 1.0))
	if by_touch:
		if frames < 79:
			return
		var te: InputEvent
		if frames == 79 or (frames == 92 and not (n.size() > 4 and n[4] == "hold")):
			var st := InputEventScreenTouch.new()
			st.index = 0
			st.pressed = frames == 79
			st.position = at
			te = st
		else:
			var sd := InputEventScreenDrag.new()
			sd.index = 0
			sd.position = at
			te = sd
		Input.parse_input_event(te)
		return
	get_viewport().warp_mouse(at)
	var e: InputEvent
	if frames == 75 or (frames == 92 and not (n.size() > 4 and n[4] == "hold")):
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT if tank_controls else MOUSE_BUTTON_RIGHT
		b.pressed = frames == 75
		b.position = at
		b.global_position = at
		e = b
	else:
		var m := InputEventMouseMotion.new()
		m.position = at
		m.global_position = at
		e = m
	Input.parse_input_event(e)


## Point the ship (right click): it turns to `dir` and holds it there. A lock
## becomes station-keeping on its target, facing the new way.
func _helm_point(dir: Vector2) -> void:
	if autopilot:
		_stop_autopilot("")
	helm_face = dir
	helm_face_target = false
	if helm_mode == "lock":
		helm_mode = "vel"
		helm_rel = Vector2.ZERO
	elif helm_mode == "" or helm_mode == "stop":
		if helm_mode == "stop":
			helm_mode = "vel"
			helm_rel = Vector2.ZERO
		else:
			helm_mode = "point"
	sfx.play("blueprint", -20.0, 2.4)


## Hold a velocity (right-drag): `rel` against the thing (kind, id), or against
## still space when kind is "".
func _helm_velocity(kind: String, id: int, rel: Vector2) -> void:
	if autopilot:
		_stop_autopilot("")
	if helm_mode == "lock" or helm_mode == "stop":
		helm_face = Vector2.ZERO
	helm_mode = "vel"
	helm_kind = kind
	helm_id = id
	helm_rel = rel
	helm_hold = -1.0
	# Against a target the bow swings onto it, so the guns and the intake bear.
	helm_face_target = kind != ""
	var against := ""
	if kind != "":
		against = " against the %s" % _helm_what(FlightComputer.target_state(world, kind, id), kind).to_lower()
	var how := ("matching its drift" if rel == Vector2.ZERO else "%d m/s%s" % [int(rel.length()), against]) if kind != "" else ("coming to rest" if rel == Vector2.ZERO else "%d m/s" % int(rel.length()))
	hud.message("Velocity set: %s. Move to take the helm." % how, UiTheme.ACCENT, 3.0)
	sfx.play("blueprint", -15.0, 2.0)


## The arrow keys (ΔV layout): raise or lower the speed the computer holds, along
## the way it is set (toward the target, or the bow, if it is holding still).
func _helm_speed(dv: float) -> void:
	var s := world.player_ship(me)
	if s == null:
		return
	if autopilot:
		_stop_autopilot("")
	var t := FlightComputer.target_state(world, helm_kind, helm_id) if helm_kind != "" else {}
	if helm_mode == "lock" and not t.is_empty():
		helm_mode = "vel"
		helm_rel = s.vel - t.vel
		helm_face_target = true
	elif helm_mode != "vel":
		helm_mode = "vel"
		helm_kind = ""
		helm_id = -1
		helm_rel = s.vel
		t = {}
	var dir := helm_rel.normalized() if helm_rel.length() > 1.0 else (((t.pos as Vector2) - s.pos).normalized() if not t.is_empty() else s.f)
	helm_rel = dir * clampf(helm_rel.length() + dv, 0.0, DRAG_MAX)


func _helm_what(t: Dictionary, kind: String) -> String:
	if t.has("chunk"):
		var p: SimPickup = t.chunk
		return "ICE" if p.kind == "ice" else ("PART" if p.kind == "part" else "CHUNK")
	if kind == "ship":
		var sh := world.get_ship(int(helm_id))
		return "WRECK" if sh != null and sh.kind == "wreck" else "SHIP"
	return "CHUNK" if kind == "pickup" else kind.to_upper()


## Where the drag in progress points, in the world: the mouse, or the touch.
func _drag_point() -> Vector2:
	if drag.get("touch", false):
		return view.get_canvas_transform().affine_inverse() * (drag.screen as Vector2)
	return view.get_global_mouse_position()


func _on_touch_helm(phase: String, at: Vector2) -> void:
	if phase == "begin":
		if world.players[me].state == "flying":
			_drag_begin(at)
		return
	if drag.is_empty() or not drag.get("touch", false):
		return
	drag.screen = at
	if phase == "end":
		_drag_end()


func _cam_center() -> Vector2:
	return view.camera.get_screen_center_position() if view.camera != null else Vector2.ZERO


## The velocity the drag in progress sets: the mouse's travel on screen, in metres
## (an arrow as long as one second of flight at that speed).
func _drag_vec() -> Vector2:
	var v: Vector2 = (_drag_point() - _cam_center()) - (drag.press as Vector2)
	v = v.limit_length(DRAG_MAX)
	return Vector2.ZERO if v.length() < DRAG_SNAP else v


## Starts a helm drag: at the mouse, or at a touch (screen position) after HELM.
## `button`: the mouse button (the left in the ΔV layout, where a click targets).
func _drag_begin(touch_at := Vector2.INF, button := MOUSE_BUTTON_RIGHT) -> void:
	var s := world.player_ship(me)
	if s == null:
		return
	var by_touch := touch_at != Vector2.INF
	drag = {"touch": by_touch, "screen": touch_at}
	var at := _drag_point()
	# A fingertip is less exact than a pointer: pick, and start dragging, more loosely.
	var got: Array = FlightComputer.pick(world, at, (56.0 if by_touch else 36.0) / maxf(view.zoom_target, 0.1), s, true)
	drag.merge({"press": at - _cam_center(), "kind": got[0] if not got.is_empty() else "", "id": int(got[1]) if not got.is_empty() else -1, "moved": false,
			"start": DRAG_START * (1.8 if by_touch else 1.0), "button": button}, true)


func _drag_track() -> void:
	if drag.is_empty():
		view.drag = {}
		return
	var s := world.player_ship(me)
	if s == null or world.players[me].state != "flying":
		drag = {}
		view.drag = {}
		return
	var z: float = view.camera.zoom.x if view.camera != null else 1.0
	var raw: Vector2 = (_drag_point() - _cam_center()) - (drag.press as Vector2)
	if raw.length() * z > float(drag.start):
		drag.moved = true
	var t := FlightComputer.target_state(world, drag.kind, drag.id) if drag.kind != "" else {}
	var origin: Vector2 = t.pos if not t.is_empty() else s.pos
	view.drag = {"moved": drag.moved, "from": origin, "vec": _drag_vec(), "target": not t.is_empty(), "aim": _drag_point(),
			"radius": float(t.get("radius", 0.0))}


func _drag_end() -> void:
	_drag_track()
	var s := world.player_ship(me)
	if s == null or drag.is_empty():
		drag = {}
		return
	if not drag.moved:
		if int(drag.get("button", MOUSE_BUTTON_RIGHT)) == MOUSE_BUTTON_LEFT:
			# ΔV: a click on something targets it (match its drift, face it).
			if drag.kind != "" and not FlightComputer.target_state(world, drag.kind, drag.id).is_empty():
				_helm_lock(Vector2.INF, [drag.kind, drag.id])
		else:
			var dir := _drag_point() - s.pos
			if dir.length() > 1.0:
				_helm_point(dir.normalized())
	else:
		var vec := _drag_vec()
		var kind: String = drag.kind
		var id: int = drag.id
		if kind != "" and FlightComputer.target_state(world, kind, id).is_empty():
			kind = ""
		_helm_velocity(kind, id if kind != "" else -1, vec)
	drag = {}
	view.drag = {}


## Replaces the movement part of this frame's input while the flight computer flies.
func _helm(inp: Dictionary) -> void:
	view.helm = {}
	_drag_track()
	if facing_drag:
		# The right button held: the bow follows the mouse.
		var fs := world.player_ship(me)
		var fd := view.get_global_mouse_position() - fs.pos if fs != null else Vector2.ZERO
		if fd.length() > 1.0 and helm_mode != "":
			helm_face = fd.normalized()
			helm_face_target = false
			if helm_mode == "lock":
				_helm_point(helm_face)
	if tank_controls and not touch.active:
		var dv := Input.get_axis("speed_down", "speed_up")
		if dv != 0.0:
			_helm_speed(dv * SPEED_STEP * SimWorld.DT)
	if helm_mode == "":
		return
	var s := world.player_ship(me)
	if s == null:
		_helm_release("")
		return
	var mv_in: Vector2 = inp.get("move", Vector2.ZERO)
	var turning := mv_in.length() > 0.25 or absf(float(inp.get("turn", 0.0))) > 0.25
	# Thrusters fired by hand (W/S in the ΔV layout, the main engine) take the helm back.
	var pushing := absf(float(inp.get("thrust", 0.0))) > 0.25 or absf(float(inp.get("fwd", 0.0))) > 0.25 or inp.has("strafe")
	if helm_mode == "point":
		# W/S and the jets still fly; turning takes the helm back.
		if turning:
			_helm_release("You have the helm.")
			return
		inp.erase("turn")
		inp["face"] = helm_face
		hud.autopilot = "HEADING SET  ·  turn to take the helm  ·  %s sets a velocity" % ("HELM and a drag" if touch.active else ("left-drag" if tank_controls else "right-drag"))
		view.helm = {"heading": helm_face}
		return
	if helm_mode == "vel":
		if pushing or (turning and not tank_controls):
			_helm_release("You have the helm.")
			return
		if turning:
			# ΔV layout: Q/E turn the bow while the computer keeps the velocity.
			var from := helm_face if helm_face != Vector2.ZERO else s.f
			helm_face = VMath.rotate(from, float(inp.get("turn", 0.0)) * maxf(s.turn_rate(), 0.5) * SimWorld.DT).normalized()
			helm_face_target = false
			inp.erase("turn")
		var ref := Vector2.ZERO
		var t := {}
		if helm_kind != "":
			t = FlightComputer.target_state(world, helm_kind, helm_id)
			if t.is_empty():
				# Gone: fly on as it was set, against still space now.
				helm_rel += helm_ref
				helm_kind = ""
				helm_id = -1
				hud.message("Target gone: holding the same velocity.", UiTheme.MUTED, 3.0)
			else:
				ref = t.vel
				helm_ref = ref
		var rel := helm_rel
		if not t.is_empty():
			rel = FlightComputer.keep_clear(world, s, t, rel)
		if rel.length() > 20.0:
			rel = FlightComputer.clear_path(world, s, rel, t.get("rock_id", -1))
		var heading := helm_face
		if helm_face_target and not t.is_empty() and ((t.pos as Vector2) - s.pos).length() > s.radius:
			heading = ((t.pos as Vector2) - s.pos).normalized()
		_helm_apply(inp, FlightComputer.hold(world, s, ref + rel, heading))
		var now := s.vel - ref
		var against := "  ·  against the %s" % _helm_what(t, helm_kind) if not t.is_empty() else ""
		var off := (now - rel).length()
		hud.autopilot = "VELOCITY  ·  %d m/s%s%s  ·  move to take the helm" % [int(helm_rel.length()), against, ("  ·  %d off" % int(off)) if off > 4.0 else "  ·  holding"]
		view.helm = {"want": rel, "rel": now, "heading": heading, "set": helm_rel}
		if not t.is_empty():
			view.helm.merge({"kind": helm_kind, "id": helm_id, "pos": t.pos, "radius": float(t.radius)}, true)
		return
	if helm_mode == "stop":
		if turning or pushing:
			_helm_release("You have the helm.")
			return
		var out := FlightComputer.stop(world, s)
		_helm_apply(inp, out)
		var sp := s.vel.length()
		hud.autopilot = ("STOPPING  ·  %d m/s" % int(sp) if sp > 3.0 else "HOLDING STILL") + "  ·  move to take the helm"
		view.helm = {"want": Vector2.ZERO, "rel": s.vel}
		return
	# Locked.
	var t := FlightComputer.target_state(world, helm_kind, helm_id)
	if t.is_empty():
		var nid := FlightComputer.next_chunk(world, s, 320.0) if helm_kind == "pickup" else -1
		if nid < 0:
			_helm_release("Target gone. You have the helm." if helm_kind != "pickup" else "Nothing more in reach. You have the helm.")
			return
		helm_id = nid
		helm_hold = -1.0
		t = FlightComputer.target_state(world, helm_kind, helm_id)
	if (inp.has("strafe") and not tank_controls) or absf(float(inp.get("thrust", 0.0))) > 0.25 or turning and tank_controls:
		_helm_release("You have the helm.")
		return
	# W/S and A/D (or the left stick, or the touch stick) steer the lock instead.
	var stick := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if touch.active and touch.move != Vector2.ZERO:
		stick = touch.move
	var close := -stick.y if absf(stick.y) > 0.2 else helm_debug_close
	var orbit := stick.x if absf(stick.x) > 0.2 else 0.0
	if close != 0.0:
		helm_hold = -1.0
	var res := FlightComputer.approach(world, s, t, close, orbit, helm_hold)
	var info: Dictionary = res[1]
	if close == 0.0 and helm_hold < 0.0:
		helm_hold = float(info.range)
	_helm_apply(inp, res[0])
	helm_info = info
	var rel: Vector2 = info.rel
	var closing := rel.dot((t.pos - s.pos).normalized())
	var what := "CHUNK" if helm_kind == "pickup" else helm_kind.to_upper()
	if t.has("chunk"):
		var p: SimPickup = t.chunk
		what = "ICE" if p.kind == "ice" else ("PART" if p.kind == "part" else "CHUNK %d" % p.value)
	hud.autopilot = "LOCKED  ·  %s  ·  %d m  ·  closing %d m/s  ·  W close in  S back off  A/D circle  ·  %s let go" % [what, int(info.range), int(closing), "LB" if pad_mode else Keys.of("helm_lock")]
	view.helm = {"kind": helm_kind, "id": helm_id, "pos": t.pos, "radius": float(t.radius), "want": info.want, "rel": rel, "safe": float(info.safe), "range": float(info.range)}


func _helm_apply(inp: Dictionary, out: Dictionary) -> void:
	inp.erase("move")
	inp.erase("turn")
	inp.erase("fwd")
	inp["thrust"] = out.get("thrust", 0.0)
	inp["strafe"] = out.get("strafe", 0.0)
	inp["face"] = out.get("face", Vector2.ZERO)
	inp["boost"] = false


func _on_touch_button(id: String) -> void:
	match id:
		"pause":
			_open_pause()
		"map":
			_toggle_map()
		"dock":
			if world.players[me].state == "flying":
				pending_actions.append({"type": "dock", "player": me})
		"cut_tow":
			if world.players[me].state == "flying":
				pending_actions.append({"type": "cut_tow", "player": me})
		"autopilot":
			_toggle_autopilot()
		"lock":
			if world.players[me].state == "flying":
				_helm_lock(Vector2.INF)
		"stop":
			if world.players[me].state == "flying":
				_helm_stop()


## The help page was opened from the pause menu (rather than the title).
func paused_mode_menu() -> bool:
	return mode == Mode.PLAYING and menu_open


func _toggle_map() -> void:
	map_view.world = world
	map_view.me = me
	map_view.visible = not map_view.visible and world.players[me].state != "docked"
	# The HUD's panels would show through the map.
	hud.visible = not map_view.visible and world.players[me].state != "docked"


## The first gamepad press makes every menu button focusable, so a pad can drive menus.
var pad_mode := false


func _input(e: InputEvent) -> void:
	if pad_mode:
		return
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.6):
		pad_mode = true
		_make_focusable(ui_root)


func _make_focusable(n: Node) -> void:
	for c in n.get_children():
		if c is BaseButton:
			(c as BaseButton).focus_mode = Control.FOCUS_ALL
		_make_focusable(c)


## With a gamepad, keep focus on some button of whichever menu is showing.
func _pad_focus() -> void:
	if not pad_mode or frames % 10 != 0:
		return
	# Buttons built since (design slots, upgrades) need focus too.
	if frames % 30 == 0 and shipyard.is_visible_in_tree():
		_make_focusable(shipyard)
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and owner.is_visible_in_tree():
		return
	for screen in [help_panel, online_panel, menu, shipyard]:
		if screen.is_visible_in_tree():
			_make_focusable(screen)
			var b := shipyard.launch_button if screen == shipyard else _first_button(screen)
			if b != null:
				b.grab_focus()
			return


func _first_button(n: Node) -> BaseButton:
	for c in n.get_children():
		if c is BaseButton and c.is_visible_in_tree() and not c.disabled and c.focus_mode != Control.FOCUS_NONE:
			return c
		var f := _first_button(c)
		if f != null:
			return f
	return null


func _unhandled_input(e: InputEvent) -> void:
	if mode != Mode.PLAYING:
		return
	if e.is_action_pressed("pause"):
		if help_panel.visible:
			return
		if paused or menu_open:
			_resume()
		else:
			_open_pause()
		get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed("mute"):
		muted = not muted
		sfx.muted = muted
		music.muted = muted or not music_on
		menu.set_sound_label(_sound_text())
		hud.message("Sound off" if muted else "Sound on")
	if e.is_action_pressed("perf_meter"):
		perf_meter.toggle()
		get_viewport().set_input_as_handled()
	if e.is_action_pressed("report"):
		write_report()
		get_viewport().set_input_as_handled()
	if e.is_action_pressed("photo"):
		# Photo mode: hide the HUD for a clean screenshot (F9 again brings it back).
		photo_mode = not photo_mode
		hud.modulate.a = 0.0 if photo_mode else 1.0
		get_viewport().set_input_as_handled()
	if paused or menu_open:
		return
	if e.is_action_pressed("map"):
		_toggle_map()
		get_viewport().set_input_as_handled()
	if e.is_action_pressed("dock") and world.players[me].state == "flying":
		pending_actions.append({"type": "dock", "player": me})
	if e.is_action_pressed("cut_tow") and world.players[me].state == "flying":
		pending_actions.append({"type": "cut_tow", "player": me})
	if e.is_action_pressed("autopilot"):
		_toggle_autopilot()
	if e.is_action_pressed("helm_stop") and world.players[me].state == "flying":
		_helm_stop()
	if e.is_action_pressed("helm_lock") and world.players[me].state == "flying":
		var lock_at := view.get_global_mouse_position()
		if pad_mode or (e is InputEventKey and helm_mode == "lock"):
			lock_at = Vector2.INF
		_helm_lock(lock_at)
	if e.is_action_pressed("ping") and world.players[me].state == "flying":
		var at := view.get_global_mouse_position()
		var ps := world.player_ship(me)
		if pad_mode and ps != null:
			at = ps.pos + ps.f * 400.0
		pending_actions.append({"type": "ping", "player": me, "x": int(at.x), "y": int(at.y)})
	# The mouse helm. ΔV layout: left click targets, left-drag sets a velocity
	# (against what it starts on), the right button points the ship while held.
	# Twin-stick: right click points, right-drag sets the velocity.
	var helm_button := MOUSE_BUTTON_LEFT if tank_controls else MOUSE_BUTTON_RIGHT
	if e is InputEventMouseButton and e.button_index == helm_button:
		if e.pressed and world.players[me].state == "flying":
			_drag_begin(Vector2.INF, helm_button)
		elif not e.pressed and not drag.is_empty() and not drag.get("touch", false):
			_drag_end()
		get_viewport().set_input_as_handled()
	if tank_controls and e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT:
		facing_drag = e.pressed and world.players[me].state == "flying"
		if facing_drag:
			var ps := world.player_ship(me)
			var dir := view.get_global_mouse_position() - ps.pos if ps != null else Vector2.ZERO
			if dir.length() > 1.0:
				_helm_point(dir.normalized())
		get_viewport().set_input_as_handled()
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			view.zoom_by(1.1)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			view.zoom_by(1.0 / 1.1)


# ---------------------------------------------------------------- game flow

func _start(resume: bool) -> void:
	daily_day = -1
	# The old campaign is kept, in case starting over was a mistake: the backup holds
	# whichever campaign has the most flying time, so starting over twice keeps it.
	if not resume and fc_name == "" and FileAccess.file_exists(SAVE_PATH):
		var old := FileAccess.get_file_as_string(SAVE_PATH)
		var prev = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH + ".bak")) if FileAccess.file_exists(SAVE_PATH + ".bak") else null
		var cur = JSON.parse_string(old)
		var ft := func(d) -> int: return int(SimWorld._dict(d, "totals").get("flight_ticks", 0)) if d is Dictionary else -1
		if old != "" and ft.call(cur) >= ft.call(prev):
			var bak := FileAccess.open(SAVE_PATH + ".bak", FileAccess.WRITE)
			if bak != null:
				bak.store_string(old)
	var prof := _read_save() if resume else {}
	var world_seed := int(prof.get("seed", 0))
	if world_seed == 0:
		world_seed = int(Time.get_unix_time_from_system()) & 0x7FFFFFFF
	if fc_name != "":
		world_seed = 7
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			world_seed = int(arg.substr(7))
	world = SimWorld.new(world_seed)
	me = world.add_player("Captain")
	if resume:
		world.load_profile(prof)
	if not "--open-space" in OS.get_cmdline_user_args():
		world.use_rooms(prof)
	world.difficulty = difficulty
	_rec_begin(world_seed, prof, resume)
	net = null
	_enter_game(prof, resume)


## Days since the Unix epoch, UTC: everyone shares a daily challenge. --day=N overrides.
func _today() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--day="):
			return int(arg.substr(6))
	return int(Time.get_unix_time_from_system()) / 86400


## Arena: a fresh world with every part unlocked and waves instead of a campaign.
## The daily challenge is an arena run on the day's seed and rule, at Normal.
func _start_arena(daily := false) -> void:
	var world_seed := int(Time.get_unix_time_from_system()) & 0x7FFFFFFF
	daily_day = _today() if daily else -1
	if daily:
		world_seed = SimArena.daily_seed(daily_day)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			world_seed = int(arg.substr(7))
	world = SimWorld.new(world_seed)
	me = world.add_player("Captain")
	if daily:
		SimArena.setup_daily(world, daily_day, Time.get_date_string_from_unix_time(daily_day * 86400))
	else:
		SimArena.setup(world)
	world.difficulty = 1 if daily else difficulty
	net = null
	_enter_game({}, true)


## Online: the host plays its own campaign (or a fresh one); everyone else follows.
func _start_online(session: NetSession) -> void:
	daily_day = -1
	online_panel.session = null
	online_panel.hide()
	var prof := {}
	var resume := false
	if session.is_host():
		prof = _read_save()
		var world_seed := int(prof.get("seed", 0))
		if world_seed == 0 or online_panel.arena:
			world_seed = int(Time.get_unix_time_from_system()) & 0x7FFFFFFF
			prof = {}
		resume = not prof.is_empty()
		prof["difficulty"] = difficulty
		if online_panel.arena:
			prof["arena"] = true
			resume = true
		session.start(world_seed, prof)
	net = session
	world = session.world
	me = session.player_index()
	_enter_game(prof, resume)
	hud.message("Online with %d captains. Room %s." % [session.order.size(), session.code], UiTheme.ACCENT, 6.0)


func _enter_game(prof: Dictionary, resume: bool) -> void:
	map_view.waypoint = Vector2.INF
	design_slots = [[], [], []]
	var sl = prof.get("slots", [])
	if sl is Array and sl.size() == 3:
		design_slots = sl
	var hk = prof.get("hulk", [])
	shipyard.hulk = hk if hk is Array else []
	view.set_world(world, me)
	hud.world = world
	hud.view = view
	hud.me = me
	hud.victory_time = -1.0
	hud.help_time = 16.0 if not resume else 6.0
	hud.messages.clear()
	hud.comms.clear()
	in_storm = false
	chatter_quiet = 0
	medals_seen = Medals.earned(world.profile())
	hud.hint = ""
	goals = Goals.new()
	goals.step = int(prof.get("goal", 0))
	goals.update(world, me)
	hud.goals = goals
	map_view.hide()
	was_critical = false
	hud.show()
	menu.hide()
	mode = Mode.PLAYING
	paused = false
	pending_actions.clear()
	if paint >= 0:
		pending_actions.append({"type": "paint", "player": me, "paint": paint})
	last_state = ""
	if world.arena and daily_day >= 0:
		hud.help_time = 0.0
		var rule := SimArena.daily_rule(daily_day)
		# The HUD is hidden in the yard, so the briefing goes on the yard's report.
		var brief := "DAILY CHALLENGE %s · %s: %s\n%d scrap to spend. Everyone flies the same waves today." % [Time.get_date_string_from_unix_time(daily_day * 86400), rule.name, rule.text, world.bank]
		if daily_best_day == daily_day and daily_best_wave > 0:
			brief += "\nYour best today: wave %d." % daily_best_wave
		sortie_report = brief
	elif world.arena:
		hud.help_time = 0.0
		sortie_report = "ARENA: every part unlocked and %d scrap to spend. Build, launch, survive." % world.bank
		if arena_best > 0:
			sortie_report += "\nYour best: wave %d." % arena_best
	elif not resume:
		sortie_report = "KESTREL CONTROL: \"Your first ship is fueled and armed, Captain. Launch when ready.\""
		_save()
	shipyard.chosen_paint = paint
	_sync_screens()
	shipyard._show_paint(paint)


func _on_launch(design: Dictionary, mounts := {}) -> void:
	var act := {"type": "launch", "player": me, "design": ShipDesign.to_array(design, mounts)}
	if shipyard.launch_room != "":
		act["room"] = shipyard.launch_room
	pending_actions.append(act)


func _open_pause() -> void:
	# Online the world keeps turning: the menu just covers the screen.
	paused = net == null
	menu_open = true
	menu.share_text = _daily_share()
	var ms := world.player_ship(me)
	# Stranded (no engine that can fire, or dry), or toothless in an arena wave where the clamps are locked.
	menu.can_abandon = ms != null and (float(ms.stats.get("burn", 0.0)) <= 0.0 or ms.fuel <= 0.0 \
		or (world.arena and SimArena.left(world) > 0 and int(ms.stats.get("weapons", 1)) == 0))
	menu.show_pause(net != null, world.arena)


func _resume() -> void:
	paused = false
	menu.hide()
	menu_open = false


func _quit_to_title() -> void:
	_save()
	if net != null:
		net.close()
		net = null
	menu_open = false
	mode = Mode.TITLE
	paused = false
	shipyard.hide()
	map_view.hide()
	hud.hide()
	world = SimWorld.new(1)
	world.add_player("Captain")
	view.set_world(world, 0)
	_show_title(FileAccess.file_exists(SAVE_PATH))


func _toggle_controls() -> void:
	tank_controls = not tank_controls
	_bind_keys()
	menu.set_controls_label(_controls_text())
	_save_settings()


## Music and effects, then effects only, then silence.
func _cycle_sound() -> void:
	if muted:
		muted = false
		music_on = true
	elif music_on:
		music_on = false
	else:
		muted = true
	sfx.muted = muted
	music.muted = muted or not music_on
	menu.set_sound_label(_sound_text())
	_save_settings()


## On the web: ?relay=wss://... picks the relay, ?room=ABCD joins a room at once
## (the host's invite link). Otherwise a page served from a real host defaults to a
## relay on that same host.
func _web_params() -> void:
	if not OS.has_feature("web"):
		return
	var q := func(k: String) -> String:
		return str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('%s') || ''" % k))
	var relay: String = q.call("relay")
	var host := str(JavaScriptBridge.eval("location.hostname"))
	if relay != "":
		relay_url = relay
	elif relay_url == "ws://localhost:8765" and host != "" and host != "localhost" and host != "127.0.0.1":
		var secure := str(JavaScriptBridge.eval("location.protocol")) == "https:"
		relay_url = ("wss://%s:8765" if secure else "ws://%s:8765") % host
	var room: String = q.call("room")
	if room.length() == 4:
		menu.hide()
		online_panel.open(relay_url)
		online_panel.join_room(room)


func _cycle_difficulty() -> void:
	if net != null:
		hud.message("Difficulty is set by the host when the online game starts.", UiTheme.MUTED)
		return
	if daily_day >= 0 and mode == Mode.PLAYING:
		hud.message("The daily challenge is always flown at Normal.", UiTheme.MUTED)
		return
	difficulty = (difficulty + 1) % 3
	if mode == Mode.PLAYING:
		world.difficulty = difficulty
		_rec_note("d", difficulty)
		_save()
	menu.set_difficulty_label(_difficulty_text())
	_save_settings()


func _difficulty_text() -> String:
	return "Difficulty: " + ["Relaxed (enemies hit softer)", "Normal", "Hard (enemies hit harder)"][difficulty]


func _sound_text() -> String:
	if muted:
		return "Sound: off  (F2)"
	return "Sound: music and effects" if music_on else "Sound: effects only"


## If the machine can't keep up (a phone, or a browser without a GPU), drop the
## film grade for this session: a smooth frame rate matters more than grain.
var _slow_time := 0.0
var _fps_checked := false
var _grade_forced_off := false


func _watch_frame_rate(delta: float) -> void:
	if _fps_checked or not post.visible or mode != Mode.PLAYING or frames < 120:
		return
	_slow_time = maxf(0.0, _slow_time + (minf(delta, 0.1) - 1.0 / 35.0) * 4.0)
	if _slow_time > 3.0:
		_fps_checked = true
		_grade_forced_off = true
		post.visible = false
		menu.set_shake_label(_shake_text())
		print("Low frame rate: film grade switched off for this session")


## A new campaign's first launch: control talks the captain out.
func _briefing() -> void:
	var w := world
	briefed = w
	for i in Chatter.BRIEFING.size():
		get_tree().create_timer(0.6 + 5.5 * i).timeout.connect(func():
			if world == w and mode == Mode.PLAYING:
				_comm(Chatter.STATION, Chatter.BRIEFING[i], UiTheme.ACCENT))


func _comm(callsign: String, text: String, col: Color) -> void:
	hud.comm(callsign, text, col)
	sfx.play("radio", -15.0, randf_range(0.9, 1.1), 0.3)


func _apply_fx() -> void:
	shake_on = fx_level == 0
	view.shake_scale = 1.0 if shake_on else 0.0
	post.visible = fx_level < 2 and not _grade_forced_off
	menu.set_shake_label(_shake_text())


func _shake_text() -> String:
	if _grade_forced_off and fx_level < 2:
		return "Effects: shake only (slow GPU)" if fx_level == 0 else "Effects: off (slow GPU)"
	return ["Effects: shake and film grain", "Effects: film grain, no shake", "Effects: off"][fx_level]


func _controls_text() -> String:
	return "Controls: ΔV (thrusters, mouse helm)" if tank_controls else "Controls: Twin-stick (WASD direction)"


func _physics_process(_delta: float) -> void:
	if fc_name != "":
		_frame_check_tick()
	if mode == Mode.TITLE:
		_title_attract()
		return
	if paused:
		return
	var inp := {}
	if bot:
		inp = _bot_input()
	elif world.players[me].state == "flying" and not menu_open:
		inp = _local_input()
		_autopilot(inp)
		_helm(inp)
	elif autopilot or helm_mode != "":
		# Docked, dead, or (online, where the game runs on) a menu opened over it.
		if autopilot:
			_stop_autopilot("Autopilot off." if menu_open and world.players[me].state == "flying" else "")
		_helm_release("")
		# Docked, dead, or (online, where the game runs on) a menu opened over it.
		_stop_autopilot("Autopilot off." if menu_open and world.players[me].state == "flying" else "")
	var acts := pending_actions
	pending_actions = []
	if net != null:
		_net_tick(inp, acts)
		return
	if not replay.is_empty() and not _replay_done():
		var r := _replay_tick()
		inp = r[0]
		acts = r[1]
	elif not rec.is_empty():
		inp = _rec_tick(inp, acts)
	var inputs := []
	inputs.resize(world.players.size())
	inputs[me] = inp
	var pt := Probe.t()
	world.step(inputs, acts)
	Probe.add("sim", pt)
	pt = Probe.t()
	view.on_events(world.events)
	_handle_events(world.events)
	_sync_screens()
	_after_step()
	Probe.add("ui.events", pt)


func _net_tick(inp: Dictionary, acts: Array) -> void:
	net.poll()
	if net.state == "error":
		hud.hint = ""
		if not net.is_host():
			# The campaign is the host's: a guest can't carry it on, or save it.
			var why := net.error
			_quit_to_title()
			menu.summary_note("Lost the online game: %s" % why)
			return
		hud.message(net.error + " Continuing offline.", UiTheme.BAD, 6.0)
		net = null
		for i in world.players.size():
			if i != me:
				pending_actions.append({"type": "leave", "player": i})
		return
	net.push_local(inp, acts)
	var steps := 0
	# Catch up when behind, but never more than a few ticks a frame.
	var limit := 4 if net.behind() <= net.DELAY * 2 else 8
	while net.can_step() and steps < limit:
		net.step()
		steps += 1
		view.on_events(world.events)
		_handle_events(world.events)
	if steps == 0:
		net_wait += get_physics_process_delta_time()
	else:
		net_wait = 0.0
	hud.hint = "Waiting for the other captains..." if net_wait > 0.3 else ""
	if net.desync_tick >= 0:
		hud.hint = "Out of sync with the other captains (tick %d). Restart the online game." % net.desync_tick
	for m in net.messages:
		if m.ends_with("left."):
			hud.message(m, UiTheme.MUTED)
	net.messages.clear()
	_sync_screens()
	_after_step()


## Goal progress and the hull alarm, checked once a frame after the world moves.
func _after_step() -> void:
	if goals != null and goals.update(world, me):
		hud.goal_flash = 1.5
		hud.message("Goal complete!", UiTheme.GOLD, 3.0)
		# Docked, the HUD is hidden: say it on the yard's goal line instead.
		shipyard.set_goal(("Goal complete! Next: " if world.players[me].state == "docked" else "") + goals.text(world))
		sfx.play("blueprint", -8.0, 1.3)
		_save()
	var s := world.player_ship(me)
	var critical := s != null and Hud.danger_level(s) > 0.5
	if critical and not was_critical:
		sfx.play("alarm", -6.0, 1.2, 1.0)
	was_critical = critical
	music.intensity = _threat(s)
	music.depth = clampf((world.danger_at(s.pos) - 1.8) / 2.5, 0.0, 1.0) if s != null and not world.arena else 0.0
	_band_warning(s)
	# The shipyard's goal line counts down to the next Dreadnought.
	if frames % 30 == 0 and goals != null and world.players[me].state == "docked":
		shipyard.set_goal(goals.text(world))


## Warns once each time a captain crosses into a band of danger beyond their ship.
var last_band := 0


func _band_warning(s: SimShip) -> void:
	if s == null:
		last_band = 0
		return
	var band := mini(int(world.danger_at(s.pos)), SimWorld.DANGER.size() - 1)
	if band > last_band:
		var fit := SimWorld.fit_tier(ShipDesign.cost(world.players[me].design))
		if band > fit:
			hud.message("Entering %s space. Your ship is built for %s space." % [SimWorld.DANGER[band], SimWorld.DANGER[fit]], Color(1.0, 0.55, 0.4), 5.0)
		elif band == fit and band >= 2:
			hud.message("Entering %s space: as deep as your ship should go." % SimWorld.DANGER[band], Color(1.0, 0.85, 0.4), 4.0)
	last_band = band


## How hard the music should drive: enemies hunting this ship, more for the boss.
func _threat(s: SimShip) -> float:
	if s == null:
		return 0.0
	var k := 0.0
	for o in world.ships:
		if o.team == 1 and o.alive and o.target_id == s.id and (o.pos - s.pos).length() < 1300.0:
			k += 1.0 if o.kind == "boss" else 0.45
	return clampf(k, 0.0, 1.0)


## Behind the title, the camera drifts through space.
func _title_attract() -> void:
	view.camera.position += Vector2(30, -12) * get_physics_process_delta_time()


func _sync_screens(force := false) -> void:
	var state: String = world.players[me].state
	if state == last_state and not force:
		return
	last_state = state
	hud.visible = state != "docked"
	if state == "docked":
		map_view.hide()
	if state == "docked":
		shipyard.open(world, me, design_slots)
		shipyard.set_report(sortie_report)
		sortie_report = ""
		if not (world.arena and world.lives <= 0):
			shipyard.set_notice(_lost_cargo_note())
		shipyard.set_goal(goals.text(world) if goals != null else "")
		shipyard.show()
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	else:
		shipyard.hide()


## Reminds a docked captain of the hold they lost, while it still floats.
func _lost_cargo_note() -> String:
	var total := 0
	var at := Vector2.ZERO
	var ttl := 0.0
	for p in world.pickups:
		if p.lost and p.alive:
			total += p.value
			at = p.pos
			ttl = p.ttl
	if total == 0:
		return ""
	return "Your lost cargo (%d scrap) floats %.1f km out for another %d:%02d." % [total, at.length() / 1000.0, int(ttl) / 60, int(ttl) % 60]


## One line about the sortie that just ended. banked < 0: the ship was lost with its hold.
func _sortie_text(head: String, banked: int) -> String:
	if sortie.is_empty():
		return ""
	var secs := int(float(world.tick - int(sortie.tick)) * SimWorld.DT)
	var kills := int(world.players[me].kills) - int(sortie.kills)
	var bps := int(world.totals.blueprints) - int(sortie.blueprints)
	var parts := PackedStringArray()
	parts.append("%d:%02d out" % [secs / 60, secs % 60])
	parts.append("%d kill%s" % [kills, "" if kills == 1 else "s"])
	if bps > 0:
		parts.append("%d blueprint%s" % [bps, "" if bps == 1 else "s"])
	if banked >= 0:
		parts.append("%d scrap banked" % banked)
	sortie = {}
	return head + ": " + " · ".join(parts) + "."


func _handle_events(events: Array) -> void:
	var my := world.player_ship(me)
	for e in events:
		sfx.on_event(e, view.camera.get_screen_center_position(), my)
		match e.t:
			"launch_failed":
				if e.player == me:
					shipyard.set_notice(e.reason)
			"launch":
				if e.player == me:
					mine_warned = false
					hud.message("Launched. Good hunting.", UiTheme.ACCENT)
					if world.arena:
						_comm("ARENA CONTROL", "Back in the ring. Crowd's waiting.", UiTheme.ACCENT)
					elif goals != null and goals.step == 0 and int(world.totals.flight_ticks) < 600 and briefed != world:
						_briefing()
					else:
						_comm(Chatter.STATION, Chatter.pick(Chatter.LAUNCH), UiTheme.ACCENT)
					sortie = {"tick": world.tick, "kills": int(world.players[me].kills), "blueprints": int(world.totals.blueprints)}
					_save()
			"dock":
				if e.player == me:
					if e.get("best", false):
						hud.message("Banked %d scrap. Your best haul yet!" % e.scrap, UiTheme.GOLD)
					elif int(e.scrap) > 0:
						hud.message("Banked %d scrap." % e.scrap, UiTheme.GOLD)
					sortie_report = _sortie_text("Sortie report", int(e.scrap) + int(e.get("refined", 0)))
					if e.get("best", false):
						sortie_report = "Banked %d scrap: your best haul yet!\n%s" % [int(e.scrap), sortie_report]
					if int(e.get("refined", 0)) > 0:
						sortie_report += "\nThe refinery squeezed out %d extra scrap." % int(e.refined)
					var cut: Array = e.get("parts", [])
					if not cut.is_empty():
						var names: Array[String] = []
						for id in cut:
							names.append(Parts.display_name(str(id)))
						sortie_report += "\nTo the store: %s. Fitting them costs nothing." % ", ".join(names)
					if salvage_note != "":
						sortie_report += "\n" + salvage_note
						salvage_note = ""
					# The HUD is hidden in the yard, so control's greeting heads the sortie report.
					var hello := "%s: \"%s\"" % [Chatter.STATION, Chatter.pick(Chatter.DOCK if int(e.scrap) > 0 else Chatter.DOCK_EMPTY)]
					sortie_report = hello + ("\n" + sortie_report if sortie_report != "" else "")
					sfx.play("radio", -15.0, 1.0, 0.3)
					_save()
			"boss_phase":
				var lines := ["", "The %s launches fighters from its hangar!", "The %s is breaking up. It throws everything it has left at you!"]
				hud.message(lines[int(e.phase)] % e.name, Color(1.0, 0.55, 0.2), 5.0)
				sfx.play("alarm", -10.0, 0.9, 1.0)
			"wave":
				var wl: String = "  A Warlord leads them!" if e.warlord else ("  It's a swarm!" if e.get("swarm", false) else "")
				hud.message("Wave %d: %d raiders incoming.%s" % [e.wave, e.count, wl], Color(1.0, 0.55, 0.35), 5.0)
				_comm("ARENA CONTROL", Chatter.pick(Chatter.ARENA), UiTheme.ACCENT)
				sfx.play("alarm", -10.0, 1.1, 1.0)
			"wave_clear":
				hud.message("Wave %d cleared! +%d scrap bonus banked." % [e.wave, e.bonus], UiTheme.GOLD, 5.0)
				sfx.play("blueprint", -8.0, 1.1)
				if daily_day >= 0:
					_note_daily(int(e.wave))
				elif int(e.wave) > arena_best:
					arena_best = int(e.wave)
					_save_settings()
			"arena_over":
				var best_note := "A new best!" if int(e.wave) > arena_best else "Best: wave %d." % arena_best
				if daily_day >= 0:
					var prev := daily_best_wave if daily_best_day == daily_day else 0
					best_note = "A new best for today!" if int(e.wave) > prev else "Today's best: wave %d." % prev
					_note_daily(int(e.wave))
				else:
					arena_best = maxi(arena_best, int(e.wave))
					_save_settings()
				hud.message("Run over. You reached wave %d. %s" % [e.wave, best_note], UiTheme.GOLD, 10.0)
				shipyard.can_rerun = net == null
				shipyard.set_notice("Run over: wave %d. %s" % [e.wave, "Press New run to go again." if net == null else "Esc for the menu."])
			"distress":
				var dd: float = (e.pos - my.pos).length() / 1000.0 if my != null else 0.0
				hud.message("MAYDAY: the freighter %s is under attack %.1f km out. Drive the raiders off!" % [e.name, dd], ShipArt.CIVILIAN_TINT, 7.0)
				sfx.play("alarm", -14.0, 1.3, 1.0)
				_comm(str(e.name).to_upper(), Chatter.pick(Chatter.MAYDAY), ShipArt.CIVILIAN_TINT)
			"distress_saved":
				var extra: String = " and the plans for a %s" % Parts.get_def(e.part).name if str(e.part) != "" else ""
				hud.message("%s: \"Bless you, Captain!\" They drop %d scrap%s." % [e.name, int(e.scrap), extra], ShipArt.CIVILIAN_TINT, 6.0)
			"tow":
				if e.player == me:
					hud.message("Tow line fast. Haul it home and dock to sell the hulk (T cuts it loose).", UiTheme.ACCENT, 5.0)
					_comm(Chatter.STATION, "We see your tow. Bring her in slow.", UiTheme.ACCENT)
			"salvage":
				if e.player == me:
					var bp_note: String = "  The yard found plans for a %s aboard!" % Parts.display_name(e.part) if str(e.part) != "" else ""
					salvage_note = "The yard stripped the hulk you towed in for %d scrap.%s" % [int(e.scrap), bp_note]
					if (e.get("design", []) as Array).size() >= 3:
						shipyard.hulk = e.design
						salvage_note += "  Its layout is on file: Load hulk."
			"escort_start":
				hud.message("Escort job: the freighter %s is moving out. Stay close; it waits when you stray." % e.name, ShipArt.CIVILIAN_TINT, 7.0)
				_comm(str(e.name).to_upper(), Chatter.pick(Chatter.ESCORT_START), ShipArt.CIVILIAN_TINT)
			"raid":
				hud.message("RAID! %d raiders inbound on Kestrel-9. Station guns will help. Bounty: %d scrap." % [int(e.n), int(e.bounty)], Color(1.0, 0.5, 0.3), 7.0)
				_comm("KESTREL CONTROL", Chatter.pick(Chatter.RAID), UiTheme.ACCENT)
				sfx.play("alarm", -8.0, 0.9, 1.0)
			"raid_over":
				hud.message("Raid driven off. Kestrel-9 pays %d scrap into the bank for %d raider%s killed." % [int(e.bounty), int(e.n), "" if int(e.n) == 1 else "s"], UiTheme.GOLD, 6.0)
				_comm("KESTREL CONTROL", Chatter.pick(Chatter.RAID_OVER), UiTheme.ACCENT)
				sfx.play("blueprint", -8.0, 1.0)
			"raid_gone":
				hud.message("The raiders have pulled out. No bounty this time.", UiTheme.MUTED, 5.0)
			"gate":
				if int(e.get("player", -1)) == me:
					sfx.play("blueprint", -14.0, 1.6, 1.0)
			"room":
				if int(e.player) == me and world.rooms_on:
					var rr := SimRooms.from_key(str(e.room))
					var th: Dictionary = SimRooms.THEMES[SimRooms.theme(world, rr)]
					var dn: String = SimWorld.DANGER[mini(int(SimRooms.room_tier(rr, SimRooms.center(rr))), SimWorld.DANGER.size() - 1)]
					var gates := SimRooms.links(world.seed_value, rr).size()
					var head := "%s  ·  %s  ·  Danger: %s" % [SimRooms.name(world.seed_value, rr), th.name, dn]
					if rr == SimRooms.HOME:
						head = "Home  ·  Kestrel-9's bubble"
					hud.banner(head, "%s  %d gate%s out.%s" % [th.blurb, gates, "" if gates == 1 else "s",
						"  Charted: you can launch straight here from the shipyard." if bool(e.first) and rr != SimRooms.HOME else ""])
			"gate_sealed":
				if int(e.player) == me:
					hud.message("Gate sealed: %d raider%s still hold this room. Clear them to open the way on (gates back are open)." % [int(e.left), "" if int(e.left) == 1 else "s"], Color(1.0, 0.55, 0.45), 3.5)
					sfx.play("denied", -10.0)
			"room_clear":
				if int(e.player) == me:
					var plan := str(e.get("plan", ""))
					hud.message("ROOM CLEAR. The gates on are open; a cache breaks loose (%d scrap%s), and the chart shows where every gate here leads." % [int(e.worth), (", and plans for the " + str(Parts.get_def(plan).name)) if plan != "" else ""], UiTheme.GOLD, 6.0)
					sfx.play("blueprint", -6.0, 1.2)
			"dock_refused":
				if int(e.player) == me and Time.get_ticks_msec() - refused_ms > 4000:
					refused_ms = Time.get_ticks_msec()
					hud.message("Clamps locked: clear the wave, then dock to refit.", UiTheme.GOLD, 3.5)
					sfx.play("denied", -8.0)
			"mine_laid":
				if my != null and (e.pos - my.pos).length() < 800.0:
					sfx.play("clang", -20.0, 0.55)
				if my != null and int(e.target) == my.id and not mine_warned:
					mine_warned = true
					hud.message("Minelayer! It's sowing mines astern. Don't chase it straight.", Color(1.0, 0.55, 0.3), 6.0)
					sfx.play("alarm", -14.0, 1.4, 1.0)
			"perk":
				hud.message("Dreadnought prize fitted: %s. %s" % [SimPerks.name_of(str(e.id)), SimPerks.ALL[str(e.id)].desc], UiTheme.GOLD, 7.0)
				shipyard.refresh_prize()
				if shipyard.visible:
					shipyard._refresh()
				sfx.play("blueprint", -6.0, 0.9)
				_save()
			"wing_hired":
				if int(e.player) == me:
					hud.message("Wingman hired for %d scrap. They launch with you." % int(e.fee), UiTheme.ACCENT, 5.0)
					sfx.play("blueprint", -10.0, 1.0)
					shipyard._refresh()
					_save()
			"wing_launch":
				if int(e.player) == me:
					_comm(str(e.name).to_upper(), Chatter.pick(Chatter.WING_LAUNCH), ShipArt.WINGMAN_TINT)
			"wing_lost":
				if int(e.player) == me:
					hud.message("Your wingman %s is down." % e.name, Color(1.0, 0.5, 0.4), 5.0)
					_comm(str(e.name).to_upper(), Chatter.pick(Chatter.WING_LOST), ShipArt.WINGMAN_TINT)
			"wing_home":
				if int(e.player) == me and world.players[me].state != "docked":
					hud.message("%s heads home." % e.name, UiTheme.MUTED, 4.0)
			"escort_ambush":
				hud.message("Ambush! Raiders are closing on the %s." % e.name, Color(1.0, 0.55, 0.3), 5.0)
				_comm(str(e.name).to_upper(), Chatter.pick(Chatter.ESCORT_AMBUSH), ShipArt.CIVILIAN_TINT)
				sfx.play("alarm", -10.0, 1.2, 1.0)
			"escort_done":
				_comm(str(e.name).to_upper(), Chatter.pick(Chatter.ESCORT_DONE), ShipArt.CIVILIAN_TINT)
				sfx.play("blueprint", -8.0, 0.9)
			"escort_lost":
				if shipyard.visible:
					shipyard._refresh()
				hud.message("The %s is gone. The station will send another when you next launch." % e.name, Color(1.0, 0.5, 0.4), 6.0)
			"escort_recalled":
				if shipyard.visible:
					shipyard._refresh()
				hud.message("With no escort out, the %s turns back. It sets out again when you next launch." % e.name, ShipArt.CIVILIAN_TINT, 6.0)
			"distress_lost":
				if not e.get("quiet", false):
					hud.message("The freighter's signal goes dead.", Color(1.0, 0.5, 0.4), 5.0)
			"hit":
				if my != null and e.ship == my.id:
					hud.hurt = minf(1.0, hud.hurt + float(e.dmg) / 30.0)
			"ping":
				var who: String = "You" if e.player == me else str(world.players[e.player].name)
				hud.add_ping(e.pos, who, ShipArt.team_tint(0, "", e.player))
				sfx.play("pickup", -6.0, 0.55, 0.2)
			"fort_kill":
				hud.message("%s destroyed. Its vault spills open: grab the scrap." % e.name, Color(1.0, 0.7, 0.4), 6.0)
				_save()
			"contract":
				if e.done:
					hud.message("Station job done. Dock to collect your pay.", UiTheme.GOLD, 5.0)
					sfx.play("blueprint", -8.0, 1.5)
			"contract_paid":
				var paid := "Job paid: +%d scrap." % int(e.reward)
				hud.message(paid, UiTheme.GOLD, 5.0)
				if e.player == me:
					sortie_report = (sortie_report + "\n" + paid) if sortie_report != "" else paid
				_save()
			"upgrade":
				shipyard.set_notice("")
				shipyard.set_report("Station upgrade installed: %s. %s" % [SimWorld.UPGRADES[e.id].name, SimWorld.UPGRADES[e.id].desc])
				sfx.play("blueprint", -6.0, 1.1)
				_save()
			"license":
				shipyard.set_notice("")
				shipyard.set_report("Hull license bought: ships may now have %d parts." % int(e.cells))
				sfx.play("blueprint", -6.0, 1.1)
				_save()
			"contract_new":
				shipyard._refresh()
				_save()
			"blueprint":
				hud.message("Blueprint recovered: %s. Dock to build it." % Parts.display_name(e.part), Color(0.45, 0.92, 0.86), 6.0)
				_save()
			"died":
				if e.player == me:
					hud.message("Ship destroyed. Escape pod launched.", UiTheme.BAD, 5.0)
					sortie_report = _sortie_text("Ship lost", -1)
					if not world.arena and world.buyback_price(me) >= 0:
						sortie_report += "\nThe yard has put you in a starter ship. Buy your old one back for %d scrap, or rebuild." % world.buyback_price(me)
					_save()
			"respawn":
				if e.player == me:
					hud.message("Back at the station." if world.arena else "Back at the station, in a starter ship.", UiTheme.ACCENT)
			"clang":
				if my != null and e.ship == my.id and e.get("hurt", false) and world.tick > clang_note:
					clang_note = world.tick + 10 * SimWorld.TICK_RATE
					hud.message("That came in at %d m/s and dented the intake. Match its drift first: under %d is safe." % [int(e.speed), int(SimWorld.CATCH_SPEED)], Color(1.0, 0.7, 0.35), 4.0)
			"stolen":
				if my != null and (e.pos - my.pos).length() < 900.0 and world.tick > stolen_note:
					stolen_note = world.tick + 8 * SimWorld.TICK_RATE
					hud.message("A scavenger snatched %d scrap. Shoot it and it spills the lot." % int(e.value), Color(0.85, 0.78, 0.4), 4.0)
			"hold_full":
				if e.player == me:
					hud.message("Hold full (%d scrap). Dock to bank it, or build more cargo holds." % int(e.hold), Color(1.0, 0.65, 0.3), 4.0)
					sfx.play("denied", -10.0)
			"no_hold":
				if e.player == me:
					if my != null and int(my.stats.get("unlinked_holds", 0)) > 0:
						hud.message("Your holds aren't linked to the intake: scrap can't reach them. Put a hold (or a Conduit) against the intake in the shipyard.", Color(1.0, 0.65, 0.3), 6.0)
					else:
						hud.message("No cargo hold: this ship can't carry scrap. Add a Cargo Hold in the shipyard.", Color(1.0, 0.65, 0.3), 5.0)
			"no_intake":
				if e.player == me:
					hud.message("Scrap only comes aboard through an Intake. Add one in the shipyard.", Color(1.0, 0.65, 0.3), 5.0)
			"cargo_spill":
				if e.player == me:
					hud.message("A hold was shot away: %d scrap spilled out. Scoop it back up!" % int(e.scrap), Color(1.0, 0.55, 0.3), 5.0)
			"boss":
				hud.message("WARNING: %s detected." % SimWorld.boss_name(int(e.get("level", 0))), Color(1.0, 0.55, 0.2), 6.0)
				_comm(Chatter.STATION, Chatter.pick(Chatter.BOSS), UiTheme.ACCENT)
			"hunters":
				if e.player == me:
					hud.message("Raiders caught the scent of your cargo. They're coming for it.", Color(1.0, 0.55, 0.3), 6.0)
					_comm("INTERCEPT", Chatter.pick(Chatter.HUNTERS), Color(1.0, 0.55, 0.3))
					sfx.play("alarm", -10.0, 1.4, 1.0)
			"ace_kill":
				hud.message("%s: \"%s\"" % [e.name, SimWorld.ACES[int(e.ace)].last], Color(1.0, 0.82, 0.3, 0.8), 5.0)
				hud.message("Bounty claimed: %s is dead. Grab the plans and the scrap." % e.name, Color(1.0, 0.82, 0.3), 7.0)
				sfx.play("blueprint", -4.0, 0.8)
				_save()
			"boss_return":
				if world.rooms_on:
					hud.message("A %s has jumped in, %d gates out. Its escorts are hungry." % [SimWorld.boss_name(int(e.level)), SimRooms.ring(world.boss_room)], Color(1.0, 0.55, 0.2), 8.0)
				else:
					hud.message("A %s has jumped in, %.0f km out. Its escorts are hungry." % [SimWorld.boss_name(int(e.level)), e.pos.length() / 1000.0], Color(1.0, 0.55, 0.2), 8.0)
				sfx.play("alarm", -8.0, 0.8, 1.0)
				_save()
			"victory":
				hud.victory_time = 0.0
				# A beat of slow motion as it breaks up (offline only: online must keep time).
				if net == null:
					Engine.time_scale = 0.3
					get_tree().create_timer(0.6, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)
				if not world.perk_offer.is_empty():
					hud.message("Kestrel-9's yard has a prize for the crew. Dock to pick a refit.", UiTheme.GOLD, 9.0)
					# A captain already in the yard (co-op) sees the offer straight away.
					if shipyard.visible:
						shipyard.prize_later = false
						shipyard.refresh_prize()
				_save()
				get_tree().create_timer(14.0).timeout.connect(func(): hud.victory_time = -1.0)
			"alert":
				if int(e.get("ace", -1)) >= 0 and my != null and e.get("target", -1) == my.id and not (int(e.ace) in taunted):
					taunted.append(int(e.ace))
					var ad: Dictionary = SimWorld.ACES[int(e.ace)]
					hud.message("%s: \"%s\"" % [ad.name, ad.taunt], Color(1.0, 0.82, 0.3), 6.0)
				elif my != null and e.get("target", -1) == my.id and world.tick > chatter_quiet:
					var al := world.get_ship(int(e.ship))
					if al != null and al.kind != "hauler" and Chatter.ALERT.has(al.faction):
						chatter_quiet = world.tick + 60 * 9
						_comm(Chatter.callsign(al.faction), Chatter.pick(Chatter.ALERT[al.faction]), ShipArt.team_tint(1, al.kind, -1, al.faction))
			"kill":
				var victim_faction: String = str(e.get("faction", ""))
				if my != null and int(e.get("by", -1)) == my.id and str(e.get("kind", "")) != "hauler" and Chatter.LOSS.has(victim_faction) and world.tick > chatter_quiet and randf() < 0.35:
					chatter_quiet = world.tick + 60 * 6
					_comm(Chatter.callsign(victim_faction), Chatter.pick(Chatter.LOSS[victim_faction]), ShipArt.team_tint(1, "raider", -1, victim_faction))


# ---------------------------------------------------------------- saving

func _save() -> void:
	if world == null or mode != Mode.PLAYING or world.arena or fc_name != "":
		return
	# In co-op only the host keeps the campaign.
	if net != null and not net.is_host():
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		var prof := world.profile()
		prof["slots"] = design_slots
		prof["hulk"] = shipyard.hulk
		if goals != null:
			prof["goal"] = goals.step
		f.store_string(JSON.stringify(prof))
		_announce_medals(prof)


## Calls out commendations earned since the campaign was opened.
func _announce_medals(prof: Dictionary) -> void:
	for m in Medals.earned(prof):
		if not (m in medals_seen):
			medals_seen.append(m)
			hud.message("COMMENDATION: %s" % m, UiTheme.GOLD, 7.0)
			sfx.play("blueprint", -6.0, 1.3)


## A line to paste to friends: the day, its rule and how far this run got.
func _daily_share() -> String:
	if daily_day < 0 or world == null or world.wave <= 0:
		return ""
	var best := daily_best_wave if daily_best_day == daily_day else 0
	var bar := "#".repeat(mini(world.wave, 20))
	return "BATTLESHIPS daily %s · %s · wave %d [%s]%s" % [Time.get_date_string_from_unix_time(daily_day * 86400),
		SimArena.daily_rule(daily_day).name, world.wave, bar, "  (my best today: %d)" % best if best > world.wave else ""]


## Records a wave reached in today's daily challenge.
func _note_daily(wave: int) -> void:
	if daily_best_day != daily_day:
		daily_best_day = daily_day
		daily_best_wave = 0
	if wave > daily_best_wave:
		daily_best_wave = wave
		_save_settings()


func _show_title(has_save: bool) -> void:
	Engine.time_scale = 1.0
	photo_mode = false
	hud.modulate.a = 1.0
	menu.summary = _save_summary() if has_save else ""
	if arena_best > 0:
		menu.summary += ("  ·  " if menu.summary != "" else "") + "Arena best: wave %d" % arena_best
	var today := _today()
	menu.daily_label = "Daily: %s" % SimArena.daily_rule(today).name
	if daily_best_day == today and daily_best_wave > 0:
		menu.daily_label += " (wave %d)" % daily_best_wave
	menu.show_title(has_save)


## One line about the saved campaign for the title screen.
func _save_summary() -> String:
	var p := _read_save()
	if p.is_empty():
		return ""
	var parts: Array[String] = ["%d scrap banked" % int(p.get("bank", 0))]
	var u := SimWorld._arr(p, "unlocks")
	parts.append("%d of %d parts" % [maxi(u.size(), Parts.starting_unlocks().size()), Parts.ORDER.size()])
	var aces := SimWorld._arr(p, "aces_dead")
	if not aces.is_empty():
		parts.append("%d of %d aces" % [aces.size(), SimWorld.ACES.size()])
	var bl := int(p.get("boss_level", 1 if p.get("boss_defeated", false) else 0))
	if bl > 0:
		parts.append("%d Dreadnought%s down" % [bl, "" if bl == 1 else "s"])
	if not SimWorld._arr(p, "perk_offer").is_empty():
		parts.append("a prize to pick")
	return "Your campaign: " + "  ·  ".join(parts)


func _export_save() -> void:
	if mode == Mode.PLAYING and world != null and not world.arena:
		_save()
	if not FileAccess.file_exists(SAVE_PATH):
		help_panel.set_save_note("There's no campaign saved yet.")
		return
	DisplayServer.clipboard_set(SaveCode.encode(FileAccess.get_file_as_string(SAVE_PATH)))
	help_panel.set_save_note("Save code copied. Paste it into Records on the other machine and press Load it.")


## Replaces the saved campaign with one from a code (the old one goes to the backup).
func _import_save(code: String) -> void:
	var data := SaveCode.decode(code)
	if data.is_empty():
		help_panel.set_save_note("That isn't a save code. It should start with %s" % SaveCode.TAG)
		return
	if FileAccess.file_exists(SAVE_PATH):
		var bak := FileAccess.open(SAVE_PATH + ".bak", FileAccess.WRITE)
		if bak != null:
			bak.store_string(FileAccess.get_file_as_string(SAVE_PATH))
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		help_panel.set_save_note("Couldn't write the save here.")
		return
	f.store_string(JSON.stringify(data))
	f.close()
	help_panel.open_records(data, true)
	help_panel.set_save_note("Campaign loaded. Close this and press Continue.")


func _read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var data = JSON.parse_string(f.get_as_text())
	return data if data is Dictionary else {}


func _save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"controls_v": 2, "tank": tank_controls, "muted": muted, "music": music_on, "difficulty": difficulty, "relay": relay_url, "shake": shake_on, "fx": fx_level, "paint": paint, "arena_best": arena_best, "daily_day": daily_best_day, "daily_wave": daily_best_wave}))


func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text()) if f != null else null
	if data is Dictionary:
		# Settings from before Classic became the default switch over once.
		tank_controls = bool(data.get("tank", true)) or int(data.get("controls_v", 1)) < 2
		muted = bool(data.get("muted", false))
		music_on = bool(data.get("music", true))
		difficulty = clampi(int(data.get("difficulty", 1)), 0, 2)
		shake_on = bool(data.get("shake", true))
		fx_level = clampi(int(data.get("fx", 0 if shake_on else 1)), 0, 2)
		paint = clampi(int(data.get("paint", -1)), -1, ShipArt.PAINTS.size() - 1)
		arena_best = int(data.get("arena_best", 0))
		daily_best_day = int(data.get("daily_day", -1))
		daily_best_wave = int(data.get("daily_wave", 0))
		relay_url = str(data.get("relay", relay_url))
