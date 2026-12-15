--!strict
-- Downloads every character's animations as soon as you join, so nothing (your
-- own character or anyone else's) hitches the first time a clip plays.
-- Attack tracks themselves are loaded, primed and timed on the server
-- (server/Combat/Animations); movement tracks in RigController.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimationConfig = require(Shared:WaitForChild("AnimationConfig"))
local Config = require(Shared:WaitForChild("CombatConfig")).AnimationPreload
local Registry = require(Shared:WaitForChild("CharacterRegistry"))

local AnimationPreload = {}

local done = false
local deadline = math.huge

-- True once everything has downloaded (or it took too long).
function AnimationPreload.isReady(): boolean
	return done or os.clock() > deadline
end

function AnimationPreload.init()
	deadline = os.clock() + Config.Timeout

	local animations: { Instance } = {}
	local function add(id: string)
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		table.insert(animations, animation)
	end
	for _, name in Registry.ids() do
		local def = Registry.get(name)
		for _, id in def.Preload or {} do
			add(id)
		end
		local set = def.Rig and AnimationConfig[def.Rig.Animations]
		if set then
			for _, clip in set.Clips :: any do
				add(clip.Id)
			end
		end
	end

	task.spawn(function()
		ContentProvider:PreloadAsync(animations)
		done = true
	end)
end

return AnimationPreload
