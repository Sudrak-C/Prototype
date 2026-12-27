--!strict
-- The test panel's measuring: frame rate, ping, memory, messages and effects while its
-- section is open, and RUN TEST, which fires with everything on and then with each switch
-- off in turn, to see what costs the most.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LabConfig = require(Shared:WaitForChild("GunLabConfig"))
local Quality = require(Shared:WaitForChild("GunQuality"))
local Gun = require(script.Parent.Parent.Gun)
local DamageNumbers = require(script.Parent.Parent.HitFeedback.DamageNumbers)
local Effects = require(script.Parent.Parent.Gun.Effects)
local LooseGuns = require(script.Parent.LooseGuns)
local Monsters = require(script.Parent.Monsters)

export type Row = { name: string, fps: number, low: number, ms: number, gain: number, saved: number }

local LagCheck = {}

local WINDOW = 5 -- seconds for the lowest frame rate

-- The switches, in the panel's order.
LagCheck.Switches = {
	{ "Tracers", "tracers" },
	{ "Flash", "muzzle flash" },
	{ "Light", "flash light" },
	{ "Casings", "casings" },
	{ "Smoke", "smoke" },
	{ "Impacts", "impacts" },
	{ "Sounds", "sounds" },
	{ "DamageNumbers", "damage numbers" },
	{ "Poses", "gun poses" },
	{ "Camera", "camera effects" },
	{ "Hud", "HUD updates" },
	{ "Others", "others' effects" },
}

local frames: { { at: number, dt: number } } = {}
local counting: { RBXScriptConnection } = {}
local received = 0
local lastReceived, lastSent, lastAt = 0, 0, 0
local testing = 0

function LagCheck.start()
	if #counting > 0 then
		return
	end
	table.clear(frames)
	received, lastReceived, lastSent, lastAt = 0, 0, Gun.sent, os.clock()
	table.insert(counting, RunService.RenderStepped:Connect(function(dt)
		table.insert(frames, { at = os.clock(), dt = dt })
	end))
	for _, remote in ReplicatedStorage:WaitForChild("Remotes"):GetChildren() do
		if remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent") then
			table.insert(counting, (remote :: RemoteEvent).OnClientEvent:Connect(function()
				received += 1
			end))
		end
	end
end

function LagCheck.stop()
	for _, connection in counting do
		connection:Disconnect()
	end
	table.clear(counting)
	table.clear(frames)
end

local function number(read: () -> number): number?
	local ok, value = pcall(read)
	return if ok and type(value) == "number" then value else nil
end

local function whole(value: number?): string
	return if value then string.format("%d", value) else "?"
end

-- The numbers as text, since the last time.
function LagCheck.text(): string
	local now = os.clock()
	while frames[1] and now - frames[1].at > WINDOW do
		table.remove(frames, 1)
	end
	local count, sum, slowest = 0, 0, 0
	for i = #frames, 1, -1 do
		local frame = frames[i]
		slowest = math.max(slowest, frame.dt)
		if now - frame.at <= 0.5 then
			count += 1
			sum += frame.dt
		end
	end
	local average = if count > 0 then sum / count else 0
	local since = math.max(now - lastAt, 0.01)
	local into, out = (received - lastReceived) / since, (Gun.sent - lastSent) / since
	lastReceived, lastSent, lastAt = received, Gun.sent, now

	local effects = Effects.count()
	local triangles = number(function()
		return (Stats :: any).SceneTriangleCount
	end)
	local calls = number(function()
		return (Stats :: any).SceneDrawcallCount
	end)
	return table.concat({
		`FPS {whole(if average > 0 then 1 / average else nil)}   lowest in {WINDOW} s {whole(
			if slowest > 0 then 1 / slowest else nil
		)}`,
		string.format("frame %.1f ms   ping %d ms", average * 1000, Players.LocalPlayer:GetNetworkPing() * 1000),
		`memory {whole(number(function()
			return Stats:GetTotalMemoryUsageMb()
		end))} MB`,
		string.format("messages/s: %d in, %d from the gun", into, out),
		`effects: {effects.tracers} tracers, {effects.casings} casings, {effects.impacts} impacts, {effects.lights} lights, {effects.sounds} sounds, {DamageNumbers.count()} numbers`,
		`drawn: {whole(triangles)} triangles, {whole(calls)} draw calls`,
	}, "\n")
end

type Sample = { fps: number, low: number, ms: number }

