--!strict
-- Match-level tuning: timer and sprinting.

local MatchConfig = {
	Timer = {
		StartSeconds = 6 * 60, -- countdown starts at 06:00
	},

	-- Defaults for every character. A character file can override any of
	-- these with its own `Sprint = { ... }` table (see CHARACTERS.md).
	Sprint = {
		MaxStamina = 100,
		DrainPerSecond = 20, -- while sprinting and moving
		RegenPerSecond = 15,
		RegenDelay = 1.0, -- seconds after the last drain before regen starts
		RefillMinimum = 30, -- after running out, can't sprint until stamina is back to this
		SpeedMultiplier = 1.5, -- WalkSpeed multiplier; stacks with buffs like Frenzy
	},

	Commands = {
		Timer = "/timer", -- /timer start | /timer reset | /timer <seconds left>
		InfiniteStamina = "/staminainf", -- for yourself; again turns it off
		FakeCards = "/fakecards",
		Edges = "/edges", -- /edges [blocky|smooth]; no argument toggles
	},
}

return MatchConfig
