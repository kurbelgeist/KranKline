-- model/store.lua: the one persistence module (datastore). Records per block,
-- the daily streak, feats, floors cranked, the blocks in progress, the crank
-- preset and the music switch. Everything read back is checked: a partial or
-- old save must never reach the game as a nil it will index.
Store = {}

local function num(x, d) return tonumber(x) or d end

function Store.load()
	local d = playdate.datastore.read("krankline")
	if type(d) ~= "table" then d = {} end
	local solved = {}
	if type(d.solved) == "table" then
		for k, r in pairs(d.solved) do
			if type(k) == "string" and type(r) == "table" and tonumber(r.t) and tonumber(r.s) then
				solved[k] = { t = tonumber(r.t), s = tonumber(r.s) }
			end
		end
	end
	local dl = type(d.daily) == "table" and d.daily or {}
	local feats = {}
	if type(d.feats) == "table" then for k, v in pairs(d.feats) do if v == true then feats[k] = true end end end
	-- unfinished blocks, one slot each: height and note lists must be strings
	local function slot(c)
		return {
			h = type(c.h) == "string" and c.h or "", notes = type(c.notes) == "string" and c.notes or "",
			time = tonumber(c.time) or 0, hints = tonumber(c.hints) or 0, seq = tonumber(c.seq) or 0,
		}
	end
	local wip = {}
	if type(d.wip) == "table" then
		for k, c in pairs(d.wip) do
			if type(k) == "string" and type(c) == "table" then wip[k] = slot(c) end
		end
	end
	-- a 1.0 save held one block in `current`: it moves into its slot
	local cur = d.current
	if type(cur) == "table" and type(cur.d) == "string" then
		local k
		if cur.d == "daily" then
			local n = tonumber(cur.day)
			local day = n and math.tointeger(n)
			if day then k = "daily:" .. day end
		else
			local n = tonumber(cur.i)
			local i = n and math.tointeger(n)
			if i then k = cur.d .. ":" .. i end
		end
		if k and not wip[k] then wip[k] = slot(cur) end
	end
	return {
		solved = solved, feats = feats, floors = num(d.floors, 0), wip = wip, wipSeq = num(d.wipSeq, 0),
		daily = { last = num(dl.last, -1), streak = num(dl.streak, 0), best = num(dl.best, 0) },
		preset = Const.PRESETS[d.preset] and d.preset or Const.PRESET_DEFAULT,
		music = d.music ~= false,
	}
end

function Store.save(s)
	playdate.datastore.write({
		solved = s.solved, daily = s.daily, feats = s.feats, floors = s.floors, wip = s.wip, wipSeq = s.wipSeq,
		preset = s.preset, music = s.music,
	}, "krankline")
end
