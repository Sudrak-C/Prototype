--!strict
-- Tells the server where the camera looks, so it can check the direction sent
-- with a click (server/Combat/AimCheck).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CombatConfig")).AimCheck
local CameraLock = require(script.Parent.CameraLock)

local AimReport = {}

function AimReport.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CameraLook") :: RemoteEvent
	task.spawn(function()
		local sent: Vector3? = nil
		while true do
			task.wait(Config.ReportInterval)
			local look = CameraLock.cameraLook()
			if look and (not sent or math.deg(sent:Angle(look)) >= Config.ReportMinChange) then
				sent = look
				remote:FireServer(look)
			end
		end
	end)
end

return AimReport
