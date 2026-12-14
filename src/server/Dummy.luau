--!strict
-- Training dummy: the "Dummy" rig placed in Workspace (not Rojo-managed).
-- Takes damage, dies, and respawns from a saved copy.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Dummy
local HealthBar = require(script.Parent.HealthBar)

local Dummy = {}

local template: Model

local function setup(dummy: Model)
	local humanoid = dummy:FindFirstChildOfClass("Humanoid")
	local head = dummy:FindFirstChild("Head") :: BasePart?
	if not (humanoid and head) then
		warn("[Dummy] rig is missing a Humanoid or Head")
		return
	end

	humanoid.MaxHealth = Config.MaxHealth
	humanoid.Health = Config.MaxHealth
	HealthBar.attach(humanoid, head)

	humanoid.Died:Once(function()
		task.wait(Config.RespawnTime)
		dummy:Destroy()
		local fresh = template:Clone()
		fresh.Parent = workspace
		setup(fresh)
	end)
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
end

return Dummy
