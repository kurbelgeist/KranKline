-- test_model.lua: the rules core, no stub.  lua tests/test_model.lua
dofile("tests/load.lua")
local passes, fails = 0, 0
local function ok(c, m) if c then passes = passes + 1 else fails = fails + 1; print("FAIL: " .. m) end end

-- content shape
ok(#Districts == 4, "four districts")
local sizes = { 4, 5, 6, 7 }
local total = 0
for d, D in ipairs(Districts) do
	ok(D.n == sizes[d], D.name .. " size")
	for i, p in ipairs(D.puzzles) do
		total = total + 1
		ok(p.n == D.n and #p.sol == p.n * p.n and #p.clues == 4 * p.n, D.name .. " #" .. i .. " shape")
	end
end
ok(total == 114 and #Daily == 120, "114 district blocks and 120 dailies")

-- round trip, cross-checked against the Python compiler: every stored clue is
-- what the Lua visibility rule sees on the stored solution, and the stored
-- solution passes Board.solved
local function every(f)
	for _, D in ipairs(Districts) do for _, p in ipairs(D.puzzles) do f(p) end end
	for _, p in ipairs(Daily) do f(p) end
end
local bad, unsolved, orderBad = 0, 0, 0
every(function(p)
	local B = Board.new(p)
	for i = 1, p.n * p.n do B.h[i] = B.sol[i] end
	for s = 1, 4 * p.n do
		local seen = Board.seen(B, s)
		if B.clues[s] > 0 and seen ~= B.clues[s] then bad = bad + 1 end
	end
	if not Board.solved(B) then unsolved = unsolved + 1 end
	local covered = {}
	for _, c in ipairs(B.order) do covered[c] = true end
	for i = 1, p.n * p.n do if not covered[i] and not B.given[i] then orderBad = orderBad + 1 end end
end)
ok(bad == 0, "Lua sees the same clues as Python on every solution (" .. bad .. " off)")
ok(unsolved == 0, "every stored solution passes Board.solved")
ok(orderBad == 0, "the hint order covers every lot that is not pre-built")

-- the dial
local p = Districts[1].puzzles[1]
local B = Board.new(p)
local n = B.n
local free
for i = 1, n * n do if not B.given[i] then free = i break end end
ok(Board.step(B, free, 1) == 1 or B.given[free], "an empty lot steps up to 1 when nothing blocks it")
local r, c = Board.rc(B, free)
-- put a 1 elsewhere in the row: the dial must skip it
local other = Board.cell(B, r, c == 1 and 2 or 1)
if not B.given[other] then
	B.h[other] = 1
	ok(Board.step(B, free, 1) == 2, "the dial skips a height the row already holds")
	B.h[other] = 0
end
B.h[free] = n
ok(Board.step(B, free, 1) == nil, "the dial refuses above the tallest")
B.h[free] = 0
ok(Board.step(B, free, -1) == nil, "the dial refuses below an empty lot")
B.h[free] = 0

-- givens never move
local G0 = Board.new(Districts[4].puzzles[1])
local gcell
for i = 1, 49 do if G0.given[i] then gcell = i break end end
ok(gcell and Board.step(G0, gcell, 1) == nil and not Board.set(G0, gcell, 1), "a pre-built tower cannot be changed")

-- line states
local L = Board.new(p)
for i = 1, n * n do L.h[i] = L.sol[i] end
ok(Board.lineState(L, 1) == (L.clues[1] > 0 and "ok" or "ok"), "a solved line reads ok")
-- swap two towers in row 1 -> a clue should break or Latin breaks
L.h[1], L.h[2] = L.h[2], L.h[1]
ok(not Board.solved(L), "a swapped pair is not solved")

-- Kai's screenshot (Village 1): row 1 built 4 3 2 1 under a left clue of 4
local K = Board.new(Districts[1].puzzles[1])
for c = 1, 4 do K.h[c] = 5 - c end
ok(Board.lineState(K, 9) == "bad" and Board.lineState(K, 13) == "bad", "a reversed full row reads bad from both ends")
-- column 4 holding 1 on top under a top clue of 1 is dead before it is full
local D1 = Board.new(Districts[1].puzzles[1])
D1.h[4] = 1
ok(Board.lineState(D1, 4) == "dead", "a 1 clue facing a short tower is dead at once")
ok(Board.wrong("dead") and Board.wrong("bad") and not Board.wrong("open"), "wrong covers bad and dead")
D1.h[4] = 4
ok(Board.lineState(D1, 4) == "ok" or Board.lineState(D1, 4) == "open", "the right tower keeps it alive")
-- left clue 4 with a 4 at the near end: dead; with a 1 there: open
local D2 = Board.new(Districts[1].puzzles[1])
D2.h[1] = 4
ok(Board.lineState(D2, 9) == "dead", "a 4 next to a clue of 4 is dead")
D2.h[1] = 1
ok(Board.lineState(D2, 9) == "open", "a 1 next to a clue of 4 is open")
-- "dead" never fires on the way to any shipped solution: build every block in
-- proof order and check no clue goes wrong on the way
local falseAlarm = 0
for _, Dd in ipairs(Districts) do
	for _, pz in ipairs(Dd.puzzles) do
		local W = Board.new(pz)
		for _, cell in ipairs(W.order) do
			W.h[cell] = W.sol[cell]
			for s = 1, 4 * W.n do if Board.wrong(Board.lineState(W, s)) then falseAlarm = falseAlarm + 1 end end
		end
	end
end
ok(falseAlarm == 0, "no clue reads wrong while building any shipped solution (" .. falseAlarm .. ")")

-- hints walk the proof and fix wrong towers in the way
local H = Board.new(Districts[2].puzzles[5])
local steps = 0
while Board.hintCell(H) and steps < 100 do Board.applyHint(H, Board.hintCell(H)); steps = steps + 1 end
ok(Board.solved(H), "applying every hint solves the block")
local W = Board.new(Districts[2].puzzles[5])
local first = W.order[1]
local fr, fc = Board.rc(W, first)
local v = W.sol[first]
-- plant the right height in the wrong place on the same row
for k = 1, W.n do
	local o = Board.cell(W, fr, k)
	if o ~= first and not W.given[o] then W.h[o] = v; break end
end
local cleared = Board.applyHint(W, first)
ok(#cleared >= 1 and W.h[first] == v, "a hint knocks down a wrong tower holding its height")

-- notes
local N = Board.new(p)
ok(Board.toggleNote(N, free, 3) == true and Board.hasNote(N, free, 3), "a note toggles on")
ok(Board.toggleNote(N, free, 3) == false, "and off")

-- difficulty climbs within a district (the compiler guarantees it; check it arrived)
for _, D in ipairs(Districts) do
	local prev = -1
	local up = true
	for _, q in ipairs(D.puzzles) do if q.grade < prev then up = false end; prev = q.grade end
	ok(up, D.name .. " grades never go down")
end

print(passes .. " passed, " .. fails .. " failed")
os.exit(fails == 0 and 0 or 1)
