-- model/store.lua: the one persistence module (datastore). Records per block,
-- the daily streak, feats, floors cranked, the block in progress, the crank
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
	local cur = type(d.current) == "table" and d.current or nil
	if cur and (type(cur.d) ~= "string" or not tonumber(cur.i)) then cur = nil end
	if cur then cur.i = tonumber(cur.i) end
	return {
		solved = solved, feats = feats, floors = num(d.floors, 0), current = cur,
		daily = { last = num(dl.last, -1), streak = num(dl.streak, 0), best = num(dl.best, 0) },
		preset = Const.PRESETS[d.preset] and d.preset or Const.PRESET_DEFAULT,
		music = d.music ~= false,
	}
end

function Store.save(s)
	playdate.datastore.write({
		solved = s.solved, daily = s.daily, feats = s.feats, floors = s.floors, current = s.current,
		preset = s.preset, music = s.music,
	}, "krankline")
end
