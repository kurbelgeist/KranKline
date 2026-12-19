-- test_render.lua: main.lua's real update loop and every draw path, with the
-- playdate global stubbed and import mapped to dofile. pdc does not resolve
-- globals, so a typo here would only explode on device.  lua tests/test_render.lua
local passes, fails = 0, 0
local function ok(c, m) if c then passes = passes + 1 else fails = fails + 1; print("FAIL: " .. m) end end

local held, crank, ms, docked = {}, 0, 0, false
local prevHeld, taps = {}, {}
local calls, offscreen, texts, maxTextH = {}, 0, 0, 0
local saved = nil
local function rec(name)
	return function(...)
		calls[name] = (calls[name] or 0) + 1
		local a = { ... }
		if name == "fillRect" or name == "drawRect" then
			local x, y, w, h = a[1], a[2], a[3], a[4]
			for i = 1, 4 do if type(a[i]) ~= "number" then error(name .. " arg " .. i .. " is " .. tostring(a[i])) end end
			if x + w < 0 or x > 400 or y + h < 0 or y > 240 then offscreen = offscreen + 1 end
		elseif name == "fillPolygon" or name == "drawPolygon" or name == "drawLine" or name == "fillTriangle" then
			for i = 1, #a do if type(a[i]) ~= "number" then error(name .. " arg " .. i .. " is " .. tostring(a[i])) end end
		elseif name == "setPattern" then
			assert(type(a[1]) == "table" and (#a[1] == 8 or #a[1] == 16), "setPattern wants 8 or 16 rows")
		end
	end
end
local img = setmetatable({ getSize = function() return 100, 26 end }, { __index = function(_, k) return rec("img." .. k) end })
local fontH = {}
local function newFont(path)
	local f = io.open("source/" .. path .. ".fnt", "r")
	assert(f, "font missing: " .. path); f:close()
	local h = path:find("24") and 26 or path:find("20") and 22 or path:find("11") and 14 or 13
	return {
		getTextWidth = function(_, s) assert(type(s) == "string", "getTextWidth needs a string") return #s * math.floor(h * 0.6) end,
		getHeight = function() return h end,
		drawText = function(_, s, x, y)
			assert(type(s) == "string", "drawText needs a string")
			assert(type(x) == "number" and type(y) == "number", "drawText needs numbers")
			texts = texts + 1
			maxTextH = math.max(maxTextH, h)
		end,
	}
end
local gfx = setmetatable({
	kColorBlack = 0, kColorWhite = 1, kColorClear = 2, kDrawModeFillWhite = 3, kDrawModeCopy = 4, kDrawModeFillBlack = 5,
	image = { new = function() return img end, kDitherTypeBayer2x2 = 1 },
	font = { new = newFont },
}, { __index = function(_, k) return rec(k) end })

local function soundObj() return setmetatable({}, { __index = function() return function() end end }) end
local menu, menuItems = {}, 0
playdate = {
	graphics = gfx,
	sound = { kWaveSquare = 1, kWaveTriangle = 2, kWaveNoise = 3, kWaveSine = 4,
		synth = { new = soundObj }, instrument = { new = soundObj }, track = { new = soundObj },
		sequence = { new = soundObj }, getCurrentTime = function() return ms / 1000 end },
	display = { setRefreshRate = function() end, setOffset = function() end },
	datastore = { read = function() return saved end, write = function(t) saved = t end },
	getSystemMenu = function()
		return {
			addOptionsMenuItem = function(_, title, _, _, cb) menu[title] = cb; menuItems = menuItems + 1; return title end,
			addCheckmarkMenuItem = function(_, title, _, cb) menu[title] = cb; menuItems = menuItems + 1; return title end,
			addMenuItem = function(_, title, cb) menu[title] = cb; menuItems = menuItems + 1; return title end,
			removeMenuItem = function(_, it) menu[it] = nil; menuItems = menuItems - 1 end,
		}
	end,
	getTime = function() return { year = 2026, month = 12, day = 12, weekday = 6, hour = 10, minute = 0, second = 0, millisecond = 0 } end,
	kButtonUp = "up", kButtonDown = "down", kButtonLeft = "left", kButtonRight = "right", kButtonA = "a", kButtonB = "b",
	buttonIsPressed = function(b) return held[b] == true end,
	buttonJustPressed = function(b) return taps[b] == true or (held[b] == true and not prevHeld[b]) end,
	getCrankPosition = function() return crank end,
	isCrankDocked = function() return docked end,
	getCurrentTimeMilliseconds = function() return ms end,
}
function import(name)
	if not name:find("CoreLibs") then dofile("source/" .. name .. ".lua") end
end
dofile("source/main.lua")

local function frames(n, step)
	for _ = 1, n do
		crank = (crank + (step or 0)) % 360
		ms = ms + 33
		playdate.update()
		for k in pairs(prevHeld) do prevHeld[k] = nil end
		for k, v in pairs(held) do prevHeld[k] = v end
		taps = {}
	end
end
local function textsIn(n)
	local before = texts
	frames(1)
	return texts - before
end

frames(60)
ok(game.state == "title", "boots to the attract title through pd.update")
ok(Music.current() == "title", "the title has its loop")
ok(game.day == 20799, "the daily day number comes from the real clock (2026-12-12)")
ok(textsIn(1) <= 3, "title text budget <= 3")
taps.a = true; frames(1)
ok(game.state == "select", "a tap shorter than one frame reaches the select screen")
ok(textsIn(1) <= 8, "select text budget <= 8")
ok(menu.music and menu.crank, "the select screen offers crank and music")

-- every tab draws
for t = 1, 6 do game.tab = t; game.focus = "tabs"; frames(3) end
game.tab = 2; game.focus = "lots"; game.lots[1] = 1
taps.a = true; frames(1)
ok(game.state == "play", "A on Village lot 1 starts a block")
ok(menu.hint and menu.restart and menu.leave and not menu.music and not menu.crank, "the play menu offers hint, restart and leave (3 items max)")
ok(game.play.coach == 1, "Village 1 opens with the coach plate")
-- a reversed first row (Kai's screenshot) draws its crossed clues and the street message
do
	local Pp = game.play
	local slot = Pp.coachSlot
	local cells = Board.lineCells(Pp.B, slot)
	for k, cell in ipairs(cells) do Pp.B.h[cell] = Pp.B.n + 1 - k end
	for s = 1, 4 * Pp.B.n do Pp.lines[s] = Board.lineState(Pp.B, s) end
	ok(Board.wrong(Pp.lines[slot]), "the reversed row reads wrong")
	frames(30)
	for k, cell in ipairs(cells) do Pp.B.h[cell] = 0 end
	for s = 1, 4 * Pp.B.n do Pp.lines[s] = Board.lineState(Pp.B, s) end
	frames(90) -- let the towers glide back down
end
game.play.coach = nil
local tN = textsIn(1); ok(tN <= 4 + 4 * 4 + 4, "gameplay HUD text: 4 plus the board's own clues")
frames(10, 15)
ok(game.play.B.h[Board.cell(game.play.B, game.play.r, game.play.c)] >= 0, "cranking in play draws the rising floor")
taps.b = true; frames(5, 10)
taps.b = true; frames(2)

-- every size draws, then a hint from the menu, then the ceremony through every beat
for d = 1, 4 do
	Game.start(game, {}, d, 1)
	frames(20, 12)
	held.down = true; frames(20); held.down = nil
	held.right = true; frames(20); held.right = nil
end
menu.hint(); frames(2)
ok(game.play.hints == 1, "the menu hint reaches the game through readInput")
while game.state == "play" do menu.hint(); frames(1) end
ok(game.state == "solved", "hints finish the block")
ok(Music.current() == "solved", "the ceremony has its loop")
for _ = 1, 360 do frames(1) end
ok(textsIn(1) <= 7, "results text budget <= 7")
taps.a = true; frames(2)
ok(saved and saved.solved, "the record is written to the datastore")

-- resume resyncs the crank: no teleport
crank = 100
playdate.gameWillResume()
local h0 = game.play and game.play.B and Board.built(game.play.B) or 0
frames(1)
ok(game.play.acc == 0 or math.abs(game.play.acc) < 1, "resuming does not bank the menu's crank travel")

-- restart asks first; leave keeps the block in the save and resumes it
Game.start(game, {}, 2, 3)
frames(5, 50)
local built = Board.built(game.play.B)
menu.restart(); frames(3)
ok(game.play.confirm and Board.built(game.play.B) == built, "restart from the menu asks before clearing")
taps.b = true; frames(2)
ok(not game.play.confirm and Board.built(game.play.B) == built, "B keeps the block")
menu.leave(); frames(2)
ok(game.state == "select" and saved.wip and saved.wip["2:3"], "leave returns to the lots and saves the block in progress")
ok(menuItems <= 3, "never more than three system menu items (" .. menuItems .. ")")
playdate.gameWillPause()
Game.start(game, {}, 2, 3)
ok(Board.built(game.play.B) == built and game.play.resumed, "reopening the lot resumes the block")
-- a mangled save loads safely
saved = { preset = "Z", daily = { streak = "x" }, solved = { ["1:1"] = { t = 5 }, ["1:2"] = 7 }, current = { d = 3 } }
local s2 = Store.load()
ok(s2.preset == Const.PRESET_DEFAULT and s2.daily.best == 0 and next(s2.solved) == nil and next(s2.wip) == nil, "Store.load cleans a mangled save")
saved = { wip = { ["1:2"] = { h = 7, notes = {}, time = "x" }, [3] = {} } }
s2 = Store.load()
ok(s2.wip["1:2"] and s2.wip["1:2"].h == "" and s2.wip["1:2"].time == 0 and s2.wip[3] == nil, "Store.load cleans mangled block slots")
-- a 1.0 save held one block in `current`; it must survive the update into its slot
saved = { current = { d = "3", i = 4, day = 20799, h = "1,2", notes = "0,0", time = 61, hints = 1 } }
s2 = Store.load()
ok(s2.wip["3:4"] and s2.wip["3:4"].h == "1,2" and s2.wip["3:4"].time == 61, "a 1.0 save's block in progress moves into its slot")
saved = { current = { d = "daily", i = 0, day = 20799, h = "1", notes = "0", time = 5, hints = 0 } }
s2 = Store.load()
ok(s2.wip["daily:20799"] and s2.wip["daily:20799"].time == 5, "a 1.0 save's daily in progress moves into its day's slot")
-- the shake's last frame can land below zero; the offset must never ask for an empty interval
local shook = pcall(function() Ui.shake(3); Ui.effects(0.245); Ui.effects(0.05) end)
ok(shook, "a shake overshooting its end does not crash math.random")

-- randomized input through the real loop
math.randomseed(11)
local keys = { "up", "down", "left", "right", "a", "b" }
local err
for f = 1, 6000 do
	for _, k in ipairs(keys) do
		if math.random() < 0.05 then held[k] = not held[k] end
		if math.random() < 0.03 then taps[k] = true end
	end
	if math.random() < 0.002 and menu.hint then menu.hint() end
	if math.random() < 0.0005 and menu.restart then menu.restart() end
	local good, e = pcall(frames, 1, (math.random() - 0.5) * 60)
	if not good then err = e; break end
end
ok(not err, "6000 frames of random input through pd.update: " .. tostring(err))
ok(offscreen == 0, "no primitive drawn wholly off-screen (" .. offscreen .. ")")
ok(maxTextH >= 13, "HUD text is at least 13 px tall")

print(passes .. " passed, " .. fails .. " failed")
os.exit(fails == 0 and 0 or 1)
