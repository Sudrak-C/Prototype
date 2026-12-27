# The Survivor's guns

Only the Survivor has guns: two at a time, picked in the loadout menu (WEAPONS), in slots 1 and
2 of the hotbar. They hurt Hunters and dummies. Bullets fly through Saviors.

## Try it

1. `/char survivor` in the chat, also outside a round.
2. `/range` builds dummies with a Hunter's 400 health and walls in front of you. Again removes it.
3. `/gun <name> [1 or 2]` puts a gun in a slot, `/guns` lists them, `/ammo` fills both.

| Key | |
|---|---|
| 1, 2 | take the gun; the same key again puts it away |
| Left mouse button | fire; hold it with an automatic gun |
| Right mouse button | hold to aim: the camera goes close and wide |
| Mouse wheel | the camera closer or further away, with the gun out |
| R | reload; firing on empty does it too |

| Name | Model | |
|---|---|---|
| Warden | USP | reliable sidearm |
| Wasp | MP7A1 | fast, short range |
| Shrike | Kriss Vector .45 | even faster, even shorter |
| Kodiak | AKM | all-round, slower shots that hit and kick hard |
| Ranger | M4A1 | all-round, accurate, even fire, long reload |
| Mule | Mossberg | slow pump shotgun, big damage up close |
| Breaker | Spas 12 | quicker, weaker shotgun |
| Hail | M249 | huge magazine, slow to carry, 5 seconds to reload |

## Where things are

| File | |
|---|---|
| `shared/GunConfig.luau` | every number, name, pose and sound id |
| `shared/GunMath.luau`, `GunRay.luau`, `GunModel.luau` | spread and damage, what a shot hits, the model |
| `server/Round/Guns.luau` | decides everything: ammo, fire rate, reloads, hits |
| `server/Round/GunDev.luau` | the commands and the range |
| `client/Gun/` | keys (`init`), the gun on a body (`View`, `Pose`, `Moves`), effects, crosshair, the look of aiming, pictures |
| `shared/GunQuality.luau` | the limits: how many effects at once, how far away they show, how often the network is told |
| `shared/GunPacket.luau` | shots packed small for the other players |
| `client/SoundPool.luau`, `VfxPool.luau` | sounds and effect parts, used again and again |
| `client/CameraLock.luau`, `PlayerCamera.luau` | the camera with a gun: where it is, aiming, the climb |
| `client/CameraShake.luau` | the punch of a shot |

The models are in the place, not in the repo: **ReplicatedStorage.GunPack**. Rojo leaves that
folder alone. Without it, or without one of the models, there's a warning in the output and a
plain block takes the gun's place.

## How a gun is held

A gun has a `Pose`, made of one of four sets in `GunConfig`: `PISTOL` (Warden), `SMG` (Wasp,
Shrike), `RIFLE` (Kodiak, Ranger, Hail) and `SHOTGUN` (Mule, Breaker). A set has a stance for
everything they do:

| Stance | When |
|---|---|
| `Hold`, `Aim` | also while walking, crouching, sliding and jumping |
| `Sprint` | lowered: sprint, vault, wall run, blocked |
| `Crawl` | lying still. While crawling on, the right hand carries it lowered |
| `Up`, `Out`, `Front` | the three poses of a reload |

- A stance says where the gun is (`At`, `Turn`), how far the body twists (`Twist`), and where on
  the end of each arm the grip lies (`Right`, `Left`). The arms follow from that, so the hands are
  always on the grips. Try it out with the POSE sliders of the test panel.
- The grips lie at the **end** of the arm blocks, never inside: arms are 1 stud thick and hide a
  gun completely otherwise.
