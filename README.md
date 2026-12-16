# Battleships

Build a warship out of parts, fly it into the dark, and shoot other ships apart one
part at a time. Every part you knock off is scrap. Haul the scrap home, dock, and
rebuild a bigger ship. The farther you fly from the station, the tougher (and richer)
it gets. A Dreadnought waits about 9 km out. Kill it to win the campaign, and then
the next, bigger one.

Made with Godot 4.7 in GDScript. It runs on the desktop and in the browser, on phones
and tablets too. Up to four captains can play together online.

**Play it:** once GitHub Pages is switched on for this repository (Settings → Pages →
Source: GitHub Actions), every push to `master` publishes the browser build to
https://tharmoth.github.io/battleships/. Until then, each CI run keeps the build as a
downloadable artifact (see [Web build](#web-build)), or run it from source with Godot 4.7.

| | |
|---|---|
| ![Title screen](docs/screenshots/title.jpg) | ![Flying past a ringed gas giant](docs/screenshots/flight.jpg) |
| ![Leaving Kestrel-9 with an escorted freighter](docs/screenshots/escort.jpg) | ![The shipyard](docs/screenshots/shipyard.jpg) |
| ![Inside an ion storm: shields fail for everyone](docs/screenshots/storm.jpg) | ![A hired wingman joins a fight with a Bastion gunship](docs/screenshots/wingman.jpg) |

## Playing

The default keys follow ΔV: Rings of Saturn, the benchmark for this kind of game.
W/S/A/D are the thrusters themselves and the main engine is its own key, and the
mouse flies the helm: click to target, drag to set a velocity, hold the right
button to point the ship.

| Action | Keyboard and mouse (ΔV layout) | Gamepad |
|---|---|---|
| Thrusters: ahead, astern, to port, to starboard | W / S / A / D | Left stick (the ship flies the way you push) |
| Turn (the ship keeps spinning unless a gyro holds it: tap the other way to stop) | Q / E, or the Left / Right arrows | |
| Main engine (pushes ahead only) | Shift | |
| Afterburner (uses energy and 1.5x fuel per m/s) | Ctrl | Left trigger |
| Aim | Mouse | Right stick |
| Fire | Space | Right trigger |
| Target: lock the flight computer on a chunk, rock or wreck (match its drift, face it). Locked, W closes in (a chunk goes into the intake at a safe speed, then the lock moves to the next), S backs off, A/D circle | Left click it; or F, R or the middle button on what's under the mouse | LB (nearest chunk) |
| Set a velocity and hold it (the arrow is one second of flight; a tiny drag stops). Start the drag on a chunk, rock or ship to set it against that thing: it keeps pace, never closes faster than it can brake, and you end up facing it | Left-drag | |
| Point the ship (the bow follows the mouse while held) | Right button | |
| Raise / lower the speed the computer holds | Up / Down arrows | |
| Stop and hold still (any thruster key takes over) | X | B |
| Dock (inside the dashed docking ring) | G | A |
| Pause / menu | Esc or P | Start |
| Star map (click it to set a waypoint) | Tab | Back |
| Ping a spot for your crew (co-op) | V (at the mouse) | Right stick click (ahead) |
| Cut a tow line loose | T | Y |
| Cutting torch on a hulk (hold) | B | RB |
| Autopilot: to your waypoint, or home to dock (move to take over) | H | X |
| Zoom | Mouse wheel | |
| Mute | F2 | |
| Hide the HUD (photo mode) | F9 | |
| Frame meter (fps, frame time, draw calls) | F3 | |
| Report lag or a bug (saves a file to send) | F8, or the pause menu | |

With a gamepad, the menus and shipyard buttons take focus as soon as you press
anything on the pad. Move with the stick or d-pad and press A. In the shipyard the
right stick walks a cursor over the grid: RT places the part, LT removes it, and LB / RB
step through the parts you can build. The pad rumbles when you're hit, with screen shake (the
Effects setting turns both off).

**On a touchscreen**, the controls appear on your first touch. Put your left thumb
anywhere on the left half of the screen to fly, and your right thumb on the right
half to aim and fire. Buttons for boost, autopilot (AUTO), map and pause sit at the right edge, and a
row for the flight computer: **LOCK** (the nearest chunk; push forward to bring it in), **STOP**,
and **HELM**: tap it, then tap the view to point the ship that way, or drag to set the velocity
to hold (start the drag on a chunk, rock or ship to set it against that thing). A
**Dock** button appears inside the docking ring once docking would do something. In the
shipyard, tap to place a part and tap a placed part of the same kind to remove it. Play
with the phone sideways: on small screens the text and buttons scale up to stay readable,
and holding the phone upright pauses a solo sortie and asks you to turn it.

The title and pause menus also offer:

- **Twin-stick** keys instead of ΔV: WASD asks for a velocity: the ship turns and burns to match it, cancelling sideways drift; let go and it coasts. The left button fires, Shift boosts, Z / C strafe, E docks, Q pings, F holds the torch, R locks, and the right button points the ship (a click) or sets a velocity (a drag).
- A **Sound** setting: music and effects, effects only, or off.
- A **Difficulty** setting: Relaxed, Normal or Hard. It changes how hard enemies hit
  and how well they aim, and you can switch it at any time.
- An **Effects** setting: screen shake and a film grade (grain, vignette, a slight
  colour fringe), the grade alone, or neither. The grade turns itself off if the
  frame rate drops.

**The loop**

1. Start at the station with the starter ship. Fly out and break up asteroids.
2. Shooting a part destroys it. A part cut off from the bridge breaks away. Both
   drop scrap. Scrap only comes aboard through the front face of an **Intake** (the
   striped ring at your bow). There's no drag out here: loose chunks keep their
   momentum and drift forever, and so does your ship once you stop burning. To
   catch one, match its drift, line up the mouth, then nose onto it, or let the
   flight computer do that: point at a chunk, press **R** to lock it and hold
   **W**; it flies a braking curve that brings the chunk into the mouth slowly.
   **X** stops the ship dead. Whatever meets the mouth goes in and its momentum
   goes into your ship. A chunk a little too fast only knocks the intake; one well
   over the safe speed (about 60 m/s, less for a heavy one) dents it in proportion
   to its kinetic energy. Anything that meets the hull elsewhere bounces off, and
   gently near a mouth. A **Manipulator Arm** grabs slow chunks within reach and
   feeds them in, and **Haul Drones** fetch them from far away. Nearby scrap
   is marked green (slow enough against you), amber (a knock) or red (it will dent
   the intake); a Δv readout shows the closing speed of the chunk your intake
   points at.
3. You can carry only what your **Cargo Holds** fit (30 scrap each; the starter has
   two). You can see the scrap heaped in each hold. A full hold takes nothing more, a
   hold shot away spills what no longer fits, and every scrap aboard adds weight: a
   loaded ship is slower to push and to turn. Rocks pay a little (a whole field is about 20 scrap), enough to fit out a
   first ship. **Bandits** pay far more: a raider near home is worth a whole field,
   80 to 120 farther out. So mine to start, then go hunting.
4. Scrap is cargo until you bank it. Fly home and press **E** inside the ring.
   A full hold is noisy: haul a lot of scrap through dangerous space and raiders may
   come after it.
5. **Lose your ship and it is gone.** The yard puts you in a starter ship (on loan:
   its parts refund nothing), or you can **buy your old ship back** with banked scrap
   (the shipyard shows the price). Your cargo floats where you fell for five minutes,
   marked on screen. Banked scrap and blueprints are kept. Lose every engine far from
   home and the pause menu offers **Abandon ship**: the pod flies you home and the hold
   stays in the wreck.
6. In the shipyard, paint parts onto the grid and press **Launch**. A refit costs
   the difference between the new design and the old one. Removing parts refunds them.
7. Cyan **?** pickups are blueprints. Each one unlocks a new part type.
8. **Salvage.** A bandit that dies leaves a **hulk**: its biggest sound piece, drifting.
   Hold **F** (RB on a gamepad, TORCH on touch) to cut the part
   nearest your aim free with the torch. The torch only bites while the two ships
   hold still against each other (it says "slipping" when they don't), and a part
   takes a few seconds. A loose part drifts like scrap: catch it in the intake (it
   takes 10 hold space). Docked, parts go into the yard's **store**: fitting a stored
   part costs nothing, and you can fit one even before you've found its blueprint.
   Hulks break up after four minutes.
9. **Vacuum and reaction mass.** Nothing slows you down: the ship keeps every m/s
   until you burn it off, and stopping costs exactly as much as getting going. The
   engines spend fuel for each m/s they add or take away, more for a heavier ship
   (boost spends half as much again). All of it lives in **Fuel Tanks** (240 each),
   and an **Engine** only fires when a tank feeds it (see Adjacency). **Thrusters**
   need no fuel line: they are the only thing that turns a ship (for free), and they
   push it every way on the same fuel; the main engines only push ahead. The HUD shows the **Δv** left (the speed change your fuel still buys
   at your current mass), and the shipyard shows a design's Δv on a full tank. A
   ship's "cruise" speed is what the twin-stick controls and the autopilot fly at;
   with the ΔV keys you can keep burning up to the hull's limit of 900 m/s.
   Space is full of loose rocks, so going fast is a gamble. Run dry and you drift as
   you are, with only cold gas to nudge you home: the bridge's weak jets and a puff
   from the thrusters (turning still works). Launching fills the tanks, and one
   rock field in four is pale blue **ice**: break it and scoop the chunks through
   your intake to refuel.

   **Fuel alarms.** The game keeps a running sum of what it takes to get home from
   where you are: kill your drift, cross each room on the way at a sensible pace (a
   gate takes extra speed off for free) and stop at the station. When your Δv
   gets within reach of that, an amber **LOW FUEL: TURN BACK** banner comes up. Below it, a red
   **BINGO FUEL: NOT ENOUGH TO GET HOME** banner and a glow round the screen edge.
   Dry, **OUT OF FUEL**. Each comes with an alarm. The banner shows big for a few
   seconds whenever the level gets worse, then shrinks to a line under the ship
   that shows what's left against what you need. Out of fuel, or with no engine
   a tank can feed, the pause menu offers Abandon ship.
10. **Rooms and warp gates.** Space is a lattice of bubble **rooms** adrift in the
   void. Home, the station's bubble, is in the middle. A room's glowing wall throws
   back anything that hits it: the only way on is a **warp gate**, a turning ring by
   the wall that throws you (and your tow, drones and wingman) through to the room
   beyond, moving the way you went in. Each gate is labelled with where it leads.
   Every ring of rooms out is one danger band harsher: Low, Guarded, Moderate, High,
   Severe, Extreme, Lethal. Every room has a gate toward home (marked HOMEWARD); some
   have spare gates sideways or deeper, and some are dead ends.

   Rooms have a character, set by the seed: thick asteroid **belts**, **ice fields**
   (fuel), **graveyards** of derelicts, **raider nests** around an outpost,
   **minefields**, **nebulae** that half-blind sensors, **ion storms** that drain
   shields, and **still water** with next to nothing in it. Each has a name, and one
   crew holds each room. Wanted aces keep lairs a ring past their danger; the
   Dreadnought waits five rings out.

   Arriving **charts** a room: the star map (Tab) shows it, its gates, and the rooms
   they lead to as **?**. Kill every raider and scavenger in a room and it is **swept
   clean**: a cache of scrap breaks loose (bigger the deeper you are, doubled in a
   raider nest, half again in minefields and ion storms) and the chart scouts where
   each gate leads. Gates into rooms nobody has visited stay **sealed** (barred, with a
   count of the raiders left) until the room you're in is swept; gates back to rooms
   you know, and every gate out of the home bubble, are always open.
   **Bandits don't come back:** a raider, scavenger, cache or derelict you destroy
   (or tow home) is gone for good, saved with the campaign, so a swept room stays
   swept. Only the rocks grow back. The HUD's edge markers point home, to the Dreadnought and to job beacons by
   way of the gates, counting gates; the autopilot (H) flies the gates for you.

11. **Deep launch.** Once you've visited a room, the shipyard's **Deep launch** button
   can fire you straight out to it, skipping the trip out. The fee climbs with depth:
   30, 90, 180, 300, 450, 630 and 840 scrap for rings one to seven. You come out by
   its homeward gate, at rest, with full tanks; the way back is through the gates.
   Two station upgrades help: the **Gate relay** halves deep launch fees, and the
   **Jump beacon** lets the autopilot jump you straight home once a sortie from a
   room you have swept clean.

On your first campaign, a **Goal** panel walks you through these steps.

**What's out there**

- **Three factions** hold regions of space, and each builds and fights its own way:
  - **Scavengers** (dull yellow) work the space nearest the station. They don't fight:
    they race you to floating scrap, trail you while you shoot, and otherwise fly out
    to the rocks round their **cache** and cut scrap off them, hauling each full load
    home. Shoot one and everything it stole spills out; break open the cache for the
    lot. A room one gate from home holds a single den: one cache and four of them. A band farther out (past about 2.2 km) they
    fly in packs with one armed ship that shoots back if you get close, sharing the
    space with lone raiders. Beyond about 3.5 km it's raiders.
  - **Scrappers** (rust red) work close to home with cannons and flak. Farther out,
    some weld a ram prow to the bow and come straight at you.
  - **Corsairs** (magenta) are fast, and use lasers to hit and run.
  - **Bastion** (violet) hold the deep in slow, armoured ships with missiles and shields.
  - Farther out, some Scrapper and Bastion ships are **minelayers**: in a fight they
    drop mines astern (five at most, armed after a moment, gone in forty seconds),
    so chasing one straight down its wake is a mistake.

  The top of the screen names whose space you are in.
- **Haulers** (yellow on radar) flee rather than fight, and are full of scrap.
- A raider, hauler or escort left with no guns gives up once it has lost its engines or a
  third of its ship: the crew abandons it and it counts as your kill.
- **Asteroid fields** block shots and ships, so you can use them as cover. Shoot rocks
  apart for a little scrap. Big rocks split into smaller ones. One field in eight
  is veined with gold metal and pays two and a half times as much. A field you pick clean drifts
  back together after about twelve minutes.
- **Wanted aces**: six named captains, one per band of danger, wait in lairs marked
  on the star map. Each flies a ship about twice the local size and carries plans for
  a part you don't have yet, plus a big bounty.
- **Outposts**: fixed gun platforms in some sectors beyond 3 km. Bigger and better armed
  the deeper they sit, they can't move, and they hold a vault of scrap plus plans for a
  new part. Once destroyed, an outpost stays gone. Explored outposts show on the star map.
- **Distress calls**: now and then a freighter out past the Low band calls MAYDAY with raiders on its tail
  (a white MAYDAY marker points the way). Kill the raiders while it still flies and the crew drops scrap,
  sometimes a blueprint. Ignore it and the signal goes dead.
- **Nebulae**: banks of dust and gas a couple of sectors wide, out past the Low band.
  Inside one your radar reaches half as far, and raiders only spot you at half their
  usual range. Slip past fights, or get jumped. The top of the screen says when
  you're in one.
- **Ion storms**: rarer banks of violet, crackling gas from the Moderate band out.
  Inside one, shield bubbles bleed away and won't recharge, and every reactor runs at
  60%. That goes for Bastion's shielded hulls too, so a storm is a good place to take
  them on, and a bad one to sit in with a ship that leans on its shield. The star map
  marks storms you've crossed with a zigzag.
- **Minefields**: some sectors past the Guarded band are sown with proximity mines
  (small red spiked balls). They lunge at anything that comes close and blow up on
  contact. Shoot them from a distance, or let point defence pick them off.
- **Commendations**: twenty-one milestones (first kill, deep trips, tows, aces,
  dreadnoughts...) called out as you earn them and listed under Records.
- **Station jobs**: the station always posts one job (destroy raiders, break
  asteroids, reach a survey beacon, claim an ace's bounty, escort a freighter to its
  jump point through two ambushes, or tow derelicts home). Finish it and dock to
  collect the pay. Don't like the job? Ask for another in the shipyard before you start it
  (the office keeps a tenth of the pay of the job you turn down).
- **Station upgrades**: one-off purchases in the shipyard once the bank fills up: a
  Scanner array (radar +40%, derelicts and outposts flagged from twice as far), a
  Salvage crane (+50% for towed hulks), a Refinery (+20% on every load docked), a
  Bounty office (jobs pay 50% more) and a Drydock (refits 15% cheaper).
- **Raids on Kestrel-9**: once you have a few kills, every ten minutes or so a raiding
  party sized to your ship comes for the station while you're flying nearby. Raiders
  normally stay outside the ring, but these come right in, under the station's guns.
  The station pays a bounty into the bank for every raider killed that you or your
  wingman put a shot into (the guns can finish them off). Dock or die and the raiders
  loot the ring and pull out, and nobody gets paid. Stragglers give up after a few minutes.
- **Wingmen**: after your first few kills the shipyard's merc board will hire you a
  wingman for one sortie (the fee scales with your ship). The merc launches beside
  you in an olive corsair-built ship sized to about 60% of yours, holds off your
  right wing, joins any fight near you (whatever your missiles are locked on first)
  and flies home when you dock. If they die it costs you nothing more; their kills
  count toward kill jobs.
- **Ship graveyards**: about one sector in eleven past the Low band holds the hulks
  of an old battle: three to five derelicts, picked over by a scavenger at most. They
  show on the star map once explored (a grey cross) and on the status line when
  you're inside one. Bring a manipulator arm.
- **Derelicts** are drifting wrecks with no crew. They're free salvage, and some carry
  blueprints. Shoot them apart for scrap, or, with a **Manipulator Arm** aboard, fly close and a
  tow line latches on. The hulk's mass drags on you. Dock with it in tow and the yard
  strips it for 70% of its parts' value (less damage), plus any plans aboard. That's
  far more than shooting it apart. Press **T** (or the CUT button) to cut it loose in a
  fight. The yard also keeps the hulk's layout: **Load hulk** in the shipyard puts
  it on the grid (parts you can't build yet become hull).
- The **Dreadnought** waits 9 km out with two escorts. Its red giant planet rises on
  the horizon as you get close. It's meant to take a big, well-built ship. Bring
  armour, energy and plenty of guns, use rocks for cover, and fall back when you
  need to. When its plating drops to 60%, and again at 30%, it launches fighters
  from its hangar (one at a time at first, pairs from Mk II on).
- **Dreadnought prizes**: each Dreadnought you sink earns the crew a refit for good.
  Dock and the yard offers three of six (harder-hitting guns, spaced armour, overdriven
  drives, reactor tuning, salvage crews, wide intakes); pick one, or decide later.
  Each can be taken once, and they apply to every captain's ship in co-op.
- **After the Dreadnought**, a bigger one jumps in two and a half minutes later,
  farther out: the Carrier Mk II (drone bays that keep four drones in the air), then
  the Lancer Mk III (a forest of lasers), then the classic pattern again, and so
  on. Each has thicker plating, harder-hitting guns, more escorts and a bigger payout. The Goal panel counts down to its arrival
  and then points the way.

**Ship rules.** You need exactly one bridge and at least one engine. Every part must
connect to the bridge. Each engine needs an empty cell behind it for its exhaust. The
grid holds 64 parts at first. Hull licenses, bought in the shipyard once your ship is
near the limit, raise it to 80, 100 and then 124 parts (300, 650 and 1300 scrap).
Ships turn more slowly as they get heavier. Thrusters do the turning (engines don't),
and gyros add more and hold the ship steady.

**Adjacency.** Where a part sits matters, not just that it's aboard:

- **Linked holds, tanks and engines.** A Cargo Hold only carries scrap if a line runs from it to
  an Intake: touching it, or through other holds or Conduits. Fuel runs the same way:
  an Engine only fires if a Fuel Tank feeds it (touching it, or through other tanks,
  engines or Conduits), and a tank no engine reaches is dead weight. A ship needs at
  least one fed engine to launch. The shipyard draws the lines (gold for cargo, blue
  for fuel) and rings anything left unlinked in amber, dry engines included.
- **Thrusters want leverage.** A Thruster turns the ship harder the farther it sits
  from the centre of mass (from ×0.6 right beside it up to ×2): put them out on the
  flanks, or at the bow and stern. Hover one in the shipyard to see its leverage.
- **Boosters** (Bulkhead, Rangefinder, Coolant Loop, Overcharger, Power Coupling, Fuel
  Injector) lift every matching part they touch, on all four sides. Bonuses from several
  boosters add up, to a cap (for example +75% damage, +60% range or rate of fire), so
  a gun boxed in by three different boosters is a very different gun. Green chevrons in
  the shipyard show what each one is lifting; hover a part to see what it gets where it sits.
- **Clusters.** Reactors and Fusion Cores run 10% hotter for each core they touch (up to
  three). Armor and Heavy Plate get 10% more hit points for each plate they touch.

Boosters are blueprints found farther out; raiders fit them too, more often deep.

**Gun mounts.** Guns are fixed, the way ΔV's are: each one swings only so far either
side of the way it points, so you aim the ship to bring them to bear.

| Gun | Swings either side |
|---|---|
| Railgun | 6° |
| Laser | 30° |
| Ion Cannon | 35° |
| Cannon | 40° |
| Flak | 60° |
| Rocket Pod | 75° |
| Missile, PDC | all round (turrets) |

- Every fixed gun can be **turned at placement**: press **R** (or the **Turn gun** button)
  to swing the next gun a quarter turn, or hover a placed gun and press R to turn it. A
  bracket on the gun shows which way it is mounted, and the yard draws its arc as a wedge.
  Mirrored guns turn as a pair. Broadsides work: the fire assist swings the ship side-on
  to bring them to bear.
- In flight, faint lines show the arc of each group of fixed guns. Holding fire with the
  cursor outside every arc turns them red and marks the cursor with a cross.
- **Fire assist:** hold fire with no helm input and the ship swings itself to bring its
  main battery onto the cursor. Steering, a right-click heading or the flight computer
  take over.
- Share codes carry the mounts after a `;`.

**Parts**

| Part | What it does |
|---|---|
| Bridge | Your ship. Lose it and you die. It has weak cold-gas jets that need no fuel, so a wreck can still limp home (and turn, slowly). |
| Hull, Armor | Structure. Armor cuts kinetic damage in half and blasts and lasers by a quarter. |
| Engine | The main drive: pushes along the bow, burning reaction mass. Only fires when a Fuel Tank feeds it. Doesn't turn the ship. |
| Gyro | Faster turning, and it holds the ship steady: without one, a ship keeps spinning after you let go. |
| Thrusters | Manoeuvring thrusters: they turn the ship (harder the farther from its centre they sit) and give a strong sideways push (Z / C). No fuel line needed: turning is free, sideways pushes draw on the ship's fuel. They don't stop a spin. The starter carries a pair. |
| Reactor, Battery | Energy generation and storage. A reactor explodes when destroyed. |
| Cannon | A rapid autocannon firing tracers at 1,500 m/s: tight and hard-hitting inside 650 m, wandering and weaker out to 1,150 m. Knocks down rockets and missiles. |
| Flak, Laser | Flak fires a short-range spread (to 440 m, weaker at the edge); lasers hit instantly out to 850 m. |
| Rocket Pod | Rockets kicked out of the tube that light their motors and burn up to 950 m/s (reach 1,150 m). They lock onto the enemy nearest your cursor and curve after it, more lazily than missiles. |
| Ion Cannon | Bolts at 1,400 m/s (reach 1,000 m) that do four times the damage to shields and drain the target's energy. Weak against bare hull. |
| Missile | Homing missiles with splash damage, reach 1,200 m. |
| Railgun | A slug at 5,200 m/s with the longest reach (1,750 m). It punches through up to three parts in a line, kicks the ship back when it fires and leaves a trail of glowing gas. Slow to turn and hungry for energy. Found deep. |
| PDC | Shoots down incoming missiles on its own. |
| Shield | A bubble that soaks damage while energy lasts. It stops railgun slugs dead. |
| Intake | The only way scrap, cut parts and ice get aboard. Front face only: keep the cell ahead of it empty. Its mouth flares wider than the cell. Chunks that meet it faster than about 60 m/s relative (less for heavy ones) knock it; another 35 m/s on top and they dent it. |
| Fuel Tank | 240 reaction mass (Δv). Engines only fire when a tank feeds them, and a tank only counts when linked to an Engine (touching it, or through other tanks or Conduits). Goes up when shot through. |
| Cargo Hold | Carries 30 scrap, but only when linked to an Intake (touching it, or through other holds or Conduits). Your hold is the sum of your linked holds. |
| Conduit | Cheap pipework that carries both lines (cargo and fuel) across the ship, so holds and tanks needn't touch the intake or engines. |
| Manipulator Arm | Reaches about 150 m for loose chunks, takes up their drift and swings them round the hull into the intake, one at a time. Only works linked to the intake like a hold. Rangefinders lengthen it, Coolant Loops speed it up. Also tows derelicts. |
| Haul Drones | Two drones fetch chunks from up to 450 m and push them into the intake at a safe speed. Can't fly through rock. A blueprint: found on haulers, and in caches of swept rooms. |
| Repair | Slowly repairs damaged parts during a sortie, all the way. Without one, the crew only patches parts back to 60% once you're out of the fight for a few seconds. |
| Antenna | Each one (up to three) lets you zoom out farther and stretches the radar. |
| Tracker | Every turret turns 40% faster (up to three trackers). |
| Heavy Plate | Deep-space armour: twice Armor's hit points, blunts most kinetic damage, very heavy. |
| Ram Prow | A steel wedge for ramming. Hit something with it and it deals four times the damage, takes a quarter, and bites at lower closing speeds. Shrugs off rocks. |
| Fusion Core | Nearly three reactors' worth of energy in one cell, with a much bigger explosion. |
| Bulkhead | Every part touching it gets 35% more hit points. |
| Rangefinder | Every weapon touching it gets 30% more range and turns 25% faster. |
| Coolant Loop | Every weapon touching it fires 25% faster. |
| Overcharger | Every weapon touching it hits 35% harder but spends half as much energy again a shot. Goes off when hit. |
| Power Coupling | Weapons touching it use 35% less energy; shields and batteries touching it hold 30% more. |
| Fuel Injector | Every engine touching it pushes 25% harder. |
| Drone Bay | Launches a small escort drone that guards you and attacks nearby raiders. A lost drone is rebuilt after 8 seconds. Up to four bays. Some deep raiders fly carriers too. |

The campaign saves itself whenever you dock. The shipyard keeps three design slots, and
**Share** gives a short code (it starts `BS1:`) you can send a friend; paste theirs to load it.

**Paint** (in the shipyard) picks your ship's colour; in co-op everyone sees it.

**Records** (on the title screen and pause menu) keeps your campaign stats: time in flight, best single haul, deepest trip, rooms charted and swept, aces collected and Dreadnoughts sunk. Its
**Copy save code** button puts the whole campaign on the clipboard as a block of text
(it starts `BSAVE1:`). Paste it into Records on another browser or computer and press
**Load it** to carry on there. Browser saves live in the site's storage, so this is
also the way to keep a campaign safe before clearing it. The campaign it replaces is kept as a backup.

## Arena

**Arena** on the title screen is a quick game beside the campaign. Every part is
unlocked and you start with 450 scrap. Fly about 1.2 km out, past station space, and raiders
come in waves, harder each time: a tough Warlord every fifth wave, and swarms of
small raiders in between. Clearing a wave banks a bonus (40 + 25 per wave), so dock
and refit between waves (the docking clamps stay locked while a wave is still flying). Each run has three ships (two more for each extra captain
online); your best wave is kept. When the last one goes, Launch turns into **New run**. Arena runs don't touch your campaign save. Online,
the host can switch the lobby's **Mode** button to Arena to play a run together.

**Daily** beside it is the day's challenge: an arena run on a seed everyone shares that
day (UTC), so the waves are the same for everyone, at Normal difficulty, with one rule
from a rota of seven: no missiles or rockets, no armor or shields, half the bank,
no long guns, twice the bank but no repair bays, and so on. Banned parts are struck
off the yard's list and raiders never carry their plans. Your best wave for the day
shows on the button, and the pause menu's **Copy today's result** puts a line on the
clipboard to paste to friends.

## Online co-op

All captains share one bank, one set of blueprints and one Dreadnought. Each captain
flies a separate ship.

1. Someone runs a relay server (see below) that everyone can reach.
2. In the title menu, choose **Online co-op**. Enter the relay address, for example
   `ws://my-server:8765`.
3. One player picks **Host a room** and reads out the four-letter code. The others
   type the code and press **Join**.
4. The host presses **Start game**. The host's saved campaign is the one that gets played.

In the browser, the host can press **L** in the lobby to copy an invite link. Opening
it joins the room straight away. The link is the page address plus `?room=CODE`, and
`&relay=wss://...` when the relay isn't the default. When the page is served from a
real host name, the default relay is port 8765 on that same host.

The game runs in deterministic lockstep: every client simulates the same world from
the same inputs. Clients check a hash of the world every second and warn if it ever
differs. If a captain leaves, the others keep playing. Co-op is most reliable when
everyone runs the same build (for example, everyone in the browser). Different
platforms can, rarely, round floating point differently.

**Running the relay**

```bash
godot --headless --path . --script res://tools/relay/relay.gd -- --port=8765
```

It is a small headless Godot script. It relays messages between members of a room and
knows nothing about the game. A browser page served over `https://` can only open
`wss://`. In that case, either give the relay a certificate with
`--cert=fullchain.pem --key=privkey.pem`, or put it behind a TLS proxy. The game
automatically switches a `ws://` address to `wss://` on https pages.

## Running from source

You need [Godot 4.7](https://godotengine.org/download) (the standard build, not .NET).

```bash
godot --path .
```

Or open `project.godot` in the editor and press F5.

**Debug flags.** These go after `--` on the command line:

- `--autostart`: skip the title screen.
- `--launch`: start in flight instead of in the shipyard.
- `--bot`: let the bot pilot fly.
- `--bank=N`: start with N scrap banked.
- `--unlock-all`: unlock every part.
- `--pos=x,y`: start at a given position.
- `--room=x,y`: start in the middle of the room at lattice position x,y (home is 0,0), with the rooms on the way charted.
- `--open-space`: a campaign in the old open plane, without rooms.
- `--yard-demo`: put a design on the shipyard grid that shows every adjacency rule.
- `--seed=N`: use a fixed world seed.
- `--map`: open the star map after launch.
- `--near-boss`: start 1 km from the Dreadnought.
- `--near-ace`: start next to the first wanted ace's lair.
- `--job=kind`: re-roll the station job until it is `kills`, `rocks`, `beacon` or `ace`.
- `--deep-parts`: with `--launch`, fly a starter ship fitted with a fusion core, ion cannons and heavy plate.
- `--share`: open the shipyard's Share dialog.
- `--ping`: send two test pings at frame 90.
- `--waypoint=x,y`: start with a waypoint set.
- `--perf`: print the average world draw time and frame rate every 120 frames.
- `--near-mines`: start at the edge of the nearest minefield.
- `--distress`: a freighter calls for help two seconds after launch.
- `--near-fort`: start next to the nearest outpost.
- `--near-storm`: start in the nearest ion storm.
- `--escort`: post an escort job (launch to meet the freighter).
- `--rammer`: a prow-nosed scrapper comes for you a second after launch.
- `--minelayer`: a Bastion minelayer comes for you a second after launch.
- `--near-job`: start near the survey beacon (with `--job=beacon`).
- `--drones`: with `--launch`, add two drone bays to the starter ship.
- `--pad`: act as if a gamepad were connected (menus get focus).
- `--help-page`: open the How to play page.
- `--arena`: start an Arena run straight away.
- `--load-hulk`: with `--hulk`, put the hulk's layout on the yard's grid (shows stat changes).
- `--raid`: a raid on the station starts a second after launch.
- `--prize`: put a Dreadnought prize on offer in the shipyard.
- `--engines-off`: shoot off your engines a second after launch (to see Abandon ship).
- `--fuel=P`: start the sortie with P% of a tank (to see the fuel alarms).
- `--yard-mounts`: a broadside design in the shipyard with a gun's arc shown (add `--launch` to fly it).
- `--pause`: open the pause menu about twenty seconds in (for screenshots).
- `--autopilot`: engage the autopilot just after launch.
- `--wingman`: with `--autostart`, a wingman is already hired (add `--launch` to fly with them).
- `--daily`: start today's Daily challenge; `--day=N` picks another day (days since 1970).
- `--records`: open the Campaign records page.
- `--paint=N`: start with paint colour N (0-8).
- `--scrap-field`: a spread of loose scrap at all sorts of speeds around you, a second after launch.
- `--hulk`: a raider dies right ahead of you and the torch is held on its hulk (salvage, torch sound).
- `--ice`: jumps to the nearest ice field with the tanks low and cracks one rock open.
- `--dock-at=N`: fly home and dock at frame N with 137 scrap aboard (shows the sortie report).
- `--hurt`: start with every part at a quarter of its health.
- `--shot=file.png --shot-frame=N`: save a screenshot at frame N, then quit.

## Web build

Install the Godot 4.7 web export templates first (Editor → Manage Export Templates).
The project uses the threads-off build, so it needs no special server headers and runs
on any static host, itch.io included.

```bash
tools/build_web.sh --serve
```

This exports to `build/web/` and serves it at http://localhost:8060.

The engine's `.wasm` file is about 40 MB. The script below makes a copy in
`build/web_gz/` with the wasm gzipped to about 10 MB. It includes a small loader shim
for hosts that can't serve pre-compressed files.

```bash
python3 tools/package_web_compressed.py
```

**Continuous integration.** `.github/workflows/web.yml` runs on every push. It
installs Godot, runs the tests and exports the web build, and keeps the build as a
downloadable workflow artifact. On `master` it also publishes the compressed build to
GitHub Pages. To turn that on, go to Settings → Pages → Source and choose "GitHub
Actions". After that, every merge to `master` updates the playable page.

## Tests and tools

```bash
./run_tests.sh
```

This runs the headless test suite: simulation rules, determinism, enemy design
validity, and lockstep networking with simulated lag and dropped peers.
Add a name filter to run a subset, for example `./run_tests.sh net`.

```bash
tools/check_scripts.sh
```

This parses every script.

```bash
godot --headless --path . --script res://tools/sim_bot.gd -- 30 1
```

This makes a bot play 30 minutes of the campaign with seed 1, far faster than real time.
It prints deaths, banked scrap, blueprints and ship size as it goes. Use it as a
balance check. The bot usually kills the Dreadnought somewhere between minutes 20
and 40.

```bash
godot --headless --path . --script res://tools/boss_duel.gd -- battleship 8
```

This pits hand-designed ships (`gunboat`, `battleship`, `maxed`, `dreadnought_hunter`,
and `late`, a 77-part ship with deep parts) against the Dreadnought over several seeds.
It reports wins, losses, average win time and how long each simulation step took. Add
`--level=1` to fight the Mk II, `--layout=0|1|2` to force the classic, carrier or lancer
pattern, or
`--plating=` and `--damage=` to try other tuning. The current tuning (plating ×1.3,
damage ×0.8) lets the 1000-scrap `maxed` design win about five fights in six.

```bash
godot --headless --path . --script res://tools/net_smoke.gd
```

This runs two real WebSocket clients against a running relay and checks that they
stay in sync.

### Frame times and lag reports

```bash
GODOT=godot python3 tools/frame_check.py
```

This flies scripted scenes (`home`, `home_far`, `high`, `high_far`, `severe_far`: the bot at
the helm of a late-game ship, kept whole, at the normal zoom and zoomed right out) with
`--fixed-fps 60`, so each run is the same. `guns` (not run by default: name it) puts a
gunship with one of every weapon against three raiders that are kept alive, to look at the
guns and what they cost to draw. For each scene it prints the draw calls a frame,
the frames over 20, 33 and 50 ms, and where the script time went (each part of the
simulation, each layer's drawing). It runs under `xvfb-run` with the GL renderer so draw
calls are counted (frame times there include software rasterising, so compare them only with
each other); `--headless` gives scripts' time alone. `--check` fails if a scene's draw calls or
worst frames are over its limits in `tools/frames/limits.json`; `--hide hud,smoke` leaves layers out to see what
each costs.

Draw calls are what a browser pays for most. Godot batches runs of filled rects (and runs of
lines), but every outline rect, polyline, polygon, circle and arc is a call of its own. So
ships, the station and the radar are drawn as textured rects from one small atlas
(`ShipArt.fill`, `disc`, `ring`, `bar`, `arc`), rocks and pickups as one triangle array, and
ships seen from far off in rects alone.

In the game, F3 shows the frame meter and F8 (or "Report lag" in the pause menu) writes a
report: a gzipped JSON with the frame times from the player's machine (a histogram, the
slowest frames with where the ship was and what was on screen, a sample every five seconds)
and a replay of the solo flight (the seed, the save it began from, and every tick's input).
On the web it downloads; elsewhere it goes to `user://reports/`. Then:

```bash
GODOT=godot python3 tools/frame_check.py --report battleships-report-....json.gz
```

This prints the player's numbers and plays the flight again here, timed, from ten seconds
before their slowest frame. `godot --path . -- --replay=FILE` plays it on screen.

## How it is built

The design follows a simple rule: **the game is a pure simulation, and everything
else just watches it.**

- `scripts/sim/` is the whole game: ships, parts, damage, AI, sectors, the boss and
  the economy. It is plain `RefCounted` GDScript with no nodes, no engine physics and
  no real time. `SimWorld.step(inputs, actions)` advances one 1/60 s tick and returns
  a list of events (hit, destroyed, pickup, docked, ...). `SimWorld` holds all the
  state; `SimContracts` (station jobs), `SimOutposts`, `SimDrones`, `SimDistress`,
  `SimEscort`, `SimRaid`, `SimWingman` and `SimArena` are stateless helpers that act
  on it, so everything still saves and hashes in one place. `BotPilot` flies a ship
  through the same input dictionary a player's keyboard produces.
- It is deterministic:
  - Randomness comes from a seeded xorshift RNG (`SimRng`).
  - Rotation uses polynomial approximations instead of `sin`/`cos` (`VMath`).
  - Network inputs are quantised to integers.
  - `SimWorld.state_hash()` lets tests and online peers prove they agree.
- Because the simulation is separate from the engine, it runs headless. The tests,
  the bot playtester, and lockstep multiplayer all depend on this.
- `scripts/view/` draws the world procedurally and turns events into effects. The
  look is worn and industrial: ships are bevelled gunmetal plates with running
  lights and blue-white drive plumes. Explosions leave drifting smoke. The planets
  come from a shader (`assets/shaders/planet.gdshader`) and are baked into
  textures once at startup. A screen grade sits between the world and the HUD
  (`assets/shaders/post.gdshader`). The UI font is JetBrains Mono
  (`assets/fonts/`, Apache-2.0). `scripts/ui/` holds the
  HUD, shipyard, star map, menus, the how-to-play page, the goal list, on-screen
  touch controls and the online lobby. `scripts/audio/` synthesises
  every sound effect at startup, and the music a little each frame (an ambient loop
  plus a combat layer that fades in when enemies hunt you). There are no audio files.
- `scripts/net/` holds the lockstep session (`NetSession`), its transports (WebSocket,
  plus an in-memory loopback for tests) and the room logic shared with the relay.
- `scripts/main.gd` wires it all together. It reads input, steps the world (locally
  or through the network session), and saves the campaign.

| Path | Contents |
|---|---|
| `scripts/sim/` | Deterministic game simulation |
| `scripts/view/` | Rendering and effects |
| `scripts/ui/` | HUD, shipyard, star map, menus, help, touch controls, lobby |
| `scripts/net/` | Lockstep co-op |
| `scripts/audio/` | Synthesised sound |
| `tests/` | Headless test suite |
| `tools/` | Relay, bot playtester, boss duels, web build scripts |
| `docs/` | Design notes |