-- Fires for a while and measures. nil if it was stopped.
local function sample(run: number): Sample?
	task.wait(LabConfig.Test.Settle)
	local times: { number } = {}
	local work, looks = 0, 0
	local connection = RunService.RenderStepped:Connect(function(dt)
		table.insert(times, dt)
		local cpu = number(function()
			return (Stats :: any).RenderCPUFrameTime
		end) or 0
		local gpu = number(function()
			return (Stats :: any).RenderGPUFrameTime
		end) or 0
		work += math.max(cpu, gpu)
		looks += 1
	end)
	local deadline = os.clock() + LabConfig.Test.Seconds
	while os.clock() < deadline and testing == run do
		task.wait(0.1)
	end
	connection:Disconnect()
	if testing ~= run or #times == 0 then
		return nil
	end
	local sum = 0
	for _, dt in times do
		sum += dt
	end
	table.sort(times)
	-- The slowest one in a hundred, so one hiccup doesn't decide it.
	local slow = times[math.max(math.ceil(#times * 0.99), 1)]
	return { fps = #times / sum, low = 1 / slow, ms = work / math.max(looks, 1) }
end

function LagCheck.isTesting(): boolean
	return testing > 0 and Gun.force.fire
end

function LagCheck.stopTest()
	testing = -math.abs(testing)
end

-- Every switch in turn. `say` gets the progress. Needs a gun in the hands with endless
-- ammo; the panel sees to that. nil if it was stopped.
function LagCheck.run(say: (text: string) -> ()): { Row }?
	testing = math.abs(testing) + 1
	local run = testing
	local wasFiring = Gun.force.fire
	Gun.force.fire = true

	local list: { { name: string, off: () -> (), back: () -> () } } = {}
	for _, switch in LagCheck.Switches do
		local key = switch[1]
		if Quality.On[key] then
			table.insert(list, {
				name = switch[2],
				off = function()
					Quality.On[key] = false
				end,
				back = function()
					Quality.On[key] = true
				end,
			})
		end
	end
	if Monsters.hitboxesShown() then
		table.insert(list, {
			name = "hitbox view",
			off = function()
				Monsters.showHitboxes(false)
			end,
			back = function()
				Monsters.showHitboxes(true)
			end,
		})
	end
	if not LooseGuns.isHidden() then
		table.insert(list, {
			name = "loose guns",
			off = function()
				LooseGuns.hide(true)
			end,
			back = function()
				LooseGuns.hide(false)
			end,
		})
	end

	local total = #list + 2
	local rows: { Row } = {}
	local function finish()
		Gun.force.fire = wasFiring
	end
	say(`1 of {total}: everything on`)
	local first = sample(run)
	if not first then
		finish()
		return nil
	end
	for i, switch in list do
		say(`{i + 1} of {total}: without {switch.name}`)
		switch.off()
		local got = sample(run)
		switch.back()
		if not got then
			finish()
			return nil
		end
		table.insert(rows, { name = switch.name, fps = got.fps, low = got.low, ms = got.ms, gain = 0, saved = 0 })
	end
	-- Once more, since a game slows down or speeds up by itself meanwhile.
	say(`{total} of {total}: everything on again`)
	local last = sample(run)
	finish()
	if not last then
		return nil
	end
	local base: Row = {
		name = "everything on",
		fps = (first.fps + last.fps) / 2,
		low = (first.low + last.low) / 2,
		ms = (first.ms + last.ms) / 2,
		gain = 0,
		saved = 0,
	}
	for _, row in rows do
		row.gain = row.fps - base.fps
		row.saved = base.ms - row.ms
	end
	table.sort(rows, function(a, b)
		if math.abs(a.gain - b.gain) > 0.5 then
			return a.gain > b.gain
		end
		return a.saved > b.saved
	end)
	table.insert(rows, 1, base)
	return rows
end

function LagCheck.table(rows: { Row }): string
	local lines = { string.format("%-16s %5s %5s %6s %6s", "without", "FPS", "+FPS", "lowest", "ms") }
	for i, row in rows do
		table.insert(
			lines,
			string.format(
				"%-16s %5.0f %5s %6.0f %6.2f",
				row.name,
				row.fps,
				if i == 1 then "" else string.format("%+.1f", row.gain),
				row.low,
				row.ms
			)
		)
	end
	return table.concat(lines, "\n")
end

return LagCheck
