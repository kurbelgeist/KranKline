-- KranKline: the skyscrapers logic puzzle for Playdate. The crank is the crane.
--
-- main.lua is the only file that talks to the hardware (plus art, sfx, music,
-- ui/* and model/store): it gathers input into a plain table, hands it to
-- Game.tick, and maps the returned events to sound and motion in one place.

import "CoreLibs/graphics"

import "constants"
import "puzzles"
import "model/board"
import "model/pilot"
import "model/store"
import "game"
import "art"
import "sfx"
import "music"
import "ui/screens"

local pd <const> = playdate
local gfx <const> = pd.graphics

pd.display.setRefreshRate(Const.FPS)
gfx.setBackgroundColor(gfx.kColorBlack)

-- days since 1970-01-01 for the daily block (civil-from-days, Howard Hinnant)
local function dayNumber(t)
	local y, m, d = t.year, t.month, t.day
	if m <= 2 then y = y - 1 end
	local era = (y >= 0 and y or y - 399) // 400
	local yoe = y - era * 400
	local mp = (m + 9) % 12
	local doy = (153 * mp + 2) // 5 + d - 1
	local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
	return era * 146097 + doe - 719468
end

store = Store.load()
game = Game.new({ save = store, preset = store.preset })
local function today()
	local t = pd.getTime()
	Game.setDay(game, dayNumber(t))
	game.date = { day = t.day, month = t.month }
end
today()
Art.init()
Sfx.init()
Music.init()
Music.setEnabled(store.music)
Ui.init()

local lastCrank = pd.getCrankPosition()
local lastMs = pd.getCurrentTimeMilliseconds()
local requests = {}

-- the system menu holds three items at most: while building, hint / restart /
-- leave; everywhere else, the crank feel preset and the music switch
local menu = pd.getSystemMenu()
local items = {}
local function setMenu(playing)
	for _, it in ipairs(items) do menu:removeMenuItem(it) end
	items = {}
	if playing then
		items[1] = menu:addMenuItem("hint", function() requests.hint = true end)
		items[2] = menu:addMenuItem("restart", function() requests.restart = true end)
		items[3] = menu:addMenuItem("leave", function() requests.leave = true end)
	else
		items[1] = menu:addOptionsMenuItem("crank", { "A", "B", "C" }, store.preset, function(name)
			store.preset = name
			Game.setPreset(game, name)
			Store.save(store)
		end)
		items[2] = menu:addCheckmarkMenuItem("music", store.music, function(on)
			store.music = on
			Music.setEnabled(on)
			Store.save(store)
		end)
	end
end
setMenu(false)

-- cranking inside the system menu must not build on resume; the date may have rolled
function pd.gameWillResume()
	lastCrank = pd.getCrankPosition()
	lastMs = pd.getCurrentTimeMilliseconds()
	today()
end
-- unlocking the console does not go through gameWillResume, and the crank may
-- have moved and the date rolled while it was locked
pd.deviceDidUnlock = pd.gameWillResume

-- the block in progress goes into the save whenever the game might not come back
local function keep() Game.snapshot(game); Store.save(store) end
function pd.gameWillPause() keep() end
function pd.gameWillTerminate() keep() end
function pd.deviceWillSleep() keep() end

local BUTTONS <const> = { up = pd.kButtonUp, down = pd.kButtonDown, left = pd.kButtonLeft, right = pd.kButtonRight }

local function readInput()
	local pos = pd.getCrankPosition()
	local d = pos - lastCrank
	if d > 180 then d = d - 360 elseif d < -180 then d = d + 360 end
	lastCrank = pos
	-- justPressed latches a tap shorter than one frame (CranKpump lesson)
	local inp = {
		crank = pd.isCrankDocked() and 0 or d,
		a = pd.buttonJustPressed(pd.kButtonA), b = pd.buttonJustPressed(pd.kButtonB),
	}
	inp.any = inp.a or inp.b
	for name, btn in pairs(BUTTONS) do
		inp[name] = pd.buttonIsPressed(btn)
		inp[name .. "P"] = pd.buttonJustPressed(btn)
		inp.any = inp.any or inp[name .. "P"]
	end
	inp.hint, inp.restart, inp.leave = requests.hint, requests.restart, requests.leave
	requests = {}
	return inp
end

-- one owner per event: sound from Sfx, motion from Ui, here and nowhere else
local function handle(evs)
	local quiet = game.state == "title"
	for _, e in ipairs(evs) do
		local k = e.kind
		if not quiet then Sfx.play(e, game) end
		if e.tier then Ui.shake(Const.TIERS[e.tier].shake) end
		if k == "feat" then
			Ui.toast(e.name)
		elseif k == "state" then
			setMenu(e.state == "play")
		elseif k == "save" then
			Store.save(store)
		end
	end
end

local function music()
	local s = game.state
	if s == "title" or s == "select" then Music.play("title")
	elseif s == "solved" then Music.play("solved")
	else Music.play("play") end
end

local dayT = 0
function pd.update()
	local now = pd.getCurrentTimeMilliseconds()
	local dt = math.min(0.05, (now - lastMs) / 1000)
	lastMs = now
	-- left running past midnight: the new daily is there within half a minute
	dayT = dayT + dt
	if dayT > 30 then dayT = 0; today() end
	local inp = readInput()
	if AUTOPLAY then inp = AUTOPLAY(game, inp, dt) end -- poser builds only (make_poser.sh)
	handle(Game.tick(game, inp, dt))
	music()

	gfx.clear(gfx.kColorBlack)
	local s = game.state
	if s == "title" then Ui.title(game)
	elseif s == "select" then Ui.select(game)
	elseif s == "play" then Ui.play(game, dt)
	elseif s == "solved" then Ui.solved(game) end
	Ui.drawToasts(dt, s == "solved")
	Ui.effects(dt)
end
