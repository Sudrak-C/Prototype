--!strict
-- One showing of the roll screen. Owns its GUI, its animations (all run from
-- one RenderStepped connection) and its script, and removes all of it when
-- the script ends, fails or is stopped.

local RunService = game:GetService("RunService")

type Animation = {
	startedAt: number,
	seconds: number,
	step: (t: number) -> (),
	waiting: thread?,
}

export type Session = {
	gui: ScreenGui,
	-- Calls step every frame with 0..1. Doesn't wait.
	animate: (seconds: number, step: (t: number) -> ()) -> (),
	-- The same, but waits until it's over. Only inside run().
	animateAndWait: (seconds: number, step: (t: number) -> ()) -> (),
	wait: (seconds: number) -> (),
	onStop: (fn: () -> ()) -> (),
	run: (script: () -> ()) -> (),
	stop: () -> (),
}

local Session = {}

function Session.new(gui: ScreenGui): Session
	local alive = true
	local animations: { Animation } = {}
	local cleanups: { () -> () } = {}
	local main: thread? = nil
	local connection: RBXScriptConnection

	local session = { gui = gui } :: Session

	function session.stop()
		if not alive then
			return
		end
		alive = false
		connection:Disconnect()
		table.clear(animations)
		if main and coroutine.status(main) == "suspended" then
			task.cancel(main)
		end
		for _, fn in cleanups do
			fn()
		end
		gui:Destroy()
	end

	local function add(seconds: number, step: (t: number) -> (), waiting: thread?)
		if alive then
			table.insert(animations, { startedAt = os.clock(), seconds = seconds, step = step, waiting = waiting })
		end
	end

	function session.animate(seconds, step)
		add(seconds, step, nil)
	end

	function session.animateAndWait(seconds, step)
		add(seconds, step, coroutine.running())
		coroutine.yield()
	end

	function session.wait(seconds)
		session.animateAndWait(seconds, function() end)
	end

	function session.onStop(fn)
		table.insert(cleanups, fn)
	end

	local function update()
		local now = os.clock()
		local current = animations
		animations = {} -- steps may add new ones
		local over: { thread } = {}
		for _, animation in current do
			local t = if animation.seconds > 0 then math.min((now - animation.startedAt) / animation.seconds, 1) else 1
			animation.step(t)
			if t < 1 then
				table.insert(animations, animation)
			elseif animation.waiting then
				table.insert(over, animation.waiting)
			end
		end
		for _, thread in over do
			if alive then
				task.spawn(thread)
			end
		end
	end

	connection = RunService.RenderStepped:Connect(function()
		local ok, problem = pcall(update)
		if not ok then
			warn(`[RollScreen] {problem}`)
			session.stop()
		end
	end)

	function session.run(script)
		main = task.spawn(function()
			local ok, problem = pcall(script)
			if not ok then
				warn(`[RollScreen] {problem}`)
			end
			session.stop()
		end)
	end

	return session
end

return Session
