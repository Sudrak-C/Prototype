# Round setup

How to build the map for the round, and how to test a round alone. Every number
is in `src/shared/RoundConfig.luau`. What armour, perks and consumables do is in
`src/shared/ArmoryConfig.luau`.

A round goes **Lobby** (30 s once there are enough players) → **Roll**
(about 20 s) → **Prep** (20 s, the Hunter is held) → **Match** (6:00) →
**Overtime** (90 s, only if the time runs out) → **End** (results, 10 s) → Lobby.

Without a `Workspace.Map` no round starts, and the place works as it did before.

## Test alone in Studio

Reconnect Rojo first, then press Play. Commands go in the chat.

1. `/maptest` builds a grey lobby and arena high above the place and puts you in
   the lobby. The lobby counts down from 30 s.
2. `/survivor` opens the loadout menu. Buy and equip some armour, perks and
   consumables. `/money 10000` if you need more.
3. `/role survivor`, then `/round start` to skip the countdown. Fake players fill
   the empty places on the roll screen; they don't play.
4. Prep: you stand at the Survivor spawn. The items are in your backpack (1, 2, 3).
   Levers can't be pulled yet.
5. Match: the levers are along the north wall. Hold **E**: the bar fills
   in about 12 s. When a green zone shows on it, press **Space** while the needle
   is in the green.
6. After the fifth lever one gate opens. Follow the EXIT marker and walk in. The
   results screen shows for 10 s, or until you press CONTINUE, and you're back in
   the lobby.

| To test | Do this |
|---|---|
| The exit without pulling | `/levers` during the match |
| Overtime | `/timer 5` during the match: one gate opens, but you aren't told which. Walk into the one without a door |
| Overtime as the Hunter | `/role hunter`, `/round start`, then `/timer 5`: all 3 gates are marked |
| Losing to the clock | `/timer 5`, then wait 90 s |
| A timing check | `/skillcheck`, at any time |
| The Survivor dying | reset your character (Esc, Reset) |
| The Hunter | `/role hunter`, `/round start`; `/levers` shows you the lever pings |
| A Savior's respawn wait | `/role savior`, `/round start`, then reset your character. Wait 20 s, then 30 s the next time |
| Stopping | `/round end`. No new round starts until `/round start` |

For anything between two players (the Hunter hitting the Survivor, loud pings, a
Savior near a lever, Echo Sense) use Studio's **Test** tab with a local server and
2 or 3 players. Each player types their own `/role`, then one types `/round start`.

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
└── ExitGates           Folder
    ├── Gate1           Model with a Part "Zone", and optionally a "Door"
    ├── Gate2
    └── Gate3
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
- **A heli** (optional, not part of the round yet): give its Model the tag
  **`Heli`** (Tags in the Properties window, or `model:AddTag("Heli")`). While a
  round runs, the Survivor and the Saviors see a HELI marker that follows it. Set
  its PrimaryPart, so its pivot moves along, and its ModelStreamingMode to
  Persistent. Nothing else happens: it isn't a way out.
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

## How a round opens its exit

- **All 5 levers done**: one random gate opens. Everyone gets a message, and the
  Survivor and the Saviors see a marker on it.
- **0:00 without all levers done**: one random gate opens anyway, and overtime
  starts. The Survivor and the Saviors only hear that an exit has opened
  somewhere. The Hunter sees a mark on every gate until the end. If the Survivor
  still finishes the levers, the open gate is shown as above.
- The Survivor not out when overtime ends: the Hunter wins.

There is no extraction point anymore. A part named `Extraction` left in the map
does nothing.

## Change the numbers

In `src/shared/RoundConfig.luau`:

| What | Field |
|---|---|
| Players needed (live / Studio) | `MinPlayers`, `StudioMinPlayers` |
| Lengths of the phases | `LobbySeconds`, `PrepSeconds`, `OvertimeSeconds`, `EndSeconds` |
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
`RoundEndsAt`, `LeversDone`, `ExitPosition`, the player's `RoundRole` and more).

- `server/Round/init.luau` runs the round. The rest of that folder is its parts:
  who plays (`Roster`), bodies (`Spawner`), markers (`Map`), `Levers`, `Exits`,
  `Pings`, and the Survivor's loadout (`SurvivorKit`, `Items`).
- `client/Round` shows it.
- `client/SurvivorMovement.luau` is empty on purpose: the Survivor's own movement
  goes there. Its comments say when each function is called.
- The round makes every body (`Players.CharacterAutoLoads` is off while the game
  runs). To respawn someone from other code, use `Spawner.spawn`.
- Money is in memory only, like the shop: rejoining starts over.
