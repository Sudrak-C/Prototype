# Adding a character

Each character is one file in `src/shared/Characters/`. The game finds every file there automatically: there's no list to update.

## Steps

1. Copy the closest existing file:
   - `Rake.luau`: a Protector with an attack ability (Pounce) and a buff (Frenzy).
   - `Wendigo.luau`: a Hunter with its own body, combo, a grab and a buff.
   - `SirenHead.luau`: a Protector with its own body, combo and two wind-up abilities (a cone and an area).
2. Rename the copy, e.g. `Ghoul.luau`, and change the variable name inside it.
3. Set:
   - `Id`: lowercase and unique. You switch to it with `/char <Id>`.
   - `DisplayName`
   - `Role`: `"Protector"`, `"Survivor"` or `"Hunter"`. Hunters automatically get Overload and an `R` (ultimate) slot.
   - `Stats.MaxHealth` and `Stats.WalkSpeed`
   - Optional `Sprint = { ... }`: override any field of `MatchConfig.Sprint` (`MaxStamina`, `DrainPerSecond`, `RegenPerSecond`, `RegenDelay`, `RefillMinimum`, `SpeedMultiplier`). Anything you leave out uses the default. `Wendigo.luau` has an example.
   - Optional `Rig = { ... }`: use a custom body instead of the player's avatar (see below).
4. Edit or replace the abilities under `Abilities.Q`, `Abilities.E` and (Hunters only) `Abilities.R`. Set a slot to `nil` to leave it empty; it shows as `-` on the HUD.
5. Sync with Rojo, then in Studio type `/char <Id>`.

## Own combo, grabs and Overload

`Wendigo.luau` uses all of these except `DeathAnimation`, with its numbers in `src/shared/WendigoConfig.luau`. `SirenHead.luau` and `src/shared/SirenHeadConfig.luau` work the same way.

- `Combo`: the character's own left-click hits and animations (`CombatTypes.ComboDef`). A hit with a `Radius` is an area attack; the others use the `Hitbox` and `Range` of their hand, plus `Punch.Cone`. `Aim` turns free-camera clicks towards whoever the camera looks at; a hit can have its own. The next hit is allowed once the current clip reaches its `ComboAdvanceFraction`.
- `OnOverload(ctx)`: runs on the server when it enters Overload. Use `ctx.playAnimation(clip)` and `ctx.lockMovement(seconds)`.
- `ParryAnimation`: played on F (`CombatTypes.ParryClip`).
- `DeathAnimation`: played when it dies (`CombatTypes.DeathClip`), then held until the respawn. Only for characters with a `Rig`. It doesn't change when you respawn.
- `Preload`: list every attack, parry, death and Overload animation. They're loaded before the character can act, so first uses don't hitch. In Studio the server prints each one's length and event markers on start.
- An ability with a `Vignette` table darkens the user's own screen while its buff runs. The buff id must be the ability's `Name`.

## Sound attacks

An ability with `Sound = true` and `Distortion = { Duration, Intensity, Radius }` shows a sound wave (rings, a wobbling view, a little blur) on the screen of everyone it reaches, never on the attacker's own. It needs `ctx.cast`, and shows when the cast hits. If the ability has an `Attack` with a `Cone`, only that slice counts; otherwise everyone within `Radius`. It's only looks. `src/shared/SoundWaveConfig.luau` sets how strong `Intensity` 1 is.

## Custom bodies

`Wendigo.luau` uses its own model through a `Rig` table (fields are described in `CombatTypes.RigDef`).

- The model lives in Studio at `ServerStorage.Rigs.<Model>`. It isn't in this repo, and Rojo is set to leave that folder's contents alone.
- It needs a `HumanoidRootPart` (pivot on the floor) holding a weld named `MeshOffset` to the mesh. Mixamo rigs also keep their `AlignMixamoAnimations` script.
- Animation ids and settings are in `src/shared/AnimationConfig.luau`.
- Dev command: `/anim idle | walk | run | strafel | strafer | back | off`.

