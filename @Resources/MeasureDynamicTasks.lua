isSelectedMark = 'x'
divider = '|'

COLUMN_INDEX_TASK_NAME = 1
COLUMN_INDEX_CHECKBOX = 2
COLUMN_INDEX_RECURRING = 3   -- Spalte bleibt zur Kompatibilitaet in den Dateien, wird aber nicht mehr benutzt
COLUMN_INDEX_IMPORTANT = 4
COLUMN_INDEX_DETAILS = 5     -- optional: aeltere Dateien haben nur vier Spalten

function Initialize()
	sDynamicMeterFile = SELF:GetOption('DynamicMeterFile')
	BASE = SKIN:GetVariable('CURRENTPATH')
	sStateFile = BASE .. 'state.txt'
	LoadTabs()
	LoadState()
	SelectTabFiles()
	-- LayoutVer: erhoehen, wenn sich das Format von DynamicMeters.inc aendert (erzwingt einmaliges Neuladen mit der neuen Datei)
	LAYOUT_VER = 4
	NEED_REFRESH = not FileContains(sDynamicMeterFile, 'LayoutVer=' .. LAYOUT_VER)
	SHOW_IMPORTANT = SELF:GetNumberOption('SHOW_IMPORTANT', 1)
	TRASH_LIMIT = SELF:GetNumberOption('TRASH_LIMIT', 10)
	WHITE_COLOR = SELF:GetOption('ACTIVE_TASK_COLOR', '255,255,255,255')
	COMPLETED_TASK_COLOR = SELF:GetOption('COMPLETED_TASK_COLOR', '255,255,255,170')
	BUTTON_COLOR = SELF:GetOption('BUTTON_COLOR', '255,255,255,255')
	FONT_FACE = SELF:GetOption('FONT_FACE', 'Inter')
	FONT_SIZE = SELF:GetNumberOption('FONT_SIZE', 15)
	BUTTON_SIZE = SELF:GetNumberOption('BUTTON_SIZE', 16)
	
	RES_PATH = SELF:GetOption('ResPath', '#@#')
	FONT_STYLE = SELF:GetOption('FONT_STYLE', 'Normal')
	LIST_TOP = SELF:GetNumberOption('ListTop', 10)
	LIST_WIDTH = SELF:GetNumberOption('SkinWidth', 600)
	WIN_HEIGHT = SELF:GetNumberOption('WinHeight', 360)
	ROW_HEIGHT = SELF:GetNumberOption('RowHeight', 35)
	-- Raster der Symbolleiste unten: Breite eines Symbols und Abstand
	-- feste Leiste unten; die Liste hat dazwischen Platz fuer VISIBLE_ROWS Zeilen (inkl. Kopfzeile)
	BAR_Y = WIN_HEIGHT - 37
	VISIBLE_ROWS = math.max(2, math.floor((BAR_Y - 6 - LIST_TOP) / ROW_HEIGHT))
	VISIBLE_TASKS = VISIBLE_ROWS
	FONT_MIN = 7
	FONT_MAX = 24
	LoadCfg()

	-- Breite der Checkbox-Spalte
	APPROX_BUTTON_WIDTH = BUTTON_SIZE * 2

	-- Breite des Aufgabentexts: Skinbreite minus Rand, Checkbox und die Symbole rechts.
	-- Nicht SKIN:GetW() verwenden: beim Laden ist die Fensterbreite noch 0, die Breite wuerde negativ.
	-- Symbole rechts: Hoch, Runter, Wichtig (optional)
	local iconCount = 3
	if SHOW_IMPORTANT == 1 then iconCount = iconCount + 1 end
	local iconWidth = BUTTON_SIZE * 4 / 3 + 4
	SKIN_WIDTH = math.floor(LIST_WIDTH - 20 - APPROX_BUTTON_WIDTH - iconCount * iconWidth)
	if SKIN_WIDTH < 50 then SKIN_WIDTH = 50 end
end

function FileContains(path, text)
	local f = io.open(path, 'r')
	if not f then return false end
	local c = f:read('*a')
	f:close()
	return c:find(text, 1, true) ~= nil
end

-- ---------- Einstellungen (ToDoSettings.inc) ----------
function LoadCfg()
	CFG = {
		w = LIST_WIDTH, h = WIN_HEIGHT, fs = FONT_SIZE,
		bt = tonumber(SKIN:GetVariable('BorderTop')) or 1,
		bb = tonumber(SKIN:GetVariable('BorderBottom')) or 0,
		bl = tonumber(SKIN:GetVariable('BorderLeft')) or 0,
		br = tonumber(SKIN:GetVariable('BorderRight')) or 0,
		pa = tonumber(SKIN:GetVariable('PulseA')) or 1,       -- Puls wichtiger Aufgaben: Deckkraft
		pc = tonumber(SKIN:GetVariable('PulseC')) or 0,       -- Puls wichtiger Aufgaben: Farbe nach Rot
		pk = tonumber(SKIN:GetVariable('PulseCol')) or 1,       -- Zielfarbe des Pulses (Nummer in PULSE_COLORS)
		ps = tonumber(SKIN:GetVariable('PulseSec')) or 30,    -- Abstand in Sekunden (5 bis 60, Schritt 5)
	}
	CFG.ps = math.max(5, math.min(60, math.floor(CFG.ps / 5 + 0.5) * 5))
	if CFG.pk < 1 or CFG.pk > 8 then CFG.pk = 1 end
end

function SaveCfg()
	local f = io.open(BASE .. 'ToDoSettings.inc', 'w')
	if not f then return end
	f:write('[Variables]\n')
	f:write('SkinWidth=', string.format('%d', CFG.w), '\n')
	f:write('WinHeight=', string.format('%d', CFG.h), '\n')
	f:write('FONT_SIZE=', string.format('%g', CFG.fs), '\n')
	f:write('BorderTop=', CFG.bt, '\n')
	f:write('BorderBottom=', CFG.bb, '\n')
	f:write('BorderLeft=', CFG.bl, '\n')
	f:write('BorderRight=', CFG.br, '\n')
	f:write('PulseA=', CFG.pa, '\nPulseC=', CFG.pc, '\nPulseSec=', CFG.ps, '\nPulseCol=', CFG.pk, '\n')
	f:close()
