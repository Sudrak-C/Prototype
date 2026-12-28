--!strict
-- The test panel's sections and buttons. Made when the panel opens, gone when it closes;
-- a section's content is only made once it's unfolded. While it's open one slow loop
-- refreshes what's on it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GunConfig = require(Shared:WaitForChild("GunConfig"))
local GunMath = require(Shared:WaitForChild("GunMath"))
local GunTuning = require(Shared:WaitForChild("GunTuning"))
local MovementTuning = require(Shared:WaitForChild("MovementTuning"))
local LabConfig = require(Shared:WaitForChild("GunLabConfig"))
local Live = require(Shared:WaitForChild("LiveNumbers"))
local Quality = require(Shared:WaitForChild("GunQuality"))
local Gun = require(script.Parent.Parent.Gun)
local LocalState = require(script.Parent.Parent.LocalState)
local PlayerCamera = require(script.Parent.Parent.PlayerCamera)
local SoundPool = require(script.Parent.Parent.SoundPool)
local Display = require(script.Parent.Display)
local FreeCamera = require(script.Parent.FreeCamera)
local LagCheck = require(script.Parent.LagCheck)
local MatchView = require(script.Parent.MatchView)
local Monsters = require(script.Parent.Monsters)
local MoveDummy = require(script.Parent.MoveDummy)
local Ui = require(script.Parent.Ui)

local Panel = {}

type Ask = (action: string, ...any) -> (boolean, any)

local TICK = 0.25 -- seconds
local SEND_SECONDS = 0.1 -- slider values to the server, at most this often

local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local ask: Ask
local close: () -> ()

local slot = 1
local dev = { infinite = false, noReload = false, slow = 1 }
local tuned = GunConfig.Guns[1]
local tunedText: TextLabel? = nil
local worthText: TextLabel? = nil
local sliders: { { slider: Ui.Slider, gun: GunConfig.Gun, key: string } } = {}
local refill: (() -> ())? = nil -- makes the sliders for the gun that's out
local note: TextLabel
local lagText: TextLabel? = nil
local lagSection: Ui.Section? = nil
local soundRows: { { id: string, status: TextLabel } } = {}
local statsText: TextLabel? = nil
local monsterText: TextLabel? = nil
local markOnly: ((value: any) -> ())? = nil
local monsterNames: Frame? = nil
local monstersOn: Ui.Toggle? = nil
local waitingToSend: { [string]: { any } } = {}
local sending = false
local flying: Ui.Toggle? = nil

local function say(text: string)
	if gui then
		note.Text = text
	end
end

local function try(action: string, ...: any): (boolean, any)
	local ok, answer = ask(action, ...)
	if not ok and type(answer) == "string" then
		say(answer)
	end
	return ok, answer
end

-- What the sliders make of this gun.
local function showWorth(gun: GunConfig.Gun)
	if not worthText then
		return
	end
	local total, perSecond = GunMath.worth(gun)
	local health = GunConfig.Range.Health
	local seconds = GunMath.killSeconds(gun, health, 0)
	local short = if total < health - 1e-6 then ", but it hasn't enough bullets for one" else ""
	worthText.Text = table.concat({
		string.format("total damage: %.0f", total),
		string.format("damage per second: %.1f", perSecond),
		string.format("seconds to kill a Hunter: %.1f (every shot in the body, with reloads%s)", seconds, short),
	}, "\n")
end

-- The gun in the hands, or the one that was last picked.
local function gunNow(): GunConfig.Gun
	local held = LocalState.heldWeapon
	return (held and GunMath.get(player:GetAttribute("Gun" .. held))) or tuned
end

local function sendDev()
	GunTuning.slow = dev.slow
	Gun.keepsAmmo = dev.noReload
	try("Dev", dev.infinite, dev.noReload, dev.slow)
end

