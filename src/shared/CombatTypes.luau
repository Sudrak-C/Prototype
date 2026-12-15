--!strict
-- Shared shapes for attacks, abilities and characters.

export type HitboxDef = {
	Size: Vector3,
	Offset: number, -- studs in front of the attacker's root part
	ActiveTime: number, -- seconds the box follows the attacker
}

export type AttackDef = {
	Id: string,
	Damage: number,
	Stun: number?, -- seconds
	Knockback: number?, -- studs/second away from the attacker
	Parryable: boolean?, -- default true
	Range: number, -- max root-to-root distance (server check)
	MaxTargets: number?, -- default 1
	Hitbox: HitboxDef,
}

-- Buff modifiers: multipliers, combined by multiplying.
--   Speed: WalkSpeed   Damage: damage dealt   AttackCooldown: M1 cooldowns
export type BuffMods = { Speed: number?, Damage: number?, AttackCooldown: number? }

-- Passed to an ability's Server function (runs after the server validated
-- key, cooldown, alive and not stunned).
export type ServerContext = {
	player: Player,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	ability: any, -- the ability's table from the character file
	seq: number,
	openAttack: (attack: AttackDef) -> (), -- accept hits from the client hitbox
	addBuff: (id: string, mods: BuffMods, duration: number) -> (),
}

-- Passed to an ability's Client function (runs right away on the user's
-- client for responsiveness; the server still decides everything).
export type ClientContext = {
	player: Player,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	ability: any,
	seq: number,
	startHitbox: (attack: AttackDef) -> (), -- pair with ctx.openAttack on the server
	leap: (forwardSpeed: number, upSpeed: number, duration: number) -> (),
}

export type AbilityDef = {
	Name: string,
	Cooldown: number,
	Client: ((ctx: ClientContext) -> ())?,
	Server: ((ctx: ServerContext) -> ())?,
}

export type Role = "Protector" | "Survivor" | "Hunter"

-- A custom body from ServerStorage.Rigs, used instead of the player's avatar.
export type RigDef = {
	Model: string, -- name in ServerStorage.Rigs
	Animations: string, -- set name in shared/AnimationConfig
	RootSize: Vector3, -- collision box
	HipHeight: number, -- gap between the collision box and the floor
	HeadHeight: number, -- invisible Head, studs above the floor
	CameraHeight: number, -- raises the camera's focus point
	OverheadHeight: number, -- overhead bars, studs above the Head
}

export type CharacterDef = {
	Id: string, -- used by /char <id>
	DisplayName: string,
	Role: Role,
	Stats: { MaxHealth: number, WalkSpeed: number },
	Abilities: { Q: any?, E: any?, R: any? }, -- R is only used by Hunters
	Rig: RigDef?, -- nil = the player's own avatar
	-- Optional overrides of MatchConfig.Sprint (any subset of its fields).
	Sprint: {
		MaxStamina: number?,
		DrainPerSecond: number?,
		RegenPerSecond: number?,
		RegenDelay: number?,
		RefillMinimum: number?,
		SpeedMultiplier: number?,
	}?,
}

return {}
