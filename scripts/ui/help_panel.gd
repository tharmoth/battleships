## "How to play": the rules, controls and parts on one scrolling page.
## The parts section is built from the part table, so it never goes stale.
class_name HelpPanel
extends Control

signal closed
signal export_requested
signal import_requested(code: String)

var text: RichTextLabel
var title: Label
## Records page footer: carry the campaign to another browser as a code.
var save_row: HBoxContainer
var save_edit: LineEdit
var save_note: Label
var import_button: Button


var panel: PanelContainer


## The panel shrinks to fit short screens (phones) so its bottom row stays reachable.
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_fit()


func _fit() -> void:
	var vs := get_viewport_rect().size
	if panel != null and vs.y > 0.0:
		panel.custom_minimum_size = Vector2(minf(900.0, vs.x - 24.0), minf(620.0, vs.y - 24.0))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(900, 620)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	title = UiTheme.label("HOW TO PLAY", 26, UiTheme.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UiTheme.button("Close  [Esc]", func(): closed.emit(), 15))
	text = RichTextLabel.new()
	text.bbcode_enabled = true
	text.scroll_active = true
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override("normal_font_size", 15)
	text.add_theme_font_size_override("bold_font_size", 15)
	text.add_theme_color_override("default_color", UiTheme.TEXT)
	v.add_child(text)
	text.text = page()
	save_row = HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 8)
	v.add_child(save_row)
	save_row.add_child(UiTheme.button("Copy save code", func(): export_requested.emit(), 13))
	save_edit = LineEdit.new()
	save_edit.placeholder_text = "Paste a save code (BSAVE1:...) to bring a campaign here"
	save_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_edit.add_theme_font_size_override("font_size", 13)
	save_row.add_child(save_edit)
	import_button = UiTheme.button("Load it", func(): import_requested.emit(save_edit.text), 13)
	save_row.add_child(import_button)
	save_note = UiTheme.label("", 12, UiTheme.GOLD)
	v.add_child(save_note)
	save_row.hide()
	save_note.hide()
	_fit()


func open() -> void:
	_fit()
	save_row.hide()
	save_note.hide()
	title.text = "HOW TO PLAY"
	text.text = page()
	show()
	text.scroll_to_line(0)


## The campaign's records, from a saved profile (see SimWorld.profile()).
func open_records(p: Dictionary, can_import := true) -> void:
	_fit()
	save_row.show()
	save_note.show()
	save_note.text = "A save code carries this campaign to another browser or computer."
	save_edit.text = ""
	save_edit.visible = can_import
	import_button.visible = can_import
	title.text = "CAMPAIGN RECORDS"
	text.text = records_page(p)
	show()
	text.scroll_to_line(0)


func set_save_note(t: String) -> void:
	save_note.text = t


