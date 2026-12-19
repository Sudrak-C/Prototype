# Adding a character

Each character is one file in `src/shared/Characters/`. The game finds every file there automatically: there's no list to update.

## Steps

1. Copy the closest existing file:
   - `Rake.luau`: a Protector with an attack ability (Pounce) and a buff (Frenzy).
   - `Wendigo.luau`: a Hunter with its own body, combo, a grab and a buff.
   - `SirenHead.luau`: a Protector with its own body, combo and two channelled abilities (a cone and an area).
2. Rename the copy, e.g. `Ghoul.luau`, and change the variable name inside it.
3. Set:
   - `Id`: lowercase and unique. You switch to it with `/char <Id>`.
   - `DisplayName`
   - `Role`: `"Protector"`, `"Survivor"` or `"Hunter"`. Hunters automatically get Overload and an `R` (ultimate) slot.
   - `Stats.MaxHealth` and `Stats.WalkSpeed`
   - Optional `Sprint = { ... }`: override any field of `MatchConfig.Sprint` (`MaxStamina`, `DrainPerSecond`, `RegenPerSecond`, `RegenDelay`, `RefillMinimum`, `SpeedMultiplier`). Anything you leave out uses the default. `Wendigo.luau` has an example.
   - Optional `TargetRoles = { Hunter = true, Dummy = true }`: the only roles its attacks hit and aim at. Without it they hit everyone. `SirenHead.luau` has an example.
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

## Channelled and sound attacks

`ctx.channel(cast, attack)` plays a clip and keeps hitting until it ends. Siren Head's Sonic Blast and Deafening Cry use it.

- `cast` is a `CombatTypes.ChannelDef`. The sound, the hits and the waves start at `HitTime` (0 = on the key press) and stop at `RecoverTime` (1 = the end of the clip). The waves stop `EndFade` before the end of the clip, when it starts to blend out. With `LockMovement = true` the user can't walk or jump the whole time, but can still turn.
- `attack` with a `Cone` hits that slice (and its `Hitbox`); with a `Radius` it hits everyone around. Who is in reach is checked again every `TickInterval` seconds, with the same forgiveness as other hits. Everyone is hit once, also if they walk in later.
- Dying, being stunned or being parried stops it at once.
- `Hold = true` on the ability (next to `Cooldown`) makes it a held channel: it goes on while the key is held and stops when it's let go, the same way as an interrupt. It always lasts `MinHoldTime` seconds and never longer than the clip, also if the key is still held. The cooldown starts on the key press. The client sends the release with the press's `seq` over `AbilityRequest`; the server only ends that player's channel with that `seq`. Sonic Blast uses it.
- Only the character's `TargetRoles` are hurt, pushed or slowed. Everyone else in reach still gets the effect on their screen.
- An ability with `Distortion = { Intensity }` (0 to 1) is also felt by everyone in reach, for as long as they're in it. `VfxConfig.Roles` says how, per role: the Hunter gets the most, Saviors a lot, Survivors only rings and blur (their view never moves). `Caster` is the one doing it, `Nearby` anyone within `NearbyRange` times the reach.

### How they look

Everything is in `src/shared/VfxConfig.luau`: the texture ids, the tint, the limits (`MaxPlanes`, `Glass.MaxBubbles`), the camera shake, and one group per attack. Waves reach exactly as far as the attack in `SirenHeadConfig.luau`, so you never set their range.

