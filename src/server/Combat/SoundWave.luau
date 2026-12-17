--!strict
-- Tells everyone a sound attack reaches to show the sound wave on their
-- screen. Only looks: damage and slows are the attack's own business.
-- Like the Vignette it uses an attribute on the character: "SoundHit" =
-- "<character id>/<key>/<count>", which client/SoundWave watches.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HitShape = require(ReplicatedStorage.Shared.HitShape)
local Targets = require(ReplicatedStorage.Shared.Targets)
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local PositionHistory = require(script.Parent.PositionHistory)

local SoundWave = {}

local count = 0

-- `ability` is the attacker's ability on `key`. With an Attack.Cone it reaches
-- everyone in that slice (or the attack's box), otherwise everyone around.
function SoundWave.emit(attacker: Model, root: BasePart, key: string, ability: any, aim: Types.AimState?)
	local distortion: Types.DistortionDef? = ability.Distortion
	if not (ability.Sound and distortion) then
		return
	end
	local radius = distortion.Radius
	local attack: Types.AttackDef? = ability.Attack
	local cone = attack and attack.Cone
	local frame = Targets.hitFrame(attacker, root, aim)

	local function reaches(target: Targets.Target): boolean
		for _, position in PositionHistory.of(target.model, target.root) do
			if attack and cone then
				local slice = { Radius = radius, Angle = cone.Angle, Height = cone.Height }
				local box = HitShape.box(frame, attack.Hitbox)
				if
					HitShape.inCone(frame, slice, position)
					or HitShape.inBox(box, attack.Hitbox.Size, position, target.root.Size / 2)
				then
					return true
				end
			elseif (position - frame.Position).Magnitude <= radius then
				return true
			end
		end
		return false
	end

	count += 1
	for _, target in Targets.list(attacker) do -- never the attacker itself
		if reaches(target) then
			target.model:SetAttribute("SoundHit", `{attacker:GetAttribute("CharacterId")}/{key}/{count}`)
		end
	end
end

return SoundWave
