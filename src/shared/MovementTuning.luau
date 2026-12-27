--!strict
-- Changes the Survivor's movement numbers while the game runs, for the test panel
-- (client/GunLab): GunTuning's little sister. The speeds are the server's, which gets the
-- same values (server/GunLab); the rest is only that client's own screen.
-- SurvivorMovementConfig.luau itself never changes.

local Config = require(script.Parent.SurvivorMovementConfig)
local Live = require(script.Parent.LiveNumbers)

local MovementTuning = {}

local LEANS = Config.Lean.Enabled

MovementTuning.Speeds = Live.of(Config, {
	Live.field("Walk.Speed", "walk speed", 4, 40, 0.5),
	Live.field("Sprint.Speed", "sprint speed", 4, 60, 0.5),
	Live.field("Crouch.Speed", "crouch speed", 1, 30, 0.5),
	Live.field("Crawl.Speed", "crawl speed", 1, 20, 0.5),
})

-- A higher number plays the clip slower: the feet cover more ground with each step.
MovementTuning.Clips = Live.of(Config, {
	Live.field("Playback.WalkAt", "walk clip fits at", 4, 40, 0.1),
	Live.field("Playback.SprintAt", "sprint clip fits at", 4, 60, 0.1),
	Live.field("Playback.CrouchWalkAt", "crouch clip fits at", 1, 30, 0.1),
	Live.field("Playback.CrawlAt", "crawl clip fits at", 1, 20, 0.1),
	Live.field("Playback.ClimbAt", "ladder clip fits at", 1, 40, 0.1),
})

MovementTuning.Lean = Live.of(Config, {
	Live.field("Lean.Tilt.Walk", "tilt, walking", 0, 0.08, 0.001),
	Live.field("Lean.Tilt.Sprint", "tilt, sprinting", 0, 0.08, 0.001),
	Live.field("Lean.Tilt.Crouch", "tilt, crouching", 0, 0.08, 0.001),
	Live.field("Lean.TiltSpeed", "how fast it tilts", 0.5, 20, 0.5),
	Live.field("Lean.StateSpeed", "from one tilt to another", 0.5, 20, 0.5),
	Live.field("Lean.LegTurn", "legs turn", 0, 90, 1),
	Live.field("Lean.TorsoTurn", "torso turns", 0, 90, 1),
	Live.field("Lean.LegShift", "legs move sideways", 0, 1, 0.01),
	Live.field("Lean.Smoothing", "smoothing of the joints", 0.001, 0.5, 0.001),
	Live.field("Lean.Lunge", "sprint lunge", 0, 1.5, 0.01),
	Live.field("Lean.LungeFade", "lunge fades", 0.5, 15, 0.1),
	Live.field("Lean.HeadShare", "head goes along", 0, 1, 0.01),
})

function MovementTuning.leans(): boolean
	return Config.Lean.Enabled
end

function MovementTuning.setLeans(on: boolean)
	Config.Lean.Enabled = on
end

function MovementTuning.reset()
	MovementTuning.Speeds.reset()
	MovementTuning.Clips.reset()
	MovementTuning.Lean.reset()
	Config.Lean.Enabled = LEANS
end

-- Everything that was changed, as text to paste.
function MovementTuning.text(): string
	local lines = {}
	for _, set in { MovementTuning.Speeds, MovementTuning.Clips, MovementTuning.Lean } do
		table.move(set.text(), 1, 100, #lines + 1, lines)
	end
	if Config.Lean.Enabled ~= LEANS then
		table.insert(lines, `  Lean.Enabled = {Config.Lean.Enabled}`)
	end
	return if #lines > 0 then "SurvivorMovementConfig\n" .. table.concat(lines, "\n") else "nothing changed"
end

return MovementTuning
