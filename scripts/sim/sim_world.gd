## The whole game world, as pure data. No Nodes, no rendering, no wall clock:
## call step(inputs, actions) sixty times a second and read `events` afterwards.
##
## The same seed and the same inputs always give the same world, on desktop and
## on the web, so a game can be replayed, tested headless or run in lockstep online.
class_name SimWorld
extends RefCounted

const DT := 1.0 / 60.0
const TICK_RATE := 60
const SECTOR := 1800.0
## No enemies spawn this close to the station; its guns cover the area.
const SAFE_RADIUS := 950.0
## Paint colours a captain can pick (ShipArt.PAINTS has this many; a test checks).
const PAINT_COUNT := 9
const DOCK_RADIUS := 260.0
const STATION_GUN_RANGE := 820.0
## Every TIER_DIST units beyond the safe zone the enemies get one tier tougher.
const TIER_DIST := 1700.0
const BOSS_DIST := 9000.0
## How long after a Dreadnought dies before the next one arrives.
const BOSS_RETURN_TIME := 150.0
## Capital-ship plating on the Dreadnought's parts, and how hard its guns hit
## (variables so balance tools can sweep them).
var boss_plating := 1.3
var boss_damage := 0.8
const DESPAWN_DIST := 4200.0
const RESPAWN_TIME := 3.0
## How long a fallen captain's cargo floats before it is gone.
const LOST_CARGO_TIME := 300.0
const SECTOR_RESPAWN := 75.0
const PICKUP_RADIUS := 140.0
## Vacuum: nothing slows anything down. Loose chunks, hulks and a captain's ship keep
## their velocity until something pushes them, so once you match a chunk's drift you
## stay matched, and every stop costs as much reaction mass as the start did. (Bandit
## and station pilots fly on assisted computers: they still feel ShipDesign.DRAG.)
## Scrap gets aboard only through the front face of an intake. It goes in at any
## speed, but past the catch speed the impact dents the intake (by the kinetic
## energy over the safe amount).
const SPACE_DRAG := 0.0
const SCRAP_DRAG := SPACE_DRAG
## A captain's drive, as a share of the rated push (with no drag to fight, the full
## figure would be twitchy), and the hull's safe speed: past it the drive won't push.
const PLAYER_ACCEL := 0.6
const MAX_SPEED := 900.0
## Reaction mass: a unit spent changes the velocity of a mass-1 ship this much (m/s).
## So the Δv left is fuel x EXHAUST / mass: a heavy ship needs tanks, and braking
## costs exactly what speeding up did.
const EXHAUST := 1900.0
## Rocks: hitting one faster than this (m/s, into it) breaks the part that struck it,
## by the kinetic energy over it.
const ROCK_SAFE := 110.0
const ROCK_DAMAGE := 0.0003
## The fastest a light chunk can meet the mouth without harm; heavier ones, slower.
const CATCH_SPEED := 60.0
## Intake damage per unit of kinetic energy (mass x speed squared / 2) past the safe speed.
const IMPACT_DAMAGE := 0.0006
## How far in front of an intake's face it takes things in (px).
const MOUTH_REACH := 20.0
## Half an intake mouth's width, as a share of a cell: the lip flares wider than the cell.
const MOUTH_HALF := 0.8
## A chunk up to this much (m/s) over its safe catch speed only knocks the intake.
const KNOCK_BAND := 35.0
## Off the hull right beside a mouth, scrap barely bounces: it settles by the lip.
const LIP_BOUNCE := 0.05
## Manipulator arms: how far from its cell an arm reaches (px), how fast it swings a
## chunk round to the intake (px/s), and the fastest drift against the ship (m/s) it
## can grab.
const ARM_REACH := 150.0
const ARM_SPEED := 110.0
const ARM_GRAB := 140.0
## Haul drones: how far out they fetch, how fast they bring a chunk in, how hard they push.
const HAUL_RANGE := 450.0
const HAUL_SPEED := 85.0
const HAUL_ACCEL := 140.0
## Mass each scrap carried adds to a captain's ship.
const CARGO_MASS := 0.06
## How lively scrap is off the hull (1 = a perfect bounce).
const SCRAP_BOUNCE := 0.45
## Sideways push from the bridge's own jets, as a share of the main thrust.
const STRAFE_BASE := 0.12
## Out of reaction mass, thrusters still puff this share of their sideways push (cold gas).
const DRY_STRAFE := 0.17
## Raiders get this share of their thrusters' sideways push (theirs sit on top of
## a share of the main engine, a captain's don't).
const AI_STRAFE := 0.67
## How quickly a captain's ship spins up (times its top turn rate, per second), and
## the spin below which it settles by itself with no gyro aboard.
const SPIN_ACCEL := 2.5
const SPIN_SETTLE := 0.35
## Share of a part's cost dropped as scrap when it is shot away, or falls off whole.
const DROP_DESTROYED := 0.12
## Loose scrap comes in lumps: the smallest a loot drop makes (smaller drops are a
## whole lump now and then, the same on average), and the size a big drop splits into.
const SCRAP_LUMP := 6
const SCRAP_PIECE := 24
const DROP_DETACHED := 0.3
## Share of a dead bandit's sound parts that stay on its hulk.
const HULK_KEEP := 0.65
## How long a hulk drifts before it breaks up, in seconds.
const HULK_TIME := 240.0
## The cutting torch: how far it reaches from the hull, how slowly the two ships
## must be moving against each other for it to bite, its energy draw, and how long
## a part takes (a base plus a second per CUT_HP of the part's hit points).
const CUT_RANGE := 100.0
const CUT_MATCH := 40.0
const CUT_DRAIN := 5.0
const CUT_BASE := 2.0
const CUT_HP := 35.0
## Hold space a whole part takes up (a cargo hold holds 30).
const PART_SPACE := 10
## How long a cut part floats before it is lost.
const PART_TTL := 150.0
## Boosting overdrives the engines: more push, but each m/s costs this much more mass.
const BOOST_BURN := 1.5
## Running low: below this share of a full tank, the HUD warns.
const FUEL_LOW := 0.2
## Reaction mass in a broken ice rock, per unit of its radius, and the mass of a unit.
const ICE_PER_R := 1.6
const ICE_MASS := 0.03
## Seconds without being hit before the crew starts patching the hull, and how fast.
const CALM_TIME := 6.0
const SELF_REPAIR := 3.0
## Kills before the near-home grace for a new crew ends.
const GREEN_KILLS := 3
## A destroyed bandit spills this share of its ship's worth as scrap, besides its parts.
const BOUNTY_SHARE := 1.0
## Rock radius per scrap a broken rock gives.
const ROCK_SCRAP_R := 40.0
## Crewed ships that give up once every gun and engine is shot away.
const ABANDONS := ["raider", "hauler", "escort"]
## How far off an enemy the aim point can be and still get aim assist.
const ASSIST_SLACK := 70.0
## A green crew near home takes this share of the damage.
const GREEN_DAMAGE := 0.8
## Without a repair bay the crew's patching stops at this share of each part's hit points.
const SELF_REPAIR_CAP := 0.6

var seed_value: int = 1
var tick: int = 0
var rng := SimRng.new(1)

var ships: Array[SimShip] = []
var ship_by_id: Dictionary = {}
var shots: Array[SimShot] = []
var pickups: Array[SimPickup] = []
var rocks: Array[SimRock] = []
## Bucket -> indexes into rocks, rebuilt whenever rocks change.
var rock_grid: Dictionary = {}
var _rocks_dirty := true
var _rocks_changed := false
var _rock_spawns: Array = []
## Sectors whose rock field was picked clean: "x,y" -> the tick it grows back.
var mined: Dictionary = {}
## How long a cleared field takes to drift back together (game minutes).
const REGROW_MIN := 12.0
var _broken_sectors: Dictionary = {}
const ROCK_CELL := 256.0
const ROCK_MAX_R := 95.0
## Things that happened this tick, for the view, sounds and tests.
var events: Array = []

## One entry per player: {name, state ("docked", "flying", "dead"), ship_id,
## design (Dictionary), respawn (seconds), kills, deaths}.
var players: Array = []
## Scrap banked at the station (shared by everyone on the crew).
var bank: int = 0
## Parts the crew can build.
var unlocks: Array = []
## Parts cut from wrecks and sold to the yard: part id -> how many are in store.
## A part in store can be fitted even before its blueprint is found, and costs nothing.
var stock: Dictionary = {}
var boss_defeated: bool = false
var boss_id: int = -1
var boss_pos := Vector2.ZERO
## Dreadnoughts destroyed so far; each one sends a bigger one, farther out.
var boss_level: int = 0
## The tick the next Dreadnought jumps in (-1: none on the way).
var boss_return: int = -1
## Where each wanted ace keeps its lair (fixed by the seed), and which are dead.
var ace_pos: Array[Vector2] = []
var aces_dead: Array[int] = []
## The station's posted job: {kind: kills|rocks|beacon|ace, need, have, reward, x, y, ace}.
## Done when have >= need; paid into the bank on the next dock.
var contract := {}
var contracts_done: int = 0
var contract_skips: int = 0
## Outposts destroyed for good, by sector (as "x,y" strings so they save as JSON).
var forts_dead: Array = []
## Bandits don't come back: what each sector was first filled with, by "x,y":
## {"g": a green crew's sector, "n": how many slots, "dead": the slots killed or towed
## off}. A sector always rolls the same crew; refilled, it leaves the dead out.
var crews: Dictionary = {}
## Arena mode (see SimArena): waves instead of a campaign.
var arena := false
## Campaign space as bubbles linked by warp gates (SimRooms). Off for the arena and
## for bare test worlds, which keep the open plane.
var rooms_on := false
## What the crew has charted: room key -> 0 seen, 1 scouted, 2 visited, 3 cleared.
var charted: Dictionary = {}
var boss_room := Vector2i(999, 999)
var ace_rooms: Array[Vector2i] = []
## Not saved: gate routes (worked out from the seed), the room each captain was last
## seen in, and the raiders counted in rooms captains are in.
var room_routes: Dictionary = {}
var room_seen: Dictionary = {}
var room_visit: Dictionary = {}
## Parts a daily challenge rule strikes off: raiders never carry their plans.
var banned: Array = []
## The daily challenge's rule, for the yard to show ("" outside one).
var rule_text := ""
var wave: int = 0
var wave_next: int = -1
var lives: int = 0
## A freighter under attack, if one is calling for help (see SimDistress); not saved.
var distress := {}
## The tick the next distress call may come in (-1: not scheduled yet).
var distress_next: int = -1
## A raid on the station in progress (see SimRaid), and when the next may come.
var raid := {}
var raid_next: int = -1
## An escort job's freighter while it is out (see SimEscort; not saved).
var escort := {}
## Set by a launch while an escort job is posted: the next freighter may set out.
var escort_ready := false
## Hull licenses bought at the station: each raises the part limit.
var license: int = 0
const LICENSE_CELLS := [64, 80, 100, 124]
const LICENSE_COST := [0, 300, 650, 1300]
## Station upgrades: one-off purchases that help every sortie after.
var upgrades: Array = []
## Dreadnought prizes the crew has kept, and the three on offer (see SimPerks).
var perks: Array = []
var perk_offer: Array = []
## Prizes earned but not yet picked (a second kill before choosing keeps both).
var perk_credits := 0
const UPGRADES := {
	"scanner": {"name": "Scanner array", "cost": 250, "desc": "Radar reaches 40% farther; derelicts and outposts show from twice as far."},
	"crane": {"name": "Salvage crane", "cost": 300, "desc": "The yard gets 50% more out of every hulk you tow home."},
	"refinery": {"name": "Refinery", "cost": 450, "desc": "Every load of scrap you dock is worth 20% more."},
	"bounty": {"name": "Bounty office", "cost": 700, "desc": "Station jobs pay 50% more."},
	"drydock": {"name": "Drydock", "cost": 900, "desc": "Refits cost 15% less (and removed parts refund 15% less)."},
	"relay": {"name": "Gate relay", "cost": 350, "desc": "Deep launches cost half."},
	"beacon": {"name": "Jump beacon", "cost": 600, "desc": "Once a sortie, in a room you have swept clean, the autopilot (H) jumps you straight home."},
}
const UPGRADE_ORDER := ["scanner", "crane", "relay", "refinery", "beacon", "bounty", "drydock"]


## What captain p pays to fly `to` instead of the ship they own (negative: a refund).
## The starter a captain is handed (new, or after losing a ship) is a loaner: its parts
## can be built on but never sold for scrap.
func refit_price(p: int, to: Dictionary) -> int:
	var pl: Dictionary = players[p]
	var credit := int(pl.get("credit", 0))
	var paid_old := maxi(ShipDesign.cost(pl.design) - credit, 0)
	var paid_new := ShipDesign.cost(to) - mini(credit, ShipDesign.cost(to))
	var diff := paid_new - paid_old
	# Parts taken from the store are already paid for.
	var free := 0
	var use := stock_use(p, to)
	for id in use:
		free += int(Parts.get_def(id).cost) * int(use[id])
	if "drydock" in upgrades:
		return int(float(paid_new) * 0.85) - int(float(paid_old) * 0.85) - int(float(free) * 0.85)
	return diff - free


## Parts a refit to `to` would take from the store: those beyond what captain p's
## ship already has. id -> count.
func stock_use(p: int, to: Dictionary) -> Dictionary:
	if stock.is_empty():
		return {}
	var had := _part_counts(players[p].design)
	var out := {}
	var want := _part_counts(to)
	for id in want:
		var extra := int(want[id]) - int(had.get(id, 0))
		var n := mini(extra, int(stock.get(id, 0)))
		if n > 0:
			out[id] = n
	return out


static func _part_counts(d: Dictionary) -> Dictionary:
	var out := {}
	for c in d:
		out[d[c]] = int(out.get(d[c], 0)) + 1
	return out


## Parts captain p may fit: known blueprints, parts in store, and what the ship
## (or the one they lost) already carries.
func usable_parts(p: int) -> Array:
	var out := unlocks.duplicate()
	for id in stock:
		if int(stock[id]) > 0 and not (id in out):
			out.append(id)
	if p >= 0 and p < players.size():
		for d in [players[p].design, players[p].get("lost", {})]:
			for c in d:
				if not (d[c] in out):
					out.append(d[c])
	return out


## Why captain p can't launch design d, or [] if they can.
func build_errors(p: int, d: Dictionary) -> Array[String]:
	var errs := ShipDesign.errors(d, usable_parts(p), true, max_cells())
	if not errs.is_empty():
		return errs
	# A part with no blueprint: only as many as the old ship had plus what's in store.
	var had := _part_counts(players[p].design)
	var lost := _part_counts(players[p].get("lost", {}))
	var want := _part_counts(d)
	for id in want:
		if id in unlocks:
			continue
		var can := maxi(int(had.get(id, 0)), int(lost.get(id, 0))) + int(stock.get(id, 0))
		if int(want[id]) > can:
			errs.append("Only %d %s on hand (no blueprint yet)." % [can, Parts.display_name(id)])
			break
	return errs


## What rebuilding captain p's lost ship costs now (-1: nothing to buy back).
func buyback_price(p: int) -> int:
	var lost: Dictionary = players[p].get("lost", {})
	if lost.is_empty():
		return -1
	return maxi(refit_price(p, lost), 0)


## What turning one design into another costs (negative: a refund).
func refit_cost(from: Dictionary, to: Dictionary) -> int:
	# Price each design on its own, so the cost doesn't depend on the path taken.
	if "drydock" in upgrades:
		return int(float(ShipDesign.cost(to)) * 0.85) - int(float(ShipDesign.cost(from)) * 0.85)
	return ShipDesign.cost(to) - ShipDesign.cost(from)
var sectors: Dictionary = {}
var next_id: int = 1
var station_cd: float = 0.0
var totals := {"scrap": 0, "kills": 0, "deaths": 0, "blueprints": 0, "best_haul": 0, "deepest": 0, "flight_ticks": 0, "tows": 0, "rams": 0, "wings": 0, "storm_kills": 0, "raids": 0}
var pending_blasts: Array = []
## 0 relaxed, 1 normal, 2 hard: scales the damage captains take and enemy aim.
var difficulty: int = 1
const DIFF_DAMAGE := [0.55, 1.0, 1.35]
const DIFF_AIM := [1.6, 1.0, 0.7]


func _init(world_seed: int = 1) -> void:
	seed_value = world_seed
	rng.reseed(world_seed)
	unlocks = Parts.starting_unlocks()
	var angle := float(SimRng.mix(world_seed ^ 0xB055) % 6283) / 1000.0
	boss_pos = VMath.rotate(Vector2(0, -1), angle) * BOSS_DIST
	for i in ACES.size():
		var a := float(SimRng.hash3(world_seed ^ 0xACE5, i, 3) % 6283) / 1000.0
		var at := VMath.rotate(Vector2(0, -1), a) * (SAFE_RADIUS + TIER_DIST * float(ACES[i].tier))
		# Keep lairs out of the Dreadnought's waters.
		var tries := 0
		while (at - boss_pos).length() < 4300.0 and tries < 6:
			at = VMath.rotate(at, 1.0)
			tries += 1
		ace_pos.append(at)
	SimContracts.post(self)


## Adds a player (docked at the station). Returns their index.
func add_player(player_name: String = "Captain") -> int:
	var design := ShipDesign.starter()
	var mounts := {}
	# A seat that has flown before keeps its last ship (bought from the shared bank).
	var i := players.size()
	if i < seat_designs.size() and seat_designs[i] is Array:
		var d := ShipDesign.from_array(seat_designs[i])
		if not d.is_empty():
			design = d
			mounts = ShipDesign.mounts_from_array(seat_designs[i])
	players.append({
		"name": player_name, "state": "docked", "ship_id": -1,
		"design": design, "mounts": mounts, "respawn": 0.0, "kills": 0, "deaths": 0, "paint": -1,
		# A brand-new seat's starter is a loaner (see refit_price).
		"credit": ShipDesign.cost(design) if ShipDesign.same(design, ShipDesign.starter()) else 0, "lost": {},
	})
	if i < seat_lost.size() and seat_lost[i] is Array:
		players[i]["lost"] = ShipDesign.from_array(seat_lost[i])
	if i < seat_credits.size() and i < seat_designs.size():
		players[i]["credit"] = mini(int(seat_credits[i]), ShipDesign.cost(design))
	return players.size() - 1


## Every seat's last design from the save, including seats not taken this session,
## so a guest's ship isn't lost (or handed out again free) when the host flies solo.
var seat_designs: Array = []
## Every seat's ship lost and not yet bought back, and its loaner credit (as above).
var seat_lost: Array = []
var seat_credits: Array = []


func player_ship(p: int) -> SimShip:
	if p < 0 or p >= players.size():
		return null
	return ship_by_id.get(players[p].ship_id, null)


func get_ship(id: int) -> SimShip:
	return ship_by_id.get(id, null)


## Danger tier at a point: 0 near home, rising with distance.
## How many parts a ship may have under the crew's hull license.
func max_cells() -> int:
	return int(LICENSE_CELLS[license])


static func tier_at(p: Vector2) -> float:
	return maxf(0.0, p.length() - SAFE_RADIUS) / TIER_DIST


## Danger at a point in this world: by room when space is in rooms.
func danger_at(p: Vector2) -> float:
	return SimRooms.tier(p) if rooms_on else tier_at(p)


const DANGER := ["Low", "Guarded", "Moderate", "High", "Severe", "Extreme", "Lethal"]

## Wanted captains, one per band of danger. Each flies a ship twice the local size,
## sharper and tougher, and carries plans for a part you lack plus a fat bounty.
const ACES := [
	{"name": "Rusty Kell", "tier": 1.2, "taunt": "Nice little hull. I'll be wearing it by supper.", "last": "Should've... stayed a hauler..."},
	{"name": "Mags Ortega", "tier": 1.9, "taunt": "You're in my sky, station rat. Pay up in parts.", "last": "Tell my crew... the stash is under the..."},
	{"name": "Hollow Jack", "tier": 2.6, "taunt": "I heard you coming three sectors off. Sloppy.", "last": "Quiet... at last."},
	{"name": "Sister Vane", "tier": 3.3, "taunt": "Kneel, and I'll make it quick.", "last": "The dark keeps what it takes. Even me."},
	{"name": "The Countess", "tier": 4.1, "taunt": "Darling, you brought scrap to a duel.", "last": "How... common."},
	{"name": "Old Iron", "tier": 5.0, "taunt": "Forty years out here. You won't be the one.", "last": "Huh. You were the one."},
]


## What a typical raider at this tier is built from (in scrap).
static func enemy_budget(tier: float) -> float:
	return 25.0 + tier * 35.0 + tier * tier * 6.0


## The deepest danger band a ship of this cost can hold its own in (a pair of locals).
static func fit_tier(cost: int) -> int:
	var t := 0
	while t < DANGER.size() - 1 and enemy_budget(float(t + 1)) * 1.4 <= float(cost):
		t += 1
	return t


