--!strict
-- A cast (Combat/Cast) that keeps going: from its HitTime until it ends,
-- everyone in reach is checked every TickInterval. The ones it can hit
-- (Targets.canHit) are hit once each, also if they walk in later; the others
-- only get the effect on their screen. Dying or being stunned (so also being
-- parried) stops it.
-- The sound itself (waves and screens) already stops when the clip starts to blend
-- out, EndFade before its end.
-- A held ability (Hold = true in its character file) also stops when the player
-- lets go of the key: AbilityInput sends AbilityRequest(key, seq, nil, true) and
-- Channel.release ends it, but never before MinHoldTime and never after the clip.
-- Clients draw it (client/SoundVfx). The Effects remote tells everyone,
-- the caster too:
--   "Start", id, caster, attack.Id, seconds
--   "Stop", id
-- (The same remote also carries "Hit" and "Parried": server/Combat/HitFeedback.)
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

-- Who is holding a channel right now, and how to end it.
export type Hold = { player: Player, seq: number, minTime: number }
local held: { [Player]: { seq: number, release: () -> () } } = {}

-- A number no other effect has.
function Channel.newId(): number
	lastId += 1
	return lastId
end

-- Seconds the sound lasts, from HitTime until the clip starts to blend out.
function Channel.soundTime(spec: Types.ChannelDef): number
	local length = AnimationTiming.length(spec)
	local hitAt = AnimationTiming.at(spec, spec.Marker, spec.HitTime)
	-- Animations.play never lets a clip play on past its EndFade.
	return math.max(math.min(length * spec.RecoverTime, length - spec.EndFade) - hitAt, 0)
end

-- The player let go of the key of the held channel with this seq. Too late (it has
-- already ended) or another one: nothing happens.
function Channel.release(player: Player, seq: number)
	local entry = held[player]
	if entry and entry.seq == seq then
		entry.release()
	end
end

-- `attack` is an AttackDef with a Cone, or an AreaDef. With `hold` it also ends
-- when that player lets go.
function Channel.start(
	caster: Model,
	humanoid: Humanoid,
	root: BasePart,
	spec: Types.ChannelDef,
	attack: any,
	distortion: Types.DistortionDef?,
	aim: Types.AimState?,
	hold: Hold?
)
	local id = Channel.newId()
	local effects = ReplicatedStorage.Remotes.Effects :: RemoteEvent
	local running = false
	local sounding = false
	local hits: { [Humanoid]: boolean } = {}
	local count = 0

	local function look(): CFrame
		local frame = Targets.hitFrame(caster, root, aim)
		caster:SetAttribute("ChannelLook", frame.LookVector)
		return frame
	end

	local function silence()
		if sounding then
			sounding = false
			effects:FireAllClients("Stop", id)
			SoundWave.clear(id)
		end
	end

	local function check()
		local frame = look()
		local found = if attack.Cone
			then Hitbox.inCone(caster, frame, attack.Hitbox, attack.Cone)
			else Hitbox.inRadius(caster, root.Position, attack.Radius)

		if distortion and sounding then
			local models: { Model } = {}
			for _, target in found do
				table.insert(models, target.Parent :: Model)
			end
			SoundWave.set(id, distortion.Intensity, models, attack.Id)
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
				feedback = attack.Feedback,
			})
		end
	end

	local startedAt = os.clock()
	local stop = Cast.start(caster, humanoid, root, spec, function()
		running, sounding = true, true
		look()
		local seconds = Channel.soundTime(spec)
		effects:FireAllClients("Start", id, caster, attack.Id, seconds)
		task.delay(seconds, silence)
		while running do
			check()
			task.wait(spec.TickInterval)
		end
	end, function()
		if hold and held[hold.player] and held[hold.player].seq == hold.seq then
			held[hold.player] = nil
		end
		if not running then
			return -- stopped before it made a sound
		end
		running = false
		silence()
		caster:SetAttribute("ChannelLook", nil)
	end)

	if hold then
		local isLetGo = false
		held[hold.player] = {
			seq = hold.seq,
			release = function()
				if isLetGo then
					return
				end
				isLetGo = true
				-- A quick tap still lasts MinHoldTime.
				task.delay(math.max(startedAt + hold.minTime - os.clock(), 0), stop)
			end,
		}
	end
end

return Channel
