--!strict
-- Finds character definitions: every ModuleScript in shared/Characters.
-- Adding a character = adding a file there (see CHARACTERS.md).

local RunService = game:GetService("RunService")

local Config = require(script.Parent.CombatConfig)
local Types = require(script.Parent.CombatTypes)

local Registry = {}

local defs: { [string]: Types.CharacterDef } = {}

local folder = script.Parent:FindFirstChild("Characters")
if not folder and RunService:IsClient() then
	folder = script.Parent:WaitForChild("Characters", 5)
end
if folder then
	for _, module in folder:GetChildren() do
		if module:IsA("ModuleScript") then
			local def = (require :: any)(module) :: Types.CharacterDef
			defs[string.lower(def.Id)] = def
		end
	end
end

-- The character with this id, or nil.
function Registry.find(id: any): Types.CharacterDef?
	if typeof(id) ~= "string" then
		return nil
	end
	return defs[string.lower(id)]
end

-- The character with this id, or the default character.
function Registry.get(id: any): Types.CharacterDef
	return Registry.find(id) or (Config.DefaultCharacter :: any)
end

-- The character an entity of the shop and the roll is played with: "Siren Head"
-- belongs to the character with the id "sirenhead", or with that DisplayName.
-- nil = it has none yet.
function Registry.findByName(name: string): Types.CharacterDef?
	local wanted = string.lower(name)
	local byId = Registry.find((string.gsub(wanted, "%s", "")))
	if byId then
		return byId
	end
	for _, def in defs do
		if string.lower(def.DisplayName) == wanted then
			return def
		end
	end
	return nil
end

function Registry.ids(): { string }
	local ids = {}
	for id in defs do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

return Registry