- An attack is a list of layers in four sets: `Release` (key press), `Stream` (all the time), `Pulse` (every `PulseInterval`) and `Beat`. Nothing new appears once the clip starts to blend out or is interrupted. One line is one layer, so you can add, copy or delete lines without touching code. The top of the file explains every field.
- `/vfxtest` (developers) puts a Siren Head in front of you that repeats both attacks without damage. Run it again to stop. `VfxConfig.Test` sets where it stands and whether you feel the camera shake as if it were yours.
- `Origin.Bone` is where the waves come from. They follow it as the animation moves it. The client prints the bone it found once; without one it warns and uses the Head part.
- `client/SoundVfx.luau` draws the waves for everyone, `client/VfxPool.luau` handles the parts, `client/SoundWave.luau` decides what each player feels. The server only sends the start and the stop (remote `Effects`); the waves also stop if the caster's clip does.
- `client/CameraShake.luau` is the only script that shakes the camera. Use its `kick` and `hold` for anything else that should shake. It never changes where you aim, and does nothing with Roblox's "Reduce Motion" setting on.
- Another character's channel gets its own waves by adding its attack to `ATTACKS` (`client/SoundVfx.luau`) under its `Attack.Id` and a group with the same name in `VfxConfig`.
- For a new texture, set `Fill` to the part of the image's width the drawing takes up, or rings end short of the real range.
- The steady rings are in `Pulse`. Their `Delay`s spread them evenly over one `PulseInterval`, so change both together.
- Every ring fades in and out over `FadeIn` and `FadeOut` (shares of its life). `FadeFrom` is its transparency at its clearest.
- `Bubble` in an attack's group sets its glass bubbles, which grow and bend the view behind them: one at the start and the next when the last one is `NextAt` through its `Time`, so they don't sit inside each other (Roblox hides glass behind glass). `StartTransparency` is how strong they bend and has to be above 1; further above 1 also makes them shinier. `VfxConfig.Glass` has the rest. They only show on high graphics quality and never on phones. Turn them off with `Glass.Enabled = false`.
- The bubbles (`client/DistortionBubble.luau`) use a side effect of Roblox's Glass that isn't an official feature. An update broke it for a few days in November 2026. Everything else still shows without it.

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

## In a round

`ROUND_SETUP.md` explains the round itself.

- **Which character someone gets.** The roll picks an entity by its shop name, and the round looks up its character with `Registry.findByName`: "Siren Head" is the character with the `Id` `sirenhead`, or with that `DisplayName`. So a new character is used in rounds as soon as its name matches the one in `ShopConfig`. Entities without a character aren't picked for real players; if none in their list has one, they get `RoundConfig.FallbackEntities`.
- **The Survivor** is always the player's own avatar (the default character). Their health, damage reduction, speed, stamina, perks and consumables come from the equipped loadout: values in `ArmoryConfig`, code in `server/Round/SurvivorKit.luau` and `Items.luau`.
- **The Survivor's own movement** goes in `client/SurvivorMovement.luau`.
- **Sides.** The Survivor and the Saviors can't hurt each other while a round runs (`RoundConfig.FriendlyFire`). Outside rounds nothing changed. `TargetRoles` still applies on top.
- **Damage.** `Damage.apply` also reads two attributes on the target's model: `Invulnerable` (nothing happens to it; the held Hunter has it) and `DamageReduction` (0.25 = 25% less). `Damage.onHit(fn)` calls `fn(info, target, dealt)` after every hit that wasn't parried.
- **Tools.** Left click uses the item in your hand instead of punching.

## Ability fields

| Field | Required | What it does |
|---|---|---|
| `Name` | yes | Shown on the ability slot. Its icon comes from `UiConfig.Icons.Abilities[Name]`. |
| `Cooldown` | yes | Seconds. The server enforces it. |
| `Aim` | no | Aim assist (`CombatTypes.AimDef`): the attack goes towards whoever the camera looks at, and the body turns to them. Never moves the camera. Used by `openAttack`, `startHitbox`, `grab` and `leap`. |
| `Server(ctx)` | yes | Runs on the server after it has checked key, cooldown, alive and not stunned. Without it the slot counts as empty. |
| `Client(ctx)` | no | Runs on the user's client straight away, for movement and hitboxes. |
| `Distortion` | no | See Channelled and sound attacks. |
| anything else | no | Your own numbers (damage, speeds, durations). Keep them in the ability table so the file holds all the tuning. |

### What `ctx` gives you

Server:
- `ctx.openAttack(attack)` tells the server to accept hits for this ability.
- `ctx.addBuff(id, { Speed, Damage, AttackCooldown, AttackSpeed }, seconds)` adds multipliers. `AttackSpeed` speeds up the whole left-click combo, animations included. Using the same id again refreshes the buff.
- `ctx.grab(grab)` grabs whoever is in front and carries them (`CombatTypes.GrabDef`).
- `ctx.cast(cast, onHit)` plays a wind-up (`CombatTypes.CastDef`) and calls `onHit` at its `HitTime`. Until `RecoverTime` the user is slower (`MoveMultiplier`) or can't move (`LockMovement`), and can't do anything else. Being stunned cancels it. Inside `onHit`, use `openAttack` with a `Cone`, or `hitArea`.
- `ctx.hitArea(attack)` hits everyone around right now (`CombatTypes.AreaDef`).
- `ctx.channel(cast, attack)` keeps hitting until the clip ends. See Channelled and sound attacks.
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