# ---------------------------------------------------------------- the step

## inputs: Array indexed by player of Dictionary or null:
##   {thrust, strafe, turn, move (Vector2), face (Vector2), aim (Vector2), fire, boost}
## actions: Array of {type: "launch"|"dock", player, design?}
func step(inputs: Array = [], actions: Array = []) -> void:
	tick += 1
	events.clear()
	for a in actions:
		_apply_action(a)
	for i in players.size():
		_control_player(i, inputs[i] if i < inputs.size() else null)
	SimDrones.step(self)
	var pt := Probe.t()
	# Over a copy: a mine that goes off mid-loop mustn't make the next ship miss its turn.
	for s in ships.duplicate():
		if not s.alive:
			continue
		if s.kind == "drone":
			SimDrones.think(self, s)
		elif s.kind == "wingman":
			SimWingman.think(self, s)
		elif s.kind == "outpost":
			SimOutposts.think(self, s)
			continue
		elif s.kind == "mine":
			_mine_ai(s)
			continue
		elif s.kind == "cache":
			SimScavengers.hold_still(s)
			continue
		elif s.kind == "scavenger":
			SimScavengers.think(self, s)
		elif s.kind == "civilian":
			if SimEscort.is_escort(self, s):
				SimEscort.think(self, s)
			else:
				SimDistress.think(self, s)
		elif s.team == 1 and s.kind != "wreck":
			_ai(s)
		else:
			continue
		if s.face != Vector2.ZERO:
			s.face = steer_around_rocks(s.pos, s.radius, s.face)
	Probe.add("sim.ai", pt)
	pt = Probe.t()
	for s in ships:
		if s.alive:
			_step_ship(s)
	_step_tows()
	if rooms_on:
		SimRooms.step(self)
	_station_guns()
	Probe.add("sim.ships", pt)
	pt = Probe.t()
	_step_shots()
	_process_blasts()
	Probe.add("sim.shots", pt)
	pt = Probe.t()
	_separate_ships()
	_rock_collisions()
	Probe.add("sim.collide", pt)
	pt = Probe.t()
	_step_arms()
	_step_pickups()
	_step_salvage()
	Probe.add("sim.pickups", pt)
	pt = Probe.t()
	_structure()
	_flush_rocks()
	_respawns()
	Probe.add("sim.structure", pt)
	if tick % 30 == 1:
		pt = Probe.t()
		_manage_sectors()
		Probe.add("sim.sectors", pt)
		if rooms_on:
			SimRooms.tick30(self)
		if arena:
			SimArena.step(self)
		else:
			SimContracts.check_beacon(self)
			_boss_phases()
			SimDistress.step(self)
			SimEscort.step(self)
			SimWingman.step(self)
			SimRaid.step(self)
		var flying := false
		for pl in players:
			var ps := get_ship(pl.ship_id) if pl.ship_id >= 0 else null
			if ps != null:
				flying = true
				totals.deepest = maxi(int(totals.deepest), int(ps.pos.length()))
		if flying:
			totals.flight_ticks += 30
	if tick % 600 == 301 and not arena:
		_cargo_hunters()


func _apply_action(a: Dictionary) -> void:
	var p: int = a.get("player", 0)
	if p < 0 or p >= players.size():
		return
	var pl: Dictionary = players[p]
	match a.get("type", ""):
		"launch":
			if pl.state != "docked":
				return
			if arena and lives <= 0:
				events.append({"t": "launch_failed", "player": p, "reason": "The run is over."})
				return
			var d := ShipDesign.from_array(a.get("design", []))
			var mounts := ShipDesign.mounts_from_array(a.get("design", []))
			if d.is_empty():
				d = pl.design
				mounts = pl.get("mounts", {})
			var errs := build_errors(p, d)
			if not errs.is_empty():
				events.append({"t": "launch_failed", "player": p, "reason": errs[0]})
				return
			var diff := refit_price(p, d)
			# Deep launch: a boost out to a room already charted, for a fee by depth.
			var dest := SimRooms.HOME
			if rooms_on and str(a.get("room", "")) != "":
				dest = SimRooms.from_key(str(a.room))
				if not SimRooms.exists(dest) or SimRooms.charted(self, dest) < 2:
					events.append({"t": "launch_failed", "player": p, "reason": "Nobody has charted that room yet."})
					return
			var fee := SimRooms.deep_fee(self, dest)
			if diff + fee > bank:
				events.append({"t": "launch_failed", "player": p, "reason": "Not enough scrap (%d more needed)." % (diff + fee - bank)})
				return
			bank -= fee
			bank -= diff
			var use := stock_use(p, d)
			for id in use:
				stock[id] = int(stock[id]) - int(use[id])
				if int(stock[id]) <= 0:
					stock.erase(id)
			pl["credit"] = mini(int(pl.get("credit", 0)), ShipDesign.cost(d))
			if not pl.get("lost", {}).is_empty() and ShipDesign.cost(d) >= ShipDesign.cost(pl.lost) and ShipDesign.same(d, pl.lost):
				pl["lost"] = {}
			pl.design = d
			pl["mounts"] = ShipDesign.clean_mounts(d, mounts)
			var s := _spawn_ship(d, Vector2(float(p) * 70.0 - float(players.size() - 1) * 35.0, -40.0), Vector2(0, -1), 0, "player", pl.mounts)
			s.owner = p
			s.name = pl.name
			s.vel = Vector2(0, -60)
			pl.ship_id = s.id
			pl.state = "flying"
			pl["jumped"] = false
			if dest != SimRooms.HOME:
				# Out of the launch tube and through the gates on the station's dime:
				# it comes out at the room's gate toward home, at rest.
				var back := SimRooms.next_hop(self, dest, SimRooms.HOME)
				s.pos = SimRooms.arrival(back, dest)
				s.vel = Vector2.ZERO
				s.f = Vector2(dest - back)
				s.gate_until = tick + int(SimRooms.GATE_COOLDOWN * TICK_RATE)
			events.append({"t": "launch", "player": p, "ship": s.id, "spent": diff + fee, "room": SimRooms.key(dest)})
			escort_ready = SimEscort.job_active(self) and escort.is_empty()
			SimWingman.on_launch(self, p, s)
		"hire_wingman":
			SimWingman.hire(self, p)
		"jump_home":
			if SimRooms.can_jump_home(self, p):
				SimRooms.jump_home(self, player_ship(p))
		"pick_perk":
			SimPerks.pick(self, str(a.get("id", "")))
		"eject":
			# Abandon ship: the escape pod flies home, the wreck stays behind.
			var s := player_ship(p)
			if s != null and pl.state == "flying":
				var b = s.bridge_cell()
				if b != null:
					_destroy_cell(s, b, -1)
		"ping":
			# A marker for every captain (co-op): no effect on the world itself.
			if pl.state == "flying":
				events.append({"t": "ping", "player": p, "pos": Vector2(int(a.get("x", 0)), int(a.get("y", 0)))})
		"buy_upgrade":
			var uid := str(a.get("id", ""))
			if pl.state == "docked" and not arena and UPGRADES.has(uid) and not (uid in upgrades) and bank >= int(UPGRADES[uid].cost):
				bank -= int(UPGRADES[uid].cost)
				upgrades.append(uid)
				events.append({"t": "upgrade", "player": p, "id": uid})
		"buy_license":
			if pl.state == "docked" and license < LICENSE_CELLS.size() - 1 and bank >= int(LICENSE_COST[license + 1]):
				license += 1
				bank -= int(LICENSE_COST[license])
				events.append({"t": "license", "player": p, "cells": max_cells()})
		"cut_tow":
			var ct := player_ship(p)
			if ct != null and ct.tow >= 0:
				ct.tow_ignore = ct.tow
				ct.tow = -1
				events.append({"t": "tow_cut", "player": p})
		"paint":
			# Cosmetic: which colour this captain's ships are painted.
			pl.paint = clampi(int(a.get("paint", -1)), -1, PAINT_COUNT - 1)
		"skip_contract":
			if pl.state == "docked" and not arena:
				SimContracts.skip(self, p)
		"leave":
			# A captain who dropped out of an online game: their ship and hold go home
			# with them, so nothing is left drifting or keeping sectors awake.
			var s := player_ship(p)
			if s != null:
				s.tow = -1
				_remove_ship(s)
			pl.ship_id = -1
			# A merc hired but never flown goes back on the board, fee refunded.
			if int(pl.get("wing", 0)) > 0:
				bank += SimWingman.fee_for(int(pl.wing))
				pl["wing"] = 0
			if pl.state != "docked":
				pl.state = "docked"
				events.append({"t": "captain_left", "player": p})
		"dock":
			var s := player_ship(p)
			if s == null or pl.state != "flying":
				return
			if s.pos.length() > DOCK_RADIUS:
				return
			# Arena: no free repairs mid-wave. The clamps open when the wave is cleared.
			if arena and SimArena.left(self) > 0:
				events.append({"t": "dock_refused", "player": p})
				return
			_salvage_tow(p, s)
			var parts: Array = s.salvage.duplicate()
			for id in parts:
				stock[id] = int(stock.get(id, 0)) + 1
			totals.parts = int(totals.get("parts", 0)) + parts.size()
			s.salvage.clear()
			var refined := s.scrap * 20 / 100 if "refinery" in upgrades else 0
			bank += s.scrap + refined
			var best: bool = s.scrap > int(totals.best_haul) and int(totals.best_haul) > 0
			totals.best_haul = maxi(int(totals.best_haul), s.scrap)
			events.append({"t": "dock", "player": p, "scrap": s.scrap, "best": best, "refined": refined, "parts": parts})
			SimContracts.pay(self, p)
			s.scrap = 0
			_remove_ship(s)
			pl.ship_id = -1
			pl.state = "docked"


func _control_player(p: int, inp) -> void:
	var s := player_ship(p)
	if s == null:
		return
	s.clear_controls()
	if inp == null or not (inp is Dictionary):
		return
	var mv: Vector2 = inp.get("move", Vector2.ZERO)
	s.strafe = clampf(float(inp.get("strafe", 0.0)), -1.0, 1.0)
	s.fwd = clampf(float(inp.get("fwd", 0.0)), -1.0, 1.0)
	if mv.length_squared() > 0.01:
		# Twin-stick: the stick asks for a velocity (its direction, cruise speed at full
		# push). The ship burns toward the difference, so it also kills any sideways
		# drift, flipping round to brake when it must. Let go and it coasts.
		var top := maxf(float(s.stats.get("top_speed", 200.0)), 50.0)
		var err := mv.limit_length(1.0) * top - s.vel
		var want := mv.normalized()
		if err.length() > top * 0.3:
			want = err.normalized()
			s.face = want
			var dot := s.f.dot(want)
			s.thrust = clampf((dot - 0.2) / 0.6, 0.0, 1.0) * clampf(err.length() / (top * 0.1), 0.0, 1.0)
		else:
			# Nearly there: keep the bow where the stick points and trim on the
			# main engine and the reverse rather than swinging round.
			s.face = want
			s.thrust = clampf(err.dot(s.f) / (top * 0.1), -0.5, 1.0)
		if not inp.has("strafe"):
			# Thrusters trim what drift is left across the bow.
			s.strafe = clampf(err.dot(VMath.right_of(s.f)) / (top * 0.15), -1.0, 1.0) * 0.6
	else:
		s.thrust = clampf(float(inp.get("thrust", 0.0)), -1.0, 1.0)
		s.turn = clampf(float(inp.get("turn", 0.0)), -1.0, 1.0)
		# The flight computer points the ship one way while pushing it another.
		var face = inp.get("face", null)
		if face is Vector2 and (face as Vector2).length_squared() > 0.0001:
			s.face = (face as Vector2).normalized()
	s.aim = inp.get("aim", s.pos + s.f * 300.0)
	s.fire = bool(inp.get("fire", false))
	# Fire assist: holding fire with no hand on the helm swings the main battery onto
	# the aim (fixed guns only bear one way).
	if s.fire and s.face == Vector2.ZERO and absf(s.turn) < 0.1 and mv.length_squared() <= 0.01:
		var to: Vector2 = s.aim - s.pos
		if to.length() > s.radius:
			s.face = gun_face(s, to.normalized())
	s.boost = bool(inp.get("boost", false))
	s.cutting = bool(inp.get("salvage", false))
	# Missiles lock onto the enemy nearest the cursor.
	if tick % 6 == 0 or get_ship(s.target_id) == null:
		s.target_id = _nearest_enemy_to(s.aim, 1, 420.0)


## In the fight: keep the main battery on the target and slide round it on the
## jets, the main engine holding the range (fixed guns only bear one way).
static func fight_stance(s: SimShip, tgt: SimShip, dir: Vector2, dist: float, pref: float, orbit: float) -> void:
	s.face = gun_face(s, dir)
	var m := ShipDesign.mount_dir(s.f, s.main_mount)
	var rel := s.vel - tgt.vel
	var want := VMath.right_of(dir) * orbit * 190.0 + dir * clampf(dist - pref, -150.0, 150.0) * 0.8
	var err := want - rel
	s.thrust = clampf(err.dot(s.f) / 60.0, -0.5, 1.0) if m.dot(dir) > 0.7 or s.main_mount != 0 else 0.2
	s.strafe = clampf(err.dot(VMath.right_of(s.f)) / 40.0, -1.0, 1.0)


## The heading that brings a ship's main battery to bear along `dir`.
static func gun_face(s: SimShip, dir: Vector2) -> Vector2:
	return ShipDesign.mount_dir(dir, -s.main_mount)


func _nearest_enemy_to(p: Vector2, team: int, max_dist: float) -> int:
	var best := -1
	var bd := max_dist * max_dist
	for o in ships:
		if o.alive and o.team == team and o.kind != "wreck" and o.kind != "mine":
			var d := (o.pos - p).length_squared()
			if d < bd:
				bd = d
				best = o.id
	return best


# ---------------------------------------------------------------- ships

func _spawn_ship(design: Dictionary, at: Vector2, heading: Vector2, team: int, kind: String, mounts := {}) -> SimShip:
	var s := SimShip.new()
	s.id = next_id
	next_id += 1
	s.team = team
	s.kind = kind
	s.setup(design, at, heading, mounts)
	s.home = at
	s.aim = at + heading * 300.0
	ships.append(s)
	ship_by_id[s.id] = s
	return s


func _remove_ship(s: SimShip) -> void:
	s.alive = false
	ships.erase(s)
	ship_by_id.erase(s.id)


func _step_ship(s: SimShip) -> void:
	if s.kind == "wreck":
		# Dead hulks just drift and turn; nothing aboard works.
		if s.ai.get("hulk", false) and tick >= int(s.ai.get("until", 0)) and towed_by(s.id) < 0:
			for c in s.cells:
				events.append({"t": "explode", "pos": s.cell_world(c), "size": 0.6, "team": 1, "part": s.cells[c].id,
					"debris": true, "vel": s.vel, "f": s.f, "kind": "wreck", "owner": -1, "faction": s.faction})
			_remove_ship(s)
			return
		s.f = VMath.rotate_small(s.f, float(s.ai.get("spin", 0.1)) * DT).normalized()
		s.vel -= s.vel * SPACE_DRAG * DT
		s.pos += s.vel * DT
		return
	var st := s.stats
	var gen: float = st.gen
	var storm := storm_at_pos(s.pos)
	if storm:
		gen *= STORM_GEN
	if not perks.is_empty() and s.kind == "player" and "reactors" in perks:
		gen *= SimPerks.GEN
	s.energy = minf(float(st.cap), s.energy + gen * DT)
	# Shields recharge after a short pause, paid for with energy.
	var smax: float = st.shield
	if smax > 0.0:
		if storm:
			s.shield = maxf(0.0, s.shield - smax * STORM_SHIELD_DRAIN * DT)
		elif s.shield_wait > 0.0:
			s.shield_wait -= DT
		elif s.shield < smax and s.energy > 2.0:
			var add := minf(smax * 0.18 * DT, smax - s.shield)
			s.shield += add
			s.energy -= add * 0.6
	# Repair bays mend the most damaged part, a little at a time. Out of combat the
	# crew patches the hull too (but only enough to limp home, not to rebuild).
	s.calm += DT
	var rep: float = st.repair
	if s.calm > CALM_TIME:
		rep += SELF_REPAIR
	if rep > 0.0 and tick % 15 == 0 and s.energy > 4.0:
		var worst = null
		var wr := 1.0
		for c in s.cells:
			var cell: Dictionary = s.cells[c]
			var r: float = cell.hp / cell.max
			if r < wr:
				wr = r
				worst = c
		var cap := 1.0 if st.repair > 0.0 else SELF_REPAIR_CAP
		if worst != null and wr < cap:
			var cell: Dictionary = s.cells[worst]
			cell.hp = minf(cell.max * cap, cell.hp + rep * 0.25)
			s.energy -= rep * 0.25 * 0.5
	# A hold full of scrap is heavy: slower to push and to turn.
	var mass: float = maxf(float(st.mass), 0.5)
	if s.kind == "player":
		mass += float(s.scrap) * CARGO_MASS
	# Turning: only thrusters turn a ship (the view puffs them as they fire).
	var before := s.f
	if s.kind == "player":
		var rate := ShipDesign.turn_rate(float(st.torque), mass)
		var sp0 := s.spin
		_spin_player(s, rate)
		s.rcs_turn = clampf((s.spin - sp0) / maxf(rate * SPIN_ACCEL * DT, 0.0001), -1.0, 1.0) if rate > 0.0 else 0.0
	else:
		# Raiders always manage a slow turn, thrusters or not (hand-built hulls carry none).
		var rate := maxf(s.turn_rate(), ShipDesign.TURN_MIN)
		if s.face != Vector2.ZERO:
			s.f = VMath.turn_toward(s.f, s.face.normalized(), rate * DT)
		elif s.turn != 0.0:
			s.f = VMath.rotate_small(s.f, s.turn * rate * DT).normalized()
	s.turning = VMath.side(before, s.f) / DT
	if s.kind != "player":
		s.rcs_turn = clampf(s.turning / maxf(s.turn_rate(), 0.5), -1.0, 1.0) if absf(s.turning) > 0.05 else 0.0
		s.rcs = Vector2(s.strafe, minf(s.thrust, 0.0) * 2.0)
	if s.kind == "player":
		_drive_captain(s, st, mass)
		s.pos += s.vel * DT
		_ship_weapons(s)
		return
	# Thrust.
	var t := clampf(s.thrust, -0.5, 1.0)
	var mult := 1.0
	var power := absf(t) + absf(s.strafe) * 0.5
	if s.boost and t > 0.0:
		mult = 1.8
	var drain: float = float(st.engine_drain) * power * (3.0 if mult > 1.0 else 1.0) * DT
	if drain > 0.0:
		if s.energy >= drain:
			s.energy -= drain
		else:
			mult *= 0.35
			s.energy = 0.0
	s.burning = power > 0.05
	# Raiders don't count fuel: every engine pushes.
	var main := float(st.get("thrust_all", st.thrust))
	var acc := _push(s, t, main, mult, mass)
	s.vel += acc * DT
	s.vel -= s.vel * ShipDesign.DRAG * DT
	s.pos += s.vel * DT
	_ship_weapons(s)


## A captain's drive. The main engines (only those a tank feeds) push along the bow,
## forward only: `thrust`. The thrusters push any way across the hull: `fwd` along
## the bow, `strafe` across it (a negative `thrust`, the flight computer's reverse,
## is the thrusters backing off: -0.5 is all they have). In vacuum: no drag. Both
## burn reaction mass for every m/s they add or take away; dry, only cold gas is left
## (the bridge's jets and a puff from the thrusters, any way, free and weak).
## Turning never costs fuel.
func _drive_captain(s: SimShip, st: Dictionary, mass: float) -> void:
	var t := clampf(s.thrust, -0.5, 1.0)
	var main_t := maxf(t, 0.0)
	var fwd := clampf(s.fwd + minf(t, 0.0) * 2.0, -1.0, 1.0)
	var side := s.strafe
	var boosting := s.boost and main_t > 0.0
	var k := 1.0
	var power := main_t + (absf(fwd) + absf(side)) * 0.5
	var drain: float = float(st.engine_drain) * power * (3.0 if boosting else 1.0) * DT
	if drain > 0.0:
		if s.energy >= drain:
			s.energy -= drain
		else:
			k = 0.35
			s.energy = 0.0
	if not perks.is_empty() and "thrusters" in perks:
		k *= SimPerks.THRUST
	var main_f := (float(st.thrust) - float(st.get("dry_thrust", 0.0))) * PLAYER_ACCEL
	var rcs_f := float(st.get("strafe", 0.0)) * PLAYER_ACCEL
	var paid := float(st.get("burn", 0.0)) > 0.0 and s.fuel > 0.0
	var right := VMath.right_of(s.f)
	var acc := Vector2.ZERO
	var cost := mass / EXHAUST * (BOOST_BURN if boosting else 1.0)
	if paid:
		acc = (s.f * main_t * main_f * (1.8 if boosting else 1.0) + (s.f * fwd + right * side) * rcs_f) * k * s.drive / mass
		if s.fuel < acc.length() * DT * cost:
			s.fuel = 0.0
			paid = false
	if not paid:
		# Dry: W pushes on cold gas too.
		fwd = clampf(fwd + main_t, -1.0, 1.0)
		main_t = 0.0
		rcs_f = rcs_f * DRY_STRAFE + float(st.get("dry_thrust", 0.0)) * PLAYER_ACCEL * 0.5
		acc = (s.f * fwd + right * side) * rcs_f * minf(k, 1.0) * s.drive / mass
	s.burning = main_t > 0.05 and paid
	s.rcs = Vector2(side, fwd) if rcs_f > 0.0 else Vector2.ZERO
	var v0 := s.vel
	s.vel += acc * DT
	var sp := s.vel.length()
	if sp > MAX_SPEED and sp > v0.length():
		s.vel *= maxf(MAX_SPEED, v0.length()) / sp
	if paid:
		s.fuel = maxf(0.0, s.fuel - (s.vel - v0).length() * cost)


