-- FanMon2.lua : Drehzahl von bis zu 4 Sensoren als Kreisdiagramme (HWiNFO, Registry)

local NHW = 48
local N = 4
local COLORS = { {255,255,255}, {90,200,250}, {80,220,120}, {255,190,60}, {255,130,50}, {255,80,80}, {230,100,220}, {150,130,255} }
local NAMEMAX = 20
local CX, CY, R = 52, 52, 42           -- Mittelpunkt und Mittellinien-Radius des Rings (Meter 104 x 104)

local RES = ''
local names, col, maxv, sel = {}, {}, {}, {}
local cfg = { bt = 1, bb = 0, bl = 0, br = 0 }
local cur = 1
local inSettings = false
local entries = {}                      -- RPM-Eintraege {key, label, raw, rawstr, n}
local first = true
local offset = 0                     -- so viele Sensoren werden bei der Standardwahl uebersprungen (Fenster 1 belegt die ersten)

local function bang(s) SKIN:Bang(s) end
local function setv(name, value) SKIN:Bang('!SetVariable', name, tostring(value)) end

local function clean(s)
	return (tostring(s or ''):gsub('[%c"#%[%]|]', ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function mval(name)
	local m = SKIN:GetMeasure(name)
	return m and m:GetStringValue() or ''
end

local function toNum(s) return tonumber((tostring(s or ''):gsub(',', '.'))) end

local function saveCfg()
	local f = io.open(RES .. 'FanMon2Settings.inc', 'w')
	if not f then return end
	f:write('[Variables]\n')
	for i = 1, N do
		f:write('Name', i, '=', names[i], '\nCol', i, '=', col[i], '\nMax', i, '=', maxv[i], '\nSel', i, '=', sel[i], '\n')
	end
	f:write('BorderTop=', cfg.bt, '\nBorderBottom=', cfg.bb, '\nBorderLeft=', cfg.bl, '\nBorderRight=', cfg.br, '\n')
	f:close()
end

-- alle Eintraege mit Einheit RPM lesen (doppelte Namen bekommen " #2", " #3" ...)
local function scan()
	local list, counts = {}, {}
	for i = 0, NHW - 1 do
		local label = clean(mval('HwL' .. i))
		if label ~= '' then
			local v = mval('HwV' .. i)
			if v:upper():find('RPM', 1, true) then
				local sensor = clean(mval('HwS' .. i))
				local rawstr = clean(mval('HwR' .. i))
				local raw = toNum(rawstr) or toNum(v:gsub('%.', ''):match('(-?%d+[%.,]?%d*)'))
				local key = clean(sensor .. ' / ' .. label)
				counts[key] = (counts[key] or 0) + 1
				local n = counts[key]
				if n > 1 then key = key .. ' #' .. n end
				list[#list + 1] = { key = key, label = label, raw = raw, rawstr = rawstr, n = n }
			end
		end
	end
	entries = list
end

local function find(key)
	if key == '' then return nil end
	for _, e in ipairs(entries) do if e.key == key then return e end end
end

local function shortName(e)
	if not e then return '-' end
	local l = e.label:gsub('[\128-\255]+', '?'):sub(1, 30)
	if e.n > 1 then l = l .. ' #' .. e.n end
	return l .. ' (' .. e.rawstr .. ')'
end

local function rgb(i) local c = COLORS[i] or COLORS[1]; return c[1] .. ',' .. c[2] .. ',' .. c[3] end

local function pushCur()
	setv('SetG', cur)
	setv('SelC', col[cur])
	setv('NameTxt', names[cur])
	setv('SelSTxt', shortName(find(sel[cur])))
	setv('MaxTxt', maxv[cur])
end

local function push()
	setv('Settings', inSettings and 1 or 0)
	for i = 1, N do
		setv('Name' .. i, names[i])
		setv('F' .. i .. 'RGB', rgb(col[i]))
	end
	pushCur()
	setv('BorderTop', cfg.bt); setv('BorderBottom', cfg.bb); setv('BorderLeft', cfg.bl); setv('BorderRight', cfg.br)
	if #entries == 0 then setv('HwStatus', 'HWiNFO nicht gefunden oder keine Luefter gemeldet (In Gadget melden)')
	else setv('HwStatus', 'HWiNFO: ' .. #entries .. ' Drehzahl-Sensoren gefunden') end
	bang('[!UpdateMeter *][!Redraw]')
end

function Initialize()
	RES = SKIN:GetVariable('@')
	offset = tonumber(SKIN:GetVariable('PickOffset')) or 0
	for i = 1, N do
		local nm = clean(SKIN:GetVariable('Name' .. i) or '')
		names[i] = (nm ~= '') and nm or ('FAN ' .. (i + offset))
		col[i] = tonumber(SKIN:GetVariable('Col' .. i)) or 1
		if col[i] < 1 or col[i] > #COLORS then col[i] = 1 end
		maxv[i] = tonumber(SKIN:GetVariable('Max' .. i)) or 2000
		if maxv[i] < 100 then maxv[i] = 2000 end
		sel[i] = clean(SKIN:GetVariable('Sel' .. i) or '')
	end
	cfg.bt = tonumber(SKIN:GetVariable('BorderTop')) or 1
	cfg.bb = tonumber(SKIN:GetVariable('BorderBottom')) or 0
	cfg.bl = tonumber(SKIN:GetVariable('BorderLeft')) or 0
	cfg.br = tonumber(SKIN:GetVariable('BorderRight')) or 0
end

function Update()
	scan()
	-- Standardwahl: noch nicht belegte Sensoren der Reihe nach vergeben
	local changed = false
	local used = {}
	for i = 1, N do if sel[i] ~= '' and find(sel[i]) then used[sel[i]] = true end end
	-- Nur wenn HWiNFO-Werte da sind (beim Start sind sie im ersten Zyklus noch leer: sonst wuerde die Auswahl geloescht)
	for i = 1, (#entries > 0) and N or 0 do
		if sel[i] == '' or not find(sel[i]) then
			local pick = ''
			for k, e in ipairs(entries) do if k > offset and not used[e.key] then pick = e.key; break end end
			if pick ~= '' and pick ~= sel[i] then
				sel[i] = pick; changed = true
				if pick ~= '' then used[pick] = true end
			end
		end
	end
	if changed then saveCfg() end
	for i = 1, N do
		local e = find(sel[i])
		if e and e.raw then
			local p = math.max(0, math.min(1, e.raw / math.max(1, maxv[i])))
			setv('V' .. i .. 'Txt', string.format('%d', math.floor(e.raw + 0.5)))
			local q = math.min(p, 0.9995)                      -- voller Kreis: Start = Ende waere unsichtbar
			local th = q * 2 * math.pi
			setv('A' .. i .. 'X', string.format('%.2f', CX + R * math.sin(th)))
			setv('A' .. i .. 'Y', string.format('%.2f', CY - R * math.cos(th)))
			setv('A' .. i .. 'L', q > 0.5 and 1 or 0)
			setv('A' .. i .. 'On', p > 0.004 and 1 or 0)
		else
			setv('V' .. i .. 'Txt', '--')
			setv('A' .. i .. 'On', 0)
		end
	end
	if first or changed then first = false; push() end
	return 0
end

-- ---------- Bedienung ----------
function ToggleSettings() inSettings = not inSettings; push() end
function SetTab(n) n = tonumber(n); if n and n >= 1 and n <= N then cur = n; push() end end
function SetColor(i) i = tonumber(i); if i and COLORS[i] then col[cur] = i; saveCfg(); push() end end

function CycleSel()
	if #entries == 0 then return end
	local idx = 0
	for i, e in ipairs(entries) do if e.key == sel[cur] then idx = i end end
	sel[cur] = entries[idx % #entries + 1].key
	saveCfg(); push()
end

function MaxStep(d)
	d = tonumber(d) or 0
	if d == 0 then return end
	maxv[cur] = math.max(100, math.min(20000, maxv[cur] + d))
	saveCfg(); push()
end

function StartName() bang('!CommandMeasure Input' .. cur .. ' "ExecuteBatch 1"') end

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
