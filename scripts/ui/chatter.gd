## Radio chatter for the comms feed: station control, faction pilots, freighters.
## View-side flavour only (uses Godot's own randomness, never the simulation's).
class_name Chatter
extends RefCounted

const STATION := "KESTREL CONTROL"

const LAUNCH := [
	"You're clear to depart. Mind the rocks.",
	"Departure logged. Bring something back.",
	"Clamps released. Good hunting, Captain.",
	"Board's green. Keep your transponder on.",
	"Clear of the ring. Try not to get spaced.",
]
const DOCK := [
	"Welcome back. Clamps engaged.",
	"Docked. The yard crew's waiting.",
	"Hold's coming off now. Nice flying.",
	"Back in one piece. Mostly.",
]
const DOCK_EMPTY := [
	"Docked. Empty hold? Tough out there.",
	"Welcome back. Repairs are on the house.",
]
const ALERT := {
	"scrappers": [
		"Hull like that's worth a fortune in parts.",
		"Fresh salvage, boys. Cut it up.",
		"Strip it to the frame!",
		"Nobody leaves my yard with all their plates.",
		"I'll have your reactor for a paperweight.",
	],
	"corsairs": [
		"Contact. Light it up.",
		"Pretty ship. Pity.",
		"Weapons free. Make it quick.",
		"You picked the wrong lane, friend.",
		"Burn hard, they can't outrun us.",
	],
	"bastion": [
		"Unregistered vessel. Stand down or be destroyed.",
		"Target designated. Engaging.",
		"This sector is under Bastion authority.",
		"Firing solution locked.",
		"Hold formation. Grind it down.",
	],
}
const LOSS := {
	"scrappers": ["They got Mags! Get 'em!", "There goes my best cutter.", "Pull back! Pull back!"],
	"corsairs": ["Lost one. Tighten up.", "Who is this guy?", "Wing down. Re-engage."],
	"bastion": ["Unit lost. Adjusting.", "Casualty reported. Hold the line.", "Contact is dangerous. Request support."],
}
const HUNTERS := [
	"That hauler's riding low. Take it.",
	"Heavy hold on that one. Converge.",
	"Somebody's carrying a fortune. Follow the drive plume.",
]
const BOSS := [
	"Huge contact on long range. That is no freighter.",
	"Something big just lit up the scope out there. Steer clear until you're ready.",
]
const ARENA := [
	"Next wave's on the scope. Look sharp.",
	"Contacts inbound. Make it a show.",
	"Here they come. Crowd's watching.",
]
const MAYDAY := [
	"MAYDAY MAYDAY, we're taking fire! Anyone on this channel!",
	"Mayday! Raiders on us, drive's failing!",
	"Any ship, any ship, we are under attack!",
]

## A new campaign's first launch.
const BRIEFING := [
	"Welcome to Kestrel-9, Captain. That hull's on loan. Bring it back.",
	"We pay for scrap by the tonne. Haul it home, dock inside the ring.",
	"Past the ring it gets meaner, and richer.",
	"Something big sits nine klicks out. Leave it be until you're ready.",
]
const ESCORT_START := [
	"Glad of the company, Captain. We'll keep pace with you. Don't wander off.",
	"Holds are full and the drive's tired. Stay close and we'll get there.",
	"Ready when you are. We stop when you stop.",
]
const ESCORT_AMBUSH := [
	"Contacts closing on us! Captain, they're yours!",
	"Raiders off the bow! Keep them off our hull!",
	"Here they come. Earn your pay, Captain!",
]
const ESCORT_DONE := [
	"Jump point in reach. Spinning up. Drinks are on us next time, Captain.",
	"We're clear. Couldn't have made it alone. Station's wiring your pay.",
]


static func pick(lines: Array) -> String:
	return lines[randi() % lines.size()]


static func callsign(faction: String) -> String:
	var tag: String = {"scrappers": "SCRAPPER", "corsairs": "CORSAIR", "bastion": "BASTION"}.get(faction, "RAIDER")
	return "%s-%d" % [tag, 1 + randi() % 9]


const WING_LAUNCH := ["On your wing, Captain.", "Contract's live. I'll cover you.", "Merc board says you pay on time. Let's go.", "Right side, as usual. Lead on.", "Weapons warm. Point me at something."]
const WING_LOST := ["Hull's gone, punching out!", "I'm hit bad, I'm out.", "That's me done. Good hunting.", "Losing her... sorry, Captain."]
const RAID := ["Contacts inbound on the station! All hands!", "Raiders on approach. Guns are hot, Captain, we need you.", "They're coming for the docks. Get between us and them.", "Multiple bogeys closing on Kestrel-9!"]
const RAID_OVER := ["Station's clear. Drinks are on the dockmaster.", "That's the last of them. Bounty's in your account.", "Kestrel-9 owes you one, Captain.", "Scrap that lot and bring it in. Nice flying."]
const STORM := ["Storm's eating the shield emitters. We're bare out here.", "Reactor's choking on the static. Power's down to sixty.", "Instruments are crawling with sparks. Let's not linger.", "Bastion boys hate this weather. Their bubbles pop same as ours."]
