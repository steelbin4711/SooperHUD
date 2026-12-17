-- CPULoad.lua : CPU-Last (Graph); Temperatur und Luefter gehen als Balken ans Fenster CPUHealth
-- Datenquellen: 1 = Rainmeter (nur CPU-Last), 2 = HWiNFO (Sensoren aus der Registry)

local NHW = 24
local COLORS = { {255,255,255}, {90,200,250}, {80,220,120}, {255,190,60}, {255,130,50}, {255,80,80}, {230,100,220}, {150,130,255} }

local BASE = ''
local RES = ''                 -- Ordner @Resources (gemeinsame Einstellungen)
local BARS = ''                -- Konfigurationsname des Balken-Fensters
local source, colIdx = 1, 1
local tColIdx, tempMax, tTransp = 6, 100, 0          -- Farbe und Hoechstwert (obere Skalengrenze) des Temperatur-Graphen
local sel = { load = '', temp = '', fan = '' }     -- gewaehlte HWiNFO-Sensoren (Schluessel = Sensor / Label)
local cfg = { bt = 1, bb = 0, bl = 0, br = 0 }
local inSettings = false
local entries = {}                                 -- erkannte HWiNFO-Eintraege {key, label, kind, raw}
local lists = { load = {}, temp = {}, fan = {} }
local fanMax = 2000
local first = true
local hwEnabled = nil
local cpuName, lastName = '', nil   -- eigener Name (leer = automatisch aus der Registry)
local NAMEMAX = 40

local function bang(s) SKIN:Bang(s) end

-- Variable im Balken-Fenster setzen (wirkt nur, wenn dieses Fenster geladen ist)
local function bars() end   -- (Balken-Fenster entfaellt)

local function clean(s)
	s = tostring(s or ''):gsub('[%c"#%[%]|]', ''):gsub('^%s+', ''):gsub('%s+$', '')
	return s
end

local function mval(name)
	local m = SKIN:GetMeasure(name)
	return m and m:GetStringValue() or ''
end

local function saveCfg()
	local f = io.open(RES .. 'SysSettings.inc', 'w')
	if not f then return end
	f:write('\239\187\191[Variables]\n')
	f:write('CpuName=', cpuName, '\n')
	f:write('Source=', source, '\n')
	f:write('SelLoad=', sel.load, '\n')
	f:write('SelTemp=', sel.temp, '\n')
	f:write('SelFan=', sel.fan, '\n')
	f:write('ColIdx=', colIdx, '\n')
	f:write('TColIdx=', tColIdx, '\nTempMax=', tempMax, '\nTempTransp=', tTransp, '\n')
	f:write('BorderTop=', cfg.bt, '\nBorderBottom=', cfg.bb, '\nBorderLeft=', cfg.bl, '\nBorderRight=', cfg.br, '\n')
	f:close()
end

