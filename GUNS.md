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
| Right mouse button | hold to aim: everything gets bigger, but not your own body |
| Shift | sprint, at once: also out of aiming, which it ends |
| Mouse wheel | the camera closer or further away, with the gun out |
| R | reload, also while sprinting; firing on empty does it too |

| Name | Model | |
|---|---|---|
| Warden | USP | reliable sidearm |
| Wasp | MP7A1 | fast, short range |
| Shrike | Kriss Vector .45 | even faster, even shorter |
| Kodiak | AKM | all-round, slower shots that hit and kick hard |
| Ranger | M4A1 | all-round, accurate, even fire, long reload |
| Mule | Mossberg | slow pump shotgun, big damage up close |
| Breaker | Spas 12 | quicker, weaker shotgun |
| Hail | M249 | the most powerful: 80 bullets of 2.5 damage, 200 in all. Slow to carry, 5 seconds to reload |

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
| `tests/` | checks that run without Studio, see the end |

The models are in the place, not in the repo: **ReplicatedStorage.GunPack**. Rojo leaves that
folder alone. Without it, or without one of the models, there's a warning in the output and a
plain block takes the gun's place.

## How a gun is held

A gun has a `Pose`, made of one of two sets in `GunConfig`: `PISTOL` (Warden) and `LONG` (all the
others). What's different for one gun is with that gun, in `posed(...)`. A set has a stance for
everything they do:

| Stance | When |
|---|---|
| `Hold`, `Aim` | also while walking, crouching, sliding and jumping |
| `Sprint` | lowered: sprint (but not in a reload or right after a shot), vault, wall run, blocked |
| `Crawl` | lying still. While crawling on, the right hand carries it lowered |
| `Up`, `Out`, `Front` | the three poses of a reload; the body keeps the `Twist` it had |

- A stance says where the gun is (`At`: the right hand, from the middle of the chest; `Turn`), how
  far the body twists (`Twist`), where on the end of each arm the grip lies (`Right`, `Left`), how
  far back on the gun the left hand is (`Along`), and how far the head leans to the stock
  (`Cheek`). The arms follow from that, so the hands are always on the grips.
- **Long guns: the stock is on the front of the right shoulder**, in `Hold` and in `Aim`. `Stock`
  is its end on the model. It's fixed there: the gun turns around it when they look up and down,
  and goes along with every step and crouch.
- The body turns sideways, 40 to 43 degrees, so the left shoulder comes forward. Without that the
  left hand can't reach the front. Looking up or down turns it a little further. Head and legs
  keep facing forward.
- The right hand is on the pistol grip, the left one **under the front**, before the magazine. It
  only leaves the gun in a reload.
- `Hold` is at upper chest height with the muzzle 4 degrees down, `Aim` a bit higher, next to the
  cheek and under the eyes. The Hail stays at chest height in both. It comes up slower (`Raise`)
  and sways (`Sway`). That's only looks: when it may fire is `RaiseSeconds` for every gun.
- The gun lies on **top** of the end of the arm blocks: arms are 1 stud thick and hide it
  otherwise. About 60% of it or more should be visible from the right and the front right. How
  it's held comes first.
- When you change a pose, look at it: GUN DISPLAY, ONE GUN, CLOSE UP, all four sides, and a held
  reload. Numbers alone looked right before and it wasn't. Then run the tests.
