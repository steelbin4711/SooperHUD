-- StreamAmp.lua : Video (HLS ueber WebView) und Audio (Radio ueber VLC) in einem Fenster
-- Listen: channels.txt (Video) und stations.txt (Audio), pro Zeile  Name|Stream-URL

local MAX = 500
local SROWS = 7                 -- Zeilen der Einstellungsliste
local VIS = 6                   -- Zeilen der Playlist
local DIMF = 0.7                -- DIM = 70 % der eingestellten Lautstaerke
local NAMEMAX = 40
local FILES = { 'channels.txt', 'stations.txt' }   -- Modus 1 = Video, 2 = Audio

local BASE = ''
local mode = 1
local lists = { {}, {} }
local stations = lists[1]
local now, last = 0, 0
local lastV, lastA = 0, 0
local vol, dim, paused = 70, false, false
local side = { 1, 1 }           -- Bedienfeld rechts (1) oder links (0), je Modus
local cfg = { bt = 1, bb = 0, bl = 0, br = 0 }
local top, sTop = 1, 1
local startT, pausedT, pauseAt, rewT = 0, 0, 0, 0
local trackTxt = ''
local inSettings = false
local first = true
local sub, ticks, tickPos = 0, 0, 0
local lagFix = 0                 -- Korrektur, wenn nach dem Neuladen weniger Zeitversatz moeglich war als gemerkt
local pendingRew = nil           -- { Zeitpunkt, Sekunden }: Zeitversatz nach dem Neuladen wiederherstellen
local tickAcc = 0                -- Ticker-Takt: 1,5 Zeichen je 200 ms (= 7,5 Zeichen/s)
local pendingName, pendingUrl = '', ''
local editIdx = 0
local queue, busy, busyT = {}, false, 0     -- VLC-Befehle
local vseq, vq = 0, {}                       -- Video-Befehle (stream_cmd.js)
local audioNow, audioStart = 0, 0
local subOn = false          -- Untertitel (Videomodus)
local vis, visOpen = 1, false        -- Anzeigeart des Spektrums
local maxOn, mscale = false, 100     -- Maximiert-Modus (nur Video)
local maxBase, maxWmax, maxRight = 1080, 1920, true
local prevX, prevY = 0, 0
local refreshing = false
local stopPending = 0
local BARH = 5
local audOn, dotsOn = nil, nil   -- Audio-Messungen nur aktiv, wenn gebraucht
local vidOn = false           -- Videofenster (WebView) nur sichtbar, solange ein Video laeuft
local VISNAMES = { 'Stereo-Balken', 'Wellenform', 'Punkte', 'Duenne Linien', 'Pegel-Kreis' }
local resumeFlag = 0           -- 1 = nach dem Neuladen den letzten Eintrag des Modus abspielen
local inPlaceOK = true          -- Vergroessern/Verkleinern ohne Neuladen versuchen (siehe ToggleMax)
local inPlaceFails = 0         -- Fehlversuche in Folge (ab 2 wird InPlace=0 gespeichert)
local probe = nil              -- laufender Test, ob das Videofenster die neue Groesse wirklich uebernommen hat
local pageW, pageId = 0, nil   -- zuletzt gemeldete Breite und Kennung der Videoseite (SizeReport)
local appliedWvW = 0           -- Breite der Videoflaeche, wie sie gerade gesetzt ist
local startSmall = false       -- beim ersten Laden war noch "maximiert" gespeichert: klein neu laden

local TW = 43                                -- Zeichen der Titelzeile
local SEP = ' \226\128\147 '                 -- ' (Halbgeviertstrich) ' markiert Ende/Anfang des Tickers

local function bang(s) SKIN:Bang(s) end

-- Gewolltes Neuladen: Markierung schreiben, damit das neu geladene Skin weiss, dass es nicht der erste Start ist
local function reload(pre)
	refreshing = true
	local f = io.open(BASE .. 'stream_reload.txt', 'w')
	if f then f:write('1') f:close() end
	bang(pre and ('[' .. pre .. '][!Refresh]') or '!Refresh')
end

