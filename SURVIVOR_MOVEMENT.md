# The Survivor's movement

Crouch, crawl, lean, slide, slide jump, vault, wall run and wall jump, for the **Survivor only**.
Every number, key and animation is in `src/shared/SurvivorMovementConfig.luau`, with an
`Enabled` switch for each move. Hunters, Saviors and the lobby avatars don't use any of it.

## Try it

`/char survivor` works in and out of a round. `/parkour` builds a small grey course in
front of you: ledges of 4, 5.25 and 6.5 studs, two long walls, a ramp up to a gap that
only a slide jump clears, and on the left a thick block and a thin one to crawl under and a
gap for a crouch. `/parkour` again removes it.

| Key | Does |
|---|---|
| **C** | crouch on or off; while sprinting: slide; while crawling: up into the crouch |
| **Z** | crawl on or off, also straight from standing |
| **Shift** | sprint, at once; also straight up out of a crouch or a crawl, and out of aiming |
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
- **Crawling** is slow (4) and flat: it fits under things a crouch doesn't. There's no jump, slide
  or sprint in it, and no getting up where there's no room. Z ends it back in whatever it began
  from. Off the ground for half a second, they're upright again. A gap needs 2.6 studs for a
  crawl and 4.4 for a crouch.
- While they crawl the torso goes through things, because the clips lay it a little into the
  floor. A box of its own (`Crawl.Box`) and the head stop them at walls instead.
- **Landings** only play a clip, by how far they fell (`Playback.Land`): no damage, no slowing,
  and moving cancels them.
- A stun, a grab, a push, a move lock, a lever, the helicopter, using an item or dying ends
  every move at once, and the crouch and crawl too. Under something too low to stand up, the
  slot shakes and the item isn't used.

## A sprint starts at once

It starts in the frame in which Shift is pressed, or in which something else ends while Shift is
held. Shift never has to be pressed again.

- **Their own screen doesn't wait for the server.** `client/SurvivorMovement` works out the sprint and
  the walk speed itself, every frame, from the keys and the server's rules, and writes them over what
  the server sends. The speed is the same sum on both sides: `shared/WalkSpeed`.
- **The server still has the say.** It does the sum for itself, takes the stamina, and checks every move.
  If it hasn't agreed after `SprintAnswer` (1 second), they walk.
- Letting go of an item or a lever counts at once too (`itemOverUntil`, `leverOverUntil` in
  `client/LocalState`), and an item is over when its time is.
- Shift in a crawl, or while lying down or getting up, stands them straight up. Under something too
  low they stay down, and come up by themselves as soon as there's room, if Shift is still held.
- Landing and the end of a wall jump don't hold it up either.

**What still stops it:** no stamina (until `RefillMinimum` is back), a stun, a grab, a push, a move lock, a
lever while it's held, the helicopter, using an item, something too low overhead, and the time a slide or
a vault takes. Aiming and firing too, but only as long as they last (`GUNS.md`).

The rules are in two places that have to stay the same: `isAllowed` in `server/Sprint` and `mayRun` in
`client/SurvivorMovement`. `tests/sprint` checks all of this with ping.

## The body

The Survivor always has an **R6** version of the player's own avatar, whatever the game's
avatar setting is (`server/Round/SurvivorBody.luau`). Layered 3D clothing doesn't show on R6;
classic shirts, pants and accessories do. The loadout menu shows the same body.

## Where it comes from

Idle, walk, sprint, jump, fall, ladder, crouch, crawl and the landings are the clips of "Ultimate
R6 Movement System", and it should feel the same: the blend times, clip speeds, camera heights
and the lean are copied from that file (`Playback`, `CameraDown`, `Lean`). Slide, vault, wall run
and wall jump are from the older parkour kit, and blend into those.

- A clip's speed follows how fast they go, so the feet don't slide: `Playback.WalkAt` is the speed
  at which it fits when played normally. Walking backwards plays the walk in reverse.
- **The lean** (`client/Lean`, its sums in `shared/LeanMath`) tilts the body the way they go,
  turns legs and torso towards it, and lunges at the start of a sprint. Everyone sees it on every
  Survivor within `Lean.Distance`. `Lean.Enabled = false` turns it off. None in a crawl, a slide,
  a vault or on a wall.
- The lean and the guns turn the same joints. Both go through `client/BodyJoints` in one loop
  (`client/Gun/Loop`): the clip first, then the lean, then the gun.

## Who decides what

| Part | Does |
|---|---|
| `client/SurvivorMovement` | reads the keys, starts a move at once, does its physics and animations (`Moves`; `Posture` for crouch and crawl; `Locomotion` for the clips between moves) |
| `client/Lean.luau` | the lean of every Survivor nearby |
| `server/Round/SurvivorMoves.luau` | checks each move (sprinting, cooldown, blocked, the wall), takes the stamina, cancels what isn't allowed, sets `MoveState` |
| `client/SprintInput.luau` | the sprint key, and `hold()`, with which a gun keeps a sprint back |
| `server/Sprint.luau` | the stamina and whether someone is sprinting |
| `server/Combat/Movement.luau` | the only thing on the server that sets WalkSpeed. Crouching and crawling are one of its slows |
| `shared/WalkSpeed.luau` | the sum of the walk speed, the same on both sides |
| `shared/MoveRules.luau` | what both sides must agree on: what blocks a move, and which state it is |
| `client/CameraLock.luau` | turns the body, but lets go during a slide, vault or wall run; the camera's height |
| `client/Survivor/HoldArm.luau` | keeps the arm with an item out in front |

## For guns: one state

What the Survivor is doing is always one of these:

`Walk` (also standing still and ordinary jumps), `Crouch`, `Crawl`, `Sprint`, `Slide` (a slide jump is
`Sprint` or `Walk` again), `Vault`, `WallRun`, `WallJump` (also the jump off a wall run),
`Blocked`.

**On the player's own client**, for whether they can shoot now, spread, recoil and poses:

```lua
local SurvivorMovement = require(script.Parent.SurvivorMovement)

local state = SurvivorMovement.state()
if state == "Blocked" or state == "Vault" then
	return -- can't shoot
elseif state == "Crawl" and not SurvivorMovement.isLyingStill() then
	return -- the hands are busy crawling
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

The guns themselves are in `GUNS.md`. Firing and aiming keep a sprint back with `SprintInput.hold`, only
while they last. They slow the walk with `Movement.slow` on the server and `LocalState.gunSlow` here. Q is still free.

Hunters hit a crawling Survivor like any other: their attacks look for the HumanoidRootPart, which
stays where it is while the body lies under it.

## Changing things

- **Speeds and lean, live:** F8, section MOVEMENT. It plays any clip on a dummy, and COPY VALUES
  gives the numbers to put into the config. The four speeds count for every Survivor on that
  server until RESET; the rest is only your screen.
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
