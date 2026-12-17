-- SysMon.lua : RAM-Balken mit Farbschwellen und Top-5-Prozesse (UsageMonitor-Plugin)
local COLORS = { {255,255,255}, {90,200,250}, {80,220,120}, {255,190,60}, {255,130,50}, {255,80,80}, {230,100,220}, {150,130,255} }
local NPR = 30                      -- so viele RAM-Eintraege (Rangliste) werden zum Zuordnen gelesen
local RES = ''
local col = { 1, 4, 6 }             -- Farbe normal / ab 75 % / ab 95 %
local cfg = { bt = 1, bb = 0, bl = 0, br = 0 }
local inSettings = false
local tick = 0

local function bang(s) SKIN:Bang(s) end

local function setv(name, value)
	-- SKIN:Bang setzt die Argumente selbst in Anfuehrungszeichen: nicht noch eigene dazuschreiben
	SKIN:Bang('!SetVariable', name, tostring(value))
end

local function clean(s)
	return (tostring(s or ''):gsub('[%c"#%[%]|]', ''))
end

local function save()
	local f = io.open(RES .. 'SysMonSettings.inc', 'w')
	if not f then return end
	f:write('[Variables]\n')
	f:write('ColA=', col[1], '\nColB=', col[2], '\nColC=', col[3], '\n')
	f:write('BorderTop=', cfg.bt, '\nBorderBottom=', cfg.bb, '\nBorderLeft=', cfg.bl, '\nBorderRight=', cfg.br, '\n')
	f:close()
end

local function rgb(i)
	local c = COLORS[i] or COLORS[1]
	return c[1] .. ',' .. c[2] .. ',' .. c[3]
end

local ramPct = 0

-- Windows meldet etwas weniger als eingebaut (z.B. 127 statt 128 GB): auf uebliche Bestueckung aufrunden
local SIZES = { 1, 2, 3, 4, 6, 8, 10, 12, 16, 20, 24, 32, 40, 48, 64, 80, 96, 128, 160, 192, 256, 320, 384, 512, 768, 1024, 1536, 2048 }
local function nominalGb(gb)
	for _, s in ipairs(SIZES) do if gb <= s + 0.05 then return s end end
	return math.floor(gb + 0.5)
end

local function pushColors()
	local idx = col[1]
	if ramPct >= 95 then idx = col[3] elseif ramPct > 75 then idx = col[2] end
	setv('RamBarRGB', rgb(idx))
end

local function push()
	setv('Settings', inSettings and 1 or 0)
	setv('SelA', col[1]); setv('SelB', col[2]); setv('SelC', col[3])
	setv('BorderTop', cfg.bt); setv('BorderBottom', cfg.bb); setv('BorderLeft', cfg.bl); setv('BorderRight', cfg.br)
	pushColors()
	bang('[!UpdateMeter *][!Redraw]')
end

function Initialize()
	RES = SKIN:GetVariable('@')
	col[1] = tonumber(SKIN:GetVariable('ColA')) or 1
	col[2] = tonumber(SKIN:GetVariable('ColB')) or 4
	col[3] = tonumber(SKIN:GetVariable('ColC')) or 6
	for i = 1, 3 do if col[i] < 1 or col[i] > #COLORS then col[i] = 1 end end
	cfg.bt = tonumber(SKIN:GetVariable('BorderTop')) or 1
	cfg.bb = tonumber(SKIN:GetVariable('BorderBottom')) or 0
	cfg.bl = tonumber(SKIN:GetVariable('BorderLeft')) or 0
	cfg.br = tonumber(SKIN:GetVariable('BorderRight')) or 0
end

local function updateList()
	local ram = {}
	for i = 1, NPR do
		local m = SKIN:GetMeasure('PRam' .. i)
		if m then
			local n = m:GetStringValue()
			if n ~= '' and not ram[n] then ram[n] = m:GetValue() end
		end
	end
	for i = 1, 5 do
		local m = SKIN:GetMeasure('PCpu' .. i)
		local name = m and m:GetStringValue() or ''
		if name == '' then
			setv('P' .. i .. 'Name', ''); setv('P' .. i .. 'Cpu', ''); setv('P' .. i .. 'Ram', '')
		else
			setv('P' .. i .. 'Name', clean(name))
			setv('P' .. i .. 'Cpu', string.format('%.1f%%', m:GetValue()))
			local b = ram[name]
			setv('P' .. i .. 'Ram', b and string.format('%d MB', math.floor(b / 1048576 + 0.5)) or '-- MB')
		end
	end
end

function Update()
	local ru, rt = SKIN:GetMeasure('RamUsed'), SKIN:GetMeasure('RamTotal')
	if ru and rt and rt:GetValue() > 0 then
		ramPct = math.max(0, math.min(100, ru:GetValue() / rt:GetValue() * 100))
	end
	if ru and rt then
		local g = 1073741824
		setv('RamGb', string.format('%d/%d', math.floor(ru:GetValue() / g + 0.5), nominalGb(rt:GetValue() / g)))
	end
	setv('RamPct', string.format('%.1f', ramPct))
	setv('RamTxt', string.format('%d%%', math.floor(ramPct + 0.5)))
	pushColors()
	local um = SKIN:GetMeasure('UpTime')
	local sec = um and math.floor(um:GetValue()) or 0
	setv('UpTxt', string.format('%d:%02d:%02d:%02d', math.floor(sec / 86400), math.floor(sec % 86400 / 3600), math.floor(sec % 3600 / 60), sec % 60))
	if tick % 2 == 0 then updateList() end   -- Liste alle 2 s aktualisieren
	tick = tick + 1
	return ramPct
end

function ToggleSettings() inSettings = not inSettings; push() end

function SetCol(slot, i)
	slot, i = tonumber(slot), tonumber(i)
	if slot and i and col[slot] and COLORS[i] then col[slot] = i; save(); push() end
end

function ToggleBorder(n)
	local key = ({ 'bt', 'bb', 'bl', 'br' })[tonumber(n)]
	if not key then return end
	cfg[key] = 1 - cfg[key]
	save(); push()
end
