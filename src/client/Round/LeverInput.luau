--!strict
-- The Survivor at a lever: hold E (X on a gamepad, or the prompt on a phone) to
-- pull it, press Space (A, or tap) when the needle is in the green. Getting on the
-- heli is the same, without the green. Only tells the server; progress and results
-- come back (server/Round/Levers, Heli).

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local HeliView = require(script.Parent.HeliView)
local LeverView = require(script.Parent.LeverView)
local State = require(script.Parent.State)

local LeverInput = {}

local TAG = "RoundLever"
local ACTION = "RoundTimingCheck"
local PULL_KEYS = { [Enum.KeyCode.E] = true, [Enum.KeyCode.ButtonX] = true }

local player = Players.LocalPlayer
local remote: RemoteEvent

local keyDown = false -- E is held, and hasn't been used up by a pull that ended
local asked = false -- the server was told to pull or board
local touch: InputObject? = nil -- the finger holding the prompt
local near: Model? = nil -- a lever, or the heli
local nearHeli = false -- it's the heli
local check: Config.Check? = nil
local pressed = false -- this check was answered
local bound = false
local sinceVerdict = 0

local function pulling(): boolean
	return player:GetAttribute("PullingLever") ~= nil
end

local function boarding(): boolean
	return player:GetAttribute("BoardingHeli") == true
end

local function press()
	local current = check
	if current and not pressed and LocalState.now() >= current.StartsAt then
		pressed = true
		remote:FireServer("Press", current.Id, LocalState.now())
	end
end

-- Takes Space away from jumping while at a lever or a check is waiting for it.
local function bindPress(on: boolean)
	if on == bound then
		return
	end
	bound = on
	LocalState.jumpTaken = on
	if on then
		ContextActionService:BindActionAtPriority(ACTION, function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				press()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
	else
		ContextActionService:UnbindAction(ACTION)
	end
end

local function letGo()
	keyDown = false
	touch = nil
	if asked then
		asked = false
		LocalState.leverOverUntil = os.clock() + LocalState.ANSWER_SECONDS -- they can go at once
		remote:FireServer("Release")
	end
end

-- The heli if it's in reach, or else the closest unfinished lever; only what can be
-- used now. Also whether it's the heli.
local function findNear(): (Model?, boolean)
	local phase = State.phase()
	if State.role() ~= "Survivor" or (phase ~= "Match" and phase ~= "Overtime") or LocalState.menuOpen then
		return nil, false
	end
	local _, _, root = LocalState.character()
	if not root or player:GetAttribute("InHeli") == true then
		return nil, false
	end
	local heli = if phase == "Overtime" and not pulling() then HeliView.near(root.Position) else nil
	if heli then
		return heli, true
	end
	local best: Model? = nil
	local nearest = Config.Levers.Range
	for _, lever in CollectionService:GetTagged(TAG) do
		if lever:IsA("Model") and lever:GetAttribute("Done") ~= true then
			local distance = (lever:GetPivot().Position - root.Position).Magnitude
			if distance <= nearest then
				best, nearest = lever, distance
			end
		end
	end
	return best, false
end

-- Every frame.
function LeverInput.update(dt: number)
	near, nearHeli = findNear()
	if asked and (LocalState.menuOpen or not near) then
		letGo()
	elseif keyDown and near and not asked then
		asked = true
		LocalState.leverOverUntil = 0
		if nearHeli then
			remote:FireServer("Board")
		else
			remote:FireServer("Pull", near)
		end
	end

	local done = (ReplicatedStorage:GetAttribute("LeversDone") :: number?) or 0
	local total = (ReplicatedStorage:GetAttribute("LeversTotal") :: number?) or Config.Levers.Count
	local busy = pulling() or boarding()
	if boarding() and near then
		LeverView.showProgress(Config.Text.Boarding, (near:GetAttribute("Progress") :: number?) or 0, dt)
	elseif pulling() and near then
		LeverView.showProgress(
			string.format(Config.Text.Lever, done + 1, total),
			(near:GetAttribute("Progress") :: number?) or 0,
			dt
		)
	else
		LeverView.showProgress(if check and not pulling() then Config.Text.TestLever else nil, nil, dt)
	end
	-- The bar of an item being used is in the same place.
	LeverView.showPrompt(near ~= nil and not busy and player:GetAttribute("UseEndsAt") == nil)

	local current = check
	if current and not pressed then
		LeverView.setNeedle((LocalState.now() - current.StartsAt) / current.Seconds)
	end
	bindPress(busy or (current ~= nil and not pressed))
end

function LeverInput.onCheck(new: Config.Check)
	check = new
	pressed = false
	sinceVerdict += 1
	LeverView.showCheck(new)
end

function LeverInput.onVerdict(id: number, verdict: string)
	if not check or check.Id ~= id then
		return
	end
	pressed = true
	LeverView.showVerdict(verdict)
	sinceVerdict += 1
	local mine = sinceVerdict
	task.delay(Config.Ui.Lever.VerdictSeconds, function()
		if sinceVerdict == mine then
			check = nil
			LeverView.hideCheck()
		end
	end)
end

function LeverInput.init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("LeverRequest") :: RemoteEvent

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if input.UserInputType == Enum.UserInputType.Touch then
			if check then
				press()
			elseif near and not touch and LeverView.isOnPrompt(input.Position) then
				touch = input
				keyDown = true
			end
		elseif PULL_KEYS[input.KeyCode] and not gameProcessed then
			keyDown = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if PULL_KEYS[input.KeyCode] or (touch and input == touch) then
			letGo()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(letGo)

	-- The server ended it (a hit, done, too far): E has to be pressed again.
	local function onChanged()
		if not pulling() and not boarding() then
			asked = false
			keyDown = false
			if check and not pressed then
				check = nil -- interrupted: no verdict is coming
				LeverView.hideCheck()
			end
		end
	end
	player:GetAttributeChangedSignal("PullingLever"):Connect(onChanged)
	player:GetAttributeChangedSignal("BoardingHeli"):Connect(onChanged)
end

return LeverInput
