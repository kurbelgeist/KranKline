-- ui/screens.lua: the screens around the board. Title, the select tabs,
-- the play panel, the solved ceremony, and the feat toast. Text budget
-- (SKILL §9c): gameplay <= 4, title <= 3, results <= 7, select <= 8.

local pd <const> = playdate
local gfx <const> = pd.graphics

Ui = {}

local W <const>, B <const> = gfx.kColorWhite, gfx.kColorBlack
local DISTRICT_NAMES <const> = { "Village", "Town", "City", "Metro" }
local MONTHS <const> = { "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC" }

local toasts = {}
local shakeT, shakeA = 0, 0

function Ui.init() end

function Ui.toast(text)
	toasts[#toasts + 1] = { text = text, t = 0 }
end

function Ui.shake(a)
	shakeA = math.max(shakeA, a)
	shakeT = 0.25
end

function Ui.effects(dt)
	if shakeT > 0 then
		shakeT = shakeT - dt
		-- the last frame can overshoot below 0: never hand math.random an empty interval
		local a = math.max(0, math.floor(shakeA * shakeT / 0.25 + 0.5))
		pd.display.setOffset(math.random(-a, a), math.random(-a, a))
		if shakeT <= 0 then shakeA = 0; pd.display.setOffset(0, 0) end
	end
end

--- top: during the ceremony, where the bottom line says how to go on
function Ui.drawToasts(dt, top)
	local t = toasts[1]
	if not t then return end
	t.t = t.t + dt
	local y = 240 - 30
	if t.t < 0.25 then y = 240 - 30 * t.t / 0.25 end
	if t.t > 2.4 then y = 210 + (t.t - 2.4) * 120 end
	if top then y = 212 - y end
	gfx.setColor(B)
	gfx.fillRoundRect(60, y - 2, 280, 28, 6)
	gfx.setColor(W)
	gfx.setLineWidth(2)
	gfx.drawRoundRect(60, y - 2, 280, 28, 6)
	gfx.setLineWidth(1)
	Art.star(78, y + 12, 7, true)
	Art.text(t.text, 92, y + 4, Art.fonts.bold)
	if t.t > 2.7 then table.remove(toasts, 1) end
end

-- ------------------------------------------------------------------ title

function Ui.title(G)
	local t = G.t
	Art.sky(t)
	Art.moon(352, 34, 14)
	local D = G.demo
	local geom = Art.cityGeom(D.B.n, 214, 62, 330, 176)
	Art.city(D.B, geom, D.rise, 0.6)
	-- the crane works on the tower that just went up
	if D.last then
		local i, j = (D.last - 1) // D.B.n, (D.last - 1) % D.B.n
		local bx = geom.X0 + (j - i) * geom.a
		local by = geom.Y0 + (i + j) * (geom.a // 2) + geom.a // 2 - D.B.h[D.last] * geom.fh
		Art.crane(bx - 4, by - 4, 2, math.sin(t * 2))
	end
	-- the title plate
	local f = Art.fonts.big
	gfx.setColor(B)
	gfx.fillRect(0, 8, 230, 44)
	gfx.setColor(W)
	gfx.fillRect(0, 50, 230, 2)
	Art.text("KranKline", 14, 14, f)
	Art.text("skyscraper puzzles", 16, 56, Art.fonts.small)
	if (t * 1.5) % 2 < 1.4 then
		Art.text("press A", 392, 222, Art.fonts.bold, "right")
	end
end

-- ------------------------------------------------------------------ select

local function tabs(G)
	local n = #Game.TABS
	for k, kind in ipairs(Game.TABS) do
		local x = 30 + (k - 1) * 68
		local on = k == G.tab
		if on then
			gfx.setColor(W)
			if G.focus == "tabs" and (G.t * 3) % 2 < 1.5 then
				gfx.setLineWidth(2)
				gfx.drawRoundRect(x - 22, 2, 44, 32, 6)
				gfx.setLineWidth(1)
			else
				gfx.drawRoundRect(x - 22, 2, 44, 32, 6)
			end
		end
		Art.tabIcon(kind, x, 15, on)
	end
	gfx.setColor(W)
	gfx.drawLine(0, 37, 400, 37)
end

-- the district's own skyline: one tower per finished block, tall by stars
local function districtSkyline(G, d, x, y, w)
	local count = #Districts[d].puzzles
	local bw = w / count
	gfx.setColor(W)
	gfx.drawLine(x, y, x + w, y)
	for i = 1, count do
		local r = Game.record(G, d, i)
		local bx = math.floor(x + (i - 1) * bw)
		if r then
			local h = 8 + r.s * 7 + ((i * 5) % 4) * 2
			gfx.fillRect(bx, y - h, math.max(2, math.floor(bw) - 1), h)
		else
			gfx.fillRect(bx, y - 2, math.max(2, math.floor(bw) - 1), 1)
		end
	end
end

local function lotsGrid(G, d)
	local count = #Districts[d].puzzles
	local sel = G.lots[d]
	for i = 1, count do
		local col, row = (i - 1) % 6, (i - 1) // 6
		local x, y = 12 + col * 34, 46 + row * 34
		local r = Game.record(G, d, i)
		gfx.setColor(W)
		local f = Art.fonts.bold
		if r then
			-- built: a lit lot, its number in black, a pip per star along the top
			gfx.fillRect(x, y, 30, 30)
			Art.text(tostring(i), x + 15, y + 9, f, "center", true)
			gfx.setColor(B)
			for s = 1, r.s do gfx.fillRect(x + 6 + (s - 1) * 7, y + 3, 4, 3) end
			gfx.setColor(W)
		elseif Game.isOpen(G, d, i) then
			gfx.drawRect(x, y, 30, 30)
			gfx.drawRect(x + 1, y + 1, 28, 28)
			Art.text(tostring(i), x + 15, y + 8, f, "center")
		else
			gfx.setPattern({ 0x88, 0x00, 0x22, 0x00, 0x88, 0x00, 0x22, 0x00 })
			gfx.fillRect(x, y, 30, 30)
			gfx.setColor(W)
		end
		if i == sel and G.focus == "lots" then
			gfx.setLineWidth(3)
			local p = math.floor((math.sin(G.t * 6) + 1))
			gfx.drawRect(x - 3 - p, y - 3 - p, 36 + 2 * p, 36 + 2 * p)
			gfx.setLineWidth(1)
		end
	end
end

local function lotPanel(G, d)
	local i = G.lots[d]
	local x = 226
	Art.text(DISTRICT_NAMES[d], x, 44, Art.fonts.mid)
	Art.text(Game.solvedIn(G, d) .. "/" .. #Districts[d].puzzles, 396, 50, Art.fonts.bold, "right")
	local p = Districts[d].puzzles[i]
	Art.text("No. " .. i, x, 80, Art.fonts.big)
	local r = Game.record(G, d, i)
	for s = 1, 3 do Art.starSlot(x + 10 + (s - 1) * 22, 128, 8, r and r.s >= s) end
	if Game.inProgress(G, d, i) then
		Art.text("unfinished", x, 144, Art.fonts.bold)
	elseif r then
		Art.text("best " .. Art.clock(r.t), x, 144, Art.fonts.bold)
	elseif not Game.isOpen(G, d, i) then
		Art.text("locked", x, 144, Art.fonts.bold)
	end
	Art.text("par " .. Art.clock(p.par), x, 162, Art.fonts.bold)
	districtSkyline(G, d, x, 232, 170)
end

local function dailyPanel(G)
	-- today's block as a city that has not been built yet, and the streak
	local p = Game.dailyPuzzle(G)
	local done = Game.dailyDone(G)
	local Dt = G.date
	local label = Dt and (Dt.day .. " " .. MONTHS[Dt.month]) or "TODAY"
	Art.text("Daily block", 20, 48, Art.fonts.mid)
	Art.text(label, 20, 78, Art.fonts.big)
	local s = G.save.daily
	local streak = (s.last == G.day or s.last == G.day - 1) and s.streak or 0
	Art.text("streak " .. streak, 20, 124, Art.fonts.bold)
	if s.best > 0 then Art.text("best " .. Art.clock(s.best), 20, 144, Art.fonts.bold) end
	if done then
		Art.text("built today", 20, 200, Art.fonts.bold)
	elseif (G.t * 1.5) % 2 < 1.4 then
		Art.text("A to build", 20, 200, Art.fonts.bold)
	end
	-- a size-n lot plan with its clues as a teaser
	local n = p.n
	local cs = 18
	local x0, y0 = 300 - n * cs // 2, 140 - n * cs // 2
	gfx.setColor(W)
	for r = 0, n - 1 do
		for c = 0, n - 1 do
			local x, y = x0 + c * cs, y0 + r * cs
			if done then
				local h = tonumber(p.sol:sub(r * n + c + 1, r * n + c + 1))
				local rs = 6 + h
				gfx.fillRect(x + (cs - rs) // 2, y + (cs - rs) // 2, rs, rs)
			else
				gfx.drawRect(x + 3, y + 3, cs - 6, cs - 6)
			end
		end
	end
	gfx.drawRect(x0 - 3, y0 - 3, n * cs + 6, n * cs + 6)
	for k = 0, n - 1 do
		local cx = x0 + k * cs + cs // 2
		local cy = y0 + k * cs + cs // 2
		local function clue(slot, x, y)
			local v = tonumber(p.clues:sub(slot, slot))
			if v > 0 then Art.tinyDigit(v, x - 1, y - 2) end
		end
		clue(k + 1, cx, y0 - 9)
		clue(n + k + 1, cx, y0 + n * cs + 7)
		clue(2 * n + k + 1, x0 - 9, cy)
		clue(3 * n + k + 1, x0 + n * cs + 8, cy)
	end
end

local function featsPanel(G)
	local got = 0
	for _, f in ipairs(Const.FEATS) do if G.save.feats[f.id] then got = got + 1 end end
	Art.text("Feats", 20, 44, Art.fonts.mid)
	Art.text(got .. "/" .. #Const.FEATS, 380, 50, Art.fonts.bold, "right")
	for k, f in ipairs(Const.FEATS) do
		local col, row = (k - 1) % 5, (k - 1) // 5
		local x, y = 40 + col * 44, 96 + row * 44
		local on = G.save.feats[f.id]
		gfx.setColor(W)
		if on then
			gfx.fillCircleAtPoint(x, y, 16)
			Art.star(x, y, 9, false)
		else
			gfx.drawCircleAtPoint(x, y, 16)
			Art.starSlot(x, y, 8, false)
		end
		if k == G.featCursor and G.focus == "lots" then
			gfx.setLineWidth(2)
			gfx.drawCircleAtPoint(x, y, 20 + math.floor(math.sin(G.t * 6) + 1))
			gfx.setLineWidth(1)
		end
	end
	local f = Const.FEATS[G.featCursor]
	Art.text(f.name, 246, 96, Art.fonts.bold)
	Art.text(f.how, 246, 116, Art.fonts.small)
	if G.save.feats[f.id] then Art.text("earned", 246, 140, Art.fonts.small)
	else
		local cur, goal = Game.featProgress(G, f.id)
		if cur then
			Art.text(cur .. " / " .. goal, 246, 140, Art.fonts.small)
			gfx.setColor(W)
			gfx.drawRect(246, 158, 120, 8)
			gfx.fillRect(248, 160, math.floor(116 * cur / goal), 4)
		end
	end
end

function Ui.select(G)
	tabs(G)
	local tab = Game.TABS[G.tab]
	if tab == "daily" then dailyPanel(G)
	elseif tab == "feats" then featsPanel(G)
	else
		lotsGrid(G, tab)
		lotPanel(G, tab)
	end
end

-- ------------------------------------------------------------------ play

function Ui.play(G, dt)
	local P = G.play
	local Bd = P.B
	local frac = Game.dialFraction(G)
	Art.glide(Bd, dt)
	Art.board(P, G.t, frac)

	-- the street view: the crane's row (from the left) and column (from the top)
	local cell = Board.cell(Bd, P.r, P.c)
	local top, bot, left, right = Board.slotsOf(Bd, cell)
	local x = Const.PANEL_X
	gfx.setColor(W)
	gfx.drawLine(x - 2, 0, x - 2, 240)
	Art.street(Bd, Board.lineCells(Bd, left), left, right, 0, 112, cell, frac, G.t, P.mode, P.lines)
	Art.street(Bd, Board.lineCells(Bd, top), top, bot, 126, 112, cell, frac, G.t, P.mode, P.lines)
	-- the HUD band between them: which block, the clock
	gfx.setColor(B)
	gfx.fillRect(x, 111, 164, 17)
	gfx.setColor(W)
	gfx.drawLine(x, 111, 400, 111)
	gfx.drawLine(x, 127, 400, 127)
	local label
	if P.mode == "note" then label = "NOTES"
	elseif P.d == "daily" then label = "DAILY"
	else label = string.upper(DISTRICT_NAMES[P.d]) .. " " .. P.i end
	Art.text(label, x + 6, 113, Art.fonts.small)
	Art.text(Art.clock(P.time), 396, 113, Art.fonts.small, "right")

	-- the first Village blocks: a coach plate over the column view
	if P.coach then
		local lines = Ui.coachLines(P)
		gfx.setColor(B)
		gfx.fillRect(x, 129, 164, 111)
		gfx.setColor(W)
		gfx.drawRoundRect(x + 3, 133, 158, 103, 6)
		for k, line in ipairs(lines) do Art.text(line, x + 10, 140 + (k - 1) * 16, Art.fonts.small) end
	end
	if P.confirm then
		gfx.setColor(B)
		gfx.fillRoundRect(110, 86, 180, 68, 8)
		gfx.setColor(W)
		gfx.setLineWidth(2)
		gfx.drawRoundRect(110, 86, 180, 68, 8)
		gfx.setLineWidth(1)
		Art.text("Clear the block?", 200, 96, Art.fonts.bold, "center")
		Art.text("A clear   B keep", 200, 124, Art.fonts.bold, "center")
	end
end

-- coach lines: short enough for the 164 px panel in the small font
Ui.COACH = {
	{ "A clue counts towers", "seen from it. Tall", "hides short.", "", "Crank to build up." },
	{ "Each height once per", "row and column.", "", "The skylines above", "show what each sees." },
	{ "Struck clue: done.", "Crossed clue: wrong.", "B: pencil notes.", "Menu: hint, leave.", "", "Build the block!" },
}

-- plate 1 explains the ringed clue on this very block
function Ui.coachLines(P)
	local lines = Ui.COACH[P.coach]
	if P.coach ~= 1 or not P.coachSlot then return lines end
	local n, clue = P.B.n, P.B.clues[P.coachSlot]
	local out = { lines[1], lines[2], lines[3], "" }
	if clue == n then
		local rise = {}
		for v = 1, n do rise[v] = tostring(v) end
		out[5] = "Ringed " .. n .. " sees all " .. n .. ":"
		out[6] = "they rise " .. table.concat(rise, " ") .. "."
	else
		out[5] = "Ringed 1 sees one:"
		out[6] = "the " .. n .. " stands by it."
	end
	return out
end

-- ------------------------------------------------------------------ solved

function Ui.solved(G)
	local P = G.play
	local Bd = P.B
	local n = Bd.n
	local t = G.t
	local beat = Const.BEAT_BUILD
	local built = n * n * beat
	-- towers go up back to front, one beat each
	local rise = {}
	local k = 0
	for s = 0, 2 * n - 2 do
		for i = 0, n - 1 do
			local j = s - i
			if j >= 0 and j < n then
				local cell = i * n + j + 1
				rise[cell] = math.max(0, math.min(1, (t - k * beat) / (beat * 3)))
				k = k + 1
			end
		end
	end
	local nightT = math.max(0, math.min(1, (t - built) / Const.BEAT_NIGHT))
	Art.sky(t, math.floor(nightT * 40))
	if nightT > 0 then Art.moon(26, 24, math.floor(4 + 8 * nightT)) end
	local geom = Art.cityGeom(n, 128, 18, 236, 214)
	Art.city(Bd, geom, rise, math.floor(nightT * 4) / 4)

	-- the stamp: BUILT, time, stars
	local st = t - built - Const.BEAT_NIGHT
	local x = 264
	if st > 0 then
		local drop = math.max(0, 1 - st / 0.2)
		Art.text("BUILT", x, 30 - math.floor(drop * 20), Art.fonts.big)
		gfx.setColor(W)
		gfx.fillRect(x, 64, 124, 2)
	end
	if st > 0.25 then
		Art.text(Art.clock(P.secs or P.time), x, 74, Art.fonts.big)
		Art.text("par " .. Art.clock(P.B.p.par), x, 110, Art.fonts.bold)
	end
	for s = 1, 3 do
		local at = 0.45 + (s - 1) * 0.18
		local cx = x + 14 + (s - 1) * 36
		if st > at then
			local pop = math.max(0, 1 - (st - at) / 0.15)
			Art.starSlot(cx, 150, 13 + math.floor(pop * 6), s <= P.stars)
		end
	end
	if st > 1 then
		if P.newBest then Art.text("new best", x, 176, Art.fonts.bold) end
		if (t * 1.5) % 2 < 1.4 then
			local more = P.d ~= "daily" and P.i < #Districts[P.d].puzzles
			Art.text(more and "A next block" or "A done", x, 214, Art.fonts.bold)
		end
	end
end
