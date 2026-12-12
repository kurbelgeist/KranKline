-- game.lua: the controller. Plain Lua: Game.tick(G, input, dt) -> events.
--
-- States: title (attract: the pilot builds a real block), select (tabs:
-- Daily, four districts, Feats), play, solved (the city ceremony).
-- input = { crank = degrees this frame, up/down/left/right = held,
--           upP/downP/leftP/rightP/a/b/any = pressed this frame,
--           hint/restart = system-menu requests }
-- main.lua owns sound and motion: every event here has exactly one owner there.

Game = {}

local TABS <const> = { "daily", 1, 2, 3, 4, "feats" }
Game.TABS = TABS

local function ev(evs, kind, t)
	t = t or {}
	t.kind = kind
	evs[#evs + 1] = t
	return t
end

local function key(d, i) return d .. ":" .. i end

function Game.new(opts)
	opts = opts or {}
	local save = opts.save or {}
	save.solved = save.solved or {}
	save.daily = save.daily or { last = -1, streak = 0, best = 0 }
	save.feats = save.feats or {}
	save.floors = save.floors or 0
	local G = {
		state = "title", t = 0, save = save, day = opts.day or 0,
		preset = opts.preset or Const.PRESET_DEFAULT,
		tab = 2, focus = "lots", lots = { 1, 1, 1, 1 }, featCursor = 1, selAcc = 0,
		demoIdx = 0, rep = {},
	}
	Game.newDemo(G)
	return G
end

function Game.setPreset(G, name) if Const.PRESETS[name] then G.preset = name end end
function Game.setDay(G, day) G.day = day end

-- ---------------------------------------------------------------- progress

function Game.record(G, d, i) return G.save.solved[key(d, i)] end

function Game.solvedIn(G, d)
	local k = 0
	for i = 1, #Districts[d].puzzles do if G.save.solved[key(d, i)] then k = k + 1 end end
	return k
end

function Game.isOpen(G, d, i) return i <= Game.solvedIn(G, d) + Const.UNLOCK_AHEAD end

function Game.totalSolved(G)
	local k = 0
	for _ in pairs(G.save.solved) do k = k + 1 end
	return k
end

function Game.dailyPuzzle(G) return Daily[G.day % #Daily + 1] end
function Game.dailyDone(G) return G.save.daily.last == G.day end

-- ---------------------------------------------------------------- demo

-- the attract title builds real blocks, tower by tower, in proof order
function Game.newDemo(G)
	G.demoIdx = G.demoIdx % 12 + 1
	local d = 2 + (G.demoIdx % 2)                 -- Town and City blocks
	local p = Districts[d].puzzles[(G.demoIdx * 7) % #Districts[d].puzzles + 1]
	local B = Board.new(p)
	G.demo = { B = B, k = 0, t = 0, rise = {}, hold = 0 }
end

local function tickDemo(G, dt)
	local D = G.demo
	D.t = D.t + dt
	for cell, v in pairs(D.rise) do D.rise[cell] = math.min(1, v + dt * 3) end
	if D.k < #D.B.order then
		if D.t > 0.28 then
			D.t = 0
			D.k = D.k + 1
			local cell = D.B.order[D.k]
			D.B.h[cell] = D.B.sol[cell]
			D.rise[cell] = 0
			D.last = cell
		end
	else
		D.hold = D.hold + dt
		if D.hold > 4 then Game.newDemo(G) end
	end
end

-- ---------------------------------------------------------------- play

function Game.start(G, evs, d, i)
	local p
	if d == "daily" then p = Game.dailyPuzzle(G) else p = Districts[d].puzzles[i] end
	local B = Board.new(p)
	local c = (B.n + 1) // 2
	G.play = {
		B = B, d = d, i = i, r = c, c = c, mode = "build", acc = 0, note = 1,
		time = 0, hints = 0, flash = {}, lines = {}, floors = 0,
	}
	for s = 1, 4 * B.n do G.play.lines[s] = Board.lineState(B, s) end
	G.state, G.t = "play", 0
	ev(evs, "state", { state = "play" })
	ev(evs, "start", { n = B.n })
end

local function cursorCell(P) return Board.cell(P.B, P.r, P.c) end

local function dirs(G, inp, dt)
	-- pressed edges plus held auto-repeat, one move per frame at most
	local out = {}
	for _, d in ipairs({ "up", "down", "left", "right" }) do
		if inp[d .. "P"] then
			out[d] = true
			G.rep[d] = -Const.REPEAT_DELAY
		elseif inp[d] then
			G.rep[d] = (G.rep[d] or 0) + dt
			if G.rep[d] >= Const.REPEAT_EVERY then
				G.rep[d] = 0
				out[d] = true
			end
		else
			G.rep[d] = nil
		end
	end
	return out
end

local function checkLines(G, evs, cell)
	local P = G.play
	local B = P.B
	for _, s in ipairs({ Board.slotsOf(B, cell) }) do
		local st = Board.lineState(B, s)
		if st ~= P.lines[s] then
			P.lines[s] = st
			if B.clues[s] > 0 and st == "ok" then ev(evs, "line_ok", { slot = s, tier = 2 })
			elseif st == "bad" then ev(evs, "line_bad", { slot = s }) end
		end
	end
end

local function award(G, evs, id)
	if G.save.feats[id] then return end
	G.save.feats[id] = true
	for _, f in ipairs(Const.FEATS) do
		if f.id == id then ev(evs, "feat", { id = id, name = f.name }) end
	end
end

local function finish(G, evs)
	local P = G.play
	local stars = 1
	if P.hints == 0 then
		stars = 2
		if P.time <= P.B.p.par then stars = 3 end
	end
	P.stars = stars
	local s = G.save
	local secs = math.floor(P.time + 0.5)
	P.secs = secs
	if P.d == "daily" then
		local D = s.daily
		if D.last ~= G.day then
			D.streak = (D.last == G.day - 1) and D.streak + 1 or 1
			D.last = G.day
		end
		P.newBest = D.best == 0 or secs < D.best
		if P.newBest then D.best = secs end
		award(G, evs, "daily")
		if D.streak >= 7 then award(G, evs, "streak_7") end
	else
		local k = key(P.d, P.i)
		local old = s.solved[k]
		P.newBest = not old or secs < old.t
		s.solved[k] = { t = old and math.min(old.t, secs) or secs, s = math.max(old and old.s or 0, stars) }
		local ids = { "village", "town", "city", "metro" }
		if Game.solvedIn(G, P.d) == #Districts[P.d].puzzles then award(G, evs, ids[P.d]) end
		if P.d == 4 then
			award(G, evs, "first_metro")
			if P.hints == 0 then award(G, evs, "no_hint_metro") end
		end
		if P.d == 3 and secs <= 150 then award(G, evs, "fast_city") end
		local three = 0
		for _, r in pairs(s.solved) do if r.s >= 3 then three = three + 1 end end
		if three >= 10 then award(G, evs, "stars_10") end
		if Game.totalSolved(G) >= 100 then award(G, evs, "skyline") end
	end
	award(G, evs, "first_lot")
	G.state, G.t = "solved", 0
	ev(evs, "solved", { tier = 3, stars = stars, n = P.B.n })
	ev(evs, "state", { state = "solved" })
	ev(evs, "save")
end

local function afterChange(G, evs, cell)
	checkLines(G, evs, cell)
	if Board.solved(G.play.B) then finish(G, evs) end
end

local function tickPlay(G, inp, dt, evs)
	local P = G.play
	local B = P.B
	P.time = P.time + dt
	for cell, v in pairs(P.flash) do
		P.flash[cell] = v - dt
		if P.flash[cell] <= 0 then P.flash[cell] = nil end
	end

	if inp.restart then
		Board.reset(B)
		for s = 1, 4 * B.n do P.lines[s] = Board.lineState(B, s) end
		P.time, P.acc = 0, 0
		ev(evs, "restart")
		return
	end
	if inp.hint then
		local cell = Board.hintCell(B)
		if cell then
			local cleared = Board.applyHint(B, cell)
			P.hints = P.hints + 1
			P.flash[cell] = 1.2
			P.r, P.c = Board.rc(B, cell)
			P.acc = 0
			ev(evs, "hint", { cell = cell, cleared = #cleared })
			for _, o in ipairs(cleared) do checkLines(G, evs, o) end
			afterChange(G, evs, cell)
			if G.state ~= "play" then return end
		end
	end

	-- the d-pad moves the crane; moving spends any half-turned residue (SKILL §10)
	local mv = dirs(G, inp, dt)
	local n = B.n
	local moved = false
	if mv.up and P.r > 1 then P.r, moved = P.r - 1, true end
	if mv.down and P.r < n then P.r, moved = P.r + 1, true end
	if mv.left and P.c > 1 then P.c, moved = P.c - 1, true end
	if mv.right and P.c < n then P.c, moved = P.c + 1, true end
	if moved then
		P.acc = 0
		ev(evs, "move")
	elseif mv.up or mv.down or mv.left or mv.right then
		ev(evs, "edge")
	end

	local cell = cursorCell(P)
	if inp.b then
		P.mode = P.mode == "build" and "note" or "build"
		P.acc = 0
		ev(evs, "mode", { mode = P.mode })
	end

	if P.mode == "note" then
		P.acc = P.acc + (inp.crank or 0)
		local step = Const.NOTE_STEP
		while P.acc >= step do
			P.acc = P.acc - step
			if P.note < n then P.note = P.note + 1; ev(evs, "notepick", { v = P.note }) else P.acc = 0 end
		end
		while P.acc <= -step do
			P.acc = P.acc + step
			if P.note > 1 then P.note = P.note - 1; ev(evs, "notepick", { v = P.note }) else P.acc = 0 end
		end
		if inp.a then
			if B.h[cell] == 0 then
				local on = Board.toggleNote(B, cell, P.note)
				ev(evs, "note", { on = on, v = P.note })
			else
				ev(evs, "refuse", { cell = cell })
			end
		end
		return
	end

	-- build mode: the crank raises and lowers the tower, one floor per detent;
	-- the dial skips heights the row or column already holds, and refuses at the ends
	local step = Const.PRESETS[G.preset]
	P.acc = P.acc + (inp.crank or 0)
	while P.acc >= step or P.acc <= -step do
		local dir = P.acc > 0 and 1 or -1
		P.acc = P.acc - dir * step
		local v = Board.step(B, cell, dir)
		if v then
			Board.set(B, cell, v)
			B.notes[cell] = 0
			if dir > 0 then
				P.floors = P.floors + 1
				G.save.floors = G.save.floors + 1
				if G.save.floors >= 1000 then award(G, evs, "floors") end
			end
			ev(evs, "floor", { h = v, dir = dir, n = n, tier = 1, cell = cell })
			afterChange(G, evs, cell)
			if G.state ~= "play" then return end
		else
			P.acc = 0
			ev(evs, "refuse", { cell = cell, given = B.given[cell] })
			break
		end
	end
	-- with the crank docked, A raises one step and wraps to an empty lot
	if inp.a then
		local v = Board.step(B, cell, 1)
		if v == nil and not B.given[cell] then v = 0 end
		if v and Board.set(B, cell, v) then
			ev(evs, "floor", { h = v, dir = 1, n = n, tier = 1, cell = cell })
			afterChange(G, evs, cell)
		else
			ev(evs, "refuse", { cell = cell, given = true })
		end
	end
end

-- the fraction of a detent the crank has travelled, for the rising animation
function Game.dialFraction(G)
	local P = G.play
	if not P or P.mode ~= "build" then return 0 end
	return P.acc / Const.PRESETS[G.preset]
end

-- ---------------------------------------------------------------- select

local function tickSelect(G, inp, dt, evs)
	local mv = dirs(G, inp, dt)
	local tab = TABS[G.tab]
	if G.focus == "tabs" then
		G.selAcc = G.selAcc + (inp.crank or 0)
		local turn = 0
		if mv.left or G.selAcc <= -Const.SELECT_STEP * 2 then turn = -1 end
		if mv.right or G.selAcc >= Const.SELECT_STEP * 2 then turn = 1 end
		if turn ~= 0 then
			G.selAcc = 0
			local t = G.tab + turn
			if t >= 1 and t <= #TABS then G.tab = t; ev(evs, "tab", { tab = t }) else ev(evs, "edge") end
		end
		if inp.a or mv.down then
			if TABS[G.tab] == "daily" and inp.a then
				Game.start(G, evs, "daily", 0)
			else
				G.focus = "lots"
				ev(evs, "focus")
			end
		elseif inp.b then
			G.state = "title"
			ev(evs, "state", { state = "title" })
		end
		return
	end
	-- focus on the lots (or the daily lot, or the feat list)
	if inp.b or (mv.up and (tab == "daily" or (type(tab) == "number" and G.lots[tab] <= 6) or (tab == "feats" and G.featCursor <= 5))) then
		G.focus = "tabs"
		G.selAcc = 0
		ev(evs, "focus")
		return
	end
	if tab == "daily" then
		if inp.a then Game.start(G, evs, "daily", 0) end
		return
	end
	if tab == "feats" then
		local n = #Const.FEATS
		local f = G.featCursor
		G.selAcc = G.selAcc + (inp.crank or 0)
		if mv.right or G.selAcc >= Const.SELECT_STEP then f = f + 1; G.selAcc = 0 end
		if mv.left or G.selAcc <= -Const.SELECT_STEP then f = f - 1; G.selAcc = 0 end
		if mv.down then f = f + 5 end
		if mv.up then f = f - 5 end
		f = math.max(1, math.min(n, f))
		if f ~= G.featCursor then G.featCursor = f; ev(evs, "lot") end
		return
	end
	local d = tab
	local count = #Districts[d].puzzles
	local i = G.lots[d]
	G.selAcc = G.selAcc + (inp.crank or 0)
	if mv.right or G.selAcc >= Const.SELECT_STEP then i = i + 1; G.selAcc = 0 end
	if mv.left or G.selAcc <= -Const.SELECT_STEP then i = i - 1; G.selAcc = 0 end
	if mv.down then i = i + 6 end
	if mv.up then i = i - 6 end
	i = math.max(1, math.min(count, i))
	if i ~= G.lots[d] then G.lots[d] = i; ev(evs, "lot") end
	if inp.a then
		if Game.isOpen(G, d, i) then Game.start(G, evs, d, i) else ev(evs, "locked") end
	end
end

-- ---------------------------------------------------------------- solved

-- the ceremony's length depends on the block size
function Game.ceremonyEnd(G)
	local n = G.play.B.n
	return n * n * Const.BEAT_BUILD + Const.BEAT_NIGHT + Const.BEAT_STAMP
end

local function tickSolved(G, inp, dt, evs)
	local endT = Game.ceremonyEnd(G)
	local n = G.play.B.n
	local before = G.t - dt
	-- beats: towers rise, the lights come on, the stamp lands
	local built = math.min(n * n, math.floor(G.t / Const.BEAT_BUILD))
	local was = math.min(n * n, math.max(0, math.floor(before / Const.BEAT_BUILD)))
	if built > was then ev(evs, "rise", { k = built, n = n }) end
	local night = n * n * Const.BEAT_BUILD + Const.BEAT_NIGHT * 0.5
	if before < night and G.t >= night then ev(evs, "night") end
	local stamp = n * n * Const.BEAT_BUILD + Const.BEAT_NIGHT
	if before < stamp and G.t >= stamp then ev(evs, "stamp", { stars = G.play.stars }) end
	if inp.a or inp.b then
		if G.t < endT then
			if G.t > Const.CEREMONY_MIN or inp.b then G.t = endT end
			return
		end
		local P = G.play
		if inp.a and P.d ~= "daily" and P.i < #Districts[P.d].puzzles then
			G.lots[P.d] = P.i + 1
			Game.start(G, evs, P.d, P.i + 1)
		else
			G.state, G.focus = "select", "lots"
			if P.d ~= "daily" then G.lots[P.d] = math.min(#Districts[P.d].puzzles, P.i + 1) end
			ev(evs, "state", { state = "select" })
		end
	end
end

-- ---------------------------------------------------------------- tick

function Game.tick(G, inp, dt)
	local evs = {}
	G.t = G.t + dt
	if G.state == "title" then
		tickDemo(G, dt)
		if inp.any or math.abs(inp.crank or 0) > 20 then
			G.state, G.t, G.focus = "select", 0, "lots"
			local w = -Const.REPEAT_DELAY
			G.rep = { up = w, down = w, left = w, right = w } -- the start press is not a move
			ev(evs, "state", { state = "select" })
		end
	elseif G.state == "select" then
		tickSelect(G, inp, dt, evs)
	elseif G.state == "play" then
		tickPlay(G, inp, dt, evs)
	elseif G.state == "solved" then
		tickSolved(G, inp, dt, evs)
	end
	return evs
end