-- The newest value of each slider (`what`), a few times a second.
local function send(what: string, action: string, ...: any)
	waitingToSend[what] = table.pack(action, ...) :: any
	if sending then
		return
	end
	sending = true
	task.delay(SEND_SECONDS, function()
		sending = false
		local all = waitingToSend
		waitingToSend = {}
		for _, change in all do
			task.spawn(function()
				ask(table.unpack(change :: any))
			end)
		end
	end)
end

local function takeGun(gun: GunConfig.Gun)
	say(`{gun.Name} ...`)
	local ok = try("Gun", gun.Id, slot)
	if ok then
		tuned = gun
		say(`{gun.Name} in slot {slot}`)
	end
end

local function fillGuns(body: Frame)
	Ui.choice(body, 2, { { 1, "slot 1" }, { 2, "slot 2" } }, slot, function(value)
		slot = value
	end)
	local grid = Ui.grid(body, 2)
	for _, gun in GunConfig.Guns do
		Ui.button(grid, gun.Name, function()
			takeGun(gun)
		end)
	end
end

local function speedNames(): { { any } }
	local list = {}
	for _, speed in LabConfig.Speeds do
		table.insert(list, { speed, `{speed * 100}%` })
	end
	return list
end

local slowMarks: { (value: any) -> () } = {}
-- The same slow motion from two places in the panel.
local function addSpeed(body: Frame)
	Ui.text(body, "speed of the gun animations", true)
	table.insert(slowMarks, Ui.choice(body, 3, speedNames(), dev.slow, function(value)
		dev.slow = value
		for _, mark in slowMarks do
			mark(value)
		end
		sendDev()
	end))
end

local function fillQuick(body: Frame)
	local grid = Ui.grid(body, 2)
	Ui.button(grid, "refill ammo", function()
		if not try("Refill") then
			say("take a gun first")
		end
	end)
	Ui.toggle(grid, "infinite ammo", dev.infinite, function(on)
		dev.infinite = on
		sendDev()
	end)
	Ui.toggle(grid, "no reload", dev.noReload, function(on)
		dev.noReload = on
		sendDev()
	end)
	addSpeed(body)
	Ui.text(body, "loop, on yourself", true)
	local loops = Ui.grid(body, 2)
	for _, entry in { { "fire", "keep firing" }, { "reload", "keep reloading" }, { "aim", "hold aim" }, { "sprint", "sprint pose" }, { "jump", "sprint jump" } } do
		Ui.toggle(loops, entry[2], (Gun.force :: any)[entry[1]], function(on)
			(Gun.force :: any)[entry[1]] = on
		end)
	end
	local camera = Ui.grid(body, 1)
	flying = Ui.toggle(camera, "FREE CAMERA", FreeCamera.isOn(), function(on)
		if on then
			FreeCamera.fly()
			say("W A S D, E up, Q down, Shift fast, right mouse button to look")
		else
			FreeCamera.stop()
		end
	end)
end

local function fillLag(body: Frame)
	lagText = Ui.text(body, "")
	Ui.text(body, "white = on", true)
	local grid = Ui.grid(body, 2)
	for _, switch in LagCheck.Switches do
		Ui.toggle(grid, switch[2], Quality.On[switch[1]], function(on)
			Quality.On[switch[1]] = on
		end)
	end

	local results = "no test yet"
	local box: TextBox
	local run: TextButton
	run = Ui.button(body, "RUN TEST", function()
		if LagCheck.isTesting() then
			LagCheck.stopTest()
			return
		end
		task.spawn(function()
			local window = gui
			local before = table.clone(dev)
			if not player.Character or not LocalState.heldWeapon then
				takeGun(gunNow())
				task.wait(1)
			end
			if gui ~= window or not LocalState.heldWeapon then
				return
			end
			dev.infinite, dev.noReload = true, true
			sendDev()
			run.Text = "STOP TEST"
			local rows = LagCheck.run(say)
			if gui ~= window then
				return
			end
			run.Text = "RUN TEST"
			dev.infinite, dev.noReload = before.infinite, before.noReload
			sendDev()
			if rows then
				results = LagCheck.table(rows)
				say(if rows[1].fps > 57 and rows[1].fps < 63
					then "done. 60 may be your screen's limit: then look at the ms"
					else "done")
				Ui.showCopy(box, results)
			else
				say("test stopped")
			end
		end)
	end)
	Ui.button(body, "COPY RESULTS", function()
		Ui.showCopy(box, `{LagCheck.text()}\n\n{results}`)
		say("selected: press Ctrl+C")
	end)
	box = Ui.copyBox(body)
