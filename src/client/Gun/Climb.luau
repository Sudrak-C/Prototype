--!strict
-- The steady climb of the aim while a gun fires: the player's real aim goes up, and they
-- pull it down again. Only sums; client/CameraLock turns the camera by what step() says.
--   an automatic gun   Recoil.Rise degrees a second, from the first shot until the last
--   a shotgun          Recoil.Rise degrees for every shot, over RiseSeconds
-- Once they stop, Recoil.Return of it eases back down, never to below where they started.
-- Everything is worked out from the time that has gone by, so the frame rate changes
-- nothing. The numbers all guns share: GunConfig.Climb.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GunConfig = require(Shared:WaitForChild("GunConfig"))
local Config = GunConfig.Climb

type Rise = { at: number, amount: number, done: number }
-- From the first shot until they stop.
type Burst = {
	at: number,
	over: number, -- when it ends, unless another shot comes
	floor: number, -- where the aim was when it began, degrees up
	back: number, -- the share that comes back
	climbed: number,
	rate: number, -- degrees a second...
	ramp: number, -- ...reached after this many seconds
	grown: number, -- seconds at full speed that would have climbed as much
	way: number, -- it drifts to the right or the left first
	drifted: number,
	rises: { Rise },
}
-- What comes back after one. `speed` = how fast it was still climbing.
type Settle = { at: number, speed: number, back: number, floor: number, done: number }

local Climb = {}

local burst: Burst? = nil
local settles: { Settle } = {}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- A shot goes off. `interval` = seconds until the next one can, `share` = x the climb,
-- `speed` = slow motion, `pitch` = where the aim is, degrees up.
function Climb.shot(gun: GunConfig.Gun, interval: number, share: number, speed: number, pitch: number)
	local recoil = gun.Recoil
	if recoil.Rise <= 0 then
		return
	end
	local now = os.clock()
	local automatic = gun.Mode == "Auto"
	local b = burst
		or {
			at = now,
			over = now,
			floor = pitch,
			back = recoil.Return,
			climbed = 0,
			rate = 0,
			ramp = math.max(interval * Config.RampShots, 0.001),
			grown = 0,
			way = if math.random() < 0.5 then -1 else 1,
			drifted = 0,
			rises = {},
		}
	burst = b
	b.over = now + math.max(math.min(interval, Config.Pause) + Config.Grace, Config.RiseSeconds)
	if automatic then
		b.rate = recoil.Rise * share * speed
	else
		table.insert(b.rises, { at = now, amount = recoil.Rise * share, done = 0 })
	end
end

local function climb(b: Burst, now: number): (number, number)
	local up, side = 0, 0
	local age = now - b.at
	if b.rate > 0 then
		-- (The sum of smooth() up to here: the speed grows softly to all of it.)
		local u = math.min(age / b.ramp, 1)
		local grown = b.ramp * (u ^ 3 - u ^ 4 / 2) + math.max(age - b.ramp, 0)
		up = (grown - b.grown) * b.rate
		b.grown = grown
		local drifted = Config.Drift * (1 - math.cos(Config.DriftSpeed * age)) / Config.DriftSpeed
		side = (drifted - b.drifted) * b.rate * b.way
		b.drifted = drifted
	end
	for _, rise in b.rises do
		local done = rise.amount * smooth((now - rise.at) / Config.RiseSeconds)
		up += done - rise.done
		rise.done = done
	end
	b.climbed += up
	return up, side
end

-- How far the aim turns now, since the last frame: degrees up, and to the left. `pitch` =
-- where the player has it.
function Climb.step(pitch: number): (number, number)
	local now = os.clock()
	local up, side = 0, 0
	local b = burst
	if b then
		up, side = climb(b, math.min(now, b.over))
		if now >= b.over then
			burst = nil
			table.insert(settles, {
				at = b.over,
				speed = b.rate * smooth((b.over - b.at) / b.ramp),
				back = b.climbed * b.back,
				floor = b.floor,
				done = 0,
			})
		end
	end
	for i = #settles, 1, -1 do
		local s = settles[i]
		local u = math.min((now - s.at) / Config.ReturnSeconds, 1)
		-- Goes on at the speed it had and turns around softly.
		local done = s.speed * Config.ReturnSeconds * (u - 2 * u ^ 2 + u ^ 3) - s.back * smooth(u)
		local turn = done - s.done
		s.done = done
		if turn < 0 then
			turn = math.max(turn, math.min(s.floor - (pitch + up), 0))
		end
		up += turn
		if u >= 1 then
			table.remove(settles, i)
		end
	end
	return up, side
end

-- Another body, or something else has the camera.
function Climb.reset()
	burst = nil
	table.clear(settles)
end

return Climb
