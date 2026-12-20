--!strict
-- Flat outlines around someone, seen through walls: the Hunter for a Survivor
-- with Echo Sense, the Survivor for the Hunter and themself. At most one of each kind.

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("RoundConfig"))
local Motion = require(script.Parent.Parent.Shop.Motion)

local Outline = {}

local current: { [string]: Highlight } = {}

local function remove(kind: string)
	local old = current[kind]
	if old then
		current[kind] = nil
		old:Destroy()
	end
end

-- Goes on at once, stays for `hold` seconds and has faded out after `seconds`.
-- Showing the same kind again starts over. `model` comes from the server, and is
-- nil if it isn't streamed in here.
function Outline.show(kind: string, model: any, seconds: number, hold: number)
	remove(kind)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return
	end
	local outline = Instance.new("Highlight")
	outline.Name = kind
	outline.FillTransparency = 1
	outline.OutlineColor = Config.Ui.Colors.Outline
	outline.OutlineTransparency = 0
	outline.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	outline.Adornee = model
	outline.Parent = model
	current[kind] = outline
	if hold < seconds then
		Motion.tween(
			outline,
			seconds - hold,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In,
			{ OutlineTransparency = 1 },
			hold
		)
	end
	task.delay(seconds, function()
		if current[kind] == outline then
			remove(kind)
		end
	end)
end

function Outline.clear()
	for kind in table.clone(current) do
		remove(kind)
	end
end

return Outline
