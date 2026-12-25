-- test_game.lua: the real controller through Game.tick, no stub.  lua tests/test_game.lua
dofile("tests/load.lua")
local passes, fails = 0, 0
local function ok(c, m) if c then passes = passes + 1 else fails = fails + 1; print("FAIL: " .. m) end end
local DT = 1 / 30
local function step(G, inp) return Game.tick(G, inp or { crank = 0 }, DT) end
local function has(evs, k) for _, e in ipairs(evs) do if e.kind == k then return e end end end

local G = Game.new({ day = 20000 })
ok(G.state == "title", "boots to the title")
for _ = 1, 200 do step(G) end
ok(G.demo.k > 0, "the attract title builds towers on its own")
step(G, { crank = 0, any = true, a = true })
ok(G.state == "select" and G.tab == 2 and G.focus == "lots", "a press goes to the Village lots")

-- locked lots refuse
G.lots[1] = 5
local e = step(G, { crank = 0, a = true })
ok(has(e, "locked") and G.state == "select", "lot 5 is locked before anything is solved")
G.lots[1] = 1
step(G, { crank = 0, a = true })
ok(G.state == "play" and G.play.B.n == 4, "lot 1 starts a 4x4 block")

-- crank raises the cursor's tower, detent by detent
local P = G.play
local cell = Board.cell(P.B, P.r, P.c)
if P.B.given[cell] then step(G, { crank = 0, rightP = true }); cell = Board.cell(P.B, P.r, P.c) end
local before = P.B.h[cell]
local evs = step(G, { crank = Const.PRESETS[G.preset] + 1 })
ok(P.B.h[cell] ~= before and has(evs, "floor"), "one detent of crank builds a floor")
step(G, { crank = -(Const.PRESETS[G.preset] + 1) })
ok(P.B.h[cell] == before, "cranking back takes it down")
evs = step(G, { crank = -200 })
ok(has(evs, "refuse") and P.B.h[cell] == 0 and P.acc == 0, "below empty the dial refuses and drops the residue")

-- moving clears the half-turned residue
step(G, { crank = Const.PRESETS[G.preset] * 0.7 })
ok(P.acc > 0, "residue banks")
step(G, { crank = 0, leftP = true })
step(G, { crank = 0, rightP = true })
ok(P.acc == 0, "moving the crane spends the residue (half-turn bug class)")

-- d-pad auto-repeat
local r0 = P.r
step(G, { crank = 0, downP = true, down = true })
for _ = 1, 30 do step(G, { crank = 0, down = true }) end
ok(P.r == P.B.n, "holding down repeats to the bottom row")

-- notes
step(G, { crank = 0, b = true })
ok(P.mode == "note", "B switches to notes")
local nc = Board.cell(P.B, P.r, P.c)
if P.B.h[nc] == 0 then
	step(G, { crank = Const.NOTE_STEP + 1 })
	step(G, { crank = 0, a = true })
	ok(Board.hasNote(P.B, nc, 2), "crank picks note 2, A pencils it")
end
step(G, { crank = 0, b = true })
ok(P.mode == "build", "B again: back to building")

