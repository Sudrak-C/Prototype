--!strict
-- Shows the round (server/Round) on this player's screen, and passes on what the
-- Survivor does at a lever. Everything but the results is part of the HUD, so
-- it's hidden with it while a menu is open.
--   Count       LEVERS x/5             Notice      messages
--   Countdown   held, respawn          Markers     the exit, pings
--   LeverInput, LeverView              Results     the last screen

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig"))
local Hud = require(script.Parent.Hud)
local LocalState = require(script.Parent.LocalState)
local MenuChrome = require(script.Parent.MenuChrome)
local RollScreen = require(script.Parent.RollScreen)
local SurvivorMovement = require(script.Parent.SurvivorMovement)
local Count = require(script.Count)
local Countdown = require(script.Countdown)
local LeverInput = require(script.LeverInput)
local LeverView = require(script.LeverView)
local Markers = require(script.Markers)
local Notice = require(script.Notice)
local Results = require(script.Results)
local State = require(script.State)

local Round = {}

local moving: Model? = nil -- the body SurvivorMovement was started for

-- Echo Sense: a flat outline around the Hunter, through walls.
local function echo(hunter: any, seconds: number)
	if typeof(hunter) ~= "Instance" or not hunter:IsA("Model") then
		return -- not streamed in
	end
	local outline = Instance.new("Highlight")
	outline.Name = "EchoSense"
	outline.FillTransparency = 1
	outline.OutlineColor = Config.Ui.Colors.Echo
	outline.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	outline.Adornee = hunter
	outline.Parent = hunter
	task.delay(seconds, outline.Destroy, outline)
end

local HANDLERS: { [string]: (...any) -> () } = {
	Notice = Notice.show,
	Ping = Markers.ping,
	Check = LeverInput.onCheck,
	Verdict = LeverInput.onVerdict,
	Echo = echo,
	Results = Results.show,
}

-- Starts and stops the Survivor's own movement with their body.
local function updateMovement(dt: number)
	local char, humanoid, root = LocalState.character()
	local wanted = if State.role() == "Survivor" and State.isPlaying() then char else nil
	if wanted ~= moving then
		if moving then
			SurvivorMovement.stop()
		end
		moving = wanted
		if wanted and humanoid and root then
			SurvivorMovement.start(wanted, humanoid, root)
		end
	end
	if wanted then
		SurvivorMovement.step(dt)
	end
end

local function onPhase()
	local phase = State.phase()
	if phase == "Roll" then
		MenuChrome.closeOthers("") -- nobody misses the roll in the shop
	elseif phase == "Lobby" then
		Results.hide()
	end
	if phase ~= "Roll" then
		RollScreen.stop() -- /round end during the roll
	end
end

function Round.init()
	local canvas = Hud.canvas()
	Count.init(canvas)
	Notice.init(canvas)
	Countdown.init(canvas)
	Markers.init(canvas)
	LeverView.init(canvas)
	LeverInput.init()
	Results.init()

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RoundEvent") :: RemoteEvent
	remote.OnClientEvent:Connect(function(kind: string, ...)
		local handler = HANDLERS[kind]
		if handler then
			handler(...)
		end
	end)

	for _, name in { "LeversDone", "LeversTotal", "RoundPhase" } do
		ReplicatedStorage:GetAttributeChangedSignal(name):Connect(Count.update)
	end
	Players.LocalPlayer:GetAttributeChangedSignal("RoundRole"):Connect(Count.update)
	Count.update()
	ReplicatedStorage:GetAttributeChangedSignal("RoundPhase"):Connect(onPhase)

	RunService.RenderStepped:Connect(function(dt)
		LeverInput.update(dt)
		Countdown.update()
		Markers.update()
	end)
	RunService.PreSimulation:Connect(updateMovement)
end

return Round
