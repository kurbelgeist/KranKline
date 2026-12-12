-- model/store.lua: the one persistence module (datastore). Records per block,
-- the daily streak, feats, floors cranked, the crank preset and the music switch.
Store = {}

function Store.load()
	local d = playdate.datastore.read("krankline") or {}
	return {
		solved = d.solved or {}, daily = d.daily, feats = d.feats or {}, floors = d.floors or 0,
		preset = d.preset or Const.PRESET_DEFAULT, music = d.music ~= false,
	}
end

function Store.save(s)
	playdate.datastore.write({
		solved = s.solved, daily = s.daily, feats = s.feats, floors = s.floors,
		preset = s.preset, music = s.music,
	}, "krankline")
end
