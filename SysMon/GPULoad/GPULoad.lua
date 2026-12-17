-- GPULoad.lua : Auslastung von bis zu 2 GPUs (je ein Graph)
-- Datenquellen: 1 = Rainmeter (Gesamtlast aller GPUs, nur GPU 1), 2 = HWiNFO (Sensor je GPU aus der Registry)

local NHW = 32
local COLORS = { {255,255,255}, {90,200,250}, {80,220,120}, {255,190,60}, {255,130,50}, {255,80,80}, {230,100,220}, {150,130,255} }
local NAMEMAX = 28

local RES = ''
local source = 1
local col = { 2, 5 }
local names = { 'GPU 1', 'GPU 2' }
local sel = { '', '' }                 -- gewaehlte HWiNFO-Sensoren (Schluessel = Sensor / Label)
local g2on = 0
local cfg = { bt = 1, bb = 0, bl = 0, br = 0 }
local inSettings = false
local entries = {}                     -- alle %-Eintraege aus HWiNFO {key, sensor, label, raw}
local first = true
local hwEnabled = nil

local function bang(s) SKIN:Bang(s) end
-- SKIN:Bang setzt Argumente selbst in Anfuehrungszeichen
local function setv(name, value) SKIN:Bang('!SetVariable', name, tostring(value)) end

