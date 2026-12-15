--!strict
-- Makes sure a click or key press isn't lost because it came slightly early:
-- it's tried right away, then every frame for a short while. With /hitboxes
-- on, one that never worked prints why.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local InputBuffer = {}

function InputBuffer.logIgnored(name: string, reason: string)
	if ReplicatedStorage:GetAttribute("HitboxDebug") == true then
		print(`[{name}] input ignored: {reason}`)
	end
end

-- Returns a function to call with each input's action. The action returns why
-- it couldn't happen, or nil once it has. A newer input replaces an older one.
function InputBuffer.new(name: string, seconds: number): (action: () -> string?) -> ()
	local waiting: (() -> string?)? = nil
	local since = 0

	RunService.Heartbeat:Connect(function()
		local action = waiting
		if not action then
			return
		end
		local reason = action()
		if not reason then
			waiting = nil
		elseif os.clock() - since >= seconds then
			waiting = nil
			InputBuffer.logIgnored(name, reason)
		end
	end)

	return function(action)
		since = os.clock()
		waiting = if action() then action else nil
	end
end

return InputBuffer
