--!strict
-- The equipped perks as faint stamp rings, bottom left. The ring of a perk that
-- does something lights up with a small punch, then fades back.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArmoryConfig = require(Shared:WaitForChild("ArmoryConfig"))
local Config = require(Shared:WaitForChild("SurvivorUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local HudRoot = require(script.Parent.Parent.Hud.HudRoot)
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Parent.Shop.Motion)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local ItemInfo = require(script.Parent.ItemInfo)

local P = Config.Perks

type Ring = { frame: Frame, image: ImageLabel, icon: ImageLabel, letter: TextLabel, id: string?, lit: number }

local Perks = {}

local player = Players.LocalPlayer
local holder: Frame
local rings: { Ring } = {}

local function setTransparency(ring: Ring, value: number, seconds: number)
	local style, out = Enum.EasingStyle.Sine, Enum.EasingDirection.Out
	Motion.tween(ring.image, seconds, style, out, { ImageTransparency = value })
	Motion.tween(ring.icon, seconds, style, out, { ImageTransparency = value })
	Motion.tween(ring.letter, seconds, style, out, { TextTransparency = value })
end

local function makeRing(index: number, lift: number): Ring
	local frame = Rough.holder(
		holder,
		UDim2.fromOffset(P.Size, P.Size),
		UDim2.new(0, P.Left + P.Size / 2 + (index - 1) * (P.Size + P.Gap), 1, -P.Bottom - P.Size / 2 - lift),
		Vector2.new(0.5, 0.5)
	)
	frame.Visible = false
	local function picture(image: string, share: number): ImageLabel
		return Rough.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(share, share),
			BackgroundTransparency = 1,
			Image = image,
			ImageColor3 = P.Color,
			ImageTransparency = P.FaintTransparency,
			ScaleType = Enum.ScaleType.Fit,
		}, frame)
	end
	local letter = Widgets.text(frame, "", P.LetterTextSize, P.Color)
	letter.TextTransparency = P.FaintTransparency
	return {
		frame = frame,
		image = picture(P.Image, 1),
		icon = picture("", P.IconShare),
		letter = letter,
		id = nil,
		lit = 0,
	}
end

-- The perk `id` just did something.
function Perks.fire(id: string)
	for _, ring in rings do
		if ring.id == id then
			ring.lit += 1
			local mine = ring.lit
			setTransparency(ring, 0, 0)
			Motion.punch(ring.frame, P.PunchScale, P.PunchTime)
			task.delay(P.HoldSeconds, function()
				if ring.lit == mine then
					setTransparency(ring, P.FaintTransparency, P.FadeSeconds)
				end
			end)
		end
	end
end

function Perks.visibleRings(): { GuiObject }
	local visible: { GuiObject } = {}
	if holder.Visible then
		for _, ring in rings do
			if ring.frame.Visible then
				table.insert(visible, ring.frame)
			end
		end
	end
	return visible
end

function Perks.setVisible(visible: boolean)
	holder.Visible = visible
end

function Perks.init(canvas: Frame)
	holder = Rough.holder(canvas, UDim2.fromScale(1, 1))
	holder.Name = "SurvivorPerks"
	local lift = if HudRoot.isTouchOnly() then UiConfig.TouchLift else 0
	for _, slot in ArmoryConfig.Slots do
		if slot.Type ~= "Perk" then
			continue
		end
		local index = #rings + 1
		local ring = makeRing(index, lift)
		rings[index] = ring
		local name = "Perk" .. index
		local function update()
			local item = ItemInfo.get(player:GetAttribute(name))
			ring.id = if item then item.Id else nil
			ring.frame.Visible = item ~= nil
			ItemInfo.show(item, ring.icon, ring.letter)
		end
		player:GetAttributeChangedSignal(name):Connect(update)
		update()
	end
end

return Perks
