## The station's job board: one posted job at a time, paid into the bank on docking.
## Stateless helpers over SimWorld (the job itself lives in SimWorld.contract, so it
## saves, loads and hashes with everything else).
class_name SimContracts
extends RefCounted


## Posts the next job. The first two teach the ropes (rocks, then a beacon); after
## that the board mixes raider hunts, mining, survey runs, bounties, escorts and salvage tows.
static func post(world: SimWorld) -> void:
	var n := world.contracts_done
	var srng := SimRng.new(SimRng.hash3(world.seed_value ^ 0xC0DE, n, 11 + world.contract_skips * 7))
	var kinds := ["kills", "rocks", "beacon", "kills"]
	var ace := -1
	for i in SimWorld.ACES.size():
		if not (i in world.aces_dead):
			ace = i
			break
	if n >= 2 and ace >= 0:
		kinds.append("ace")
	if n >= 3:
		kinds.append("escort")
	# Salvage jobs once the captain flies with a manipulator arm (it holds the tow line).
	if n >= 2 and not world.players.is_empty() and ShipDesign.count(world.players[0].design, "arm") > 0:
		kinds.append("tow")
	var kind: String = str(srng.pick(kinds))
	if world.contract_skips == 0 and n < 2:
		kind = "rocks" if n == 0 else "beacon"
	var c := {"kind": kind, "need": 1, "have": 0, "reward": 0, "x": 0.0, "y": 0.0, "ace": -1}
	var grow := float(mini(n, 12))
	match kind:
		"kills":
			c.need = 3 + mini(n / 2, 6)
			c.reward = int(40 + 18 * int(c.need) + 12.0 * grow)
		"rocks":
			c.need = 5 + mini(n, 10)
			c.reward = int(25 + 7 * int(c.need) + 8.0 * grow)
		"beacon":
			var dist := 2300.0 + 380.0 * grow + srng.range_f(0.0, 600.0)
			var at := VMath.rotate(Vector2(0, -1), srng.range_f(0.0, 6.28)) * dist
			c.x = at.x
			c.y = at.y
			c.reward = int(dist / 22.0 + 10.0 * grow)
		"ace":
			c.ace = ace
			c.reward = int(90 + 70.0 * float(SimWorld.ACES[ace].tier))
		"escort":
			var edist := 2200.0 + 300.0 * grow + srng.range_f(0.0, 500.0)
			var eat := VMath.rotate(Vector2(0, -1), srng.range_f(0.0, 6.28)) * edist
			c.x = eat.x
			c.y = eat.y
			c.reward = int(edist / 13.0 + 14.0 * grow)
		"tow":
			c.need = 1 + mini(n / 6, 2)
			c.reward = int(50 + 45 * int(c.need) + 10.0 * grow)
	world.contract = c
	if world.rooms_on:
		SimRooms.place_contract(world)


static func progress(world: SimWorld, k: int) -> void:
	if world.contract.is_empty() or int(world.contract.have) >= int(world.contract.need):
		return
	world.contract.have = mini(int(world.contract.have) + k, int(world.contract.need))
	world.events.append({"t": "contract", "have": world.contract.have, "need": world.contract.need, "done": int(world.contract.have) >= int(world.contract.need)})


static func check_beacon(world: SimWorld) -> void:
	if world.contract.get("kind", "") != "beacon" or int(world.contract.have) >= int(world.contract.need):
		return
	var at := Vector2(float(world.contract.x), float(world.contract.y))
	for i in world.players.size():
		var s := world.player_ship(i)
		if s != null and (s.pos - at).length() < 260.0:
			progress(world, 1)
			return


## Pays a finished job on docking and posts the next one.
static func pay(world: SimWorld, p: int) -> void:
	if world.contract.is_empty() or int(world.contract.have) < int(world.contract.need):
		return
	var reward := payout(world)
	world.bank += reward
	world.contracts_done += 1
	world.events.append({"t": "contract_paid", "player": p, "reward": reward, "kind": world.contract.kind})
	post(world)


## What the posted job pays, with the bounty office's cut.
static func payout(world: SimWorld) -> int:
	var reward := int(world.contract.get("reward", 0))
	return reward * 3 / 2 if "bounty" in world.upgrades else reward


## What turning down the posted job costs.
static func skip_fee(world: SimWorld) -> int:
	return int(world.contract.get("reward", 0)) / 10


## Turns down the posted job for another (only before any progress is made).
static func skip(world: SimWorld, p: int) -> void:
	# Not mid-job: no progress made, and no freighter out with another captain.
	if int(world.contract.get("have", 0)) > 0 or not world.escort.is_empty():
		return
	# The office charges a tenth of the job turned down (whatever the bank can spare),
	# so rerolling for the fattest job isn't free.
	world.bank -= mini(skip_fee(world), maxi(world.bank, 0))
	world.contract_skips += 1
	post(world)
	world.events.append({"t": "contract_new", "player": p})


## Describes a job for the HUD and the shipyard.
static func text(c: Dictionary) -> String:
	if c.is_empty():
		return ""
	match str(c.kind):
		"kills":
			return "Destroy %d raiders" % int(c.need)
		"rocks":
			return "Break %d asteroids" % int(c.need)
		"beacon":
			return "Reach the survey beacon %.1f km out" % (Vector2(float(c.x), float(c.y)).length() / 1000.0)
		"ace":
			return "Claim the bounty on %s" % SimWorld.ACES[int(c.ace)].name
		"escort":
			return "Escort a freighter to its jump point %.1f km out" % (Vector2(float(c.x), float(c.y)).length() / 1000.0)
		"tow":
			return "Tow %d derelict%s home" % [int(c.need), "" if int(c.need) == 1 else "s"]
	return ""
