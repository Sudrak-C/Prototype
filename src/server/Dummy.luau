--!strict
-- Training dummy: the "Dummy" rig placed in Workspace (not Rojo-managed).
-- Takes damage, dies, and respawns from a saved copy. Dev command
-- /hunterdummy gives it Overload; the mode survives respawns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Targets = require(ReplicatedStorage.Shared.Targets)
local Overload = require(script.Parent.Combat.Overload)
local Commands = require(script.Parent.Commands)
local Overhead = require(script.Parent.Overhead)

local Config = CombatConfig.Dummy

local Dummy = {}

local template: Model
local current: Model? = nil
local hunterMode = false

local function applyMode(dummy: Model)
	local humanoid = dummy:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	humanoid.MaxHealth = if hunterMode then Config.HunterMaxHealth else Config.MaxHealth
	humanoid.Health = humanoid.MaxHealth
	Overload.enable(dummy, hunterMode)
end

local function setup(dummy: Model)
	local humanoid = dummy:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		warn("[Dummy] rig is missing a Humanoid")
		return
	end
	current = dummy
	dummy:SetAttribute("Role", Config.Role)
	Targets.add(dummy)
	applyMode(dummy)
	Overhead.attach(dummy)

	humanoid.Died:Once(function()
		task.wait(Config.RespawnTime)
		dummy:Destroy()
		local fresh = template:Clone()
		fresh.Parent = workspace
		setup(fresh)
	end)
end

-- The dummy that is alive right now, if any.
function Dummy.get(): Model?
	local dummy = current
	if dummy and dummy.Parent then
		local humanoid = dummy:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			return dummy
		end
	end
	return nil
end

function Dummy.init()
	local original = workspace:FindFirstChild(Config.Name)
	if not (original and original:IsA("Model")) then
		warn(`[Dummy] no Model named "{Config.Name}" in Workspace`)
		return
	end

	-- Save a clean copy before anything changes it.
	original.Archivable = true
	template = original:Clone()
	setup(original)

	Commands.register(CombatConfig.Debug.Commands.HunterDummy, function()
		hunterMode = not hunterMode
		local dummy = Dummy.get()
		if dummy then
			applyMode(dummy)
		end
		print(`[Dummy] hunter mode {hunterMode and "ON" or "OFF"}`)
	end)
end

return Dummy
