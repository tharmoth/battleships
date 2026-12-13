## Boss balance check: a hand-designed player ship, flown by a simple kiting pilot,
## against the Dreadnought and its escorts over several seeds.
##   godot --headless --script res://tools/boss_duel.gd -- [design=battleship] [seeds=6]
extends SceneTree

const DESIGNS := {
	# ~700 scrap: what a player has after a few good sorties.
	"gunboat": [
		"..AAA..",
		".ACACA.",
		"ACRBRCA",
		"ACHRHCA",
		".HEHEH.",
		".E...E.",
	],
	# ~1100 scrap: lasers, shields and armour.
	"battleship": [
		"...AAA...",
		"..ALALA..",
		".ACACACA.",
		"ACRSBSRCA",
		"ACTRTRTCA",
		".ARGHGRA.",
		".EHEHEHE.",
	],
	# A maxed-out 64-part gun platform, like the bot builds late on.
	"maxed": [
		"...CCCCC...",
		".ACCCCCCCA.",
		"ACRCRCRCRCA",
		"ACRSTBTSRCA",
		"ACRRTRTRRCA",
		"..CTGTGTC..",
		"..EHEHEHE..",
	],
	# ~1500 scrap: missiles and point defence too.
	"dreadnought_hunter": [
		"...AAAAA...",
		"..ALALALA..",
		".ACACMCACA.",
		"ACRSTBTSRCA",
		"APRRHRHRRPA",
		".AMTGTGTMA.",
		"..EHEHEHE..",
	],
	# A late-campaign ship: deep parts and a bigger hull license (for Mk II and later).
	"late": [
		"....WWW....",
		"..ALALALA..",
		".AZCZCZCZA.",
		"AZCUSBSUCZA",
		"AZRTRURTRZA",
		"APCRTQTRCPA",
		".AMTGTGTMA.",
		".AZHHRHHZA.",
		"..EHEHEHE..",
	],
}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var which: String = args[0] if args.size() > 0 else "battleship"
	var seeds := int(args[1]) if args.size() > 1 else 6
	verbose = "-v" in args
	for a in args:
		if a.begins_with("--plating="):
			plating = float(a.substr(10))
		elif a.begins_with("--damage="):
			bdamage = float(a.substr(9))
		elif a.begins_with("--level="):
			level = int(a.substr(8))
		elif a.begins_with("--layout="):
			EnemyDesigner.force_layout = int(a.substr(9))
	var first := int(args[2]) if args.size() > 2 and args[2].is_valid_int() else 1
	if not DESIGNS.has(which):
		print("unknown design '%s'; pick one of %s" % [which, DESIGNS.keys()])
		quit(1)
		return
	var design := EnemyDesigner.from_rows(DESIGNS[which])
	var errs := ShipDesign.errors(design, null, true, 124)
	if not errs.is_empty():
		print("%s is not a valid design: %s" % [which, errs])
		quit(1)
		return
	print("%s: cost %d, %d parts, errors %s" % [which, ShipDesign.cost(design), design.size(), errs])
	var wins := 0
	for sd in range(first, first + seeds):
		var r := _duel(design, sd)
		print("  seed %d: %s" % [sd, r])
		if r.begins_with("WIN"):
			wins += 1
			win_times.append(float(r.split(" ")[2]))
	var avg := 0.0
	for x in win_times:
		avg += x / win_times.size()
	print("%s won %d / %d (average win %.0f s)" % [which, wins, seeds, avg])
	print("sim step: average %.2f ms, worst %.2f ms" % [step_total / 1000.0 / maxf(step_count, 1), step_max / 1000.0])
	quit()


var verbose := false
var win_times: Array = []
var plating := -1.0
var level := 0
var bdamage := -1.0
var dmg_by := {}
var step_total := 0
var step_count := 0
var step_max := 0


func _duel(design: Dictionary, sd: int) -> String:
	var w := SimWorld.new(sd)
	if plating > 0.0:
		w.boss_plating = plating
	if bdamage > 0.0:
		w.boss_damage = bdamage
	w.add_player("Duelist")
	w.boss_level = level
	w.unlocks = Parts.ORDER.duplicate()
	w.bank = 99999
	w.license = SimWorld.LICENSE_CELLS.size() - 1
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(design)}])
	var s := w.player_ship(0)
	s.pos = w.boss_pos + (Vector2.ZERO - w.boss_pos).normalized() * 1500.0
	var start_value := s.cells.size()
	for i in 60 * 60 * 4:
		s = w.player_ship(0)
		if s == null:
			var boss := w.get_ship(w.boss_id)
			return "LOSS at %.0f s, boss %d%% parts" % [i / 60.0, int(100.0 * boss.cells.size() / 169.0) if boss else -1]
		var t0 := Time.get_ticks_usec()
		w.step([_pilot(w, s)])
		var dt := Time.get_ticks_usec() - t0
		step_total += dt
		step_count += 1
		step_max = maxi(step_max, dt)
		if verbose:
			for e in w.events:
				if e.t == "hit" and e.get("ship", -1) == w.boss_id:
					dmg_by["->boss"] = dmg_by.get("->boss", 0.0) + float(e.dmg)
				if e.t == "shield" and e.get("ship", -1) == w.boss_id:
					dmg_by["->bshield"] = dmg_by.get("->bshield", 0) + 1
				if e.t == "rock_hit":
					dmg_by["->rock"] = dmg_by.get("->rock", 0) + 1
				if e.t == "fire" and e.get("ship", -1) == s.id:
					dmg_by["fired"] = dmg_by.get("fired", 0) + 1
				if e.t == "hit" and e.get("ship", -1) == s.id:
					var src := w.get_ship(e.get("source", -1))
					var key := "%s:%s" % [src.kind if src else "?", e.get("kind", "?")]
					dmg_by[key] = dmg_by.get(key, 0.0) + float(e.get("dmg", 0.0))
			if i % 120 == 0:
				var boss := w.get_ship(w.boss_id)
				var esc := 0
				for o in w.ships:
					if o.kind == "escort" and o.alive:
						esc += 1
				print("    t=%2d hp=%.2f cells=%d boss=%s esc=%d dist=%d energy=%d %s" % [i / 60, s.hp_fraction(), s.cells.size(),
					str(boss.cells.size()) if boss else "-", esc, int((w.boss_pos - s.pos).length()) if boss == null else int((boss.pos - s.pos).length()), int(s.energy), dmg_by])
		for e in w.events:
			if e.t == "victory":
				return "WIN at %.0f s, %d/%d parts left" % [i / 60.0, s.cells.size(), start_value]
	return "TIMEOUT"


func _pilot(w: SimWorld, s: SimShip) -> Dictionary:
	var boss := w.get_ship(w.boss_id)
	var target: SimShip = boss
	for o in w.ships:
		if o.team == 1 and o.alive and o.kind != "boss" and (o.pos - s.pos).length() < 650.0:
			target = o
	if target == null:
		return {"move": (w.boss_pos - s.pos).normalized()}
	var to := target.pos - s.pos
	var d := to.length()
	var dir := to / maxf(d, 1.0)
	var keep := 560.0 if target.kind == "boss" else 380.0
	var mv := VMath.right_of(dir)
	if d > keep + 80.0:
		mv = dir
	elif d < keep - 120.0:
		mv = (-dir + VMath.right_of(dir) * 0.6).normalized()
	mv = w.steer_around_rocks(s.pos, s.radius, mv)
	return {"move": mv, "aim": target.pos + (target.vel - s.vel) * (d / 760.0), "fire": d < 720.0,
		"boost": d > keep + 300.0 and s.energy > s.stats.cap * 0.6}