end

local function fillTuning(body: Frame)
	tunedText = Ui.text(body, "")
	local top = Ui.grid(body, 2)
	local box: TextBox
	Ui.button(top, "RESET THIS GUN", function()
		local gun = gunNow()
		GunTuning.reset(gun)
		try("Reset", gun.Id)
		for _, entry in sliders do
			entry.slider.refresh()
		end
		showWorth(gun)
		say(`{gun.Name} is as in GunConfig`)
	end)
	Ui.button(top, "COPY VALUES", function()
		Ui.showCopy(box, GunTuning.text())
		say("selected: press Ctrl+C")
	end)
	box = Ui.copyBox(body)
	local heights = Ui.column(body, 4)
	local list = Ui.column(body, 4)
	worthText = Ui.text(body, "")
	Ui.text(body, "Sideways, roll and the gun's own kick are the same for all guns, in CAMERA AND SHOT; \"shake and gun kick\" here is x those.", true)
	local stances = Ui.column(body, 4)

	local function add(parent: Instance, gun: GunConfig.Gun, field: GunTuning.Field)
		if field.Only and not field.Only(gun) then
			return
		end
		local slider = Ui.slider(parent, field.Label, field.Min, field.Max, field.Step, function()
			return GunTuning.get(gun, field.Key)
		end, function(value)
			GunTuning.set(gun, field.Key, value)
			showWorth(gun)
			-- The looks are only this screen's; the server has to know the rest.
			if not (string.find(field.Key, "^Pose%.") or string.find(field.Key, "^Fx%.")) then
				send(gun.Id .. field.Key, "Tune", gun.Id, field.Key, value)
			end
			for _, other in sliders do -- (some numbers have two)
				if other.key == field.Key then
					other.slider.refresh()
				end
			end
		end)
		table.insert(sliders, { slider = slider, gun = gun, key = field.Key })
	end
	refill = function()
		local gun = gunNow()
		tuned = gun
		table.clear(sliders)
		for _, holder in { heights, list, stances } do
			for _, child in holder:GetChildren() do
				if not child:IsA("UIListLayout") then
					child:Destroy()
				end
			end
		end
		(tunedText :: TextLabel).Text = `now: {gun.Name}`
		showWorth(gun)
		for _, field in GunTuning.Heights do
			add(heights, gun, field)
		end
		for _, field in GunTuning.Fields do
			add(list, gun, field)
		end
		for _, stance in GunTuning.Stances do
			Ui.section(stances, `POSE: {stance.Label}`, function(inner)
				for _, field in GunTuning.PoseFields[stance.Key] do
					add(inner, gun, field)
				end
			end)
		end
	end;
	(refill :: () -> ())()
end

-- Holding a reload, and the moments of the reference pictures.
local function fillMatch(body: Frame)
	Ui.text(body, "MATCH VIEW: holds you and the camera like in the reference picture", true)
	local slider: Ui.Slider
	local grid = Ui.grid(body, 2)
	for i, view in LabConfig.Views do
		Ui.button(grid, view.Name, function()
			FreeCamera.stop()
			if not LocalState.heldWeapon then
				local window = gui
				takeGun(gunNow())
				task.wait(0.6)
				if gui ~= window then
					return -- closed meanwhile
				end
			end
			say(if MatchView.show(i) then view.Name else "take a gun first")
			slider.refresh()
		end)
	end
	local function letGo()
		MatchView.stop()
		Display.heldReload = nil
		slider.refresh()
		say("let go")
	end
	slider = Ui.slider(body, "RELOAD, held at %", 0, 100, 1, function()
		return math.round((MatchView.reloadShare() or 0) * 100)
	end, function(value)
		MatchView.hold(value / 100)
		Display.heldReload = value / 100 -- the dummies too
	end)
	Ui.button(body, "LET GO", letGo)
