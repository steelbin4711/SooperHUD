-- GPUMon.lua : VRAM-Belegung (GB und %) und Temperatur von bis zu 2 GPUs als Balken
-- Datenquelle: HWiNFO (Registry, "In Gadget melden")

local NHW = 40
local COLORS = { {255,255,255}, {90,200,250}, {80,220,120}, {255,190,60}, {255,130,50}, {255,80,80}, {230,100,220}, {150,130,255} }
local SIZES = { 4, 6, 8, 10, 11, 12, 16, 20, 24, 32, 40, 48, 64, 80, 96 }     -- uebliche VRAM-Groessen (GB)
local TOTALS = { 0, 6, 8, 10, 11, 12, 16, 20, 24, 32, 48 }                    -- 0 = automatisch

local RES = ''
local col = { 2, 5 }
local maxT = { 90, 90 }
local tot = { 0, 0 }                  -- manuell gewaehlter VRAM-Gesamtwert in GB (0 = auto)
local autoTot = { 0, 0 }              -- aus Belegung und Prozent geschaetzt
local sel = { T = { '', '' }, M = { '', '' }, P = { '', '' } }
local g2on = 0
local cur = 1                         -- Einstellungsseite: aktuelle GPU
local cfg = { bt = 1, bb = 0, bl = 0, br = 0 }
local inSettings = false
local entries = { temp = {}, mem = {}, pct = {} }
local sensors = {}                    -- GPU-Sensornamen in Reihenfolge (GPU 1, GPU 2)
local first = true

local function bang(s) SKIN:Bang(s) end
local function setv(name, value) SKIN:Bang('!SetVariable', name, tostring(value)) end

