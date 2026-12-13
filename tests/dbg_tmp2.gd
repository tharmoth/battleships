extends SceneTree
func _init():
	var w := SimWorld.new(1)
	w.add_player("Bot")
	var bot := BotPilot.new(0)
	for i in 60 * 60 * 5:
		var r := bot.think(w)
		w.step([r[0]], r[1])
	for k in 3:
		for j in 60:
			var r := bot.think(w)
			w.step([r[0]], r[1])
		var s := w.player_ship(0)
		var r2 := bot.think(w)
		print("state ", w.players[0].state, " mode ", bot.mode, " input ", r2[0], " acts ", r2[1])
		if s != null:
			print("  pos ", s.pos, " vel ", s.vel, " hp ", s.hp_fraction(), " scrap ", s.scrap, " cells ", s.cells.size(), " thrust ", s.thrust, " face ", s.face)
	quit()
