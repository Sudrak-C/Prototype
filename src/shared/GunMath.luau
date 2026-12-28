--!strict
-- The sums of the guns, the same on client and server.

local Config = require(script.Parent.GunConfig)

local GunMath = {}

local GOLDEN = math.pi * (3 - math.sqrt(5))
local PELLET_JITTER = 0.6 -- radians a pellet may be off from there, either way

local byId: { [string]: Config.Gun } = {}
for _, gun in Config.Guns do
	assert(not byId[gun.Id], `GunConfig has two guns with the Id "{gun.Id}"`)
	byId[gun.Id] = gun
end

function GunMath.get(id: any): Config.Gun?
	return if type(id) == "string" then byId[id] else nil
end

-- By id, name or model, however it's typed, or the start of one (/gun).
function GunMath.find(text: string): Config.Gun?
	local wanted = string.lower(text)
	if wanted == "" then
		return nil
	end
	for _, whole in { true, false } do
		for _, gun in Config.Guns do
			for _, name in { gun.Id, gun.Name, gun.Model } do
				local lower = string.lower(name)
				if lower == wanted or (not whole and string.sub(lower, 1, #wanted) == wanted) then
					return gun
				end
			end
		end
	end
	return nil
end

function GunMath.damageAt(gun: Config.Gun, distance: number): number
	local t = math.clamp((distance - gun.DropFrom) / math.max(gun.DropTo - gun.DropFrom, 0.01), 0, 1)
	return gun.Damage * (1 + (gun.MinDamage - 1) * t)
end

-- Seconds between two shots. `rate` is the buff on the fire rate, normally 1.
function GunMath.interval(gun: Config.Gun, rate: number?): number
	return 1 / (gun.FireRate * math.max(rate or 1, 0.1))
end

-- Seconds of a reload from empty; of a gun loaded shell by shell, with this many.
function GunMath.reloadSeconds(gun: Config.Gun, shells: number?): number
	if gun.Reload == "Shell" then
		return Config.ShellStart + (gun.ShellSeconds or 1) * (shells or gun.Mag)
	end
	return gun.ReloadSeconds
end

-- Up in one soft move and back in another, 0 to 1 (Recoil.Smooth).
local function swell(t: number, smooth: { Peak: number, Settle: number }, slower: number): number
	if t <= 0 then
		return 0
	elseif t < smooth.Peak then
		return (1 - math.cos(t / smooth.Peak * math.pi)) / 2
	end
	local gone = (t - smooth.Peak) / math.max(smooth.Settle * slower, 0.001)
	return if gone < 1 then (1 + math.cos(gone * math.pi)) / 2 else 0
end

-- What a shot does to the view, `t` seconds after it, 0 to 1: up and down (which goes
-- below 0 for a moment), and everything else. GunConfig.Punch.
function GunMath.punch(t: number, recoil: Config.Recoil): (number, number)
	local P, slower = Config.Punch, recoil.Slower
	if recoil.Smooth then
		local share = swell(t, recoil.Smooth, slower)
		return share, share
	end
	local back = math.max(P.Back * slower, P.Peak + 0.001)
	if t < 0 then
		return 0, 0
	elseif t < P.Peak then
		local out = math.sin(t / P.Peak * math.pi / 2)
		return out, out
	elseif t < back then
		local left = math.cos((t - P.Peak) / (back - P.Peak) * math.pi / 2)
		return left, left * left
	end
	local u = (t - back) / math.max(P.Settle * slower, 0.001)
	if u >= 1 then
		return 0, 0
	end
	return -P.Dip / math.max(P.Up, 0.01) * math.sin(math.pi * u ^ 0.7), 0
end

-- The same for the gun in the hands: 0 to 1 of GunConfig.Kick.
function GunMath.kick(t: number, recoil: Config.Recoil): number
	local K, slower = Config.Kick, recoil.Slower
	if recoil.Smooth then
		return swell(t, recoil.Smooth, slower)
	end
	if t < 0 then
		return 0
	elseif t < K.Peak then
		return math.sin(t / K.Peak * math.pi / 2)
	end
	local gone = (t - K.Peak) / math.max(K.Seconds * slower - K.Peak, 0.001)
	return if gone < 1 then math.cos(gone * math.pi / 2) ^ 2 else 0
end

-- How much of what the shot before had left is still there, 1 to 0: this one goes on from it.
function GunMath.leftOver(t: number, peak: number, recoil: Config.Recoil): number
	if recoil.Smooth then
		return 1 - (1 - math.cos(math.clamp(t / recoil.Smooth.Peak, 0, 1) * math.pi)) / 2
	end
	return math.clamp(1 - t / peak, 0, 1)
end

-- How far back the camera is and how wide it looks, `share` of the way from `hold` (studs)
-- and `holdFov` into aiming. The narrower view of aiming would make the own body bigger,
-- so the camera goes back by just as much: the body is always as big as with Aim.BackFov.
function GunMath.camera(hold: number, holdFov: number, share: number): (number, number)
	local aim = Config.Camera.Aim
	local back = hold + (aim.Back - hold) * share
	local asWide = holdFov + (aim.BackFov - holdFov) * share
	local fov = holdFov + (aim.Fov - holdFov) * share
	return back * math.tan(math.rad(asWide / 2)) / math.tan(math.rad(fov / 2)), fov
end

-- How far the camera is into aiming, or out of it again, 0 to 1: 80% after `Most`
-- seconds, all of it after `All`.
function GunMath.arrive(t: number, span: { Most: number, All: number }): number
	if t >= span.All then
		return 1
	end
	local most = math.clamp(span.Most / span.All, 0.01, 0.99)
	return 1 - (1 - math.max(t, 0) / span.All) ^ (math.log(0.2) / math.log(1 - most))
end

-- Degrees to each side. `bloom` is what the last shots added.
function GunMath.spread(gun: Config.Gun, state: string, aiming: boolean, moving: boolean, bloom: number): number
	local spread = gun.Spread
	local total = if aiming then spread.Aim else spread.Hip
	if state == "Slide" then
		total += spread.Slide
	elseif moving then
		total += spread.Moving * (if aiming then 0.5 else 1)
	end
	total += math.clamp(bloom, 0, spread.Max)
	return if state == "Crouch" then total * spread.Crouch elseif state == "Crawl" then total * spread.Crawl else total
end

-- The least spread this gun can have. (A crouch may have reached the server a bit late.)
function GunMath.leastSpread(gun: Config.Gun, aiming: boolean, state: string): number
	local low = if state == "Crawl" then math.min(gun.Spread.Crouch, gun.Spread.Crawl) else gun.Spread.Crouch
	return (if aiming then gun.Spread.Aim else gun.Spread.Hip) * math.min(low, 1)
end

-- Where the gun is held, more or less: a wall between here and the muzzle stops a shot.
function GunMath.chest(root: Vector3, state: string): Vector3
	return root + Vector3.new(0, if state == "Crawl" then Config.CrawlHeight else 1, 0)
end

-- Where each pellet of a shot goes. The same seed gives the same directions, so the
-- server doesn't have to be told. Another seed, another pattern.
function GunMath.pellets(gun: Config.Gun, direction: Vector3, spread: number, seed: number): { Vector3 }
	local random = Random.new(seed)
	local frame = CFrame.lookAlong(Vector3.zero, direction)
	local list = table.create(gun.Pellets)
	local start = 0
	for i = 1, gun.Pellets do
		-- Evenly over the circle. Several pellets each get a ring of it, and go around by the
		-- golden angle, give or take: random, but they fill it and never end up in one spot.
		local out = math.sqrt(if gun.Pellets > 1 then (i - random:NextNumber()) / gun.Pellets else random:NextNumber())
		local round = random:NextNumber() * math.pi * 2
		if i == 1 then
			start = round
		else
			round = start + (i - 1) * GOLDEN + (round / math.pi - 1) * PELLET_JITTER
		end
		local offset = math.tan(math.rad(spread)) * out
		list[i] = frame:VectorToWorldSpace(Vector3.new(math.cos(round) * offset, math.sin(round) * offset, -1).Unit)
	end
	return list
end

return GunMath