local function clean(s)
	return (tostring(s or ''):gsub('[%c"#%[%]|]', ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function mval(name)
	local m = SKIN:GetMeasure(name)
	return m and m:GetStringValue() or ''
end

local function saveCfg()
	local f = io.open(RES .. 'GPUSettings.inc', 'w')
	if not f then return end
	f:write('[Variables]\n')
	f:write('Source=', source, '\n')
	f:write('Sel1=', sel[1], '\nSel2=', sel[2], '\n')
	f:write('Col1=', col[1], '\nCol2=', col[2], '\n')
	f:write('Gpu2On=', g2on, '\n')
	f:write('Gpu1Name=', names[1], '\nGpu2Name=', names[2], '\n')
	f:write('BorderTop=', cfg.bt, '\nBorderBottom=', cfg.bb, '\nBorderLeft=', cfg.bl, '\nBorderRight=', cfg.br, '\n')
	f:close()
end

-- HWiNFO-Eintraege mit %-Einheit lesen; Eintraege mit "GPU" im Namen zuerst
local function scan()
	local gpu, other = {}, {}
	for i = 0, NHW - 1 do
		local label = clean(mval('HwL' .. i))
		if label ~= '' then
			local sensor = clean(mval('HwS' .. i))
			local v = mval('HwV' .. i)
			if v:find('%%') then
				local raw = tonumber((mval('HwR' .. i):gsub(',', '.')))
				if not raw then raw = tonumber(v:match('(-?%d+[%.,]?%d*)')) end
				local e = { key = clean(sensor .. ' / ' .. label), sensor = sensor, label = label, raw = raw }
				if (sensor .. ' ' .. label):upper():find('GPU', 1, true) then gpu[#gpu + 1] = e else other[#other + 1] = e end
			end
		end
	end
	entries = gpu
	for _, e in ipairs(other) do entries[#entries + 1] = e end
end

local function find(key)
	for _, e in ipairs(entries) do if e.key == key then return e end end
end

-- Standardwahl: erster Last-Eintrag der 1. bzw. 2. GPU (nach Sensorname getrennt)
local function autoPick(slot)
	local sensors, firstOf = {}, {}
	for _, e in ipairs(entries) do
		local u = (e.sensor .. ' ' .. e.label):upper()
		if u:find('GPU', 1, true) and (u:find('CORE', 1, true) or u:find('LOAD', 1, true) or u:find('UTILIZ', 1, true) or u:find('AUSLAST', 1, true)) then
			if not firstOf[e.sensor] then sensors[#sensors + 1] = e.sensor; firstOf[e.sensor] = e.key end
		end
	end
	local s = sensors[slot]
	return s and firstOf[s] or ''
end

local function shortName(e) return e and e.label:sub(1, 44) or '-' end
local function fmtPct(v) return string.format('%d', math.floor(v + 0.5)) .. '%' end
local function rgb(i) local c = COLORS[i] or COLORS[1]; return c[1] .. ',' .. c[2] .. ',' .. c[3] end

local function push()
	setv('Settings', inSettings and 1 or 0)
	setv('HwOn', source == 2 and 1 or 0)
	setv('Gpu2On', g2on)
	setv('Gpu2OnTxt', g2on == 1 and 'an' or 'aus')
	setv('SrcTxt', source == 1 and 'Rainmeter (Gesamtlast aller GPUs)' or 'HWiNFO (Registry)')
	setv('Gpu1Name', names[1]); setv('Gpu2Name', names[2])
	setv('Gpu1RGB', rgb(col[1])); setv('Gpu2RGB', rgb(col[2]))
	setv('Gpu1LineColor', rgb(col[1]) .. ',255')
	setv('Gpu2LineColor', (g2on == 1) and (rgb(col[2]) .. ',255') or '0,0,0,0')
	setv('Sel1C', col[1]); setv('Sel2C', col[2])
	setv('Sel1Txt', sel[1] == '' and '-' or shortName(find(sel[1])))
	setv('Sel2Txt', sel[2] == '' and '-' or shortName(find(sel[2])))
	setv('BorderTop', cfg.bt); setv('BorderBottom', cfg.bb); setv('BorderLeft', cfg.bl); setv('BorderRight', cfg.br)
	local status
	if source ~= 2 then status = 'Rainmeter liefert nur die Gesamtlast (GPU 1). Fuer zwei GPUs die Quelle HWiNFO waehlen.'
	elseif #entries == 0 then status = 'HWiNFO nicht gefunden: Sensoren starten, Rechtsklick auf Wert > In Gadget melden'
	else status = 'HWiNFO: ' .. #entries .. ' gemeldete Prozent-Werte (GPU-Werte zuerst)' end
	setv('HwStatus', status)
	bang('[!UpdateMeter *][!Redraw]')
end

function Initialize()
	RES = SKIN:GetVariable('@')
	source = tonumber(SKIN:GetVariable('Source')) or 1
	if source ~= 2 then source = 1 end
	for i = 1, 2 do
		col[i] = tonumber(SKIN:GetVariable('Col' .. i)) or (i == 1 and 2 or 5)
		if col[i] < 1 or col[i] > #COLORS then col[i] = (i == 1 and 2 or 5) end
		sel[i] = clean(SKIN:GetVariable('Sel' .. i) or '')
		local n = clean(SKIN:GetVariable('Gpu' .. i .. 'Name') or '')
		names[i] = (n ~= '') and n or ('GPU ' .. i)
	end
	g2on = (tonumber(SKIN:GetVariable('Gpu2On')) == 1) and 1 or 0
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
	local v = { nil, nil }
	if source == 2 then
		scan()
		local changed = false
		for i = 1, (#entries > 0) and 2 or 0 do   -- erst wenn HWiNFO-Werte da sind, sonst wuerde die Auswahl beim Start geloescht
			if sel[i] == '' or not find(sel[i]) then
				local k = autoPick(i)
				if k ~= '' and k ~= sel[i] then sel[i] = k; changed = true end
			end
			local e = find(sel[i]); if e then v[i] = e.raw end
		end
		if changed then saveCfg() end
		if first or changed then push() end
	else
		local m = SKIN:GetMeasure('GpuTotal')
		if m then v[1] = m:GetValue() end
		if first then push() end
	end
	first = false
	for i = 1, 2 do
		local x = math.max(0, math.min(100, v[i] or 0))
		setv('Gpu' .. i .. 'Val', string.format('%.1f', x))
		setv('Gpu' .. i .. 'Txt', v[i] and fmtPct(x) or '--')
	end
	return v[1] or 0
end

-- ---------- Bedienung ----------
function ToggleSettings() inSettings = not inSettings; push() end

function ToggleSource()
	source = (source == 1) and 2 or 1
	saveCfg()
	setHw(source == 2)
	if source == 2 then scan() end
	push()
end

function ToggleGpu2() g2on = 1 - g2on; saveCfg(); push() end

-- naechsten HWiNFO-Eintrag fuer GPU n waehlen
function CycleSel(n)
	n = tonumber(n)
	if not n or not sel[n] or #entries == 0 then return end
	local idx = 0
	for i, e in ipairs(entries) do if e.key == sel[n] then idx = i end end
	sel[n] = entries[idx % #entries + 1].key
	saveCfg(); push()
end

function SetColor(n, i)
	n, i = tonumber(n), tonumber(i)
	if n and i and col[n] and COLORS[i] then col[n] = i; saveCfg(); push() end
end

function StartName(n)
	bang('!CommandMeasure Input' .. tostring(tonumber(n) or 1) .. ' "ExecuteBatch 1"')
end

function NameInput(n, text)
	n = tonumber(n)
	local t = clean(text):sub(1, NAMEMAX)
	if not n or not names[n] or t == '' then return end
	names[n] = t
	saveCfg(); push()
end

function ToggleBorder(n)
	local key = ({ 'bt', 'bb', 'bl', 'br' })[tonumber(n)]
	if not key then return end
	cfg[key] = 1 - cfg[key]
	saveCfg(); push()
end
