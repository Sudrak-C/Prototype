# The Survivor's movement

Crouch, slide, slide jump, vault, wall run and wall jump, for the **Survivor only**.
Every number, key and animation is in `src/shared/SurvivorMovementConfig.luau`, with an
`Enabled` switch for each move. Hunters, Saviors and the lobby avatars don't use any of it.

## Try it

`/char survivor` works in and out of a round. `/parkour` builds a small grey course in
front of you: ledges of 4, 5.25 and 6.5 studs, two long walls, and a ramp up to a gap that
only a slide jump clears. `/parkour` again removes it.

| Key | Does |
|---|---|
| **C** | crouch on or off; while sprinting: slide |
| **Shift** | sprint |
| **Space** | jump; in a slide: slide jump; next to a wall in the air: wall jump; in a wall run: off the wall |
| none | vault: sprint into a ledge. Wall run: sprint along a wall in the air |
| **1** to **5** | the slots (`SurvivorUiConfig.luau`, `ROUND_SETUP.md`) |

- Slide, vault, wall run and wall jump take stamina (`Cost`). Without enough there's no move,
  and sprinting itself costs nothing during one.
- A slide jump lasts 0.7 seconds on flat ground (`SlideJump.AirTime`). Its height, about 12
  studs, follows from that with normal gravity, and its clip is stretched to end as the feet
  touch down. Still in the air after that, they go on to the fall animation.
- A vault always goes up to exactly the height of the ledge. Past the far side of a thin one
  they go on and fall.
- The same wall can't be run twice, and there's one wall jump, until you land.
- A stun, a grab, a push, a move lock, a lever, the helicopter, using an item or dying ends
  every move at once, and the crouch too.

## The body

The Survivor always has an **R6** version of the player's own avatar, whatever the game's
avatar setting is (`server/Round/SurvivorBody.luau`). Layered 3D clothing doesn't show on R6;
classic shirts, pants and accessories do. The loadout menu shows the same body.

## Who decides what

| Part | Does |
|---|---|
| `client/SurvivorMovement` | reads the keys, starts a move at once, does its physics and animations |
| `server/Round/SurvivorMoves.luau` | checks each move (sprinting, cooldown, blocked, the wall), takes the stamina, cancels what isn't allowed, sets `MoveState` |
| `server/Sprint.luau` | the stamina and whether someone is sprinting |
| `server/Combat/Movement.luau` | the only thing that sets WalkSpeed. Crouching is one of its slows |
| `shared/MoveRules.luau` | what both sides must agree on: what blocks a move, and which state it is |
| `client/CameraLock.luau` | turns the body, but lets go during a slide, vault or wall run |
| `client/Survivor/HoldArm.luau` | keeps the arm with an item out in front |

## For guns: one state

What the Survivor is doing is always one of these:

`Walk` (also standing still and ordinary jumps), `Crouch`, `Sprint`, `Slide` (a slide jump is
`Sprint` or `Walk` again), `Vault`, `WallRun`, `WallJump` (also the jump off a wall run),
`Blocked`.

**On the player's own client**, for whether they can shoot now, spread, recoil and poses:

```lua
local SurvivorMovement = require(script.Parent.SurvivorMovement)

local state = SurvivorMovement.state()
if state == "Blocked" or state == "Vault" then
	return -- can't shoot
end
local spread = SPREAD[state]
```

It's a moment ahead of the server, so it never feels late. Ask again for each shot; don't keep it.

**On the server**, to check a shot, and on other clients, to show someone else's gun:

```lua
local state = character:GetAttribute("MoveState")
```

- The server sets it every frame. Never set it from anywhere else.
- `nil` means it isn't a Survivor's body, so no gun.
- `Blocked` means no shooting: stunned, grabbed, pushed, locked, at a lever, on the helicopter,
  using an item, or dead.
- The server hears of a move a moment after the client. When it checks a shot, accept the state
  from up to about 0.25 s ago as well, or honest shots at the start of a slide are judged by the
  wrong state. Always refuse `Blocked`.
- To change what counts as blocked, change `MoveRules.isBlocked`; both sides follow.

**The slots.** 1 and 2 are only selected for now: `LocalState.selectedSlot` is 1 or 2 on the
client. The HUD is ready for player attributes set by the server: `HeldWeapon` shows the ammo
box. The left mouse button is free for shooting, R for reloading; Q is free too.

## Changing things

- **An animation:** its id under `Animations`. Whether it loops and its priority are set in
  `client/SurvivorMovement/Anims.luau`, not taken from the upload. The id must belong to the
  owner of the game, or it won't play.
- **A vault's animation:** the clips each vault picks from are in `Vault.Low`, `Medium` and
  `High` (`Clips`). A clip must end standing on the ledge. The kit's VaultHigh doesn't (it stops
  lying on its back in the air), so high ledges use VaultMedium.
- **Another move:** its physics in `client/SurvivorMovement/Moves.luau`, a rule in
  `server/Round/SurvivorMoves.luau`, its state in `shared/MoveRules.luau`.
- **Walls you can run on from higher up:** raise `WallRun.MinHeight`. At 3.5 a run starts as
  soon as you're off the floor, and stays at the height where it started.
