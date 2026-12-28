--!nocheck
-- The guns' numbers: how much damage is in each, and that the test panel's sliders
-- (shared/GunTuning) change, copy and reset them. `-- list` prints them.
local process = require("@lune/process")
local Game = require("./game")

local test = Game.checks("numbers")
local check = test.check
local list = table.find(process.args, "list") ~= nil

local game = Game.new()
local Config = game.load("shared/GunConfig")
local GunMath = game.load("shared/GunMath")
local Tuning = game.load("shared/GunTuning")

local TOTAL = { Hail = 200 } -- the others 170
for _, gun in Config.Guns do
	local total, perSecond = GunMath.worth(gun)
	local goal = TOTAL[gun.Id] or 170
	check(math.abs(total - goal) <= goal * 0.07, string.format("%s: %.0f damage in it, not about %d", gun.Id, total, goal))
	local seconds = GunMath.killSeconds(gun, Config.Range.Health, 0)
	if list then
		print(string.format("%-8s %.0f damage, %.1f a second, a Hunter in %.1f s", gun.Id, total, perSecond, seconds))
	end

	-- Every slider: there once, starts within its ends, and can be changed.
	local seen = {}
	for _, field in Tuning.Fields do
		check(not seen[field.Key], field.Key .. " is there twice")
		seen[field.Key] = true
		if not field.Only or field.Only(gun) then
			local value = Tuning.get(gun, field.Key)
			check(value >= field.Min and value <= field.Max, string.format("%s: the slider %s doesn't reach %.2f", gun.Id, field.Label, value))
		end
	end
	for _, key in { "Damage", "FireRate", "Mag", "Spare", "Recoil.Punch", "Recoil.Up", "Recoil.Recover", "Recoil.Climb", "Recoil.Slower" } do
		check(seen[key], "no slider for " .. key)
	end
	local mag, up = gun.Mag, gun.Recoil.Up
	check(Tuning.set(gun, "Mag", 12.4) and gun.Mag == 12, gun.Id .. ": half a bullet")
	check(Tuning.set(gun, "Recoil.Up", 1.5) and gun.Recoil.Up == 1.5, gun.Id .. ": the slider changes nothing")
	local text = Tuning.text()
	check((mag == 12 or string.find(text, "Mag = 12", 1, true)) and string.find(text, "Recoil.Up = 1.5", 1, true), gun.Id .. ": COPY VALUES leaves something out: " .. text)
	Tuning.reset(gun)
	check(gun.Mag == mag and gun.Recoil.Up == up, gun.Id .. ": the reset doesn't bring it back")
end

local hail = GunMath.get("Hail")
check(hail.Damage == 2.5 and hail.FireRate == 8.7 and hail.Mag == 40 and hail.Spare == 40, "the Hail isn't 2.5 x 80 at 8.7")
for _, key in { "Hud.Ring.Size", "Punch.Side", "Punch.Roll", "Kick.Back", "Kick.Up", "Kick.Roll" } do
	local old = Tuning.View.get(key)
	check(Tuning.View.set(key, old + 0.1) and string.find(Tuning.text(), key, 1, true), "no slider or no copy of " .. key)
	Tuning.View.set(key, old)
end
test.finish()
