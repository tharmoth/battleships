## Headless playtest: a bot captain plays the full game loop at top speed.
##   godot --headless --script res://tools/sim_bot.gd -- [minutes=20] [seed=1] [arena] [wing]
## Prints progress every game minute, so balance changes can be checked in seconds.
extends SceneTree


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var minutes := float(args[0]) if args.size() > 0 else 20.0
	var seed_value := int(args[1]) if args.size() > 1 else 1
	var w := SimWorld.new(seed_value)
	w.add_player("Bot")
	if "arena" in args:
		SimArena.setup(w)
	var bot := BotPilot.new(0)
	bot.wingmen = "wing" in args
	var ticks := int(minutes * 60.0 * SimWorld.TICK_RATE)
	var max_dist := 0.0
	var t0 := Time.get_ticks_msec()
	var sorties := 0
	var victory_at := -1.0
	for i in ticks:
		var r := bot.think(w)
		for a in r[1]:
			if a.type == "launch":
				sorties += 1
		w.step([r[0]], r[1])
		var s := w.player_ship(0)
		if s != null:
			max_dist = maxf(max_dist, s.pos.length())
		for e in w.events:
			if e.t == "blueprint":
				print("  [%5.1f min] blueprint %s" % [w.tick / 3600.0, e.part])
			elif e.t == "victory":
				victory_at = w.tick / 3600.0
				print("  [%5.1f min] DREADNOUGHT DESTROYED" % victory_at)
			elif e.t == "died":
				print("  [%5.1f min] died at %.1f km (ship value %d)" % [w.tick / 3600.0, e.pos.length() / 1000.0, ShipDesign.cost(w.players[0].design)])
			elif e.t in ["wave", "wave_clear", "arena_over"]:
				print("  [%5.1f min] %s %d" % [w.tick / 3600.0, e.t, e.wave])
			elif e.t in ["distress", "distress_saved", "distress_lost", "escort_start", "escort_done", "escort_lost", "wing_launch", "wing_lost", "raid", "raid_over", "raid_gone", "perk"]:
				print("  [%5.1f min] %s %s" % [w.tick / 3600.0, e.t, str(e.get("name", e.get("bounty", e.get("id", ""))))])
			elif e.t == "dock":
				print("  [%5.1f min] docked with %d scrap, bank %d" % [w.tick / 3600.0, e.scrap, w.bank])
		if w.tick % 3600 == 0:
			var d: Dictionary = w.players[0].design
			print("min %2d  bank %4d  ship %3d scrap/%2d parts  kills %3d  deaths %2d  max %.1f km  ships %d shots %d pickups %d" % [
				w.tick / 3600, w.bank, ShipDesign.cost(d), d.size(), w.totals.kills, w.totals.deaths,
				max_dist / 1000.0, w.ships.size(), w.shots.size(), w.pickups.size()])
	var ms := Time.get_ticks_msec() - t0
	print("done: %.0f game min in %.1f s (%.1fx real time), %d sorties, unlocks %s" % [minutes, ms / 1000.0, minutes * 60000.0 / ms, sorties, str(w.unlocks)])
	print("final design: ", ShipDesign.to_array(w.players[0].design))
	quit()
