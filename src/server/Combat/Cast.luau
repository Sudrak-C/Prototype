--!strict
-- An ability with a wind-up: plays its clip and runs onHit partway through.
-- Until RecoverTime the caster is Busy (no other attacks, no parry) and slower.
-- Dying, being stunned or another animation stops it; if that comes before the
-- hit, nothing happens.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Animations = require(script.Parent.Animations)
local AnimationTiming = require(script.Parent.AnimationTiming)
local Movement = require(script.Parent.Movement)
local SoundFx = require(script.Parent.SoundFx)
local Status = require(script.Parent.Status)

local Cast = {}

function Cast.start(caster: Model, humanoid: Humanoid, root: BasePart, spec: Types.CastDef, onHit: () -> ())
	local hitAt = AnimationTiming.at(spec, spec.Marker, spec.HitTime)
	local endsAt = math.max(hitAt, AnimationTiming.length(spec) * spec.RecoverTime)

	Status.setBusy(caster, true)
	Movement.slow(caster, spec.MoveMultiplier, "CastSlow")
	local track = Animations.play(humanoid, spec.Animation, spec.PlaybackSpeed)
	SoundFx.play(root, spec.SoundId)

	local startedAt = os.clock()
	local hasHit = false
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		local t = os.clock() - startedAt
		local interrupted = not caster:IsDescendantOf(workspace)
			or humanoid.Health <= 0
			or Status.isStunned(caster)
			or (track ~= nil and Animations.current(humanoid) ~= track)

		if not interrupted and not hasHit and t >= hitAt then
			hasHit = true
			task.spawn(onHit)
		end
		if interrupted or t >= endsAt then
			connection:Disconnect()
			Status.setBusy(caster, false)
			Movement.slow(caster, nil, "CastSlow")
			if track and Animations.current(humanoid) == track then
				Animations.stop(humanoid, spec.EndFade)
			end
		end
	end)
end

return Cast
