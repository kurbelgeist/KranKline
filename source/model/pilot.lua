-- model/pilot.lua: a bot that plays a block through the real input path.
-- Plain Lua. It walks the crane cursor to the next lot in proof order and
-- cranks the tower to height, a detent at a time, like a person would.
-- Used by the probe (every shipped block solvable through Game.tick) and by
-- the poser builds that record play videos.

Pilot = {}

-- speed: degrees of crank per frame; pause: seconds between moves
function Pilot.new(speed, pause)
	return { speed = speed or 15, pause = pause or 0.1, wait = 0, frames = 0 }
end

function Pilot.input(P, G, dt)
	local inp = { crank = 0 }
	P.frames = P.frames + 1
	if G.state ~= "play" then return inp end
	local S = G.play
	local B = S.B
	if S.mode ~= "build" then inp.b = true; return inp end
	local target = Board.hintCell(B)
	if not target then return inp end
	P.wait = P.wait - dt
	local r, c = Board.rc(B, target)
	if S.r ~= r or S.c ~= c then
		if P.wait > 0 then return inp end
		P.wait = P.pause
		if S.r < r then inp.downP = true elseif S.r > r then inp.upP = true
		elseif S.c < c then inp.rightP = true else inp.leftP = true end
		return inp
	end
	local cell = Board.cell(B, r, c)
	local want = B.sol[cell]
	local h = B.h[cell]
	if h == want then return inp end
	-- if the wanted height is blocked by a wrong tower elsewhere, crank down to clear
	local legal = Board.legal(B, cell)
	local ok = false
	for _, v in ipairs(legal) do if v == want then ok = true end end
	if not ok then
		inp.hint = true -- a person would rethink; the pilot asks the proof
		return inp
	end
	inp.crank = (h < want) and P.speed or -P.speed
	return inp
end
