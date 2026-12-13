extends SceneTree
func _init():
	for budget in [40, 60, 80, 100, 130]:
		var wins := 0
		var hp_left := 0.0
		var secs := 0.0
		for k in 20:
			var w := SimWorld.new(1000 + k)
			w.add_player("Bot")
			var bot := BotPilot.new(0)
			w.step([], [{"type": "launch", "player": 0, "design": []}])
			var me := w.player_ship(0)
			me.pos = Vector2(20000, 20000)
			# Kill sector spawning by marking sectors handled: put ships far away and clear them.
			var r := SimRng.new(k * 7 + budget)
			var d := EnemyDesigner.build(r, budget, 1.0, "raider")
			var e := w._spawn_enemy(d, me.pos + Vector2(0, -600), "raider", 1.0, Vector2i(-99, -99))
			e.home = e.pos
			var done := false
			for i in 60 * 90:
				for o in w.ships.duplicate():
					if o.team == 1 and o != e:
						w._remove_ship(o)
				var out := bot.think(w)
				out[0].erase("boost")
				bot.mode = "hunt"
				w.step([out[0]], [])
				if not e.alive:
					wins += 1; hp_left += w.player_ship(0).hp_fraction(); secs += i / 60.0; done = true; break
				if w.player_ship(0) == null:
					done = true; break
		print("budget %d: win %d/20, avg hp left %.2f, avg time %.1fs" % [budget, wins, hp_left / maxf(wins, 1), secs / maxf(wins, 1)])
	quit()
