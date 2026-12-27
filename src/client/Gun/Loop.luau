--!strict
-- The one update loop of all guns, and of the Survivors' lean (client/Lean). Each part
-- asks for its turn while it has something to do and gives it back afterwards; with
-- nobody asking, nothing runs.
--   Render   once a frame, after the camera (our own gun, the effects)
--   Pose     once a frame, after the animations (the lean, the arms, everyone's guns)

local RunService = game:GetService("RunService")

type Turn = { name: string, run: (dt: number) -> (), first: boolean }
type Stage = "Render" | "Pose"

local Loop = {
	frame = 0, -- another number for every Pose stage
}

local NAME = "Gun"
local turns: { [string]: { Turn } } = { Render = {}, Pose = {} }
local posing: RBXScriptConnection? = nil

local function runAll(list: { Turn }, dt: number)
	-- Backwards: a turn may give itself back while it runs.
	for i = #list, 1, -1 do
		local turn = list[i]
		if turn then
			turn.run(dt)
		end
	end
end

local function start(stage: Stage)
	if stage == "Render" then
		RunService:BindToRenderStep(NAME, Enum.RenderPriority.Camera.Value + 3, function(dt)
			runAll(turns.Render, dt)
		end)
	else
		posing = RunService.PreSimulation:Connect(function(dt)
			Loop.frame += 1
			runAll(turns.Pose, dt)
		end)
	end
end

local function stop(stage: Stage)
	if stage == "Render" then
		RunService:UnbindFromRenderStep(NAME)
	elseif posing then
		posing:Disconnect()
		posing = nil
	end
end

-- Runs `run` every frame from now on. Asking twice is the same as asking once. `first`:
-- before all the others.
function Loop.add(stage: Stage, name: string, run: (dt: number) -> (), first: boolean?)
	local list = turns[stage]
	for _, turn in list do
		if turn.name == name then
			return
		end
	end
	local place = #list + 1
	while not first and place > 1 and list[place - 1].first do
		place -= 1
	end
	table.insert(list, place, { name = name, run = run, first = first == true })
	if #list == 1 then
		start(stage)
	end
end

function Loop.remove(stage: Stage, name: string)
	local list = turns[stage]
	for i, turn in list do
		if turn.name == name then
			table.remove(list, i)
			if #list == 0 then
				stop(stage)
			end
			return
		end
	end
end

-- How many parts are running now, for the test panel.
function Loop.count(): number
	return #turns.Render + #turns.Pose
end

return Loop
