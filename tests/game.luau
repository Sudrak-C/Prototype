--!nocheck
-- The bit of Roblox the tests need, for Lune: runs the real modules out of src/ without
-- Studio. `Game.new()` gives a fresh one; `load("shared/GunConfig")` what a module returns.
-- What a test needs beyond that (services, the camera, bodies) it puts into `services`.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Game = {}

local SRC = "src/"
local TYPES = { "CFrame", "Vector3", "Vector2", "Color3", "UDim2", "UDim", "Rect", "NumberRange", "NumberSequence", "ColorSequence", "NumberSequenceKeypoint", "ColorSequenceKeypoint", "Enum" }

-- Lune's own look the wrong way for some directions.
local function lookAlong(from, way, up)
	local back = -way.Unit
	local right = (up or roblox.Vector3.yAxis):Cross(back)
	right = if right.Magnitude < 1e-6 then roblox.Vector3.xAxis else right.Unit
	return roblox.CFrame.fromMatrix(from, right, back:Cross(right), back)
end

Game.CFrame = setmetatable({
	lookAlong = lookAlong,
	lookAt = function(from, to, up)
		return lookAlong(from, to - from, up)
	end,
}, { __index = roblox.CFrame })

-- A file or folder of src/, seen as an instance.
local function node(path)
	local above = string.match(path, "^(.*)/[^/]+$")
	local self = { path = path, Parent = if above then node(above) else nil, Name = string.match(path, "[^/]+$") }
	function self:WaitForChild(name)
		return node(path .. "/" .. name)
	end
	function self:FindFirstChild(name)
		local child = path .. "/" .. name
		return if fs.isFile(SRC .. child .. ".luau") or fs.isDir(SRC .. child) then node(child) else nil
	end
	return setmetatable(self, {
		__index = function(_, name)
			return self:WaitForChild(name)
		end,
	})
end

function Game.new()
	local self = { services = {}, globals = {}, replaced = {} }
	local loaded = {}
	self.services.ReplicatedStorage = {
		WaitForChild = function(_, name)
			return if name == "Shared" then node("shared") else assert(self.services.ReplicatedStorage[name], name)
		end,
		FindFirstChild = function(_, name)
			return self.services.ReplicatedStorage[name]
		end,
	}

	function self.load(path)
		if self.replaced[path] ~= nil then
			return self.replaced[path]
		elseif loaded[path] then
			return loaded[path].value
		end
		local file = SRC .. path .. ".luau"
		if not fs.isFile(file) then
			file = SRC .. path .. "/init.luau"
		end
		local env = {
			game = {
				GetService = function(_, name)
					return assert(self.services[name], "the test has no " .. name)
				end,
			},
			script = node(path),
			require = function(of)
				return self.load(of.path)
			end,
		}
		for _, name in TYPES do
			env[name] = roblox[name]
		end
		env.CFrame = Game.CFrame
		for name, value in self.globals do
			env[name] = value
		end
		local run = luau.load(fs.readFile(file), { debugName = path, environment = env, injectGlobals = true })
		loaded[path] = { value = run() }
		return loaded[path].value
	end
	return self
end

-- Checks of one test file. finish() says how many there were and ends with an error code
-- if one was wrong.
function Game.checks(name)
	local count, wrong = 0, {}
	local self = {}
	function self.check(ok, what)
		count += 1
		if not ok then
			table.insert(wrong, what)
		end
		return ok
	end
	function self.finish()
		for i, what in wrong do
			if i <= 25 then
				print("  WRONG  " .. what)
			end
		end
		print(string.format("%s: %d checks, %d wrong", name, count, #wrong))
		process.exit(if #wrong > 0 then 1 else 0)
	end
	return self
end

return Game
