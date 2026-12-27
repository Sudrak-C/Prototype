--!strict
-- Packs what's sent often into as few bytes as possible. Places are sent as steps from
-- one point, two bytes per axis.
--   shots     the shots of one gun, for everyone but the shooter
--   shape     where the server checks a body, for the test panel (server/GunLab)

export type Shot = {
	after: number, -- seconds after the first one in the packet
	ends: { Vector3 },
	onBody: { boolean },
}
-- A thick line from a to b, or a box if it has a frame.
export type Solid = {
	kind: string, -- "Torso", "Limb" or "Head"
	a: Vector3,
	b: Vector3,
	radius: number,
	frame: CFrame?,
	size: Vector3?,
}

local GunPacket = {}

local STEP = 1 / 50 -- studs; reaches 655 studs away
local KINDS = { "Torso", "Limb", "Head" }
local LINE, BOX = 14, 26 -- bytes
GunPacket.MAX_BYTES = 850 -- an unreliable event drops anything over about 1000

local function writeOffset(data: buffer, at: number, offset: Vector3, step: number)
	for i, value in { offset.X, offset.Y, offset.Z } do
		buffer.writei16(data, at + (i - 1) * 2, math.clamp(math.round(value / step), -32767, 32767))
	end
end

local function readOffset(data: buffer, at: number, step: number): Vector3
	return Vector3.new(buffer.readi16(data, at), buffer.readi16(data, at + 2), buffer.readi16(data, at + 4)) * step
end

local function writePoint(data: buffer, at: number, point: Vector3)
	buffer.writef32(data, at, point.X)
	buffer.writef32(data, at + 4, point.Y)
	buffer.writef32(data, at + 8, point.Z)
end

local function readPoint(data: buffer, at: number): Vector3
	return Vector3.new(buffer.readf32(data, at), buffer.readf32(data, at + 4), buffer.readf32(data, at + 8))
end

-- `gun` is its place in GunConfig.Guns; `most` = ends to send per shot at most.
function GunPacket.shots(gun: number, from: Vector3, shots: { Shot }, most: number): buffer
	local size = 14
	for _, shot in shots do
		size += 4 + math.min(#shot.ends, most) * 6
	end
	local data = buffer.create(size)
	buffer.writeu8(data, 0, gun)
	buffer.writeu8(data, 1, #shots)
	writePoint(data, 2, from)
	local at = 14
	for _, shot in shots do
		local count = math.min(#shot.ends, most)
		local bodies = 0
		for i = 1, count do
			writeOffset(data, at + 4 + (i - 1) * 6, shot.ends[i] - from, STEP)
			if shot.onBody[i] then
				bodies += 2 ^ (i - 1)
			end
		end
		buffer.writeu8(data, at, math.clamp(math.round(shot.after * 100), 0, 255))
		buffer.writeu8(data, at + 1, count)
		buffer.writeu16(data, at + 2, bodies)
		at += 4 + count * 6
	end
	return data
end

-- The gun, where the shooter stood, and the shots.
function GunPacket.readShots(data: buffer): (number, Vector3, { Shot })
	local from = readPoint(data, 2)
	local shots: { Shot } = {}
	local at = 14
	for _ = 1, buffer.readu8(data, 1) do
		local count, bodies = buffer.readu8(data, at + 1), buffer.readu16(data, at + 2)
		local shot: Shot = { after = buffer.readu8(data, at) / 100, ends = {}, onBody = {} }
		for i = 1, count do
			shot.ends[i] = from + readOffset(data, at + 4 + (i - 1) * 6, STEP)
			shot.onBody[i] = bit32.btest(bodies, 2 ^ (i - 1))
		end
		table.insert(shots, shot)
		at += 4 + count * 6
	end
	return buffer.readu8(data, 0), from, shots
end

-- A body as one or more packets. `body` is a number of your own.
function GunPacket.shape(body: number, center: Vector3, solids: { Solid }): { buffer }
	local packets = {}
	local first = 1
	while first <= #solids do
		local last, size = first - 1, 16
		while solids[last + 1] do
			local more = if solids[last + 1].frame then BOX else LINE
			if size + more > GunPacket.MAX_BYTES then
				break
			end
			size += more
			last += 1
		end
		local data = buffer.create(size)
		buffer.writeu8(data, 0, body)
		buffer.writeu8(data, 1, first)
		buffer.writeu8(data, 2, last - first + 1)
		buffer.writeu8(data, 3, #solids)
		writePoint(data, 4, center)
		local at = 16
		for i = first, last do
			local solid = solids[i]
			local frame, box = solid.frame, solid.size
			local kind = table.find(KINDS, solid.kind) or 2
			if frame and box then
				buffer.writeu8(data, at, kind + 10)
				writeOffset(data, at + 2, frame.Position - center, STEP)
				writeOffset(data, at + 8, frame.XVector, 1 / 32767)
				writeOffset(data, at + 14, frame.YVector, 1 / 32767)
				writeOffset(data, at + 20, box, STEP)
				at += BOX
			else
				buffer.writeu8(data, at, kind)
				buffer.writeu8(data, at + 1, math.clamp(math.round(solid.radius / STEP), 0, 255))
				writeOffset(data, at + 2, solid.a - center, STEP)
				writeOffset(data, at + 8, solid.b - center, STEP)
				at += LINE
			end
		end
		table.insert(packets, data)
		first = last + 1
	end
	return packets
end

-- The body, how many solids it has in all, and the ones in this packet by number.
function GunPacket.readShape(data: buffer): (number, number, { [number]: Solid })
	local center = readPoint(data, 4)
	local first = buffer.readu8(data, 1)
	local solids: { [number]: Solid } = {}
	local at = 16
	for i = first, first + buffer.readu8(data, 2) - 1 do
		local kind = buffer.readu8(data, at)
		if kind > 10 then
			local middle = center + readOffset(data, at + 2, STEP)
			solids[i] = {
				kind = KINDS[kind - 10],
				a = middle,
				b = middle,
				radius = 0,
				frame = CFrame.fromMatrix(
					middle,
					readOffset(data, at + 8, 1 / 32767).Unit,
					readOffset(data, at + 14, 1 / 32767).Unit
				),
				size = readOffset(data, at + 20, STEP),
			}
			at += BOX
		else
			solids[i] = {
				kind = KINDS[kind],
				a = center + readOffset(data, at + 2, STEP),
				b = center + readOffset(data, at + 8, STEP),
				radius = buffer.readu8(data, at + 1) * STEP,
			}
			at += LINE
		end
	end
	return buffer.readu8(data, 0), buffer.readu8(data, 3), solids
end

return GunPacket
