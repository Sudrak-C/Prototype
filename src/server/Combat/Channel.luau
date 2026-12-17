--!strict
-- A cast (Combat/Cast) that keeps going: from its HitTime until it ends,
-- everyone in reach is checked every TickInterval. The ones it can hit
-- (Targets.canHit) are hit once each, also if they walk in later; the others
-- only get the effect on their screen. Dying or being stunned (so also being
-- parried) stops it.
-- Clients draw it (client/SoundVfx). The Effects remote tells everyone,
-- the caster too:
--   "Start", id, caster, attack.Id, seconds
--   "Stop", id, interrupted (false = it ended by itself)
-- and the caster's attribute "ChannelLook" says which way it goes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Targets = require(ReplicatedStorage.Shared.Targets)
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local AnimationTiming = require(script.Parent.AnimationTiming)
local Cast = require(script.Parent.Cast)
local Damage = require(script.Parent.Damage)
local Hitbox = require(script.Parent.Hitbox)
local SoundWave = require(script.Parent.SoundWave)
local Status = require(script.Parent.Status)

local Channel = {}

local lastId = 0

-- A number no other effect has.
function Channel.newId(): number
	lastId += 1
	return lastId
end

-- `attack` is an AttackDef with a Cone, or an AreaDef.
function Channel.start(
	caster: Model,
	humanoid: Humanoid,
	root: BasePart,
	spec: Types.ChannelDef,
	attack: any,
	distortion: Types.DistortionDef?,
	aim: Types.AimState?
)
	local id = Channel.newId()
	local effects = ReplicatedStorage.Remotes.Effects :: RemoteEvent
	local running = false
	local hits: { [Humanoid]: boolean } = {}
	local count = 0

	local function look(): CFrame
		local frame = Targets.hitFrame(caster, root, aim)
		caster:SetAttribute("ChannelLook", frame.LookVector)
		return frame
	end

	local function check()
		local frame = look()
		local found = if attack.Cone
			then Hitbox.inCone(caster, frame, attack.Hitbox, attack.Cone)
			else Hitbox.inRadius(caster, root.Position, attack.Radius)

		if distortion then
			local models: { Model } = {}
			for _, target in found do
				table.insert(models, target.Parent :: Model)
			end
			SoundWave.set(id, distortion.Intensity, models)
		end

		for _, target in found do
			-- By role: Siren Head only ever hurts, pushes or slows the Hunter and
			-- the dummy.
			if hits[target] or not Targets.canHit(caster, target.Parent :: Model) then
				continue
			end
			if count >= (attack.MaxTargets or math.huge) or Status.isStunned(caster) then
				break -- stunned: one of them just parried it
			end
			hits[target] = true
			count += 1
			Damage.apply({
				attacker = caster,
				target = target,
				amount = attack.Damage,
				stun = attack.Stun,
				knockback = attack.Knockback,
				slow = attack.Slow,
				parryable = attack.Parryable,
				source = attack.Id,
			})
		end
	end

	Cast.start(caster, humanoid, root, spec, function()
		running = true
		look()
		local hitAt = AnimationTiming.at(spec, spec.Marker, spec.HitTime)
		local seconds = AnimationTiming.length(spec) * spec.RecoverTime - hitAt
		effects:FireAllClients("Start", id, caster, attack.Id, seconds)
		while running do
			check()
			task.wait(spec.TickInterval)
		end
	end, function(interrupted)
		if not running then
			return -- stopped before it made a sound
		end
		running = false
		effects:FireAllClients("Stop", id, interrupted)
		SoundWave.clear(id)
		caster:SetAttribute("ChannelLook", nil)
	end)
end

return Channel
