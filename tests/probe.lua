-- probe.lua: every shipped block is solvable through the real Game.tick by a
-- pilot that only cranks and walks (no hints), inside its par.  lua tests/probe.lua
dofile("tests/load.lua")
local DT = 1 / 30
local fails, slowest = 0, 0
local function run(d, i)
	local G = Game.new({ day = (d == "daily") and (i - 1) or 0 })
	local evs = {}
	Game.start(G, evs, d, i)
	local pilot = Pilot.new(20, 0.08)
	local frames = 0
	while G.state == "play" and frames < 30 * 600 do
		local inp = Pilot.input(pilot, G, DT)
		Game.tick(G, inp, DT)
		frames = frames + 1
	end
	local p = G.play
	if G.state ~= "solved" or p.hints > 0 then
		fails = fails + 1
		print("FAIL", d, i, G.state, p.hints)
	end
	slowest = math.max(slowest, p.time / p.B.p.par)
end
for d, D in ipairs(Districts) do for i = 1, #D.puzzles do run(d, i) end end
for i = 1, #Daily do run("daily", i) end
print(string.format("probe: %d blocks, %d failed; the pilot's slowest block took %.2f of par", 114 + #Daily, fails, slowest))
os.exit(fails == 0 and 0 or 1)