## A raider's drive this tick (acceleration): main engines along the heading (half
## power in reverse), manoeuvring jets sideways.
func _push(s: SimShip, t: float, main: float, mult: float, mass: float) -> Vector2:
	var side_force := main * STRAFE_BASE + float(s.stats.get("strafe", 0.0)) * AI_STRAFE
	return (s.f * t * main + VMath.right_of(s.f) * s.strafe * side_force) * mult * s.drive / mass


## The pace (m/s) the fuel warning reckons a captain flies home at.
const FUEL_HOME_PACE := 250.0


## Roughly the Δv it takes to get home from here: kill the drift, then cross each
## room on the way at a sensible pace (a gate takes the extra speed off for free)
## and stop at the station.
func dv_home(s: SimShip) -> float:
	var hops := 0
	if rooms_on:
		hops = maxi(SimRooms.hops(self, SimRooms.room_of(s.pos), SimRooms.HOME), 0)
	return s.vel.length() + FUEL_HOME_PACE * float(hops + 2)


## How the reaction mass stands: 0 fine, 1 low (time to turn back), 2 bingo (less
## than it takes to get home), 3 dry. Ships whose engines burn nothing read 0.
func fuel_state(s: SimShip) -> int:
	var cap := float(s.stats.get("fuel", 0.0))
	if cap <= 0.0 or float(s.stats.get("burn", 0.0)) <= 0.0:
		return 0
	if s.fuel <= 0.0:
		return 3
	var left := dv_left(s)
	var need := dv_home(s)
	if left < need + 100.0:
		return 2
	if left < need * 1.6 or s.fuel < cap * FUEL_LOW:
		return 1
	return 0


## Reaction mass left as velocity change (m/s) at the ship's current mass.
static func dv_left(s: SimShip) -> float:
	var mass := maxf(float(s.stats.get("mass", 1.0)), 0.5)
	if s.kind == "player":
		mass += float(s.scrap) * CARGO_MASS
	return s.fuel * EXHAUST / mass


## A captain's ship turns with momentum. Turning spins it up; let go and it keeps
## spinning, unless a gyro holds it steady (or it is barely turning, and settles).
## Pointing at something (stick, touch, autopilot) flies the turn and catches it.
func _spin_player(s: SimShip, rate: float) -> void:
	var accel := rate * SPIN_ACCEL
	var gyros := ShipDesign.count(s.design(), "gyro")
	if s.face != Vector2.ZERO:
		var want := s.face.normalized()
		var err := VMath.angle_to(s.f, want)
		# The fastest spin that can still be stopped in time.
		var stop := sqrt(2.0 * accel * absf(err)) * signf(err)
		s.spin = move_toward(s.spin, clampf(stop, -rate, rate), accel * DT)
		if absf(err) < 0.02 and absf(s.spin) < 0.3:
			s.spin = 0.0
			s.f = want
	elif s.turn != 0.0:
		s.spin = clampf(s.spin + s.turn * accel * DT, -rate, rate)
	elif gyros > 0:
		s.spin = move_toward(s.spin, 0.0, accel * (1.0 + 0.5 * float(gyros)) * DT)
	elif absf(s.spin) < SPIN_SETTLE:
		s.spin = move_toward(s.spin, 0.0, SPIN_SETTLE * 3.0 * DT)
	s.spin = clampf(s.spin, -rate, rate)
	s.f = VMath.rotate_small(s.f, s.spin * DT).normalized()


func _ship_weapons(s: SimShip) -> void:
	var target := get_ship(s.target_id)
	if target != null and not target.alive:
		target = null
	# Aim assist: with the cursor on (or near) an enemy, a captain's guns lead it the way
	# enemy gunners lead you. Missiles home anyway; lasers hit at once.
	var assist: SimShip = _assist_target(s) if s.kind == "player" else null
	var keys := s.cells.keys()
	for c in keys:
		if not s.cells.has(c):
			continue
		var cell: Dictionary = s.cells[c]
		var w := s.weapon(c)
		if w.is_empty():
			continue
		cell.cd = maxf(0.0, float(cell.cd) - DT)
		var wp := s.cell_world(c)
		var rng_w: float = w.get("range", 500.0)
		var speed: float = w.get("speed", 0.0)
		if w.has("accel"):
			# A rocket still burning up to speed: lead it by its average pace.
			speed *= 0.75
		var desired: Vector2
		var want_fire := false
		if w.get("auto", false):
			var aim_at = _pdc_target(s, wp, rng_w)
			if aim_at == null:
				continue
			desired = (aim_at - wp).normalized()
			want_fire = true
		elif s.team == 0 and s.kind == "player":
			desired = (s.aim - wp)
			if assist != null and speed > 0.0 and w.kind != "missile":
				desired = VMath.lead(wp, assist.pos, assist.vel - s.vel, speed) - wp
			if desired.length_squared() < 1.0:
				desired = s.f
			desired = desired.normalized()
			want_fire = s.fire
		else:
			if target == null:
				continue
			var at := target.pos
			if speed > 0.0 and w.kind != "missile":
				# Raider gunners lead you as if their own drift only counted half: a rough
				# crew, easiest to dodge while they're moving fast themselves.
				at = VMath.lead(wp, target.pos, target.vel - s.vel * 0.5, speed)
			var err: float = maxf(0.02, 0.2 - s.tier * 0.04) * (DIFF_AIM[clampi(difficulty, 0, 2)] if s.team == 1 else 1.0)
			desired = VMath.rotate_small((at - wp).normalized(), err * (rng.rand_float() - 0.5) * 2.0)
			want_fire = s.fire and (target.pos - wp).length() < rng_w + target.radius
		# A fixed mount swings only so far either side of the way it faces: a target
		# outside the arc it can't hit (outposts and escort drones turn all round).
		var arc := deg_to_rad(float(w.get("arc", 180.0)))
		if arc < PI and s.kind != "outpost" and s.kind != "drone":
			var mount := s.mount_dir(c)
			var off := mount.angle_to(desired)
			if absf(off) > arc:
				want_fire = false
				desired = VMath.rotate(mount, signf(off) * arc)
			var now_off := mount.angle_to(cell.aim)
			if absf(now_off) > arc:
				cell.aim = VMath.rotate(mount, signf(now_off) * arc)
		var turn_step: float = float(w.get("turn", 4.0)) * (1.0 + float(s.stats.get("track", 0.0))) * DT
		var aim_now: Vector2 = cell.aim
		cell.aim = VMath.turn_toward(aim_now, desired, turn_step)
		if not want_fire or cell.cd > 0.0:
			continue
		var energy_cost: float = w.get("energy", 0.0)
		if s.energy < energy_cost:
			continue
		var aimed: Vector2 = cell.aim
		if aimed.dot(desired) < 0.96:
			continue
		s.energy -= energy_cost
		cell.cd = float(w.cooldown)
		_fire(s, wp, aimed, w, target)


## What a point-defence turret should shoot at: the nearest enemy missile, else the nearest enemy ship.
func _pdc_target(s: SimShip, wp: Vector2, rng_w: float) -> Variant:
	var best = null
	var bd := rng_w * rng_w
	for m in shots:
		if m.alive and (m.kind == "missile" or m.kind == "rocket") and m.team != s.team:
			var d := (m.pos - wp).length_squared()
			if d < bd:
				bd = d
				best = m.pos + m.vel * ((m.pos - wp).length() / 1600.0)
	if best != null:
		return best
	bd = rng_w * rng_w
	for o in ships:
		# Derelicts aren't threats: point defence leaves them (and a hulk in tow) alone.
		if o.alive and o.team != s.team and o.kind != "wreck":
			var d := (o.pos - wp).length_squared()
			if d < bd + o.radius * o.radius:
				bd = d
				best = o.pos
	return best


func _fire(s: SimShip, wp: Vector2, dir: Vector2, w: Dictionary, target: SimShip) -> void:
	var kind: String = w.kind
	if kind == "laser":
		_laser(s, wp, dir, w)
		return
	var pellets: int = w.get("pellets", 1)
	var spread: float = w.get("spread", 0.0)
	var speed: float = w.speed
	# Fire control is fitted to the gun: the shell carries it even if the ship docks or dies.
	var gun := _gunnery(s)
	for i in pellets:
		var sh := SimShot.new()
		sh.id = next_id
		next_id += 1
		sh.team = s.team
		sh.owner_id = s.id
		sh.kind = kind
		sh.pos = wp + dir * 10.0
		var d := VMath.rotate_small(dir, spread * (rng.rand_float() - 0.5) * 2.0)
		sh.speed = speed * (1.0 + (rng.rand_float() - 0.5) * (0.15 if pellets > 1 else 0.0))
		sh.ttl = float(w.ttl)
		sh.damage = float(w.damage)
		sh.base_damage = sh.damage
		sh.falloff = float(w.get("falloff", 0.0))
		sh.drift = float(w.get("drift", 0.0)) * (rng.rand_float() - 0.5) * 2.0
		sh.carry = s.vel
		# Raider rockets track more lazily than a captain's.
		sh.homing = float(w.get("homing", 0.0)) * (0.6 if s.team == 1 else 1.0)
		if sh.homing > 0.0:
			sh.target_id = target.id if target != null else s.target_id
		sh.gunnery = gun
		sh.splash = float(w.get("splash", 0.0))
		sh.pierce = int(w.get("pierce", 0))
		sh.accel = float(w.get("accel", 0.0))
		if kind == "missile":
			sh.vel = d * speed * 0.45 + s.vel
			sh.target_id = target.id if target != null else s.target_id
		elif sh.accel > 0.0:
			# Kicked clear of the ship, then the motor lights.
			sh.vel = d * sh.speed * float(w.get("launch", 1.0)) + s.vel
		else:
			sh.vel = d * sh.speed + s.vel
		shots.append(sh)
	var recoil := float(w.get("recoil", 0.0))
	if recoil > 0.0:
		# A heavy slug shoves the ship that fires it.
		s.vel -= dir * recoil / maxf(1.0, ship_mass(s))
	if kind != "pdc":
		events.append({"t": "fire", "kind": kind, "pos": wp, "dir": dir, "team": s.team, "ship": s.id})


## The Fire control prize, for a captain's own guns.
func _gunnery(s: SimShip) -> float:
	return SimPerks.GUNNERY if s.kind == "player" and not perks.is_empty() and "gunnery" in perks else 1.0


func _laser(s: SimShip, from: Vector2, dir: Vector2, w: Dictionary) -> void:
	var length: float = w.range
	var hit_ship: SimShip = null
	var hit_cell := Vector2i.ZERO
	var hit_t := length
	for o in ships:
		if not o.alive or o.team == s.team:
			continue
		# Does the beam pass near this ship at all?
		var rel := o.pos - from
		var along := rel.dot(dir)
		if along < -o.radius or along > length + o.radius:
			continue
		var perp := absf(VMath.side(dir, rel))
		if perp > o.radius:
			continue
		var t0 := maxf(0.0, along - o.radius)
		var t1 := minf(length, along + o.radius)
		var t := t0
		while t <= t1 and t < hit_t:
			var c := o.cell_at(from + dir * t)
			if o.cells.has(c):
				hit_t = t
				hit_ship = o
				hit_cell = c
				break
			t += Parts.CELL * 0.4
	var rock_hit: SimRock = null
	for rk in rocks:
		if not rk.alive:
			continue
		var rel2 := rk.pos - from
		var along2 := rel2.dot(dir)
		if along2 < 0.0 or along2 - rk.radius > hit_t:
			continue
		var perp2 := VMath.side(dir, rel2)
		if absf(perp2) >= rk.radius:
			continue
		var t_in := along2 - sqrt(rk.radius * rk.radius - perp2 * perp2)
		if t_in < hit_t:
			hit_t = maxf(t_in, 0.0)
			rock_hit = rk
	if rock_hit != null:
		hit_ship = null
	var end := from + dir * hit_t
	if rock_hit != null:
		_damage_rock(rock_hit, float(w.damage), end, s.id)
	events.append({"t": "laser", "from": from, "to": end, "team": s.team, "ship": s.id})
	if hit_ship != null:
		_damage_cell(hit_ship, hit_cell, float(w.damage) * _gunnery(s), "laser", s.id, end)


# ---------------------------------------------------------------- towing

const TOW_SLACK := 60.0
const TOW_REACH := 70.0
## Docking with a derelict in tow pays this share of its parts' value (less damage).
const TOW_VALUE := 0.7


## Captains with a manipulator arm can tow derelicts home: fly close and the line latches.
## A taut line drags the hulk along, and its mass drags on the tug.
func _step_tows() -> void:
	for i in players.size():
		var s := player_ship(i)
		if s == null:
			continue
		if s.tow >= 0:
			var w := get_ship(s.tow)
			if w == null or not w.alive:
				s.tow = -1
				continue
			var d := w.pos - s.pos
			var dist := d.length()
			var rope := s.radius + w.radius + TOW_SLACK
			if dist > rope:
				var n := d / dist
				var ms: float = maxf(1.0, float(s.stats.mass))
				var mw: float = maxf(1.0, float(w.stats.mass))
				var excess := dist - rope
				w.pos -= n * excess * ms / (ms + mw)
				s.pos += n * excess * mw / (ms + mw)
				var rel := (w.vel - s.vel).dot(n)
				if rel > 0.0:
					var imp := rel / (1.0 / ms + 1.0 / mw)
					w.vel -= n * imp / mw
					s.vel += n * imp / ms
			continue
		if float(s.stats.get("magnet", 0.0)) <= 0.0:
			continue
		if s.tow_ignore >= 0:
			var ig := get_ship(s.tow_ignore)
			if ig == null or (ig.pos - s.pos).length() > s.radius + ig.radius + TOW_REACH + 200.0:
				s.tow_ignore = -1
		for w in ships:
			if w.alive and w.kind == "wreck" and w.id != s.tow_ignore and towed_by(w.id) < 0 and (w.pos - s.pos).length() < s.radius + w.radius + TOW_REACH:
				s.tow = w.id
				events.append({"t": "tow", "player": i, "ship": w.id, "pos": w.pos})
				break


## The player towing ship `id`, or -1.
func towed_by(id: int) -> int:
	for i in players.size():
		var s := player_ship(i)
		if s != null and s.tow == id:
			return i
	return -1


## What's left of a dead bandit drifts on as a hulk: a new ship (so nothing that
## tracked the crew mistakes it for them), no power, no loot left aboard.
func _make_hulk(s: SimShip) -> void:
	var h := _spawn_ship(s.design(), s.pos, s.f, 1, "wreck")
	# Same parts, same place: its centre of mass moved as the rest blew away.
	h.pos = VMath.to_world(s.pos, s.f, (h.com - s.com) * Parts.CELL)
	h.vel = point_vel(s, h.pos)
	for c in h.cells:
		h.cells[c].hp = s.cells[c].hp
	h.name = s.name
	h.faction = s.faction
	h.tier = s.tier
	h.sector = s.sector
	h.energy = 0.0
	h.shield = 0.0
	h.ai = {"spin": s.spin + rng.range_f(-0.3, 0.3), "hulk": true, "until": tick + int(HULK_TIME * TICK_RATE)}


## Hold space in use: loose scrap plus whole parts.
static func hold_used(s: SimShip) -> int:
	return s.scrap + s.salvage.size() * PART_SPACE


## The wreck part a captain's torch would cut: the one in reach nearest the aim
## point. [ship, cell, torch start] or [].
func cut_target(s: SimShip) -> Array:
	var best: Array = []
	var bd := INF
	for w in ships:
		if not w.alive or w.kind != "wreck" or (w.pos - s.pos).length() > s.radius + w.radius + CUT_RANGE:
			continue
		for c in w.cells:
			if w.cells[c].id == "bridge":
				continue
			var at := w.cell_world(c)
			var from := torch_from(s, at)
			if (from - at).length() > CUT_RANGE:
				continue
			var d := (at - s.aim).length_squared()
			if d < bd:
				bd = d
				best = [w, c, from]
	# Stay on the part already being cut unless the aim has clearly moved to another:
	# a slowly turning hulk shouldn't make the torch hop and lose its work.
	if not s.cut.is_empty() and not best.is_empty():
		var cw := get_ship(int(s.cut.ship))
		if cw != null and cw.cells.has(s.cut.cell):
			var at := cw.cell_world(s.cut.cell)
			var from := torch_from(s, at)
			if (from - at).length() <= CUT_RANGE and (at - s.aim).length() <= sqrt(bd) + Parts.CELL:
				return [cw, s.cut.cell, from]
	return best


## Where on a ship the torch fires from: the hull cell nearest the work.
static func torch_from(s: SimShip, at: Vector2) -> Vector2:
	var best := s.pos
	var bd := INF
	for c in s.cells:
		var p := s.cell_world(c)
		var d := (p - at).length_squared()
		if d < bd:
			bd = d
			best = p
	return best


## Captains holding the torch on a wreck cut it apart, one part at a time. It only
## bites while the two ships hold still against each other.
func _step_salvage() -> void:
	for i in players.size():
		var s := player_ship(i)
		if s == null:
			continue
		if not s.cutting:
			s.cut = {}
			continue
		var tg := cut_target(s)
		if tg.is_empty():
			s.cut = {}
			continue
		var w: SimShip = tg[0]
		var c: Vector2i = tg[1]
		if s.cut.is_empty() or int(s.cut.ship) != w.id or s.cut.cell != c:
			s.cut = {"ship": w.id, "cell": c, "t": 0.0, "total": CUT_BASE + float(w.cells[c].max) / CUT_HP}
		var at := w.cell_world(c)
		var slip := (point_vel(w, at) - point_vel(s, at)).length()
		s.cut["slip"] = slip
		s.cut["on"] = slip <= CUT_MATCH and s.energy > 1.0
		if not s.cut.on:
			continue
		s.energy -= CUT_DRAIN * DT
		s.cut.t = float(s.cut.t) + DT
		if float(s.cut.t) >= float(s.cut.total):
			_cut_free(s, w, c)
			s.cut = {}


## A part comes free of its wreck and floats loose, moving as the wreck did there.
func _cut_free(s: SimShip, w: SimShip, c: Vector2i) -> void:
	var at := w.cell_world(c)
	var id: String = w.cells[c].id
	var p := SimPickup.new()
	p.id = next_id
	next_id += 1
	p.kind = "part"
	p.part = id
	p.value = 1
	p.pos = at
	var out := (at - w.pos).normalized() if at != w.pos else w.f
	p.vel = point_vel(w, at) + out * 10.0
	p.ttl = PART_TTL
	pickups.append(p)
	w.cells.erase(c)
	w.dirty = true
	events.append({"t": "cut_free", "player": s.owner, "part": id, "pos": at, "ship": w.id})


## What the yard would pay for a hulk: its parts (less damage) and the scrap aboard.
static func salvage_value(w: SimShip, crane := false) -> int:
	var v := 0.0
	for c in w.cells:
		var cell: Dictionary = w.cells[c]
		v += float(Parts.get_def(cell.id).cost) * clampf(float(cell.hp) / maxf(1.0, float(cell.max)), 0.0, 1.0)
	return int(v * TOW_VALUE * (1.5 if crane else 1.0)) + w.scrap


