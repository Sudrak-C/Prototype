--!strict
-- The guns that lie around in Workspace (GunLabConfig.LooseGuns): counts them, and hides
-- them on this screen by taking them out of the world here. Nothing is deleted or moved,
-- and nobody else sees a difference.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GunLabConfig"))

export type Weight = { guns: number, parts: number, meshes: number, unions: number, shadows: number }

local LooseGuns = {}

local hidden: { Instance } = {}

local function modelsIn(object: Instance): number
	local count = 0
	for _, child in object:GetChildren() do
		if child:IsA("Model") then
			count += 1
		end
	end
	return count
end

local function find(): { Instance }
	local list = {}
	for _, object in workspace:GetChildren() do
		if not (object:IsA("Model") or object:IsA("Folder")) then
			continue
		end
		for _, known in Config.LooseGuns do
			if object.Name == known.Name and (not known.Holds or modelsIn(object) >= known.Holds) then
				table.insert(list, object)
				break
			end
		end
	end
	return list
end

function LooseGuns.isHidden(): boolean
	return #hidden > 0
end

function LooseGuns.hide(on: boolean)
	if on then
		for _, object in find() do
			table.insert(hidden, object)
			object.Parent = nil
		end
	else
		for _, object in hidden do
			pcall(function()
				object.Parent = workspace
			end)
		end
		table.clear(hidden)
	end
end

-- Looks at every part once, so only on a click.
function LooseGuns.weigh(): Weight
	local weight: Weight = { guns = 0, parts = 0, meshes = 0, unions = 0, shadows = 0 }
	for _, object in if #hidden > 0 then hidden else find() do
		local inside = modelsIn(object)
		weight.guns += if inside > 3 then inside else 1 -- a folder of guns, or one gun
		for _, part in object:GetDescendants() do
			if part:IsA("BasePart") then
				weight.parts += 1
				if part.CastShadow then
					weight.shadows += 1
				end
				if part:IsA("PartOperation") then
					weight.unions += 1
				elseif part:IsA("MeshPart") then
					weight.meshes += 1
				end
			elseif part:IsA("FileMesh") then
				weight.meshes += 1
			end
		end
	end
	return weight
end

return LooseGuns
