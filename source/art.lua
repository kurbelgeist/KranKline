-- art.lua: drawing the world. The board seen from above, the street view
-- (the selected row and column drawn as a skyline), the isometric city and
-- the small icons. Dark field, white line art (the published house style).
-- Board geometry lives in Art.layout and nowhere else.

local pd <const> = playdate
local gfx <const> = pd.graphics

Art = {}

local W <const>, B <const> = gfx.kColorWhite, gfx.kColorBlack
local GREY <const> = { 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55 }
local DARK <const> = { 0x88, 0x00, 0x22, 0x00, 0x88, 0x00, 0x22, 0x00 }

Art.fonts = {}
function Art.init()
	Art.fonts.big = gfx.font.new("fonts/Roobert-24-Medium")
	Art.fonts.mid = gfx.font.new("fonts/Roobert-20-Medium")
	Art.fonts.bold = gfx.font.new("fonts/Roobert-11-Bold")
	Art.fonts.small = gfx.font.new("fonts/Roobert-10-Bold")
	Art.fonts.tiny = gfx.font.new("fonts/Nontendo-Bold")
	Art.disp = {}
end

-- white text, left/center/right aligned
function Art.text(s, x, y, font, align, black)
	font = font or Art.fonts.bold
	gfx.setImageDrawMode(black and gfx.kDrawModeFillBlack or gfx.kDrawModeFillWhite)
	local w = font:getTextWidth(s)
	if align == "center" then x = x - w // 2 elseif align == "right" then x = x - w end
	font:drawText(s, x, y)
	gfx.setImageDrawMode(gfx.kDrawModeCopy)
	return w
end