func _salvage_tow(p: int, s: SimShip) -> void:
	if s.tow < 0:
		return
	var w := get_ship(s.tow)
	s.tow = -1
	if w == null or not w.alive:
		return
	var value := salvage_value(w, "crane" in upgrades)
	s.scrap += value
	totals.scrap += value
	var part := ""
	if w.blueprint != "" and not (w.blueprint in unlocks):
		part = w.blueprint
		unlocks.append(part)
		totals.blueprints += 1
	totals.tows = int(totals.get("tows", 0)) + 1
	events.append({"t": "salvage", "player": p, "scrap": value, "part": part, "pos": w.pos, "design": ShipDesign.to_array(w.design())})
	if contract.get("kind", "") == "tow":
		SimContracts.progress(self, 1)
	# Its home sector forgets it, as if it had been destroyed there.
	_crew_gone(w)
	var sec: Dictionary = sectors.get(w.sector, {})
	if sec.has("ids"):
		sec.ids.erase(w.id)
		if sec.ids.is_empty():
			sec.state = "cleared"
			sec.until = tick + int(SECTOR_RESPAWN * TICK_RATE)
	_remove_ship(w)


func _station_guns() -> void:
	station_cd -= DT
	if station_cd > 0.0:
		return
	var best: SimShip = null
	var bd := STATION_GUN_RANGE * STATION_GUN_RANGE
	for o in ships:
		if o.alive and o.team == 1 and o.kind != "wreck":
			var d := o.pos.length_squared()
			if d < bd:
				bd = d
				best = o
	if best == null:
		return
	station_cd = 0.22
	var speed := 1600.0
	var from := best.pos.normalized() * 70.0
	var at := VMath.lead(from, best.pos, best.vel, speed)
	var dir := (at - from).normalized()
	var sh := SimShot.new()
	sh.id = next_id
	next_id += 1
	sh.team = 0
	sh.kind = "cannon"
	sh.pos = from
	sh.vel = dir * speed
	sh.speed = speed
	sh.ttl = 0.68
	sh.damage = 9.0
	shots.append(sh)
	events.append({"t": "fire", "kind": "station", "pos": from, "dir": dir, "team": 0, "ship": -1})


# ---------------------------------------------------------------- projectiles

func _step_shots() -> void:
	var missiles: Array[SimShot] = []
	for sh in shots:
		if (sh.kind == "missile" or sh.kind == "rocket") and sh.alive:
			missiles.append(sh)
	for sh in shots:
		if not sh.alive:
			continue
		if sh.kind == "missile":
			_steer_missile(sh)
		else:
			if sh.accel > 0.0:
				_burn(sh)
			if sh.homing > 0.0:
				_steer_rocket(sh)
		sh.age += DT
		if sh.drift != 0.0:
			sh.vel = sh.carry + VMath.rotate_small(sh.vel - sh.carry, sh.drift * DT)
		if sh.falloff > 0.0:
			var flown := clampf(sh.age / maxf(sh.age + sh.ttl, 0.01), 0.0, 1.0)
			sh.damage = sh.base_damage * (1.0 - sh.falloff * clampf((flown - 0.3) / 0.7, 0.0, 1.0))
		var prev := sh.pos
		sh.pos += sh.vel * DT
		sh.ttl -= DT
		if sh.ttl <= 0.0:
			sh.alive = false
			if sh.kind == "missile":
				_blast(sh.pos, sh.splash, sh.damage * 0.6, sh.team, sh.owner_id)
			continue
		# Point-defence rounds (and any bullet) can knock missiles down.
		if sh.kind != "missile" and sh.kind != "rocket" and not missiles.is_empty():
			for m in missiles:
				if m.alive and m.team != sh.team and VMath.seg_dist2(prev, sh.pos, m.pos) < 196.0:
					m.alive = false
					sh.alive = false
					events.append({"t": "explode", "pos": m.pos, "size": 0.6, "team": m.team})
					break
			if not sh.alive:
				continue
		_shot_hits(sh, prev)
	var keep: Array[SimShot] = []
	for sh in shots:
		if sh.alive:
			keep.append(sh)
	shots = keep


func _steer_missile(sh: SimShot) -> void:
	var t := get_ship(sh.target_id)
	var speed := sh.vel.length()
	var dir := sh.vel / maxf(speed, 1.0)
	if t != null and t.alive:
		var at := VMath.lead(sh.pos, t.pos, t.vel, maxf(speed, 200.0))
		var want := (at - sh.pos).normalized()
		dir = VMath.turn_toward(dir, want, 3.2 * DT)
	speed = minf(sh.speed, speed + sh.speed * 1.5 * DT)
	sh.vel = dir * speed


## A rocket's motor: it speeds up (relative to the ship that fired it) to its top speed.
func _burn(sh: SimShot) -> void:
	var own := sh.vel - sh.carry
	var speed := own.length()
	if speed >= sh.speed or speed < 1.0:
		return
	sh.vel = sh.carry + own / speed * minf(sh.speed, speed + sh.accel * DT)


## A rocket curves after its lock at a fixed speed (relative to the ship that fired it).
func _steer_rocket(sh: SimShot) -> void:
	var t := get_ship(sh.target_id)
	if t == null or not t.alive or sh.age < 0.12:
		return
	var own := sh.vel - sh.carry
	var speed := own.length()
	if speed < 1.0:
		return
	var dir := own / speed
	var at := VMath.lead(sh.pos, t.pos, t.vel - sh.carry, speed)
	dir = VMath.turn_toward(dir, (at - sh.pos).normalized(), sh.homing * DT)
	sh.vel = sh.carry + dir * speed


func _shot_hits(sh: SimShot, prev: Vector2) -> void:
	var step := sh.pos - prev
	var steps := maxi(1, int(step.length() / 18.0))
	var rk: SimRock = null
	for k in steps:
		rk = rock_at(prev + step * (float(k + 1) / float(steps)), 4.0)
		if rk != null:
			break
	if rk != null:
		sh.alive = false
		if sh.splash > 0.0:
			_blast(sh.pos, sh.splash, sh.damage, sh.team, sh.owner_id)
		else:
			_damage_rock(rk, sh.damage, sh.pos, sh.owner_id)
		return
	for o in ships:
		if not o.alive or o.team == sh.team:
			continue
		var r := o.radius + 20.0
		if VMath.seg_dist2(prev, sh.pos, o.pos) > r * r:
			continue
		# Sampled finely enough along this tick's flight not to skip a cell.
		var samples := maxi(3 if sh.pierce == 0 else 6, int(step.length() / 8.0) + 1)
		for k in samples:
			var p := prev.lerp(sh.pos, float(k + 1) / float(samples))
			var c := o.cell_at(p)
			if not o.cells.has(c):
				continue
			if sh.pierce > 0:
				var key := Vector3i(o.id, c.x, c.y)
				if sh.hit.has(key):
					continue
				sh.hit[key] = true
				# A shield bubble stops a slug dead.
				var shielded := o.shield > 0.0
				_damage_cell(o, c, sh.damage * sh.gunnery, sh.kind, sh.owner_id, p)
				if shielded:
					sh.alive = false
					return
				sh.pierce -= 1
				if sh.pierce <= 0:
					sh.alive = false
					return
				continue
			sh.alive = false
			if sh.splash > 0.0:
				_blast(p, sh.splash, sh.damage * sh.gunnery, sh.team, sh.owner_id)
			else:
				_damage_cell(o, c, sh.damage * sh.gunnery, sh.kind, sh.owner_id, p)
			return


## Queues an explosion; applied after the projectile pass so chains don't recurse.
func _blast(at: Vector2, radius: float, damage: float, team: int, source: int) -> void:
	pending_blasts.append([at, radius, damage, team, source])
	events.append({"t": "explode", "pos": at, "size": radius / 40.0, "team": team})


func _process_blasts() -> void:
	var guard := 0
	while not pending_blasts.is_empty() and guard < 64:
		guard += 1
		var b: Array = pending_blasts.pop_front()
		var at: Vector2 = b[0]
		var radius: float = b[1]
		var damage: float = b[2]
		var team: int = b[3]
		for rk in rocks:
			if rk.alive and (rk.pos - at).length() < radius + rk.radius:
				_damage_rock(rk, damage * 0.5, at, b[4])
		for o in ships:
			if not o.alive or o.team == team:
				continue
			if (o.pos - at).length() > radius + o.radius:
				continue
			var keys := o.cells.keys()
			for c in keys:
				if not o.cells.has(c):
					continue
				var d := (o.cell_world(c) - at).length()
				if d < radius:
					_damage_cell(o, c, damage * (1.0 - 0.5 * d / radius), "blast", b[4], at)
	pending_blasts.clear()


func _damage_cell(o: SimShip, c: Vector2i, dmg: float, kind: String, source: int, at: Vector2) -> void:
	if not o.cells.has(c):
		return
	o.last_hit_by = source
	o.last_hit_kind = kind
	if not perks.is_empty():
		if o.kind == "player" and "plating" in perks:
			dmg *= SimPerks.PLATING
	# A raider a captain (or their wingman or drone) has hit counts toward the raid bounty,
	# whoever lands the last shot; one only the station's guns touched does not.
	if source >= 0 and o.ai.get("raid", false) and not o.ai.has("tagged"):
		var src := get_ship(source)
		if src != null and src.team == 0:
			o.ai["tagged"] = true
	if o.team == 0:
		dmg *= DIFF_DAMAGE[clampi(difficulty, 0, 2)]
		if o.kind == "player" and danger_at(o.pos) < 2.0 and _green():
			dmg *= GREEN_DAMAGE
		if source == boss_id and source != -1:
			dmg *= boss_damage * (1.0 + 0.08 * float(boss_level))
	if o.team == 1 and o.ai.get("target", -1) == -1:
		var src := get_ship(source)
		if src != null and src.team == 0:
			o.ai["target"] = source
			# Its wingmates hear the shots and join in.
			for m in ships:
				if m.alive and m.team == 1 and m.sector == o.sector and m.kind != "hauler" and m.kind != "mine" and m.ai.get("target", -1) == -1 \
						and (m.pos - o.pos).length_squared() < 1100.0 * 1100.0:
					m.ai["target"] = source
	if kind == "ion":
		# Ion bolts drain the target's batteries and are four times as hard on shields.
		o.energy = maxf(0.0, o.energy - dmg * 0.8)
		if o.shield > 0.0:
			var hit := minf(o.shield, dmg * 4.0)
			o.shield -= hit
			dmg -= hit / 4.0
			o.shield_wait = 2.5
			events.append({"t": "shield", "pos": at, "ship": o.id})
			if dmg <= 0.001:
				return
	if o.shield > 0.0:
		var absorb := minf(o.shield, dmg)
		o.shield -= absorb
		dmg -= absorb
		o.shield_wait = 2.5
		events.append({"t": "shield", "pos": at, "ship": o.id})
		if dmg <= 0.0:
			return
	o.shield_wait = 2.5
	o.calm = 0.0
	var cell: Dictionary = o.cells[c]
	var armor: float = Parts.get_def(cell.id).get("armor", 0.0)
	if armor > 0.0:
		dmg *= (1.0 - armor) if (kind == "cannon" or kind == "flak" or kind == "pdc") else (1.0 - armor * 0.5)
	cell.hp = float(cell.hp) - dmg
	events.append({"t": "hit", "pos": at, "ship": o.id, "dmg": dmg, "team": o.team, "kind": kind, "part": cell.id})
	if cell.hp <= 0.0:
		_destroy_cell(o, c, source)


func _destroy_cell(o: SimShip, c: Vector2i, source: int) -> void:
	var cell: Dictionary = o.cells[c]
	var part: String = cell.id
	var wp := o.cell_world(c)
	o.cells.erase(c)
	o.dirty = true
	var d := Parts.get_def(part)
	events.append({"t": "explode", "pos": wp, "size": 1.0 if part != "reactor" else 2.2, "team": o.team, "part": part})
	if o.team == 1:
		var rate := DROP_DETACHED if o.ai.get("hulk", false) else DROP_DESTROYED
		_drop_scrap(wp, o.vel, int(float(d.cost) * rate + rng.rand_float()))
	if o.kind == "mine" and o.ai.has("ttl"):
		# A laid mine shot out carries the same light charge as one going off.
		pending_blasts.append([wp, 60.0, 26.0, 1, source])
	elif d.has("explode"):
		var ex: Array = d.explode
		pending_blasts.append([wp, float(ex[0]), float(ex[1]), -1, source])


# ---------------------------------------------------------------- structure and deaths

func _structure() -> void:
	var dead: Array[SimShip] = []
	for s in ships:
		if not s.dirty or not s.alive:
			continue
		s.dirty = false
		if s.ai.get("hulk", false):
			# A dead hulk has no bridge to hold it together: what's left just drifts on as one.
			if s.cells.is_empty():
				_remove_ship(s)
			else:
				s.recompute()
			continue
		var b = s.bridge_cell()
		if b == null:
			dead.append(s)
			continue
		var conn := ShipDesign.connected(s.design(), b, true)
		if conn.size() != s.cells.size():
			var keys := s.cells.keys()
			for c in keys:
				if not conn.has(c):
					var wp := s.cell_world(c)
					var part: String = s.cells[c].id
					s.cells.erase(c)
					events.append({"t": "explode", "pos": wp, "size": 0.7, "team": s.team, "part": part,
						"debris": true, "vel": s.vel, "f": s.f, "kind": s.kind, "owner": s.owner, "faction": s.faction})
					if s.team == 1:
						_drop_scrap(wp, s.vel, int(float(Parts.get_def(part).cost) * DROP_DETACHED))
		s.recompute()
		if s.kind == "player":
			_spill_cargo(s)
		# No guns and no engines left: the crew abandons ship, and whoever crippled it
		# gets the kill (rather than chasing a bare bridge round the sector).
		# So does a crew left with no guns and a third of their ship shot away.
		if s.team == 1 and s.last_hit_by >= 0 and s.kind in ABANDONS and int(s.stats.get("weapons", 0)) == 0 \
				and (ShipDesign.count(s.design(), "engine") == 0 or s.cells.size() <= int(s.ai.get("n0", 99)) * 2 / 3):
			dead.append(s)
	for s in dead:
		_kill(s)


func _kill(s: SimShip) -> void:
	if not ship_by_id.has(s.id):
		return
	var killer := get_ship(s.last_hit_by)
	# A bandit ship that dies leaves its hulk behind: the worst-hit parts and some
	# others blow, the biggest piece left drifts on as a wreck to cut parts from.
	var hulk := s.team == 1 and s.kind in ABANDONS and not arena and s.cells.size() >= 4
	var keep := {}
	if hulk:
		var sound := {}
		for c in s.cells:
			var cell: Dictionary = s.cells[c]
			# The dead bridge is the frame the rest hangs off; it stays if it isn't shot through.
			if float(cell.hp) > float(cell.max) * 0.3 and (cell.id == "bridge" or rng.chance(HULK_KEEP)):
				sound[c] = cell.id
		# Only the biggest piece still in one piece holds together.
		for c in sound:
			if keep.size() >= sound.size() / 2 + 1:
				break
			var piece := ShipDesign.connected(sound, c, true)
			if piece.size() > keep.size():
				keep = piece
	var kept := keep.size()
	for c in s.cells.keys():
		var cell: Dictionary = s.cells[c]
		var part: String = cell.id
		if keep.has(c):
			continue
		var wp := s.cell_world(c)
		events.append({"t": "explode", "pos": wp, "size": 0.8, "team": s.team, "part": part,
			"debris": true, "vel": s.vel + (wp - s.pos) * 0.8, "f": s.f, "kind": s.kind, "owner": s.owner, "faction": s.faction})
		if s.team == 1:
			_drop_scrap(wp, s.vel, int(float(Parts.get_def(part).cost) * DROP_DETACHED))
		if hulk:
			s.cells.erase(c)
	if hulk and kept == 0:
		hulk = false
	events.append({"t": "explode", "pos": s.pos, "size": (1.4 if hulk else 2.5) + s.radius / 60.0, "team": s.team})
	if s.kind == "drone" or s.kind == "mine" or s.kind == "civilian":
		# Only a drone (its bay builds another), a spent mine or a freighter (SimDistress notices).
		_remove_ship(s)
		return
	for id in s.salvage:
		_drop_part(s, id, s.team == 0)
	s.salvage.clear()
	if s.scrap > 0:
		var first := pickups.size()
		_drop_scrap(s.pos, s.vel, s.scrap, 12.0, 55.0, s.team == 0)
		s.scrap = 0
		# A captain's lost hold waits for them to come back for it.
		if s.team == 0:
			for k in range(first, pickups.size()):
				pickups[k].lost = true
				pickups[k].ttl = LOST_CARGO_TIME
	# Breaking up a derelict isn't a kill: no tally, medal or job credit for it.
	var crewed := s.kind != "wreck" and s.kind != "cache"
	# A bandit crew's stash: what makes hunting pay far better than mining.
	if s.team == 1 and s.kind in ABANDONS and not arena:
		_drop_scrap(s.pos, s.vel, int(float(s.ai.get("worth", 0)) * BOUNTY_SHARE))
	if s.team == 1:
		if crewed:
			totals.kills += 1
		if s.ai.get("raid", false) and s.ai.has("tagged") and not raid.is_empty() and s.id in raid.ids:
			raid["killed"] = int(raid.get("killed", 0)) + 1
			raid["last_kill"] = tick
		if crewed and s.last_hit_kind == "ram" and killer != null and killer.team == 0:
			totals.rams = int(totals.get("rams", 0)) + 1
		if crewed and killer != null and killer.team == 0 and storm_at_pos(s.pos):
			totals.storm_kills = int(totals.get("storm_kills", 0)) + 1
		if crewed and killer != null and killer.owner >= 0 and killer.owner < players.size():
			players[killer.owner].kills += 1
		if s.blueprint != "" and not (s.blueprint in unlocks):
			var bp := SimPickup.new()
			bp.id = next_id
			next_id += 1
			bp.kind = "blueprint"
			bp.part = s.blueprint
			bp.pos = s.pos
			bp.vel = s.vel * 0.5
			bp.ttl = 120.0
			pickups.append(bp)
		events.append({"t": "kill", "ship": s.id, "kind": s.kind, "pos": s.pos, "by": s.last_hit_by, "faction": s.faction})
		if crewed and killer != null and killer.team == 0 and contract.get("kind", "") == "kills":
			SimContracts.progress(self, 1)
		if s.kind == "outpost":
			forts_dead.append("%d,%d" % [s.sector.x, s.sector.y])
			events.append({"t": "fort_kill", "name": s.name, "pos": s.pos})
		if s.ace >= 0 and not (s.ace in aces_dead):
			aces_dead.append(s.ace)
			events.append({"t": "ace_kill", "ace": s.ace, "name": s.name, "pos": s.pos})
			if contract.get("kind", "") == "ace" and int(contract.ace) == s.ace:
				SimContracts.progress(self, 1)
		_crew_gone(s)
		var sec: Dictionary = sectors.get(s.sector, {})
		if sec.has("ids"):
			sec.ids.erase(s.id)
			if sec.ids.is_empty():
				sec.state = "cleared"
				sec.until = tick + int(SECTOR_RESPAWN * TICK_RATE)
		if hulk:
			_make_hulk(s)
		if s.id == boss_id:
			boss_defeated = true
			boss_id = -1
			boss_level += 1
			boss_return = tick + int(BOSS_RETURN_TIME * TICK_RATE)
			SimPerks.earn(self)
			events.append({"t": "victory", "pos": s.pos, "level": boss_level})
	elif s.kind == "wingman":
		events.append({"t": "wing_lost", "player": int(s.ai.get("leader", -1)), "name": s.name, "pos": s.pos})
	else:
		totals.deaths += 1
		if s.owner >= 0:
			var pl: Dictionary = players[s.owner]
			# The ship is gone: back to a loaner starter, with the old one up for buyback.
			# (In the arena a run has lives instead.)
			if not arena:
				if not ShipDesign.same(pl.design, ShipDesign.starter()):
					pl["lost"] = pl.design
					pl["lost_mounts"] = pl.get("mounts", {})
				pl.design = ShipDesign.starter()
				pl["mounts"] = {}
				pl["credit"] = ShipDesign.cost(pl.design)
			pl.state = "dead"
			pl.ship_id = -1
			pl.respawn = RESPAWN_TIME
			pl.deaths += 1
		events.append({"t": "died", "player": s.owner, "pos": s.pos})
		if arena:
			SimArena.on_death(self)
	_remove_ship(s)


func _respawns() -> void:
	for i in players.size():
		var pl: Dictionary = players[i]
		if pl.state == "dead":
			pl.respawn -= DT
			if pl.respawn <= 0.0:
				pl.state = "docked"
				events.append({"t": "respawn", "player": i})


