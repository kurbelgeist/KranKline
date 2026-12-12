-- model/board.lua: the rules of one block. Plain Lua, no playdate.
--
-- Cells are row-major, 1-based: cell = (r - 1) * n + c. Clue slots, 1-based:
-- top 1..n (column c), bottom n+1..2n, left 2n+1..3n (row r), right 3n+1..4n.
-- Heights are 0 (empty lot) or 1..n.

Board = {}

local ALPHA <const> = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
local function decode(ch) return (ALPHA:find(ch, 1, true)) end -- 1-based cell

function Board.new(p)
	local n = p.n
	local B = { n = n, p = p, h = {}, notes = {}, given = {}, sol = {}, clues = {}, order = {} }
	for i = 1, n * n do
		B.sol[i] = tonumber(p.sol:sub(i, i))
		B.h[i] = 0
		B.notes[i] = 0
	end
	for i = 1, 4 * n do B.clues[i] = tonumber(p.clues:sub(i, i)) end
	for k = 1, #p.giv do
		local c = decode(p.giv:sub(k, k))
		B.given[c] = true
		B.h[c] = B.sol[c]
	end
	for k = 1, #p.order do B.order[k] = decode(p.order:sub(k, k)) end
	return B
end

function Board.rc(B, cell) return (cell - 1) // B.n + 1, (cell - 1) % B.n + 1 end
function Board.cell(B, r, c) return (r - 1) * B.n + c end

-- the cells a clue looks along, nearest first
function Board.lineCells(B, slot)
	local n, out = B.n, {}
	local side, k = (slot - 1) // n, (slot - 1) % n + 1
	for i = 1, n do
		if side == 0 then out[i] = (i - 1) * n + k           -- top, looking down column k
		elseif side == 1 then out[i] = (n - i) * n + k       -- bottom, looking up
		elseif side == 2 then out[i] = (k - 1) * n + i       -- left, looking right along row k
		else out[i] = (k - 1) * n + (n - i + 1) end          -- right, looking left
	end
	return out
end

-- the four clue slots on a cell's row and column: top, bottom, left, right
function Board.slotsOf(B, cell)
	local r, c = Board.rc(B, cell)
	local n = B.n
	return c, n + c, 2 * n + r, 3 * n + r
end

-- towers seen from a clue: counts rises among the built towers in the line.
-- full is true when every lot on the line is built.
function Board.seen(B, slot)
	local top, count, full = 0, 0, true
	for _, cell in ipairs(Board.lineCells(B, slot)) do
		local h = B.h[cell]
		if h == 0 then full = false
		elseif h > top then top, count = h, count + 1 end
	end
	return count, full
end

-- can the empty lots of a line still be filled (with the heights the line lacks)
-- so the clue comes true? A depth-first search from the clue side, pruned on
-- the count: too many seen, or too few rises left to reach the clue.
local function reachable(B, slot)
	local n, clue = B.n, B.clues[slot]
	local cells = Board.lineCells(B, slot)
	local hs, mask = {}, (1 << n) - 1
	for k = 1, n do
		hs[k] = B.h[cells[k]]
		if hs[k] > 0 then mask = mask & ~(1 << (hs[k] - 1)) end
	end
	-- memo on (lot, tallest so far, count, heights still free): a line has
	-- at most 7 lots, so the search stays a few hundred states
	local seen = {}
	local function go(k, top, count, free)
		if count > clue then return false end
		if k > n or top == n then return count == clue end
		if count + (n - k + 1) < clue then return false end
		local key = ((k * 8 + top) * 8 + count) * 128 + free
		local m = seen[key]
		if m ~= nil then return m end
		local r = false
		local h = hs[k]
		if h > 0 then
			r = go(k + 1, h > top and h or top, h > top and count + 1 or count, free)
		else
			for v = 1, n do
				local bit = 1 << (v - 1)
				if free & bit ~= 0 then
					if v > top then r = go(k + 1, v, count + 1, free & ~bit)
					else r = go(k + 1, top, count, free & ~bit) end
					if r then break end
				end
			end
		end
		seen[key] = r
		return r
	end
	return go(1, 0, 0, mask)
end

-- "none" (no clue), "open", "ok", "bad" (line full and the count is wrong) or
-- "dead" (not full yet, but no way left to fill it makes the clue true)
function Board.lineState(B, slot)
	local clue = B.clues[slot]
	local count, full = Board.seen(B, slot)
	if clue == 0 then return full and "ok" or "none" end
	if full then return count == clue and "ok" or "bad" end
	if count == 0 then return "open" end
	return reachable(B, slot) and "open" or "dead"
