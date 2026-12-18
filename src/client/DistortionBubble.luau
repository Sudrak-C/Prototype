--!strict
-- Glass bubbles that bend what's behind them while they grow, like a shockwave.
-- Only on this client, and only on high graphics quality.
-- The idea and the growth come from the "Distortion Module" YouTube tutorial
-- (BubbleModule.CreateBubble); this is our own version of it.
-- The trick is glass with a transparency ABOVE 1: the further above, the harder it
-- bends and the more it mirrors, so a subtle one starts close to 1. At exactly 1 it
-- does nothing, so a bubble that starts tiny and ends at 1 comes and goes without a
-- pop. Roblox only draws such glass with a Highlight in it, even one that's turned
-- off. It's a side effect of the engine rather than a real feature, so if the
-- bubbles are ever gone, look there first.
-- Numbers are in shared/VfxConfig.Glass.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Settings = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VfxConfig")).Glass
local VfxPool = require(script.Parent.VfxPool)

type Bubble = {
	part: Part,
	from: Vector3,
	to: Vector3,
	size: number, -- studs across at the end
	transparency: number, -- at the start; above 1
	startedAt: number,
	life: number,
}

local DistortionBubble = {}

local FLAT = Vector3.new(1, 0, 1)

local live: { Bubble } = {}
local connection: RBXScriptConnection? = nil

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function place(bubble: Bubble, t: number)
	local grown = TweenService:GetValue(t, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
	local size = lerp(Settings.StartSize, bubble.size, grown)
	local position = bubble.from:Lerp(bubble.to, grown)
	-- Glass hides see-through things behind it, also other glass. So it's moved away
	-- from the camera, and further the bigger it is: rings show on top of it, and
	-- new small bubbles on top of old big ones.
	local camera = workspace.CurrentCamera
	local away = if camera then (position - camera.CFrame.Position) * FLAT else Vector3.zero
	if away.Magnitude > 0.01 then
		position += away.Unit * (Settings.PushBack + size * Settings.PushPerStud)
	end
	bubble.part.Size = Vector3.one * size
	bubble.part.CFrame = CFrame.new(position)
	bubble.part.Transparency = lerp(bubble.transparency, Settings.EndTransparency, grown)
end

local function step()
	local now = os.clock()
	for i = #live, 1, -1 do
		local bubble = live[i]
		local t = (now - bubble.startedAt) / bubble.life
		if t < 1 then
			place(bubble, t)
		else
			live[i] = live[#live]
			live[#live] = nil
			bubble.part:Destroy()
		end
	end
	if #live == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Grows from nothing at `from` to `size` studs across at `to`, bending as hard as
-- `transparency` (above 1) says and then less and less. Every one gets a new part
-- and nothing carries over, so they're all the same. Left out without a word when
-- there are too many already.
function DistortionBubble.create(from: Vector3, to: Vector3, size: number, life: number, transparency: number)
	-- Glass.Enabled is the one switch for all of them.
	if not Settings.Enabled or #live >= Settings.MaxBubbles then
		return
	end
	local part = VfxPool.makePart()
	part.Name = "Bubble"
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.Glass
	part.Color = Settings.Tint
	part.Reflectance = 0
	part.CastShadow = false
	local highlight = Instance.new("Highlight") -- see the top of this file
	highlight.Enabled = false
	highlight.Parent = part

	local bubble: Bubble = {
		part = part,
		from = from,
		to = to,
		size = size,
		transparency = transparency,
		startedAt = os.clock(),
		life = life,
	}
	place(bubble, 0)
	table.insert(live, bubble)
	if not connection then
		connection = RunService.RenderStepped:Connect(step)
	end
end

return DistortionBubble