func _separate_ships() -> void:
	var n := ships.size()
	for i in n:
		var a := ships[i]
		for j in range(i + 1, n):
			var b := ships[j]
			var d := b.pos - a.pos
			var r := (a.radius + b.radius) * 0.72
			var d2 := d.length_squared()
			if d2 >= r * r or d2 < 0.0001:
				continue
			var dist := sqrt(d2)
			var nrm := d / dist
			# An anchored outpost doesn't give way.
			var ma: float = 1.0e9 if a.kind == "outpost" else float(a.stats.mass)
			var mb: float = 1.0e9 if b.kind == "outpost" else float(b.stats.mass)
			var push := (r - dist)
			a.pos -= nrm * push * mb / (ma + mb)
			b.pos += nrm * push * ma / (ma + mb)
			var rel := (b.vel - a.vel).dot(nrm)
			if rel < 0.0:
				var imp := -rel * 1.3 / (1.0 / ma + 1.0 / mb)
				a.vel -= nrm * imp / ma
				b.vel += nrm * imp / mb
				var hit := a.pos + nrm * dist * 0.5
				var ca := _contact_cell(a, b.pos)
				var cb := _contact_cell(b, a.pos)
				# A ram prow at the point of contact: bites sooner, hits harder, takes less.
				var pa: bool = a.cells.has(ca) and Parts.get_def(a.cells[ca].id).get("ram", false)
				var pb: bool = b.cells.has(cb) and Parts.get_def(b.cells[cb].id).get("ram", false)
				var bite := 100.0 if (pa or pb) else 160.0
				if -rel > bite and a.team != b.team:
					# Ramming hurts the parts that touch.
					var dmg := (-rel - bite * 0.75) * 0.08
					# A captain's prow hits four times as hard; a raider's, one and three quarters.
					var to_b := dmg * ma / (ma + mb) * 2.0 * ((4.0 if a.team == 0 else 1.75) if pa else 1.0) * (0.25 if pb else 1.0)
					var to_a := dmg * mb / (ma + mb) * 2.0 * ((4.0 if b.team == 0 else 1.75) if pb else 1.0) * (0.25 if pa else 1.0)
					_damage_cell(b, cb, to_b, "ram", a.id, hit)
					_damage_cell(a, ca, to_a, "ram", b.id, hit)
					events.append({"t": "bump", "pos": hit, "ship": a.id, "other": b.id})


## The part of a ship that meets another: its cell nearest the other ship's centre.
func _contact_cell(s: SimShip, toward: Vector2) -> Vector2i:
	var best := Vector2i.ZERO
	var bd := INF
	for c in s.cells:
		var d := (s.cell_world(c) - toward).length_squared()
		if d < bd:
			bd = d
			best = c
	return best


# ---------------------------------------------------------------- scrap and blueprints

func _drop_scrap(at: Vector2, base_vel: Vector2, value: int, drift_lo := 12.0, drift_hi := 55.0, exact := false) -> void:
	if value <= 0:
		return
	if not exact and value < SCRAP_LUMP:
		# Loot comes in worthwhile lumps: a small drop is now and then a whole lump
		# (the same on average) rather than a crumb every time. A captain's own
		# cargo, spilled, is never rounded away (exact).
		if rng.rand_float() * float(SCRAP_LUMP) >= float(value):
			return
		value = SCRAP_LUMP
	var pieces := clampi(int(ceil(float(value) / SCRAP_PIECE)), 1, 4)
	var left := value
	for i in pieces:
		var v := left / (pieces - i)
		left -= v
		var p := SimPickup.new()
		p.id = next_id
		next_id += 1
		p.kind = "scrap"
		p.value = v
		p.pos = at
		# The wreck's momentum carries on in its pieces, and they drift slowly apart.
		p.vel = base_vel * 0.7 + VMath.rotate(Vector2(0, -1), rng.range_f(0.0, 6.28)) * rng.range_f(drift_lo, drift_hi)
		p.ttl = 75.0 + rng.range_f(0.0, 15.0)
		pickups.append(p)


## Ice from a broken rock: chunks of reaction mass drifting slowly apart.
func _drop_ice(at: Vector2, fuel: int) -> void:
	var pieces := clampi(int(ceil(float(fuel) / 25.0)), 1, 4)
	for i in pieces:
		var p := SimPickup.new()
		p.id = next_id
		next_id += 1
		p.kind = "ice"
		p.value = maxi(fuel / pieces, 5)
		p.pos = at
		p.vel = VMath.rotate(Vector2(0, -1), rng.range_f(0.0, 6.28)) * rng.range_f(5.0, 25.0)
		p.ttl = 80.0 + rng.range_f(0.0, 15.0)
		pickups.append(p)


## Mass of a chunk of scrap, in ship mass units.
static func chunk_mass(value: int) -> float:
	return float(maxi(value, 1)) * CARGO_MASS


## Mass of a ship now, cargo included.
func ship_mass(s: SimShip) -> float:
	var m := maxf(float(s.stats.get("mass", 1.0)), 0.5) + float(s.scrap) * CARGO_MASS
	for id in s.salvage:
		m += float(Parts.get_def(id).get("mass", 1.0))
	return m


## Every open intake mouth of a ship: [the centre of its front face, the way it opens
## (the ship's bow), its cell]. Only an intake whose front face is clear takes anything in.
static func intake_mouths(s: SimShip) -> Array:
	var m: Array = []
	for c in s.cells:
		if s.cells[c].id == "intake" and not s.cells.has(c + Vector2i(0, -1)):
			var at := s.cell_world(c)
			var out := (s.cell_world(c + Vector2i(0, -1)) - at).normalized()
			m.append([at + out * Parts.CELL * 0.5, out, c])
	return m


## Half the width of a ship's intake mouths: wider than the cell (and wider still with the perk).
func mouth_half(s: SimShip) -> float:
	var w := Parts.CELL * MOUTH_HALF
	if "magnet" in perks and s.kind == "player":
		w += SimPerks.MOUTH
	return w


## How fast a point of a ship is moving, its spin included.
static func point_vel(s: SimShip, at: Vector2) -> Vector2:
	return s.vel + VMath.right_of(at - s.pos) * s.spin


## Manipulator arms and haul drones, for every captain's ship. Arms reach for loose
## chunks near them, take up their drift (the momentum goes into the ship) and swing
## them round the hull into an intake. Drones fly out to chunks farther off and push
## them in front of the mouth at a speed it can take.
func _step_arms() -> void:
	var salvage_perk := "salvage" in perks
	for i in players.size():
		var s := player_ship(i)
		if s == null:
			continue
		var arms: Array = s.stats.get("arms", [])
		var drones := int(s.stats.get("haul", 0))
		if arms.is_empty() and drones == 0 and s.arm.is_empty() and s.haul_ids.is_empty():
			continue
		var mouths := intake_mouths(s)
		_step_hauls(s, drones, mouths)
		var live := {}
		for a in arms:
			live[a[0]] = true
		for c in s.arm.keys():
			if not live.has(c) or not s.cells.has(c) or mouths.is_empty():
				_arm_let_go(s, c)
		if mouths.is_empty():
			continue
		for a in arms:
			var c: Vector2i = a[0]
			if not s.cells.has(c):
				continue
			if s.arm.has(c):
				_arm_carry(s, c, float(a[2]), mouths, salvage_perk)
			else:
				_arm_grab(s, c, float(a[1]))


func _pickup_by_id(id: int) -> SimPickup:
	for p in pickups:
		if p.id == id:
			return p
	return null


## Whether ship s has room aboard for pickup p (ice goes to the tanks).
func _fits(s: SimShip, p: SimPickup) -> bool:
	if p.kind == "blueprint":
		return false
	if p.kind == "ice":
		return s.fuel < float(s.stats.get("fuel", 0.0)) - 1.0
	var room := int(s.stats.get("hold", 0)) - hold_used(s)
	return room >= (PART_SPACE if p.kind == "part" else 1)


static func _nearest_mouth(mouths: Array, at: Vector2) -> Array:
	var best: Array = mouths[0]
	var bd := INF
	for m in mouths:
		var d := (at - (m[0] as Vector2)).length_squared()
		if d < bd:
			bd = d
			best = m
	return best


func _arm_let_go(s: SimShip, c: Vector2i) -> void:
	var p := _pickup_by_id(int(s.arm[c]))
	if p != null and p.held == s.id:
		p.held = -1
	s.arm.erase(c)


func _arm_grab(s: SimShip, c: Vector2i, reach: float) -> void:
	var base := s.cell_world(c)
	var best: SimPickup = null
	var bd := reach * reach
	for p in pickups:
		if not p.alive or p.held >= 0 or p.kind == "blueprint":
			continue
		var d2 := (p.pos - base).length_squared()
		if d2 > bd or (p.vel - point_vel(s, p.pos)).length() > ARM_GRAB or not _fits(s, p):
			continue
		best = p
		bd = d2
	if best == null:
		return
	# The arm takes up the chunk's drift; the ship takes the other side of it.
	var rel := best.vel - point_vel(s, best.pos)
	var mc := pickup_mass(best)
	s.vel += rel * mc / (ship_mass(s) + mc)
	best.vel = point_vel(s, best.pos)
	best.held = s.id
	if best.hauled >= 0:
		best.hauled = -1
	s.arm[c] = best.id
	events.append({"t": "arm", "ship": s.id, "pos": best.pos, "player": s.owner})


## Where to steer something coming in to a mouth: straight in from in front of it,
## or round the hull (on a circle just clear of it) from anywhere else.
static func _mouth_path(s: SimShip, at: Vector2, m: Array, clear: float) -> Vector2:
	var face: Vector2 = m[0]
	var out: Vector2 = m[1]
	var rp := at - s.pos
	var ahead := (at - face).dot(out)
	var off := absf(VMath.side(out, at - face))
	if ahead > -4.0 and off < maxf(ahead * 0.6, Parts.CELL * 0.6):
		return face - out * 2.0
	if ahead > 40.0:
		# Well out in front: come to the line of the mouth first.
		return face + out * minf(ahead, 70.0)
	var r := maxf(rp.length(), s.radius + clear)
	var ang := VMath.angle_to(rp / maxf(rp.length(), 0.01), out)
	return s.pos + VMath.rotate(rp / maxf(rp.length(), 0.01), clampf(ang, -0.6, 0.6)) * r


func _arm_carry(s: SimShip, c: Vector2i, speed: float, mouths: Array, salvage_perk: bool) -> void:
	var p := _pickup_by_id(int(s.arm[c]))
	if p == null or not p.alive or p.held != s.id:
		s.arm.erase(c)
		return
	if not _fits(s, p) or (p.pos - s.cell_world(c)).length() > ARM_REACH * 3.0:
		_arm_let_go(s, c)
		return
	var m := _nearest_mouth(mouths, p.pos)
	var face: Vector2 = m[0]
	var goal := _mouth_path(s, p.pos, m, 20.0)
	var to := goal - p.pos
	var d := to.length()
	if (p.pos - face).length() < 7.0:
		# Into the intake, gently.
		var rel := (p.vel - point_vel(s, face)) * 0.2
		var room := int(s.stats.get("hold", 0)) - hold_used(s)
		_swallow(s, p, face, rel, room, true, salvage_perk)
		if p.alive:
			p.held = -1
		s.arm.erase(c)
		return
	p.vel = point_vel(s, p.pos) + to / maxf(d, 0.01) * minf(speed, d * 8.0 + 10.0)


## Haul drones: send idle ones out to the nearest chunks with room for them, and push
## the ones out there in toward a mouth.
func _step_hauls(s: SimShip, drones: int, mouths: Array) -> void:
	var keep: Array = []
	for id in s.haul_ids:
		var p := _pickup_by_id(int(id))
		if p == null:
			continue
		if p.alive and p.held < 0 and p.hauled == s.id and not mouths.is_empty() and _fits(s, p) and (p.pos - s.pos).length() < HAUL_RANGE + 300.0 and keep.size() < drones:
			keep.append(id)
		elif p.hauled == s.id:
			p.hauled = -1
	s.haul_ids = keep
	if mouths.is_empty() or drones <= 0:
		return
	if s.haul_ids.size() < drones and (tick + s.id) % 10 == 0:
		var best: SimPickup = null
		var bd := HAUL_RANGE * HAUL_RANGE
		for p in pickups:
			if not p.alive or p.held >= 0 or p.hauled >= 0 or p.kind == "blueprint" or not _fits(s, p):
				continue
			var d2 := (p.pos - s.pos).length_squared()
			if d2 < bd and d2 > (s.radius + 30.0) * (s.radius + 30.0) and not _rock_between(s.pos, p.pos):
				best = p
				bd = d2
		if best != null:
			best.hauled = s.id
			s.haul_ids.append(best.id)
			events.append({"t": "haul", "ship": s.id, "pos": best.pos, "player": s.owner})
	for id in s.haul_ids:
		var p := _pickup_by_id(int(id))
		var m := _nearest_mouth(mouths, p.pos)
		var face: Vector2 = m[0]
		var out: Vector2 = m[1]
		var goal := _mouth_path(s, p.pos, m, 45.0)
		var want: Vector2
		if goal == face - out * 2.0:
			# Lined up in front of the mouth: in at under half its safe speed.
			want = point_vel(s, face) - out * catch_speed(p) * 0.45
		else:
			var to := goal - p.pos
			want = point_vel(s, goal) + to.normalized() * minf(HAUL_SPEED, to.length() * 1.2 + 15.0)
		p.vel += (want - p.vel).limit_length(HAUL_ACCEL * DT)


## Whether a rock stands between two points (haul drones can't fly through rock).
func _rock_between(a: Vector2, b: Vector2) -> bool:
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 1.0:
		return false
	for rk in rocks_near((a + b) * 0.5, sqrt(len2) * 0.5):
		var t := clampf((rk.pos - a).dot(ab) / len2, 0.0, 1.0)
		if (a + ab * t - rk.pos).length_squared() < rk.radius * rk.radius:
			return true
	return false


func _step_pickups() -> void:
	var collectors: Array[SimShip] = []
	# Where each captain's intakes are this tick.
	var mouths: Array = []
	for s in ships:
		if s.alive and (s.kind == "player" or s.kind == "scavenger"):
			collectors.append(s)
			mouths.append(intake_mouths(s))
	var salvage_perk := "salvage" in perks
	for p in pickups:
		if not p.alive:
			continue
		p.ttl -= DT
		if p.ttl <= 0.0:
			p.alive = false
			continue
		p.vel -= p.vel * (1.6 if p.kind == "blueprint" else SCRAP_DRAG) * DT
		if p.held >= 0:
			# In an arm's grip: the arm moves it (and lets go if its ship is gone).
			var holder := get_ship(p.held)
			if holder == null or not holder.alive:
				p.held = -1
			else:
				p.ttl = maxf(p.ttl, 10.0)
				p.pos += p.vel * DT
				continue
		for k in collectors.size():
			var s := collectors[k]
			var d := s.pos - p.pos
			var captain := s.kind == "player"
			if p.kind != "scrap" and not captain:
				continue
			if p.kind == "blueprint":
				# Plans are light: any part of the ship catches them.
				var pull: float = PICKUP_RADIUS + float(s.stats.magnet) + s.radius
				var d2 := d.length_squared()
				if d2 > pull * pull:
					continue
				var dist := sqrt(d2)
				if dist < s.radius * 0.6 + 12.0:
					p.alive = false
					if not (p.part in unlocks):
						unlocks.append(p.part)
						totals.blueprints += 1
					events.append({"t": "blueprint", "player": s.owner, "part": p.part, "pos": p.pos})
				else:
					p.vel += d / maxf(dist, 1.0) * 1500.0 * DT
				break
			if d.length_squared() > (s.radius + 40.0) * (s.radius + 40.0):
				continue
			var room := int(s.stats.get("hold", 0)) - hold_used(s)
			var fits := room >= (PART_SPACE if p.kind == "part" else 1)
			if p.kind == "ice":
				# Ice goes to the tanks, not the hold.
				fits = captain and s.fuel < float(s.stats.get("fuel", 0.0)) - 1.0
			if fits and _intake(s, p, mouths[k], room, captain, salvage_perk):
				break
			if not p.alive:
				break
			if _bounce_off_hull(s, p) and captain and p.kind != "ice" and (not fits or int(s.stats.intakes) == 0) and s.owner >= 0 and s.owner < players.size():
				var pl: Dictionary = players[s.owner]
				if tick >= int(pl.get("full_note", 0)):
					pl["full_note"] = tick + 6 * TICK_RATE
					var why := "no_intake" if int(s.stats.intakes) == 0 else ("no_hold" if int(s.stats.hold) == 0 else "hold_full")
					events.append({"t": why, "player": s.owner, "pos": p.pos, "hold": int(s.stats.hold)})
			break
		if not p.alive:
			continue
		p.pos += p.vel * DT
		# Scrap bounces off rocks instead of hiding inside them.
		var rk := rock_at(p.pos, 6.0)
		if rk != null:
			var n := (p.pos - rk.pos).normalized() if p.pos != rk.pos else Vector2(0, -1)
			p.pos = rk.pos + n * (rk.radius + 6.0)
			var vn := p.vel.dot(n)
			if vn < 0.0:
				p.vel -= n * vn * 1.5
	var keep: Array[SimPickup] = []
	for p in pickups:
		if p.alive:
			keep.append(p)
	pickups = keep


## How heavy a loose pickup is, in ship mass units.
static func pickup_mass(p: SimPickup) -> float:
	if p.kind == "part":
		return maxf(0.5, float(Parts.get_def(p.part).get("mass", 1.0)))
	if p.kind == "ice":
		return float(p.value) * ICE_MASS
	return chunk_mass(p.value)


## How fast a pickup may meet an intake's mouth and still be swallowed.
static func catch_speed(p: SimPickup) -> float:
	return CATCH_SPEED * clampf(1.15 - pickup_mass(p) * 0.3, 0.45, 1.1)


## A loose chunk crossing an intake's front face goes in: its momentum carries into
## the ship, and if it came in hot, the impact dents the intake. True if it went in.
## A chunk meeting an intake's front face goes in, whatever its speed; one that hits
## too fast dents the intake on the way (kinetic energy above the safe speed). True
## if the chunk was swallowed.
func _intake(s: SimShip, p: SimPickup, ms: Array, room: int, captain: bool, salvage_perk: bool) -> bool:
	var half := mouth_half(s)
	for m in ms:
		var face: Vector2 = m[0]
		var out: Vector2 = m[1]
		var to := p.pos - face
		var ahead := to.dot(out)
		if ahead > MOUTH_REACH or ahead < -Parts.CELL * 0.75 or absf(VMath.side(out, to)) > half:
			continue
		var rel := p.vel - point_vel(s, face)
		# It must come in through the face: in front of it now, or a tick or two ago
		# (not in through the side of the cell).
		if ahead < -2.0 and ahead - rel.dot(out) * DT * 2.0 < -2.0:
			continue
		var speed := rel.length()
		var safe := catch_speed(p)
		if speed > safe:
			# A little too fast only knocks; well over, the impact dents the intake.
			var mc := pickup_mass(p)
			var hard := safe + KNOCK_BAND
			var dmg := 0.5 * mc * (speed * speed - hard * hard) * IMPACT_DAMAGE if speed > hard else 0.0
			events.append({"t": "clang", "ship": s.id, "pos": face, "speed": speed, "intake": true, "hurt": dmg >= 1.0})
			if dmg >= 0.5:
				_damage_cell(s, m[2], dmg, "ram", -1, face)
		return _swallow(s, p, face, rel, room, captain, salvage_perk)
	return false


## A pickup slid into an intake: its momentum goes into the ship and its load aboard.
func _swallow(s: SimShip, p: SimPickup, mouth: Vector2, rel: Vector2, room: int, captain: bool, salvage_perk: bool) -> bool:
	var ms_ := ship_mass(s)
	if p.kind == "ice":
		var mi := pickup_mass(p)
		s.vel += rel * mi / (ms_ + mi)
		p.alive = false
		var cap := float(s.stats.get("fuel", 0.0))
		var add := minf(float(p.value), cap - s.fuel)
		s.fuel = minf(cap, s.fuel + float(p.value))
		events.append({"t": "pickup", "player": s.owner, "ship": s.id, "pos": p.pos, "at": mouth, "id": p.id,
			"speed": rel.length(), "mass": mi, "value": 0, "fuel": int(round(add))})
		return true
	if p.kind == "part":
		var mp := pickup_mass(p)
		s.vel += rel * mp / (ms_ + mp)
		p.alive = false
		s.salvage.append(p.part)
		events.append({"t": "pickup", "player": s.owner, "ship": s.id, "pos": p.pos, "at": mouth, "id": p.id,
			"speed": rel.length(), "mass": mp, "value": 0, "part": p.part})
		return true
	var got: int = mini(p.value, room)
	var mc := pickup_mass(p) * float(got) / float(maxi(p.value, 1))
	s.vel += rel * mc / (ms_ + mc)
	p.value -= got
	if p.value <= 0:
		p.alive = false
	var base := {"ship": s.id, "pos": p.pos, "at": mouth, "id": p.id, "speed": rel.length(), "mass": mc}
	if not captain:
		# A scavenger's: stolen, and back out when it is shot.
		s.scrap = mini(s.scrap + got, int(s.stats.get("hold", 0)) - s.salvage.size() * PART_SPACE)
		base.merge({"t": "stolen", "value": got})
		events.append(base)
		return true
	# A captain's own lost hold was counted when first picked up.
	var gain := got
	if salvage_perk and not p.lost:
		gain = int(round(float(got) * SimPerks.SALVAGE))
	s.scrap = mini(s.scrap + gain, int(s.stats.get("hold", 0)) - s.salvage.size() * PART_SPACE)
	if not p.lost:
		totals.scrap += gain
	base.merge({"t": "pickup", "player": s.owner, "value": gain})
	events.append(base)
	return true