end

-- true for the two states that mean "this clue cannot come true as built"
function Board.wrong(state) return state == "bad" or state == "dead" end

-- heights already standing in a cell's row or column (not counting itself)
local function used(B, cell)
	local n = B.n
	local r, c = Board.rc(B, cell)
	local u = {}
	for k = 1, n do
		local a, b = (r - 1) * n + k, (k - 1) * n + c
		if a ~= cell then u[B.h[a]] = true end
		if b ~= cell then u[B.h[b]] = true end
	end
	return u
end

-- the heights the crane dial offers on a lot: 0 plus every height its row and
-- column still allow. The dial refuses the rest (the Latin rule, enforced).
function Board.legal(B, cell)
	local u = used(B, cell)
	local out = { 0 }
	for v = 1, B.n do if not u[v] then out[#out + 1] = v end end
	return out
end

-- the next legal height above (dir 1) or below (dir -1); nil when there is none
function Board.step(B, cell, dir)
	if B.given[cell] then return nil end
	local h = B.h[cell]
	local legal = Board.legal(B, cell)
	if dir > 0 then
		for _, v in ipairs(legal) do if v > h then return v end end
	else
		for i = #legal, 1, -1 do if legal[i] < h then return legal[i] end end
	end
	return nil
end

function Board.set(B, cell, v)
	if B.given[cell] then return false end
	B.h[cell] = v
	return true
end

function Board.toggleNote(B, cell, v)
	local bit = 1 << (v - 1)
	B.notes[cell] = B.notes[cell] ~ bit
	return B.notes[cell] & bit ~= 0
end

function Board.hasNote(B, cell, v) return B.notes[cell] & (1 << (v - 1)) ~= 0 end

function Board.filled(B)
	for i = 1, B.n * B.n do if B.h[i] == 0 then return false end end
	return true
end

-- solved = every lot built, each row and column 1..n once, every clue true.
-- Checked by the rules, not against the stored solution (they agree: proved unique).
function Board.solved(B)
	local n = B.n
	if not Board.filled(B) then return false end
	for r = 1, n do
		local seenR, seenC = {}, {}
		for k = 1, n do
			local a, b = B.h[(r - 1) * n + k], B.h[(k - 1) * n + r]
			if seenR[a] or seenC[b] then return false end
			seenR[a], seenC[b] = true, true
		end
	end
	for s = 1, 4 * n do
		if Board.lineState(B, s) == "bad" then return false end
	end
	return true
end

-- the next lot in the proof's order that is not yet right
function Board.hintCell(B)
	for _, cell in ipairs(B.order) do
		if B.h[cell] ~= B.sol[cell] then return cell end
	end
	return nil
end

-- build the hinted tower; a wrong tower that holds its height in the same row
-- or column is knocked down first (it was wrong anyway: the proof says so)
function Board.applyHint(B, cell)
	local v = B.sol[cell]
	local n = B.n
	local r, c = Board.rc(B, cell)
	local cleared = {}
	for k = 1, n do
		for _, o in ipairs({ (r - 1) * n + k, (k - 1) * n + c }) do
			if o ~= cell and B.h[o] == v and not B.given[o] then
				B.h[o] = 0
				cleared[#cleared + 1] = o
			end
		end
	end
	B.h[cell] = v
	B.notes[cell] = 0
	return cleared
end

function Board.reset(B)
	for i = 1, B.n * B.n do
		if not B.given[i] then B.h[i] = 0 end
		B.notes[i] = 0
	end
end

function Board.built(B)
	local k = 0
	for i = 1, B.n * B.n do if B.h[i] > 0 then k = k + 1 end end
	return k
end

-- towers in a lot's row or column whose height lies strictly between lo and hi:
-- the ones that made the dial skip or refuse
function Board.blockers(B, cell, lo, hi)
	local n = B.n
	local r, c = Board.rc(B, cell)
	local out = {}
	for k = 1, n do
		for _, o in ipairs({ (r - 1) * n + k, (k - 1) * n + c }) do
			local h = B.h[o]
			if o ~= cell and h > lo and h < hi then out[#out + 1] = o end
		end
	end
	return out
end

-- building a tower of height v rules v out for its row and column: drop those notes
function Board.clearNotesAlong(B, cell, v)
	local n = B.n
	local r, c = Board.rc(B, cell)
	local mask = ~(1 << (v - 1))
	for k = 1, n do
		local a, b = (r - 1) * n + k, (k - 1) * n + c
		B.notes[a] = B.notes[a] & mask
		B.notes[b] = B.notes[b] & mask
	end
end
