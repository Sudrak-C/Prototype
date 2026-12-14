# Adding a character

Each character is one file in `src/shared/Characters/`. The game finds every file there automatically: there's no list to update.

## Steps

1. Copy the closest existing file:
   - `Rake.luau`: a Protector with an attack ability (Pounce) and a buff (Frenzy).
   - `Wendigo.luau`: a Hunter with a buff and empty slots.
2. Rename the copy, e.g. `Ghoul.luau`, and change the variable name inside it.
3. Set:
   - `Id`: lowercase and unique. You switch to it with `/char <Id>`.
   - `DisplayName`
   - `Role`: `"Protector"`, `"Survivor"` or `"Hunter"`. Hunters automatically get Overload and an `R` (ultimate) slot.
   - `Stats.MaxHealth` and `Stats.WalkSpeed`
   - Optional `Sprint = { ... }`: override any field of `MatchConfig.Sprint` (`MaxStamina`, `DrainPerSecond`, `RegenPerSecond`, `RegenDelay`, `RefillMinimum`, `SpeedMultiplier`). Anything you leave out uses the default. `Wendigo.luau` has an example.
4. Edit or replace the abilities under `Abilities.Q`, `Abilities.E` and (Hunters only) `Abilities.R`. Set a slot to `nil` to leave it empty; it shows as `-` on the HUD.
5. Sync with Rojo, then in Studio type `/char <Id>`.

## Ability fields

| Field | Required | What it does |
|---|---|---|
| `Name` | yes | Shown on the ability slot. Its icon comes from `UiConfig.Icons.Abilities[Name]`. |
| `Cooldown` | yes | Seconds. The server enforces it. |
| `Server(ctx)` | yes | Runs on the server after it has checked key, cooldown, alive and not stunned. Without it the slot counts as empty. |
| `Client(ctx)` | no | Runs on the user's client straight away, for movement and hitboxes. |
| anything else | no | Your own numbers (damage, speeds, durations). Keep them in the ability table so the file holds all the tuning. |

### What `ctx` gives you

Server:
- `ctx.openAttack(attack)` tells the server to accept hits for this ability.
- `ctx.addBuff(id, { Speed, Damage, AttackCooldown }, seconds)` adds multipliers. Using the same id again refreshes the buff.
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

`attack` fields: `Id`, `Damage`, `Stun` (seconds), `Knockback` (studs/s), `Parryable` (default true; set false for unparryable), `Range`, `MaxTargets`, `Hitbox = { Size, Offset, ActiveTime }`. The server checks every hit and sends it through `Damage.apply`, so parry, stun, knockback and Overload all apply automatically.

Shared rules, such as M1, parry, Overload and knockback, stay in `src/shared/CombatConfig.luau`.