## Movement and camera (all characters)

- Speed is `WalkSpeed` × sprint × buffs, set only by the server. Direction never changes it. `/speed` (developers) shows your real speed.
- `CameraConfig.luau` holds the Ctrl camera lock, crosshair, phone button and turning settings. While locked the camera looks over the right shoulder; a character's optional `LockOffsetScale` (default 1) multiplies that offset for big bodies, and `/lockside` (developers) switches shoulders. Set `Crosshair.Image` to use your own crosshair.
- A new menu must call `CameraLock.setMenuOpen("Name", true)` when it opens and `false` when it closes, so the mouse is released.

## Ability fields

| Field | Required | What it does |
|---|---|---|
| `Name` | yes | Shown on the ability slot. Its icon comes from `UiConfig.Icons.Abilities[Name]`. |
| `Cooldown` | yes | Seconds. The server enforces it. |
| `Aim` | no | Aim assist (`CombatTypes.AimDef`): the attack goes towards whoever the camera looks at, and the body turns to them. Never moves the camera. Used by `openAttack`, `startHitbox`, `grab` and `leap`. |
| `Server(ctx)` | yes | Runs on the server after it has checked key, cooldown, alive and not stunned. Without it the slot counts as empty. |
| `Client(ctx)` | no | Runs on the user's client straight away, for movement and hitboxes. |
| `Sound`, `Distortion` | no | See Sound attacks. |
| anything else | no | Your own numbers (damage, speeds, durations). Keep them in the ability table so the file holds all the tuning. |

### What `ctx` gives you

Server:
- `ctx.openAttack(attack)` tells the server to accept hits for this ability.
- `ctx.addBuff(id, { Speed, Damage, AttackCooldown, AttackSpeed }, seconds)` adds multipliers. `AttackSpeed` speeds up the whole left-click combo, animations included. Using the same id again refreshes the buff.
- `ctx.grab(grab)` grabs whoever is in front and carries them (`CombatTypes.GrabDef`).
- `ctx.cast(cast, onHit)` plays a wind-up (`CombatTypes.CastDef`) and calls `onHit` at its `HitTime`. Until `RecoverTime` the user is slower and can't do anything else. Being stunned cancels it. Inside `onHit`, use `openAttack` with a `Cone`, or `hitArea`.
- `ctx.hitArea(attack)` hits everyone around right now (`CombatTypes.AreaDef`).
- `ctx.player`, `ctx.character`, `ctx.humanoid`, `ctx.root`, `ctx.ability`

Client:
- `ctx.startHitbox(attack)` runs the hitbox, which follows your character.
- `ctx.leap(forwardSpeed, upSpeed, seconds)`
- `ctx.player`, `ctx.character`, `ctx.humanoid`, `ctx.root`, `ctx.ability`

### Melee attacks

A hitting ability needs both halves, using the same `attack` table:

```lua
Client = function(ctx) ctx.startHitbox(ctx.ability.Attack) end,
Server = function(ctx) ctx.openAttack(ctx.ability.Attack) end,
```

`attack` fields: `Id`, `Damage`, `Stun` (seconds), `Knockback` (studs/s), `Slow = { Multiplier, Duration }`, `Parryable` (default true; set false for unparryable), `Range`, `MaxTargets`, `Hitbox = { Size, Offset, Height, ActiveTime }` (`Offset` forwards, `Height` upwards and optional). An optional `Cone = { Radius, Angle, Height }` (add it together with `Aim` for the Wendigo's forgiving hits) hits everyone in a wide slice too, and makes the server test the attack itself with `HitLatencyForgiveness`. The server checks every hit and sends it through `Damage.apply`, so parry, stun, slow, knockback and Overload all apply automatically.

Shared rules, such as M1, parry, Overload and knockback, stay in `src/shared/CombatConfig.luau`.
