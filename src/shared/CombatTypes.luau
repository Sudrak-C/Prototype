--!strict
-- Shared shapes for attacks, abilities and characters.

-- An animation and when things happen in it (see server/Combat/AnimationTiming).
--   HitTime is a fraction of the clip; a marker with that name wins over it.
export type ClipDef = {
	Animation: string,
	SoundId: string?, -- played with it; "" = none. Grabs and Overload don't use it.
	PlaybackSpeed: number,
	FallbackLength: number, -- seconds, if the clip can't be read
}

export type HitboxDef = {
	Size: Vector3,
	Offset: number, -- studs in front of the attacker's root part
	Height: number?, -- studs above its centre
	ActiveTime: number, -- seconds the box follows the attacker
}

-- A wide slice in front of the attacker, measured to the target's root part.
export type ConeDef = {
	Radius: number, -- studs
	Angle: number, -- degrees, the whole slice
	Height: number, -- studs up and down
}

-- Aim assist for an attack. WendigoConfig.Combo.Aim explains it.
export type AimDef = {
	AimAssistAngle: number,
	AimAssistRange: number,
	AimTurnTime: number,
	AimTurnMaxAngle: number,
	AimHoldTime: number,
}

-- One attack's aim: the camera's flat direction, and who that picked.
export type AimState = { look: Vector3, config: AimDef, target: Model? }

-- Slows the target to Multiplier of its speed for Duration seconds.
export type SlowDef = { Multiplier: number, Duration: number }

-- How a hit looks and feels (shared/HitFeedbackConfig, which explains it): a
-- profile name such as "Heavy", a table that changes some of its numbers
-- ({ Profile = "Heavy", HitStop = 0.12 }), or false for nothing. nil (or true) = "Default".
export type Feedback = string | boolean | { [string]: any }

export type AttackDef = {
	Id: string,
	Damage: number,
	Stun: number?, -- seconds
	Knockback: number?, -- studs/second away from the attacker
	Slow: SlowDef?,
	Parryable: boolean?, -- default true
	Range: number, -- max root-to-root distance (server check)
	MaxTargets: number?, -- default 1
	Hitbox: HitboxDef,
	Cone: ConeDef?, -- hits this too, and the server tests both itself
	Feedback: Feedback?,
}

-- An attack that hits everyone around the attacker (server/Combat/AreaAttack).
export type AreaDef = {
	Id: string,
	Damage: number,
	Stun: number?,
	Knockback: number?,
	Slow: SlowDef?,
	Parryable: boolean?, -- default true
	Radius: number, -- studs
	Feedback: Feedback?,
}

-- An ability's wind-up (server/Combat/Cast). Times are fractions of the clip.
export type CastDef = ClipDef & {
	HitTime: number, -- 0 = as soon as it's used
	Marker: string?, -- nil = always use HitTime
	RecoverTime: number, -- can act again, and the clip blends out
	EndFade: number, -- seconds that takes
	MoveMultiplier: number?, -- x speed until then
	LockMovement: boolean?, -- or: can't walk or jump until then
}

-- A cast that keeps hitting from HitTime until RecoverTime (server/Combat/Channel).
export type ChannelDef = CastDef & {
	TickInterval: number, -- seconds between two checks of who is in reach
}

-- The sound wave a channel shows everyone in reach (VfxConfig.Screen). 0 to 1.
export type DistortionDef = { Intensity: number }

-- Played when the character dies (server/Combat/Death).
export type DeathClip = ClipDef & {
	HoldMargin: number, -- seconds before the end it freezes
	MaxDrop: number, -- studs it can fall to the floor
}

-- Where a grabbed character is held.
export type HoldDef = {
	LeftBone: string,
	RightBone: string,
	Offset: Vector3,
	MaxHandGap: number,
	NudgeToChest: number,
	MinForward: number,
	PullInTime: number,
	ServerOffset: Vector3,
	ReportTolerance: number,
}

-- A grab attack (server/Combat/Grab). WendigoConfig.Headbutt explains each field.
export type GrabDef = ClipDef & {
	Damage: number,
	Knockback: number,
	ReleaseStun: number,
	Parryable: boolean,
	LockMovement: boolean,
	TargetRoles: { [string]: boolean },
	GrabStart: number,
	Release: number,
	CaughtSlowMultiplier: number,
	HeadbuttRecovery: number,
	Markers: { GrabStart: string, Release: string },
	MaxHoldTime: number,
	Range: number,
	Hitbox: { Size: Vector3, Offset: number, Height: number? },
	Cone: ConeDef,
	Hold: HoldDef,
	Feedback: Feedback?, -- the headbutt at Release
	CatchFeedback: Feedback?, -- the moment it catches (no damage); nil = Default
}