end

local viewSliders: { Ui.Slider } = {}

local function fillView(body: Frame)
	Ui.text(body, "of all guns, only on your screen", true)
	local top = Ui.grid(body, 2)
	local box: TextBox
	Ui.button(top, "RESET THESE", function()
		GunTuning.View.reset()
		PlayerCamera.resetGunZoom()
		for _, slider in viewSliders do
			slider.refresh()
		end
		say("the camera is as in GunConfig")
	end)
	Ui.button(top, "COPY VALUES", function()
		Ui.showCopy(box, GunTuning.text())
		say("selected: press Ctrl+C")
	end)
	box = Ui.copyBox(body)
	for _, field in GunTuning.View.Fields do
		local slider = Ui.slider(body, field.Label, field.Min, field.Max, field.Step, function()
			return GunTuning.View.get(field.Key)
		end, function(value)
			GunTuning.View.set(field.Key, value)
			if field.Key == "Camera.Hold.Back" then
				PlayerCamera.resetGunZoom()
			end
		end)
		table.insert(viewSliders, slider)
	end
end

local CloseUp = LabConfig.Display.CloseUp
type View = { Name: string, Degrees: number, Distance: number }

local lastItem: Display.Item? = nil

-- `view` = one of CloseUp.Views; nil = how it's looked at first.
local function look(item: Display.Item, view: View?)
	lastItem = item
	local first = if item.kind == "one" then CloseUp.Views[CloseUp.First] else nil
	local from = view or first
	local near = if item.kind == "one" and from then from.Distance elseif item.kind == "gun" then 4.5 else 7
	FreeCamera.look({ at = item.at, distance = near })
	FreeCamera.from(if from then from.Degrees elseif item.kind == "gun" then 90 else 160)
	say(`{item.name}: right mouse button turns, the wheel zooms, Esc or BACK ends it`)
end

-- The thing on the display closest to the mouse. With a gun out a click is a shot instead.
function Panel.click(at: Vector2)
	local camera = workspace.CurrentCamera
	if not (gui and camera and Display.isShown()) or (LocalState.heldWeapon and not FreeCamera.isOn()) then
		return
	end
	local best: Display.Item? = nil
	local nearest = 70 -- pixels
	for _, item in Display.items() do
		local place = item.at()
		if place then
			local point, visible = camera:WorldToViewportPoint(place.Position)
			local away = (Vector2.new(point.X, point.Y) - at).Magnitude
			if visible and away < nearest then
				best, nearest = item, away
			end
		end
	end
	if best then
		look(best)
	end
end

local displayOn: Ui.Toggle? = nil
local markGun: ((value: any) -> ())? = nil

local function showDisplay(on: boolean, only: number?)
	if on then
		Display.show(only)
		say(if Display.isShown() then "put your gun away, then click a gun or a dummy to look at it" else "you have no body to put it in front of")
	else
		FreeCamera.stop()
		Display.remove()
	end
	if displayOn then
		displayOn.set(Display.isShown())
	end
	if markGun then
		markGun(Display.only or 0)
	end
end

-- This gun alone, and the camera close to the dummy that holds it. From one gun to the next
-- it keeps looking from the same side.
local function closeUp(index: number, view: View?)
	if not Display.isShown() then
		showDisplay(true, index)
	end
	if not Display.isShown() then
		return
	elseif Display.only ~= index then
		Display.setOnly(index)
	end
	if markGun then
		markGun(index)
	end
	local item = Display.one()
	if not item then
		return
	elseif view or not FreeCamera.isAt(item.at) then
		look(item, view)
	else
		lastItem = item
		say(item.name)
	end
