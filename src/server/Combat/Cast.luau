--!strict
-- An ability with a wind-up: plays its clip and runs onHit partway through.
-- Until RecoverTime the caster is Busy (no other attacks, no parry) and slower or
-- locked in place. Dying, being stunned or another animation stops it; if that
-- comes before the hit, onHit never runs. onEnd always runs, once, and is told
-- whether it was stopped early.
-- Returns a function that stops it the same way an interrupt does (a held ability
-- being let go).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Animations = require(script.Parent.Animations)
local AnimationTiming = require(script.Parent.AnimationTiming)
local Movement = require(script.Parent.Movement)
local SoundFx = require(script.Parent.SoundFx)
local Status = require(script.Parent.Status)

local Cast = {}

function Cast.start(
	caster: Model,
	humanoid: Humanoid,
	root: BasePart,
	spec: Types.CastDef,
	onHit: () -> (),
	onEnd: ((interrupted: boolean) -> ())?
): () -> ()
	local hitAt = AnimationTiming.at(spec, spec.Marker, spec.HitTime)
	local endsAt = math.max(hitAt, AnimationTiming.length(spec) * spec.RecoverTime)

	Status.setBusy(caster, true)
	Movement.slow(caster, spec.MoveMultiplier, "CastSlow")
	local unlock = if spec.LockMovement then Movement.lock(caster, endsAt) else nil
	local track = Animations.play(humanoid, spec.Animation, spec.PlaybackSpeed, { fadeOut = spec.EndFade })
	SoundFx.play(root, spec.SoundId)

	local startedAt = os.clock()
	local hasHit = false
	local isStopped = false
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		local t = os.clock() - startedAt
		local interrupted = not caster:IsDescendantOf(workspace)
			or humanoid.Health <= 0
			or Status.isStunned(caster)
			or (track ~= nil and Animations.current(humanoid) ~= track)
			or isStopped

		if not interrupted and not hasHit and t >= hitAt then
			hasHit = true
			task.spawn(onHit)
		end
		if interrupted or t >= endsAt then
			connection:Disconnect()
			Status.setBusy(caster, false)
			Movement.slow(caster, nil, "CastSlow")
			if unlock then
				unlock()
			end
			if track and Animations.current(humanoid) == track then
				Animations.stop(humanoid, spec.EndFade)
			end
			if onEnd then
				onEnd(interrupted)
			end
		end
	end)
	return function()
		isStopped = true
	end
end

return Cast