## Scrap that meets the hull anywhere but an open intake glances off. True if it touched.
func _bounce_off_hull(s: SimShip, p: SimPickup) -> bool:
	var c := s.cell_at(p.pos)
	if not s.cells.has(c):
		return false
	var cw := s.cell_world(c)
	var n := p.pos - cw
	# Out through the nearest open side; deep inside, straight away from the centre.
	if n.length_squared() < 1.0 or s.cells.has(s.cell_at(cw + n.normalized() * Parts.CELL)):
		n = p.pos - s.pos
	n = n.normalized() if n.length_squared() > 0.01 else s.f
	p.pos = cw + n * Parts.CELL * 0.8
	# A dull knock: it keeps some of the hit, scrapes along a little, and the ship
	# takes the other side of the push.
	var rel := p.vel - point_vel(s, p.pos)
	var vn := rel.dot(n)
	var dv := n * 6.0
	# By the lip of an intake it hardly bounces: it settles where a nudge puts it in.
	var bounce := SCRAP_BOUNCE
	for m in intake_mouths(s):
		if (p.pos - (m[0] as Vector2)).length_squared() < Parts.CELL * Parts.CELL * 1.7:
			bounce = LIP_BOUNCE
			dv = n * 2.0
			break
	if vn < 0.0:
		dv += -n * vn * (1.0 + bounce) - (rel - n * vn) * 0.2
	p.vel += dv
	var mc := pickup_mass(p)
	s.vel -= dv * mc / (ship_mass(s) + mc)
	var speed := absf(vn)
	if vn < -40.0:
		events.append({"t": "clang", "ship": s.id, "pos": p.pos, "speed": speed, "intake": false})
	return true


## A part from a ship's hold, loose in space again (lost: a fallen captain's, kept longer).
func _drop_part(s: SimShip, id: String, lost: bool) -> void:
	var p := SimPickup.new()
	p.id = next_id
	next_id += 1
	p.kind = "part"
	p.part = id
	p.pos = s.pos + VMath.rotate(Vector2(0, -1), rng.range_f(0.0, 6.28)) * rng.range_f(0.0, s.radius * 0.6)
	p.vel = s.vel + (p.pos - s.pos) * 0.4
	p.ttl = LOST_CARGO_TIME if lost else PART_TTL
	p.lost = lost
	pickups.append(p)


## Whatever no longer fits after a hold is shot away spills out into space.
func _spill_cargo(s: SimShip) -> void:
	var over := hold_used(s) - int(s.stats.get("hold_all", s.stats.get("hold", 0)))
	if over <= 0:
		return
	# Whole parts go first: they take the most room.
	while over > 0 and not s.salvage.is_empty():
		_drop_part(s, s.salvage.pop_back(), true)
		over -= PART_SPACE
	over = mini(maxi(over, 0), s.scrap)
	if over <= 0:
		return
	s.scrap -= over
	var first := pickups.size()
	_drop_scrap(s.pos, s.vel, over, 12.0, 55.0, true)
	for k in range(first, pickups.size()):
		pickups[k].lost = true
		pickups[k].ttl = LOST_CARGO_TIME
	events.append({"t": "cargo_spill", "player": s.owner, "scrap": over, "pos": s.pos})


# ---------------------------------------------------------------- enemies

func _ai(s: SimShip) -> void:
	s.clear_controls()
	var ai := s.ai
	var tgt := get_ship(ai.get("target", -1))
	var hunting: bool = ai.get("hunt", false)
	var chase := 2600.0 if hunting else 1700.0
	if s.sector == SimArena.SECTOR:
		chase = 1.0e9
	if tgt != null and (not tgt.alive or (tgt.pos - s.pos).length() > chase \
			or (rooms_on and SimRooms.room_of(tgt.pos) != SimRooms.room_of(s.pos))):
		tgt = null
		ai["target"] = -1
	if (tick + s.id) % 20 == 0:
		# Ships in the low-danger band near home only fight when crowded or shot.
		var aggro: float = 650.0 + s.tier * 60.0 if s.tier >= 1.0 else 320.0
		if s.tier < 2.0 and _green():
			aggro = minf(aggro, 420.0)
		if s.kind == "boss":
			aggro = 1400.0
		elif nebula_at_pos(s.pos):
			aggro *= 0.5
		var best: SimShip = null
		var bd := aggro * aggro
		var here := SimRooms.room_of(s.pos) if rooms_on else Vector2i.ZERO
		for o in ships:
			if o.alive and o.team == 0 and (not rooms_on or SimRooms.room_of(o.pos) == here):
				var d := (o.pos - s.pos).length_squared()
				if d < bd:
					bd = d
					best = o
		# Raiders after a freighter turn on a captain who shoots at them.
		if tgt != null and tgt.kind == "civilian" and s.last_hit_by >= 0:
			var atk := get_ship(s.last_hit_by)
			if atk != null and atk.alive and atk.kind == "player" and (atk.pos - s.pos).length() < 900.0:
				ai["target"] = atk.id
				tgt = atk
				events.append({"t": "alert", "ship": s.id, "pos": s.pos, "ace": s.ace, "target": atk.id})
		if best != null and tgt == null:
			ai["target"] = best.id
			tgt = best
			events.append({"t": "alert", "ship": s.id, "pos": s.pos, "ace": s.ace, "target": best.id})
	# Never into the station's guns: turn back at the edge of the safe zone.
	var from_home := s.pos.length()
	# (A raiding party on the station is the exception: it comes right in.)
	if from_home < SAFE_RADIUS and not ai.get("raid", false):
		s.face = s.pos.normalized() if from_home > 1.0 else Vector2(0, -1)
		s.thrust = 1.0
		s.fire = tgt != null
		s.target_id = tgt.id if tgt != null else -1
		return
	var leash := 1900.0 if s.kind != "boss" else 2600.0
	if hunting:
		leash = 6000.0
	if (s.pos - s.home).length() > leash:
		ai["target"] = -1
		tgt = null
	if tgt == null:
		s.target_id = -1
		var wp: Vector2 = ai.get("wp", s.home)
		if (wp - s.pos).length() < 120.0 or not ai.has("wp"):
			wp = s.home + VMath.rotate(Vector2(0, -1), rng.range_f(0.0, 6.28)) * rng.range_f(80.0, 520.0)
			ai["wp"] = wp
		s.face = (wp - s.pos).normalized()
		s.thrust = 0.45 if s.f.dot(s.face) > 0.6 else 0.1
		return
	s.target_id = tgt.id
	var to := tgt.pos - s.pos
	var dist := to.length()
	var dir := to / maxf(dist, 1.0)
	# Haulers never fight; crippled raiders (no guns left) run for it too.
	if s.kind == "hauler" or (s.kind == "raider" and s.stats.weapons == 0):
		s.face = -dir
		s.thrust = 1.0 if s.f.dot(s.face) > 0.3 else 0.3
		s.boost = dist < 400.0
		s.fire = true
		return
	# Seasoned crews break off once when badly hurt, then turn back to fight.
	if s.kind == "raider" and s.tier >= 1.5 and not hunting and s.ace < 0 and not ai.has("fled") \
			and s.cells.size() < int(ai.get("n0", 0)) / 2:
		ai["fled"] = tick + int(6.0 * TICK_RATE)
		events.append({"t": "flee", "ship": s.id, "pos": s.pos})
	if int(ai.get("fled", 0)) > tick:
		s.face = (-dir + VMath.right_of(dir) * 0.3).normalized()
		s.thrust = 1.0 if s.f.dot(s.face) > 0.3 else 0.4
		s.boost = s.energy > 10.0
		s.fire = dist < float(ai.get("range", 500.0)) + tgt.radius
		return
	_lay_mines(s, tgt, dist)
	# Rammers charge prow-first, peel off after the hit, then come round again.
	var prow: Variant = ai.get("prow", null)
	ai["charging"] = prow != null and s.cells.has(prow) and int(ai.get("ram_cd", 0)) <= tick and dist < 1000.0
	if ai.charging:
		var lead := tgt.pos + (tgt.vel - s.vel) * clampf(dist / 800.0, 0.0, 0.5)
		s.face = (lead - s.pos).normalized()
		s.fire = dist < float(ai.get("range", 500.0)) + tgt.radius
		s.thrust = 1.0 if s.f.dot(s.face) > 0.4 else 0.2
		s.boost = s.f.dot(s.face) > 0.9 and dist < 600.0 and s.energy > 8.0
		s.fire = dist < float(ai.get("range", 500.0)) + tgt.radius
		if dist < s.radius + tgt.radius + 20.0:
			ai["ram_cd"] = tick + int(2.5 * TICK_RATE)
		return
	var pref: float = ai.get("pref", 300.0)
	var orbit: float = ai.get("orbit", 1.0)
	if dist > pref * 1.3:
		var lead_pt := tgt.pos + tgt.vel * 0.4
		s.face = (lead_pt - s.pos).normalized()
		s.thrust = 1.0 if s.f.dot(s.face) > 0.5 else 0.25
		if s.main_mount != 0 and dist < pref * 2.0:
			# Broadside guns: close in sideways, guns on.
			s.face = gun_face(s, dir)
			s.thrust = 0.0
			s.strafe = -1.0 if s.main_mount == 1 else (1.0 if s.main_mount == 3 else 0.0)
	elif dist < pref * 0.4:
		s.face = (-dir + VMath.right_of(dir) * orbit * 0.6).normalized()
		s.thrust = 0.9 if s.f.dot(s.face) > 0.3 else 0.2
	else:
		fight_stance(s, tgt, dir, dist, pref, orbit)
	if (tick + s.id * 7) % 300 == 0:
		ai["orbit"] = -orbit
	s.fire = dist < float(ai.get("range", 500.0)) + tgt.radius + 60.0


## Mines a minelayer sows: their own sector tag, so they never touch sector records.
const LAID_SECTOR := Vector2i(999994, 999994)


## Some Scrapper and Bastion raiders farther out are minelayers: in a fight they drop
## a mine astern every couple of seconds (five out at most). Laid mines don't lunge
## like a minefield's: they sit in the path of whoever chases straight, arm after a
## second and a half, and go off by themselves after forty seconds. Decided once per ship from a hash, so no dice are thrown for it.
func _lay_mines(s: SimShip, tgt: SimShip, dist: float) -> void:
	var ai := s.ai
	if not ai.has("layer"):
		ai["layer"] = s.kind == "raider" and s.ace < 0 and s.tier >= 2.2 and s.faction in ["scrappers", "bastion"] \
			and SimRng.hash3(seed_value ^ 0x51AE, s.id, 7) % 10 < 3
	if not ai.layer or dist > 900.0 or int(ai.get("lay_cd", 0)) > tick:
		return
	var laid: Array = ai.get("laid", [])
	var live: Array = []
	for id in laid:
		if get_ship(int(id)) != null:
			live.append(id)
	ai["laid"] = live
	if live.size() >= 5:
		return
	ai["lay_cd"] = tick + int(2.2 * TICK_RATE)
	var at := s.pos - s.f * (s.radius + 26.0)
	if rock_at(at, 30.0) != null:
		return
	var m := _spawn_ship({Vector2i(0, 0): "mine"}, at, Vector2(0, -1), 1, "mine")
	m.sector = LAID_SECTOR
	m.home = at
	m.tier = s.tier
	m.vel = s.vel * 0.3
	m.ai = {"target": -1, "pref": 0.0, "range": 0.0, "orbit": 1.0, "ttl": tick + int(40.0 * TICK_RATE)}
	live.append(m.id)
	events.append({"t": "mine_laid", "ship": s.id, "mine": m.id, "pos": at, "target": tgt.id})


func _spawn_enemy(design: Dictionary, at: Vector2, kind: String, tier: float, sector: Vector2i) -> SimShip:
	if rooms_on:
		at = SimRooms.fit(at, 180.0)
	var heading := VMath.rotate(Vector2(0, -1), rng.range_f(0.0, 6.28))
	var s := _spawn_ship(design, at, heading, 1, kind)
	s.tier = tier
	s.sector = sector
	s.home = at
	var lo := 10000.0
	var hi := 0.0
	for c in s.cells:
		var w := s.weapon(c)
		if w.is_empty() or w.get("auto", false):
			continue
		lo = minf(lo, float(w.get("reach", w.range)))
		hi = maxf(hi, float(w.range))
	if hi == 0.0:
		lo = 300.0
		hi = 300.0
	s.ai = {"target": -1, "pref": lo * 0.7, "range": hi, "orbit": 1.0 if rng.chance(0.5) else -1.0, "n0": s.cells.size(),
		"worth": ShipDesign.cost(design)}
	for c in s.cells:
		if s.cells[c].id == "prow":
			s.ai["prow"] = c
	return s


func _manage_sectors() -> void:
	var anchors: Array[Vector2] = []
	for i in players.size():
		var s := player_ship(i)
		if s != null:
			anchors.append(s.pos)
	if anchors.is_empty():
		return
	# Spawn the sectors around each player (in rooms: the whole room they are in, so
	# a room is all there the moment they arrive).
	var anchor_rooms := {}
	for a in anchors:
		if rooms_on:
			var rr := SimRooms.room_of(a)
			if anchor_rooms.has(rr):
				continue
			anchor_rooms[rr] = true
			var c := SimRooms.center(rr)
			var rad := SimRooms.radius(rr)
			var lo := Vector2i(int(floor((c.x - rad) / SECTOR)), int(floor((c.y - rad) / SECTOR)))
			var hi := Vector2i(int(floor((c.x + rad) / SECTOR)), int(floor((c.y + rad) / SECTOR)))
			for sy in range(lo.y, hi.y + 1):
				for sx in range(lo.x, hi.x + 1):
					_ensure_sector(Vector2i(sx, sy))
			continue
		var sc := Vector2i(int(floor(a.x / SECTOR)), int(floor(a.y / SECTOR)))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				_ensure_sector(sc + Vector2i(dx, dy))
	# A new Dreadnought jumps in some time after the last one fell.
	if boss_defeated and boss_return >= 0 and tick >= boss_return:
		_next_boss()
	# The boss waits far out.
	if not boss_defeated and boss_id == -1:
		for a in anchors:
			if (a - boss_pos).length() < 2600.0:
				_spawn_boss()
				break
	# Rocks nobody is near go too; their sector rebuilds them on the next visit.
	# A sector's rocks go all together, so a revisit never stacks a second copy.
	var far_rocks := false
	var keep := {}
	for rk in rocks:
		if keep.has(rk.sector):
			if not keep[rk.sector]:
				rk.alive = false
			continue
		var center := (Vector2(rk.sector) + Vector2(0.5, 0.5)) * SECTOR
		var near_r := false
		if rooms_on:
			near_r = anchor_rooms.has(SimRooms.room_of(rk.pos))
		else:
			for a in anchors:
				if (center - a).length() < DESPAWN_DIST + 800.0 + SECTOR:
					near_r = true
					break
		keep[rk.sector] = near_r
		if not near_r:
			rk.alive = false
			far_rocks = true
			if sectors.has(rk.sector):
				sectors[rk.sector]["rocks"] = false
	if far_rocks:
		_compact_rocks()
	# Forget enemies nobody is near, so the world stays small.
	var gone: Array[SimShip] = []
	for s in ships:
		if s.team != 1 or s.sector == SimArena.SECTOR:
			continue
		# A raid stays put while anyone is close enough to fight it.
		if s.ai.get("raid", false) and not raid.is_empty():
			var defended := false
			for a in anchors:
				if a.length() < SimRaid.NEAR + 600.0:
					defended = true
			if defended:
				continue
		var near := false
		if rooms_on:
			near = anchor_rooms.has(SimRooms.room_of(s.pos))
		else:
			for a in anchors:
				if (s.pos - a).length() < DESPAWN_DIST:
					near = true
					break
		if not near:
			gone.append(s)
	for s in gone:
		if s.kind == "mine":
			if sectors.has(s.sector):
				sectors[s.sector]["mines"] = false
			_remove_ship(s)
			continue
		var sec: Dictionary = sectors.get(s.sector, {})
		if sec.has("ids"):
			sec.ids.erase(s.id)
			sec.state = "idle"
		if s.id == boss_id:
			boss_id = -1
		_remove_ship(s)


func _ensure_sector(sc: Vector2i) -> void:
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SECTOR
	if not sectors.has(sc):
		sectors[sc] = {"state": "idle", "visits": 0, "ids": [], "until": 0}
	var mkey := "%d,%d" % [sc.x, sc.y]
	if mined.has(mkey) and tick >= int(mined[mkey]):
		# Grown back, but never right under a captain's nose.
		var watched := false
		for i in players.size():
			var ps := player_ship(i)
			if ps != null and (ps.pos - center).length() < SECTOR * 2.2:
				watched = true
		if not watched:
			mined.erase(mkey)
	if not sectors[sc].get("rocks", false) and not mined.has(mkey):
		sectors[sc]["rocks"] = true
		_spawn_rocks(sc, center)
	if arena:
		return
	if not sectors[sc].get("mines", false):
		sectors[sc]["mines"] = true
		if has_minefield(sc):
			_spawn_mines(sc, center)
	if center.length() < SAFE_RADIUS + 600.0:
		return
	# In rooms, only sectors whose middle lies inside a bubble hold ships.
	if rooms_on and not SimRooms.inside(center, 100.0):
		return
	# The Dreadnought's waters hold only the Dreadnought and its escort.
	if not boss_defeated and (center - boss_pos).length() < 2700.0:
		return
	var sec: Dictionary = sectors.get(sc, {"state": "idle", "visits": 0, "ids": [], "until": 0})
	sectors[sc] = sec
	if sec.state == "active":
		return
	if sec.state == "cleared" and tick < int(sec.until):
		return
	# A swept room stays swept while anyone is still in it.
	if rooms_on and bool(room_visit.get(SimRooms.key(SimRooms.room_of(center)), {}).get("done", false)):
		return
	if not sec.ids.is_empty():
		return
	var ck := "%d,%d" % [sc.x, sc.y]
	var book: Dictionary = crews.get(ck, {})
	if not book.is_empty() and (book.dead as Array).size() >= int(book.n):
		# Every ship it ever held is dead: it stays empty.
		sec.state = "cleared"
		sec.until = tick + int(SECTOR_RESPAWN * TICK_RATE)
		return
	sec.visits += 1
	# The same roll every time: a sector holds the crew it held the first time.
	var srng := SimRng.new(SimRng.hash3(seed_value, sc.x, sc.y) ^ 7919)
	var tier := danger_at(center)
	var n := 1 + srng.range_i(0, 1 + int(tier / 2.0))
	if tier < 1.0:
		n = 1
	elif tier < 1.5:
		n = 1 if srng.chance(0.8) else 2
	n = mini(n, 3)
	# Some sectors are empty space (more of them near home).
	var empty := 0.3 if tier >= 1.5 else (0.45 if tier >= 1.0 else 0.55)
	# A green crew (no kills yet to speak of) meets lone, smaller ships near home
	# (as it was when the sector was first filled).
	var green := bool(book.g) if not book.is_empty() else (_green() and tier < 2.0)
	if green:
		n = mini(n, 1)
		empty = maxf(empty, 0.5)
	if rooms_on:
		match SimRooms.theme(self, SimRooms.room_of(center)):
			"nest":
				n = mini(n + 1, 4)
				empty *= 0.3
			"quiet":
				empty = 0.85
			"belt", "ice":
				empty = minf(empty + 0.15, 0.9)
	if srng.chance(empty):
		n = 0
	if has_graveyard(sc):
		n = mini(n, 1)
	sec.ids = []
	var faction := faction_at(sc)
	var ace := _ace_lair(sc)
	if ace >= 0:
		n = mini(n, 1)
		_spawn_ace(ace, srng, faction, sc)
		sec.ids.append(ships[ships.size() - 1].id)
	elif has_fort(sc) and not SimOutposts.alive(self, sc):
		n = mini(n, 0 if green else 2)
		sec.ids.append(SimOutposts.spawn(self, sc, srng, faction).id)
	# Nearest home only scavengers work; a band out, packs of them (one armed) share
	# the space with lone raiders.
	var den := SimScavengers.den(self, sc)
	if den >= 0:
		# One gate out: a room holds a single den (one cache, a handful of
		# scavengers) in its middle sector, and no raiders while the danger is low.
		if den == 1 and ace < 0 and not has_fort(sc) and not has_graveyard(sc):
			sec.ids.append_array(SimScavengers.spawn_pack(self, sc, srng, tier, tier >= SimScavengers.BAND, SimScavengers.DEN_CREW))
			n = 0
		elif tier < SimScavengers.BAND:
			n = 0
	else:
		var scav := tier < SimScavengers.BAND or (tier < SimScavengers.ARMED_BAND and srng.chance(0.5))
		if scav and ace < 0 and not has_fort(sc) and not has_graveyard(sc):
			var count := 1 + srng.range_i(0, 1 if green else 2)
			if n == 0 and srng.chance(0.4):
				count = 0
			if count > 0:
				sec.ids.append_array(SimScavengers.spawn_pack(self, sc, srng, tier, tier >= SimScavengers.BAND, count))
			n = 0
	for i in n:
		var role := "hauler" if srng.chance(0.12) else "raider"
		var budget := int(enemy_budget(tier) * srng.range_f(0.85, 1.15))
		if green:
			budget = int(budget * 0.75)
		if role == "hauler":
			budget = int(budget * 0.8)
		var design := EnemyDesigner.build(srng, budget, tier, role, faction)
		var at := center + Vector2(srng.range_f(-550.0, 550.0), srng.range_f(-550.0, 550.0))
		var s := _spawn_enemy(design, at, role, tier, sc)
		s.faction = faction
		s.ai.pref = float(s.ai.pref) * float(EnemyDesigner.FACTIONS[faction].pref)
		if role == "hauler":
			s.scrap = int(15.0 + tier * 12.0)
		s.blueprint = _pick_blueprint(srng, design, tier, role)
		sec.ids.append(s.id)
	# Now and then a derelict drifts here: no crew, but salvage (and maybe plans) aboard.
	# A graveyard holds a handful, picked over by a scavenger or two.
	var wrecks := 0
	if has_graveyard(sc):
		wrecks = 3 + srng.range_i(0, 2)
	elif srng.chance(0.14):
		wrecks = 1
	for wi in wrecks:
		var wbudget := int((40.0 + tier * 45.0) * srng.range_f(0.8, 1.2))
		var wd := EnemyDesigner.build(srng, wbudget, tier, "raider")
		var wat := center + Vector2(srng.range_f(-600.0, 600.0), srng.range_f(-600.0, 600.0))
		if wat.length() > SAFE_RADIUS + 300.0 and rock_at(wat, 80.0) == null:
			var wr := _spawn_enemy(wd, wat, "wreck", tier, sc)
			wr.ai = {"spin": srng.range_f(-0.25, 0.25)}
			wr.vel = VMath.rotate(Vector2(0, -1), srng.range_f(0.0, 6.28)) * srng.range_f(5.0, 25.0)
			wr.energy = 0.0
			for c in wr.cells:
				wr.cells[c].hp = float(wr.cells[c].max) * srng.range_f(0.3, 0.85)
			wr.scrap = int(10.0 + tier * 9.0)
			wr.blueprint = _pick_blueprint(srng, wd, tier + 0.5, "hauler")
			wr.slot = 1000 + wi
			sec.ids.append(wr.id)
			n += 1
	# Number the crew; the first time, write it down; after that, leave out the dead.
	var slots := 0
	for id in sec.ids:
		var cs := get_ship(int(id))
		if cs != null and cs.slot < 0:
			cs.slot = slots
			slots += 1
	if book.is_empty():
		book = {"g": green, "n": slots + wrecks, "dead": []}
		crews[ck] = book
	for id in sec.ids.duplicate():
		var cs := get_ship(int(id))
		if cs != null and cs.slot in (book.dead as Array):
			sec.ids.erase(id)
			_remove_ship(cs)
	sec.state = "active" if not sec.ids.is_empty() else "cleared"
	sec.until = tick + int(SECTOR_RESPAWN * TICK_RATE)


