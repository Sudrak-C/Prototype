--!strict
-- Shared shapes for attacks. Used by config, character files, client and server.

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

return {}
