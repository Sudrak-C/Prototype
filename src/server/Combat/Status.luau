--!strict
-- Stun, slow and knockback effects. Only Damage.apply should call these three,
-- so every CC goes through the one damage path.
-- State is mirrored to character attributes: Stunned, StunEndsAt.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Knockback
local Movement = require(script.Parent.Movement)

local Status = {}

local stunEnds: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local slowEnds: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

function Status.isStunned(model: Model): boolean
	return model:GetAttribute("Stunned") == true
end

-- Busy = in the middle of an attack that can't be mixed with others (a grab
-- or a cast).
function Status.isBusy(model: Model): boolean
	return model:GetAttribute("Busy") == true
end

function Status.setBusy(model: Model, busy: boolean)
	model:SetAttribute("Busy", if busy then true else nil)
end

-- Whether it may attack, use abilities or parry right now. AnimationsReady is
-- set by CharacterService once its clips have loaded.
function Status.canAct(model: Model): boolean
	return not Status.isStunned(model)
		and not Status.isBusy(model)
		and model:GetAttribute("AnimationsReady") == true
end

function Status.clearStun(model: Model)
	stunEnds[model] = nil
	model:SetAttribute("Stunned", nil)
	model:SetAttribute("StunEndsAt", nil)
	Movement.refresh(model)
end

function Status.stun(model: Model, duration: number)
	local now = workspace:GetServerTimeNow()
	local ends = math.max(stunEnds[model] or 0, now + duration)
	stunEnds[model] = ends
	model:SetAttribute("Stunned", true)
	model:SetAttribute("StunEndsAt", ends)
	Movement.refresh(model)

	task.delay(ends - now, function()
		if stunEnds[model] == ends then
			Status.clearStun(model)
		end
	end)
end

-- Slows to `multiplier` of normal speed. A new slow replaces the last one, but
-- never makes it end sooner.
function Status.slow(model: Model, multiplier: number, duration: number)
	local now = workspace:GetServerTimeNow()
	local ends = math.max(slowEnds[model] or 0, now + duration)
	slowEnds[model] = ends
	Movement.slow(model, multiplier, "HitSlow")

	task.delay(ends - now, function()
		if slowEnds[model] == ends then
			slowEnds[model] = nil
			Movement.slow(model, nil, "HitSlow")
		end
	end)
end

-- Pushes model away from `from`. A server-made LinearVelocity replicates and
-- is simulated by whoever owns the physics (works on players and NPCs).
function Status.knockback(model: Model, from: Vector3, speed: number)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) or root.Anchored then
		return
	end

	local flat = (root.Position - from) * Vector3.new(1, 0, 1)
	local dir = if flat.Magnitude > 0.01 then flat.Unit else -root.CFrame.LookVector

	local attachment = Instance.new("Attachment")
	attachment.Name = "KnockbackAttachment"
	attachment.Parent = root

	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "Knockback"
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.MaxForce = Config.MaxForce
	velocity.VectorVelocity = dir * speed + Vector3.new(0, Config.UpSpeed, 0)
	velocity.Parent = root

	Debris:AddItem(velocity, Config.Duration)
	Debris:AddItem(attachment, Config.Duration)
end

return Status