## The enemy ship under (or close to) a captain's aim point, or null.
func _assist_target(s: SimShip) -> SimShip:
	var best: SimShip = null
	var bd := INF
	for o in ships:
		if not o.alive or o.team != 1 or o.kind == "mine":
			continue
		var reach := o.radius + ASSIST_SLACK
		var d := (o.pos - s.aim).length_squared()
		if d < reach * reach and d < bd:
			bd = d
			best = o
	if best != null:
		return best
	# Sticks and thumbs aim by direction: take the enemy closest to the aim line.
	var dir := s.aim - s.pos
	if dir.length_squared() < 1.0:
		return null
	dir = dir.normalized()
	var best_dot := 0.985
	for o in ships:
		if not o.alive or o.team != 1 or o.kind == "mine":
			continue
		var to := o.pos - s.pos
		var dist := to.length()
		if dist > 800.0 or dist < 1.0:
			continue
		var dt := dir.dot(to / dist)
		if dt > best_dot:
			best_dot = dt
			best = o
	return best


## A new campaign's first few kills come easier: fewer, smaller, less watchful ships near home.
func _green() -> bool:
	return not arena and int(totals.kills) < GREEN_KILLS


## A sector's crew member killed or towed off: it never comes back.
func _crew_gone(s: SimShip) -> void:
	if s.slot < 0:
		return
	var book: Dictionary = crews.get("%d,%d" % [s.sector.x, s.sector.y], {})
	if not book.is_empty() and not (s.slot in (book.dead as Array)):
		(book.dead as Array).append(s.slot)


## Some deeper sectors hold an outpost (see SimOutposts).
func has_fort(sc: Vector2i) -> bool:
	return SimOutposts.exists(self, sc)


## A few sectors out past the Low band are ship graveyards: old battles left a
## handful of derelicts drifting there, worth towing home.
func has_graveyard(sc: Vector2i) -> bool:
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SECTOR
	if rooms_on:
		return SimRooms.inside(center, 100.0) and SimRooms.theme(self, SimRooms.room_of(center)) == "graveyard" \
			and SimRng.hash3(seed_value ^ 0x6A7E, sc.x, sc.y) % 2 == 0
	if danger_at(center) < 1.3 or (center - boss_pos).length() < 3200.0 or has_fort(sc) or has_minefield(sc):
		return false
	for p in ace_pos:
		if (p - center).length() < SECTOR:
			return false
	return SimRng.hash3(seed_value ^ 0x6A7E, sc.x, sc.y) % 11 == 0


## Some sectors past the Guarded band are sown with proximity mines.
func has_minefield(sc: Vector2i) -> bool:
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SECTOR
	if rooms_on:
		return SimRooms.inside(center, 100.0) and SimRooms.theme(self, SimRooms.room_of(center)) == "mines"
	if danger_at(center) < 1.8 or (center - boss_pos).length() < 3200.0 or has_fort(sc):
		return false
	for p in ace_pos:
		if (p - center).length() < SECTOR:
			return false
	return SimRng.hash3(seed_value ^ 0x313E, sc.x, sc.y) % 8 == 0


func _spawn_mines(sc: Vector2i, center: Vector2) -> void:
	var srng := SimRng.new(SimRng.hash3(seed_value ^ 0x313F, sc.x, sc.y))
	var n := 6 + srng.range_i(0, 4)
	for i in n:
		var at := center + Vector2(srng.range_f(-750.0, 750.0), srng.range_f(-750.0, 750.0))
		if rock_at(at, 40.0) != null:
			continue
		var m := _spawn_ship({Vector2i(0, 0): "mine"}, at, Vector2(0, -1), 1, "mine")
		m.sector = sc
		m.home = at
		m.tier = danger_at(center)
		m.ai = {"target": -1, "pref": 0.0, "range": 0.0, "orbit": 1.0}


## A mine idles where it was sown; when a captain (or a drone) comes close it lunges
## and goes off on contact.
func _mine_ai(s: SimShip) -> void:
	s.clear_controls()
	# A laid mine's charge runs down: it goes off where it sits.
	if int(s.ai.get("ttl", 1 << 40)) < tick:
		_pop_laid_mine(s)
		return
	var best: SimShip = null
	var bd := 190.0 * 190.0
	for o in ships:
		if o.alive and o.team == 0:
			var d := (o.pos - s.pos).length_squared() - o.radius * o.radius
			if d < bd:
				bd = d
				best = o
	if best == null:
		s.vel = s.vel * 0.96 + (s.home - s.pos) * 0.002
		return
	var to := best.pos - s.pos
	if s.ai.has("ttl"):
		# Laid mines don't lunge: they drift where they were dropped and arm after a moment.
		s.vel *= 0.98
		if int(s.ai.ttl) - tick > int(38.5 * TICK_RATE):
			return
	else:
		s.vel = s.vel.move_toward(to.normalized() * 300.0, 600.0 * DT)
	if to.length() < best.radius * 0.8 + 20.0 and s.cells.has(Vector2i.ZERO):
		if s.ai.has("ttl"):
			_pop_laid_mine(s)
		else:
			_destroy_cell(s, Vector2i.ZERO, s.id)


## A laid mine carries a lighter charge than a minefield's, and spares raiders.
func _pop_laid_mine(s: SimShip) -> void:
	pending_blasts.append([s.pos, 60.0, 26.0, 1, s.id])
	events.append({"t": "explode", "pos": s.pos, "size": 1.5, "team": 1})
	_remove_ship(s)


## Describes a station job for the HUD and the shipyard (see SimContracts).
static func contract_text(c: Dictionary) -> String:
	return SimContracts.text(c)


## A fat hold is noisy: every ten seconds, a captain hauling plenty of scrap through
## dangerous space may draw raiders who come straight for them.
const HUNTER_SECTOR := Vector2i(999998, 999998)


func _cargo_hunters() -> void:
	var hunters := 0
	for o in ships:
		if o.alive and o.sector == HUNTER_SECTOR:
			hunters += 1
	for i in players.size():
		var s := player_ship(i)
		if s == null or hunters >= 3:
			continue
		var tier := danger_at(s.pos)
		var worth := (60.0 + 30.0 * tier) * (1.6 if difficulty == 0 else 1.0)
		if tier < 1.0 or float(s.scrap) < worth:
			continue
		if not rng.chance(clampf(float(s.scrap) / (worth * 6.0), 0.12, 0.45)):
			continue
		var sc := Vector2i(int(floor(s.pos.x / SECTOR)), int(floor(s.pos.y / SECTOR)))
		var faction := faction_at(sc)
		var dir := VMath.rotate(Vector2(0, -1), rng.range_f(0.0, 6.28))
		var n := 1 if tier < 2.0 else 2
		for k in n:
			if hunters >= 3:
				break
			var design := EnemyDesigner.build(rng, int(enemy_budget(tier) * 0.9), tier, "raider", faction)
			var at := s.pos + VMath.rotate(dir, 0.25 * float(k)) * 1500.0
			if rooms_on:
				# They come through one of the room's gates.
				var e := SimRooms.entry(self, SimRooms.room_of(s.pos), rng)
				at = e[0] + VMath.right_of(e[1]) * 90.0 * float(k)
			if at.length() < SAFE_RADIUS + 200.0 or rock_at(at, 60.0) != null:
				continue
			var h := _spawn_enemy(design, at, "raider", tier, HUNTER_SECTOR)
			h.faction = faction
			h.ai["target"] = s.id
			h.ai["hunt"] = true
			hunters += 1
		events.append({"t": "hunters", "player": i, "pos": s.pos + dir * 1500.0})


## The living ace whose lair is in this sector, or -1.
func _ace_lair(sc: Vector2i) -> int:
	for i in ace_pos.size():
		if i in aces_dead:
			continue
		var p := ace_pos[i]
		if Vector2i(int(floor(p.x / SECTOR)), int(floor(p.y / SECTOR))) == sc:
			for o in ships:
				if o.ace == i:
					return -1
			return i
	return -1


func _spawn_ace(i: int, srng: SimRng, faction: String, sc: Vector2i) -> void:
	var tier: float = ACES[i].tier
	var design := EnemyDesigner.build(srng, int(enemy_budget(tier) * 2.0), tier + 0.5, "raider", faction)
	var s := _spawn_enemy(design, ace_pos[i], "raider", tier + 0.8, sc)
	s.faction = faction
	s.ace = i
	s.name = ACES[i].name
	s.ai.pref = float(s.ai.pref) * float(EnemyDesigner.FACTIONS[faction].pref)
	for c in s.cells:
		s.cells[c].hp = float(s.cells[c].hp) * 1.25
		s.cells[c].max = float(s.cells[c].max) * 1.25
	s.scrap = int(60.0 + 45.0 * tier)
	var options: Array = []
	for id in EnemyDesigner.parts_for_tier(tier + 1.0):
		if id in Parts.ORDER and not (id in unlocks) and not (id in banned):
			options.append(id)
	if options.is_empty():
		s.scrap = int(s.scrap * 1.5)
	else:
		s.blueprint = srng.pick(options)


## A part the crew hasn't unlocked yet that this ship could carry plans for.
## Raiders carry plans for parts they are built from; haulers carry plans in their holds.
func _pick_blueprint(srng: SimRng, design: Dictionary, tier: float, role: String) -> String:
	if not srng.chance(0.6 if role == "hauler" else 0.3):
		return ""
	var options: Array = []
	for c in design:
		var id: String = design[c]
		if id in Parts.ORDER and not (id in unlocks) and not (id in options) and not (id in banned):
			options.append(id)
	if options.is_empty() and (role == "hauler" or srng.chance(0.4)):
		for id in EnemyDesigner.parts_for_tier(tier + (0.5 if role == "hauler" else 0.0)):
			if id in Parts.ORDER and not (id in unlocks) and not (id in banned):
				options.append(id)
	if options.is_empty():
		return ""
	return srng.pick(options)


func _spawn_boss() -> void:
	var srng := SimRng.new(SimRng.hash3(seed_value, 777, 777 + boss_level))
	var s := _spawn_enemy(EnemyDesigner.dreadnought(boss_level), boss_pos, "boss", 6.0, Vector2i(999999, 999999))
	s.name = boss_name(boss_level)
	# Capital-ship plating: every part is much tougher than its small-ship version,
	# and each new Dreadnought is tougher than the last.
	var plating := boss_plating * (1.0 + 0.25 * float(boss_level))
	for c in s.cells:
		s.cells[c].hp = float(s.cells[c].hp) * plating
		s.cells[c].max = float(s.cells[c].max) * plating
	s.ai.pref = 420.0
	s.scrap = 500 + 300 * boss_level
	# Big guns are slow to track: aim like a mid-tier crew (sharper every time).
	s.tier = 3.0 + 0.2 * float(boss_level)
	boss_id = s.id
	var hp0 := 0.0
	for c in s.cells:
		hp0 += float(s.cells[c].max)
	s.ai["hp0"] = hp0
	s.ai["phase"] = 0
	var escorts := mini(2 + (boss_level + 1) / 2, 4)
	for i in escorts:
		var ed := EnemyDesigner.build(srng, 110 + 25 * boss_level, 3.0 + 0.5 * float(boss_level), "raider", "bastion")
		var at := boss_pos + VMath.rotate(Vector2(0, 300), -0.9 + 1.8 * float(i) / float(maxi(escorts - 1, 1)))
		var e := _spawn_enemy(ed, at, "escort", 4.0, Vector2i(999999, 999999))
		e.faction = "bastion"
		e.home = boss_pos
	events.append({"t": "boss", "pos": boss_pos, "level": boss_level})


## A wounded Dreadnought launches fighters from its hangar: once at 60% of its
## plating, again at 30%.
func _boss_phases() -> void:
	var b := get_ship(boss_id)
	if b == null or not b.alive or not b.ai.has("hp0"):
		return
	var hp := 0.0
	for c in b.cells:
		hp += float(b.cells[c].hp)
	var frac := hp / maxf(float(b.ai.hp0), 1.0)
	var phase := int(b.ai.get("phase", 0))
	var want := 2 if frac < 0.3 else (1 if frac < 0.6 else 0)
	if want <= phase:
		return
	b.ai["phase"] = want
	var srng := SimRng.new(SimRng.hash3(seed_value, 991 + want, boss_level))
	# One fighter per phase for the first Dreadnought, two for the bigger ones.
	for i in (1 if boss_level == 0 else 2):
		var ed := EnemyDesigner.build(srng, 60 + 15 * boss_level, 2.5 + 0.4 * float(boss_level), "raider", "corsairs")
		var at := b.pos + VMath.rotate(-b.f, -0.5 + float(i)) * (b.radius + 60.0)
		var e := _spawn_enemy(ed, at, "escort", 3.5, Vector2i(999999, 999999))
		e.faction = "corsairs"
		e.home = b.pos
		e.vel = b.vel + VMath.rotate(-b.f, -0.5 + float(i)) * 220.0
		e.ai["target"] = b.ai.get("target", -1)
	events.append({"t": "boss_phase", "phase": want, "pos": b.pos, "name": b.name})


## "Dreadnought", then "Carrier Mk II", "Lancer Mk III", "Dreadnought Mk IV"...
static func boss_name(level: int) -> String:
	if level <= 0:
		return "Dreadnought"
	var numerals := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
	var cls: String = EnemyDesigner.DREADNOUGHT_NAMES[level % 3]
	return cls + " Mk " + (numerals[level] if level < numerals.size() else str(level + 1))


## Picks where the next, bigger Dreadnought waits: farther out, somewhere new.
func _next_boss() -> void:
	boss_return = -1
	boss_defeated = false
	if rooms_on:
		SimRooms.place_boss(self)
		events.append({"t": "boss_return", "pos": boss_pos, "level": boss_level})
		return
	var angle := float(SimRng.hash3(seed_value ^ 0xB055, boss_level, 1) % 6283) / 1000.0
	var dist := BOSS_DIST * minf(1.0 + 0.22 * float(boss_level), 2.2)
	boss_pos = VMath.rotate(Vector2(0, -1), angle) * dist
	# Keep clear of living aces' lairs: nothing else spawns in a Dreadnought's waters.
	for tries in 12:
		var clear := true
		for i in ace_pos.size():
			if not (i in aces_dead) and (ace_pos[i] - boss_pos).length() < 4300.0:
				clear = false
				break
		if clear:
			break
		boss_pos = VMath.rotate(boss_pos, 0.5)
	events.append({"t": "boss_return", "pos": boss_pos, "level": boss_level})


# ---------------------------------------------------------------- saving and checking

## The parts of the world that outlive a sortie (saved to disk between sessions).
## The sectors where something has been killed (the rest roll the same crew anyway).
func _crews_saved() -> Dictionary:
	var out := {}
	for k in crews:
		if not (crews[k].dead as Array).is_empty():
			out[k] = {"g": crews[k].g, "n": crews[k].n, "dead": (crews[k].dead as Array).duplicate()}
	return out


func profile() -> Dictionary:
	var designs: Array = seat_designs.duplicate(true)
	var lost: Array = seat_lost.duplicate(true)
	var credits: Array = seat_credits.duplicate()
	var wings: Array = []
	for i in players.size():
		var pl: Dictionary = players[i]
		var arr: Array = ShipDesign.to_array(pl.design, pl.get("mounts", {}))
		var la: Array = ShipDesign.to_array(pl.get("lost", {}))
		while designs.size() <= i:
			designs.append([])
		while lost.size() <= i:
			lost.append([])
		while credits.size() <= i:
			credits.append(0)
		designs[i] = arr
		lost[i] = la
		credits[i] = int(pl.get("credit", 0))
		wings.append(int(pl.get("wing", 0)))
	return {"seed": seed_value, "bank": bank, "unlocks": unlocks.duplicate(),
		"boss_defeated": boss_defeated, "designs": designs, "totals": totals.duplicate(), "difficulty": difficulty,
		"boss_level": boss_level, "boss_x": boss_pos.x, "boss_y": boss_pos.y,
		"boss_wait": maxi(boss_return - tick, 0) if boss_return >= 0 else -1,
		"aces_dead": aces_dead.duplicate(), "contract": contract.duplicate(), "contracts_done": contracts_done,
		"contract_skips": contract_skips, "forts_dead": forts_dead.duplicate(), "mined": _mined_left(), "license": license,
		"upgrades": upgrades.duplicate(), "wings": wings, "perks": perks.duplicate(), "perk_offer": perk_offer.duplicate(), "perk_credits": perk_credits,
		"lost": lost, "credits": credits, "stock": stock.duplicate(), "rooms": rooms_on, "charted": charted.duplicate(), "crews": _crews_saved()}


