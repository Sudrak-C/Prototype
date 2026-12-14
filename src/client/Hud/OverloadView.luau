--!strict
-- Under the timer: the Hunter's Overload bar. Hidden normally; fades in once
-- the Hunter's meter passes UiConfig.Overload.ShowThreshold, stays through
-- Overload (with a clear OVERLOAD label, draining), fades out once drained.
-- Its edges glitch constantly, harder while Overload is active.
-- Shown to Hunters and Protectors only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local GlitchBar = require(script.Parent.GlitchBar)
local Rough = require(script.Parent.Rough)

local C = UiConfig.Colors
local G = UiConfig.Overload.Glitch
local OverloadRules = CombatConfig.Overload

local OverloadView = {}

local SCAN_INTERVAL = 0.25

-- The model with Overload (a Hunter, or the hunter dummy) under the most pressure.
local function findHunter(): Model?
	local best: Model? = nil
	local bestScore = -1
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OverloadEnabled") == true then
			local score = if child:GetAttribute("OverloadActive") == true
				then math.huge
				else (child:GetAttribute("OverloadMeter") :: number?) or 0
			if score > bestScore then
				best, bestScore = child, score
			end
		end
	end
	return best
end

function OverloadView.init(parent: Instance, top: number)
	-- CanvasGroup so the whole thing fades together. Padded so spikes aren't clipped.
	local group = Rough.new("CanvasGroup", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, top),
		Size = UDim2.fromOffset(420, 58),
		GroupTransparency = 1,
	}, parent)

	local label = Rough.text(group, "", 24)
	label.Size = UDim2.new(1, 0, 0, 28)

	local bar = GlitchBar.new(group, Vector2.new(380, 12), C.OverloadFill, C.StaminaBack)
	bar.holder.AnchorPoint = Vector2.new(0.5, 0)
	bar.holder.Position = UDim2.new(0.5, 0, 0, 34)

	local shown = false
	local function setShown(on: boolean)
		if on == shown then
			return
		end
		shown = on
		TweenService:Create(group, TweenInfo.new(UiConfig.Overload.FadeTime), {
			GroupTransparency = if on then 0 else 1,
		}):Play()
	end

	local hunter: Model? = nil
	local lastScan = 0

	RunService.RenderStepped:Connect(function(dt)
		if os.clock() - lastScan > SCAN_INTERVAL then
			lastScan = os.clock()
			hunter = findHunter()
		end

		local role = LocalState.role()
		local allowed = role == "Hunter" or role == "Protector"
		local target = hunter
		if not (allowed and target and target.Parent) then
			setShown(false)
			return
		end

		local active = target:GetAttribute("OverloadActive") == true
		local meter = (target:GetAttribute("OverloadMeter") :: number?) or 0
		if active then
			local endsAt = (target:GetAttribute("OverloadEndsAt") :: number?) or 0
			local left = math.max(0, endsAt - LocalState.now())
			bar.fill.Size = UDim2.fromScale(math.clamp(left / OverloadRules.Duration, 0, 1), 1)
			bar.fill.BackgroundColor3 = C.OverloadActive
			label.Text = "OVERLOAD"
			label.TextColor3 = C.Text
			label.TextSize = 26
		else
			bar.fill.Size = UDim2.fromScale(math.clamp(meter / OverloadRules.MaxMeter, 0, 1), 1)
			bar.fill.BackgroundColor3 = C.OverloadFill
			label.Text = "overload"
			label.TextColor3 = C.TextDim
			label.TextSize = 18
		end

		setShown(active or meter >= UiConfig.Overload.ShowThreshold)

		-- Glitch only while (becoming) visible.
		if shown then
			local intensity = if active then G.ActiveIntensity else G.Intensity
			local speed = if active then G.ActiveSpeed else G.Speed
			if bar.update(dt, intensity, speed) then
				local flicker = math.random() < G.FlickerChance * intensity
				label.TextTransparency = if flicker then G.FlickerTransparency else 0
			end
		end
	end)
end

return OverloadView
