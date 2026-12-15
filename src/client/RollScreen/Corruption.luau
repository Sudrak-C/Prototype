--!strict
-- Corrupted text for a hidden Hunter: a label that keeps scrambling until it
-- settles into its real text. Runs on the session's frame loop and ends itself.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RollConfig"))
local Session = require(script.Parent.Session)

local Settings = Config.Corruption

export type Corruption = {
	-- Scrambles at a new random length. Set the label's Position first.
	start: () -> (),
	-- Locks in `text` from left to right, then stops.
	settle: (text: string) -> (),
	stop: () -> (),
}

local Corruption = {}

local BLACK = Color3.new(0, 0, 0)
local ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;" }

local random = Random.new()

local function split(text: string): { string }
	local characters = {}
	for first, last in utf8.graphemes(text) do
		local character = string.sub(text, first, last)
		table.insert(characters, ESCAPES[character] or character)
	end
	return characters
end

local GLYPHS = split(Settings.Glyphs)

function Corruption.new(session: Session.Session, label: TextLabel): Corruption
	local color = label.TextColor3
	local position = label.Position
	local running = false
	local length = 0
	local real: { string } = {} -- empty until it settles
	local settled = 0

	local function draw()
		local parts = table.create(length)
		for i = 1, length do
			if i <= settled then
				parts[i] = real[i]
				continue
			end
			local glyph = GLYPHS[random:NextInteger(1, #GLYPHS)]
			if random:NextNumber() < Settings.FlickerChance then
				local dim = color:Lerp(BLACK, random:NextNumber(0, Settings.FlickerDim))
				glyph = `<font color="#{dim:ToHex()}">{glyph}</font>`
			end
			parts[i] = glyph
		end
		label.Text = table.concat(parts)

		local shift = UDim2.new()
		if random:NextNumber() < Settings.ShiftChance then
			local amount = random:NextInteger(1, Settings.ShiftPixels) * (if random:NextNumber() < 0.5 then -1 else 1)
			shift = if random:NextNumber() < 0.5 then UDim2.fromOffset(amount, 0) else UDim2.fromOffset(0, amount)
		end
		label.Position = position + shift
	end

	local function tick(t: number)
		if t >= 1 and running then
			draw()
			session.animate(1 / Settings.CorruptRate, tick)
		end
	end

	local corruption = {} :: Corruption

	function corruption.start()
		position = label.Position
		length = random:NextInteger(Settings.MinLength, Settings.MaxLength)
		real, settled = {}, 0
		label.RichText = true
		draw()
		if not running then
			running = true
			session.animate(1 / Settings.CorruptRate, tick)
		end
	end

	function corruption.stop()
		if running then
			running = false
			label.RichText = false
			label.Position = position
		end
	end

	function corruption.settle(text)
		position = label.Position
		real, settled = split(text), 0
		length = #real
		session.animate(length * Settings.SettleDelay, function(t)
			if not running then
				return
			end
			local now = math.floor(t * length + 0.001)
			if now > settled then
				settled = now
				draw()
			end
			if t >= 1 then
				corruption.stop()
				label.Text = text
			end
		end)
	end

	return corruption
end

return Corruption
