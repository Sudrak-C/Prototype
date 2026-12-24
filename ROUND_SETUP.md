# Round setup

How to build the map for the round, and how to test a round alone. Every number
is in `src/shared/RoundConfig.luau`. What armour, perks and consumables do is in
`src/shared/ArmoryConfig.luau`.

A round goes **Lobby** (30 s once there are enough players) → **Roll**
(about 20 s) → **Prep** (20 s, the Hunter is held) → **Match** (6:00) →
**Overtime** (only if the time runs out: a helicopter waits 90 s) → **End**
(results, 10 s) → Lobby.

Without a `Workspace.Map` no round starts, and the place works as it did before.

## Test alone in Studio

Reconnect Rojo first, then press Play. Commands go in the chat.

1. `/maptest` builds a grey lobby and arena high above the place and puts you in
   the lobby. The lobby counts down from 30 s.
2. `/survivor` opens the loadout menu. Buy and equip some armour, perks and
   consumables. `/money 10000` if you need more.
3. `/role survivor`, then `/round start` to skip the countdown. Fake players fill
   the empty places on the roll screen; they don't play.
4. Prep: you stand at the Survivor spawn. The items are in the slots right of the
   health bar. Tap **3**, **4** or **5** to take an item in the hand, hold the key to
   use it (see Items below). The mouse wheel zooms. Levers can't be pulled yet.
   How the Survivor moves: `SURVIVOR_MOVEMENT.md`.
5. Match: the levers are along the north wall. Hold **E**: the bar fills
   in about 12 s. When a green zone shows on it, press **Space** while the needle
   is in the green.
6. After the fifth lever one of the three gates opens, but you aren't told which.
   Find the one without a door and walk in. The results screen shows for 10 s, or
   until you press CONTINUE, and you're back in the lobby.
7. Or wait for 0:00 and follow the HELI marker. Hold **E** next to the helicopter
   for 3 s, and it flies off with you.

| To test | Do this |
|---|---|
| The open gate without pulling | `/levers` during the match, then find the gate without a door |
| The helicopter | `/heli` during the match (or `/timer 5`), then hold E next to it for 3 s |
| Boarding being reset | Let go of E before the 3 s are over |
| Losing to the clock | `/heli`, then `/timer 5`: it leaves without you after 5 s |
| Both ways out at once | `/levers`, then `/heli` |
| The same as the Hunter | `/role hunter`, `/round start`, then `/levers`: all 3 gates are marked, until the round ends. `/heli`: a message, but no marker |
| A timing check | `/skillcheck`, at any time |
| The Survivor dying | reset your character (Esc, Reset) |
| The Hunter | `/role hunter`, `/round start`; `/levers` shows you the lever pings |
| A Savior's respawn wait | `/role savior`, `/round start`, then reset your character. Wait 20 s, then 30 s the next time |
| Items and parkour outside a round | `/char survivor`: the Survivor's R6 body with your loadout, from any monster, in or out of a round |
| Endless stamina | `/staminainf`, with any character; again turns it off |
| Parkour | `/parkour` as the Survivor: a small course in front of you; again removes it |
| Healing | `/hurt 60`, then hold the key of a bandage or a medkit. Armour takes its share off `/hurt` too |
| Used items | `/items` refills them, with what's equipped now |
| Stopping | `/round end`. No new round starts until `/round start` |

For anything between two players (the Hunter hitting the Survivor, loud pings, a
Savior near a lever, Echo Sense) use Studio's **Test** tab with a local server and
2 or 3 players. Each player types their own `/role`, then one types `/round start`.

## Items

What each item does and how long it takes is `Use` in `ArmoryConfig`; the keys and the
looks are in `src/shared/SurvivorUiConfig.luau`.

| Item | Hold for | Does |
|---|---|---|
| Bandage | 3 s | heals 25% of your maximum health |
| Medkit | 10 s | heals to full |
| Adrenaline Shot | 1.5 s | 20% faster for 5 s, +30 stamina |
| Decoy | 0.5 s | is thrown, and fakes a lever ping where it lands |

