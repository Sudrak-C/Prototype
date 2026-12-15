--!strict
-- The pre-round role roll. The server has already picked everything
-- (server/RollService); this only animates towards the results.
--   RollScreen.play(results)  shows it; doesn't wait. If one is already
--                             showing, that one is removed first.
--   RollScreen.stop()         removes it right away.
-- Order: the Survivor alone, then all Protectors together (locking in from
-- left to right), then the Hunter as a silhouette that is revealed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("RollConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Hud.Rough)
local Card = require(script.Card)
local Faces = require(script.Faces)
local Session = require(script.Session)
local Sounds = require(script.Sounds)

local C = UiConfig.Colors
local Layout = Config.Layout
local Timing = Config.Timing

local BLACK = Color3.new(0, 0, 0)

local RollScreen = {}

local current: Session.Session? = nil
local random = Random.new()

-- Remembers how see-through everything in `root` is. The returned function
-- fades it all: 0 = as it was, 1 = invisible.
local function makeFader(root: Instance): (amount: number) -> ()
	local originals: { { object: any, property: string, value: number } } = {}
	local function remember(object: any, property: string)
		if object[property] < 1 then
			table.insert(originals, { object = object, property = property, value = object[property] })
		end
	end
	for _, object in root:GetDescendants() do
		if object:IsA("GuiObject") then
			remember(object, "BackgroundTransparency")
			if object:IsA("ImageLabel") then
				remember(object, "ImageTransparency")
			elseif object:IsA("TextLabel") then
				remember(object, "TextTransparency")
			end
		elseif object:IsA("UIStroke") then
			remember(object, "Transparency")
		end
	end
	return function(amount)
		for _, original in originals do
			original.object[original.property] = original.value + (1 - original.value) * amount
		end
	end
end

local function viewport(): Vector2
	local camera = workspace.CurrentCamera
	return if camera then camera.ViewportSize else UiConfig.Scale.ReferenceSize
end

-- Black, the smoke texture and a vignette, over the whole screen.
local function makeBackground(gui: ScreenGui)
	local settings = Config.Background
	local black = Rough.new("Frame", {
		Name = "Background",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = BLACK,
		BackgroundTransparency = 1 - settings.Opacity,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 1,
	}, gui)

	if UiConfig.GrungeTextureId ~= "" then
		local view = viewport()
		local side = math.max(view.X, view.Y) * settings.SmokeScale
		Rough.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(random:NextNumber(0.4, 0.6), random:NextNumber(0.4, 0.6)),
			Size = UDim2.fromOffset(side, side),
			Rotation = random:NextNumber(0, 360),
			BackgroundTransparency = 1,
			Image = UiConfig.GrungeTextureId,
			ImageTransparency = 1 - settings.SmokeOpacity,
			ZIndex = 1,
		}, black)
	end

	if settings.VignetteImage ~= "" then
		Rough.new("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = settings.VignetteImage,
			ImageTransparency = 1 - settings.VignetteOpacity,
			ZIndex = 2,
		}, black)
		return
	end
	local size = math.clamp(settings.VignetteSize, 0.01, 0.49)
	for _, rotation in { 0, 90 } do
		local edges = Rough.new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = BLACK,
			BackgroundTransparency = 1 - settings.VignetteOpacity,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, black)
		Rough.new("UIGradient", {
			Rotation = rotation,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(size, 1),
				NumberSequenceKeypoint.new(1 - size, 1),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}, edges)
	end
end

-- The area the cards are in, laid out at ReferenceSize and scaled to fit.
local function makeContent(session: Session.Session): Frame
	local reference = UiConfig.Scale.ReferenceSize
	local content = Rough.holder(
		session.gui,
		UDim2.fromOffset(reference.X, reference.Y),
		UDim2.fromScale(0.5, 0.5),
		Vector2.new(0.5, 0.5)
	)
	content.ZIndex = 2
	local scale = Rough.new("UIScale", {}, content)
	local function fit()
		local view = viewport()
		scale.Scale = math.max(math.min(view.X / reference.X, view.Y / reference.Y), 0.1)
	end
	fit()
	local camera = workspace.CurrentCamera
	if camera then
		local connection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
		session.onStop(function()
			connection:Disconnect()
		end)
	end
	return content
end

