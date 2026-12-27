--!strict
-- Changes a gun's numbers while the game runs, for the test panel (client/GunLab). The
-- client and the server each have their own GunConfig in memory, so both call set() with
-- the same values; GunConfig.luau itself never changes. Nothing here runs without the
-- panel.

local Config = require(script.Parent.GunConfig)
local GunMath = require(script.Parent.GunMath)

export type Field = {
	Key: string, -- the way to it in the gun: "Recoil.Up"; also what's copied
	Label: string,
	Min: number,
	Max: number,
	Step: number,
	Only: ((gun: Config.Gun) -> boolean)?,
}

local GunTuning = {}

-- x the speed of the guns' animations, their reloads and their fire rate. Only this
-- client's own; the server keeps one for each player (Round/Guns).
GunTuning.slow = 1

local function field(key: string, label: string, min: number, max: number, step: number, only: any): Field
	return { Key = key, Label = label, Min = min, Max = max, Step = step, Only = only }
end

GunTuning.Fields = {
	field("Damage", "damage", 0, 40, 0.1),
	field("FireRate", "fire rate", 0.5, 25, 0.1),
	field("Spread.Hip", "spread, hip", 0, 12, 0.1),
	field("Spread.Aim", "spread, aiming", 0, 12, 0.1),
	field("Recoil.Up", "recoil up", 0, 8, 0.05),
	field("Recoil.Side", "recoil sideways", 0, 4, 0.05),
	field("Recoil.Recover", "recoil recovery", 1, 25, 0.5),
	field("Recoil.Shake", "camera shake", 0, 1, 0.01),
	field("Recoil.Kick", "gun kick", 0, 0.6, 0.01),
	field("Fx.Flash", "flash size", 0, 6, 0.1),
	field("Fx.TracerSpeed", "tracer speed", 100, 3000, 50),
	field("Fx.TracerWidth", "tracer width", 0.01, 0.3, 0.01),
	field("ReloadSeconds", "reload time", 0.3, 8, 0.1, function(gun: Config.Gun)
		return gun.Reload ~= "Shell"
	end),
	field("ShellSeconds", "time per shell", 0.2, 2, 0.05, function(gun: Config.Gun)
		return gun.Reload == "Shell"
	end),
	field("Fx.Volume", "shot volume", 0, 3, 0.05),
	field("Fx.Pitch", "shot pitch", 0.4, 2, 0.01),
} :: { Field }

-- The pose sliders, for each way of holding it.
GunTuning.Stances = {
	{ Key = "Hold", Label = "HOLD" },
	{ Key = "AimOffset", Label = "AIM" },
	{ Key = "Sprint", Label = "SPRINT" },
}
local PARTS = {
	{ "Move", "gun", { "right", "up", "back" }, 1.5, 0.01 },
	{ "Turn", "turn", { "up", "left", "over" }, 90, 1 },
	{ "Right", "right hand", { "right", "up", "back" }, 1.5, 0.01 },
	{ "Left", "left hand", { "right", "up", "back" }, 1.5, 0.01 },
}
GunTuning.PoseFields = {} :: { [string]: { Field } }
local byKey: { [string]: Field } = {}
for _, stance in GunTuning.Stances do
	local list = {}
	for _, part in PARTS :: { any } do
		for i, axis in { "X", "Y", "Z" } do
			local key = `Pose.{stance.Key}.{part[1]}.{axis}`
			table.insert(list, field(key, `{part[2]} {part[3][i]}`, -part[4], part[4], part[5]))
		end
	end
	GunTuning.PoseFields[stance.Key] = list
	for _, entry in list do
		byKey[entry.Key] = entry
	end
end
for _, entry in GunTuning.Fields do
	byKey[entry.Key] = entry
end

local ZERO: Config.Offset = { Move = Vector3.zero, Turn = Vector3.zero, Right = Vector3.zero, Left = Vector3.zero }

-- The gun as GunConfig has it, kept from the first change on.
local originals: { [string]: Config.Gun } = {}

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local new = {}
	for key, inner in value do
		new[key] = copy(inner)
	end
	return new
end

local function read(gun: any, key: string): any
	local value = gun
	for _, name in string.split(key, ".") do
		if value == nil then
			-- A pose without this offset.
			return if string.find(key, "^Pose%.") then 0 else nil
		end
		value = (value :: any)[name]
	end
	return value
end

-- Its own tables from here on: some guns share a pose.
local function own(gun: any)
	if originals[gun.Id] then
		return
	end
	originals[gun.Id] = copy(gun)
	for key, value in gun do
		gun[key] = copy(value)
	end
end

function GunTuning.get(gun: Config.Gun, key: string): number
	return read(gun, key) or 0
end

-- False if there's no such number, or the value makes no sense.
function GunTuning.set(gun: Config.Gun, key: any, value: any): boolean
	local entry = if type(key) == "string" then byKey[key] else nil
	if not entry or type(value) ~= "number" or value ~= value or (entry.Only and not entry.Only(gun)) then
		return false
	end
	value = math.clamp(value, entry.Min, entry.Max)
	own(gun)
	local names = string.split(entry.Key, ".")
	local holder = gun :: any
	if names[1] == "Pose" then
		local pose = holder.Pose
		pose[names[2]] = pose[names[2]] or copy(ZERO)
		local offset = pose[names[2]]
		local old: Vector3 = offset[names[3]]
		offset[names[3]] = Vector3.new(
			if names[4] == "X" then value else old.X,
			if names[4] == "Y" then value else old.Y,
			if names[4] == "Z" then value else old.Z
		)
		return true
	end
	for i = 1, #names - 1 do
		holder = holder[names[i]]
	end
	holder[names[#names]] = value
	return true
end

function GunTuning.setFireSound(gun: Config.Gun, id: string)
	own(gun)
	gun.Sounds.Fire = id
end

function GunTuning.reset(gun: Config.Gun)
	local original = originals[gun.Id]
	if original then
		originals[gun.Id] = nil
		for key, value in original :: any do
			(gun :: any)[key] = value
		end
	end
end

local function short(value: number): string
	return (string.gsub(string.gsub(string.format("%.3f", value), "0+$", ""), "%.$", ""))
end

-- Everything that was changed, as text to paste.
function GunTuning.text(): string
	local lines = {}
	for _, gun in Config.Guns do
		local original = originals[gun.Id]
		local changes = {}
		if original then
			for key in byKey do
				local new, old = read(gun, key), read(original, key)
				if new ~= old and type(new) == "number" then
					table.insert(changes, `  {key} = {short(new)}  (was {short(old or 0)})`)
				end
			end
			if gun.Sounds.Fire ~= original.Sounds.Fire then
				table.insert(changes, `  Sounds.Fire = "{gun.Sounds.Fire}"`)
			end
		end
		if #changes > 0 then
			table.sort(changes)
			table.insert(lines, gun.Id)
			table.insert(lines, table.concat(changes, "\n"))
		end
	end
	return if #lines > 0 then table.concat(lines, "\n") else "nothing changed"
end

-- The gun with this id, for a request from a client.
GunTuning.gun = GunMath.get

return GunTuning
