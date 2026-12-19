--!strict
-- The pre-round role roll. The server has already picked everything
-- (server/RollService); this only animates towards the results.
--   RollScreen.play(results)  shows it; doesn't wait. If one is already
--                             showing, that one is removed first.
--   RollScreen.stop()         removes it right away.
-- Order: the Survivor alone, on a wheel with everyone in the lobby, then all Protectors together (locking in from
-- left to right), then the Hunter as a silhouette that is revealed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("RollConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Grit = require(script.Parent.Grit)
local Rough = require(script.Parent.Hud.Rough)
local Widgets = require(script.Parent.Shop.Widgets)
local Card = require(script.Card)
local Faces = require(script.Faces)
local Session = require(script.Session)
local Sounds = require(script.Sounds)

local Accents = UiConfig.Accents
local Layout = Config.Layout
local Timing = Config.Timing

local RollScreen = {}

local current: Session.Session? = nil
local random = Random.new()

-- Remembers how see-through everything in `roots` is. The returned function
-- fades it all: 0 = as it was, 1 = invisible.
local function makeFader(roots: { Instance }): (amount: number) -> ()
	local originals: { { object: any, property: string, value: number } } = {}
	local function remember(object: any, property: string)
		if object[property] < 1 then
			table.insert(originals, { object = object, property = property, value = object[property] })
		end
	end
	for _, root in roots do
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
	end
	return function(amount)
		for _, original in originals do
			original.object[original.property] = original.value + (1 - original.value) * amount
		end
	end
end

local function makeGui(name: string, insets: Enum.ScreenInsets, order: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ScreenInsets = insets
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

-- The area the cards are in, `size` pixels before scaling. Hangs from the top
-- of the screen and always fits it. It is clear of notches but not of Roblox's
-- top bar: that only has buttons in the corners, and the top card is centred.
local function makeContent(session: Session.Session, size: Vector2): (ScreenGui, Frame)
	local gui = makeGui("RollScreenCards", Enum.ScreenInsets.DeviceSafeInsets, 101)
	local content =
		Rough.holder(gui, UDim2.fromOffset(size.X, size.Y), UDim2.fromScale(0.5, 0), Vector2.new(0.5, 0))
	local scale = Rough.new("UIScale", {}, content)
	local function fit()
		local space = gui.AbsoluteSize
		if space.X > 0 and space.Y > 0 then
			scale.Scale = math.min(space.X / size.X, space.Y / size.Y)
			Widgets.setScale(gui, scale.Scale)
		end
	end
	fit()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit) -- ends with the gui
	session.onStop(function()
		gui:Destroy()
	end)
	return gui, content
end

-- Random stops, then the result, then one more for the overshoot.
local function makeEntries(
	results: Config.Results,
	faces: { Faces.Face },
	pick: Config.Pick,
	pile: "Protectors" | "Hunters",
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
			local choices: { string } = (lobby[index] :: any)[pile]
			entity = if #choices > 0 then choices[random:NextInteger(1, #choices)] else nil
		end
		last = index
		entries[i] = { name = lobby[index].Name, face = faces[index], entity = entity, silhouette = silhouette }
	end
	return entries
end

-- The Survivor's wheel: everyone in the lobby by turns in one random order, that
-- comes out at the pick. One more after it for the overshoot.
local function makeWheel(results: Config.Results, faces: { Faces.Face }, pick: Config.Pick, count: number): { Card.Entry }
	local lobby = results.Lobby
	local order: { number } = {}
	for i = 1, #lobby do
		order[i] = i
	end
	random:Shuffle(order)
	local start = table.find(order, pick.Member) or 1
	local entries: { Card.Entry } = {}
	for i = 1, count + 2 do
		local member = order[(start - 1 + i - (count + 1)) % #order + 1]
		entries[i] = { name = lobby[member].Name, face = faces[member], entity = nil, silhouette = false }
	end
	return entries
end

local function perform(session: Session.Session, results: Config.Results)
	local gui = session.gui
	local sounds = Sounds.new()
	session.onStop(sounds.destroy)
	local faces, facesReady = Faces.load(results.Lobby)

	-- Layout: three rows, each a label with its cards below.
	Grit.background(gui, Config.Background, false)
	local headHeight = Layout.LabelHeight + Layout.LabelGap
	local rowHeight = headHeight + Card.Size.Y + Layout.RowGap
	local widest = math.max(#results.Protectors, 1)
	local cardsGui, content = makeContent(
		session,
		Vector2.new(
			widest * (Card.Size.X + Layout.CardGap) - Layout.CardGap + Layout.SideMargin * 2,
			Layout.TopMargin + rowHeight * 3 - Layout.RowGap + Layout.BottomMargin
		)
	)

	local function makeRow(row: number, label: string, cards: number, accent: Color3, border: string): { Card.Card }
		local y = Layout.TopMargin + rowHeight * (row - 1)
		local strip = Rough.holder(
			content,
			UDim2.fromOffset(Layout.LabelWidth, Layout.LabelHeight),
			UDim2.new(0.5, 0, 0, y),
			Vector2.new(0.5, 0)
		)
		strip.Name = "Heading"
		Widgets.textureFrom(strip, Config.Heading.Brush, "Brush", Config.Heading.Color, Widgets.Z.Brush)
		local text = Widgets.text(strip, label, Layout.LabelTextSize, Config.Heading.TextColor)
		text.FontFace = Font.new(text.FontFace.Family, Enum.FontWeight.Bold)

		local list: { Card.Card } = {}
		for i = 1, cards do
			local x = (i - (cards + 1) / 2) * (Card.Size.X + Layout.CardGap)
			local position = UDim2.new(0.5, x, 0, y + headHeight + Card.Size.Y / 2)
			list[i] = Card.new(session, sounds, content, position, accent, border)
		end
		return list
	end
	local big, small = Config.Card.BigBorder, Config.Card.SmallBorder
	local survivor = makeRow(1, Config.Labels.Survivor, 1, Accents.SurvivorAccent, big)[1]
	local protectors = makeRow(2, Config.Labels.Protectors, #results.Protectors, Accents.SaviorAccent, small)
	local hunter = makeRow(3, Config.Labels.Hunter, 1, Accents.HunterAccent, big)[1]

	local function roll(
		card: Card.Card,
		pick: Config.Pick,
		pile: "Protectors" | "Hunters",
		seconds: number,
		silhouette: boolean
	)
		local count = math.max(1, math.round(seconds * Config.Reel.SwapsPerSecond))
		card.roll(makeEntries(results, faces, pick, pile, count, silhouette), count, seconds)
	end
	local settle = Config.Reel.SettleTime

	local fade = makeFader({ gui, cardsGui })
	fade(1)
	gui.Enabled = true
	cardsGui.Enabled = true
	session.animateAndWait(Timing.FadeIn, function(t)
		fade(1 - t)
	end)
	local deadline = os.clock() + Timing.FaceTimeout
	while not facesReady() and os.clock() < deadline do
		session.wait(0)
	end

	-- 1. The Survivor, alone.
	local turns = math.max(1, math.round(Timing.SurvivorRoll * Config.Reel.SurvivorSwapsPerSecond))
	local wheel = makeWheel(results, faces, results.Survivor, turns)
	survivor.roll(wheel, turns, Timing.SurvivorRoll, Config.Reel.SurvivorPop)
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
			UDim2.new(0.5, random:NextNumber(-shake, shake), 0, random:NextNumber(-shake, shake))
	end)
	hunter.flash(Timing.RevealFlash)
	session.wait(Timing.RevealFlash)
	sounds.play("Reveal")
	hunter.reveal()

	session.wait(Timing.EndHold)
	local fadeOut = makeFader({ gui, cardsGui })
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

	-- Only the background; over the HUD and the whole screen.
	local gui = makeGui("RollScreen", Enum.ScreenInsets.None, 100)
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