-- HWiNFO-Eintraege aus der Registry lesen und nach Einheit sortieren
local function scan()
	entries = {}
	lists = { load = {}, temp = {}, fan = {} }
	for i = 0, NHW - 1 do
		local label = clean(mval('HwL' .. i))
		if label ~= '' then
			local sensor = clean(mval('HwS' .. i))
			local v = mval('HwV' .. i)
			local raw = tonumber((mval('HwR' .. i):gsub(',', '.')))
			if not raw then raw = tonumber(v:match('(-?%d+[%.,]?%d*)')) end
			local kind
			if v:match('C%s*$') and not v:upper():find('RPM', 1, true) then kind = 'temp'
			elseif v:upper():find('RPM', 1, true) then kind = 'fan'
			elseif v:find('%%') then kind = 'load' end
			local e = { key = clean(sensor .. ' / ' .. label), label = label, kind = kind, raw = raw }
			entries[#entries + 1] = e
			if kind then table.insert(lists[kind], e) end
		end
	end
end

local function find(kind, key)
	for _, e in ipairs(lists[kind]) do if e.key == key then return e end end
end

-- Standardwahl, wenn noch nichts gewaehlt ist (bevorzugt Eintraege mit "CPU")
local function autoPick(kind)
	for _, e in ipairs(lists[kind]) do
		if e.label:upper():find('CPU', 1, true) then return e.key end
	end
	return lists[kind][1] and lists[kind][1].key or ''
end

local function fmtPct(v) return string.format('%d', math.floor(v + 0.5)) .. '%' end

local function fmtNum(v) return string.format('%d', math.floor(v + 0.5)) end

local function shortName(e) return e and e.label:sub(1, 40) or '-' end

-- angezeigter CPU-Name: eigener Name, sonst Prozessorname aus der Registry, sonst 'CPU'
local function dispName()
	if cpuName ~= '' then return cpuName end
	local n = clean(mval('CpuNameReg')):gsub('%s+', ' ')
	if n == '' then n = 'CPU' end
	return n:sub(1, NAMEMAX)
end

local function pushName()
	local nm = dispName()
	if nm ~= lastName then
		lastName = nm
		bang('!SetVariable CpuNameTxt "' .. nm .. '"')
		bang('[!UpdateMeter LegName][!UpdateMeter SetName][!Redraw]')
	end
end

local function push()
	lastName = nil
	pushName()
	bang('!SetVariable Settings ' .. (inSettings and 1 or 0))
	bang('!SetVariable HwOn ' .. (source == 2 and 1 or 0))
	bang('!SetVariable SrcTxt "' .. (source == 1 and 'Rainmeter (nur CPU-Last)' or 'HWiNFO (Registry)') .. '"')
	local c = COLORS[colIdx] or COLORS[1]
	bang('!SetVariable GraphRGB "' .. c[1] .. ',' .. c[2] .. ',' .. c[3] .. '"')
	bang('!SetVariable GraphColor "' .. c[1] .. ',' .. c[2] .. ',' .. c[3] .. ',255"')
	bang('!SetVariable ColSel ' .. colIdx)
	local tc = COLORS[tColIdx] or COLORS[6]
	bang('!SetVariable TempRGB "' .. tc[1] .. ',' .. tc[2] .. ',' .. tc[3] .. '"')
	bang('!SetVariable TempColor "' .. tc[1] .. ',' .. tc[2] .. ',' .. tc[3] .. ',255"')
	bang('!SetVariable TColSel ' .. tColIdx)
	bang('!SetVariable TempMax ' .. tempMax)
	bang('!SetVariable TempAlphaTxt ' .. tTransp)
	bang('!SetVariable TempAlpha ' .. math.floor(255 * (100 - tTransp) / 100 + 0.5))
	bang('!SetVariable SelLoadTxt "' .. (sel.load == '' and 'Rainmeter' or shortName(find('load', sel.load))) .. '"')
	bang('!SetVariable SelTempTxt "' .. shortName(find('temp', sel.temp)) .. '"')
	bang('!SetVariable SelFanTxt "' .. shortName(find('fan', sel.fan)) .. '"')
	local status
	if source ~= 2 then status = ''
	elseif #entries == 0 then status = 'HWiNFO nicht gefunden: Sensoren starten, Rechtsklick auf Wert > In Gadget melden (siehe Anleitung)'
	else status = 'HWiNFO: ' .. #entries .. ' gemeldete Werte (' .. #lists.temp .. ' Temp., ' .. #lists.fan .. ' Lüfter, ' .. #lists.load .. ' Last)' end
	bang('!SetVariable HwStatus "' .. status .. '"')
	bang('[!UpdateMeter *][!Redraw]')
	-- Texte ans Balken-Fenster (Einstellungsseite dort)
	local function q(t) return '"' .. tostring(t):gsub('"', '') .. '"' end
	bars('HwOn', source == 2 and 1 or 0)
	bars('SrcTxt', q(source == 1 and 'Rainmeter (nur CPU-Last)' or 'HWiNFO (Registry)'))
	bars('SelTempTxt', q(shortName(find('temp', sel.temp))))
	bars('SelFanTxt', q(shortName(find('fan', sel.fan))))
	bars('HwStatus', q(status))
end

function Initialize()
	BASE = SKIN:GetVariable('CURRENTPATH')
	RES = SKIN:GetVariable('@')
	source = tonumber(SKIN:GetVariable('Source')) or 1
	if source ~= 2 then source = 1 end
	colIdx = tonumber(SKIN:GetVariable('ColIdx')) or 1
	tColIdx = tonumber(SKIN:GetVariable('TColIdx')) or 6
	if tColIdx < 1 or tColIdx > #COLORS then tColIdx = 6 end
	tempMax = tonumber(SKIN:GetVariable('TempMax')) or 100
	if tempMax < 40 or tempMax > 150 then tempMax = 100 end
	tTransp = tonumber(SKIN:GetVariable('TempTransp')) or 0
	if tTransp < 0 or tTransp > 80 then tTransp = 0 end
	cpuName = clean(SKIN:GetVariable('CpuName') or ''):sub(1, NAMEMAX)
	if colIdx < 1 or colIdx > #COLORS then colIdx = 1 end
	sel.load = clean(SKIN:GetVariable('SelLoad') or '')
	sel.temp = clean(SKIN:GetVariable('SelTemp') or '')
	sel.fan = clean(SKIN:GetVariable('SelFan') or '')
	cfg.bt = tonumber(SKIN:GetVariable('BorderTop')) or 1
	cfg.bb = tonumber(SKIN:GetVariable('BorderBottom')) or 0
	cfg.bl = tonumber(SKIN:GetVariable('BorderLeft')) or 0
	cfg.br = tonumber(SKIN:GetVariable('BorderRight')) or 0
end

local function setHw(on)
	if hwEnabled == on then return end
	hwEnabled = on
	bang(on and '!EnableMeasureGroup Hw' or '!DisableMeasureGroup Hw')
end

function Update()
	setHw(source == 2)
	local cpu, temp, fan = nil, nil, nil
	local cpuRm = SKIN:GetMeasure('CpuRaw')
	if cpuRm then cpu = cpuRm:GetValue() end
	if source == 2 then
		scan()
		local changed = false
		if sel.temp == '' or not find('temp', sel.temp) then local k = autoPick('temp'); if k ~= sel.temp then sel.temp = k; changed = true end end
		if sel.fan == '' or not find('fan', sel.fan) then local k = autoPick('fan'); if k ~= sel.fan then sel.fan = k; changed = true end end
		if sel.load ~= '' and not find('load', sel.load) then sel.load = ''; changed = true end
		local e = find('temp', sel.temp); if e then temp = e.raw end
		e = find('fan', sel.fan); if e then fan = e.raw end
		e = (sel.load ~= '') and find('load', sel.load) or nil
		if e and e.raw then cpu = e.raw end
		if changed then saveCfg() end
		if first or changed then push() end
	elseif first then
		push()
	end
	first = false
	pushName()
	cpu = math.max(0, math.min(100, cpu or 0))
	bang('!SetVariable CpuVal ' .. string.format('%.1f', cpu))
	bang('!SetVariable CpuTxt "' .. fmtPct(cpu) .. '"')
	if temp and source == 2 then
		bang('!SetVariable TempOn 1')
		bang('!SetVariable TempVal ' .. string.format('%.1f', temp))
		bang('!SetVariable TempTxt "' .. fmtNum(temp) .. '"')
	else
		bang('!SetVariable TempOn 0')
		bang('!SetVariable TempVal 30')
		bang('!SetVariable TempTxt "--"')
	end
	if fan then
		if fan > fanMax then fanMax = math.ceil(fan / 500) * 500 end
		bars('FanTxt', fmtNum(fan))
		bars('FanPct', string.format('%.3f', math.max(0, math.min(1, fan / fanMax))))
	else
		bars('FanTxt', '--')
		bars('FanPct', 0)
	end
	return cpu
end

-- ---------- Bedienung ----------
function ToggleSettings()
	inSettings = not inSettings
	push()
end

function ToggleSource()
	source = (source == 1) and 2 or 1
	saveCfg()
	setHw(source == 2)
	if source == 2 then scan() end
	push()
end

-- naechsten Sensor der Liste waehlen (1 = CPU-Last, 2 = Temperatur, 3 = Luefter)
function CycleSel(n)
	n = tonumber(n)
	local kind = ({ 'load', 'temp', 'fan' })[n]
	if not kind then return end
	local list = lists[kind]
	local opts = {}
	if kind == 'load' then opts[1] = '' end
	for _, e in ipairs(list) do opts[#opts + 1] = e.key end
	if #opts == 0 then return end
	local idx = 0
	for i, k in ipairs(opts) do if k == sel[kind] then idx = i end end
	sel[kind] = opts[idx % #opts + 1]
	saveCfg()
	push()
end

function SetColor(i)
	i = tonumber(i)
	if i and COLORS[i] then colIdx = i end
	saveCfg()
	push()
end

function SetTColor(i)
	i = tonumber(i)
	if i and COLORS[i] then tColIdx = i end
	saveCfg()
	push()
end

-- Transparenz der Temperaturkurve: 0 / 20 / 40 / 60 / 80 %
function CycleAlpha()
	tTransp = (tTransp + 20) % 100
	saveCfg()
	push()
end

function StartMax()
	bang('!CommandMeasure InputMax "ExecuteBatch 1"')
end

function MaxInput(text)
	local v = tonumber((tostring(text):gsub(',', '.'):gsub('[^%d%.]', '')))
	if not v then return end
	tempMax = math.floor(math.max(40, math.min(150, v)) + 0.5)
	saveCfg()
	push()
end

function StartName()
	bang('!CommandMeasure InputName "ExecuteBatch 1"')
end

-- leere Eingabe = zurueck zum automatischen Namen
function NameInput(text)
	cpuName = clean(text):sub(1, NAMEMAX)
	saveCfg()
	lastName = nil
	pushName()
end

function ToggleBorder(n)
	local key = ({ 'bt', 'bb', 'bl', 'br' })[tonumber(n)]
	if not key then return end
	cfg[key] = 1 - cfg[key]
	saveCfg()
	bang('!SetVariable BorderTop ' .. cfg.bt)
	bang('!SetVariable BorderBottom ' .. cfg.bb)
	bang('!SetVariable BorderLeft ' .. cfg.bl)
	bang('!SetVariable BorderRight ' .. cfg.br)
	bang('[!UpdateMeterGroup Borders][!Redraw]')
end