- With Field Medic a bandage takes 2.4 s and heals 31.25%, and a medkit takes 8 s.
- Meanwhile you walk at 0.6x speed (`ArmoryConfig.UsingWalkMultiplier`) and can't sprint.
- Letting go, a hit, a stun, another item, a lever, the helicopter or dying stops it.
  It starts over the next time, and the item isn't used up.
- A heal at full health isn't possible: the slot shakes.
- A quick tap on the key of the item in the hand puts it away. The number keys do
  nothing at a lever, in the helicopter, while using an item, stunned, grabbed or in a
  menu.
- How close and how far the Survivor can zoom is `SurvivorZoom` in `CameraConfig`.
- On a phone: tap a slot to take the item, hold the slot to use it.
- **Your own models**: put a Model with the item's name (`Bandage`, `Medkit`,
  `Adrenaline Shot`, `Decoy`) in a Folder `ItemModels` in ReplicatedStorage. Its pivot
  goes in the right hand. Without one it's a small grey block.
- The perk rings are bottom left. A ring lights up when its perk does something: Field
  Medic at the start of a heal, Greased Hands at a timing check, Second Wind at a hit,
  Echo Sense after a lever. Deep Lungs and Soft Step always work, so theirs stay faint.
- Slots 1 and 2 are for the weapons later. The ammo box shows while the player attribute
  `HeldWeapon` is set; nothing sets it yet.

## Build the real map

The test map only exists while you play, so there is nothing to remove first.
`/maptest` never touches a real Map or Lobby.

Names have to match exactly. Put this in Workspace:

```
Map                     Model or Folder
├── SurvivorSpawn       Folder with 1 or more Parts
├── SaviorSpawns        Folder with Parts, best 5 or more
├── HunterSpawn         Folder with 1 or more Parts
├── LeverSpots          Folder with 8 Parts (5 get a lever each round)
├── ExitGates           Folder
│   ├── Gate1           Model with a Part "Zone", and optionally a "Door"
│   ├── Gate2
│   └── Gate3
└── Extraction          Folder with 1 or more Parts (the helicopter lands on one)
Lobby                   Model or Folder
└── LobbySpawn          Part, or a Folder with one
```

All of these parts must be **anchored**. Everything else in `Map` and `Lobby` is
up to you; the round ignores it. If something is missing, the server prints what
it is (`[Round] the map isn't ready: ...`) and the lobby waits.

- **Spawns** (`SurvivorSpawn`, `SaviorSpawns`, `HunterSpawn`, `LobbySpawn`):
  players stand **on top of** the part, at a random place on it, facing its
  **front face**. Make the lobby's part big so players don't stand in each other.
  Plain Parts are best; SpawnLocations aren't needed.
- **LeverSpots**: the lever stands at the **bottom middle** of the part, its front
  the same way as the part's front. So rest the part on the floor and turn its
  front to where the Survivor should stand.
- **ExitGates**: the **Zone** is the space that counts as escaping. It also counts
  up to 10 studs above it. `Door` can be a Part or a Model: while the gate is open
  it's invisible and not solid, and it comes back for the next round. An open gate
  has the attribute `Open = true`, if you want lights or sounds to follow it.
  The results screen says which gate the Survivor took: "the east gate", by the
  side of the map it's on (north is -Z). For another name, give the gate's Model a
  text attribute **`Label`**, like `old chapel door`.
- **Extraction**: the helicopter lands **on top of** one of these parts, picked at
  random, with its nose the same way as the part's **front face**. Leave room: the
  simple helicopter is 22 studs wide and about 24 long. It rises about 15 studs
  before it flies forward, so there should be open sky above and ahead.
- **Markers you don't want to see** (spots, zones, spawns): Transparency 1,
  CanCollide off, CanQuery off, CanTouch off.
- **StreamingEnabled**: set the `Map` model's ModelStreamingMode to Persistent, or
  far levers and gates may not be on a player's screen yet. The exit marker works
  either way.

## Your own lever

Put a **Model named `Lever` in ReplicatedStorage**. It's used instead of the
part-built one, and no code changes.

- Its **pivot** goes on the floor, in the middle of the lever, with its front
  toward the Survivor. (With a PrimaryPart, that part's pivot is the model's.)