local function clean(s)
	return (tostring(s or ''):gsub('[%c"#%[%]|]', ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function mval(name)
	local m = SKIN:GetMeasure(name)
	return m and m:GetStringValue() or ''
end

local function saveCfg()
	local f = io.open(RES .. 'GPUMonSettings.inc', 'w')
	if not f then return end
	f:write('[Variables]\n')
	for i = 1, 2 do
		f:write('MCol', i, '=', col[i], '\nMMaxT', i, '=', maxT[i], '\nMTot', i, '=', tot[i], '\n')
		f:write('MSelT', i, '=', sel.T[i], '\nMSelM', i, '=', sel.M[i], '\nMSelP', i, '=', sel.P[i], '\n')
	end
	f:write('MGpu2On=', g2on, '\n')
	f:write('BorderTop=', cfg.bt, '\nBorderBottom=', cfg.bb, '\nBorderLeft=', cfg.bl, '\nBorderRight=', cfg.br, '\n')
	f:close()
end

local function toNum(s) return tonumber((tostring(s or ''):gsub(',', '.'))) end

-- HWiNFO-Eintraege lesen und nach Einheit sortieren (Temperatur, Speicher, Prozent)
local function scan()
	local lists = { temp = {}, mem = {}, pct = {} }
	local seen, order, counts = {}, {}, {}
	for i = 0, NHW - 1 do
		local label = clean(mval('HwL' .. i))
		if label ~= '' then
			local sensor = clean(mval('HwS' .. i))
			local v = mval('HwV' .. i)
			local raw = toNum(mval('HwR' .. i)) or toNum(v:match('(-?%d+[%.,]?%d*)'))
			local kind, gb
			-- Temperatur: Einheit endet auf C (unabhaengig davon, wie das Gradzeichen kodiert ankommt)
			if v:match('C%s*$') and not v:find('RPM', 1, true) then kind = 'temp'
			elseif v:find('GB', 1, true) then kind = 'mem'; gb = raw
			elseif v:find('MB', 1, true) then kind = 'mem'; gb = raw and raw / 1024
			elseif v:find('%%') then kind = 'pct' end
			if kind then
				local u = (sensor .. ' ' .. label):upper()
				local isGpu = u:find('GPU', 1, true) ~= nil
				local key = clean(sensor .. ' / ' .. label)
				-- gleiche Sensor-/Labelnamen (z.B. zwei Eintraege "RTX4090 Temp") unterscheidbar machen: 2. Eintrag bekommt " #2"
				local ck = kind .. key
				counts[ck] = (counts[ck] or 0) + 1
				local n = counts[ck]
				if n > 1 then key = key .. ' #' .. n end
				local e = { key = key, sensor = sensor, label = label, raw = raw, rawstr = clean(mval('HwR' .. i)), n = n, gb = gb, gpu = isGpu }
				table.insert(lists[kind], e)
				if isGpu and not seen[sensor] then seen[sensor] = true; order[#order + 1] = sensor end
			end
		end
	end
	-- GPU-Eintraege zuerst
	for k, l in pairs(lists) do
		local g, o = {}, {}
		for _, e in ipairs(l) do if e.gpu then g[#g + 1] = e else o[#o + 1] = e end end
		for _, e in ipairs(o) do g[#g + 1] = e end
		lists[k] = g
	end
	entries = lists
	sensors = order
end

local function find(kind, key)
	if key == '' then return nil end
	for _, e in ipairs(entries[kind]) do if e.key == key then return e end end
end

-- Standardwahl je GPU: Eintraege des n-ten GPU-Sensors
local function autoPick(kind, n)
	local s = sensors[n]
	if not s then return '' end
	local function has(e, ...)
		local u = e.label:upper()
		for _, w in ipairs({ ... }) do if u:find(w, 1, true) then return true end end
		return false
	end
	local best
	for _, e in ipairs(entries[kind]) do
		if e.sensor == s then
			if kind == 'temp' then
				if has(e, 'TEMP') and not has(e, 'HOT', 'JUNCTION', 'MEM', 'LIMIT') then return e.key end
			elseif kind == 'mem' then
				if has(e, 'MEM', 'VRAM') and has(e, 'ALLOC', 'USED', 'DEDICATED', 'BELEG', 'DYNAMIC') then return e.key end
				best = best or (has(e, 'MEM', 'VRAM') and e.key or nil)
			else
				if has(e, 'MEM', 'VRAM') then return e.key end
			end
		end
	end
	return best or ''
end

local function nominalGb(gb)
	for _, s in ipairs(SIZES) do if gb <= s + 0.05 then return s end end
	return math.floor(gb + 0.5)
end

local function rgb(i) local c = COLORS[i] or COLORS[1]; return c[1] .. ',' .. c[2] .. ',' .. c[3] end
-- Anzeigename: Label (ohne Sonderzeichen), bei Doppelten mit Nummer, dazu der aktuelle Rohwert
local function shortName(e)
	if not e then return '-' end
	local l = e.label:gsub('[\128-\255]+', '?'):sub(1, 30)
	if e.n and e.n > 1 then l = l .. ' #' .. e.n end
	return l .. ' (' .. (e.rawstr or '') .. ')'
end
local function fmtGb(v) return string.format('%.1f', v) end

local function pushCur()
	local n = cur
	setv('SetG', n)
	setv('SelC', col[n])
	setv('SelTTxt', shortName(find('temp', sel.T[n])))
	setv('SelMTxt', shortName(find('mem', sel.M[n])))
	setv('SelPTxt', shortName(find('pct', sel.P[n])))
	setv('TotTxt', tot[n] == 0 and ('automatisch' .. (autoTot[n] > 0 and (' (' .. autoTot[n] .. ' GB)') or '')) or (tot[n] .. ' GB'))
	setv('MaxTxt', maxT[n])
end

local function push()
	setv('Settings', inSettings and 1 or 0)
	setv('MGpu2On', g2on)
	setv('Gpu2OnTxt', g2on == 1 and 'an' or 'aus')
	setv('G1RGB', rgb(col[1])); setv('G2RGB', rgb(col[2]))
	pushCur()
	setv('BorderTop', cfg.bt); setv('BorderBottom', cfg.bb); setv('BorderLeft', cfg.bl); setv('BorderRight', cfg.br)
	local total = #entries.temp + #entries.mem + #entries.pct
	if total == 0 then setv('HwStatus', 'HWiNFO nicht gefunden: Sensoren starten, Rechtsklick auf Wert > In Gadget melden')
	else setv('HwStatus', 'HWiNFO: ' .. #entries.temp .. ' Temp., ' .. #entries.mem .. ' Speicher, ' .. #entries.pct .. ' Prozent-Werte') end
	bang('[!UpdateMeter *][!Redraw]')
end

function Initialize()
	RES = SKIN:GetVariable('@')
	for i = 1, 2 do
		col[i] = tonumber(SKIN:GetVariable('MCol' .. i)) or (i == 1 and 2 or 5)
		if col[i] < 1 or col[i] > #COLORS then col[i] = (i == 1 and 2 or 5) end
		maxT[i] = tonumber(SKIN:GetVariable('MMaxT' .. i)) or 90
		tot[i] = tonumber(SKIN:GetVariable('MTot' .. i)) or 0
		sel.T[i] = clean(SKIN:GetVariable('MSelT' .. i) or '')
		sel.M[i] = clean(SKIN:GetVariable('MSelM' .. i) or '')
		sel.P[i] = clean(SKIN:GetVariable('MSelP' .. i) or '')
	end
	g2on = (tonumber(SKIN:GetVariable('MGpu2On')) == 1) and 1 or 0
	cfg.bt = tonumber(SKIN:GetVariable('BorderTop')) or 1
	cfg.bb = tonumber(SKIN:GetVariable('BorderBottom')) or 0
	cfg.bl = tonumber(SKIN:GetVariable('BorderLeft')) or 0
	cfg.br = tonumber(SKIN:GetVariable('BorderRight')) or 0
end

function Update()
	scan()
	local changed = false
	for n = 1, 2 do
		for kind, key in pairs({ temp = 'T', mem = 'M', pct = 'P' }) do
			-- nur wenn HWiNFO-Werte dieser Art da sind (beim Start leer: sonst wuerde die Auswahl geloescht)
			if #entries[kind] > 0 and (sel[key][n] == '' or not find(kind, sel[key][n])) then
				local k = autoPick(kind, n)
				if k ~= '' and k ~= sel[key][n] then sel[key][n] = k; changed = true end
			end
		end
	end
	if changed then saveCfg() end
	for n = 1, 2 do
		local et, em, ep = find('temp', sel.T[n]), find('mem', sel.M[n]), find('pct', sel.P[n])
		-- Temperatur
		if et and et.raw then
			local mx = math.max(1, maxT[n])
			setv('T' .. n .. 'Pct', string.format('%.3f', math.max(0, math.min(1, et.raw / mx))))
			setv('T' .. n .. 'Txt', string.format('%d', math.floor(et.raw + 0.5)))
		else
			setv('T' .. n .. 'Pct', 0); setv('T' .. n .. 'Txt', '--')
		end
		-- VRAM: Gesamtgroesse manuell oder aus Belegung/Prozent geschaetzt
		local used = em and em.gb
		if used and ep and ep.raw and ep.raw >= 3 then
			local est = nominalGb(used / (ep.raw / 100))
			if est ~= autoTot[n] then autoTot[n] = est end
		end
		local total = (tot[n] > 0) and tot[n] or autoTot[n]
		if used then
			if total > 0 then
				local p = math.max(0, math.min(1, used / total))
				setv('V' .. n .. 'Pct', string.format('%.3f', p))
				setv('V' .. n .. 'Txt', string.format('%d%%', math.floor(p * 100 + 0.5)))
				setv('V' .. n .. 'Gb', fmtGb(used) .. '/' .. total .. ' GB')
			else
				setv('V' .. n .. 'Pct', (ep and ep.raw) and string.format('%.3f', math.max(0, math.min(1, ep.raw / 100))) or 0)
				setv('V' .. n .. 'Txt', (ep and ep.raw) and string.format('%d%%', math.floor(ep.raw + 0.5)) or '--')
				setv('V' .. n .. 'Gb', fmtGb(used) .. ' GB')
			end
		elseif ep and ep.raw then
			setv('V' .. n .. 'Pct', string.format('%.3f', math.max(0, math.min(1, ep.raw / 100))))
			setv('V' .. n .. 'Txt', string.format('%d%%', math.floor(ep.raw + 0.5)))
			setv('V' .. n .. 'Gb', total > 0 and (fmtGb(ep.raw / 100 * total) .. '/' .. total .. ' GB') or '--')
		else
			setv('V' .. n .. 'Pct', 0); setv('V' .. n .. 'Txt', '--'); setv('V' .. n .. 'Gb', '--')
		end
	end
	if first or changed then first = false; push() end
	return 0
end

-- ---------- Bedienung ----------
function ToggleSettings() inSettings = not inSettings; push() end
function SetTab(n) n = tonumber(n); if n == 1 or n == 2 then cur = n; push() end end
function ToggleGpu2() g2on = 1 - g2on; saveCfg(); push() end

-- naechsten Eintrag waehlen: 1 = Temperatur, 2 = VRAM belegt, 3 = VRAM %
function CycleSel(k)
	k = tonumber(k)
	local kind, key = ({ 'temp', 'mem', 'pct' })[k], ({ 'T', 'M', 'P' })[k]
	if not kind then return end
	local l = entries[kind]
	if #l == 0 then return end
	local idx = 0
	for i, e in ipairs(l) do if e.key == sel[key][cur] then idx = i end end
	sel[key][cur] = l[idx % #l + 1].key
	saveCfg(); push()
end

function CycleTotal()
	local idx = 1
	for i, v in ipairs(TOTALS) do if v == tot[cur] then idx = i end end
	tot[cur] = TOTALS[idx % #TOTALS + 1]
	saveCfg(); push()
end

function MaxStep(d)
	d = tonumber(d) or 0
	if d == 0 then return end
	maxT[cur] = math.max(40, math.min(120, maxT[cur] + d))
	saveCfg(); push()
end

function SetColor(i)
	i = tonumber(i)
	if i and COLORS[i] then col[cur] = i; saveCfg(); push() end
end

function ToggleBorder(n)
	local key = ({ 'bt', 'bb', 'bl', 'br' })[tonumber(n)]
	if not key then return end
	cfg[key] = 1 - cfg[key]
	saveCfg(); push()
end
