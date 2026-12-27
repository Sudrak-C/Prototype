--!strict
-- Shows the round (server/Round) on this player's screen, and passes on what the
-- Survivor does at a lever or the heli. Everything but the results and the fade is
-- part of the HUD, so it's hidden with it while a menu is open.
--   Count       LEVERS x/5             Notice      messages
--   Countdown   held, respawn          Markers     the exit, the heli, pings
--   LeverInput, LeverView              Results     the last screen
--   HeliView    the heli and its flight
--   Outline     around the Hunter or the Survivor, through walls

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CameraConfig = require(Shared:WaitForChild("CameraConfig"))
local Config = require(Shared:WaitForChild("RoundConfig"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local Hud = require(script.Parent.Hud)
local Lean = require(script.Parent.Lean)
local LocalState = require(script.Parent.LocalState)
local MenuChrome = require(script.Parent.MenuChrome)
local PlayerCamera = require(script.Parent.PlayerCamera)
local RollScreen = require(script.Parent.RollScreen)
local SurvivorMovement = require(script.Parent.SurvivorMovement)
local Count = require(script.Count)
local Countdown = require(script.Countdown)
local HeliView = require(script.HeliView)
local LeverInput = require(script.LeverInput)
local LeverView = require(script.LeverView)
local Markers = require(script.Markers)
local Notice = require(script.Notice)
local Outline = require(script.Outline)
local Results = require(script.Results)
local State = require(script.State)

local Round = {}

local moving: Model? = nil -- the body SurvivorMovement was started for

local HANDLERS: { [string]: (...any) -> () } = {
	Notice = Notice.show,
	Ping = Markers.ping,
	Exit = Markers.showExit,
	Check = LeverInput.onCheck,
	Verdict = LeverInput.onVerdict,
	Echo = function(hunter, seconds)
		Outline.show("EchoSense", hunter, seconds, seconds)
	end,
	Outline = function(survivor)
		local settings = Config.SurvivorOutline
		Outline.show("SurvivorOutline", survivor, settings.Seconds, settings.HoldSeconds)
	end,
	Results = Results.show,
}

-- Starts and stops the Survivor's own movement and zoom limits with their body,
-- also outside a round (/char survivor).
local function updateMovement(dt: number)
	local char, humanoid, root = LocalState.character()
	local wanted = if MoveRules.isSurvivorBody(char) then char else nil
	if wanted ~= moving then
		if moving then
			SurvivorMovement.stop()
		end
		moving = wanted
		PlayerCamera.limitZoom(if wanted then CameraConfig.SurvivorZoom else nil)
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
	if not State.isPlaying() then
		Outline.clear()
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
	SurvivorMovement.init()
	Lean.init(SurvivorMovement.leanState)
	HeliView.init()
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
		HeliView.update(dt)
		Markers.update()
	end)
	RunService.PreSimulation:Connect(updateMovement)
end

return Round