- `Scale` makes our copy of a gun bigger, with its muzzle and grips. `GunPack` stays as it is.
- The movement's lean goes on under it: legs and hips keep it, arms, head and gun stay on the aim.
- `Crawl` as a `MoveState`: they shoot only while lying still, very steadily (`Spread` x the
  state's number in `GunConfig`).

## Shots and camera

The numbers come from a reference video: `Camera`, `Punch`, `Kick`, `Reload` and `Effects` in
`GunConfig`.

- **The camera makes the punch, the gun barely moves.** `Punch` is what one shot of the Ranger does
  to the view; `Recoil.Punch` of a gun is x that, `Recoil.Slower` x its time. It never moves the
  aim. Only the climb does that (`Recoil.Up`, at most `Recoil.Climb`).
- The camera's places are counted from the HumanoidRootPart. Walls bring it closer.
- **A reload** is one timeline in shares of `ReloadSeconds`, so a slower gun does the same slower.
  `ReloadTurn` is how far the upper body twists. It's only looks: the real body and its hitbox
  don't turn. The camera is the one behind them until it's over, even while aiming is held.

## What keeps them cheap

- One loop (`client/Gun/Loop`) runs everything, only while someone has a gun out.
- Each client builds the gun in the hands from `GunPack` itself, without shadows or collision.
  The server only says which gun it is (the attribute `HeldGun`).
- The shooter sees a shot at once. Others get one small message (`GunShot`), a few shots
  together for fast guns, and none beyond `Far` in `GunQuality`.
- Nothing is made per shot: every effect comes from a pool with a limit in `GunQuality`.
- The server first looks whether a shot passes near someone, and reads their bones only then,
  once per shot.

In `GunPack`, set MeshParts to `CollisionFidelity = Box` and the cheapest `RenderFidelity`
that still looks good. Only Studio can change those two.

## Test panel

F8 or `/gunpanel`. Only for developers (`Commands.isDeveloper`), checked again by the server on
every click. F6 gives the mouse to the gun and back.

| Section | |
|---|---|
| GUNS | takes a gun; makes you the Survivor first |
| QUICK, LOOP, CAMERA | ammo cheats, slow motion, repeating a move, flying around |
| LAG CHECK | live numbers, a switch for everything that costs speed, RUN TEST |
| MATCH VIEW, RELOAD | 1 to 12 hold you and the camera like the reference pictures; a slider holds a reload anywhere |
| CAMERA AND SHOT | where the camera is, the punch of a shot, "camera shake" 0 to 150%; for all guns, on your screen |
| SLIDERS | the numbers of the gun you picked; COPY VALUES to save them in `GunConfig` |
| GUN DISPLAY | all guns on stands, and dummies holding them, on your screen only |
| MOVEMENT | any movement clip on a dummy, the Survivor's speeds and lean (`SURVIVOR_MOVEMENT.md`) |
| MONSTERS | every character with a rig, to shoot at, with the real hitboxes |
| SOUNDS | every sound of the old guns in `ServerStorage.OldGuns`, to play and try out |

Closing it takes away everything it made. Changed numbers count for the whole server until
RESET, or until the last one who changed some leaves; what says "your screen" is only there. The
code is in `client/GunLab`, `server/GunLab`, `shared/GunTuning`, `MovementTuning`, `LiveNumbers`
and `GunLabConfig`.

The game's own Lighting shines on the display too, and its Bloom makes bright things glow. Keep
the display's colours and lamps (`GunLabConfig.Display`) dark enough.

## Add or swap a gun

1. Put a Model in `GunPack`, built like this:
   - `PrimaryPart` is a small invisible part named `Root`, where the right hand holds the grip.
     Its front looks along the barrel.
   - Every other part is welded to `Root` or to a part that is. Nothing anchored.
   - What moves hangs on a `Motor6D` inside `Root` named `Mag`, `Bolt` or `Pump`, its `C0`
     without a rotation. All three are optional.
   - Attachments in `Root`: `Muzzle`, `Eject`, `RightGrip`, `LeftGrip`.
   - The right size for an R6 body: a rifle is about 3.5 studs long, a pistol 1.3.
2. Add an entry to `Guns` in `GunConfig`, with the model's name as `Model`, one of the four pose
   sets, and a `Scale`. The menu, the
   hotbar, its picture and the commands follow by themselves.
3. `Reload = "Mag"` needs a `Mag`. Without one use `"Tilt"`. `"Shell"` loads one at a time.

To change a gun's model only, change `Model`. Never rename an `Id` that's in use.

## Balance

Both Hunters have 400 health. Someone who lands 70% of all the ammo of two guns does about 240,
60% of that. So `Damage x Pellets x (Mag + Spare)` should stay around 170 for every gun.
Headshots do more, long distances less. Guns never stun, push or slow, so they don't fill the
Overload meter at all.

The ammo is full again with every new Survivor body, so in every round. All guns are free for
now (the end of `ArmoryConfig`), and `StartLoadout` there is what a new player begins with.

## Sounds

All of them come from the old guns, which are kept in **ServerStorage.OldGuns** (nothing in the
game uses that folder; Rojo leaves it alone). Only their sound ids were taken. An empty or
missing one is simply silent.

| | When |
|---|---|
| `Fire`, `Empty`, `Equip` | every gun |
| `Release`, `MagOut`, `MagIn`, `Bolt`, `BoltHome` | guns with a magazine, in that order; when: `Reload.Sounds` |
| `Shell`, `Pump`, `PumpHome` | the two shotguns |

None of the old guns had a shotgun's shot, so the Mule and the Breaker use the Kodiak's, slower.
A fire sound that belongs to another gun gets `BorrowedFire` with that gun's name. The sounds of
a bullet hitting (`Sound`, `HeadSound`, `KillSound`) are in the `Gun` profile in `HitFeedbackConfig`.

## What the server checks

That the gun is theirs and in the hands, the ammo, the fire rate, the reload, their `MoveState`,
that the shot starts near the body, that no wall is in the way, the range, and that it could
really hit that target where it is now or was up to 0.35 seconds ago. The allowances are in
`GunConfig.Server`. Skinned monsters are hit along their bones; how thick they are is
`GunConfig.Bodies`.
