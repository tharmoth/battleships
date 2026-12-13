extends SceneTree
func _init():
	var w := SimWorld.new(1)
	w.add_player("Bot")
	var bot := BotPilot.new(0)
	var dealt := 0.0
	var taken := 0.0
	for i in 60 * 60 * 4:
		var r := bot.think(w)
		var s := w.player_ship(0)
		var myid := s.id if s != null else -5
		w.step([r[0]], r[1])
		for e in w.events:
			if e.t == "hit":
				if e.ship == myid: taken += e.dmg
				elif e.team == 1: dealt += e.dmg
			if e.t == "died":
				var near := []
				for o in w.ships:
					if o.team == 1 and (o.pos - e.pos).length() < 900: near.append("%s(%d)" % [o.kind, o.value()])
				print("t=%.0fs died at %.1fkm tier %.2f dealt %.0f taken %.0f near %s" % [w.tick / 60.0, e.pos.length() / 1000.0, SimWorld.tier_at(e.pos), dealt, taken, near])
				dealt = 0; taken = 0
			if e.t == "kill": print("t=%.0fs kill %s" % [w.tick / 60.0, e.kind])
	quit()
