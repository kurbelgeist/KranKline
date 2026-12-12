#!/bin/sh
# make_poser.sh: an autoplay build for videos and captures. The pilot plays
# real blocks through Game.tick at a person's pace; A is pressed for it on the
# title, the select screen and after each ceremony. Own bundleID, so it never
# touches the real save. A few records are seeded so the select screen is not empty.
set -e
cd "$(dirname "$0")"
rm -rf poser_src && cp -R source poser_src
sed -i '' 's/^bundleID=.*/bundleID=de.kaikunze.krankline.poser/; s/^name=.*/name=KranKline Poser/' poser_src/pdxinfo
cat > poser_src/autoplay.lua <<'LUA'
local pilot, t, seeded = Pilot.new(6, 0.4), 0, false
function AUTOPLAY(G, inp, dt)
	t = t + dt
	if not seeded then
		seeded = true
		for i = 1, 9 do G.save.solved["2:" .. i] = { t = 100 + i * 7, s = 1 + (i % 3) } end
		for i = 2, 5 do G.save.solved["1:" .. i] = { t = 50 + i, s = 3 } end
		G.save.feats.first_lot = true; G.save.feats.village = true
		G.lots[2] = 10; for i = 1, 3 do G.save.solved["3:" .. i] = { t = 300, s = 2 } end; G.save.floors = 412; G.save.daily.streak = 3; G.save.daily.last = G.day - 1
	end
	if G.state == "play" then return Pilot.input(pilot, G, dt) end
	local out = { crank = 0 }
	if G.state == "title" and t > 9 then out.a = true; out.any = true; t = 0 end
	if G.state == "select" then
		-- tour the tabs: Daily, Feats, then the City lots, and start a block
		if t < 3 then G.tab, G.focus = 1, "tabs"
		elseif t < 6 then G.tab, G.focus, G.featCursor = 6, "lots", 2
		else G.tab, G.focus = 2, "lots"; G.lots[1] = 1 end
		if t > 9 then out.a = true; t = 0 end
	end
	if G.state == "solved" and G.t > Game.ceremonyEnd(G) + 3 then out.a = true; t = 0 end
	return out
end
LUA
sed -i '' 's/^import "ui\/screens"/import "ui\/screens"\nimport "autoplay"/' poser_src/main.lua
pdc poser_src KranKlinePoser.pdx
