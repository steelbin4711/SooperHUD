-- IntuitiveKeys: Stoppuhr fuer Animation (Frames statt Millisekunden)
-- Zeitformat mm:ss:ff, "Keyframes" statt Runden. Rainmeter ruft Update() zyklisch auf.

FPS_VALUES = { 24, 25, 30000 / 1001, 30, 50, 60 }          -- echte Bildraten
FPS_BASE   = { 24, 25, 30, 30, 50, 60 }                    -- Zaehlbasis fuer ff (Non-Drop-Frame-Timecode)
FPS_NUMS   = { '24', '25', '29,97', '30', '50', '60' }
VISIBLE = 5                                                -- sichtbare Key-Zeilen (darunter: Symbolleiste)

function Initialize()
	sStateFile = SELF:GetOption('StateFile', '')
	running = false
	accumMs = 0
	fpsIndex = 1
	keys = {}
	offset = 0
	lastN = -1
	dirty = true
	inSettings = false
	BASE = SKIN:GetVariable('CURRENTPATH')
	LoadCfg()
	LoadState()
end

-- ---------- Hilfsfunktionen ----------

local function split(str)
	local t, start = {}, 1
	while true do
		local pos = string.find(str, '|', start, true)
		if not pos then
			t[#t + 1] = string.sub(str, start)
			break
		end
		t[#t + 1] = string.sub(str, start, pos - 1)
		start = pos + 1
	end
	return t
end

local function setvar(name, value)
	-- keine Anfuehrungszeichen: Werte duerfen keine Leerzeichen enthalten
	SKIN:Bang('!SetVariable', name, tostring(value))
end

-- verstrichene Zeit in ms. os.clock() liefert unter Windows Wanduhrzeit; zur Sicherheit wird
-- gegen os.time() geprueft und bei starker Abweichung auf Sekundenaufloesung zurueckgefallen.
function ElapsedMs()
	if not running then return accumMs end
	local c = os.clock() - startClock
	local t = os.time() - startTime
	if math.abs(c - t) > 2 then c = t end
	return accumMs + c * 1000
end

function FrameAt(ms)
	return math.floor(ms / 1000 * FPS_VALUES[fpsIndex] + 1e-6)
end

function Timecode(n)
	local base = FPS_BASE[fpsIndex]
	local ff = n % base
	local totalSec = (n - ff) / base
	local ss = totalSec % 60
	local mm = (totalSec - ss) / 60
	return string.format('%02d:%02d:%02d', mm, ss, ff)
end

-- ---------- Zustand speichern / laden ----------

function SaveState()
	if sStateFile == '' then return end
	local f = io.open(sStateFile, 'w')
	if not f then return end
	f:write(fpsIndex, '|', string.format('%d', math.floor(accumMs)), '\n')
	for _, k in ipairs(keys) do
		f:write(k.tc, '|', k.frame, '|', k.delta, '\n')
	end
	f:close()
end

function LoadState()
	if sStateFile == '' then return end
	local f = io.open(sStateFile, 'r')
	if not f then return end
	local first = true
	for line in f:lines() do
		if first then
			local p = split(line)
			local idx = tonumber(p[1]) or 1
			if idx >= 1 and idx <= #FPS_VALUES then fpsIndex = idx end
			accumMs = tonumber(p[2]) or 0
			first = false
		else
			local p = split(line)
			if p[1] and p[2] then
				keys[#keys + 1] = { tc = p[1], frame = tonumber(p[2]) or 0, delta = tonumber(p[3]) or 0 }
			end
		end
	end
	f:close()
	offset = math.max(0, #keys - VISIBLE)
end

-- ---------- Anzeige ----------

local function pushTime(ms)
	local n = FrameAt(ms)
	lastN = n
	setvar('Timecode', (running or n > 0) and Timecode(n) or '--:--:--')   -- gestoppt bei Frame 0 (vor Start / nach Reset): Striche
	setvar('TotalFrames', string.format('%d', n))
end

local function pushAll()
	if inSettings then return end
	pushTime(ElapsedMs())
	setvar('StartLabel', running and 'Stopp' or 'Start')
	setvar('FpsNum', FPS_NUMS[fpsIndex])
	setvar('FpsIndex', fpsIndex)

	local maxOffset = math.max(0, #keys - VISIBLE)
	if offset > maxOffset then offset = maxOffset end
	if offset < 0 then offset = 0 end

	for r = 1, VISIBLE do
		local k = keys[offset + r]
		if k then
			setvar('KeyN' .. r, offset + r)
			setvar('KeyT' .. r, k.tc)
			setvar('KeyF' .. r, k.frame)
			setvar('KeyD' .. r, ((k.delta >= 0) and '+' or '') .. k.delta)
			SKIN:Bang('!ShowMeter', 'KeyName' .. r)
			SKIN:Bang('!ShowMeter', 'KeyTime' .. r)
			SKIN:Bang('!ShowMeter', 'KeyFrame' .. r)
		else
			SKIN:Bang('!HideMeter', 'KeyName' .. r)
			SKIN:Bang('!HideMeter', 'KeyTime' .. r)
			SKIN:Bang('!HideMeter', 'KeyFrame' .. r)
		end
	end

	SKIN:Bang('!UpdateMeter', 'BtnStart')
	SKIN:Bang('!UpdateMeter', 'FpsText')
	SKIN:Bang('!UpdateMeterGroup', 'KeyRows')
	SKIN:Bang('!UpdateMeterGroup', 'FpsOptions')
	if #keys > VISIBLE then
		SKIN:Bang('!ShowMeter', 'ScrollHint')
	else
		SKIN:Bang('!HideMeter', 'ScrollHint')
	end
	SKIN:Bang('!Redraw')
end

function Update()
	if dirty then
		dirty = false
		pushAll()
	end
	if running then
		local ms = ElapsedMs()
		if FrameAt(ms) ~= lastN then
			pushTime(ms)
		end
	end
	return running and 1 or 0
end

-- ---------- Bedienung ----------

function Toggle()
	if running then
		accumMs = ElapsedMs()
		running = false
		SaveState()
	else
		startClock = os.clock()
		startTime = os.time()
		running = true
	end
	dirty = true
	return true
end

function Keyframe()
	local n = FrameAt(ElapsedMs())
	local prev = (#keys > 0) and keys[#keys].frame or 0
	keys[#keys + 1] = { tc = Timecode(n), frame = n, delta = n - prev }
	offset = math.max(0, #keys - VISIBLE)
	SaveState()
	dirty = true
	return true
end

function Reset()
	running = false
	accumMs = 0
	keys = {}
	offset = 0
	SaveState()
	dirty = true
	return true
end

function SetFps(i)
	if i < 1 or i > #FPS_VALUES then return false end
	fpsIndex = i
	SaveState()
	dirty = true
	return true
end

function Scroll(delta)
	offset = offset + delta
	dirty = true
	return true
end


-- ---------- Einstellungen (Rand) ----------
function LoadCfg()
	CFG = {
		bt = tonumber(SKIN:GetVariable('BorderTop')) or 1,
		bb = tonumber(SKIN:GetVariable('BorderBottom')) or 0,
		bl = tonumber(SKIN:GetVariable('BorderLeft')) or 0,
		br = tonumber(SKIN:GetVariable('BorderRight')) or 0,
	}
end

function SaveCfg()
	local f = io.open(BASE .. 'IntuitiveKeysSettings.inc', 'w')
	if not f then return end
	f:write('[Variables]\n')
	f:write('BorderTop=', CFG.bt, '\n')
	f:write('BorderBottom=', CFG.bb, '\n')
	f:write('BorderLeft=', CFG.bl, '\n')
	f:write('BorderRight=', CFG.br, '\n')
	f:close()
end

function ToggleBorder(n)
	local key = ({ 'bt', 'bb', 'bl', 'br' })[tonumber(n)]
	if not key then return false end
	CFG[key] = 1 - CFG[key]
	SaveCfg()
	setvar('BorderTop', CFG.bt)
	setvar('BorderBottom', CFG.bb)
	setvar('BorderLeft', CFG.bl)
	setvar('BorderRight', CFG.br)
	SKIN:Bang('[!UpdateMeterGroup Borders][!UpdateMeterGroup SetPage][!Redraw]')
	return true
end

-- Zahnrad: Einstellungsseite ein-/ausblenden (die Stoppuhr laeuft im Hintergrund weiter)
function ToggleSettings()
	inSettings = not inSettings
	setvar('Settings', inSettings and 1 or 0)
	if inSettings then
		SKIN:Bang('[!HideMeterGroup Main][!HideMeterGroup KeyRows][!HideMeterGroup FpsOptions][!HideMeter ScrollHint][!HideMeterGroup HL]')
	else
		SKIN:Bang('[!ShowMeterGroup Main][!HideMeterGroup HL]')
		dirty = true
	end
	SKIN:Bang('[!UpdateMeterGroup SetPage][!Redraw]')
	return true
end