- `Scale` makes our copy of a gun bigger, with its muzzle and grips. `GunPack` stays as it is.
- The movement's lean goes on under it: legs and hips keep it, arms, head and gun stay on the aim.
- `Crawl` as a `MoveState`: they shoot only while lying still, very steadily (`Spread` x the
  state's number in `GunConfig`).

## Shots and camera

The numbers come from a reference video: `Camera`, `Punch`, `Kick`, `Reload` and `Effects` in
`GunConfig`.

- **The camera makes the punch, the gun barely moves.** `Punch` is what one shot of the Ranger does
  to the view; `Recoil.Punch` of a gun is x that, `Recoil.Slower` x its time. It never moves the
  aim. Only the climb does that: `Recoil.Up` degrees a shot, at most `Recoil.Climb`, and it comes
  back with `Recoil.Recover`. While aiming a shot widens the view less, as that's narrower.
- **Aiming** narrows the view to 55 degrees, so targets are bigger. The own body stays as big as it
  was with 87 (`Aim.BackFov`), because the camera goes further back for it by itself
  (`GunMath.camera`): 4 studs instead of 2.2. Change `Aim.Fov`, or "AIM ZOOM" in the panel, and the
  rest follows. What's in front of or behind the middle of the body moves a little on the screen.
- The camera's places are counted from the HumanoidRootPart. With a gun out it's over the **right
  shoulder** (`Camera.Hold`: 1.75 right, 2.4 up, 5.3 back), so the crosshair is never on the own
  body. The wheel changes only how far back. Aiming goes on from there in one move. Walls bring it
  closer; with one right beside them it goes up over the head first.
- **Every shot goes where the crosshair is**, at any distance. The barrel turns to that place too
  (`Pose.aimAt`). If a wall is between the muzzle and that place, the shot starts further back, on
  the crosshair's line beside the body (`startOf` in `client/Gun`); the server checks it from there.
- The crosshair is laid out over the whole screen, with the top bar and a phone's notch. While a
  shot shakes the view it stays on the place the bullets go to.
- **The crosshair** (`Hud` in `GunConfig`) is plain white without any outline. Most guns have four
  short lines around a dot, and only the dot while aiming. They open with the spread but aren't its
  real size: that would be far too wide. A shotgun has four curved lines instead, one in each
  corner, also while aiming. They're parts of one circle, which is `Hud.Ring.Size` (35%) of the **real spread**, worked out
  from the screen's height and the field of view: about 45 to 50 pixels wide standing still at 1080p.
  The pellets land where they always did, so some of them outside the lines. While the gun can't fire everything is fainter; a reload adds a thin
  bar below.
- **A shotgun fires 9 pellets** (`Pellets`). `GunMath.pellets` spreads them over the circle, another
  pattern for every shot, the same on client and server. Each has its own tracer, puff on the wall
  (`Effects.Pellet`) and check on the server. Their damage is added up: one number and one hit
  marker per target. The other players get all 9 in one message.
- **A reload** is one timeline in shares of `ReloadSeconds`, so a slower gun does the same slower.
  The upper body stays as it was; only the arms, the gun and a little of the head move. Every part
  of it starts and ends gently, and `Reload.MixSeconds` takes it in and out, also when it's stopped
  halfway. The camera is the one of `Camera.Hold` until it's over, even while aiming is held.
- **A reload goes on through a sprint**, and can start in one: the upper body comes up for it and
  goes down again afterwards, while the legs and the lean keep sprinting. Starting to slide, a vault,
  a wall run and everything that blocks them ends it, here and on the server.

- **A gun never makes a sprint wait.** Aiming and firing keep it back (`SprintInput.hold`) for exactly
  as long as they last, and so do the slows (`HoldWalk`, `AimWalk`, `ReloadWalk`, through
  `LocalState.gunSlow`). If Shift was held, the sprint is back in that very frame. Whichever of Shift
  and the aim button is pressed last wins.
- **Tapping fire in a sprint:** the first shot stops it for `RaiseSeconds`, while the gun comes up. After
  that the gun stays up until `StayUp` (0.15 seconds) after it could fire again, though they sprint
  already: the next tap fires at once, without slowing them, and the gun doesn't bounce. That's 0.35
  seconds after a shot for the Warden, 0.57 for the Breaker and 1.06 for the slow Mule.
- For the server such a shot isn't in a sprint: the client ends it just before the shot and starts it
  again right after. It counts on these messages arriving in the order they were sent.

## What keeps them cheap

- One loop (`client/Gun/Loop`) runs everything: the guns that are out, and the lean of the
  Survivors nearby. With neither it stops.
- Each client builds the gun in the hands from `GunPack` itself, without shadows or collision.
  The server only says which gun it is (the attribute `HeldGun`).
- The shooter sees a shot at once. Others get one small message (`GunShot`), a few shots
  together for fast guns, and none beyond `Far` in `GunQuality`.
- Nothing is made per shot: every effect comes from a pool with a limit in `GunQuality`. `PerShot`
  there has to be at least a shotgun's 9 pellets, or some of them aren't seen.
- The server first looks whether a shot passes near someone, and reads their bones only then,
  once per shot.

In `GunPack`, set MeshParts to `CollisionFidelity = Box` and the cheapest `RenderFidelity`
that still looks good. Only Studio can change those two.

## Test panel

F8 or `/gunpanel`. Only for developers (`Commands.isDeveloper`), checked again by the server on
every click. The guns work while it's open: clicks beside the
panel fire and aim. F6 lets you look around with the mouse as in the game, and gives it back.

| Section | |
|---|---|
| GUNS | takes a gun; makes you the Survivor first |
| QUICK, LOOP, CAMERA | ammo cheats, slow motion, repeating a move, flying around |
| LAG CHECK | live numbers, a switch for everything that costs speed, RUN TEST |
| MATCH VIEW, RELOAD | 1 to 12 hold you and the camera like the reference pictures; a slider holds a reload anywhere |
| CAMERA AND SHOT | NOT AIMING right, up and back, the same for aiming, AIM ZOOM, the punch of a shot and the gun's kick, the size of the shotgun crosshair, "camera shake" 0 to 150%; for all guns, on your screen |
| SLIDERS | the numbers of the gun you picked, first of all GUN HEIGHT for hold and aim: damage, fire rate, magazine and spare ammo (which fill the guns at once), recoil. Below them the total damage, the damage per second and the seconds to kill a Hunter; COPY VALUES to save them in `GunConfig` |
| GUN DISPLAY | all guns on stands, and dummies holding them, on your screen only. ONE GUN, CLOSE UP and NEXT GUN show one alone, from the front, right, left and behind. Also "reload while sprinting" |
| MOVEMENT | any movement clip on a dummy, the Survivor's speeds and lean (`SURVIVOR_MOVEMENT.md`) |
| MONSTERS | every character with a rig, to shoot at, with the real hitboxes |
| SOUNDS | every sound of the old guns in `ServerStorage.OldGuns`, to play and try out |

Closing it takes away everything it made. Changed numbers count for the whole server until
RESET, or until the last one who changed some leaves; what says "your screen" is only there. The
code is in `client/GunLab`, `server/GunLab`, `shared/GunTuning`, `MovementTuning`, `LiveNumbers`
and `GunLabConfig`.

The display has a roof and its own lamps: in the game's sun one side of a dummy glows and the
other is almost black. Colours and lamps (`GunLabConfig.Display`) belong together. Much brighter
lamps make the light arms glow.

## Add or swap a gun

1. Put a Model in `GunPack`, built like this:
   - `PrimaryPart` is a small invisible part named `Root`, where the right hand holds the grip.
     Its front looks along the barrel.
   - Every other part is welded to `Root` or to a part that is. Nothing anchored.
   - What moves hangs on a `Motor6D` inside `Root` named `Mag`, `Bolt` or `Pump`, its `C0`
     without a rotation. All three are optional.
   - Attachments in `Root`: `Muzzle`, `Eject`, `RightGrip`, `LeftGrip`.
   - The right size for an R6 body: a rifle is about 3.5 studs long, a pistol 1.3.
2. Add an entry to `Guns` in `GunConfig`, with the model's name as `Model`, one of the two pose
   sets, and a `Scale`. The menu, the hotbar, its picture and the commands follow by themselves.
   For a long gun, give `posed` the end of its stock, and move `Hold` and `Aim` forward or back
   (the last number of `At`) until that's on the shoulder.
3. `Reload = "Mag"` needs a `Mag`. Without one use `"Tilt"`. `"Shell"` loads one at a time.

To change a gun's model only, change `Model`. Never rename an `Id` that's in use.

## Balance

Both Hunters have 400 health. Someone who lands 70% of all the ammo of two guns does about 240,
60% of that. So `Damage x Pellets x (Mag + Spare)` should stay around 170 for every gun,
and at 200 for the Hail, which is meant to be the strongest.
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
The sounds of a bullet hitting (`Sound`, `HeadSound`, `KillSound`) are in the `Gun` profile in
`HitFeedbackConfig`.

## What the server checks

That the gun is theirs and in the hands, the ammo, the fire rate, the reload, their `MoveState`,
that the shot starts near the body, that no wall is in the way, the range, and that it could
really hit that target where it is now or was up to 0.35 seconds ago. The allowances are in
`GunConfig.Server`. Skinned monsters are hit along their bones; how thick they are is
`GunConfig.Bodies`.

## Tests

They run the real code with [Lune](https://github.com/lune-org/lune), without Studio. From the
repo's folder:

```
lune run tests/all                    everything, about a minute
lune run tests/poses -- list          the numbers of every pose
lune run tests/shots -- Kodiak list   the shots of one gun
```

| | |
|---|---|
| `poses` | the hands on the gun, the stock on the shoulder, arms not too far out, every gun in every stance, looking up and down |
| `reload` | every gun's whole reload at 60 frames a second: no joint jumps, the body doesn't turn, the magazine comes out, the sounds are in order; standing, walking, crouching, sprinting, aiming, with a sprint that starts or ends in it, stopped halfway |
| `sprint` | frames until a sprint starts, after everything a Survivor can do, with Shift held and with Shift pressed after it, at 0, 100 and 200 ms ping (has to be 1); no stutter and nothing taken back by the server; what still stops a sprint; the gun doesn't bounce while tapping fire |
| `numbers` | the damage in every gun, and that the panel's sliders change, copy and reset it |
| `zoom` | while aiming the own body is where it was on the screen, all the way in and out; the camera at walls behind |
| `pellets` | 9 pellets fired, shown, checked and told to the others; spread over the circle and inside the real spread on every screen, the size of the shotgun crosshair; one hit per target; the crosshairs of all guns |
| `shots` | crosshair, barrel, bullet and the server's hit are the same place: near, middle and far, hip and aim, every zoom, walls all around; nothing of the own body in the crosshair |

What the tests know of a model (its muzzle, front grip, magazine) is in `tests/guns.luau`. Add a
new gun there. They can't see whether a pose looks right.
