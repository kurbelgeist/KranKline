-- sfx.lua: every cue, in F major pentatonic (the music's key), played at once
-- (Kai's CrankOrbit verdict: the player's own sounds never wait for the beat).
-- A tower's height is its pitch: cranking a building up plays a rising scale,
-- and the finished city plays its own heights back during the ceremony.

local snd <const> = playdate.sound

Sfx = {}

local v = {}
local function voice(name, wave, a, d, s, r, vol)
	local syn = snd.synth.new(wave)
	syn:setADSR(a, d, s, r)
	syn:setVolume(vol)
	v[name] = syn
end

-- F major pentatonic from C4: heights 1..7 climb this ladder
local LADDER <const> = { 60, 62, 65, 67, 69, 72, 74, 77, 79, 81 }
Sfx.LADDER = LADDER

function Sfx.init()
	voice("floor", snd.kWaveTriangle, 0, 0.12, 0.1, 0.12, 0.55)
	voice("down", snd.kWaveTriangle, 0, 0.06, 0, 0.05, 0.35)
	voice("tick", snd.kWaveSquare, 0, 0.015, 0, 0.01, 0.12)
	voice("buzz", snd.kWaveSquare, 0, 0.07, 0, 0.03, 0.22)
	voice("chime", snd.kWaveSine, 0, 0.3, 0.2, 0.3, 0.5)
	voice("bell", snd.kWaveTriangle, 0, 0.5, 0.1, 0.4, 0.5)
	voice("rise", snd.kWaveSine, 0, 0.18, 0, 0.1, 0.4)
	voice("thud", snd.kWaveNoise, 0, 0.12, 0, 0.05, 0.35)
	voice("pad", snd.kWaveSine, 0.2, 0.6, 0.3, 0.8, 0.3)
end

local function seq(name, notes, gap, len, vel)
	local now = snd.getCurrentTime()
	for i, n in ipairs(notes) do v[name]:playMIDINote(n, vel or 0.8, len or gap, now + (i - 1) * gap) end
end

function Sfx.play(e, G)
	local k = e.kind
	if k == "floor" then
		if e.h == 0 then v.down:playMIDINote(53, 0.6, 0.05)
		elseif e.dir > 0 then v.floor:playMIDINote(LADDER[e.h], 0.9, 0.12)
		else v.down:playMIDINote(LADDER[e.h] - 12, 0.7, 0.06) end
	elseif k == "refuse" then seq("buzz", { 41, 40 }, 0.05, 0.04)
	elseif k == "move" then v.tick:playMIDINote(84, 0.5, 0.015)
	elseif k == "edge" then v.thud:playMIDINote(40, 0.5, 0.04)
	elseif k == "mode" then seq("tick", e.mode == "note" and { 84, 89 } or { 89, 84 }, 0.04)
	elseif k == "notepick" then v.tick:playMIDINote(LADDER[e.v] + 12, 0.6, 0.02)
	elseif k == "note" then v.chime:playMIDINote(e.on and LADDER[e.v] + 12 or LADDER[e.v], 0.4, 0.06)
	elseif k == "line_ok" then seq("chime", { 72, 77 }, 0.07, 0.12)
	elseif k == "line_bad" then seq("buzz", { 47, 46 }, 0.09, 0.08)
	elseif k == "hint" then seq("chime", { 79, 84, 89 }, 0.05, 0.08, 0.5)
	elseif k == "restart" then seq("down", { 72, 67, 60 }, 0.06)
	elseif k == "solved" then seq("bell", { 65, 69, 72, 77 }, 0.08, 0.2)
	elseif k == "rise" then
		-- the city plays its heights back as it goes up
		local P = G and G.play
		if P then
			local n = e.n
			local idx = 0
			local cell
			for s = 0, 2 * n - 2 do
				for i = 0, n - 1 do
					local j = s - i
					if j >= 0 and j < n then
						idx = idx + 1
						if idx == e.k then cell = i * n + j + 1 end
					end
				end
			end
			if cell then v.rise:playMIDINote(LADDER[P.B.h[cell]] or 60, 0.5, 0.1) end
		end
	elseif k == "night" then seq("pad", { 53, 60, 65, 69 }, 0.02, 1.2, 0.5)
	elseif k == "stamp" then
		v.thud:playMIDINote(36, 1, 0.12)
		local notes = { 72, 77, 81 }
		local out = {}
		for s = 1, e.stars do out[s] = notes[s] end
		seq("bell", out, 0.18, 0.25)
	elseif k == "feat" then seq("chime", { 72, 77, 81, 84 }, 0.09, 0.2)
	elseif k == "tab" or k == "lot" or k == "focus" then v.tick:playMIDINote(k == "tab" and 77 or 84, 0.5, 0.02)
	elseif k == "locked" then seq("buzz", { 41, 40 }, 0.05, 0.04)
	elseif k == "start" then seq("floor", { 60, 65, 69 }, 0.06, 0.08, 0.6)
	end
end