func load_profile(p: Dictionary) -> void:
	bank = int(p.get("bank", 0))
	var u := _arr(p, "unlocks")
	unlocks = Parts.starting_unlocks()
	for id in u:
		var pid := Parts.canon(str(id))
		if Parts.DEFS.has(pid) and not (pid in unlocks):
			unlocks.append(pid)
	stock.clear()
	var st = p.get("stock", {})
	if st is Dictionary:
		for id in st:
			if Parts.DEFS.has(Parts.canon(str(id))) and int(st[id]) > 0:
				stock[Parts.canon(str(id))] = int(st[id])
	boss_defeated = bool(p.get("boss_defeated", false))
	boss_level = int(p.get("boss_level", 1 if boss_defeated else 0))
	if p.has("boss_x"):
		boss_pos = Vector2(float(p.boss_x), float(p.boss_y))
	var wait := int(p.get("boss_wait", int(BOSS_RETURN_TIME * TICK_RATE) if boss_defeated else -1))
	boss_return = tick + wait if wait >= 0 and boss_defeated else -1
	aces_dead.clear()
	for a in _arr(p, "aces_dead"):
		if int(a) >= 0 and int(a) < ACES.size() and not (int(a) in aces_dead):
			aces_dead.append(int(a))
	contracts_done = int(p.get("contracts_done", 0))
	contract_skips = int(p.get("contract_skips", 0))
	license = clampi(int(p.get("license", 0)), 0, LICENSE_CELLS.size() - 1)
	upgrades.clear()
	for ug in _arr(p, "upgrades"):
		if UPGRADES.has(str(ug)) and not (str(ug) in upgrades):
			upgrades.append(str(ug))
	perks.clear()
	for pk in _arr(p, "perks"):
		if SimPerks.ALL.has(str(pk)) and not (str(pk) in perks):
			perks.append(str(pk))
	perk_offer.clear()
	for pk in _arr(p, "perk_offer"):
		if SimPerks.ALL.has(str(pk)) and not (str(pk) in perks) and not (str(pk) in perk_offer):
			perk_offer.append(str(pk))
	perk_credits = maxi(int(p.get("perk_credits", 0)), 1 if not perk_offer.is_empty() else 0)
	if perk_credits > 0 and perk_offer.is_empty():
		SimPerks.offer(self)
	forts_dead.clear()
	for f in _arr(p, "forts_dead"):
		forts_dead.append(str(f))
	crews.clear()
	var cp := _dict(p, "crews")
	for k in cp:
		var e = cp[k]
		if e is Dictionary and e.get("dead", null) is Array:
			var dead: Array = []
			for d in e.dead:
				dead.append(int(d))
			crews[str(k)] = {"g": bool(e.get("g", false)), "n": int(e.get("n", 0)), "dead": dead}
	mined.clear()
	var mp := _dict(p, "mined")
	for k in mp:
		mined[str(k)] = tick + maxi(int(mp[k]), 0)
	var c := _dict(p, "contract")
	var ace_ok: bool = str(c.get("kind", "")) != "ace" or (int(c.get("ace", -1)) >= 0 and int(c.get("ace", -1)) < ACES.size())
	if c.has("kind") and c.has("need") and ace_ok:
		contract = {"kind": str(c.kind), "need": int(c.need), "have": int(c.get("have", 0)), "reward": int(c.get("reward", 0)),
			"x": float(c.get("x", 0.0)), "y": float(c.get("y", 0.0)), "ace": int(c.get("ace", -1))}
		if contract.kind == "ace" and int(contract.ace) in aces_dead and int(contract.have) < int(contract.need):
			contract.have = contract.need
	else:
		SimContracts.post(self)
	difficulty = clampi(int(p.get("difficulty", 1)), 0, 2)
	var designs := _arr(p, "designs")
	seat_designs = []
	for d in designs.slice(0, 4):
		seat_designs.append(d.duplicate(true) if d is Array else [])
	for i in mini(designs.size(), players.size()):
		var d := ShipDesign.from_array(designs[i] if designs[i] is Array else [])
		if not d.is_empty():
			players[i].design = d
			players[i]["mounts"] = ShipDesign.mounts_from_array(designs[i])
			players[i]["credit"] = 0
	seat_lost = []
	for d in _arr(p, "lost").slice(0, 4):
		seat_lost.append(d.duplicate(true) if d is Array else [])
	seat_credits = []
	for cr in _arr(p, "credits").slice(0, 4):
		seat_credits.append(maxi(int(cr), 0))
	for i in players.size():
		if i < seat_lost.size():
			players[i]["lost"] = ShipDesign.from_array(seat_lost[i])
		if i < seat_credits.size():
			players[i]["credit"] = mini(seat_credits[i], ShipDesign.cost(players[i].design))
	var wings := _arr(p, "wings")
	for i in mini(wings.size(), players.size()):
		players[i]["wing"] = 0 if arena else maxi(int(wings[i]), 0)
	var t := _dict(p, "totals")
	for k in totals:
		totals[k] = int(t.get(k, 0))
	for k in ["rooms", "rooms_cleared", "deepest_ring"]:
		if t.has(k):
			totals[k] = int(t[k])
	charted.clear()
	var ch := _dict(p, "charted")
	for k in ch:
		if SimRooms.exists(SimRooms.from_key(str(k))):
			charted[str(k)] = clampi(int(ch[k]), 0, 3)
	if p.get("arena", false):
		SimArena.setup(self)


## A campaign's space is in rooms (unless its save says it predates them and wants
## the open plane: none do yet, so every campaign gets rooms). Call after load_profile.
func use_rooms(p: Dictionary = {}) -> void:
	if arena or not bool(p.get("rooms", true)):
		return
	SimRooms.enable(self)


## Cleared rock fields and how many ticks each has left to grow back (for the save).
func _mined_left() -> Dictionary:
	var out := {}
	for k in mined:
		if int(mined[k]) > tick:
			out[k] = int(mined[k]) - tick
	return out


## A save's list or table, or an empty one if the save holds something else there.
static func _arr(p: Dictionary, key: String) -> Array:
	var v = p.get(key, [])
	return v if v is Array else []


static func _dict(p: Dictionary, key: String) -> Dictionary:
	var v = p.get(key, {})
	return v if v is Dictionary else {}


## A digest of everything that matters, to compare two runs (or two peers online).
func state_hash() -> String:
	var buf := PackedFloat64Array()
	buf.append(float(tick))
	buf.append(float(bank))
	buf.append(float(next_id))
	buf.append(float(difficulty))
	buf.append(float(boss_level))
	buf.append(float(boss_return))
	buf.append(float(aces_dead.size()))
	buf.append(float(contracts_done + contract_skips * 1000))
	buf.append(float(forts_dead.size()))
	buf.append(float(crews.size()))
	buf.append(float(mined.size()))
	buf.append(float(license))
	buf.append(float(upgrades.size()))
	var ph := perk_credits
	for pk in perks:
		ph = ph * 7 + SimPerks.ORDER.find(pk) + 1
	for pk in perk_offer:
		ph = ph * 7 + SimPerks.ORDER.find(pk) + 11
	buf.append(float(ph))
	buf.append(float(distress_next))
	buf.append(float(raid_next))
	buf.append(float(wave * 100 + lives))
	buf.append(float(wave_next))
	buf.append(float(banned.size()))
	buf.append(float(contract.get("have", 0)))
	for s in ships:
		buf.append(float(s.id))
		buf.append(s.pos.x)
		buf.append(s.pos.y)
		buf.append(s.vel.x)
		buf.append(s.vel.y)
		buf.append(s.f.x)
		buf.append(s.f.y)
		buf.append(s.energy)
		buf.append(s.shield)
		buf.append(float(s.cells.size() + 1000 * (s.tow + 1)))
		for c in s.cells:
			buf.append(float(s.cells[c].hp))
	for sh in shots:
		buf.append(sh.pos.x)
		buf.append(sh.pos.y)
	for p in pickups:
		buf.append(p.pos.x)
		buf.append(p.pos.y)
	for rk in rocks:
		buf.append(rk.pos.x)
		buf.append(rk.hp)
	buf.append(float(rng.state))
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(buf.to_byte_array())
	return ctx.finish().hex_encode()


# ---------------------------------------------------------------- asteroids

## The faction that holds a sector: neighbouring sectors tend to agree (regions of
## 3x3 sectors share an owner), and deeper space belongs to tougher crews.
func faction_at(sc: Vector2i) -> String:
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SECTOR
	var options := EnemyDesigner.factions_at(danger_at(center))
	if options.is_empty():
		return "scrappers"
	var region := SimRng.hash3(seed_value ^ 0xFAC7, int(floor(sc.x / 3.0)), int(floor(sc.y / 3.0)))
	if rooms_on:
		# One crew holds a whole room.
		var rr := SimRooms.room_of(center)
		region = SimRng.hash3(seed_value ^ 0xFAC7, rr.x, rr.y)
	return options[region % options.size()]


const STORM_GEN := 0.6
const STORM_SHIELD_DRAIN := 0.5

## Nebulae: patches of dust and gas a few sectors wide, out past the calm band.
## Inside one, sensors are half-blind for everyone: raiders spot you late, and your
## radar is short. Fixed by the seed, like the factions.
func nebula_at(sc: Vector2i) -> bool:
	if arena:
		return false
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SECTOR
	if rooms_on:
		return SimRooms.theme(self, SimRooms.room_of(center)) == "nebula"
	if danger_at(center) < 1.2:
		return false
	var region := SimRng.hash3(seed_value ^ 0x9EB, int(floor(sc.x / 2.0)), int(floor(sc.y / 2.0)))
	return region % 100 < 16


func nebula_at_pos(p: Vector2) -> bool:
	return nebula_at(Vector2i(int(floor(p.x / SECTOR)), int(floor(p.y / SECTOR))))


## Ion storms: rarer banks of charged gas from the Moderate band out. Inside one,
## shield bubbles bleed away and won't hold, and reactors run at 60%: everyone's,
## Bastion's shielded hulls included. Never on top of a nebula. Fixed by the seed.
func storm_at(sc: Vector2i) -> bool:
	if arena:
		return false
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SECTOR
	if rooms_on:
		return SimRooms.theme(self, SimRooms.room_of(center)) == "storm"
	if danger_at(center) < 2.0 or nebula_at(sc):
		return false
	var region := SimRng.hash3(seed_value ^ 0x51F7, int(floor(sc.x / 2.0)), int(floor(sc.y / 2.0)))
	return region % 100 < 10


func storm_at_pos(p: Vector2) -> bool:
	return storm_at(Vector2i(int(floor(p.x / SECTOR)), int(floor(p.y / SECTOR))))


## Scatters this sector's asteroid field (if it has one). The layout comes from the
## sector alone, so a field looks the same every time it is rebuilt.
func _spawn_rocks(sc: Vector2i, center: Vector2) -> void:
	var tier := danger_at(center)
	var placed: Array[SimRock] = []
	var theme := SimRooms.theme(self, SimRooms.room_of(center)) if rooms_on else ""
	# Strays: loose rocks scattered through most of space, so going fast is a gamble.
	var drng := SimRng.new(SimRng.hash3(seed_value ^ 0x57A4, sc.x, sc.y))
	if drng.chance(0.85):
		for i in drng.range_i(4, 9):
			var r := drng.range_f(18.0, 36.0)
			var at := center + Vector2(drng.range_f(-SECTOR * 0.5, SECTOR * 0.5), drng.range_f(-SECTOR * 0.5, SECTOR * 0.5))
			var look := drng.range_i(0, 1 << 20)
			if at.length() < SAFE_RADIUS + 150.0 + r or (rooms_on and not SimRooms.inside(at, r + 30.0)):
				continue
			if not boss_defeated and (at - boss_pos).length() < 360.0:
				continue
			placed.append(_add_rock(at, r, look, sc, tier))
	var srng := SimRng.new(SimRng.hash3(seed_value ^ 0x5eed, sc.x, sc.y))
	var field_chance: float = {"belt": 1.0, "ice": 0.9, "quiet": 0.2, "nest": 0.4}.get(theme, 0.6)
	if not srng.chance(field_chance):
		return
	var field := center + Vector2(srng.range_f(-450.0, 450.0), srng.range_f(-450.0, 450.0))
	var n := srng.range_i(8, 18)
	if theme == "belt":
		n += 8
	# One field in eight is veined with metal (decided apart from the layout).
	var rich := SimRng.hash3(seed_value ^ 0x60D, sc.x, sc.y) % (3 if theme == "belt" else 8) == 0
	# One in four of the rest is dirty ice: reaction mass for whoever breaks it.
	var ice := not rich and (theme == "ice" or SimRng.hash3(seed_value ^ 0x1CE, sc.x, sc.y) % 4 == 0)
	for i in n:
		var u := srng.rand_float()
		var r := 22.0 + (ROCK_MAX_R - 22.0) * u * u
		var at := field + Vector2(srng.range_f(-480.0, 480.0), srng.range_f(-480.0, 480.0))
		var look := srng.range_i(0, 1 << 20)
		if at.length() < SAFE_RADIUS + 150.0 + r or (rooms_on and not SimRooms.inside(at, r + 30.0)):
			continue
		if not boss_defeated and (at - boss_pos).length() < 360.0:
			continue
		var clash := false
		for o in placed:
			# Gaps are either wide enough to fly through or closed: no wedges.
			if (o.pos - at).length() < o.radius + r + 130.0:
				clash = true
				break
		if clash:
			continue
		var rk := _add_rock(at, r, look, sc, tier)
		rk.rich = rich
		rk.ice = ice
		placed.append(rk)


func _add_rock(at: Vector2, r: float, look: int, sc: Vector2i, tier: float) -> SimRock:
	var rk := SimRock.new()
	rk.id = next_id
	next_id += 1
	rk.pos = at
	rk.radius = r
	rk.max_hp = SimRock.hp_for(r)
	rk.hp = rk.max_hp
	rk.look = look
	rk.sector = sc
	rk.tier = tier
	rocks.append(rk)
	_rocks_dirty = true
	return rk


func _damage_rock(rk: SimRock, dmg: float, at: Vector2, source: int) -> void:
	if not rk.alive:
		return
	rk.hp -= dmg
	events.append({"t": "rock_hit", "pos": at, "rock": rk.id})
	if rk.hp > 0.0:
		return
	rk.alive = false
	_rocks_dirty = true
	_broken_sectors[rk.sector] = true
	events.append({"t": "rock_break", "pos": rk.pos, "radius": rk.radius, "rock": rk.id})
	# Rocks pay a little, and only once in a while: enough to fit out a first ship, no more.
	var value := maxi(1, int(rk.radius / ROCK_SCRAP_R * (1.0 + rk.tier * 0.15) * (2.5 if rk.rich else 1.0)))
	var src := get_ship(source)
	if src != null and src.kind == "player":
		if rk.ice:
			_drop_ice(rk.pos, int(rk.radius * ICE_PER_R))
		else:
			# A rock comes apart gently: its chunks drift off slower than a wreck's.
			_drop_scrap(rk.pos, Vector2.ZERO, value, 5.0, 25.0)
	if src != null and src.team == 0 and contract.get("kind", "") == "rocks":
		SimContracts.progress(self, 1)
	if rk.radius >= 45.0:
		var parts := 2 if rk.radius < 70.0 else 3
		var base := rng.range_f(0.0, 6.28)
		for i in parts:
			var cr := rk.radius * rng.range_f(0.45, 0.58)
			var off := VMath.rotate(Vector2(0, -1), base + 6.283 * float(i) / float(parts)) * (rk.radius - cr * 0.6)
			_rock_spawns.append([rk.pos + off, cr, (rk.look * 31 + i * 977) & 0xFFFFF, rk.sector, rk.tier, rk.rich, rk.ice])
	_rocks_changed = true


## Applies the step's rock splits and removals (deferred so loops over rocks stay valid).
func _flush_rocks() -> void:
	if not _rocks_changed:
		return
	_rocks_changed = false
	_compact_rocks()
	for r in _rock_spawns:
		var nr := _add_rock(r[0], r[1], r[2], r[3], r[4])
		nr.rich = r[5]
		nr.ice = r[6]
	_rock_spawns.clear()
	# A field broken down to nothing stays gone for a while, even across a save.
	for sc in _broken_sectors:
		var left := false
		for rk in rocks:
			if rk.sector == sc:
				left = true
				break
		if not left:
			mined["%d,%d" % [sc.x, sc.y]] = tick + int(REGROW_MIN * 60.0 * TICK_RATE)
			if sectors.has(sc):
				sectors[sc]["rocks"] = false
	_broken_sectors.clear()


func _compact_rocks() -> void:
	var keep: Array[SimRock] = []
	for rk in rocks:
		if rk.alive:
			keep.append(rk)
	rocks = keep
	_rocks_dirty = true


func _rebuild_rock_grid() -> void:
	rock_grid.clear()
	for i in rocks.size():
		var rk := rocks[i]
		var lo := Vector2i(int(floor((rk.pos.x - rk.radius) / ROCK_CELL)), int(floor((rk.pos.y - rk.radius) / ROCK_CELL)))
		var hi := Vector2i(int(floor((rk.pos.x + rk.radius) / ROCK_CELL)), int(floor((rk.pos.y + rk.radius) / ROCK_CELL)))
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var k := Vector2i(x, y)
				if not rock_grid.has(k):
					rock_grid[k] = []
				rock_grid[k].append(i)
	_rocks_dirty = false


## The rock covering a point (grown by pad), or null.
func rock_at(p: Vector2, pad: float = 0.0) -> SimRock:
	if rocks.is_empty():
		return null
	if _rocks_dirty:
		_rebuild_rock_grid()
	var k := Vector2i(int(floor(p.x / ROCK_CELL)), int(floor(p.y / ROCK_CELL)))
	var bucket = rock_grid.get(k)
	if bucket == null:
		return null
	for i in bucket:
		var rk := rocks[i]
		var r := rk.radius + pad
		if rk.alive and (rk.pos - p).length_squared() < r * r:
			return rk
	return null


## Rocks whose circles come within reach of a circle at p.
func rocks_near(p: Vector2, reach: float) -> Array[SimRock]:
	var out: Array[SimRock] = []
	if rocks.is_empty():
		return out
	if _rocks_dirty:
		_rebuild_rock_grid()
	var lo := Vector2i(int(floor((p.x - reach) / ROCK_CELL)), int(floor((p.y - reach) / ROCK_CELL)))
	var hi := Vector2i(int(floor((p.x + reach) / ROCK_CELL)), int(floor((p.y + reach) / ROCK_CELL)))
	var seen := {}
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var bucket = rock_grid.get(Vector2i(x, y))
			if bucket == null:
				continue
			for i in bucket:
				if seen.has(i):
					continue
				seen[i] = true
				var rk := rocks[i]
				var r := rk.radius + reach
				if rk.alive and (rk.pos - p).length_squared() < r * r:
					out.append(rk)
	return out


## Bends a desired heading away from rocks just ahead, for AI and bot pilots.
func steer_around_rocks(p: Vector2, radius: float, want: Vector2) -> Vector2:
	var near := rocks_near(p, radius + 140.0)
	if near.is_empty():
		return want
	var out := want
	for rk in near:
		var rel := rk.pos - p
		var d := rel.length()
		if d < 1.0 or rel.dot(want) <= 0.0:
			continue
		var clear := rk.radius + radius + 140.0
		var w := clampf((clear - d) / 140.0, 0.0, 1.5)
		# Slide past on whichever side the rock is not.
		var side := VMath.right_of(want) if VMath.side(want, rel) < 0.0 else -VMath.right_of(want)
		out += side * w - rel / d * w * 0.5
	return out.normalized() if out.length_squared() > 0.0001 else want


## Ships bounce off rocks; hitting one hard breaks the part that struck it.
func _rock_collisions() -> void:
	if rocks.is_empty():
		return
	for s in ships:
		# Outposts are anchored: a rock that drifts into one just grinds against it.
		if not s.alive or s.kind == "outpost":
			continue
		var near := rocks_near(s.pos, s.radius)
		for rk in near:
			var best_pen := 0.0
			var best_cell := Vector2i.ZERO
			var best_n := Vector2.ZERO
			for c in s.cells:
				var cw := s.cell_world(c)
				var rel := cw - rk.pos
				var d := rel.length()
				var pen := rk.radius + Parts.CELL * 0.5 - d
				if pen > best_pen:
					best_pen = pen
					best_cell = c
					best_n = rel / maxf(d, 0.001)
			if best_pen <= 0.0:
				continue
			s.pos += best_n * best_pen
			var vn := s.vel.dot(best_n)
			if vn < 0.0:
				s.vel -= best_n * vn * 1.4
				if -vn > ROCK_SAFE + 30.0:
					var dmg := (vn * vn - ROCK_SAFE * ROCK_SAFE) * ROCK_DAMAGE
					var prow: bool = Parts.get_def(s.cells[best_cell].id).get("ram", false)
					_damage_cell(s, best_cell, dmg * (0.25 if prow else 1.0), "ram", -1, s.cell_world(best_cell))
					if prow:
						dmg *= 3.0
					_damage_rock(rk, dmg * 2.0, rk.pos + best_n * rk.radius, s.id)
					events.append({"t": "bump", "pos": rk.pos + best_n * rk.radius, "ship": s.id})