-- Random stops, then the result, then one more for the overshoot.
local function makeEntries(
	results: Config.Results,
	faces: { Faces.Face },
	pick: Config.Pick,
	pile: "Protectors" | "Hunters" | nil,
	count: number,
	silhouette: boolean
): { Card.Entry }
	local entries: { Card.Entry } = {}
	local lobby = results.Lobby
	local last = 0
	for i = 1, count + 2 do
		local index, entity = pick.Member, pick.Entity
		if i ~= count + 1 then
			-- Never the same face twice in a row.
			repeat
				index = random:NextInteger(1, #lobby)
			until #lobby < 3 or (index ~= last and (i ~= count or index ~= pick.Member))
			local choices: { string } = if pile then (lobby[index] :: any)[pile] else {}
			entity = if #choices > 0 then choices[random:NextInteger(1, #choices)] else nil
		end
		last = index
		entries[i] = { name = lobby[index].Name, face = faces[index], entity = entity, silhouette = silhouette }
	end
	return entries
end

local function perform(session: Session.Session, results: Config.Results)
	local gui = session.gui
	local sounds = Sounds.new()
	session.onStop(sounds.destroy)
	local faces, facesReady = Faces.load(results.Lobby)

	-- Layout: three rows, each a label with its cards below.
	makeBackground(gui)
	local content = makeContent(session)
	local rowHeight = Layout.LabelHeight + Layout.Card.Y + Layout.RowGap
	local top = (UiConfig.Scale.ReferenceSize.Y - rowHeight * 3 + Layout.RowGap) / 2

	local function makeRow(row: number, label: string, cards: number, hasEntity: boolean, accent: Color3): { Card.Card }
		local y = top + rowHeight * (row - 1)
		local text = Rough.text(content, label, Layout.LabelTextSize)
		text.Position = UDim2.fromOffset(0, y)
		text.Size = UDim2.new(1, 0, 0, Layout.LabelHeight)

		local list: { Card.Card } = {}
		for i = 1, cards do
			local x = (i - (cards + 1) / 2) * (Layout.Card.X + Layout.CardGap)
			local position = UDim2.new(0.5, x, 0, y + Layout.LabelHeight + Layout.Card.Y / 2)
			list[i] = Card.new(session, sounds, content, position, hasEntity, accent)
		end
		return list
	end
	local survivor = makeRow(1, Config.Labels.Survivor, 1, false, C.Outline)[1]
	local protectors = makeRow(2, Config.Labels.Protectors, #results.Protectors, true, C.Outline)
	local hunter = makeRow(3, Config.Labels.Hunter, 1, true, C.Health)[1]

	local function roll(
		card: Card.Card,
		pick: Config.Pick,
		pile: "Protectors" | "Hunters" | nil,
		seconds: number,
		silhouette: boolean
	)
		local count = math.max(1, math.round(seconds * Config.Reel.SwapsPerSecond))
		card.roll(makeEntries(results, faces, pick, pile, count, silhouette), count, seconds)
	end
	local settle = Config.Reel.SettleTime

	local fade = makeFader(gui)
	fade(1)
	gui.Enabled = true
	session.animateAndWait(Timing.FadeIn, function(t)
		fade(1 - t)
	end)
	local deadline = os.clock() + Timing.FaceTimeout
	while not facesReady() and os.clock() < deadline do
		session.wait(0)
	end

	-- 1. The Survivor, alone.
	roll(survivor, results.Survivor, nil, Timing.SurvivorRoll, false)
	session.wait(Timing.SurvivorRoll + settle + Timing.AfterSurvivor)

	-- 2. All Protectors at once, locking in from left to right.
	local longest = 0
	for i, card in protectors do
		longest = Timing.ProtectorRoll + (i - 1) * Timing.ProtectorGap
		roll(card, results.Protectors[i], "Protectors", longest, false)
	end
	session.wait(longest + settle + Timing.AfterProtectors)

	-- 3. The Hunter: lands as a silhouette and holds, then the reveal.
	roll(hunter, results.Hunter, "Hunters", Timing.HunterRoll, true)
	session.wait(Timing.HunterRoll + settle)
	local beats = Config.Heartbeat
	local lastBeat = -1
	session.animateAndWait(Timing.HunterHold, function(t)
		local elapsed = t * Timing.HunterHold
		local beat = math.floor(elapsed / beats.Interval)
		if beat ~= lastBeat then
			lastBeat = beat
			sounds.play("Heartbeat")
		end
		local shake = if t < 1 then beats.Shake * math.exp(-(elapsed % beats.Interval) * beats.ShakeDecay) else 0
		content.Position =
			UDim2.new(0.5, random:NextNumber(-shake, shake), 0.5, random:NextNumber(-shake, shake))
	end)
	hunter.flash(Timing.RevealFlash)
	session.wait(Timing.RevealFlash)
	sounds.play("Reveal")
	hunter.reveal()

	session.wait(Timing.EndHold)
	local fadeOut = makeFader(gui)
	session.animateAndWait(Timing.FadeOut, fadeOut)
end

function RollScreen.stop()
	if current then
		current.stop()
		current = nil
	end
end

function RollScreen.play(results: Config.Results)
	RollScreen.stop()

	local gui = Instance.new("ScreenGui")
	gui.Name = "RollScreen"
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 100 -- over the HUD
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local session = Session.new(gui)
	current = session
	session.run(function()
		perform(session, results)
	end)
end

function RollScreen.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RollPlay") :: RemoteEvent
	remote.OnClientEvent:Connect(RollScreen.play)
end

return RollScreen
