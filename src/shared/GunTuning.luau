--!strict
-- Changes a gun's numbers while the game runs, for the test panel (client/GunLab). The
-- client and the server each have their own GunConfig in memory, so both call set() with
-- the same values; GunConfig.luau itself never changes. Nothing here runs without the
-- panel. The numbers all guns share (GunTuning.View: the camera, what a shot does to it)
-- are only that client's.

local Config = require(script.Parent.GunConfig)
local GunMath = require(script.Parent.GunMath)
local Live = require(script.Parent.LiveNumbers)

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
	field("FireRate", "fire rate (shots per second)", 0.5, 25, 0.1),
	field("Mag", "magazine", 1, 200, 1),
	field("Spare", "spare ammo", 0, 400, 1),
	field("Spread.Hip", "spread, hip", 0, 12, 0.1),
	field("Spread.Aim", "spread, aiming", 0, 12, 0.1),
	field("Recoil.Punch", "recoil: shake and gun kick", 0, 5, 0.05),
	field("Recoil.Slower", "recoil: slower back after a shot", 0.5, 5, 0.1),
	field("Recoil.Up", "recoil: up per shot", 0, 2, 0.01),
	field("Recoil.Climb", "recoil: climb limit", 0, 8, 0.1),
	field("Recoil.Recover", "recoil: recovery", 1, 25, 0.5),
	field("Fx.Flash", "flash size", 0, 6, 0.05),
	field("Fx.TracerWidth", "tracer width", 0.02, 1, 0.01),
	field("ReloadSeconds", "reload time", 0.3, 8, 0.1, function(gun: Config.Gun)
		return gun.Reload ~= "Shell"
	end),
	field("ShellSeconds", "time per shell", 0.2, 2, 0.05, function(gun: Config.Gun)
		return gun.Reload == "Shell"
	end),
	field("Fx.Volume", "shot volume", 0, 3, 0.05),
	field("Fx.Pitch", "shot pitch", 0.4, 6, 0.05),
} :: { Field }

-- The camera with a gun out, and what a shot does to it and to the gun.
GunTuning.View = Live.of(Config, {
	Live.field("Camera.Hold.Right", "NOT AIMING: right", -3, 4, 0.05),
	Live.field("Camera.Hold.Up", "NOT AIMING: up", 0, 5, 0.05),
	Live.field("Camera.Hold.Back", "NOT AIMING: back", 1, 9, 0.1),
	Live.field("Camera.Hold.Fov", "not aiming: field of view", 40, 110, 1),
	Live.field("Camera.Aim.Right", "aiming: right", -3, 4, 0.05),
	Live.field("Camera.Aim.Up", "aiming: up", 0, 5, 0.05),
	Live.field("Camera.Aim.Fov", "AIM ZOOM (field of view)", 40, 87, 1), -- moves the camera back by itself
	Live.field("Camera.Aim.Back", "aiming: back, as with 87", 1, 4, 0.1),
	Live.field("Camera.In.Most", "into aiming: 80% after", 0.02, 0.6, 0.01),
	Live.field("Camera.In.All", "into aiming: done after", 0.03, 1, 0.01),
	Live.field("Camera.Out.Most", "out of aiming: 80% after", 0.02, 0.6, 0.01),
	Live.field("Camera.Out.All", "out of aiming: done after", 0.03, 1, 0.01),
	Live.field("Punch.Share", "camera shake", 0, 1.5, 0.05),
	Live.field("Camera.Corners.Opacity", "dark corners", 0, 1, 0.05),
	Live.field("Camera.Corners.Size", "size of the corners", 0.2, 2, 0.05),
	Live.field("Camera.Saturation", "colour while aiming", -1, 0.5, 0.02),
	Live.field("Punch.Up", "shot: up", 0, 6, 0.1),
	Live.field("Punch.Side", "shot: sideways", 0, 4, 0.1),
	Live.field("Punch.Roll", "shot: roll, most", 0, 6, 0.1),
	Live.field("Punch.RollLeast", "shot: roll, least", 0, 6, 0.1),
	Live.field("Punch.Fov", "shot: wider", 0, 10, 0.1),
	Live.field("Punch.Back", "shot: back after", 0.03, 0.6, 0.01),
	Live.field("Punch.Dip", "shot: dip below", 0, 4, 0.1),
	Live.field("Punch.Settle", "shot: dip lasts", 0.03, 0.8, 0.01),
	Live.field("Kick.Back", "gun kick: back", 0, 0.8, 0.01),
	Live.field("Kick.Up", "gun kick: up, most", 0, 12, 0.1),
	Live.field("Kick.UpLeast", "gun kick: up, least", 0, 12, 0.1),
	Live.field("Kick.Roll", "gun kick: roll", 0, 12, 0.1),
	Live.field("Kick.Seconds", "gun kick: back after", 0.03, 0.6, 0.01),
	Live.field("Hud.Ring.Size", "shotgun crosshair size", 0.15, 1, 0.01),
})

