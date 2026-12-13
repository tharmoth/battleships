extends SceneTree
func _init():
	var w := SimWorld.new(1)
	w.add_player("Bot")
	w.bank = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 900
	w.unlocks = Parts.ORDER.duplicate()
	var bot := BotPilot.new(0)
	var out := bot.think(w)
	w.step([], out[1])
	var me := w.player_ship(0)
	print("ship value ", me.value(), " parts ", me.cells.size(), " stats ", me.stats)
	me.pos = w.boss_pos + (Vector2.ZERO - w.boss_pos).normalized() * 1800.0
	var dmgsum := {}
	for i in 60 * 240:
		out = bot.think(w)
		bot.mode = "hunt"
		var myid: int = w.players[0].ship_id
		w.step([out[0]], [])
		for e in w.events:
			if (e.t == "hit" or e.t == "shield") and e.ship == w.boss_id:
				dmgsum["TO_BOSS_" + e.t] = dmgsum.get("TO_BOSS_" + e.t, 0.0) + e.get("dmg", 1.0)
			if e.t == "explode" and e.get("team", 1) == 0 and e.has("part"):
				var sz: float = e.size
				var k := "destroyed" if sz >= 1.0 else ("detached" if sz < 0.75 else "killed")
				dmgsum[k] = dmgsum.get(k, 0) + 1
			if e.t == "fire" and e.ship == myid:
				dmgsum["my_shots"] = dmgsum.get("my_shots", 0) + 1
			if e.t == "hit" and e.ship == myid and i > 60 * 5:
				var src := "?"
				for o in w.ships:
					if w.player_ship(0) != null and o.id == w.player_ship(0).last_hit_by: src = o.kind
				dmgsum[src + ":" + e.kind] = dmgsum.get(src + ":" + e.kind, 0.0) + e.dmg
		var boss := w.get_ship(w.boss_id)
		if i % 120 == 0:
			me = w.player_ship(0)
			if me == null:
				var lh := w.get_ship(w.players[0].get("ship_id", -1)); print("dead at ", i / 60, " ", dmgsum); break
			var bs := "none"
			if boss != null:
				bs = "hp %.2f shield %.0f cells %d dist %.0f energy %.0f/%0.f" % [boss.hp_fraction(), boss.shield, boss.cells.size(), (boss.pos - me.pos).length(), boss.energy, boss.stats.cap]
			print("cells %d " % me.cells.size(), "t=%ds me hp %.2f energy %.0f/%.0f | boss %s | enemies %d" % [i / 60, me.hp_fraction(), me.energy, me.stats.cap, bs, w.ships.size() - 1])
		if w.boss_defeated:
			print("BOSS KILLED at ", i / 60, "s"); break
	quit()
