-- load.lua: the plain-Lua modules exactly as main.lua imports them.
for _, f in ipairs({ "constants", "puzzles", "model/board", "model/pilot", "game" }) do
	dofile("source/" .. f .. ".lua")
end
