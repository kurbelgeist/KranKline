-- constants.lua: every tuning number. Plain Lua.
Const = {
	FPS = 30,
	BPM = 84,

	-- crank degrees per floor; system menu "crank" picks one (SKILL §0 presets)
	PRESETS = { A = 45, B = 60, C = 90 },
	PRESET_DEFAULT = "A",
	NOTE_STEP = 40,        -- degrees per note digit in note mode
	SELECT_STEP = 36,      -- degrees per lot on the select screen

	-- d-pad auto-repeat
	REPEAT_DELAY = 0.28,
	REPEAT_EVERY = 0.085,

	-- board geometry by size: cell px (the left 232 px hold board + clue gutters)
	CELL = { [4] = 44, [5] = 37, [6] = 31, [7] = 27 },
	PANEL_X = 236,         -- the street-view panel starts here

	-- solved ceremony beats (seconds from solve)
	BEAT_BUILD = 0.12,     -- per tower rising in the city
	BEAT_NIGHT = 0.6,      -- after the last tower: lights come on
	BEAT_STAMP = 1.1,      -- then the time and stars
	CEREMONY_MIN = 1.2,    -- A before this only skips ahead

	-- one tier table: shake, hit-stop and note count move together (SKILL §8)
	TIERS = {
		{ shake = 0, notes = 1 }, -- a floor
		{ shake = 1, notes = 2 }, -- a line comes true
		{ shake = 3, notes = 5 }, -- the puzzle
	},

	-- stars: 1 solved, 2 without a hint, 3 also within par
	UNLOCK_AHEAD = 3,      -- lots open past the number solved in a district
}

-- feats; id, title, how. Mapped to Playdate Achievements ids of the same name.
Const.FEATS = {
	{ id = "first_lot", name = "Groundbreaking", how = "Finish any block" },
	{ id = "village", name = "Village Elder", how = "Every Village block" },
	{ id = "town", name = "Town Planner", how = "Every Town block" },
	{ id = "city", name = "City Architect", how = "Every City block" },
	{ id = "metro", name = "Metropolis", how = "Every Metro block" },
	{ id = "first_metro", name = "High Rise", how = "Finish a Metro block" },
	{ id = "no_hint_metro", name = "No Blueprints", how = "A Metro block, no hint" },
	{ id = "fast_city", name = "Rush Hour", how = "A City block in 2:30" },
	{ id = "stars_10", name = "Ten Star Hotel", how = "3 stars on 10 blocks" },
	{ id = "daily", name = "Day Shift", how = "Finish a daily block" },
	{ id = "streak_7", name = "Full Week", how = "Dailies 7 days running" },
	{ id = "floors", name = "Crane Operator", how = "Crank up 1000 floors" },
	{ id = "skyline", name = "Skyline", how = "100 blocks finished" },
}
