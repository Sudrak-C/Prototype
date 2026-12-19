--!strict
-- The Survivor's consumables: Tools in their backpack, one use each. What each
-- does is its `Use` in ArmoryConfig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ArmoryConfig = require(ReplicatedStorage.Shared.ArmoryConfig)
local Targets = require(ReplicatedStorage.Shared.Targets)
local Buffs = require(script.Parent.Parent.Combat.Buffs)
local Status = require(script.Parent.Parent.Combat.Status)
local Sprint = require(script.Parent.Parent.Sprint)
local Pings = require(script.Parent.Pings)

local Items = {}

local TOOL = "RoundItem" -- attribute on every tool this makes
local HEAL_TICK = 0.1

local RUNNING = { Prep = true, Match = true, Overtime = true }

local function notify(player: Player, name: string)
	local remote = ReplicatedStorage.Remotes:WaitForChild("RoundEvent") :: RemoteEvent
	remote:FireClient(player, "Notice", name)
end

local function healOver(char: Model, humanoid: Humanoid, amount: number, seconds: number)
	char:SetAttribute("Healing", true)
	local startedAt = workspace:GetServerTimeNow()
	local given = 0
	while given < amount and humanoid.Health > 0 and char:IsDescendantOf(workspace) do
		task.wait(HEAL_TICK)
		if humanoid.Health <= 0 then
			break
		end
		local share = math.min((workspace:GetServerTimeNow() - startedAt) / seconds, 1)
		local step = amount * share - given
		given += step
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + step)
		if share >= 1 then
			break
		end
	end
	char:SetAttribute("Healing", nil)
end

-- Flies in an arc, slides down walls, and pings where it comes to rest.
local function throwDecoy(char: Model, root: BasePart, use: ArmoryConfig.UseDef)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local forward = if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis
	local position = root.Position + Vector3.new(0, 1.5, 0)
	local velocity = forward * (use.ThrowSpeed or 0) + Vector3.new(0, use.ThrowUp or 0, 0)

	local ignore: { Instance } = { char }
	for _, target in Targets.list() do
		table.insert(ignore, target.model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true

	local part = Instance.new("Part")
	part.Name = "Decoy"
	part.Size = Vector3.new(0.8, 0.8, 0.8)
	part.Color = Color3.fromRGB(40, 40, 40)
	part.Material = Enum.Material.Metal
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Position = position
	part.Parent = workspace

	local elapsed = 0
	while elapsed < (use.MaxFlight or 5) do
		local dt = RunService.Heartbeat:Wait()
		elapsed += dt
		velocity -= Vector3.new(0, workspace.Gravity * dt, 0)
		local hit = workspace:Raycast(position, velocity * dt, params)
		if hit then
			position = hit.Position + hit.Normal * 0.4
			if hit.Normal.Y > 0.5 then
				break
			end
			velocity = Vector3.new(0, math.min(velocity.Y, 0), 0) -- a wall: falls down along it
		else
			position += velocity * dt
		end
		part.Position = position
	end
	part.Position = position
	Pings.send("Loud", position)
	task.delay(use.LieSeconds or 0, part.Destroy, part)
end

-- Returns false if it wasn't used up.
local function use(player: Player, item: ArmoryConfig.Item, perks: ArmoryConfig.PerkDef): boolean
	local def = item.Use
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (def and char and humanoid and root and root:IsA("BasePart")) or humanoid.Health <= 0 then
		return false
	end
	if not RUNNING[ReplicatedStorage:GetAttribute("RoundPhase") :: any] then
		return false
	end
	if Status.isStunned(char) or Status.isBusy(char) or char:GetAttribute("Held") == true then
		return false
	end

	if def.Kind == "Heal" then
		if humanoid.Health >= humanoid.MaxHealth then
			notify(player, "NotHurt")
			return false
		end
		local amount = (def.Heal or 0) * (perks.HealAmount or 1)
		if not def.Seconds then
			humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
			return true
		end
		if char:GetAttribute("Healing") == true then
			notify(player, "AlreadyHealing")
			return false
		end
		local seconds = def.Seconds / (perks.HealSpeed or 1)
		Buffs.add(char, item.Id, { Speed = def.Speed or 1 }, seconds)
		task.spawn(healOver, char, humanoid, amount, seconds)
	elseif def.Kind == "Boost" then
		Buffs.add(char, item.Id, { Speed = def.Speed or 1 }, def.Seconds or 0)
		Sprint.give(player, def.Stamina or 0)
	elseif def.Kind == "Decoy" then
		task.spawn(throwDecoy, char, root, def)
	end
	return true
end

function Items.give(player: Player, item: ArmoryConfig.Item, perks: ArmoryConfig.PerkDef)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not (backpack and item.Use) then
		return
	end
	local tool = Instance.new("Tool")
	tool.Name = item.Name
	tool.ToolTip = item.Effect
	tool.TextureId = item.Icon
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool:SetAttribute(TOOL, item.Id)
	local used = false
	tool.Activated:Connect(function()
		local char = tool.Parent
		if used or Players:GetPlayerFromCharacter(char) ~= player then
			return
		end
		if use(player, item, perks) then
			used = true
			tool:Destroy()
		end
	end)
	tool.Parent = backpack
end

return Items
