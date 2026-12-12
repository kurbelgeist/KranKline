-- music.lua: one loop per state (SKILL §8), all in F major at Const.BPM, on
-- playdate.sound.sequence. Patterns are plain tables of {step, midi, length}
-- in 16ths. A puzzle game: the play loop is quiet, sparse and long, a night
-- street, so a person can think over it for twenty minutes.

local snd <const> = playdate.sound

Music = {}

local STEPS_PER_S <const> = Const.BPM / 60 * 4
-- F2 41 A2 45 C3 48 D3 50 F3 53 G3 55 A3 57 Bb3 58 C4 60 D4 62 E4 64 F4 65 G4 67 A4 69 C5 72
local PATTERNS = {
	title = {
		len = 64,
		bass = { {1, 41, 12}, {17, 50, 12}, {33, 46, 12}, {49, 48, 12} },
		pad = { {1, 57, 14}, {1, 60, 14}, {17, 57, 14}, {17, 62, 14}, {33, 58, 14}, {33, 62, 14}, {49, 55, 14}, {49, 60, 14} },
		lead = { {3, 72, 2}, {5, 69, 2}, {7, 72, 4}, {13, 74, 2}, {19, 72, 2}, {21, 69, 6}, {35, 70, 2}, {37, 69, 2},
		         {39, 65, 4}, {45, 67, 2}, {51, 69, 2}, {53, 67, 2}, {55, 64, 6} },
		hat = { 5, 13, 21, 29, 37, 45, 53, 61 },
	},
	play = {
		len = 128,
		bass = { {1, 41, 14}, {17, 45, 14}, {33, 50, 14}, {49, 46, 14}, {65, 41, 14}, {81, 45, 14}, {97, 46, 14}, {113, 48, 14} },
		pad = { {1, 57, 28}, {1, 60, 28}, {33, 57, 28}, {33, 62, 28}, {65, 57, 28}, {65, 60, 28}, {97, 58, 28}, {97, 62, 28} },
		lead = { {9, 72, 3}, {13, 69, 3}, {41, 74, 3}, {45, 72, 6}, {73, 69, 3}, {77, 67, 3}, {105, 65, 3}, {109, 67, 8} },
		hat = { 9, 25, 41, 57, 73, 89, 105, 121 },
	},
	solved = {
		len = 32,
		bass = { {1, 41, 6}, {9, 48, 6}, {17, 46, 6}, {25, 48, 6} },
		pad = { {1, 57, 14}, {1, 60, 14}, {17, 58, 14}, {17, 62, 14} },
		lead = { {1, 72, 2}, {3, 77, 2}, {5, 81, 4}, {11, 79, 2}, {13, 77, 2}, {17, 74, 2}, {19, 77, 2}, {21, 79, 6} },
		hat = { 5, 13, 21, 29 },
	},
}

local seqs, current = {}, nil
Music.enabled = true

local function instrument(wave, a, d, s, r, vol, voices)
	local inst = snd.instrument.new()
	for _ = 1, voices or 1 do
		local syn = snd.synth.new(wave)
		syn:setADSR(a, d, s, r)
		syn:setVolume(vol)
		inst:addVoice(syn)
	end
	return inst
end

local function track(inst, notes, drum)
	local t = snd.track.new()
	t:setInstrument(inst)
	for _, n in ipairs(notes) do
		if drum then t:addNote(n, drum, 1, 1) else t:addNote(n[1], n[2], n[3], 1) end
	end
	return t
end

function Music.init()
	local bassI = instrument(snd.kWaveTriangle, 0.02, 0.4, 0.4, 0.3, 0.45)
	local leadI = instrument(snd.kWaveSine, 0.01, 0.3, 0.25, 0.3, 0.3)
	local hatI = instrument(snd.kWaveNoise, 0.001, 0.02, 0, 0.01, 0.06)
	for name, p in pairs(PATTERNS) do
		local s = snd.sequence.new()
		local padI = instrument(snd.kWaveSine, 0.4, 0.5, 0.5, 0.8, 0.12, 2) -- two voices: chords
		s:addTrack(track(bassI, p.bass))
		s:addTrack(track(padI, p.pad))
		s:addTrack(track(leadI, p.lead))
		s:addTrack(track(hatI, p.hat, 90))
		s:setTempo(STEPS_PER_S)
		s:setLoops(1, p.len, 0)
		seqs[name] = s
	end
end

function Music.play(name)
	if name == current or not seqs[name] then return end
	if current then seqs[current]:stop() end
	current = name
	if Music.enabled then seqs[name]:play() end
end

function Music.setEnabled(on)
	Music.enabled = on
	if current then
		if on then seqs[current]:play() else seqs[current]:stop() end
	end
end

function Music.current() return current end
Music.PATTERNS = PATTERNS