function Art.clock(secs)
	secs = math.floor(secs)
	return string.format("%d:%02d", secs // 60, secs % 60)
end

-- ------------------------------------------------------------------ layout

function Art.layout(n)
	local cs = Const.CELL[n]
	local size = n * cs
	local x0 = 4 + (228 - size) // 2
	local y0 = (240 - size) // 2
	return { n = n, cs = cs, x0 = x0, y0 = y0, size = size }
end

-- displayed heights glide toward the real ones (a tower rises, it does not pop)
function Art.glide(Bd, dt)
	local d = Art.disp
	if d.board ~= Bd then
		Art.disp = { board = Bd }
		d = Art.disp
		for i = 1, Bd.n * Bd.n do d[i] = Bd.h[i] end
	end
	for i = 1, Bd.n * Bd.n do
		local t = Bd.h[i]
		local v = d[i]
		if v < t then d[i] = math.min(t, v + dt * 14) elseif v > t then d[i] = math.max(t, v - dt * 14) end
	end
	return d
end

-- ------------------------------------------------------------------ tiny digits

-- a 3x5 pixel font for pencil notes, drawn in rects (no font is that small)
local TINY <const> = {
	[1] = { 2, 6, 2, 2, 7 }, [2] = { 7, 1, 7, 4, 7 }, [3] = { 7, 1, 3, 1, 7 }, [4] = { 5, 5, 7, 1, 1 },
	[5] = { 7, 4, 7, 1, 7 }, [6] = { 7, 4, 7, 5, 7 }, [7] = { 7, 1, 1, 2, 2 },
}
local function tinyDigit(v, x, y)
	local rows = TINY[v]
	for r = 1, 5 do
		local bits = rows[r]
		for c = 0, 2 do
			if bits & (4 >> c) ~= 0 then gfx.fillRect(x + c, y + r - 1, 1, 1) end
		end
	end
end
Art.tinyDigit = tinyDigit

-- ------------------------------------------------------------------ the board

local function corners(x, y, s, len)
	gfx.drawLine(x, y, x + len, y); gfx.drawLine(x, y, x, y + len)
	gfx.drawLine(x + s, y, x + s - len, y); gfx.drawLine(x + s, y, x + s, y + len)
	gfx.drawLine(x, y + s, x + len, y + s); gfx.drawLine(x, y + s, x, y + s - len)
	gfx.drawLine(x + s, y + s, x + s - len, y + s); gfx.drawLine(x + s, y + s, x + s, y + s - len)
end

-- a tower seen from above: the roof grows with height and throws a grey
-- side toward the lower right, so a tall block reads as tall at a glance
local function roof(x, y, cs, hv, n, given, invert, font)
	local inner = cs - 6
	local frac = 0.6 + 0.4 * hv / n
	local rs = math.floor(inner * frac + 0.5)
	local lift = math.floor(hv * (cs * 0.16) / n + 0.5)
	local rx = x + 3 + (inner - rs) // 2 - lift // 2
	local ry = y + 3 + (inner - rs) // 2 - lift // 2
	-- side walls: a grey extrusion from the roof down-right to the footprint
	gfx.setPattern(GREY)
	gfx.fillPolygon(rx + rs, ry, rx + rs + lift, ry + lift, rx + rs + lift, ry + rs + lift, rx + lift, ry + rs + lift, rx, ry + rs, rx + rs, ry + rs)
	gfx.setColor(W)
	gfx.fillRect(rx, ry, rs, rs)
	if given then
		-- a pre-built tower: a black roof inside a white rim, its digit white
		gfx.setColor(B)
		gfx.fillRect(rx + 2, ry + 2, rs - 4, rs - 4)
		gfx.setColor(W)
		invert = not invert
	end
	if invert then
		gfx.setColor(B)
		gfx.fillRect(rx + 2, ry + 2, rs - 4, rs - 4)
		gfx.setColor(W)
	end
	local h = math.floor(hv + 0.5)
	if h > 0 then
		local s = tostring(h)
		local fh = font:getHeight()
		Art.text(s, rx + rs // 2 + 1, ry + (rs - fh) // 2 + 1, font, "center", not invert)
	end
	return rx, ry, rs
end

local function clueText(L, s, x, y, state, active, t)
	local f = Art.fonts.bold
	local fh = f:getHeight()
	local str = tostring(s)
	if state == "bad" or state == "dead" then
		-- a clue that cannot come true: a solid white plate with a black digit and
		-- a cross in its corner, shaking its head
		local j = ((t * 12) % 4 < 2) and -1 or 1
		if (t * 1.5) % 2 > 1 then j = 0 end
		local bx, by = x - 9 + j, y - fh // 2 - 2
		gfx.setColor(W)
		gfx.fillRect(bx, by, 18, fh + 3)
		Art.text(str, x + j, y - fh // 2, f, "center", true)
		gfx.setColor(B)
		gfx.setLineWidth(1)
		gfx.drawLine(bx + 12, by + 2, bx + 16, by + 6)
		gfx.drawLine(bx + 16, by + 2, bx + 12, by + 6)
		return
	end
	Art.text(str, x, y - fh // 2, f, "center")
	if state == "ok" then
		-- a finished clue is struck through, the digit stays solid
		gfx.setColor(W)
		gfx.setLineWidth(2)
		gfx.drawLine(x - 7, y + 4, x + 7, y - 4)
		gfx.setLineWidth(1)
	end
	if active then
		gfx.setColor(W)
		gfx.fillRect(x - 5, y + fh // 2 + 1, 10, 2)
	end
end

-- where a clue slot's digit sits on screen (centre)
function Art.cluePos(L, n, slot)
	local side, k = (slot - 1) // n, (slot - 1) % n + 1
	local cs, x0, y0 = L.cs, L.x0, L.y0
	local cx = x0 + (k - 1) * cs + cs // 2
	local cy = y0 + (k - 1) * cs + cs // 2
	if side == 0 then return cx, y0 - 11
	elseif side == 1 then return cx, y0 + L.size + 11
	elseif side == 2 then return x0 - 12, cy
	else return x0 + L.size + 12, cy end
end

function Art.board(P, t, frac)
	local Bd = P.B
	local n = Bd.n
	local L = Art.layout(n)
	local cs, x0, y0 = L.cs, L.x0, L.y0
	local d = Art.disp
	local font = (cs >= 37) and Art.fonts.mid or Art.fonts.bold
	local cursor = Board.cell(Bd, P.r, P.c)

	-- the block: a faint street grid
	gfx.setColor(W)
	gfx.setLineWidth(1)
	gfx.drawRect(x0 - 2, y0 - 2, L.size + 4, L.size + 4)

	for i = 1, n * n do
		local r, c = Board.rc(Bd, i)
		local x, y = x0 + (c - 1) * cs, y0 + (r - 1) * cs
		gfx.setColor(B)
		gfx.fillRect(x + 2, y + 2, cs - 4, cs - 4)
		gfx.setColor(W)
		local hv = d[i] or Bd.h[i]
		local ghost = false
		if i == cursor and frac > 0.02 and P.mode == "build" then
			if hv < 0.05 then ghost = true else hv = hv + math.min(0.9, frac) * 0.6 end
		end
		if ghost then
			-- a lot about to get its first floor: a footprint outline that grows with the crank
			corners(x + 3, y + 3, cs - 7, 3)
			local g = math.floor((cs - 10) * math.min(1, frac))
			gfx.drawRect(x + (cs - g) // 2, y + (cs - g) // 2, g, g)
		elseif hv > 0.05 then
			local flash = P.flash[i] and (t * 8) % 2 < 1
			roof(x, y, cs, hv, n, Bd.given[i], flash, font)
		else
			corners(x + 3, y + 3, cs - 7, 3)
			local notes = Bd.notes[i]
			if notes ~= 0 then
				local cols = n <= 4 and 2 or 3
				local gx, gy = (cs - 6 - cols * 6) // 2, 5
				for v = 1, n do
					if notes & (1 << (v - 1)) ~= 0 then
						local k = v - 1
						tinyDigit(v, x + 3 + gx + (k % cols) * 6 + 1, y + gy + (k // cols) * 7)
					end
				end
			end
		end
	end

	-- towers that made the dial skip or refuse blink a frame
	if (t * 10) % 2 < 1.2 then
		gfx.setColor(W)
		gfx.setLineWidth(2)
		for i in pairs(P.block) do
			local r, c = Board.rc(Bd, i)
			gfx.drawRect(x0 + (c - 1) * cs + 1, y0 + (r - 1) * cs + 1, cs - 2, cs - 2)
		end
		gfx.setLineWidth(1)
	end

	-- clues
	local top, bot, left, right = Board.slotsOf(Bd, cursor)
	for k = 1, n do
		local cx = x0 + (k - 1) * cs + cs // 2
		local cy = y0 + (k - 1) * cs + cs // 2
		local s1, s2, s3, s4 = k, n + k, 2 * n + k, 3 * n + k
		if Bd.clues[s1] > 0 then clueText(L, Bd.clues[s1], cx, y0 - 11, P.lines[s1], s1 == top, t) end
		if Bd.clues[s2] > 0 then clueText(L, Bd.clues[s2], cx, y0 + L.size + 11, P.lines[s2], s2 == bot, t) end
		if Bd.clues[s3] > 0 then clueText(L, Bd.clues[s3], x0 - 12, cy, P.lines[s3], s3 == left, t) end
		if Bd.clues[s4] > 0 then clueText(L, Bd.clues[s4], x0 + L.size + 12, cy, P.lines[s4], s4 == right, t) end
	end

	-- the first coach plate rings the clue it talks about
	if P.coach == 1 and P.coachSlot then
		local px, py = Art.cluePos(L, n, P.coachSlot)
		gfx.setColor(W)
		gfx.setLineWidth(2)
		gfx.drawCircleAtPoint(px, py, 12 + math.floor((math.sin(t * 5) + 1) * 1.5))
		gfx.setLineWidth(1)
	end

	-- the crane cursor: a bold frame, its corners breathing
	local r, c = P.r, P.c
	local x, y = x0 + (c - 1) * cs, y0 + (r - 1) * cs
	local pulse = math.floor((math.sin(t * 6) + 1) * 1.5)
	gfx.setColor(W)
	gfx.setLineWidth(2)
	if P.mode == "note" then
		if (t * 3) % 2 < 1.4 then gfx.drawRect(x, y, cs, cs) end
	else
		gfx.drawRect(x, y, cs, cs)
	end
	gfx.setLineWidth(3)
	corners(x - 1 - pulse, y - 1 - pulse, cs + 2 + pulse * 2, 6)
	gfx.setLineWidth(1)

	-- note mode: the digit being picked floats over the lot
	if P.mode == "note" then
		local nx, ny = x + cs // 2, y - 4
		if r == 1 then ny = y + cs + 18 end
		gfx.setColor(W)
		gfx.fillRoundRect(nx - 10, ny - 16, 20, 18, 4)
		gfx.setColor(B)
		gfx.drawRoundRect(nx - 9, ny - 15, 18, 16, 3)
		Art.text(tostring(P.note), nx, ny - 15, Art.fonts.bold, "center", true)
		gfx.setColor(W)
	end
end

-- ------------------------------------------------------------------ street view

-- pips under a clue badge: one per tower the clue promises, filled for each
-- tower that can already be seen
local function pips(x, y, clue, seen)
	for k = 1, clue do
		local px = x + ((k - 1) % 4) * 6
		local py = y + ((k - 1) // 4) * 6
		if k <= seen then gfx.fillRect(px, py, 5, 5) else gfx.drawRect(px, py, 5, 5) end
	end
end

local function badge(x, y, clue, seen, state, arrow, lit, t)
	local f = Art.fonts.bold
	gfx.setColor(W)
	if clue == 0 then return end
	if lit then
		gfx.fillRoundRect(x, y, 20, 20, 4)
		Art.text(tostring(clue), x + 10, y + 3, f, "center", true)
	else
		gfx.drawRoundRect(x, y, 20, 20, 4)
		Art.text(tostring(clue), x + 10, y + 3, f, "center")
	end
	-- the eye looks along the street
	local ey = y + 24
	if arrow > 0 then gfx.fillTriangle(x + 7, ey, x + 7, ey + 6, x + 13, ey + 3)
	else gfx.fillTriangle(x + 13, ey, x + 13, ey + 6, x + 7, ey + 3) end
	if state == "bad" or state == "dead" then
		gfx.setLineWidth(2)
		gfx.drawRect(x - 2, y - 2, 24, 24)
		gfx.setLineWidth(1)
	end
	pips(x - 1, y + 34, math.min(clue, 8), math.min(seen, clue))
end

-- one line of the block as a skyline: from the near end's clue to the far end's
function Art.street(Bd, cells, slotA, slotB, y, h, cursorCell, frac, t, mode, lineStates)
	local x0, x1 = Const.PANEL_X + 2, 398
	local n = Bd.n
	local ground = y + h - 6
	local bx0, bx1 = x0 + 26, x1 - 26
	local bw = (bx1 - bx0) // n
	local fh = math.max(6, math.min(18, (h - 22) // n))
	local d = Art.disp

	-- which side is the near side: the clue whose end the crane is closer to
	local pos = 1
	for k, cell in ipairs(cells) do if cell == cursorCell then pos = k end end
	local nearA = pos <= (n + 1) / 2

	-- seen-from sets for lighting the near side's view
	local top = 0
	local seenA, seenB = {}, {}
	for k = 1, n do
		local hh = Bd.h[cells[k]]
		if hh > top then top = hh; seenA[k] = true end
	end
	top = 0
	for k = n, 1, -1 do
		local hh = Bd.h[cells[k]]
		if hh > top then top = hh; seenB[k] = true end
	end
	local seen = nearA and seenA or seenB

	-- the street
	gfx.setColor(W)
	gfx.drawLine(bx0 - 4, ground + 1, bx1 + 4, ground + 1)
	gfx.setPattern(GREY)
	gfx.fillRect(bx0 - 4, ground + 2, bx1 - bx0 + 8, 3)
	gfx.setColor(W)

	for k, cell in ipairs(cells) do
		local hv = d[cell] or Bd.h[cell]
		local x = bx0 + (k - 1) * bw + 1
		local w = bw - 3
		if cell == cursorCell and mode == "build" and frac > 0.02 then
			-- the next floor hangs in the crane's hook as an outline
			local hh = math.floor(hv + 0.5)
			local fy = ground - (hh + 1) * fh
			local fill = math.floor(math.min(1, frac) * (fh - 2))
			gfx.drawRect(x, fy, w, fh)
			gfx.fillRect(x, fy + fh - fill, w, fill)
		end
		if hv > 0.05 then
			local th = math.floor(hv * fh + 0.5)
			local ty = ground - th + 1
			if seen[k] then
				-- seen from the near clue: a lit white face, dark windows
				-- each floor is a band you can count: a black seam, a row of windows
				gfx.fillRect(x, ty, w, th)
				gfx.setColor(B)
				local floors = math.floor(hv + 0.5)
				for f = 1, floors do
					local fy = ground + 1 - f * fh
					if fy > ty then gfx.fillRect(x + 1, fy, w - 2, 1) end
					local wy = fy + math.max(2, fh // 3)
					if wy + 2 <= ground and wy >= ty + 2 then
						for wx = x + 2, x + w - 4, 4 do gfx.fillRect(wx, wy, 2, math.max(2, fh // 3)) end
					end
				end
				gfx.setColor(W)
			else
				-- hidden behind a taller one: an outline with a few lit windows
				gfx.drawRect(x, ty, w, th)
				local floors = math.floor(hv + 0.5)
				for f = 1, floors - 1 do
					local fy = ground + 1 - f * fh
					gfx.fillRect(x, fy, 3, 1); gfx.fillRect(x + w - 3, fy, 3, 1)
				end
			end
			if Bd.given[cell] then
				gfx.fillRect(x + w // 2 - 1, ty - 4, 2, 4) -- a pre-built tower wears an antenna
			end
		else
			gfx.setPattern(GREY)
			gfx.fillRect(x, ground - 1, w, 2)
			gfx.setColor(W)
		end
		if cell == cursorCell then
			local mx = x + w // 2
			gfx.fillTriangle(mx - 4, ground + 9, mx + 4, ground + 9, mx, ground + 4)
		end
	end

	local ca, cb = Bd.clues[slotA], Bd.clues[slotB]
	local sa, sb = 0, 0
	for _ in pairs(seenA) do sa = sa + 1 end
	for _ in pairs(seenB) do sb = sb + 1 end
	badge(x0, y + 4, ca, sa, lineStates[slotA], 1, nearA and ca > 0, t)
	badge(x1 - 20, y + 4, cb, sb, lineStates[slotB], -1, (not nearA) and cb > 0, t)

	-- a clue that cannot come true says why, in words, above the skyline
	local first, second = slotA, slotB
	if not nearA then first, second = slotB, slotA end
	for _, s in ipairs({ first, second }) do
		local st = lineStates[s]
		if st == "bad" or st == "dead" then
			local clue = Bd.clues[s]
			local msg
			if st == "bad" then
				local seenN = (s == slotA) and sa or sb
				msg = "sees " .. seenN .. ", needs " .. clue
			else
				msg = "can't make " .. clue .. " now"
			end
			local f = Art.fonts.small
			local mx = (x0 + x1) // 2
			local w = f:getTextWidth(msg) + 10
			gfx.setColor(W)
			gfx.fillRoundRect(mx - w // 2, y + 6, w, f:getHeight() + 4, 3)
			Art.text(msg, mx, y + 8, f, "center", true)
			break
		end
	end
end

-- ------------------------------------------------------------------ the iso city

-- a block of towers in isometric view. rise[i] in 0..1 scales a tower that is
-- still going up; lights turns the windows on.
function Art.cityGeom(n, cx, top, maxW, maxH)
	local a = math.floor(math.min(maxW / (2 * n), 30))
	local fh = math.max(4, math.floor(a * 0.6))
	while n * a + n * fh + a > maxH and a > 6 do
		a = a - 1
		fh = math.max(4, math.floor(a * 0.6))
	end
	return { n = n, a = a, fh = fh, X0 = cx, Y0 = top + n * fh + 4 }
end

local function prism(bx, by, a, hpx, lights, floors, fh)
	local hb = a // 2
	local Wx, Wy = bx - a, by
	local Sx, Sy = bx, by + hb
	local Ex, Ey = bx + a, by
	local Nx, Ny = bx, by - hb
	-- left face: grey
	gfx.setPattern(GREY)
	gfx.fillPolygon(Wx, Wy - hpx, Sx, Sy - hpx, Sx, Sy, Wx, Wy)
	-- right face: black
	gfx.setColor(B)
	gfx.fillPolygon(Sx, Sy - hpx, Ex, Ey - hpx, Ex, Ey, Sx, Sy)
	-- roof: white
	gfx.setColor(W)
	gfx.fillPolygon(Nx, Ny - hpx, Ex, Ey - hpx, Sx, Sy - hpx, Wx, Wy - hpx)
	-- edges
	gfx.drawLine(Wx, Wy - hpx, Wx, Wy)
	gfx.drawLine(Sx, Sy - hpx, Sx, Sy)
	gfx.drawLine(Ex, Ey - hpx, Ex, Ey)
	gfx.drawLine(Wx, Wy, Sx, Sy)
	gfx.drawLine(Sx, Sy, Ex, Ey)
	gfx.setColor(B)
	gfx.drawLine(Wx, Wy - hpx, Sx, Sy - hpx)
	gfx.drawLine(Sx, Sy - hpx, Ex, Ey - hpx)
	gfx.setColor(W)
	-- windows on the dark face, one row per floor
	if lights > 0 and floors > 0 and a >= 8 then
		local cols = a >= 16 and 3 or 2
		for f = 1, floors do
			local fy = Sy - (f - 0.5) * fh
			for k = 1, cols do
				local tt = k / (cols + 1)
				local wx = math.floor(Sx + tt * (Ex - Sx))
				local wy = math.floor(fy + tt * (Ey - Sy))
				if ((f * 7 + k * 3) % 5) < lights * 5 then gfx.fillRect(wx - 1, wy - 1, 2, 2) end
			end
		end
	end
end

local cache = { key = nil, img = nil }

-- static cities (every tower up, lights steady) are drawn once into an image
function Art.city(Bd, geom, rise, lights, heights)
	local still = true
	if rise then for _, v in pairs(rise) do if v < 1 then still = false break end end end
	if not still then
		return Art.cityLive(Bd, geom, rise, lights, heights)
	end
	local hs = heights or Bd.h
	local key = table.concat(hs, ",", 1, Bd.n * Bd.n) .. "|" .. geom.a .. "|" .. geom.X0 .. "|" .. geom.Y0 .. "|" .. (lights or 0)
	if cache.key ~= key then
		cache.key = key
		cache.img = gfx.image.new(400, 240, gfx.kColorClear)
		gfx.pushContext(cache.img)
		Art.cityLive(Bd, geom, rise, lights, heights)
		gfx.popContext()
	end
	cache.img:draw(0, 0)
end

function Art.cityLive(Bd, geom, rise, lights, heights)
	local n, a, fh = geom.n, geom.a, geom.fh
	local hb = a // 2
	local X0, Y0 = geom.X0, geom.Y0
	heights = heights or Bd.h
	-- the ground: the block's outline as a lot grid
	gfx.setColor(W)
	gfx.setPattern(DARK)
	gfx.fillPolygon(X0, Y0, X0 + n * a, Y0 + n * hb, X0, Y0 + n * a, X0 - n * a, Y0 + n * hb)
	gfx.setColor(W)
	gfx.drawPolygon(X0, Y0 - 2, X0 + n * a + 4, Y0 + n * hb, X0, Y0 + n * a + 2, X0 - n * a - 4, Y0 + n * hb)
	for s = 0, 2 * n - 2 do
		for i = 0, n - 1 do
			local j = s - i
			if j >= 0 and j < n then
				local cell = i * n + j + 1
				local bx = X0 + (j - i) * a
				local by = Y0 + (i + j) * hb + hb
				local h = heights[cell] or 0
				local k = rise and rise[cell]
				if k == nil then k = 1 end
				if h > 0 and k > 0 then
					local e = 1 - (1 - k) * (1 - k)
					prism(bx, by, a, math.floor(h * fh * e + 0.5), lights or 0, math.floor(h * e), fh)
				else
					gfx.setColor(W)
					gfx.fillRect(bx - 1, by - 1, 2, 2)
				end
			end
		end
	end
end

-- ------------------------------------------------------------------ sky and icons

local STARS = {}
for i = 1, 40 do STARS[i] = { (i * 97) % 400, (i * 53) % 120, i % 3 } end
function Art.sky(t, count)
	gfx.setColor(W)
	for i = 1, count or 40 do
		local s = STARS[i]
		if s[3] > 0 or (t * 2 + i) % 5 > 1 then gfx.fillRect(s[1], s[2], 1, 1) end
	end
end

function Art.moon(x, y, r)
	gfx.setColor(W)
	gfx.fillCircleAtPoint(x, y, r)
	gfx.setColor(B)
	gfx.fillCircleAtPoint(x + r // 2, y - r // 3, r)
	gfx.setColor(W)
end

-- a tower crane, the game's mascot: mast, jib, hook (the Kran in KranKline)
function Art.crane(x, y, s, swing)
	gfx.setColor(W)
	local mast = 9 * s
	gfx.setLineWidth(math.max(1, s // 2))
	gfx.drawLine(x, y, x, y - mast)
	gfx.drawLine(x + s, y, x + s, y - mast)
	for k = 0, 8 do
		local yy = y - k * s
		gfx.drawLine(x, yy, x + s, yy - s)
	end
	local jy = y - mast
	gfx.drawLine(x - 3 * s, jy, x + 9 * s, jy)
	gfx.drawLine(x - 3 * s, jy - s, x + 9 * s, jy - s // 2)
	gfx.drawLine(x, jy, x + s // 2, jy - 3 * s)
	gfx.drawLine(x + s // 2, jy - 3 * s, x + 9 * s, jy - s // 2)
	gfx.drawLine(x + s // 2, jy - 3 * s, x - 3 * s, jy - s)
	gfx.fillRect(x - 3 * s, jy, 2 * s, 2 * s)
	local hx = x + math.floor((6 + (swing or 0)) * s)
	gfx.drawLine(hx, jy, hx, jy + 4 * s)
	gfx.fillRect(hx - s, jy + 4 * s, 2 * s, s)
	gfx.setLineWidth(1)
end

-- tab icons: a calendar, four buildings by size, a medal
function Art.tabIcon(kind, x, y, on)
	gfx.setColor(W)
	local function bld(w, h)
		if on then gfx.fillRect(x - w // 2, y + 10 - h, w, h) else gfx.drawRect(x - w // 2, y + 10 - h, w, h) end
		gfx.setColor(on and B or W)
		for wy = y + 13 - h, y + 6, 4 do
			for wx = x - w // 2 + 2, x + w // 2 - 3, 4 do gfx.fillRect(wx, wy, 2, 2) end
		end
		gfx.setColor(W)
	end
	if kind == "daily" then
		if on then gfx.fillRect(x - 9, y - 7, 18, 17) else gfx.drawRect(x - 9, y - 7, 18, 17) end
		gfx.setColor(on and B or W)
		gfx.fillRect(x - 9, y - 7, 18, 4)
		gfx.fillRect(x - 3, y + 1, 6, 5)
		gfx.setColor(W)
		gfx.fillRect(x - 6, y - 10, 2, 4); gfx.fillRect(x + 4, y - 10, 2, 4)
	elseif kind == 1 then
		-- a house with a pitched roof
		local w = 14
		gfx.fillTriangle(x - 9, y + 1, x + 9, y + 1, x, y - 8)
		if on then gfx.fillRect(x - w // 2, y + 1, w, 9) else gfx.drawRect(x - w // 2, y + 1, w, 9) end
	elseif kind == 2 then bld(14, 12)
	elseif kind == 3 then bld(12, 17)
	elseif kind == 4 then bld(10, 22); gfx.fillRect(x - 1, y - 16, 2, 4)
	elseif kind == "feats" then
		if on then gfx.fillCircleAtPoint(x, y + 1, 9) else gfx.drawCircleAtPoint(x, y + 1, 9) end
		Art.star(x, y + 1, 5, not on)
	end
end

function Art.star(x, y, r, white)
	gfx.setColor(white and W or B)
	local pts = {}
	for k = 0, 9 do
		local ang = -math.pi / 2 + k * math.pi / 5
		local rr = (k % 2 == 0) and r or r * 0.45
		pts[#pts + 1] = math.floor(x + math.cos(ang) * rr + 0.5)
		pts[#pts + 1] = math.floor(y + math.sin(ang) * rr + 0.5)
	end
	gfx.fillPolygon(table.unpack(pts))
	gfx.setColor(W)
end

function Art.starSlot(x, y, r, filled)
	if filled then Art.star(x, y, r, true)
	else
		gfx.setColor(W)
		local pts = {}
		for k = 0, 9 do
			local ang = -math.pi / 2 + k * math.pi / 5
			local rr = (k % 2 == 0) and r or r * 0.45
			pts[#pts + 1] = math.floor(x + math.cos(ang) * rr + 0.5)
			pts[#pts + 1] = math.floor(y + math.sin(ang) * rr + 0.5)
		end
		gfx.drawPolygon(table.unpack(pts))
	end
end