-- The pose sliders, for each way of holding it.
GunTuning.Stances = {
	{ Key = "Hold", Label = "HOLD" },
	{ Key = "Aim", Label = "AIM" },
	{ Key = "Sprint", Label = "SPRINT" },
	{ Key = "Crawl", Label = "CRAWL" },
	{ Key = "Up", Label = "RELOAD 1, UP" },
	{ Key = "Out", Label = "RELOAD 2, TO THE SIDE" },
	{ Key = "Front", Label = "RELOAD 3, IN FRONT" },
}
-- What of a stance, its name here, its axes (nil = one number), the most of it, the step.
local PARTS = {
	{ "At", "gun", { "right", "up", "back" }, 2.5, 0.01 },
	{ "Turn", "turn", { "up", "left", "over" }, 90, 1 },
	{ "Twist", "body twist", nil, 90, 1 },
	{ "Right", "on right hand", { "outwards", "out of it", "up" }, 1, 0.01 },
	{ "RightRoll", "right arm roll", nil, 180, 1 },
	{ "Left", "on left hand", { "outwards", "out of it", "up" }, 1, 0.01 },
	{ "LeftRoll", "left arm roll", nil, 180, 1 },
	{ "Along", "left hand back", nil, 1.5, 0.01 },
	{ "Cheek", "head to the stock", nil, 30, 1 },
}
local LOADING = { "Up", "Out", "Front" }
GunTuning.PoseFields = {} :: { [string]: { Field } }
local byKey: { [string]: Field } = {}
for _, stance in GunTuning.Stances do
	local list = {}
	for _, part in PARTS :: { any } do
		if part[1] == "Twist" and table.find(LOADING, stance.Key) then
			continue -- the body stays as it is in a reload
		end
		local key = `Pose.{stance.Key}.{part[1]}`
		if not part[3] then
			table.insert(list, field(key, part[2], -part[4], part[4], part[5]))
			continue
		end
		for i, axis in { "X", "Y", "Z" } do
			table.insert(list, field(`{key}.{axis}`, `{part[2]} {part[3][i]}`, -part[4], part[4], part[5]))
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

-- How high the gun is, first of all the sliders. The same numbers are "gun up" in the POSE
-- sections of HOLD and AIM.
GunTuning.Heights = {
	field("Pose.Hold.At.Y", "GUN HEIGHT, hold", -1, 1.5, 0.01),
	field("Pose.Aim.At.Y", "GUN HEIGHT, aim", -1, 1.5, 0.01),
} :: { Field }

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
	return Live.read(gun, key) or 0
end

-- False if there's no such number, or the value makes no sense.
function GunTuning.set(gun: Config.Gun, key: any, value: any): boolean
	local entry = if type(key) == "string" then byKey[key] else nil
	if not entry or not Live.isNumber(value) or (entry.Only and not entry.Only(gun)) then
		return false
	end
	own(gun)
	local whole = entry.Step == 1 and math.round(value) or value
	Live.write(gun, entry.Key, math.clamp(whole, entry.Min, entry.Max))
	return true
end

-- `speed` and `volume` as that sound had them where it's from.
function GunTuning.setFireSound(gun: Config.Gun, id: string, speed: number, volume: number)
	GunTuning.set(gun, "Fx.Pitch", speed)
	GunTuning.set(gun, "Fx.Volume", volume)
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

-- Everything that was changed, as text to paste.
function GunTuning.text(): string
	local lines = {}
	for _, gun in Config.Guns do
		local original = originals[gun.Id]
		local changes = {}
		if original then
			for key in byKey do
				local new, old = Live.read(gun, key), Live.read(original, key)
				if type(new) == "number" and Live.differs(new, old or 0) then
					table.insert(changes, Live.change(key, new, old or 0))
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
	local shared = GunTuning.View.text()
	if #shared > 0 then
		table.insert(lines, "all guns")
		table.insert(lines, table.concat(shared, "\n"))
	end
	return if #lines > 0 then table.concat(lines, "\n") else "nothing changed"
end

-- The gun with this id, for a request from a client.
GunTuning.gun = GunMath.get

return GunTuning
