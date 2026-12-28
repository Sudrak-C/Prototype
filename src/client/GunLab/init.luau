--!strict
-- The developers' test panel for the guns: F8 or /gunpanel. The server decides who may
-- open it and checks every request again (server/GunLab). While it's closed there's only
-- one key to listen for; the panel itself (Panel) is made when it opens, and closing it
-- takes away everything it made. The gun works while it's open: clicks beside the panel fire
-- and aim. F6 holds the mouse in the centre, to look around as in the game, and lets go again.
--   Panel        the sections and buttons, made of Ui
--   LagCheck     measuring, and RUN TEST
--   FreeCamera   flying, and turning around something
--   MatchView    holds you and the camera in one moment, to put next to a picture
--   Display      the guns on stands and the dummies holding them
--   MoveDummy    one dummy for the movement clips and the lean
--   Props        what those two are made of
--   Monsters     hitboxes and hit marks of the monster line-up

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GunLabConfig"))
local CameraLock = require(script.Parent.CameraLock)
local FreeCamera = require(script.FreeCamera)
local Panel = require(script.Panel)

local GunLab = {}

local request: RemoteFunction
local busy = false
local mouseFree = false
local listening: { RBXScriptConnection } = {}

local function ask(action: string, ...: any): (boolean, any)
	local ok, done, answer = pcall(request.InvokeServer, request, action, ...)
	if not ok then
		return false, "the server didn't answer"
	end
	return done == true, answer
end

local function setMouse(free: boolean)
	mouseFree = free
	CameraLock.setMouseFree(free)
end

local function close()
	if not Panel.isOpen() then
		return
	end
	for _, connection in listening do
		connection:Disconnect()
	end
	table.clear(listening)
	Panel.close()
	setMouse(false)
	task.spawn(ask, "Close")
end

local function open()
	-- Nobody else ever gets past this.
	busy = true
	local allowed = ask("Open")
	busy = false
	if not allowed then
		return
	end
	Panel.open(ask, close)
	setMouse(true)
	table.insert(listening, UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Config.Keys.Mouse then
			local typing = UserInputService:GetFocusedTextBox()
			if typing then
				typing:ReleaseFocus() -- (COPY VALUES leaves its text selected, and the gun waits for that)
			end
			setMouse(not mouseFree)
		elseif input.KeyCode == Enum.KeyCode.Escape and FreeCamera.isFocused() then
			FreeCamera.stop()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not processed and mouseFree then
			Panel.click(UserInputService:GetMouseLocation())
		end
	end))
	table.insert(listening, GuiService.MenuOpened:Connect(function()
		if FreeCamera.isFocused() then
			FreeCamera.stop()
		end
	end))
end

local function toggle()
	if Panel.isOpen() then
		close()
	elseif not busy then
		open()
	end
end

function GunLab.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	request = remotes:WaitForChild("GunLab") :: RemoteFunction
	local event = remotes:WaitForChild("GunLabEvent") :: RemoteEvent
	event.OnClientEvent:Connect(function(kind: any, ...: any)
		if kind == "Toggle" then
			toggle()
		elseif kind == "Monsters" then
			Panel.onMonsters(...)
		elseif kind == "Hits" then
			Panel.onHits(...)
		end
	end)
	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Config.Keys.Panel then
			toggle()
		end
	end)
end

return GunLab
