-- RssFeeds.lua : verwaltet feeds.txt, Karteireiter, Einstellungsseite und Fenstergroesse
-- feeds.txt: pro Zeile  Name|Feed-URL|Website   (Website darf leer sein, dann wird sie abgeleitet)

local MAX_FEEDS = 8
local MIN_W, MIN_H = 480, 360
local feeds = {}
local sel = 1
local inSettings = false
local inited = false
local pendingName = ''
local path = ''
local cfg = { w = 640, h = 360, fs = 10.5, bt = 0, bb = 0, bl = 0, br = 0 }
local editMode = 0   -- 0 = neuer Feed, sonst Nummer des Feeds, der geaendert wird
local pendingUrl = ''

local function bang(s)
	SKIN:Bang(s)
end

local function clean(s)
	s = tostring(s or '')
	s = s:gsub('[%c"#%[%]|]', ''):gsub('^%s+', ''):gsub('%s+$', '')
	return s
end

local function deriveSite(url)
	local id = url:match('youtube%.com/feeds/videos%.xml%?channel_id=([%w_%-]+)')
	if id then return 'https://www.youtube.com/channel/' .. id end
	return url:match('^(https?://[^/]+)') or url
end

local function loadFeeds()
	feeds = {}
	local f = io.open(path .. 'feeds.txt', 'r')
	if f then
		for raw in f:lines() do
			local line = raw:gsub('\r', '')
			local n, u, s = line:match('^([^|]*)|([^|]*)|?(.*)$')
			if n and u then
				n, u, s = clean(n), clean(u), clean(s)
				if n ~= '' and u ~= '' and #feeds < MAX_FEEDS then
					if s == '' then s = deriveSite(u) end
					feeds[#feeds + 1] = { name = n, url = u, site = s }
				end
			end
		end
		f:close()
	end
end

local function saveFeeds()
	local f = io.open(path .. 'feeds.txt', 'w')
	if not f then return end
	for _, e in ipairs(feeds) do
		f:write(e.name .. '|' .. e.url .. '|' .. e.site .. '\n')
	end
	f:close()
end

local function saveCfg()
	local f = io.open(path .. 'RssSettings.inc', 'w')
	if not f then return end
	f:write('[Variables]\n')
	f:write('SkinWidth=' .. string.format('%d', cfg.w) .. '\n')
	f:write('WinHeight=' .. string.format('%d', cfg.h) .. '\n')
	f:write('FontSize1=' .. string.format('%g', cfg.fs) .. '\n')
	f:write('BorderTop=' .. cfg.bt .. '\n')
	f:write('BorderBottom=' .. cfg.bb .. '\n')
	f:write('BorderLeft=' .. cfg.bl .. '\n')
	f:write('BorderRight=' .. cfg.br .. '\n')
	f:close()
end

local function loadCfg()
	local w = tonumber(SKIN:GetVariable('SkinWidth'))
	local h = tonumber(SKIN:GetVariable('WinHeight'))
	local fs = tonumber(SKIN:GetVariable('FontSize1'))
	if w then cfg.w = w end
	if h then cfg.h = h end
	if fs then cfg.fs = fs end
	cfg.bt = tonumber(SKIN:GetVariable('BorderTop')) or 0
	cfg.bb = tonumber(SKIN:GetVariable('BorderBottom')) or 0
	cfg.bl = tonumber(SKIN:GetVariable('BorderLeft')) or 0
	cfg.br = tonumber(SKIN:GetVariable('BorderRight')) or 0
end

local function pushBorders()
	local t = { Top = cfg.bt, Bottom = cfg.bb, Left = cfg.bl, Right = cfg.br }
	for k, v in pairs(t) do
		bang('!SetVariable Border' .. k .. ' ' .. v)
		bang('!SetVariable Border' .. k .. 'Txt ' .. (v == 1 and 'an' or 'aus'))
	end
end

local function pushForm()
	bang('!SetVariable NewNameTxt "' .. (pendingName ~= '' and pendingName or 'Name (Klick)') .. '"')
	bang('!SetVariable NewUrlTxt "' .. (pendingUrl ~= '' and pendingUrl or 'Feed-URL (Klick)') .. '"')
end

local function setStatus(msg)
	bang('!SetVariable Status "' .. msg .. '"')
	bang('[!UpdateMeter Status][!Redraw]')
end

-- schreibt Namen, URLs und Anzahl in Variablen, damit die Meter sie anzeigen
local function push()
	bang('!SetVariable TabCount ' .. #feeds)
	bang('!SetVariable TabSlots ' .. math.max(#feeds, 5))
	for i = 1, MAX_FEEDS do
		local e = feeds[i]
		bang('!SetVariable Name' .. i .. ' "' .. (e and e.name or '') .. '"')
		bang('!SetVariable Url' .. i .. ' "' .. (e and e.url or '') .. '"')
	end
	bang('[!HideMeterGroup HL][!UpdateMeasureGroup Items][!UpdateMeter *][!Redraw]')
end

function Initialize()
	path = SKIN:GetVariable('CURRENTPATH')
end

function Update()
	if not inited then
		inited = true
		loadCfg()
		loadFeeds()
		if #feeds == 0 then
			feeds[1] = { name = 'Spiegel', url = 'https://www.spiegel.de/schlagzeilen/tops/index.rss', site = 'https://www.spiegel.de' }
			saveFeeds()
		end
		saveCfg()
		pushBorders()
		pushForm()
		push()
		SelectFeed(1)
	end
	return ''
end

function SelectFeed(i)
	i = tonumber(i)
	local e = feeds[i]
	if not e then return end
	sel = i
	bang('!SetVariable Tab ' .. i)
	bang('!SetVariable Offset 0')
	bang('!SetVariable Hide 0')
	bang('!SetVariable MainURL ' .. e.site)
	bang('!SetVariable Status "Lade ' .. e.name .. ' ..."')
	bang('!SetOption RSS Url ' .. e.url)
	bang('[!EnableMeasure RSS][!UpdateMeasure RSS][!UpdateMeasureGroup Items][!UpdateMeter *][!Redraw]')
	bang('[!Delay 400][!CommandMeasure RSS Update]')
end

function Done()
	setStatus('Aktualisiert um ' .. os.date('%H:%M'))
end

function Err(kind)
	local t = {
		['1'] = 'Feed nicht erreichbar - Verbindung pruefen',
		['2'] = 'Download des Feeds fehlgeschlagen',
		['3'] = 'Feed geladen, Format nicht erkannt (siehe Einstellungen)',
	}
	setStatus(t[tostring(kind)] or 'Fehler')
end

function Refresh()
	setStatus('Lade ...')
	bang('!CommandMeasure RSS Update')
end

function ToggleSettings()
	inSettings = not inSettings
	bang('[!HideMeter Tip][!HideMeterGroup HL]')
	bang('!SetVariable Settings ' .. (inSettings and 1 or 0))
	bang('[!UpdateMeter *][!Redraw]')
end

-- ---------- Feeds verwalten ----------
local function normUrl(text)
	local u = clean(text):gsub('%s', '')
	if u == '' then return '' end
	if not u:match('^https?://') then u = 'https://' .. u end
	return u
end

function StartNewName() editMode = 0; bang('!CommandMeasure InputName "ExecuteBatch 1"') end
function StartNewUrl() editMode = 0; bang('!CommandMeasure InputUrl "ExecuteBatch 1"') end
function StartEditName(i) editMode = tonumber(i); bang('!CommandMeasure InputName "ExecuteBatch 1"') end
function StartEditUrl(i) editMode = tonumber(i); bang('!CommandMeasure InputUrl "ExecuteBatch 1"') end

function NameInput(text)
	local n = clean(text):sub(1, 24)
	if n == '' then return end
	if editMode > 0 and feeds[editMode] then
		feeds[editMode].name = n
		saveFeeds()
		push()
		setStatus('Name geaendert')
	else
		pendingName = n
		pushForm()
		bang('[!UpdateMeter *][!Redraw]')
	end
end

function UrlInput(text)
	local u = normUrl(text)
	if u == '' then return end
	if editMode > 0 and feeds[editMode] then
		feeds[editMode].url = u
		feeds[editMode].site = deriveSite(u)
		saveFeeds()
		push()
		if sel == editMode then SelectFeed(sel) end
		setStatus('URL geaendert')
	else
		pendingUrl = u
		pushForm()
		bang('[!UpdateMeter *][!Redraw]')
	end
end

function AddFeed()
	if #feeds >= MAX_FEEDS then
		setStatus('Maximal ' .. MAX_FEEDS .. ' Feeds')
		return
	end
	if pendingName == '' then setStatus('Bitte zuerst einen Namen eingeben') return end
	if pendingUrl == '' then setStatus('Bitte die Feed-URL eingeben') return end
	feeds[#feeds + 1] = { name = pendingName, url = pendingUrl, site = deriveSite(pendingUrl) }
	pendingName, pendingUrl = '', ''
	saveFeeds()
	pushForm()
	push()
	setStatus('Feed hinzugefuegt')
end

function Remove(i)
	i = tonumber(i)
	if not feeds[i] then return end
	if #feeds <= 1 then
		setStatus('Mindestens ein Feed muss bleiben')
		return
	end
	table.remove(feeds, i)
	saveFeeds()
	push()
	if sel == i then
		SelectFeed(math.min(i, #feeds))
	elseif sel > i then
		sel = sel - 1
		bang('[!SetVariable Tab ' .. sel .. '][!UpdateMeter *][!Redraw]')
	end
end

function Move(i, d)
	i, d = tonumber(i), tonumber(d)
	local j = i + d
	if not feeds[i] or not feeds[j] then return end
	feeds[i], feeds[j] = feeds[j], feeds[i]
	if sel == i then sel = j elseif sel == j then sel = i end
	saveFeeds()
	push()
	bang('[!SetVariable Tab ' .. sel .. '][!UpdateMeter *][!Redraw]')
end

-- ---------- Fenstergroesse und Schrift ----------
function StartWidth() bang('!CommandMeasure InputWidth "ExecuteBatch 1"') end
function StartHeight() bang('!CommandMeasure InputHeight "ExecuteBatch 1"') end

function SetWidth(text)
	local v = tonumber((tostring(text):gsub('%s', '')))
	if not v then setStatus('Bitte eine Zahl eingeben') return end
	cfg.w = math.floor(math.max(MIN_W, math.min(3000, v)))
	saveCfg()
	bang('!Refresh')
end

function SetHeight(text)
	local v = tonumber((tostring(text):gsub('%s', '')))
	if not v then setStatus('Bitte eine Zahl eingeben') return end
	cfg.h = math.floor(math.max(MIN_H, math.min(3000, v)))
	saveCfg()
	bang('!Refresh')
end

function FontStep(d)
	d = tonumber(d)
	local v = math.max(8, math.min(16, cfg.fs + d * 0.5))
	if v == cfg.fs then return end
	cfg.fs = v
	saveCfg()
	-- Hover-Unterlegungen sind statisch: neu laden, damit sie zur Schrift passen
	bang('!Refresh')
end

function ToggleBorder(side)
	local key = ({ 'bt', 'bb', 'bl', 'br' })[tonumber(side)]
	if not key then return end
	cfg[key] = 1 - cfg[key]
	saveCfg()
	pushBorders()
	bang('[!UpdateMeter *][!Redraw]')
end

-- ---------- verzoegerter Tooltip ----------
local hover = 0

function Hover(n)
	hover = tonumber(n) or 0
	bang('[!Delay 700][!CommandMeasure RssFeeds ShowTip(' .. hover .. ')]')
end

function Leave()
	hover = 0
	HideTip()
end

function HideTip()
	bang('[!HideMeter Tip][!Redraw]')
end

function ShowTip(n)
	n = tonumber(n)
	if hover ~= n or inSettings or n == 0 then return end
	local pitch = SKIN:ParseFormula(SKIN:ReplaceVariables('#RowPitch#')) or 23
	local top = SKIN:ParseFormula(SKIN:ReplaceVariables('#ListTop#')) or 94
	local bottom = SKIN:ParseFormula(SKIN:ReplaceVariables('#StatusY#')) or 326
	local y = top + (n - 1) * pitch + pitch
	if y + 100 > bottom then y = top + (n - 1) * pitch - 102 end
	bang('!SetOption Tip MeasureName T' .. n)
	bang('!SetOption Tip MeasureName2 D' .. n)
	bang('!SetOption Tip MeasureName3 X' .. n)
	bang('!SetOption Tip Y ' .. math.floor(y))
	bang('[!UpdateMeter Tip][!ShowMeter Tip][!Redraw]')
end
