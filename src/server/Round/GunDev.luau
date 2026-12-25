--!strict
-- Dev commands for the guns, in and out of a round, with a Survivor's body on
-- (/char survivor):
--   /gun <name> [1 or 2]   puts that gun in weapon slot 1 or 2
--   /guns                  lists them
--   /ammo                  fills both guns
--   /range                 dummies with a Hunter's health, still and walking, and walls in
--                          front of you; again removes it (GunConfig.Range)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimationConfig = require(ReplicatedStorage.Shared.AnimationConfig)
local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Config = require(ReplicatedStorage.Shared.GunConfig)
local GunMath = require(ReplicatedStorage.Shared.GunMath)
local MovementConfig = require(ReplicatedStorage.Shared.SurvivorMovementConfig)
local Registry = require(ReplicatedStorage.Shared.CharacterRegistry)
local Targets = require(ReplicatedStorage.Shared.Targets)
local Overload = require(script.Parent.Parent.Combat.Overload)
local CharacterRig = require(script.Parent.Parent.CharacterRig)
local Commands = require(script.Parent.Parent.Commands)
local Overhead = require(script.Parent.Parent.Overhead)
local Guns = require(script.Parent.Guns)

local GunDev = {}

local RANGE = Config.Range
type Spec = { Name: string, Right: number, Forward: number, Walk: number?, Body: string? }

local range: Folder? = nil

local function needBody(): string
	local debugging = CombatConfig.Debug
	return `type {debugging.Commands.Char} {debugging.SurvivorName} first`
end

local function names(): string
	local list = {}
	for _, gun in Config.Guns do
		table.insert(list, `{string.lower(gun.Id)} ({gun.Model})`)
	end
	return table.concat(list, ", ")
end

local function giveGun(player: Player, args: { string })
	-- The last word may be the slot; the rest is the name, which can have spaces.
	local slot = tonumber(args[#args])
	local words = if slot and #args > 1 then table.move(args, 1, #args - 1, 1, {}) else args
	local gun = GunMath.find(table.concat(words, " "))
	slot = if #args > 1 and slot then slot else 1
	if not gun then
		print(`[Guns] usage: {Config.Commands.Gun} <name> [1 or 2]. Guns: {names()}`)
	elseif slot ~= 1 and slot ~= 2 then
		print("[Guns] the slot is 1 or 2")
	elseif Guns.set(player, slot, gun) then
		print(`[Guns] {player.Name}: {gun.Name} in slot {slot}`)
	else
		print(`[Guns] no Survivor's body: {needBody()}`)
	end
end

-- A plain R6 dummy, or a character's own rig.
local function makeBody(spec: Spec): Model?
	if spec.Body then
		local def = Registry.find(spec.Body)
		local body = if def then CharacterRig.makeDummy(def) else nil
		if not body then
			warn(`[Guns] no rig for "{spec.Body}", so "{spec.Name}" is left out`)
		end
		return body
	end
	local ok, body = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R6)
	end)
	if not ok then
		warn(`[Guns] couldn't build a dummy: {body}`)
		return nil
	end
	for _, object in body:GetDescendants() do
		if object:IsA("LuaSourceContainer") then
			object:Destroy()
		elseif object:IsA("BasePart") then
			object.Color = RANGE.Color
		end
	end
	return body
end

local function loop(humanoid: Humanoid, id: string?)
	if not id or id == "" then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local track = (animator :: Animator):LoadAnimation(animation)
	track.Looped = true
	track:Play()
end

-- Walks from one side to the other and back until it's gone.
local function walk(humanoid: Humanoid, spot: CFrame, reach: number)
	loop(humanoid, MovementConfig.Animations.Walk)
	local side = 1
	while humanoid.Parent and humanoid.Health > 0 and humanoid:IsDescendantOf(workspace) do
		humanoid:MoveTo((spot * CFrame.new(reach * side, 0, 0)).Position)
		humanoid.MoveToFinished:Wait()
		side = -side
	end
end

local function place(folder: Folder, floor: CFrame, spec: Spec)
	local body = makeBody(spec)
	local humanoid = body and body:FindFirstChildOfClass("Humanoid")
	if not (body and humanoid) or range ~= folder then
		if body then
			body:Destroy()
		end
		return
	end
	body.Name = spec.Name
	humanoid.MaxHealth = RANGE.Health
	humanoid.Health = RANGE.Health
	humanoid.WalkSpeed = RANGE.WalkSpeed
	local spot = floor * CFrame.new(spec.Right, 0, -spec.Forward) * CFrame.Angles(0, math.pi, 0)
	CharacterRig.standOn(body, spot)
	body.Parent = folder
	body:SetAttribute("Role", CombatConfig.Dummy.Role)
	Targets.add(body)
	Overload.enable(body, true) -- so you can see guns don't fill it
	Overhead.attach(body)
	humanoid.Died:Once(function()
		task.wait(RANGE.RespawnSeconds)
		body:Destroy()
		if range == folder then
			place(folder, floor, spec)
		end
	end)

	local root = body:FindFirstChild("HumanoidRootPart") :: BasePart
	if spec.Walk then
		root:SetNetworkOwner(nil)
		task.spawn(walk, humanoid, spot, spec.Walk)
	else
		root.Anchored = true
		local def = if spec.Body then Registry.find(spec.Body) else nil
		local set = if def and def.Rig then (AnimationConfig :: any)[def.Rig.Animations] else nil
		loop(humanoid, if type(set) == "table" and type(set.Idle) == "table" then set.Idle.Id else nil)
	end
end

-- Builds the range in front of the player, or removes it. Returns what it did.
local function toggleRange(player: Player): string
	if range then
		range:Destroy()
		range = nil
		return "the range is gone"
	end
	local char = player.Character
	if not (char and char:FindFirstChild("HumanoidRootPart")) then
		return "no body to build the range in front of"
	end
	local floor = CharacterRig.floorUnder(char)
	local folder = Instance.new("Folder")
	folder.Name = "GunRange"
	range = folder
	for _, wall in RANGE.Walls do
		local part = Instance.new("Part")
		part.Name = "Wall"
		part.Anchored = true
		part.Size = wall.Size
		part.CFrame = floor * CFrame.new(wall.Right, wall.Size.Y / 2, -wall.Forward)
		part.Color = RANGE.WallColor
		part.Material = RANGE.WallMaterial
		part.Parent = folder
	end
	folder.Parent = workspace
	for _, spec in RANGE.Dummies do
		task.spawn(place, folder, floor, spec)
	end
	return `the range is in front of {player.Name}; {Config.Commands.Range} again removes it`
end

function GunDev.init()
	local commands = Config.Commands
	Commands.register(commands.Gun, giveGun)
	Commands.register(commands.Guns, function()
		print(`[Guns] {names()}`)
	end)
	Commands.register(commands.Ammo, function(player)
		if Guns.refill(player) then
			print(`[Guns] {player.Name}'s guns are full`)
		else
			print(`[Guns] no Survivor's body: {needBody()}`)
		end
	end)
	Commands.register(commands.Range, function(player)
		print(`[Guns] {toggleRange(player)}`)
	end)
end

return GunDev