-- restart and hint from the system menu
step(G, { crank = 0, restart = true })
ok(P.confirm, "restart asks first")
step(G, { crank = 0, a = true })
ok(Board.built(P.B) == 0 or Board.built(P.B) == #P.B.p.giv, "restart clears every built tower")
evs = step(G, { crank = 0, hint = true })
ok(has(evs, "hint") and P.hints == 1, "a hint builds one tower and is counted")

-- the pilot finishes it through the real tick
local pilot = Pilot.new(20, 0.05)
for _ = 1, 3000 do
	if G.state ~= "play" then break end
	step(G, Pilot.input(pilot, G, DT))
end
ok(G.state == "solved", "the pilot finishes a block through Game.tick")
ok(G.play.stars == 1, "a hinted block earns one star")
ok(Game.record(G, 1, 1) and G.save.feats.first_lot, "the record and the first feat are saved")
for _ = 1, 45 do step(G) end
step(G, { crank = 0, a = true })
ok(G.state == "solved" and G.t >= Game.ceremonyEnd(G) - 0.01, "an A after 1.2 s skips to the end of the ceremony")
for _ = 1, 400 do step(G) end
step(G, { crank = 0, a = true })
ok(G.state == "play" and G.play.i == 2, "A after the ceremony starts the next block")

-- tabs: daily and feats; B walks back to the title
G.state, G.focus = "select", "tabs"
G.tab = 1
step(G, { crank = 0, a = true })
ok(G.state == "play" and G.play.d == "daily", "A on the Daily tab starts today's block")
local pilot2 = Pilot.new(25, 0.03)
for _ = 1, 6000 do
	if G.state ~= "play" then break end
	step(G, Pilot.input(pilot2, G, DT))
end
ok(G.state == "solved" and G.play.stars >= 2, "the daily solves without hints")
ok(G.save.daily.last == 20000 and G.save.daily.streak == 1, "the daily streak starts")
Game.setDay(G, 20001)
G.state = "select"; G.focus = "tabs"; G.tab = 1
step(G, { crank = 0, a = true })
for _ = 1, 6000 do
	if G.state ~= "play" then break end
	step(G, Pilot.input(pilot2, G, DT))
end
ok(G.save.daily.streak == 2, "solving the next day's block extends the streak")
G.state, G.focus, G.tab = "select", "tabs", 2
step(G, { crank = 0, b = true })
ok(G.state == "title", "B from the tabs goes to the title")

-- crank on tabs turns them
G.state, G.focus, G.tab = "select", "tabs", 2
step(G, { crank = Const.SELECT_STEP * 2 + 1 })
ok(G.tab == 3, "two lot-steps of crank turn one tab")

-- the daily weekday curve: Monday draws from the easiest band, Sunday the hardest
local mon = 20794 -- 2026-12-07 was a Monday (2026-12-12 = 20799)
ok(Game.weekday(mon) == 0 and Game.weekday(mon + 6) == 6, "weekday from the day number")
ok(Daily[Game.dailyIndex(mon)].grade <= Daily[Game.dailyIndex(mon + 6)].grade, "Sunday's daily is no easier than Monday's")
local seen = {}
for dd = 0, 400 do seen[Game.dailyIndex(dd)] = true end
local cnt = 0
for _ in pairs(seen) do cnt = cnt + 1 end
ok(cnt >= 100, "the daily cycle reaches most of the pool (" .. cnt .. ")")

-- the dial explains a refusal: blockers blink
local G3 = Game.new({ day = 1 })
Game.start(G3, {}, 1, 1)
local P3 = G3.play
local B3 = P3.B
local cell3 = Board.cell(B3, P3.r, P3.c)
local r3, c3 = Board.rc(B3, cell3)
for k = 1, B3.n do local o = Board.cell(B3, r3, k); if o ~= cell3 and not B3.given[o] then B3.h[o] = 0 end end
local other3
for k = 1, B3.n do local o = Board.cell(B3, r3, k); if o ~= cell3 and not B3.given[o] and not other3 then other3 = o end end
if other3 and not B3.given[cell3] then
	B3.h[cell3] = 0
	B3.h[other3] = 1
	-- a skip from 0 past 1 marks the tower holding the 1
	Game.tick(G3, { crank = Const.PRESETS[G3.preset] + 1 }, DT)
	ok(B3.h[cell3] >= 2 and P3.block[other3], "skipping a height blinks the tower that holds it")
end
ok(P3.coach == 1, "Village 1 coaches")
-- plate 1 rings a clue that tells its whole line, and the crane starts next to it
local G4 = Game.new({ day = 5 })
Game.start(G4, {}, 1, 1)
local P4 = G4.play
local B4 = P4.B
ok(P4.coachSlot and (B4.clues[P4.coachSlot] == B4.n or B4.clues[P4.coachSlot] == 1), "plate 1 rings a full-count or a 1 clue")
ok(Board.cell(B4, P4.r, P4.c) == Board.lineCells(B4, P4.coachSlot)[1], "the crane starts on the ringed clue's first lot")
-- building that line wrong reports it once, then building it right moves the coach on
local cells4 = Board.lineCells(B4, P4.coachSlot)
local bads = 0
local function put(cell, v)
	P4.r, P4.c = Board.rc(B4, cell)
	B4.h[cell] = v
	local evs = Game.tick(G4, { crank = 0 }, DT)
	-- tick does not see raw writes; nudge the line check the way a build does
	Game.recheck(G4, evs, cell)
	for _, e in ipairs(evs) do if e.kind == "line_bad" then bads = bads + 1 end end
end
for k, cell in ipairs(cells4) do if not B4.given[cell] then put(cell, B4.n + 1 - B4.sol[cell] > 0 and ((B4.sol[cell] % B4.n) + 1) or 1) end end
ok(bads >= 1, "a wrong ringed line buzzes")
ok(P4.coach == 1, "plate 1 stays while its line is wrong")
for k, cell in ipairs(cells4) do B4.h[cell] = 0 end
for k, cell in ipairs(cells4) do put(cell, B4.sol[cell]) end
ok(P4.coach == 2, "building the ringed line right moves to plate 2")
-- notes along a line drop when a tower of that height goes up
local N3 = Board.new(Districts[2].puzzles[2])
for i = 1, 25 do N3.notes[i] = 31 end
Board.clearNotesAlong(N3, 1, 3)
ok(not Board.hasNote(N3, 2, 3) and not Board.hasNote(N3, 6, 3) and Board.hasNote(N3, 7, 3), "building a 3 clears 3-notes in its row and column only")

-- every unfinished block keeps its own slot; untouched blocks write nothing
local GS = Game.new({ day = 30 })
GS.save.solved["1:1"] = { t = 1, s = 1 }; GS.save.solved["1:2"] = { t = 1, s = 1 }
local function buildOne(G)
	local B = G.play.B
	for c = 1, B.n * B.n do if not B.given[c] and B.h[c] == 0 then B.h[c] = 1; return c end end
end
Game.start(GS, {}, 1, 1)
local c1 = buildOne(GS)
step(GS, { crank = 0, leave = true })
Game.start(GS, {}, 1, 2)
step(GS, { crank = 0, leave = true })
ok(GS.save.wip["1:1"] and not GS.save.wip["1:2"], "leaving an untouched block writes no slot")
Game.start(GS, {}, 1, 2)
buildOne(GS)
step(GS, { crank = 0, leave = true })
Game.start(GS, {}, 1, 1)
ok(GS.play.resumed and GS.play.B.h[c1] == 1, "starting another block does not wipe the first one's slot")
local slots = 0
for _ in pairs(GS.save.wip) do slots = slots + 1 end
ok(slots == 2 and Game.inProgress(GS, 1, 1) and Game.inProgress(GS, 1, 2), "two blocks in progress, two slots")
step(GS, { crank = 0, leave = true })
for k = 1, Game.WIP_MAX + 2 do
	GS.save.wip["4:" .. k] = { h = "1", notes = "0", time = 0, hints = 0, seq = 0 }
end
Game.start(GS, {}, 1, 1)
Game.snapshot(GS)
slots = 0
for _ in pairs(GS.save.wip) do slots = slots + 1 end
ok(slots == Game.WIP_MAX and GS.save.wip["1:1"], "at most WIP_MAX slots, the oldest go first")
-- solving drops only that block's slot
local pilotS = Pilot.new(20, 0.05)
for _ = 1, 3000 do
	if GS.state ~= "play" then break end
	step(GS, Pilot.input(pilotS, GS, DT))
end
local left = 0
for _ in pairs(GS.save.wip) do left = left + 1 end
ok(GS.state == "solved" and not GS.save.wip["1:1"] and left == Game.WIP_MAX - 1, "solving drops only that block's slot")

-- a hint taken and its tower cranked down again still counts when the block is reopened
local GH = Game.new({ day = 50000 })
Game.start(GH, {}, "daily", 0)
step(GH, { crank = 0, hint = true })
for c = 1, GH.play.B.n * GH.play.B.n do
	if not GH.play.B.given[c] then GH.play.B.h[c] = 0 end
end
step(GH, { crank = 0, leave = true })
ok(GH.save.wip["daily:50000"] and GH.save.wip["daily:50000"].hints == 1, "an emptied block keeps its slot while it holds a hint")
Game.start(GH, {}, "daily", 0)
ok(GH.play.hints == 1, "the hint is still counted when the emptied block is reopened")

-- a daily left open across midnight belongs to the day it was drawn for
local GM = Game.new({ day = 40000 })
Game.start(GM, {}, "daily", 0)
buildOne(GM)
Game.setDay(GM, 40001) -- gameWillResume re-reads the date after midnight
Game.snapshot(GM)
ok(GM.save.wip["daily:40000"] and not GM.save.wip["daily:40001"], "the daily snapshot keeps the day it was started for")
local pilotM = Pilot.new(25, 0.03)
for _ = 1, 6000 do
	if GM.state ~= "play" then break end
	step(GM, Pilot.input(pilotM, GM, DT))
end
ok(GM.state == "solved" and GM.save.daily.last == 40000 and not GM.save.wip["daily:40000"], "a daily finished after midnight counts for its own day")

-- the select screen never banks crank residue across a focus change or a d-pad move
local GR = Game.new({ day = 5 })
step(GR, { crank = 0, any = true, a = true })
GR.focus, GR.tab = "tabs", 2
step(GR, { crank = Const.SELECT_STEP * 1.5 })
ok(GR.selAcc ~= 0, "residue banks on the tabs")
step(GR, { crank = 0, downP = true })
ok(GR.focus == "lots" and GR.selAcc == 0, "returning focus to the lots spends the residue")
step(GR, { crank = Const.SELECT_STEP * 0.8 })
step(GR, { crank = 0, downP = true })
ok(GR.selAcc == 0, "a d-pad move spends the residue")
local lot = GR.lots[1]
step(GR, { crank = Const.SELECT_STEP * 0.3 })
ok(GR.lots[1] == lot, "a small turn after the move does not jump a lot")

-- randomized input never errors, in every state (SKILL §5)
math.randomseed(7)
local keys = { "upP", "downP", "leftP", "rightP", "a", "b", "up", "down", "left", "right", "any" }
local G2 = Game.new({ day = 5 })
local okRun = true
for f = 1, 20000 do
	local inp = { crank = (math.random() - 0.5) * 120 }
	for _, k in ipairs(keys) do if math.random() < 0.06 then inp[k] = true end end
	if math.random() < 0.002 then inp.hint = true end
	if math.random() < 0.0005 then inp.restart = true end
	if math.random() < 0.0005 then inp.leave = true end
	local good, err = pcall(Game.tick, G2, inp, DT)
	if not good then okRun = false; print(err); break end
end
ok(okRun, "20000 frames of random input never error")

-- the cursor opens on the first unsolved puzzle; only an unaided first solve sets the daily best
do
	local GF = Game.new({ day = 500, save = { solved = { ["1:1"] = { s = 1, t = 9 }, ["1:2"] = { s = 1, t = 9 } } } })
	ok(GF.lots[1] == 3 and GF.lots[2] == 1, "the first unsolved puzzle is preselected")
	local function daily(best, last)
		local GD = Game.new({ day = 500 })
		GD.save.daily.best, GD.save.daily.last = best, last
		Game.start(GD, {}, "daily", 0)
		for _ = 1, 400 do
			if GD.state ~= "play" then break end
			Game.tick(GD, { crank = 0, hint = true }, 1 / 30)
		end
		return GD
	end
	local GD = daily(300, 499)
	ok(GD.state == "solved" and GD.save.daily.best == 300 and not GD.play.newBest, "a hinted daily keeps the old best")
	ok(GD.save.daily.last == 500, "but counts for the streak")
end

-- a clue under a moving tower has no verdict; leaving at once still drops the notes
do
	local GL = Game.new({ day = 1 })
	Game.start(GL, {}, 1, 3)
	local PL = GL.play
	local cell = Board.cell(PL.B, PL.r, PL.c)
	for c = 1, PL.B.n * PL.B.n do if not PL.B.given[c] then PL.B.notes[c] = 255 end end
	for _, sl in ipairs({ Board.slotsOf(PL.B, cell) }) do PL.lines[sl] = "ok" end
	step(GL, { crank = Const.PRESETS[GL.preset] + 1 })
	local settled = true
	for _, sl in ipairs({ Board.slotsOf(PL.B, cell) }) do if PL.lines[sl] ~= "open" then settled = false end end
	ok(PL.B.h[cell] > 0 and settled, "a moving tower clears the old verdict")
	Game.snapshot(GL)
	ok(PL.B.notes[cell] == 0, "leaving at once still drops the notes under the tower")
end

print(passes .. " passed, " .. fails .. " failed")
os.exit(fails == 0 and 0 or 1)
