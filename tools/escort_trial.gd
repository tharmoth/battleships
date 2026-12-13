## Headless check of escort jobs: a bot captain with a mid-game bank escorts a
## freighter, over several seeds.
##   godot --headless --script res://tools/escort_trial.gd -- [seeds=8] [bank=300] [km=3.0]
extends SceneTree


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := int(args[0]) if args.size() > 0 else 8
	var bank := int(args[1]) if args.size() > 1 else 300
	var km := float(args[2]) if args.size() > 2 else 3.0
	var wins := 0
	for sd in range(1, seeds + 1):
		var w := SimWorld.new(sd)
		w.add_player("Bot")
		w.bank = bank
		w.unlocks = Parts.ORDER.duplicate()
		var at := VMath.rotate(Vector2(0, -1), float(sd) * 1.7) * km * 1000.0
		w.contract = {"kind": "escort", "need": 1, "have": 0, "reward": 200, "x": at.x, "y": at.y, "ace": -1}
		var bot := BotPilot.new(0)
		var result := "timeout"
		var ambush := 0
		var hull := 0.0
		for i in 60 * 60 * 4:
			var r := bot.think(w)
			w.step([r[0]], r[1])
			for e in w.events:
				if e.t == "escort_ambush":
					ambush += 1
				elif e.t == "escort_done":
					result = "done"
				elif e.t == "escort_lost":
					result = "lost"
				elif e.t == "died" and result == "timeout":
					result = "bot died"
			var civ := w.get_ship(int(w.escort.get("civ", -1)))
			if civ != null:
				hull = civ.hp_fraction()
			if result != "timeout":
				break
		if result == "done":
			wins += 1
		print("seed %d: %s after %.0f s, %d ambushes, freighter hull %.0f%%, ship %d scrap" % [sd, result, w.tick / 60.0, ambush, hull * 100.0, ShipDesign.cost(w.players[0].design)])
	print("%d / %d escorted" % [wins, seeds])
	quit()
