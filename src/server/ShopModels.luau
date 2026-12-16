--!strict
-- Clients can't see ServerStorage, so this puts a copy of every shop entity's
-- rig in ReplicatedStorage.ShopModels, named after the entity, for the shop's
-- preview. The rigs themselves are never changed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.ShopConfig)

local ShopModels = {}

-- "ServerStorage.Rigs.Wendigo" -> the model, or nil.
local function find(path: string): Model?
	local current: Instance? = game
	for _, name in string.split(path, ".") do
		current = current and current:FindFirstChild(name)
	end
	return if current and current:IsA("Model") then current else nil
end

function ShopModels.init()
	local folder = Instance.new("Folder")
	folder.Name = "ShopModels"
	for _, entity in Config.Entities do
		local template = if entity.RigPath ~= "" then find(entity.RigPath) else nil
		if template then
			local copy = template:Clone()
			copy.Name = entity.Name
			for _, object in copy:GetDescendants() do
				if object:IsA("LuaSourceContainer") then
					object:Destroy()
				end
			end
			-- Left over from the rig importer: hundreds of values nobody reads.
			local poses = copy:FindFirstChild("InitialPoses")
			if poses then
				poses:Destroy()
			end
			copy.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage
end

return ShopModels