static func records_page(p: Dictionary) -> String:
	var t := SimWorld._dict(p, "totals")
	var mins := int(t.get("flight_ticks", 0)) / 3600
	var aces := SimWorld._arr(p, "aces_dead")
	var forts := SimWorld._arr(p, "forts_dead")
	var unlocks := SimWorld._arr(p, "unlocks")
	var bl := int(p.get("boss_level", 0))
	var rows := [
		["Time in flight", "%d h %02d min" % [mins / 60, mins % 60] if mins >= 60 else "%d min" % mins],
		["Scrap picked up", "%d" % int(t.get("scrap", 0))],
		["Best single haul", "%d scrap" % int(t.get("best_haul", 0))],
		["Deepest trip", "%.1f km from home" % (float(t.get("deepest", 0)) / 1000.0)],
		["Rooms charted", "%d  (%d swept)" % [int(t.get("rooms", 0)), int(t.get("rooms_cleared", 0))]],
		["Deepest room", "%d gates out" % int(t.get("deepest_ring", 0))],
		["Ships destroyed", "%d" % int(t.get("kills", 0))],
		["Ships lost", "%d" % int(t.get("deaths", 0))],
		["Hulks towed home", "%d" % int(t.get("tows", 0))],
		["Ships rammed to death", "%d" % int(t.get("rams", 0))],
		["Wingmen hired", "%d" % int(t.get("wings", 0))],
		["Raids driven off", "%d" % int(t.get("raids", 0))],
		["Blueprints found", "%d  (%d of %d parts known)" % [int(t.get("blueprints", 0)), maxi(unlocks.size(), Parts.starting_unlocks().size()), Parts.ORDER.size()]],
		["Station jobs done", "%d" % int(p.get("contracts_done", 0))],
		["Outposts razed", "%d" % forts.size()],
		["Aces collected", "%d of %d" % [aces.size(), SimWorld.ACES.size()]],
		["Dreadnoughts sunk", "%d" % bl],
		["Hull license", "%d parts" % SimWorld.LICENSE_CELLS[clampi(int(p.get("license", 0)), 0, SimWorld.LICENSE_CELLS.size() - 1)]],
		["Station upgrades", _upgrade_names(p.get("upgrades", []))],
		["Dreadnought prizes", _perk_names(SimWorld._arr(p, "perks"))],
	]
	var s := "[table=2]"
	for r in rows:
		s += "[cell][color=#8fa3b8]%s[/color]      [/cell][cell][b]%s[/b][/cell]" % r
	s += "[/table]\n"
	if not aces.is_empty():
		s += _h("Wanted posters, struck through")
		var names := PackedStringArray()
		for i in aces:
			if int(i) >= 0 and int(i) < SimWorld.ACES.size():
				names.append(str(SimWorld.ACES[int(i)].name))
		s += ", ".join(names) + "\n"
	var medals := Medals.all(p)
	s += _h("Commendations  %d / %d" % [Medals.earned(p).size(), medals.size()])
	s += "[table=2]"
	for m in medals:
		if m[2]:
			s += "[cell][color=#ffd84d]★ %s[/color]      [/cell][cell][color=#8fa3b8]%s[/color][/cell]" % [m[0], m[1]]
		else:
			s += "[cell][color=#5a6470]☆ %s[/color]      [/cell][cell][color=#5a6470]%s[/color][/cell]" % [m[0], m[1]]
	s += "[/table]\n"
	if bl == 0:
		s += "\n[color=#ffb060]The Dreadnought still waits in the dark.[/color]"
	else:
		s += "\n[color=#ffd84d]Next up: %s.[/color]" % SimWorld.boss_name(bl)
	return s


func _unhandled_input(e: InputEvent) -> void:
	if not visible:
		return
	if e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.7))


static func _perk_names(ids: Array) -> String:
	var out: Array = []
	for id in ids:
		out.append(SimPerks.name_of(str(id)))
	return "none yet" if out.is_empty() else ", ".join(out)


static func _upgrade_names(ids: Array) -> String:
	var names := PackedStringArray()
	for id in ids:
		if SimWorld.UPGRADES.has(str(id)):
			names.append(str(SimWorld.UPGRADES[str(id)].name))
	return ", ".join(names) if not names.is_empty() else "none yet"


static func _h(s: String) -> String:
	return "\n[font_size=19][color=#73ccc7]%s[/color][/font_size]\n" % s