local function chars(str)
	local t = {}
	for c in str:gmatch('[%z\1-\127\194-\244][\128-\191]*') do t[#t + 1] = c end
	return t
end

-- Titel aus radio_meta.txt: ungueltiges UTF-8 (Latin-1) umwandeln, HTML-Zeichen ersetzen
local function fixUtf8(str)
	if not str:find('[\128-\255]') then return str end
	local i, n, out, bad = 1, #str, {}, false
	while i <= n do
		local c = str:byte(i)
		local len = (c < 128 and 1) or (c >= 194 and c <= 223 and 2) or (c >= 224 and c <= 239 and 3) or (c >= 240 and c <= 244 and 4) or 0
		local ok = len > 0 and i + len - 1 <= n
		if ok then
			for k = 1, len - 1 do
				local b = str:byte(i + k)
				if b < 128 or b > 191 then ok = false break end
			end
		end
		if not ok then bad = true break end
		i = i + len
	end
	if not bad then return str end
	return (str:gsub('[\128-\255]', function(ch) local b = ch:byte(); return string.char(194 + (b >= 192 and 1 or 0), 128 + b % 64) end))
end

local ENT = { auml = 'ä', ouml = 'ö', uuml = 'ü', Auml = 'Ä', Ouml = 'Ö', Uuml = 'Ü', szlig = 'ß',
	eacute = 'é', egrave = 'è', ecirc = 'ê', agrave = 'à', aacute = 'á', acirc = 'â', iacute = 'í', oacute = 'ó',
	uacute = 'ú', ntilde = 'ñ', ccedil = 'ç', Eacute = 'É', nbsp = ' ', ndash = '–', mdash = '—', hellip = '…',
	apos = "'", quot = '', lt = '<', gt = '>', lsquo = "'", rsquo = "'", ldquo = '', rdquo = '', deg = '°', euro = '€' }

local function utf8char(n)
	if n < 128 then return string.char(n) end
	if n < 2048 then return string.char(192 + math.floor(n / 64), 128 + n % 64) end
	if n < 65536 then return string.char(224 + math.floor(n / 4096), 128 + math.floor(n / 64) % 64, 128 + n % 64) end
	return string.char(240 + math.floor(n / 262144), 128 + math.floor(n / 4096) % 64, 128 + math.floor(n / 64) % 64, 128 + n % 64)
end

local function htmlDec(str)
	str = str:gsub('&#[xX](%x+);', function(h) local n = tonumber(h, 16); return (n and n > 31 and n ~= 34) and utf8char(n) or '' end)
	str = str:gsub('&#(%d+);', function(d) local n = tonumber(d); return (n and n > 31 and n ~= 34) and utf8char(n) or '' end)
	str = str:gsub('&(%a+);', function(name) if name ~= 'amp' and ENT[name] then return ENT[name] end end)
	str = str:gsub('&amp;', '&')
	return str
end

local function clean(s)
	s = tostring(s or ''):gsub('[%c"#%[%]|]', ''):gsub('^%s+', ''):gsub('%s+$', '')
	return s
end

local function cleanUrl(s)
	s = clean(s):gsub('%s', '')
	if s == '' then return '' end
	if not s:match('^%a[%w+.-]*://') then s = 'http://' .. s end
	return s
end

-- ---------- Dateien ----------
local function loadList(m)
	local t = {}
	local f = io.open(BASE .. FILES[m], 'r')
	if f then
		for raw in f:lines() do
			local line = fixUtf8(raw:gsub('\r', ''):gsub('^\239\187\191', ''))
			local n, u = line:match('^([^|]*)|(.*)$')
			if n then
				n, u = clean(n):sub(1, NAMEMAX), cleanUrl(u)
				if n ~= '' and u ~= '' and #t < MAX then t[#t + 1] = { name = n, url = u } end
			end
		end
		f:close()
	end
	lists[m] = t
end

local function saveList()
	local f = io.open(BASE .. FILES[mode], 'w')
	if not f then return end
	for _, s in ipairs(stations) do f:write(s.name, '|', s.url, '\n') end
	f:close()
end

-- Groesse des maximierten Fensters: Hoehe = Arbeitsbereich (inkl. Leiste), Video 16:9
local function maxGeom()
	local total = math.floor(maxBase * mscale / 100)
	local w = math.min(maxWmax, math.floor(total * 16 / 9 + 0.5))
	return w, total - BARH
end

-- Fenster- und Videoflaeche (Breite/Hoehe des Skins, Lage und Groesse des WebView) je nach Modus
local function geom()
	local right = side[mode] == 1
	local g = {}
	if maxOn then
		local w, h = maxGeom()
		g.sw, g.wh = w, h + BARH
		if vidOn then
			local bl, br = cfg.bl, cfg.br
			g.wx, g.wy, g.ww, g.wvh = bl, cfg.bt, w - bl - br, h - cfg.bt
		else
			g.wx, g.wy, g.ww, g.wvh = 0, 0, 1, 1
		end
	else
		g.sw, g.wh = 960, 360
		if mode == 1 and vidOn then
			-- Video fuellt die ganze Flaeche; nur aktive 1-px-Raender am Fensterrand bleiben frei
			local vl = right and cfg.bl or 0
			local vr = right and 0 or cfg.br
			g.wx, g.wy, g.ww, g.wvh = (right and 0 or 320) + vl, cfg.bt, 640 - vl - vr, 360 - cfg.bt - cfg.bb
		else
			g.wx, g.wy, g.ww, g.wvh = 0, 0, 1, 1
		end
	end
	return g
end

local function saveCfg()
	local right = side[mode] == 1
	local f = io.open(BASE .. 'StreamSettings.inc', 'w')
	if not f then return end
	f:write('[Variables]\n')
	f:write('Mode=', mode, '\n')
	f:write('Volume=', vol, '\n')
	f:write('Dim=', dim and 1 or 0, '\n')
	f:write('SubOn=', subOn and 1 or 0, '\n')
	f:write('SideVideo=', side[1], '\n')
	f:write('SideAudio=', side[2], '\n')
	f:write('BorderTop=', cfg.bt, '\n')
	f:write('BorderBottom=', cfg.bb, '\n')
	f:write('BorderLeft=', cfg.bl, '\n')
	f:write('BorderRight=', cfg.br, '\n')
	-- abgeleitete Werte (Lage von Bedienfeld, Video/Spektrum und Webseite)
	f:write('VisStyle=', vis, '\n')
	f:write('MaxOn=', maxOn and 1 or 0, '\n')
	f:write('VidOn=', vidOn and 1 or 0, '\n')
	f:write('MaxScale=', mscale, '\n')
	f:write('MaxBase=', maxBase, '\n')
	f:write('MaxWmax=', maxWmax, '\n')
	f:write('MaxRight=', maxRight and 1 or 0, '\n')
	f:write('PrevX=', prevX, '\n')
	f:write('PrevY=', prevY, '\n')
	f:write('InPlace=', inPlaceOK and 1 or 0, '\n')
	f:write('InPlaceFail=', inPlaceFails, '\n')
	f:write('PX=', right and 640 or 0, '\n')
	f:write('LX=', right and 0 or 320, '\n')
	local g = geom()
	f:write('SkinWidth=', g.sw, '\nWinHeight=', g.wh, '\n')
	f:write('WvX=', g.wx, '\nWvY=', g.wy, '\nWvW=', g.ww, '\nWvH=', g.wvh, '\n')
	f:write('TabAV=', mode == 1 and 255 or 128, '\n')
	f:write('TabAA=', mode == 2 and 255 or 128, '\n')
	f:write('ModeLbl=', mode == 1 and 'VIDEO' or 'AUDIO', '\n')
	f:close()
	appliedWvW = g.ww
end

local function saveState()
	if mode == 1 then lastV = last else lastA = last end
	local f = io.open(BASE .. 'stream_state.txt', 'w')
	if not f then return end
	f:write((mode == 2 and now or audioNow), '\n', lastA, '\n', audioStart, '\n', lastV, '\n', resumeFlag, '\n', stopPending, '\n')
	-- Videomodus: Timer und Zeitversatz bleiben beim Neuladen (Vergroessern/Verkleinern) erhalten
	if mode == 1 and now > 0 then
		local pt = pausedT + (paused and (os.time() - pauseAt) or 0)
		f:write(startT, '\n', pt, '\n', rewT, '\n', os.time(), '\n')
	else
		f:write('0\n0\n0\n0\n')
	end
	f:close()
end

local function loadState()
	local f = io.open(BASE .. 'stream_state.txt', 'r')
	if not f then VSAVE = { 0, 0, 0, 0 } return 0, 0, 0, 0, 0, 0 end
	local a = tonumber(f:read('*l')) or 0
	local b = tonumber(f:read('*l')) or 0
	local c = tonumber(f:read('*l')) or 0
	local d = tonumber(f:read('*l')) or 0
	local e = tonumber(f:read('*l')) or 0
	local g = tonumber(f:read('*l')) or 0
	VSAVE = { tonumber(f:read('*l')) or 0, tonumber(f:read('*l')) or 0, tonumber(f:read('*l')) or 0, tonumber(f:read('*l')) or 0 }
	f:close()
	return a, b, c, d, e, g
end

-- ---------- Wiedergabe-Backends ----------
local function effVol() return math.floor(vol * ((dim and mode == 2) and DIMF or 1) + 0.5) end

-- Audio: VLC ueber StreamPlay.ps1 (Warteschlange, ein PowerShell-Lauf nach dem anderen)
local function flush()
	if busy or #queue == 0 then return end
	local f = io.open(BASE .. 'radio_cmd.txt', 'w')
	if not f then return end
	for _, c in ipairs(queue) do f:write(c, '\n') end
	f:close()
	queue = {}
	busy, busyT = true, 0
	bang('!CommandMeasure RunVlc Run')
end

local function send(cmd)
	local key = cmd:match('^(%a+)')
	if key == 'vol' or key == 'check' or key == 'meta' then
		for i = #queue, 1, -1 do
			if queue[i]:match('^(%a+)') == key then table.remove(queue, i) end
		end
	elseif key == 'play' or key == 'stop' then
		queue = {}
	end
	queue[#queue + 1] = cmd
	flush()
end

function Done() busy = false; flush() end

-- VLC sofort und unabhaengig von der Warteschlange beenden (StreamStop.ps1)
local function killVlc()
	bang('["powershell.exe" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' .. BASE .. 'StreamStop.ps1"]')
end

-- Video: Befehle als Skriptdatei, die die Webseite regelmaessig nachlaedt
local function esc(s) return (tostring(s):gsub('\\', '\\\\'):gsub('"', '\\"')) end

local function vsend(c)
	vseq = vseq + 1
	c.n = vseq
	vq[#vq + 1] = c
	while #vq > 12 do table.remove(vq, 1) end
	local f = io.open(BASE .. 'stream_cmd.js', 'w')
	if not f then return end
	local parts = {}
	for _, x in ipairs(vq) do
		local p = '{n:' .. x.n .. ',c:"' .. x.c .. '"'
		if x.u then p = p .. ',u:"' .. esc(x.u) .. '"' end
		if x.v then p = p .. ',v:' .. x.v end
		if x.d then p = p .. ',d:' .. x.d end
		if x.r then p = p .. ',r:1' end
		if x.s then p = p .. ',s:' .. x.s end
		parts[#parts + 1] = p .. '}'
	end
	f:write('window.__q=[', table.concat(parts, ','), '];\n')
	f:close()
end

local function bPlay(i)
	local s = stations[i]
	if not s then return end
	if mode == 2 then
		send('play|' .. s.url .. '|' .. effVol())
		send('meta|' .. s.url)
	else
		vsend({ c = 'play', u = s.url, v = effVol() / 100, s = subOn and 1 or 0 })
	end
end
local function bStop() if mode == 2 then send('stop') else vsend({ c = 'stop' }) end end
local function bPause() if mode == 2 then send('pause') else vsend({ c = 'pause' }) end end
local REW = { 20, 10 }          -- Sekunden zurueck je Modus: Video 20, Audio 10
local function rewSec() return REW[mode] end
local function bRew() if mode == 2 then send('rew') else vsend({ c = 'rew', d = REW[1] }) end end
local function bVol() if mode == 2 then send('vol|' .. effVol()) else vsend({ c = 'vol', v = effVol() / 100 }) end end

-- ---------- Anzeige ----------
local function tickerOn() return mode == 2 and now > 0 and #chars(trackTxt) > TW end

local function trackDisp()
	if now == 0 or mode ~= 2 then return '' end
	local c = chars(trackTxt)
	if #c <= TW then return trackTxt end
	local seq = chars(trackTxt .. SEP)
	local n, out = #seq, {}
	for k = 0, TW - 1 do out[k + 1] = seq[(tickPos + k) % n + 1] end
	return table.concat(out)
end

local function fmt(t)
	t = math.max(0, math.floor(t))
	return string.format('%02d:%02d:%02d', math.floor(t / 3600), math.floor(t / 60) % 60, t % 60)
end

local function fmtLag(t)
	t = math.max(0, math.floor(t))
	if t >= 3600 then return fmt(t) end
	return string.format('%02d:%02d', math.floor(t / 60), t % 60)
end

local function elapsed()
	if now == 0 then return 0 end
	local e = os.time() - startT - pausedT
	if paused then e = pauseAt - startT - pausedT end
	return e
end

local function lag()
	if now == 0 then return 0 end
	return math.max(0, pausedT + rewT - lagFix + (paused and (os.time() - pauseAt) or 0))
end

local function timerTexts()
	if now == 0 then return '', '' end
	local l = lag()
	return fmt(elapsed()), (l > 0 and ('TS -' .. fmtLag(l)) or 'LIVE')
end

local function showTimer()
	local a, b = timerTexts()
	bang('!SetVariable TimerTxt "' .. a .. '"')
	bang('!SetVariable TSTxt "' .. b .. '"')
	bang('[!UpdateMeter TimerText][!UpdateMeter TimerTS][!Redraw]')
end

local function push()
	if sTop > #stations - SROWS + 1 then sTop = #stations - SROWS + 1 end
	if sTop < 1 then sTop = 1 end
	bang('!SetVariable SCount ' .. math.max(0, math.min(SROWS, #stations - sTop + 1)))
	for i = 1, SROWS do
		local s = stations[sTop + i - 1]
		bang('!SetVariable SName' .. i .. ' "' .. (s and s.name or '') .. '"')
		bang('!SetVariable SUrl' .. i .. ' "' .. (s and s.url or '') .. '"')
	end
	if top > #stations - VIS + 1 then top = #stations - VIS + 1 end
	if top < 1 then top = 1 end
	bang('!SetVariable LCount ' .. math.min(VIS, #stations))
	for i = 1, VIS do
		local s = stations[top + i - 1]
		bang('!SetVariable LName' .. i .. ' "' .. (s and s.name or '') .. '"')
		bang('!SetVariable LPlay' .. i .. ' ' .. ((s and now == top + i - 1) and 1 or 0))
	end
	bang('!SetVariable Now ' .. now)
	bang('!SetVariable VisStyle ' .. vis)
	local wantAud = (mode == 2)         -- alle Audio-Messungen (eine Gruppe) nur im Audiomodus
	if audOn ~= wantAud then audOn = wantAud; bang(wantAud and '!EnableMeasureGroup Audio' or '!DisableMeasureGroup Audio') end
	for k = 1, #VISNAMES do bang('!SetVariable VisOn' .. k .. ' ' .. ((mode == 2 and vis == k) and 1 or 0)) end
	bang('!SetVariable VisSel ' .. ((inSettings and mode == 2) and 1 or 0))
	bang('!SetVariable VisMenu ' .. ((inSettings and mode == 2 and visOpen) and 1 or 0))
	bang('!SetVariable MaxBtn ' .. ((maxOn and not vidOn) and 1 or 0))
	bang('!SetVariable VisName "' .. VISNAMES[vis] .. '"')
	bang('!SetVariable VisOpen ' .. (visOpen and 1 or 0))
	bang('!SetVariable NowTxt "' .. ((now > 0 and stations[now]) and stations[now].name or '') .. '"')
	bang('!SetVariable TrackTxt "' .. trackDisp() .. '"')
	bang('!SetVariable VolTxt "' .. vol .. '"')
	bang('!SetVariable DimA ' .. (((mode == 2 and dim) or (mode == 1 and subOn)) and 255 or 128))
	bang('!SetVariable RewTxt ' .. (mode == 1 and '-20S' or '-10S'))
	bang('!SetVariable DimTxt ' .. (mode == 1 and 'SUB' or 'DIM'))
	bang('!SetVariable PauseA ' .. (paused and 255 or 191))
	bang('!SetVariable SideLeft ' .. (side[mode] == 0 and 1 or 0))
	bang('!SetVariable NewNameTxt "' .. (pendingName ~= '' and pendingName or 'Name (Klick)') .. '"')
	bang('!SetVariable NewUrlTxt "' .. (pendingUrl ~= '' and pendingUrl or 'Stream-URL (Klick)') .. '"')
	bang('!SetVariable BorderTop ' .. cfg.bt)
	bang('!SetVariable BorderBottom ' .. cfg.bb)
	bang('!SetVariable BorderLeft ' .. cfg.bl)
	bang('!SetVariable BorderRight ' .. cfg.br)
	local ta, tb = timerTexts()
	bang('!SetVariable TimerTxt "' .. ta .. '"')
	bang('!SetVariable TSTxt "' .. tb .. '"')
	bang('!SetVariable SFull ' .. (#stations >= MAX and 1 or 0))
	bang('[!HideMeterGroup HL][!UpdateMeter *][!Redraw]')
end

local function status(msg)
	bang('!SetVariable NowTxt "' .. msg .. '"')
	bang('[!UpdateMeter NowText][!Redraw]')
end

local function startStation(i)
	local s = stations[i]
	if not s then return end
	if mode == 1 and not vidOn then      -- Videofenster einblenden (Neuladen), dann startet der Sender von selbst
		vidOn, last, resumeFlag = true, i, 1
		saveState()
		saveCfg()
		reload()
		return
	end
	now, last = i, i
	paused, pausedT, rewT, trackTxt, tickPos, lagFix = false, 0, 0, '', 0, 0
	startT = os.time()
	if mode == 2 then audioNow, audioStart = i, startT end
	saveState()
	bPlay(i)
	push()
end

function Initialize()
	BASE = SKIN:GetVariable('CURRENTPATH')
	mode = tonumber(SKIN:GetVariable('Mode')) or 1
	if mode ~= 2 then mode = 1 end
	vol = tonumber(SKIN:GetVariable('Volume')) or 70
	dim = (tonumber(SKIN:GetVariable('Dim')) or 0) == 1
	subOn = (tonumber(SKIN:GetVariable('SubOn')) or 0) == 1
	side[1] = tonumber(SKIN:GetVariable('SideVideo')) or 1
	side[2] = tonumber(SKIN:GetVariable('SideAudio')) or 1
	cfg.bt = tonumber(SKIN:GetVariable('BorderTop')) or 1
	cfg.bb = tonumber(SKIN:GetVariable('BorderBottom')) or 0
	cfg.bl = tonumber(SKIN:GetVariable('BorderLeft')) or 0
	cfg.br = tonumber(SKIN:GetVariable('BorderRight')) or 0
	loadList(1)
	loadList(2)
	stations = lists[mode]
	vis = tonumber(SKIN:GetVariable('VisStyle')) or 1
	if vis < 1 or vis > #VISNAMES then vis = 1 end
	maxOn = (tonumber(SKIN:GetVariable('MaxOn')) or 0) == 1 and mode == 1
	vidOn = (tonumber(SKIN:GetVariable('VidOn')) or 0) == 1 and mode == 1
	inPlaceOK = (tonumber(SKIN:GetVariable('InPlace')) or 1) == 1
	inPlaceFails = tonumber(SKIN:GetVariable('InPlaceFail')) or 0
	-- Wurde das Skin von diesem Skript neu geladen (Markierungsdatei), oder ist es ein frischer Start?
	local internal = false
	local mf = io.open(BASE .. 'stream_reload.txt', 'r')
	if mf then internal = true; mf:close(); os.remove(BASE .. 'stream_reload.txt') end
	mscale = tonumber(SKIN:GetVariable('MaxScale')) or 100
	maxBase = tonumber(SKIN:GetVariable('MaxBase')) or 1080
	maxWmax = tonumber(SKIN:GetVariable('MaxWmax')) or 1920
	maxRight = (tonumber(SKIN:GetVariable('MaxRight')) or 1) == 1
	prevX = tonumber(SKIN:GetVariable('PrevX')) or 0
	prevY = tonumber(SKIN:GetVariable('PrevY')) or 0
	local an, al, ast, lv, rf, sp = loadState()
	audioNow, audioStart, lastA, lastV, resumeFlag, stopPending = an, ast, al, lv, rf, sp
	if lastA > #lists[2] then lastA = 0 end
	if lastV > #lists[1] then lastV = 0 end
	if audioNow > #lists[2] then audioNow = 0 end
	last = (mode == 1) and lastV or lastA
	if mode == 2 then
		now, startT = audioNow, audioStart
		if now > 0 and startT == 0 then startT = os.time() end
	else
		now = 0                  -- Video startet nach dem Neuladen nicht von selbst
	end
	-- Beim frischen Start immer in der kleinen Ansicht beginnen: gespeichertes "maximiert" verwerfen und klein neu laden
	if maxOn and not internal then
		maxOn, vidOn = false, false
		startSmall = true
	end
	-- Befehlsdatei zuruecksetzen; im maximierten Zustand (nach einem gewollten Neuladen) die Seite darueber informieren
	vq, vseq = {}, 0
	local f = io.open(BASE .. 'stream_cmd.js', 'w')
	if f then f:write('window.__q=[];\n') f:close() end
	if maxOn then
		vseq = vseq + 1
		vq[1] = { n = vseq, c = 'max', v = 1 }
		local f2 = io.open(BASE .. 'stream_cmd.js', 'w')
		if f2 then f2:write('window.__q=[{n:', vseq, ',c:"max",v:1}];\n') f2:close() end
	end
end

function Update()
	if first then
		first = false
		if startSmall then
			-- Fenster an die Stelle vor dem Maximieren zurueck und mit kleiner Ansicht neu laden
			saveCfg()
			saveState()
			local mv = (prevX ~= 0 or prevY ~= 0) and ('!Move ' .. prevX .. ' ' .. prevY) or nil
			reload(mv)
			return ''
		end
		if vidOn and resumeFlag ~= 1 then      -- Video-Flaeche ohne Wiedergabe (z. B. nach Absturz): einklappen
			vidOn = false
			saveCfg()
			reload()
			return ''
		end
		saveCfg()
		push()
		os.remove(BASE .. 'radio_alive.txt')
		if stopPending == 1 or (mode == 1 and audioNow > 0) then   -- Audio laeuft evtl. noch von vorher: beenden
			if mode == 1 then send('stop') end
			stopPending = 0
			audioNow = 0
			saveState()
		elseif mode == 2 and now > 0 then
			send('check')
		end
		if resumeFlag == 1 then                 -- nach Moduswechsel: letzten Eintrag dieses Modus abspielen
			resumeFlag = 0
			local i = last
			if i < 1 or not stations[i] then i = 1 end
			if stations[i] then
				startStation(i)
				-- Video nach Vergroessern/Verkleinern: Timer und Zeitversatz wiederherstellen (Stand hoechstens 2 min alt)
				local vs = VSAVE or { 0, 0, 0, 0 }
				if mode == 1 and now > 0 and vs[1] > 0 and os.time() - vs[4] < 120 then
					startT, pausedT, rewT, lagFix = vs[1], vs[2], vs[3], 0
					local lg = pausedT + rewT
					if lg > 0 then pendingRew = { os.time() + 5, lg } end   -- erst senden, wenn der Player geladen hat
					saveState()
					push()
				end
				VSAVE = nil
			else saveState() end
		end
		return ''
	end
	if pendingRew and os.time() >= pendingRew[1] then
		if mode == 1 and now > 0 then vsend({ c = 'rew', d = pendingRew[2], r = true }) end
		pendingRew = nil
	end
	if probe and os.time() > probe.deadline then ProbeFailed() end
	sub = sub + 1
	if tickerOn() then
		tickAcc = tickAcc + 1.5
		local stp = math.floor(tickAcc)
		tickAcc = tickAcc - stp
		tickPos = tickPos + stp
		bang('!SetVariable TrackTxt "' .. trackDisp() .. '"')
		bang('[!UpdateMeter TrackText][!Redraw]')
	end
	if sub % 5 ~= 0 then return '' end
	ticks = ticks + 1
	if busy then
		busyT = busyT + 1
		if busyT > 12 then busy = false end
	end
	if mode == 2 then
		local f = io.open(BASE .. 'radio_alive.txt', 'r')
		if f then
			local a = f:read('*l')
			f:close()
			os.remove(BASE .. 'radio_alive.txt')
			if a == 'novlc' then
				now, audioNow, paused = 0, 0, false
				saveState(); push()
				status('VLC nicht gefunden')
			elseif a == '0' and now > 0 then
				now, audioNow, paused = 0, 0, false
				saveState(); push()
			end
		end
		local m = io.open(BASE .. 'radio_meta.txt', 'r')
		if m then
			local t = clean(htmlDec(fixUtf8((m:read('*l') or ''):gsub('^\239\187\191', ''))))
			local tc = chars(t)
			if #tc > 120 then t = table.concat(tc, '', 1, 120) end
			m:close()
			os.remove(BASE .. 'radio_meta.txt')
			if t ~= trackTxt then
				trackTxt, tickPos = t, 0
				bang('!SetVariable TrackTxt "' .. trackDisp() .. '"')
				bang('[!UpdateMeter TrackText][!Redraw]')
			end
		end
		if now > 0 and not paused then
			if ticks % 30 == 0 then send('check') end
			if ticks % 20 == 0 and stations[now] then send('meta|' .. stations[now].url) end
		end
	end
	showTimer()
	flush()
	return ''
end

-- ---------- Bedienung ----------
function Play(i)
	i = tonumber(i)
	if not stations[i] then return end
	startStation(i)
end

function PlaySlot(n)
	local i = top + tonumber(n) - 1
	if now == i and not paused then return end
	if now == i and paused then return Pause() end
	Play(i)
end

function PlayLast()
	if now > 0 then
		if paused then Pause() end
		return
	end
	local i = last
	if i < 1 or not stations[i] then i = 1 end
	if stations[i] then startStation(i) end
end

-- Videofenster einklappen: Hintergrund wird sichtbar (Neuladen mit 1 x 1 px WebView)
local function collapseVideo()
	if mode ~= 1 or not vidOn then return false end
	vidOn = false
	saveState()
	saveCfg()
	reload()
	return true
end

function Stop()
	now, paused = 0, false
	if mode == 2 then audioNow = 0 end
	saveState()
	bStop()
	if collapseVideo() then return end
	push()
end

function Pause()
	if now == 0 then return end
	if paused then
		pausedT = pausedT + (os.time() - pauseAt)
		paused = false
	else
		pauseAt = os.time()
		paused = true
	end
	bPause()
	push()
end

function Rewind()
	if now == 0 then return end
	local wall = os.time() - startT
	local room = wall - lag()
	if room <= 0 then return end
	rewT = rewT + math.min(rewSec(), room)
	bRew()
	showTimer()
end

-- Klick auf die Zeitversatz-Anzeige (TS -xx:xx): zurueck zum Live-Punkt
function GoLive()
	if now == 0 then return end
	if lag() <= 0 and not paused then return end
	paused, pausedT, rewT, lagFix = false, 0, 0, 0
	if mode == 2 then
		bPlay(now)                       -- Audio: Stream neu verbinden = live (Gesamtzeit bleibt)
	else
		vsend({ c = 'live' })
	end
	saveState()
	push()
	showTimer()
end

-- Rueckmeldung der Webseite: so viele Sekunden konnte nach dem Neuladen tatsaechlich zurueckgespult werden
function SetAchieved(n)
	n = tonumber(n) or 0
	if now == 0 then return end
	lagFix = math.max(0, pausedT + rewT - n)
	showTimer()
end

function ToggleDim()
	if mode == 1 then                       -- Videomodus: Untertitel an/aus
		subOn = not subOn
		saveCfg()
		vsend({ c = 'sub', s = subOn and 1 or 0 })
		push()
		return
	end
	dim = not dim
	saveCfg()
	if now > 0 then bVol() end
	push()
end

function VolStep(d)
	vol = math.max(0, math.min(100, vol + tonumber(d)))
	saveCfg()
	if now > 0 then bVol() end
	push()
end

function SetVol(n)
	n = tonumber(n)
	if n == vol then n = n - 10 end
	vol = math.max(0, math.min(100, n))
	saveCfg()
	if now > 0 then bVol() end
	push()
end

function Scroll(d)
	if inSettings then sTop = sTop + tonumber(d) else top = top + tonumber(d) end
	push()
end

-- Modus wechseln (Video | Audio): laufende Wiedergabe endet, das Skin wird neu geladen
function SetMode(m)
	m = tonumber(m)
	if m == mode or (m ~= 1 and m ~= 2) then return end
	if mode == 2 then
		killVlc()                       -- Audio endet sicher, auch wenn das Neuladen die Warteschlange verwirft
		stopPending = 1
	elseif now > 0 then
		bStop()
	end
	now, audioNow = 0, 0
	if mode == 1 then lastV = last else lastA = last end
	mode = m
	last = (m == 1) and lastV or lastA
	resumeFlag = 1
	vidOn = (m == 1) and #lists[1] > 0
	saveState()
	saveCfg()
	reload()
end

-- Bedienfeld links/rechts (gilt fuer den aktuellen Modus)
function ToggleSide()
	side[mode] = 1 - side[mode]
	if mode == 1 and now > 0 then resumeFlag = 1 end     -- Video laeuft nach dem Neuladen weiter
	saveState()
	saveCfg()
	reload()
end

-- Skin wird geschlossen: VLC beenden (nicht bei Neuladen)
function OnClose()
	if refreshing then return end
	if vidOn then vidOn = false; saveCfg() end
	if mode == 2 and now > 0 or audioNow > 0 then
		killVlc()
		audioNow = 0
		if mode == 2 then now = 0 end
		stopPending = 1
		saveState()
	end
end

-- Anzeigeart des Spektrums
function ToggleVisMenu()
	visOpen = not visOpen
	push()
end

function SetVis(n)
	n = tonumber(n)
	if n and n >= 1 and n <= #VISNAMES then vis = n end
	visOpen = false
	saveCfg()
	push()
end

-- Monitor (Arbeitsbereich), auf dem das Skin liegt
local function rv(n) return tonumber(SKIN:ReplaceVariables('#' .. n .. '#')) end

local function monitor()
	local cx, cy = rv('CURRENTCONFIGX') or 0, rv('CURRENTCONFIGY') or 0
	local cw, ch = rv('CURRENTCONFIGWIDTH') or 960, rv('CURRENTCONFIGHEIGHT') or 360
	local mx, my = cx + cw / 2, cy + ch / 2
	local best, bd
	for i = 1, 16 do
		local x, y, w, h = rv('SCREENAREAX@' .. i), rv('SCREENAREAY@' .. i), rv('SCREENAREAWIDTH@' .. i), rv('SCREENAREAHEIGHT@' .. i)
		if x and y and w and h and w > 0 and h > 0 then
			local dx = math.max(x - mx, 0, mx - (x + w))
			local dy = math.max(y - my, 0, my - (y + h))
			local d = dx * dx + dy * dy
			if not bd or d < bd then best, bd = { x, y, w, h, i }, d end
		end
	end
	if not best then
		best = { rv('PSCREENAREAX') or 0, rv('PSCREENAREAY') or 0, rv('PSCREENAREAWIDTH') or 1920, rv('PSCREENAREAHEIGHT') or 1080, 0 }
	end
	bang('!Log "StreamAmp Maximieren: Skin ' .. cx .. ',' .. cy .. ' ' .. cw .. 'x' .. ch .. ' -> Monitor ' .. best[5] .. ' Arbeitsbereich ' .. best[1] .. ',' .. best[2] .. ' ' .. best[3] .. 'x' .. best[4] .. '" Notice')
	return best[1], best[2], best[3], best[4]
end

-- ---------- Maximieren / Verkleinern ohne Neuladen (Zeitversatz bleibt erhalten) ----------
-- Beim Neuladen des Skins gaebe es auch ein neues Videofenster: der Puffer und damit der Zeitversatz waeren weg.
-- Darum wird zuerst versucht, nur die Groesse zu aendern (Variablen, Fenster, WebView-Flaeche). Die Videoseite meldet ihre
-- tatsaechliche Groesse zurueck (SizeReport); stimmt sie nach 3 Sekunden nicht, wird wie frueher neu geladen
-- (Timer und Zeitversatz werden dann wiederhergestellt) und "InPlace=0" gespeichert, damit es nicht jedes Mal wartet.

-- neue Geometrie auf das laufende Skin anwenden
local function applyGeom()
	local g = geom()
	bang('!SetVariable MaxOn ' .. (maxOn and 1 or 0))
	bang('!SetVariable SkinWidth ' .. g.sw)
	bang('!SetVariable WinHeight ' .. g.wh)
	bang('!SetVariable BtnY ' .. (g.wh - 37))
	bang('!SetVariable WvX ' .. g.wx)
	bang('!SetVariable WvY ' .. g.wy)
	bang('!SetVariable WvW ' .. g.ww)
	bang('!SetVariable WvH ' .. g.wvh)
	bang('!SetOption WebView X ' .. g.wx)
	bang('!SetOption WebView Y ' .. g.wy)
	bang('!SetOption WebView W ' .. g.ww)
	bang('!SetOption WebView H ' .. g.wvh)
	bang('[!UpdateMeasure WebView][!UpdateMeter *][!Redraw]')
	return g
end

-- Versuch ohne Neuladen; gibt true zurueck, wenn er gestartet wurde
local function tryInPlace(mv)
	if not (inPlaceOK and mode == 1 and vidOn and now > 0) then return false end
	local oldW = appliedWvW
	saveState()
	saveCfg()                       -- schreibt die neuen Werte auch in StreamSettings.inc (falls doch neu geladen wird)
	if mv then bang('[' .. mv .. ']') end
	local g = applyGeom()
	local scale = (pageW > 0 and oldW > 0) and (pageW / oldW) or nil
	probe = { deadline = os.time() + 3, expect = scale and (g.ww * scale) or nil, id = pageId, gotId = nil }
	vsend({ c = 'max', v = maxOn and 1 or 0 })
	push()
	return true
end

-- Rueckmeldung der Videoseite: aktuelle Groesse (CSS-Pixel) und Kennung dieser Seiteninstanz
function SizeReport(w, h, id)
	w, h = tonumber(w) or 0, tonumber(h) or 0
	local newId = tonumber(id)
	if probe then
		local reloaded = (probe.id ~= nil and newId ~= nil and newId ~= probe.id)
		local ok = true
		if probe.expect then ok = math.abs(w - probe.expect) <= math.max(8, probe.expect * 0.06) end
		if ok then
			probe = nil
			if inPlaceFails ~= 0 then inPlaceFails = 0; saveCfg() end
			if reloaded and now > 0 then
				-- das WebView hat die Seite neu geladen: Wiedergabe, Timer und Zeitversatz wiederherstellen
				bang('!Log "StreamAmp: Videoseite wurde beim Vergroessern neu geladen" Notice')
				lagFix = 0
				local lg = pausedT + rewT
				bPlay(now)
				if lg > 0 then pendingRew = { os.time() + 5, lg } end
			end
		end
	end
	pageW, pageId = w, newId or pageId
end

function ProbeFailed()
	probe = nil
	inPlaceFails = inPlaceFails + 1
	if inPlaceFails >= 2 then inPlaceOK = false end      -- zweimal nacheinander: nicht mehr versuchen (InPlace=0)
	bang('!Log "StreamAmp: Videofenster uebernahm die neue Groesse nicht ohne Neuladen - lade neu" Warning')
	if now > 0 then resumeFlag = 1 end
	saveState()
	saveCfg()
	reload()
end

-- Maximieren / Verkleinern des Videos (nur Videomodus)
function ToggleMax()
	if mode ~= 1 or probe then return end
	local cx = rv('CURRENTCONFIGX') or 0
	local cy = rv('CURRENTCONFIGY') or 0
	local mv
	if maxOn then
		maxOn = false
		mv = '!Move ' .. prevX .. ' ' .. prevY
	else
		prevX, prevY = cx, cy
		local mx, my, mw, mh = monitor()
		maxBase, maxWmax = mh, mw
		maxRight = (cx + 480) > (mx + mw / 2)       -- Skin liegt in der rechten Bildschirmhaelfte
		maxOn = true
		local w, h = maxGeom()
		local tx = maxRight and (mx + mw - w) or mx
		mv = '!Move ' .. math.floor(tx) .. ' ' .. math.floor(my)
	end
	if tryInPlace(mv) then return end
	if now > 0 then resumeFlag = 1 end
	saveState()
	saveCfg()
	reload(mv)
end

-- Groesse im Maximiert-Modus aendern (16:9 bleibt), am Bildschirmrand verankert
function MaxScale(d)
	if not maxOn or probe then return end
	local ow = maxGeom()
	mscale = math.max(40, math.min(100, mscale + tonumber(d)))
	local nw = maxGeom()
	local cx = rv('CURRENTCONFIGX') or 0
	local cy = rv('CURRENTCONFIGY') or 0
	if maxRight then cx = cx + ow - nw end
	local mv = '!Move ' .. math.floor(cx) .. ' ' .. math.floor(cy)
	if tryInPlace(mv) then return end
	if now > 0 then resumeFlag = 1 end
	saveState()
	saveCfg()
	reload(mv)
end

-- ---------- Einstellungsseite ----------
function ToggleSettings()
	inSettings = not inSettings
	bang('!SetVariable Settings ' .. (inSettings and 1 or 0))
	visOpen = false
	push()
end

function ToggleBorder(n)
	local key = ({ 'bt', 'bb', 'bl', 'br' })[tonumber(n)]
	if not key then return end
	cfg[key] = 1 - cfg[key]
	saveCfg()
	push()
end

function StartNewName() editIdx = 0; bang('!CommandMeasure InputName "ExecuteBatch 1"') end
function StartNewUrl() editIdx = 0; bang('!CommandMeasure InputUrl "ExecuteBatch 1"') end
function StartRename(i) editIdx = sTop + tonumber(i) - 1; bang('!CommandMeasure InputName "ExecuteBatch 1"') end
function StartUrl(i) editIdx = sTop + tonumber(i) - 1; bang('!CommandMeasure InputUrl "ExecuteBatch 1"') end

function NameInput(text)
	local n = clean(text):sub(1, NAMEMAX)
	if n == '' then return end
	if editIdx > 0 and stations[editIdx] then
		stations[editIdx].name = n
		saveList()
	else
		pendingName = n
	end
	push()
end

function UrlInput(text)
	local u = cleanUrl(text)
	if u == '' then return end
	if editIdx > 0 and stations[editIdx] then
		stations[editIdx].url = u
		saveList()
		if now == editIdx then startStation(editIdx) end
	else
		pendingUrl = u
	end
	push()
end

function AddStation()
	if #stations >= MAX then return end
	if pendingName == '' then status('Bitte zuerst einen Namen eingeben') return end
	if pendingUrl == '' then status('Bitte die Stream-URL eingeben') return end
	stations[#stations + 1] = { name = pendingName, url = pendingUrl }
	pendingName, pendingUrl = '', ''
	saveList()
	push()
end

function Remove(i)
	i = sTop + tonumber(i) - 1
	if not stations[i] then return end
	table.remove(stations, i)
	if last == i then last = 0 elseif last > i then last = last - 1 end
	if now == i then
		now, paused = 0, false
		if mode == 2 then audioNow = 0 end
		bStop()
	elseif now > i then
		now = now - 1
		if mode == 2 then audioNow = now end
	end
	saveState()
	saveList()
	if mode == 1 and now == 0 and collapseVideo() then return end
	push()
end

function Move(i, d)
	i, d = sTop + tonumber(i) - 1, tonumber(d)
	local j = i + d
	if not stations[i] or not stations[j] then return end
	stations[i], stations[j] = stations[j], stations[i]
	if now == i then now = j elseif now == j then now = i end
	if last == i then last = j elseif last == j then last = i end
	if mode == 2 then audioNow = now end
	if j < sTop then sTop = j elseif j > sTop + SROWS - 1 then sTop = j - SROWS + 1 end
	saveState()
	saveList()
	push()
end
