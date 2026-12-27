--!strict
-- The sums of the guns, the same on client and server.

local Config = require(script.Parent.GunConfig)

local GunMath = {}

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

-- The least spread this gun can have.
function GunMath.leastSpread(gun: Config.Gun, aiming: boolean): number
	return (if aiming then gun.Spread.Aim else gun.Spread.Hip) * math.min(gun.Spread.Crouch, gun.Spread.Crawl, 1)
end

-- Where the gun is held, more or less: a wall between here and the muzzle stops a shot.
function GunMath.chest(root: Vector3, state: string): Vector3
	return root + Vector3.new(0, if state == "Crawl" then Config.CrawlHeight else 1, 0)
end

-- Where each pellet of a shot goes. The same seed gives the same directions, so the
-- server doesn't have to be told.
function GunMath.pellets(gun: Config.Gun, direction: Vector3, spread: number, seed: number): { Vector3 }
	local random = Random.new(seed)
	local frame = CFrame.lookAlong(Vector3.zero, direction)
	local list = table.create(gun.Pellets)
	for i = 1, gun.Pellets do
		-- Evenly over the circle; several pellets each get their own slice of it.
		local out = math.sqrt(if gun.Pellets > 1 then (i - random:NextNumber()) / gun.Pellets else random:NextNumber())
		local round = random:NextNumber() * math.pi * 2
		local offset = math.tan(math.rad(spread)) * out
		list[i] = frame:VectorToWorldSpace(Vector3.new(math.cos(round) * offset, math.sin(round) * offset, -1).Unit)
	end
	return list
end

return GunMath
