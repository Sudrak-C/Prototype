--!strict
-- Lighting while the shop's scene is on screen: fog, night and a starry sky,
-- on this client only. The map's own values are read once, before the first
-- change, and kept until they are all back, so opening the shop again while it
-- is still changing back can't lose them.
-- Colours and numbers move over the given time. What would look wrong
-- halfway (the time of day, the Sky) changes in the middle of it, when the
-- camera is flying fastest. The map's Atmosphere is taken out meanwhile,
-- because with one Lighting's fog does nothing.

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local Ui = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("ShopUiConfig"))

local Environment = {}

local AT_ONCE: { [string]: boolean } = { ClockTime = true, GlobalShadows = true }

local originals: { [string]: any } = {} -- Lighting's own values, while any are changed
local removed: { Instance } = {} -- the map's Sky and Atmosphere, while they're out
local sky: Sky? = nil -- ours
local tween: Tween? = nil
local change = 0 -- counts up, so an older change stops when a new one starts

local function takeOut(class: string)
	for _, object in Lighting:GetChildren() do
		if object:IsA(class) and object ~= sky then
			table.insert(removed, object)
			object.Parent = nil
		end
	end
end

local function putBack(class: string)
	for i = #removed, 1, -1 do
		local object = removed[i]
		if object:IsA(class) then
			object.Parent = Lighting
			table.remove(removed, i)
		end
	end
end

local function swap(fog: boolean, night: boolean)
	if fog then
		takeOut("Atmosphere")
	else
		putBack("Atmosphere")
	end
	if night and not sky then
		takeOut("Sky")
		local new = Instance.new("Sky")
		new.Name = "ShopNight"
		new.StarCount = Ui.Night.StarCount
		new.MoonAngularSize = Ui.Night.MoonSize
		new.SunAngularSize = 0
		new.Parent = Lighting
		sky = new
	elseif not night and sky then
		sky:Destroy()
		sky = nil
		putBack("Sky")
	end
end

-- Moves every changed value to `goal`, or back to the map's own where `goal`
-- doesn't have it.
local function move(goal: { [string]: any }, fog: boolean, night: boolean, seconds: number, done: (() -> ())?)
	change += 1
	local id = change
	if tween then
		tween:Cancel()
		tween = nil
	end
	local smooth: { [string]: any }, sudden: { [string]: any } = {}, {}
	for property, original in originals do
		local value = if goal[property] ~= nil then goal[property] else original
		if AT_ONCE[property] then
			sudden[property] = value
		else
			smooth[property] = value
		end
	end
	local function set(values: { [string]: any })
		for property, value in values do
			(Lighting :: any)[property] = value
		end
	end
	if seconds > 0 then
		local new = TweenService:Create(Lighting, TweenInfo.new(seconds, Enum.EasingStyle.Quad), smooth)
		tween = new
		new:Play()
		task.wait(seconds / 2)
		if change ~= id then
			return
		end
		set(sudden)
		swap(fog, night)
		task.wait(seconds / 2)
		if change ~= id then
			return
		end
		new:Cancel()
		tween = nil
	else
		set(sudden)
		swap(fog, night)
	end
	set(smooth)
	if done then
		done()
	end
end

-- Lighting's properties go to `goal`; with `night` the map's Sky makes room
-- for the starry one.
function Environment.set(goal: { [string]: any }, night: boolean, seconds: number)
	for property in goal do
		if originals[property] == nil then
			originals[property] = (Lighting :: any)[property]
		end
	end
	task.spawn(move, goal, true, night, seconds)
end

-- Everything back to the map's own.
function Environment.restore(seconds: number)
	task.spawn(move, {}, false, false, seconds, function()
		table.clear(originals)
	end)
end

return Environment