- Optional: a part or Model named **`Handle`** inside it. It turns 110° around its
  own pivot as the lever is pulled, so put that pivot at the hinge.
- The parts are anchored for you.

## Your own helicopter

Put a **Model named `Helicopter` in ReplicatedStorage**. It's used instead of the
part-built one, and no code changes.

- Set its **PrimaryPart** to the cabin or hull. Boarding works within 7 studs of
  that part, and the marker sits on it. Without one, the biggest part is used.
- Its **pivot** must be upright with its front toward the nose (Model tab, Edit
  Pivot). How high the pivot is doesn't matter: the lowest part ends up on the
  ground.
- Optional: a Part named **`Seat`** inside it, invisible and not solid. The Survivor
  is put there, standing, with their waist at its middle. Without it they're put in the
  middle of the PrimaryPart.
- Optional: parts or Models named **`Rotor`**. Each spins around the up axis of its
  own pivot.
- The round anchors the parts and adds the tag `Heli`. Don't put that tag on
  anything else in the map, or it gets a HELI marker too.

## How a round ends

- **All 5 levers done**: one random gate opens. The Survivor and the Saviors only
  hear that an exit has opened somewhere. The Hunter sees a mark on **every** gate
  until the round ends. The Survivor walking into the open gate's Zone wins it for
  the Survivor and the Saviors.
- **0:00**: a helicopter appears on a random extraction point, also if the levers
  are done; then both ways out work. The Survivor and the Saviors see a HELI marker.
  The Hunter gets a message, but no marker. The timer shows HELI LEAVES, from 1:30.
- **Boarding**: only the Survivor can, by holding E next to it for 3 s. Letting go or
  a hit starts over. Once in, nothing can hurt them. It lifts off 3 s later, the
  screen fades to black, and the Survivor and the Saviors win.
- **Nobody boards in time**: it leaves empty and the Hunter wins.
- The Survivor dying before that: the Hunter wins. The Hunter dying: the Survivor
  and the Saviors win. After the helicopter has the Survivor, or has left, neither
  changes the result.

## Change the numbers

In `src/shared/RoundConfig.luau`:

| What | Field |
|---|---|
| Players needed (live / Studio) | `MinPlayers`, `StudioMinPlayers` |
| Lengths of the phases | `LobbySeconds`, `PrepSeconds`, `EndSeconds` |
| The helicopter: waiting, boarding, flight, camera | `Heli` |
| Length of the match | `MatchConfig.Timer.StartSeconds` |
| Saviors' respawn waits | `RespawnSeconds` (the last one repeats) |
| Money | `Rewards` |
| Who wins what | `Winners` |
| Pulling and the timing checks | `Levers` |
| What the Hunter sees | `Pings`, `SurvivorOutline` |
| The names above | `Map` |
| The test map | `MapTest` |
| Looks and texts | `Ui`, `Text` |

## For code that follows the round

The state is in attributes, listed at the top of `RoundConfig.luau` (`RoundPhase`,
`RoundEndsAt`, `LeversDone`, the player's `RoundRole` and more).

- `server/RoundService.luau` is for other server code. `RoundService.revealGateTo(player,
  duration)` shows the open gate to that player only, with the EXIT marker: for
  `duration` seconds, or until the round ends if you leave it out. It returns false if no
  gate is open. Nothing uses it yet; it's for a perk.
- `server/Round/init.luau` runs the round. The rest of that folder is its parts:
  who plays (`Roster`), bodies (`Spawner`), markers (`Map`), `Levers`, `Exits`,
  `Heli`, `Pings`, and the Survivor's loadout (`SurvivorKit`, `Items`).
- `client/Round` shows it. `client/Survivor` is the Survivor's slots, item bar, perk
  rings and the effect of a heal.
- `client/SurvivorMovement.luau` is empty on purpose: the Survivor's own movement
  goes there. Its comments say when each function is called.
- The round makes every body (`Players.CharacterAutoLoads` is off while the game
  runs). To respawn someone from other code, use `Spawner.spawn`.
- Money is in memory only, like the shop: rejoining starts over.