static func page() -> String:
	var gold := "[color=#ffd95a]%s[/color]"
	var out := ""
	out += "Build a warship out of parts, fly it into the dark and shoot other ships apart one part at a time. Every part you knock off is %s. Haul it home, bank it, and build something bigger. A Dreadnought waits about 9 km out.\n" % (gold % "scrap")
	out += _h("The loop")
	out += "[b]1.[/b] Launch from the shipyard and fly out of station space (the faint outer circle, about 1 km out).\n"
	out += "[b]2.[/b] Shoot asteroids and enemies apart for scrap. Scrap only comes aboard through the front face of an [b]Intake[/b] (the striped ring at your bow). Nothing pulls it in: there is no drag out here, so chunks keep drifting and so do you once you stop burning. Match a chunk's drift, line the mouth up, then nose onto it. Whatever meets the mouth goes in, but a chunk that comes in faster than about 60 m/s (less for a heavy one) dents the intake; anything that meets the hull elsewhere bounces off and shoves you a little. The marks on nearby scrap are [color=#73ff8c]green[/color] when it is slow enough against you, [color=#ffc84d]amber[/color] for a knock, [color=#ff5a47]red[/color] when it will dent the intake. The Δv readout is the closing speed of the chunk your intake points at. The intake's mouth flares a little wider than its cell, and a chunk only a little too fast just knocks it.\n"
	out += "[b]Flight computer:[/b] like the autopilot of a mining ship, it points the ship one way and pushes it another. [b]Left click[/b] a chunk, a rock or a wreck to lock it (or point and press [b]F[/b], [b]R[/b] or the middle mouse button): the computer matches its drift, holds the range and keeps the bow on it. Hold [b]W[/b] to close in (a chunk comes into your intake at half its safe speed, and the lock moves on to the next one in reach), [b]S[/b] to back off, [b]A/D[/b] to circle it; R again lets go. [b]X[/b] stops the ship: fast, it flips and burns; slow, it trims on its jets without turning. Round the ship a [b]diamond[/b] shows where you are drifting (against the locked target) and an [b]octagon[/b] where the computer wants you to drift. Hold the [b]right button[/b] and the bow follows the mouse; let go and it holds that heading. [b]Left-drag[/b] sets a velocity, ΔV style: the arrow is one second of flight, and when you let go the computer flies at that speed and holds it (a tiny drag means stop). Start the drag on a chunk, a rock or a ship and the velocity is against that thing: it keeps pace as it drifts, and it never closes faster than it can brake, so a drag straight at a rock stops short of it and one at a chunk meets it at a safe speed, and the ship ends up facing it. The [b]Up/Down[/b] arrows raise or lower the speed it holds; Q/E turn the bow without letting go. Firing a thruster by hand (W/S/A/D, or Shift) hands the helm back. (In the twin-stick layout the right button does both: a click points, a drag sets the velocity.) It spends reaction mass like your own hands would. The autopilot also looks a couple of seconds ahead for rocks and holds still when it reaches your waypoint.\n"
	out += "[b]Manipulator Arm and Haul Drones:[/b] an arm (linked to the intake like a hold) reaches about 150 m for slow chunks, takes up their drift and swings them round the hull into the intake, one at a time; Rangefinders lengthen it and Coolant Loops speed it up. It also holds a tow line on derelicts. [b]Haul Drones[/b] (plans from haulers, and from caches in rooms swept two gates out) fetch chunks from up to 450 m and push them into the mouth at a safe speed, though not through rock. Rocks pay a little, enough to fit out a first ship; [b]bandits[/b] pay far more (a raider is worth a whole rock field, more the farther out), so go hunting once you can.\n"
	out += "[b]3.[/b] Scrap you carry is [b]cargo[/b], and you can only carry what your [b]Cargo Holds[/b] fit (30 each). A full hold takes nothing more, a hold shot away spills what no longer fits, and scrap is heavy: a loaded ship is slower to push and turn. Fly back inside the ring and dock to [b]bank[/b] it. A full hold is noisy: carry a lot through dangerous space and raiders come for it.\n"
	out += "[b]4.[/b] [b]Lose your ship and it is gone.[/b] The yard puts you in a starter ship (on loan: its parts refund nothing), or you can [b]buy your old ship back[/b] with banked scrap. Your cargo is left floating where you fell for five minutes (marked LOST CARGO). Your bank and blueprints are always safe. Lost every engine (or all your fuel) far out? Pause and pick [b]Abandon ship[/b].\n"
	out += "[b]5.[/b] In the shipyard, paint parts onto the grid and launch. A refit costs only the difference from your last ship; removing parts refunds them.\n"
	out += "[b]6.[/b] Cyan [color=#66ffff]?[/color] pickups are [b]blueprints[/b]. Each one unlocks a new part.\n"
	out += "[b]7.[/b] [b]Salvage:[/b] a dead bandit leaves a [b]hulk[/b]. Hold [b]B[/b] ([b]F[/b] in the twin-stick layout; RB, or TORCH on touch) to cut the part nearest your aim free. The torch only bites while you hold still against the hulk. Catch the loose part in your intake (10 hold space) and dock: stored parts cost nothing to fit, even before you find their blueprint.\n"
	out += "[b]8.[/b] [b]Vacuum and reaction mass:[/b] nothing slows you down. You keep every m/s until you burn it off, and stopping costs as much fuel as starting did (more for a heavy ship; boost is wasteful). The HUD shows your [b]Δv[/b]: the speed change your fuel still buys. Loose rocks are everywhere, so don't go faster than you can stop. Fuel lives in [b]Fuel Tanks[/b], and an [b]Engine[/b] only fires when a tank feeds it. [b]Thrusters[/b] need no fuel line: they are the only thing that turns a ship (for free), and they push it every way (ahead, astern, sideways) on the same fuel; the main engines only push ahead. Watch the [b]fuel alarms[/b]: amber [b]LOW FUEL: TURN BACK[/b] when you're getting near what it takes to stop and fly home, red [b]BINGO[/b] when you're below it. Dry, you drift on cold gas: the bridge's weak jets and a puff from the thrusters. Launching refuels; pale blue [b]ice[/b] rocks break into chunks your intake scoops into the tanks.\n"
	out += _h("Controls")
	out += "[b]Keyboard and mouse (ΔV layout, the default):[/b] W/S/A/D fire the thrusters: ahead, astern, to port and to starboard. Q/E (or the Left/Right arrows) turn; the ship turns with momentum, so let go and it keeps spinning unless a [b]Gyro[/b] holds it: tap the other way to stop. Shift lights the main engine (Ctrl for the afterburner). Space fires at the mouse. Left click locks the flight computer on what you click, left-drag sets a velocity (against what the drag starts on), the right button points the ship, the Up/Down arrows change the speed the computer holds, X stops, F (or R, or the middle button) locks what's under the mouse. G docks, Tab opens the star map (click it to set a waypoint), Esc pauses, V pings the spot under the mouse for your crew, T cuts a tow line, B holds the cutting torch, H engages the autopilot (to your waypoint, or home to dock; move to take over), the wheel zooms, F2 mutes, F9 hides the HUD for screenshots.\n"
	out += "[b]Twin-stick layout[/b] (switch in the pause menu): WASD sets the velocity you want and the ship burns to match it (let go and you coast); left click or Space fires, Shift boosts, Z/C strafe, E docks, Q pings, F holds the torch, R locks, and the right button points (a click) or sets a velocity (a drag).\n"
	out += "[b]Gamepad:[/b] left stick flies, right stick aims, right trigger fires, left trigger boosts, A docks, Start pauses, Back opens the map, Y cuts a tow line, RB holds the cutting torch, X engages the autopilot. Menus follow the stick and A.\n"
	out += "[b]Touch:[/b] left thumb anywhere on the left half flies, right thumb on the right half aims and fires. Buttons at the right edge boost, open the map, engage the autopilot (AUTO) and pause; LOCK takes the nearest chunk (push forward to bring it in), STOP stops, and after HELM the next touch on the view points the ship (a tap) or sets the velocity to hold (a drag, against whatever it starts on); a Dock button appears in the ring and a TORCH button near a hulk.\n"
	out += _h("Ship rules")
	out += "Exactly one [b]bridge[/b]: lose it and the ship is lost, so bury it deep. At least one [b]engine[/b] a Fuel Tank feeds, each with an empty cell behind it for exhaust. Every part must connect to the bridge. Up to 64 parts, more with a hull license (bought in the shipyard when your ship nears the limit). Heavier ships turn slower: thrusters do the turning (engines don't), gyros help. Guns need energy (reactors make it, batteries store it). The shipyard shows speed, energy balance, firepower and which danger band the design is fit for.\n"
	out += "[b]Adjacency:[/b] a [b]Cargo Hold[/b] only carries scrap when it is linked to an Intake (touching it, or through other holds or [b]Conduits[/b]), and fuel runs the same way: an [b]Engine[/b] only fires when a [b]Fuel Tank[/b] feeds it (touching it, or through tanks, engines or Conduits), and a tank no engine reaches is dead weight. The shipyard draws the lines (gold for cargo, blue for fuel) and rings unlinked parts, dry engines included, in amber. [b]Thrusters[/b] turn the ship harder the farther from its centre they sit, so put them out on the flanks. [b]Boosters[/b] (Bulkhead, Rangefinder, Coolant Loop, Overcharger, Power Coupling, Fuel Injector) lift every matching part they touch, on all four sides, and stack up to a cap: green chevrons show what each one lifts. Reactors run hotter beside other reactors, and armour plates beside other plates. Hover a placed part to see what it gets where it sits.\n"
	out += "[b]Gun mounts:[/b] guns are fixed. Each swings only so far either side of the way it points (railgun 6°, laser 30°, ion 35°, cannon 40°, flak 60°, rockets 75°; missiles and PDCs turn all round), so you aim the ship. In the shipyard, press [b]R[/b] (or [b]Turn gun[/b]) to turn the next gun a quarter turn, or hover a placed gun and press R; the wedge shows its arc. In flight, faint lines show where your guns bear, and they turn red when you fire outside them. Hold fire without steering and the ship swings its main battery onto the cursor.\n"
	out += "[b]Rooms and gates:[/b] space is a chain of bubbles linked by warp gates; outside them is empty void, and a bubble's wall throws you back. Fly into a gate to jump; your tow, drones and wingman come along. Each ring of rooms is a step more dangerous than the last, and every room has a theme (asteroid belt, ice field, wreck graveyard, raider nest, minefield, nebula, ion storm...). Drive every hostile out of a room to [b]sweep[/b] it: you get a scrap cache (bigger in deep rooms, raider nests, minefields and storms) and its neighbours are charted. Gates into rooms nobody has been to stay [b]sealed[/b] until the room you are in is swept; gates back to known rooms (and out of the home bubble) are always open. The autopilot routes gate by gate, and the map shows what you have charted.\n"
	out += "[b]Deep launch:[/b] from the shipyard you can launch straight into any room you have visited, for a fee that grows with how deep it is. The [b]Gate relay[/b] halves the fee, and the [b]Jump beacon[/b] takes you home from any swept room (autopilot with no waypoint set).\n"
	out += _h("Parts")
	for id in Parts.ORDER:
		var d: Dictionary = Parts.DEFS[id]
		var tag := "" if d.get("start", false) else "  [color=#7a8a99](blueprint)[/color]"
		var arc := ""
		if d.has("arc"):
			arc = " Turret: fires all round." if not Parts.rotatable(id) else " Fixed: swings %d° either side." % int(d.arc)
		out += "[b]%s[/b]  %s scrap%s. %s%s\n" % [d.name, gold % str(d.cost), tag, d.desc, arc]
	out += _h("What's out there")
	out += "The danger shown at the top of the screen rises with distance: Low, Guarded, Moderate, High, Severe, Extreme, Lethal. Richer enemies, richer scrap, better blueprints.\n"
	out += "[b]Factions:[/b] [color=#ff6650]Scrappers[/color] brawl close to home with cannons and flak; farther out, some ram you prow-first. [color=#ff4d9e]Corsairs[/color] are fast and hit and run with lasers. [color=#9e73ff]Bastion[/color] hold the deep in slow, armoured ships with missiles, shields and railguns. Some Scrapper and Bastion ships farther out (and in later arena waves) lay mines astern: don't chase them straight down their wake.\n"
	out += "[b]Scavengers[/b] (dull yellow) work the space nearest the station. They don't fight: they race you to loose scrap, trail you while you shoot, and otherwise cut scrap off the rocks round their [b]cache[/b] and haul each full load home (a room one gate out holds one cache and four of them). Shoot one and what it stole spills out; break open the cache for the lot. Nothing you destroy comes back: a swept room stays swept. A band farther out they fly with one armed ship that shoots back up close, and past about 3.5 km it's raiders. A raider left with no guns gives up once it has lost its engines or a third of its ship (your kill).\n"
	out += "[b]Haulers[/b] (yellow on radar) run rather than fight and are full of scrap. [b]Derelicts[/b] are free salvage: shoot them apart, or with a Manipulator Arm aboard fly close to tow one home and dock to sell the whole hulk (the yard keeps its layout: Load hulk in the shipyard). [b]Ship graveyards[/b] (grey crosses on the map) hold several derelicts at once. [b]Commendations[/b] for milestones are listed under Records. [b]Asteroids[/b] block shots and ships; shoot them for scrap, and look for gold-veined fields worth more.\n"
	out += "[b]Nebulae:[/b] coloured fog out past the Low band. Your radar is short in there, but raiders have to get close to see you too.\n"
	out += "[b]Ion storms:[/b] violet crackling gas, deeper out. Shields fail in there and reactors run at 60%, for raiders as much as for you. Bastion ships lean on their shields: catch them in a storm.\n"
	out += "[b]Distress calls:[/b] a white MAYDAY marker means a freighter is under attack. Kill its raiders while it still flies and the crew pays in scrap, sometimes in blueprints.\n"
	out += "[b]Minefields:[/b] small red spiked mines lunge at anything that comes close and explode on contact. Shoot them from a distance; point defence picks them off.\n"
	out += "[b]Outposts:[/b] fixed gun platforms deeper out. They can't chase you, so pick your angle. Each holds a vault of scrap and plans for a new part, and stays destroyed.\n"
	out += "[b]Station jobs:[/b] the station posts one job at a time (destroy raiders, break asteroids, reach a survey beacon, claim a bounty, escort a freighter to its jump point, or tow derelicts home once you fly with a Manipulator Arm). An escorted freighter leaves with you and waits whenever you stray more than 750 m. It shows under your goal. Finish it, then dock to get paid. You can ask for a different job in the shipyard before you start one.\n"
	out += "[b]Station upgrades:[/b] once your bank fills up, the shipyard offers one-off upgrades: a Scanner array (longer radar, far-off derelicts and outposts), a Salvage crane (hulks you tow are worth half again) a Refinery (every load docked is worth a fifth more), a Bounty office (jobs pay half again) and a Drydock (refits cost 15% less).\n"
	out += "[b]Dreadnought prizes:[/b] sink a Dreadnought and the yard offers three permanent refits for the crew. Pick one when you dock.\n"
	out += "[b]Raids:[/b] now and then a raiding party comes for Kestrel-9 while you fly nearby. They cross the ring, so the station's guns help. The station pays a bounty for each raider killed that you put a shot into; dock and they pull out unpaid.\n"
	out += "[b]Wingmen:[/b] after a few kills the shipyard can hire you a merc for one sortie. They launch with you, hold off your right wing, fight whatever is near you (your missile lock first) and fly home when you dock.\n"
	out += "[b]Wanted aces:[/b] six named captains wait in lairs marked on the star map, one per band of danger. Each carries plans for a part you lack and a fat bounty.\n"
	out += "[b]The Dreadnought[/b] (??? on screen) needs a big, well-built ship: armour, energy, lots of guns. Use rocks for cover and pull back to repair (the crew patches parts to 60% out of the fight; a Repair Bay goes all the way). Wounded, it launches fighters from its hangar. Kill it and a bigger one comes, farther out: a Carrier, then a Lancer, each tougher than the last.\n"
	out += "[b]Sharing designs:[/b] the shipyard's Share button gives a short code for your ship. Paste a friend's code there to load theirs.\n"
	out += _h("Arena")
	out += "A quick game beside the campaign: every part is unlocked and you start with %d scrap. Fly about 1.2 km out, past station space, and raiders come in waves, harder each time, with a Warlord every fifth wave. Clearing a wave banks a bonus, so dock and refit between waves (the clamps stay locked while raiders are still flying). You have %d ships per run (two more per extra captain online). Your best wave is kept.\n" % [SimArena.START_BANK, SimArena.LIVES]
	out += "The [b]Daily challenge[/b] is an arena run everyone flies the same way that day (UTC): the same seed, so the same waves, at Normal difficulty, with one rule from a rota of %d, such as no shields or half the bank. Your best wave for the day is kept.\n" % SimArena.DAILY_RULES.size()
	out += _h("Co-op")
	out += "Up to four captains share one bank, one set of blueprints and one Dreadnought. Choose Online co-op, host a room and share the four-letter code (in the browser, L copies an invite link).\n"
	return out