end

local function fillDisplay(body: Frame)
	local top = Ui.grid(body, 2)
	displayOn = Ui.toggle(top, "SHOW DISPLAY", Display.isShown(), showDisplay)
	Ui.toggle(top, "turn the guns", Display.turning, Display.setTurning)
	Ui.text(body, "all dummies", true)
	local markStance = Ui.choice(body, 3, {
		{ "Hold", "hold" },
		{ "Aim", "aim" },
		{ "Walk", "walk" },
		{ "Sprint", "sprint" },
		{ "Crouch", "crouch" },
		{ "CrawlIdle", "crawl idle" },
		{ "Crawl", "crawl" },
	}, Display.stance, Display.setStance)
	local moves = Ui.grid(body, 3)
	for _, entry in
		{
			{ "Fire", "fire once" },
			{ "Reload", "reload" },
			{ "Pump", "pump / bolt" },
			{ "Equip", "equip" },
			{ "LandSoft", "land soft" },
			{ "LandShort", "land short" },
			{ "LandLong", "land long" },
		}
	do
		Ui.button(moves, entry[2], function()
			Display.play(entry[1])
		end)
	end
	Ui.toggle(moves, "keep firing", Display.firing, function(on)
		Display.firing = on
	end)
	Ui.toggle(moves, "loop", Display.looped, Display.setLooped)
	Ui.toggle(moves, "pause", Display.paused, function(on)
		Display.paused = on
	end)
	Ui.button(moves, "one frame", Display.step)
	Ui.button(body, "reload while sprinting", function()
		markStance("Sprint")
		Display.setStance("Sprint")
		Display.play("Reload")
	end)
	Ui.button(body, "sprint jump", function()
		markStance("Sprint")
		Display.setStance("Sprint")
		Display.play("Leap")
	end)
	addSpeed(body)
	Ui.text(body, "with (white = on)", true)
	local with = Ui.grid(body, 3)
	for _, entry in { { "Flash", "flash" }, { "Casings", "casings" }, { "Sounds", "sounds" } } do
		Ui.toggle(with, entry[2], not Display.hidden[entry[1]], function(on)
			Display.hidden[entry[1]] = not on
		end)
	end
	Ui.text(body, "one gun from close up", true)
	local one = Ui.grid(body, 2)
	Ui.button(one, "ONE GUN, CLOSE UP", function()
		closeUp(Display.only or table.find(GunConfig.Guns, gunNow()) or 1)
	end)
	Ui.button(one, "NEXT GUN", function()
		closeUp((Display.only or 0) % #GunConfig.Guns + 1)
	end)
	local views = Ui.grid(body, 3)
	for _, view in CloseUp.Views do
		Ui.button(views, view.Name, function()
			local item = lastItem
			if item and FreeCamera.isFocused() then
				look(item, view)
			else
				closeUp(Display.only or table.find(GunConfig.Guns, gunNow()) or 1, view)
			end
		end)
	end
	Ui.button(views, "hands", function()
		local item = lastItem
		if item and FreeCamera.isFocused() then
			FreeCamera.look({ at = item.hands, distance = 2.6 })
			FreeCamera.from(if item.kind == "gun" then 90 else 115, nil, 20)
		end
	end)
	Ui.button(views, "BACK", function()
		FreeCamera.stop()
	end)
	local names: { { any } } = { { 0, "all" } }
	for i, gun in GunConfig.Guns do
		table.insert(names, { i, gun.Name })
	end
	markGun = Ui.choice(body, 3, names, Display.only or 0, function(value)
		if value == 0 then
			FreeCamera.stop()
			Display.setOnly(nil)
		else
			closeUp(value)
		end
	end)
end

local moveSliders: { Ui.Slider } = {}

local function fillMovement(body: Frame)
	local shown: Ui.Toggle
	local function show(on: boolean)
		if not on then
			FreeCamera.stop()
			MoveDummy.remove()
		elseif not MoveDummy.show() then
			say("you have no body to put it in front of")
		end
		shown.set(MoveDummy.isShown())
	end
	local top = Ui.grid(body, 2)
	shown = Ui.toggle(top, "SHOW DUMMY", MoveDummy.isShown(), show)
	Ui.toggle(top, "over and over", MoveDummy.looped, function(on)
		MoveDummy.looped = on
	end)
	Ui.text(body, "plays", true)
	Ui.choice(body, 3, LabConfig.MoveDummy.Clips, MoveDummy.now(), function(name)
		MoveDummy.play(name)
		if not MoveDummy.isShown() then
			show(true)
		end
	end)
	Ui.text(body, "and goes", true)
	Ui.choice(body, 4, {
		{ "Forward", "forward" },
		{ "Back", "back" },
		{ "Left", "left" },
		{ "Right", "right" },
	}, MoveDummy.way, function(way)
		MoveDummy.way = way
	end)
	Ui.slider(body, "speed of the dummy, %", 0, 200, 5, function()
		return math.round(MoveDummy.rate * 100)
	end, function(value)
		MoveDummy.rate = value / 100
	end)
	local views = Ui.grid(body, 4)
	for _, entry in { { "front", 180 }, { "side", 90 }, { "back", 0 } } :: { any } do
		Ui.button(views, entry[1], function()
			if MoveDummy.at() then
				FreeCamera.look({ at = MoveDummy.at, distance = 9 })
				FreeCamera.from(entry[2])
			end
		end)
	end
	Ui.button(views, "BACK", FreeCamera.stop)

	Ui.text(body, "The numbers, for the dummy and for yourself. The four speeds count for every Survivor here, the rest only on your screen.", true)
	local buttons = Ui.grid(body, 2)
	local leaning: Ui.Toggle
	local box: TextBox
	Ui.button(buttons, "RESET THESE", function()
		MovementTuning.reset()
		try("SpeedReset")
		for _, slider in moveSliders do
			slider.refresh()
		end
		leaning.set(MovementTuning.leans())
		say("the movement is as in SurvivorMovementConfig")
	end)
	Ui.button(buttons, "COPY VALUES", function()
		Ui.showCopy(box, MovementTuning.text())
		say("selected: press Ctrl+C")
	end)
	box = Ui.copyBox(body)
	local function add(set: Live.Set, server: boolean)
		for _, field in set.Fields do
			table.insert(moveSliders, Ui.slider(body, field.Label, field.Min, field.Max, field.Step, function()
				return set.get(field.Key)
			end, function(value)
				set.set(field.Key, value)
				if server then
					send(field.Key, "Speed", field.Key, value)
				end
			end))
		end
	end
	add(MovementTuning.Speeds, true)
	add(MovementTuning.Clips, false)
	leaning = Ui.toggle(body, "LEAN", MovementTuning.leans(), MovementTuning.setLeans)
	add(MovementTuning.Lean, false)
end

local function fillMonsters(body: Frame)
	local top = Ui.grid(body, 2)
	monstersOn = Ui.toggle(top, "SHOW MONSTERS", false, function(on)
		local ok = try("Monsters", on)
		if not ok and monstersOn then
			monstersOn.set(false)
		elseif on then
			say("click beside the panel to shoot them; F6 to look around with the mouse")
		end
	end)
	Ui.toggle(top, "SHOW HITBOXES", false, function(on)
		Monsters.showHitboxes(on)
		try("Monster", "Hitboxes", on)
	end)
	Ui.toggle(top, "SHOW MY HITS", false, function(on)
		Monsters.marks = on
		if not on then
			Monsters.clearMarks()
		end
	end)
	Ui.button(top, "clear", function()
		Monsters.clearMarks()
		try("Monster", "Clear")
	end)
	Ui.toggle(top, "+ lag allowance", false, function(on)
		Monsters.allowance = on
	end)
	Ui.toggle(top, "can't die", false, function(on)
		try("Monster", "Immortal", on)
	end)
	Ui.button(top, "heal all", function()
		try("Monster", "Heal")
	end)
	Ui.choice(body, 2, {
		{ "Still", "stand still" },
		{ "Walk", "walk on the spot" },
		{ "Run", "run on the spot" },
		{ "Side", "side to side" },
	}, "Still", function(value)
		try("Monster", "Move", value)
	end)
	Ui.choice(body, 3, { { "Near", "near" }, { "Medium", "medium" }, { "Far", "far" } }, "Near", function(value)
		try("Monster", "Distance", value)
	end)
	monsterNames = Ui.column(body, 4)
	statsText = Ui.text(body, "last target: none yet")
	monsterText = Ui.text(body, "", true)
end

-- From the server: who's in the line-up, or nil when it's gone.
function Panel.onMonsters(list: any)
	if not gui then
		return
	end
	if monstersOn then
		monstersOn.set(list ~= nil)
	end
	if not list then
		Monsters.clearMarks()
		return
	end
	local missing, wrong = {}, {}
	local names: { { any } } = { { 0, "all" } }
	for _, entry in list do
		table.insert(names, { entry.number, entry.name })
		if entry.missing then
			table.insert(missing, entry.name)
		end
		for _, problem in entry.problems do
			table.insert(wrong, `{entry.name}: {problem}`)
		end
	end
	local holder = monsterNames
	if holder and not markOnly then
		markOnly = Ui.choice(holder, 3, names, 0, function(value)
			try("Monster", "Only", if value == 0 then nil else value)
		end)
	end
	if monsterText then
		local lines = {}
		if #missing > 0 then
			table.insert(lines, `No rig in ServerStorage.Rigs: {table.concat(missing, ", ")}`)
		end
		if #wrong > 0 then
			table.insert(lines, `Doesn't fit its body: {table.concat(wrong, "; ")}`)
		end
		monsterText.Text = table.concat(lines, "\n")
	end
end

function Panel.onHits(list: any, stats: any)
	if not gui then
		return
	end
	Monsters.addMarks(list)
	if not statsText then
		return
	elseif not stats then
		statsText.Text = "last target: none yet"
		return
	end
	statsText.Text = table.concat({
		`last target: {stats.name}`,
		`{stats.shots} shots, {stats.hits} hits, {stats.heads} headshots`,
		string.format("%.1f damage", stats.damage),
		if stats.killedIn
			then string.format("killed in %.1f s (best with this gun: %.1f s)", stats.killedIn, stats.need)
			else string.format("time to kill with this gun, all hits: %.1f s", stats.need),
	}, "\n")
end

-- What our guns use this sound for.
local function usersOf(id: string): string
	local list = {}
	for _, gun in GunConfig.Guns do
		for use, own in gun.Sounds :: any do
			if own == id then
				table.insert(list, `{gun.Name} {use}`)
			end
		end
	end
	table.sort(list)
	return if #list > 0 then "in use: " .. table.concat(list, ", ") else "not in use"
end

local function fillSounds(body: Frame)
	local ok, list = try("Sounds")
	if not ok or type(list) ~= "table" or #list == 0 then
		Ui.text(body, `no sounds in ServerStorage.{LabConfig.SoundFolder}`)
		return
	end
	Ui.text(body, `{#list} different sounds in ServerStorage.{LabConfig.SoundFolder}`, true)
	local ids = {}
	for _, sound in list do
		table.insert(ids, sound.id)
		local row = Ui.column(body, 2)
		Ui.text(row, `{string.upper(sound.use)}   {sound.from}`)
		Ui.text(row, usersOf(sound.id), true)
		local status = Ui.text(row, sound.id, true)
		local buttons = Ui.grid(row, 2)
		Ui.button(buttons, "PLAY", function()
			-- As it was on that gun.
			SoundPool.play(sound.id, {
				volume = GunConfig.Effects.Sound.Volume * sound.volume,
				pitch = sound.speed,
				vary = 0,
			})
		end)
		Ui.button(buttons, "USE AS FIRE SOUND", function()
			local gun = gunNow()
			GunTuning.setFireSound(gun, sound.id, sound.speed, sound.volume)
			for _, entry in sliders do
				entry.slider.refresh()
			end
			say(`{gun.Name} fires with this one until it's reset`)
		end)
		table.insert(soundRows, { id = sound.id, status = status })
	end
	SoundPool.load(ids)
end

local function tick()
	local gun = gunNow()
	if refill and gun ~= tuned then
		refill()
	end
	if lagText and lagSection and lagSection.isOpen() then
		LagCheck.start()
		lagText.Text = LagCheck.text()
	else
		LagCheck.stop()
	end
	for _, row in soundRows do
		local text = `{row.id}  {SoundPool.status[row.id] or "..."}`
		if row.status.Text ~= text then
			row.status.Text = text
		end
	end
end

function Panel.isOpen(): boolean
	return gui ~= nil
end

function Panel.open(askServer: Ask, onClose: () -> ())
	ask, close = askServer, onClose
	local window, scroll = Ui.window("GUN TEST", function()
		close()
	end)
	gui = window
	tuned = gunNow()
	note = Ui.text(scroll, "Guns work: left click beside the panel fires, right aims, R reloads. F6: look around with the mouse, and back. F8: close.", true)
	local guns = Ui.section(scroll, "GUNS", fillGuns)
	local quick = Ui.section(scroll, "QUICK, LOOP, CAMERA", fillQuick)
	lagSection = Ui.section(scroll, "LAG CHECK", fillLag)
	Ui.section(scroll, "MATCH VIEW, RELOAD", fillMatch)
	Ui.section(scroll, "CAMERA AND SHOT", fillView)
	Ui.section(scroll, "SLIDERS", fillTuning)
	Ui.section(scroll, "GUN DISPLAY", fillDisplay)
	Ui.section(scroll, "MOVEMENT", fillMovement)
	Ui.section(scroll, "MONSTERS", fillMonsters)
	Ui.section(scroll, "SOUNDS", fillSounds)
	guns.open()
	quick.open()
	FreeCamera.onEnd = function()
		if flying then
			flying.set(false)
		end
	end
	window.Parent = player:WaitForChild("PlayerGui")
	task.spawn(function()
		while gui == window do
			tick()
			task.wait(TICK)
		end
	end)
end

-- Takes away everything the panel made or switched, but for changed numbers.
function Panel.close()
	local window = gui
	if not window then
		return
	end
	gui = nil
	LagCheck.stopTest()
	LagCheck.stop()
	FreeCamera.onEnd = nil
	FreeCamera.stop()
	MatchView.stop()
	Display.remove()
	MoveDummy.remove()
	MoveDummy.way, MoveDummy.rate, MoveDummy.looped = "Forward", 1, false
	for what in Display.hidden do
		Display.hidden[what] = false
	end
	Monsters.clear()
	for key in Quality.On do
		Quality.On[key] = true
	end
	for key in Gun.force :: any do
		(Gun.force :: any)[key] = false
	end
	Gun.keepsAmmo = false
	GunTuning.slow = 1
	dev = { infinite = false, noReload = false, slow = 1 }
	table.clear(sliders)
	table.clear(soundRows)
	table.clear(viewSliders)
	table.clear(moveSliders)
	table.clear(slowMarks)
	table.clear(waitingToSend)
	worthText = nil
	refill, tunedText, lagText, lagSection, statsText, monsterText = nil, nil, nil, nil, nil, nil
	markOnly, monsterNames, monstersOn, flying, lastItem = nil, nil, nil, nil, nil
	displayOn, markGun = nil, nil
	window:Destroy()
end

return Panel