end

-- ---------- Karteireiter (tabs.txt: Name|Aufgabendatei|Papierkorbdatei) ----------
MAX_TABS = 8

function CleanName(s)
	s = tostring(s or ''):gsub('[%c"#%[%]|]', ''):gsub('^%s+', ''):gsub('%s+$', '')
	return string.sub(s, 1, 24)
end

function SaveTabs()
	local f = io.open(BASE .. 'tabs.txt', 'w')
	if not f then return end
	for _, t in ipairs(TABS) do f:write(t.name, '|', t.tasks, '|', t.trash, '\n') end
	f:close()
end

function LoadTabs()
	TABS = {}
	local f = io.open(BASE .. 'tabs.txt', 'r')
	if f then
		for line in f:lines() do
			line = line:gsub('\r', '')
			local p = SplitText(line)
			local n = CleanName(p[1])
			if n ~= '' and p[2] and p[2] ~= '' and #TABS < MAX_TABS then
				TABS[#TABS + 1] = { name = n, tasks = p[2], trash = (p[3] and p[3] ~= '') and p[3] or ('trash_' .. p[2]) }
			end
		end
		f:close()
	end
	if #TABS == 0 then
		TABS = {
			{ name = 'Arbeit', tasks = 'tasks.txt', trash = 'trash.txt' },
			{ name = 'Privat', tasks = 'tasks_privat.txt', trash = 'trash_privat.txt' },
		}
		SaveTabs()
	end
	TAB_COUNT = #TABS
end

-- Zustand: Zeile 1 "Reiter|Scrollposition Tab1|Scrollposition Tab2|...", Zeile 2 "Einstellungsseite 0/1"
function LoadState()
	TAB = 1
	SETTINGS = false
	FORM = false
	FORM_TITLE = ''
	FORM_DETAILS = ''
	EDIT_LINE = 0
	OFFSETS = {}
	for t = 1, TAB_COUNT do OFFSETS[t] = 0 end
	local f = io.open(sStateFile, 'r')
	if not f then return end
	local line = f:read('*l')
	local line2 = f:read('*l')
	local line3 = f:read('*l')
	local line4 = f:read('*l')
	local line5 = f:read('*l')
	local line6 = f:read('*l')
	f:close()
	if line then
		local parts = SplitText((line:gsub('\r', '')))
		TAB = tonumber(parts[1]) or 1
		if TAB < 1 or TAB > TAB_COUNT then TAB = 1 end
		for t = 1, TAB_COUNT do OFFSETS[t] = tonumber(parts[t + 1]) or 0 end
	end
	SETTINGS = (line2 ~= nil and (line2:gsub('\r', '')) == '1')
	-- Maske "Neue Aufgabe": offen ja/nein, Titel, Details (ueberlebt ein Refresh)
	FORM = (line3 ~= nil and (line3:gsub('\r', '')) == '1')
	FORM_TITLE = line4 and (line4:gsub('\r', '')) or ''
	FORM_DETAILS = line5 and (line5:gsub('\r', '')) or ''
	EDIT_LINE = line6 and tonumber((line6:gsub('\r', ''))) or 0
	if not FORM then EDIT_LINE = 0 end
end

function SaveState()
	local f = io.open(sStateFile, 'w')
	if not f then return end
	local parts = { tostring(TAB) }
	for t = 1, TAB_COUNT do parts[#parts + 1] = tostring(OFFSETS[t] or 0) end
	f:write(table.concat(parts, '|'), '\n', SETTINGS and '1' or '0', '\n', FORM and '1' or '0', '\n', FORM_TITLE or '', '\n', FORM_DETAILS or '', '\n', tostring(EDIT_LINE or 0), '\n')
	f:close()
end

function SelectTabFiles()
	sTaskListFile = BASE .. TABS[TAB].tasks
	sTrashListFile = BASE .. TABS[TAB].trash
end

function ReadLines(path, initial)
	local f = io.open(path, 'r')
	if not f then
		f = io.open(path, 'w')
		if f then
			f:write(initial or '')
			f:close()
		end
		f = io.open(path, 'r')
	end
	local lines = {}
	if f then
		for line in f:lines() do
			lines[#lines + 1] = line
		end
		f:close()
	end
	return lines
end


function GetTasks()
	local taskList = {}
	-- erste Zeile = Kopfzeile
	for _, line in ipairs(ReadLines(sTaskListFile, '|||\n')) do
		taskList[#taskList + 1] = SplitText(line)
	end
	return taskList
end

function GetTrash()
	local trashTaskList = {}
	for _, line in ipairs(ReadLines(sTrashListFile, '')) do
		trashTaskList[#trashTaskList + 1] = line
	end
	return trashTaskList
end

function Rebuild()

	-- task scheme
		-- name
		-- checked (alt, nur noch zur Anzeige alter Eintraege)
		-- recurring (nicht mehr benutzt)
		-- important
		-- details (optional)

	dynamicOutput = {}
	PULSE_COUNT = 0
	tasks = GetTasks()

	local function out(line) dynamicOutput[#dynamicOutput + 1] = line end

	-- Scrollposition begrenzen; Zeile 1 (Kopfzeile) bleibt immer sichtbar, danach VISIBLE_TASKS Aufgaben
	local maxOffset = math.max(0, (#tasks - 1) - VISIBLE_TASKS)
	local offset = math.floor(OFFSETS[TAB] or 0)
	if offset > maxOffset then offset = maxOffset end
	if offset < 0 then offset = 0 end
	OFFSETS[TAB] = offset
	SaveState()
	local shown = {}
	for i = 2 + offset, math.min(#tasks, 1 + offset + VISIBLE_TASKS) do
		shown[#shown + 1] = i
	end
	if SETTINGS or FORM then shown = {} end

	-- dynamic meters
	local meterStart = #dynamicOutput + 1
	for _, i in ipairs(shown) do
		if i == 1 then
			out("[MeterTaskIcon"..i.."]")
			out("Meter=String")
			out("X=10")
			out("Y="..LIST_TOP)
			out("H="..ROW_HEIGHT)
			out("W="..APPROX_BUTTON_WIDTH)

			out("[MeterRepeatingTask"..i.."]")
			out("Meter=String")
			out("X=R")
			out("Y=r")
			out("H="..ROW_HEIGHT)
			out("W="..SKIN_WIDTH)


		else
		local prevIndex = i - 1
		local nextIndex = i + 1
		local done = (tasks[i][COLUMN_INDEX_CHECKBOX] == isSelectedMark)
		local important = (tasks[i][COLUMN_INDEX_IMPORTANT] == isSelectedMark)
		local details = tasks[i][COLUMN_INDEX_DETAILS] or ''

		-- checkbox: Klick = Aufgabe erledigt = ausblenden und loeschen (Papierkorb)
		out("[MeterTaskIcon"..i.."]")
		out("Meter=String")
		out("Text="..(done and "[#mui-checked]" or "[#mui-check]"))
		out("FontFace=Material Icons")
		out("FontSize="..BUTTON_SIZE)
		out("FontColor="..(done and COMPLETED_TASK_COLOR or WHITE_COLOR))
		out("SolidColor=0,0,0,1")
		out("AntiAlias=1")
		out("ClipString=1")
		out("X=10")
		out(i == shown[1] and ("Y="..LIST_TOP) or "Y=R")
		out("H="..ROW_HEIGHT)
		out("W="..APPROX_BUTTON_WIDTH)
		out("LeftMouseUpAction=[!CommandMeasure \"MeasureDynamicTasks\" \"CompleteTask("..i..")\"]")
		out("DynamicVariables=1")

		-- task name
		out("[MeterRepeatingTask"..i.."]")
		out("Meter=String")
		out("Text="..tasks[i][COLUMN_INDEX_TASK_NAME])
		out("FontFace="..FONT_FACE)
		out("FontSize="..FONT_SIZE)

		-- grey out done task
		if done then
			out("FontColor="..COMPLETED_TASK_COLOR)
		elseif important then
			-- wichtige, offene Aufgabe: Farbe kommt aus #PulseColor# (Lua veraendert sie im Puls)
			out("FontColor=#PulseColor#")
			out("Group=Pulse | Rows")
			out("DynamicVariables=1")
			PULSE_COUNT = PULSE_COUNT + 1
		else
			out("FontColor="..WHITE_COLOR)
		end

		out("SolidColor=0,0,0,1")
		if important then
			out("StringStyle=Bold")
		else
			out("StringStyle="..FONT_STYLE)
		end
		out("AntiAlias=1")
		out("ClipString=1")
		out("X=R")
		out("Y=r")
		out("H="..ROW_HEIGHT)
		out("W="..SKIN_WIDTH)
		-- Details: nach kurzem Hover als Hinweisfeld einblenden (wie die Snippets im RSS-Feed)
		if details ~= '' then
			out("MouseOverAction=[!CommandMeasure \"MeasureDynamicTasks\" \"Hover("..i..")\"]")
			out("MouseLeaveAction=[!CommandMeasure \"MeasureDynamicTasks\" \"Leave()\"]")
		end

		-- up
		out("[MeterTaskUpIcon"..i.."]")
		out("Meter=String")
		if i == 2 then
			out("Text=[#mui-up]")
			out("FontFace=Material Icons")
			out("FontSize="..BUTTON_SIZE)
			out("FontColor=0,0,0,0")
		else
			out("Text=[#mui-up]")
			out("FontFace=Material Icons")
			out("FontSize="..BUTTON_SIZE)
			out("FontColor="..BUTTON_COLOR)
			out("SolidColor=0,0,0,1")
			out("AntiAlias=1")
			out("ClipString=1")
			out("LeftMouseUpAction=[!CommandMeasure \"MeasureDynamicTasks\" \"ChangeOrder("..i..","..prevIndex..")\"][!Refresh][!Refresh]")
		end
		out("X=R")
		out("Y=r")
		out("H="..ROW_HEIGHT)

		-- down
		if #tasks > 2 and i ~= #tasks then
			out("[MeterTaskDownIcon"..i.."]")
			out("Meter=String")
			out("Text=[#mui-down]")
			out("FontFace=Material Icons")
			out("FontSize="..BUTTON_SIZE)
			out("FontColor="..BUTTON_COLOR)
			out("SolidColor=0,0,0,1")
			out("AntiAlias=1")
			out("ClipString=1")
			out("X=R")
			out("Y=r")
			out("H="..ROW_HEIGHT)
			out("LeftMouseUpAction=[!CommandMeasure \"MeasureDynamicTasks\" \"ChangeOrder("..i..","..nextIndex..")\"][!Refresh][!Refresh]")
		end

		if #tasks > 2 and i == #tasks then
			out("[MeterTaskDownIcon"..i.."]")
			out("Meter=String")
			out("Text=[#mui-down]")
			out("FontFace=Material Icons")
			out("FontSize="..BUTTON_SIZE)
			out("FontColor=0,0,0,0")
			out("X=R")
			out("Y=r")
			out("H="..ROW_HEIGHT)
		end

		-- bearbeiten: kleiner Stift links vom Warndreieck, oeffnet die Maske mit den Werten der Aufgabe
		out("[MeterTaskEditIcon"..i.."]")
		out("Meter=String")
		out("Text=[#mui-edit]")
		out("FontFace=Material Icons")
		out("FontSize="..BUTTON_SIZE)
		out("FontColor="..BUTTON_COLOR)
		out("SolidColor=0,0,0,1")
		out("AntiAlias=1")
		out("ClipString=1")
		out("X=R")
		out("Y=r")
		out("H="..ROW_HEIGHT)
		out("LeftMouseUpAction=[!CommandMeasure \"MeasureDynamicTasks\" \"EditTask("..i..")\"]")

		-- wichtig (ganz rechts): Warndreieck mit Ausrufezeichen. Aus = Umriss, an = weiss gefuellt, Ausrufezeichen ausgestanzt.
		-- Das Dreieck ist ein Shape-Meter; darueber liegt ein unsichtbares Textmeter gleicher Groesse als Klickflaeche.
		-- Es ist zugleich das letzte Meter der Zeile (Hoehe ROW_HEIGHT), damit die naechste Zeile richtig anschliesst.
		if SHOW_IMPORTANT == 1 then
			local triA = important and 255 or 115
			out("[MeterImportantTri"..i.."]")
			out("Meter=Shape")
			out("X=4R")
			out("Y=r")
			out("DynamicVariables=1")
			if important then
				out("Shape=Path TriP | Fill Color 255,255,255,#TriA"..i.."# | StrokeWidth 0")
				out("Shape2=Rectangle 10,12.3,2,5.2,1 | Fill Color 255,255,255,255 | StrokeWidth 0")
				out("Shape3=Ellipse 11,19.7,1.2 | Fill Color 255,255,255,255 | StrokeWidth 0")
				out("Shape4=Combine Shape | Exclude Shape2 | Exclude Shape3 | Fill Color 255,255,255,#TriA"..i.."# | StrokeWidth 0")
			else
				out("Shape=Path TriP | Fill Color 255,255,255,1 | StrokeWidth 1.3 | Stroke Color 255,255,255,#TriA"..i.."# | StrokeLineJoin Round")
				out("Shape2=Rectangle 10,12.3,2,5.2,1 | Fill Color 255,255,255,#TriA"..i.."# | StrokeWidth 0")
				out("Shape3=Ellipse 11,19.7,1.2 | Fill Color 255,255,255,#TriA"..i.."# | StrokeWidth 0")
			end
			out("TriP=12.14,10.00 | LineTo 17.86,20.00 | LineTo 18.14,21.50 | LineTo 16.70,22.00 | LineTo 5.30,22.00 | LineTo 3.86,21.50 | LineTo 4.14,20.00 | LineTo 9.86,10.00 | LineTo 11.00,9.00 | ClosePath 1")
			out("[MeterImportantIcon"..i.."]")
			out("Meter=String")
			out("Text=")
			out("SolidColor=0,0,0,1")
			out("X=r")
			out("Y=r")
			out("W=22")
			out("H="..ROW_HEIGHT)
			out("LeftMouseUpAction=[!CommandMeasure \"MeasureDynamicTasks\" \"Toggle("..i..", 4)\"][!Refresh][!Refresh]")
		end

		end
	end

	-- Alle Listen-Meter: Gruppe "Rows" (fuer die Animation) und Mausrad-Aktionen
	do
		local result = {}
		for k = 1, meterStart - 1 do result[#result + 1] = dynamicOutput[k] end
		local k = meterStart
		while k <= #dynamicOutput do
			-- ein Abschnitt: von "[Name]" bis vor den naechsten
			local block = { dynamicOutput[k] }
			k = k + 1
			while k <= #dynamicOutput and not dynamicOutput[k]:match('^%[[%w_]+%]$') do
				block[#block + 1] = dynamicOutput[k]
				k = k + 1
			end
			local isMeter, hasGroup = false, false
			for _, l in ipairs(block) do
				if l == "Meter=String" then isMeter = true end
				if l:match('^Group=') then hasGroup = true end
			end
			for _, l in ipairs(block) do
				result[#result + 1] = l
				if l == "Meter=String" then
					result[#result + 1] = "MouseScrollUpAction=[!CommandMeasure \"MeasureDynamicTasks\" \"Scroll(-1)\"][!Refresh]"
					result[#result + 1] = "MouseScrollDownAction=[!CommandMeasure \"MeasureDynamicTasks\" \"Scroll(1)\"][!Refresh]"
				end
			end
			if isMeter and not hasGroup then result[#result + 1] = "Group=Rows" end
		end
		dynamicOutput = result
	end

	-- drei Punkte mittig unter der Liste, wenn sie scrollbar ist
	if (#tasks - 1) > VISIBLE_TASKS and not SETTINGS and not FORM then
		local dotsX = math.floor(LIST_WIDTH / 2 - 10)
		local dotsY = LIST_TOP + VISIBLE_ROWS * ROW_HEIGHT + 3
		out("[MeterScrollHint]")
		out("Meter=Shape")
		out("X="..dotsX)
		out("Y="..dotsY)
		out("Shape=Ellipse 3,3,2 | Fill Color 255,255,255,200 | StrokeWidth 0")
		out("Shape2=Ellipse 10,3,2 | Fill Color 255,255,255,200 | StrokeWidth 0")
		out("Shape3=Ellipse 17,3,2 | Fill Color 255,255,255,200 | StrokeWidth 0")
	end

	out("[Variables]")
	-- aktiver Reiter (fuer Anzeige: fett + Balken)
	out("Tab="..TAB)
	out("Settings="..(SETTINGS and 1 or 0))
	out("PulseColor="..WHITE_COLOR)
	out("TabCount="..TAB_COUNT)
	out("TabSlots="..math.max(TAB_COUNT, 5))
	for t = 1, MAX_TABS do
		out("Name"..t.."="..(TABS[t] and TABS[t].name or ''))
	end
	out("UndoA="..((#GetTrash() > 0) and 191 or 60))
	-- Maske "Neue Aufgabe"
	out("LayoutVer="..LAYOUT_VER)
	out("Form="..(FORM and 1 or 0))
	out("FormA="..((FORM_TITLE ~= '') and 255 or 100))
	out("FormHasT="..((FORM_TITLE ~= '') and 1 or 0))
	out("FormHasD="..((FORM_DETAILS ~= '') and 1 or 0))
	out("FormTitle="..FORM_TITLE)
	out("FormDetails="..FORM_DETAILS)
	if (EDIT_LINE or 0) > 0 then out("FormBtnTxt=Speichern") end

	-- Deckkraft des Warndreiecks je Aufgabe (die Loesch-Animation blendet es ueber diese Variable aus)
	for i=1,#tasks,1 do
		out("TriA"..i.."="..((tasks[i][COLUMN_INDEX_IMPORTANT] == isSelectedMark) and 255 or 115))
	end

	-- include Font Awesome icons
	out("@Include="..RES_PATH.."MUI.inc")

	-- create dynamic meter file
	local File = io.open(sDynamicMeterFile, 'w')

	-- error handling
	if not File then
		print('Update: unable to open file at ' .. sDynamicMeterFile)
		return
	end

	-- das Skin laeuft im 50-ms-Takt (Puls und Loesch-Animation): alle erzeugten Meter und Measures nur per Bang aktualisieren
	local final = {}
	for _, line in ipairs(dynamicOutput) do
		final[#final + 1] = line
		if line:match('^%[[%w_]+%]$') and line ~= '[Variables]' then final[#final + 1] = 'UpdateDivider=-1' end
	end
	output = table.concat(final, '\n')

	File:write(output)
	File:close()

	if NEED_REFRESH then
		NEED_REFRESH = false
		SKIN:Bang('!Refresh')
	end

	return true

end

function Toggle(lineNumber, columnIndex)

	tasks = GetTasks()
	content = {}

	for i=1,#tasks,1 do 
		if i == lineNumber then
			if tasks[i][columnIndex] == isSelectedMark then
				tasks[i][columnIndex] = ''
			else
				tasks[i][columnIndex] = isSelectedMark
			end
		end

		content[#content+1] = table.concat(tasks[i], divider)
	end

	-- open task list for writing
    hFile = io.open( sTaskListFile, "w+" )
 
    for i = 1, #content do
		hFile:write( string.format( "%s\n", content[i] ) )
    end
 
	hFile:close()

	Rebuild() -- .inc sofort neu schreiben, damit ein einzelnes Refresh reicht
	return true

end


function ChangeOrder(currentLine, nextLine)	
	tasks = GetTasks()
	content = {}
	temp = {}

	-- because of the header line
	if nextLine == 1 then
		return false
	end

	temp = tasks[currentLine]
	tasks[currentLine] = tasks[nextLine]
	tasks[nextLine] = temp

	for i=1,#tasks,1 do 
		content[#content+1] = table.concat(tasks[i], divider)
	end

	hFile = io.open( sTaskListFile, "w+" )
 
    for i = 1, #content do
		hFile:write( string.format( "%s\n", content[i] ) )
    end
 
	hFile:close()

	Rebuild() -- .inc sofort neu schreiben, damit ein einzelnes Refresh reicht
	return true
end
	
-- Text fuer die Dateien: Steuerzeichen und Trennzeichen entfernen, Anfuehrungszeichen entschaerfen
function CleanText(s, max)
	s = tostring(s or ''):gsub('%c', ' '):gsub('|', '/'):gsub('"', "'"):gsub('^%s+', ''):gsub('%s+$', '')
	return string.sub(s, 1, max or 400)
end

function AddTask(newline, details, important)
	-- Trennzeichen entfernen, Leerzeichen trimmen, leere Eingaben ignorieren
	newline = tostring(newline or ''):gsub('|', '/'):gsub('^%s+', ''):gsub('%s+$', '')
	if newline == '' then return false end
	details = CleanText(details, 400)
	-- Zeile: Titel|erledigt|(frei)|wichtig|Details
	local record = newline .. '||' .. '|' .. (important and 'x' or '')
	if details ~= '' then record = record .. '|' .. details end
	ReadLines(sTaskListFile, '|||\n') -- legt die Datei bei Bedarf an
	-- Neue Aufgabe oben einfuegen: Zeile 1 ist die Kopfzeile und bleibt Zeile 1, die neue Aufgabe wird Zeile 2
	local lines = {}
	local hFile = io.open(sTaskListFile, "r")
	for line in hFile:lines() do lines[#lines + 1] = line end
	hFile:close()
	if #lines == 0 then lines[1] = "|||" end
	table.insert(lines, 2, record)
	hFile = io.open(sTaskListFile, "w")
	hFile:write(table.concat(lines, "\n"), "\n")
	hFile:close()
	OFFSETS[TAB] = 0 -- ganz nach oben scrollen, damit die neue Aufgabe sichtbar ist
	Rebuild() -- .inc sofort neu schreiben, damit ein einzelnes Refresh reicht
	return true
end

function AddToTrash(newline)
	ReadLines(sTrashListFile, '')
	-- read entire task list
	local hFile = io.open(sTrashListFile, "r")
	local wholeFile = hFile:read("*a")
	hFile:close()
	-- write task list back to itself and add new line
	hFile = io.open(sTrashListFile, "w")
	hFile:write(wholeFile)
	-- we add tree ||| because of scheme. 
	-- todo: do it with loop ;)
	hFile:write(newline, "\n")
	hFile:close()
	return true
end

function RemoveTask( starting_line, isPermanentDelete )
	targetFile = sTaskListFile
	tasks = GetTasks()

	if isPermanentDelete == 1 then
		targetFile = sTrashListFile
	end
	
    local hFile = io.open( targetFile, "r" )
 
    content = {}
    i = 1;
    for line in hFile:lines() do
        if i < starting_line or i >= starting_line + 1 then
	    content[#content+1] = line
	end
	i = i + 1
    end
 
    if i > starting_line and i < starting_line + 1 then
		print( "Warning: Tried to remove lines after EOF." )
    end
 
	-- close task list for reading
    hFile:close()
	
	-- open task list for writing
    hFile = io.open( targetFile, "w+" )
 
    for i = 1, #content do
		hFile:write( string.format( "%s\n", content[i] ) )
    end
 
	hFile:close()

	-- not to trash
	if isPermanentDelete ~= 1 then
		local t = tasks[starting_line]
		AddToTrash(t[1] .. '|' .. (t[COLUMN_INDEX_DETAILS] or '') .. '|' .. ((t[COLUMN_INDEX_IMPORTANT] == isSelectedMark) and 'x' or ''))

		local trashTasks = GetTrash()
		local tableLength = #trashTasks

		if tableLength > TRASH_LIMIT then
			RemoveTask(1,1)
		end

	end

	Rebuild() -- .inc sofort neu schreiben, damit ein einzelnes Refresh reicht
	return true
end

function UndoDeletedTask()
	local trashTasks = GetTrash()
	local tableLength = #trashTasks
	if tableLength == 0 then return false end

	-- Papierkorbzeile: Titel|Details|wichtig (aeltere Zeilen enthalten nur den Titel)
	local p = SplitText((trashTasks[tableLength]:gsub('\r', '')))
	RemoveTask(tableLength,1)
	AddTask(p[1], p[2], p[3] == isSelectedMark)

end

-- string split function (trennt an "|", unabhaengig von der Lua-Version)
function SplitText(inputstr)
	local t = {}
	local start = 1
	while true do
		local pos = string.find(inputstr, '|', start, true)
		if not pos then
			t[#t + 1] = string.sub(inputstr, start)
			break
		end
		t[#t + 1] = string.sub(inputstr, start, pos - 1)
		start = pos + 1
	end
	return t
end


-- Schriftgroesse der Liste aendern (delta in pt); steht in ToDoSettings.inc
function ChangeFontSize(delta)
	local newSize = FONT_SIZE + delta
	if newSize < FONT_MIN then newSize = FONT_MIN end
	if newSize > FONT_MAX then newSize = FONT_MAX end
	if newSize == FONT_SIZE then return false end
	FONT_SIZE = newSize
	CFG.fs = newSize
	SaveCfg()
	Rebuild()
	return true
end


-- Karteireiter wechseln (1 = Arbeit, 2 = Privat); Reiter und Scrollposition stehen in state.txt
function SetTab(n)
	if n < 1 or n > TAB_COUNT then return false end
	TAB = n
	SelectTabFiles()
	SaveState()
	Rebuild()
	return true
end

-- Liste scrollen (delta = Anzahl Zeilen)
function Scroll(delta)
	OFFSETS[TAB] = (OFFSETS[TAB] or 0) + delta
	Rebuild()
	return true
end


-- ---------- Einstellungsseite ----------
function ToggleSettings()
	SETTINGS = not SETTINGS
	if SETTINGS then FORM = false; EDIT_LINE = 0; FORM_TITLE = ''; FORM_DETAILS = '' end
	SaveState()
	Rebuild()
	return true
end

function ToggleBorder(n)
	local key = ({ 'bt', 'bb', 'bl', 'br' })[tonumber(n)]
	if not key then return false end
	CFG[key] = 1 - CFG[key]
	SaveCfg()
	return true
end

function StartWidth() SKIN:Bang('!CommandMeasure', 'InputWidth', 'ExecuteBatch 1') end
function StartHeight() SKIN:Bang('!CommandMeasure', 'InputHeight', 'ExecuteBatch 1') end

function SetWidth(text)
	local v = tonumber((tostring(text):gsub('%s', '')))
	if not v then return false end
	CFG.w = math.floor(math.max(480, math.min(3000, v)))
	SaveCfg()
	return true
end

function SetHeight(text)
	local v = tonumber((tostring(text):gsub('%s', '')))
	if not v then return false end
	CFG.h = math.floor(math.max(360, math.min(3000, v)))
	SaveCfg()
	return true
end

local tabEdit = 0   -- 0 = neuer Reiter, sonst Nummer des Reiters, der umbenannt wird

function StartAddTab()
	if #TABS >= MAX_TABS then return end
	tabEdit = 0
	SKIN:Bang('!CommandMeasure', 'InputTabName', 'ExecuteBatch 1')
end

function StartRenameTab(i)
	tabEdit = tonumber(i)
	SKIN:Bang('!CommandMeasure', 'InputTabName', 'ExecuteBatch 1')
end

local function uniqueFile(prefix)
	local k = 1
	while true do
		local name = prefix .. k .. '.txt'
		local f = io.open(BASE .. name, 'r')
		if not f then return name end
		f:close()
		k = k + 1
	end
end

function TabNameInput(text)
	local n = CleanName(text)
	if n == '' then return false end
	if tabEdit > 0 and TABS[tabEdit] then
		TABS[tabEdit].name = n
	elseif #TABS < MAX_TABS then
		local tf = uniqueFile('tasks_tab')
		TABS[#TABS + 1] = { name = n, tasks = tf, trash = 'trash_' .. tf }
		TAB_COUNT = #TABS
		OFFSETS[TAB_COUNT] = 0
	end
	SaveTabs()
	SaveState()
	Rebuild()
	return true
end

function MoveTab(i, d)
	i, d = tonumber(i), tonumber(d)
	local j = i + d
	if not TABS[i] or not TABS[j] then return false end
	TABS[i], TABS[j] = TABS[j], TABS[i]
	OFFSETS[i], OFFSETS[j] = OFFSETS[j], OFFSETS[i]
	if TAB == i then TAB = j elseif TAB == j then TAB = i end
	SaveTabs()
	SaveState()
	SelectTabFiles()
	Rebuild()
	return true
end

function DeleteTab(i)
	i = tonumber(i)
	if not TABS[i] or #TABS <= 1 then return false end
	table.remove(TABS, i)
	table.remove(OFFSETS, i)
	TAB_COUNT = #TABS
	if TAB > TAB_COUNT then TAB = TAB_COUNT elseif TAB > i then TAB = TAB - 1 end
	if TAB < 1 then TAB = 1 end
	SaveTabs()
	SaveState()
	SelectTabFiles()
	Rebuild()
	return true
end

-- ---------- Puls wichtiger Aufgaben ----------
-- Alle PS Sekunden pulsiert die Schrift offener, wichtiger Aufgaben zweimal kurz: Deckkraft sinkt auf 50 % und/oder
-- die Farbe wechselt nach Rot. Das Skin laeuft im 50-ms-Takt; die Funktion tut ausserhalb eines Pulses fast nichts.
local PULSE_TICKS = 12            -- ein Puls = 12 Takte = 0,6 s, zwei Pulse hintereinander
local PULSE_COLORS = { {255,50,50}, {255,150,40}, {255,215,60}, {80,220,120}, {90,200,250}, {110,130,255}, {230,100,220}, {255,255,255} }
local pulseT = nil
local lastSec = -1
local firstCall = true

local function parseColor(s)
	s = tostring(s or '')
	if s:find(',', 1, true) then
		local n = {}
		for v in s:gmatch('%d+') do n[#n + 1] = tonumber(v) end
		return n[1] or 255, n[2] or 255, n[3] or 255, n[4] or 255
	end
	s = s:gsub('[^%x]', '')
	if #s >= 6 then
		return tonumber(s:sub(1, 2), 16), tonumber(s:sub(3, 4), 16), tonumber(s:sub(5, 6), 16), (#s >= 8) and tonumber(s:sub(7, 8), 16) or 255
	end
	return 255, 255, 255, 255
end

local function setPulse(w)
	local r, g, b, a = parseColor(WHITE_COLOR)
	if CFG.pc == 1 then
		local c = PULSE_COLORS[CFG.pk] or PULSE_COLORS[1]
		r = r + (c[1] - r) * w
		g = g + (c[2] - g) * w
		b = b + (c[3] - b) * w
	end
	if CFG.pa == 1 then a = a * (1 - 0.5 * w) end
	SKIN:Bang('!SetVariable', 'PulseColor', string.format('%d,%d,%d,%d', math.floor(r + 0.5), math.floor(g + 0.5), math.floor(b + 0.5), math.floor(a + 0.5)))
	SKIN:Bang('[!UpdateMeterGroup Pulse][!Redraw]')
end

-- ---------- Maske "Neue Aufgabe" ----------
-- Titel und Details werden per Eingabefeld (InputText) ueber dem jeweiligen Feld erfasst; erst "Aufgabe hinzufuegen" legt die Aufgabe an.
function OpenForm()
	FORM = true
	EDIT_LINE = 0
	SETTINGS = false
	FORM_TITLE = ''
	FORM_DETAILS = ''
	SaveState()
	Rebuild()
	SKIN:Bang('!Refresh')
	return true
end

function FormField(k)
	local m = (tonumber(k) == 1) and 'InputFormTitle' or 'InputFormDetails'
	SKIN:Bang('!CommandMeasure', m, 'ExecuteBatch 1')
end

function FormSet(k, text)
	if tonumber(k) == 1 then
		FORM_TITLE = CleanText(text, 120)
	else
		FORM_DETAILS = CleanText(text, 400)
	end
	SaveState()
	Rebuild()
	SKIN:Bang('!Refresh')
	return true
end

function FormSubmit()
	if FORM_TITLE == '' then
		-- ohne Titel: Titelfeld oeffnen
		FormField(1)
		return false
	end
	local t, d = FORM_TITLE, FORM_DETAILS
	if (EDIT_LINE or 0) > 0 then
		local n = EDIT_LINE
		FORM = false
		EDIT_LINE = 0
		FORM_TITLE = ''
		FORM_DETAILS = ''
		UpdateTask(n, t, d)
		SKIN:Bang('!Refresh')
		return true
	end
	FORM = false
	FORM_TITLE = ''
	FORM_DETAILS = ''
	AddTask(t, d, false)
	SKIN:Bang('!Refresh')
	return true
end

-- Stift-Icon: Maske mit den Werten der Aufgabe oeffnen; "Speichern" ueberschreibt die Aufgabe statt eine neue anzulegen
function EditTask(i)
	i = tonumber(i)
	if anim or not i or i < 2 then return false end
	tasks = GetTasks()
	if not tasks[i] then return false end
	SKIN:Bang('[!HideMeter Tip]')
	EDIT_LINE = i
	FORM = true
	SETTINGS = false
	FORM_TITLE = CleanText(tasks[i][COLUMN_INDEX_TASK_NAME], 120)
	FORM_DETAILS = CleanText(tasks[i][COLUMN_INDEX_DETAILS], 400)
	SaveState()
	Rebuild()
	SKIN:Bang('!Refresh')
	return true
end

function UpdateTask(n, title, details)
	tasks = GetTasks()
	if not tasks[n] then return false end
	title = tostring(title or ''):gsub('|', '/'):gsub('^%s+', ''):gsub('%s+$', '')
	if title == '' then return false end
	local row = tasks[n]
	for c = 1, 4 do row[c] = row[c] or '' end
	row[COLUMN_INDEX_TASK_NAME] = title
	row[COLUMN_INDEX_DETAILS] = CleanText(details, 400)
	local content = {}
	for i = 1, #tasks do content[#content + 1] = table.concat(tasks[i], divider) end
	local hFile = io.open(sTaskListFile, "w")
	hFile:write(table.concat(content, "\n"), "\n")
	hFile:close()
	Rebuild()
	return true
end

function FormDiscard()
	FORM = false
	EDIT_LINE = 0
	FORM_TITLE = ''
	FORM_DETAILS = ''
	SaveState()
	Rebuild()
	SKIN:Bang('!Refresh')
	return true
end

-- ---------- Details beim Hover (wie die Snippets im RSS-Feed) ----------
local hoverRow = 0
anim = nil

function Hover(n)
	hoverRow = tonumber(n) or 0
	SKIN:Bang('[!Delay 700][!CommandMeasure "MeasureDynamicTasks" "ShowTip(' .. hoverRow .. ')"]')
end

function Leave()
	hoverRow = 0
	SKIN:Bang('[!HideMeter Tip][!Redraw]')
end

function ShowTip(n)
	n = tonumber(n)
	if hoverRow ~= n or n == 0 or SETTINGS or FORM or anim then return end
	local t = tasks and tasks[n]
	local d = t and t[COLUMN_INDEX_DETAILS] or ''
	if d == '' then return end
	local w = LIST_WIDTH - 30 - 16
	local cw = FONT_SIZE * 0.62
	local cpl = math.max(10, math.floor((w - 16) / cw))
	local lines = math.min(10, math.ceil(#d / cpl))
	local h = math.ceil(lines * FONT_SIZE * 1.67 + 16)
	local rowY = LIST_TOP + (n - 2 - (OFFSETS[TAB] or 0)) * ROW_HEIGHT
	local y = rowY + ROW_HEIGHT - 4
	if y + h > BAR_Y then y = rowY - h + 4 end
	SKIN:Bang('!SetOption', 'Tip', 'FontSize', tostring(FONT_SIZE))
	SKIN:Bang('!SetOption', 'Tip', 'Text', d)
	SKIN:Bang('!SetOption', 'Tip', 'W', tostring(w))
	SKIN:Bang('!SetOption', 'Tip', 'H', tostring(h))
	SKIN:Bang('!SetOption', 'Tip', 'Y', tostring(math.floor(y)))
	SKIN:Bang('[!UpdateMeter Tip][!ShowMeter Tip][!Redraw]')
end

-- ---------- Erledigt = loeschen, mit Animation ----------
-- 1 s lang blendet die Zeile aus (20 Takte zu 50 ms), danach schrumpft sie in 0,3 s auf Hoehe 0, sodass die Zeilen darunter
-- hochruecken (alle Meter sind relativ positioniert). Dann wandert die Aufgabe in den Papierkorb und das Skin laedt neu.
local FADE_TICKS = 20
local SLIDE_TICKS = 6

local function animMeters(i)
	local fade, all = {}, {}
	local done = (tasks[i][COLUMN_INDEX_CHECKBOX] == isSelectedMark)
	local important = (tasks[i][COLUMN_INDEX_IMPORTANT] == isSelectedMark)
	local function add(name, color, visible)
		all[#all + 1] = name
		if visible then
			local r, g, b, a = parseColor(color)
			fade[#fade + 1] = { name, r, g, b, a }
		end
	end
	local base = done and COMPLETED_TASK_COLOR or WHITE_COLOR
	add('MeterTaskIcon' .. i, base, true)
	add('MeterRepeatingTask' .. i, base, true)
	add('MeterTaskUpIcon' .. i, BUTTON_COLOR, i ~= 2)
	if #tasks > 2 then add('MeterTaskDownIcon' .. i, BUTTON_COLOR, i ~= #tasks) end
	add('MeterTaskEditIcon' .. i, BUTTON_COLOR, true)
	if SHOW_IMPORTANT == 1 then add('MeterImportantIcon' .. i, '255,255,255,0', false) end   -- unsichtbare Klickflaeche, nur fuer die Hoehe
	local tri = (SHOW_IMPORTANT == 1) and { 'MeterImportantTri' .. i, 'TriA' .. i, important and 255 or 115 } or nil
	return fade, all, tri
end

function CompleteTask(i)
	i = tonumber(i)
	if anim or not i or i < 2 or not tasks or not tasks[i] then return false end
	-- laufenden Puls beenden, Hinweisfeld ausblenden
	if pulseT then pulseT = nil; setPulse(0) end
	SKIN:Bang('[!HideMeter Tip]')
	local fade, all, tri = animMeters(i)
	anim = { i = i, t = 0, fade = fade, all = all, tri = tri }
	-- Haken sofort sichtbar machen
	SKIN:Bang('!SetOption', 'MeterTaskIcon' .. i, 'Text', '[#mui-checked]')
	SKIN:Bang('[!UpdateMeter MeterTaskIcon' .. i .. '][!Redraw]')
	return true
end

local function animStep()
	anim.t = anim.t + 1
	local t = anim.t
	if t <= FADE_TICKS then
		local f = 1 - t / FADE_TICKS
		local parts = {}
		for _, m in ipairs(anim.fade) do
			parts[#parts + 1] = string.format('[!SetOption %s FontColor "%d,%d,%d,%d"][!UpdateMeter %s]', m[1], m[2], m[3], m[4], math.floor(m[5] * f + 0.5), m[1])
		end
		if anim.tri then
			parts[#parts + 1] = string.format('[!SetVariable %s %d][!UpdateMeter %s]', anim.tri[2], math.floor(anim.tri[3] * f + 0.5), anim.tri[1])
		end
		parts[#parts + 1] = '[!Redraw]'
		SKIN:Bang(table.concat(parts))
	elseif t <= FADE_TICKS + SLIDE_TICKS then
		local h = math.max(1, math.floor(ROW_HEIGHT * (1 - (t - FADE_TICKS) / SLIDE_TICKS)))
		local parts = {}
		for _, name in ipairs(anim.all) do
			parts[#parts + 1] = string.format('[!SetOption %s H %d]', name, h)
		end
		parts[#parts + 1] = '[!UpdateMeterGroup Rows][!Redraw]'
		SKIN:Bang(table.concat(parts))
	else
		local i = anim.i
		anim = nil
		RemoveTask(i)
		SKIN:Bang('!Refresh')
	end
end

function Update()
	if firstCall then
		firstCall = false
		Rebuild()
		return 0
	end
	if anim then
		animStep()
		return 0
	end
	if pulseT then
		pulseT = pulseT + 1
		if pulseT >= PULSE_TICKS * 2 then
			pulseT = nil
			setPulse(0)
		else
			setPulse(math.sin(math.pi * (pulseT % PULSE_TICKS) / PULSE_TICKS))
		end
		return 0
	end
	if (CFG.pa + CFG.pc) == 0 or SETTINGS or (PULSE_COUNT or 0) == 0 then return 0 end
	local sec = os.time()
	if sec ~= lastSec then
		lastSec = sec
		if sec % CFG.ps == 0 then pulseT = 0 end
	end
	return 0
end

function TogglePulse(n)
	local key = ({ 'pa', 'pc' })[tonumber(n)]
	if not key then return false end
	CFG[key] = 1 - CFG[key]
	SaveCfg()
	return true
end

function SetPulseSec(v)
	v = tonumber(v)
	if not v then return false end
	CFG.ps = math.max(5, math.min(60, math.floor(v / 5 + 0.5) * 5))
	SaveCfg()
	return true
end

function SetPulseColor(i)
	i = tonumber(i)
	if not i or i < 1 or i > 8 then return false end
	CFG.pk = i
	SaveCfg()
	return true
end