-- Played when the character parries. WendigoConfig.Parry explains the fields.
export type ParryClip = ClipDef & {
	ParryFadeIn: number,
	ParryFadeOut: number,
	ParryStartOffset: number,
}

-- A character's own left-click combo, instead of CombatConfig.M1.Hits.
-- Pacing follows the clips instead of CombatConfig.M1's cooldowns; only
-- ComboResetTime is shared. WendigoConfig.Combo explains the fields.
export type ComboDef = {
	SmashHitLead: number, -- seconds area hits land before their HitTime
	-- Hits without their own Animation alternate between these two clips,
	-- starting with a random one.
	Hands: { ClipDef & { HitTime: number, Marker: string, Range: number, Hitbox: HitboxDef } },
	Punch: { MaxTargets: number, Parryable: boolean, Cone: ConeDef }, -- both hands
	Aim: AimDef?, -- nil = hits always go where the body faces
	Feedback: Feedback?, -- every hit's, unless the hit has its own
	Hits: {
		{
			Damage: number,
			Stun: number?,
			Knockback: number?,
			ComboAdvanceFraction: number,
			Parryable: boolean?, -- area hits only
			Radius: number?, -- hits everyone this close instead
			Aim: AimDef?, -- instead of the combo's
			Feedback: Feedback?, -- instead of the combo's
			Animation: string?, -- with the four fields below
			PlaybackSpeed: number?,
			FallbackLength: number?,
			HitTime: number?,
			Marker: string?,
		}
	},
}

-- Buff modifiers: multipliers, combined by multiplying.
--   Speed: WalkSpeed   Damage: damage dealt   AttackCooldown: M1 cooldowns
--   AttackSpeed: M1 animations, hit times, cooldowns and combo reset (2 = twice as fast)
export type BuffMods = {
	Speed: number?,
	Damage: number?,
	AttackCooldown: number?,
	AttackSpeed: number?,
	FireRate: number?, -- the Survivor's guns
}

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
	grab: (grab: GrabDef) -> (),
	-- Plays a wind-up and calls onHit partway through, unless it's interrupted.
	cast: (cast: CastDef, onHit: () -> ()) -> (),
	hitArea: (attack: AreaDef) -> (), -- hits everyone around, right now
	-- Hits everyone who is or comes in reach (the Cone, or the Radius) once each,
	-- and shows the waves named after attack.Id.
	channel: (cast: ChannelDef, attack: AttackDef | AreaDef) -> (),
}

-- Passed to OnOverload (server).
export type OverloadContext = {
	character: Model,
	humanoid: Humanoid,
	playAnimation: (clip: ClipDef) -> number, -- returns its length in seconds
	lockMovement: (seconds: number) -> (),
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
	Aim: AimDef?, -- aim assist for its attack (openAttack, startHitbox, grab, leap)
	Distortion: DistortionDef?, -- shown to everyone its channel reaches
	-- Its channel ends when the key is let go, but lasts at least MinHoldTime
	-- seconds and never longer than its clip. Only for ctx.channel.
	Hold: boolean?,
	MinHoldTime: number?,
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
	-- The only roles its attacks hit and aim at (Targets.canHit); nil = everyone.
	-- "Dummy" is the training dummy.
	TargetRoles: { [string]: boolean }?,
	Abilities: { Q: any?, E: any?, R: any? }, -- R is only used by Hunters
	Combo: ComboDef?, -- nil = the shared combo in CombatConfig.M1
	OnOverload: ((ctx: OverloadContext) -> ())?, -- runs when it enters Overload
	ParryAnimation: ParryClip?, -- nil = no animation
	DeathAnimation: DeathClip?, -- only with a Rig; nil = no animation
	Preload: { string }?, -- every attack, parry, death and Overload animation it uses
	Rig: RigDef?, -- nil = the player's own avatar
	LockOffsetScale: number?, -- x CameraConfig.Lock's shoulder offset; default 1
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
