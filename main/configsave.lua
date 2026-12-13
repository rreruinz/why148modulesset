-- main/configsave.lua  (repo: rreruinz/why148modulesset, path: main/configsave.lua)
-- Built into the Config panel by the hub. ctx has: Make, Theme (colors), Hub, Width, Height, NoDragTag.
--
-- Saves and loads the settings of every module (Combat, Misc, World ...) as named configs:
--   name box   the name of the config (type one, or click a config in the list to pick it)
--   Save       writes the current settings of all modules to <name>   (a new name makes a new config)
--   Load       sets every module to the picked config (the tabs are rebuilt with the saved values)
--   New        makes a new config with the default settings (the name in the box, or "config 2" ...)
--   Rename     renames the picked config to the name in the box
--   Delete     deletes the picked config (click twice)
--
-- Files: workspace/why148/configs/<name>.json  (needs writefile / readfile; without them configs only live until
-- you rejoin). How it works: every module registers a function with the hub (Hub.Register) that returns its
-- settings. Loading puts the saved settings in Hub.Pending and rebuilds the tab modules, which read them
-- while they build (Hub.GetPending).
-- build(page, ctx) returns { Unload = function }

local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

local M = {}

local FOLDER = "why148"
local CFG_DIR = FOLDER .. "/configs"
local MAX_NAME = 24

-- ---------------------------------------------------------
-- settings <-> json  (Color3, EnumItem and Vector2 get a small tagged table)
-- ---------------------------------------------------------
local function enc(v)
	local t = typeof(v)
	if t == "number" or t == "string" or t == "boolean" then
		return v
	elseif t == "Color3" then
		return { __t = "C3", r = v.R, g = v.G, b = v.B }
	elseif t == "EnumItem" then
		return { __t = "E", e = tostring(v.EnumType), n = v.Name }
	elseif t == "Vector2" then
		return { __t = "V2", x = v.X, y = v.Y }
	elseif t == "table" then
		local out = {}
		for k, val in pairs(v) do
			local e = enc(val)
			if e ~= nil then
				out[tostring(k)] = e
			end
		end
		return out
	end
	return nil
end

local function dec(v)
	if type(v) ~= "table" then
		return v
	end
	if v.__t == "C3" then
		return Color3.new(tonumber(v.r) or 0, tonumber(v.g) or 0, tonumber(v.b) or 0)
	elseif v.__t == "E" then
		local ok, item = pcall(function()
			return Enum[v.e][v.n]
		end)
		return ok and item or nil
	elseif v.__t == "V2" then
		return Vector2.new(tonumber(v.x) or 0, tonumber(v.y) or 0)
	end
	local out = {}
	for k, val in pairs(v) do
		out[k] = dec(val)
	end
	return out
end

-- ---------------------------------------------------------
-- storage: files when the executor has them, else memory
-- ---------------------------------------------------------
local hasFs = typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
	and typeof(listfiles) == "function" and typeof(makefolder) == "function" and typeof(isfolder) == "function"
	and typeof(delfile) == "function"

local mem
do
	local ok, env = pcall(getgenv)
	if ok and type(env) == "table" then
		env.Y1_CONFIG_MEM = env.Y1_CONFIG_MEM or {}
		mem = env.Y1_CONFIG_MEM
	else
		mem = {}
	end
end

local function ensureFolders()
	if not hasFs then
		return
	end
	pcall(function()
		if not isfolder(FOLDER) then
			makefolder(FOLDER)
		end
		if not isfolder(CFG_DIR) then
			makefolder(CFG_DIR)
		end
	end)
end

local function pathOf(name)
	return CFG_DIR .. "/" .. name .. ".json"
end

local function sanitize(str)
	str = tostring(str or "")
	str = string.gsub(str, "[^%w _%-]", "")
	str = string.match(str, "^%s*(.-)%s*$") or ""
	return string.sub(str, 1, MAX_NAME)
end

local function listConfigs()
	local names = {}
	if hasFs then
		ensureFolders()
		local ok, files = pcall(listfiles, CFG_DIR)
		if ok and type(files) == "table" then
			for _, p in ipairs(files) do
				local n = string.match(p, "([^/\\]+)%.json$")
				if n then
					names[#names + 1] = n
				end
			end
		end
	else
		for n in pairs(mem) do
			names[#names + 1] = n
		end
	end
	table.sort(names, function(a, b)
		return string.lower(a) < string.lower(b)
	end)
	return names
end

local function exists(name)
	if hasFs then
		local ok, res = pcall(isfile, pathOf(name))
		return ok and res
	end
	return mem[name] ~= nil
end

-- returns true, or false + the reason
local function writeConfig(name, data)
	local ok, json = pcall(function()
		return HttpService:JSONEncode({ version = 1, name = name, saved = os.time(), data = enc(data) })
	end)
	if not ok then
		return false, "could not encode"
	end
	if hasFs then
		ensureFolders()
		local ok2, err = pcall(writefile, pathOf(name), json)
		if not ok2 then
			return false, tostring(err)
		end
		return true
	end
	mem[name] = json
	return true
end

-- returns the settings table, or nil + the reason
local function readConfig(name)
	local json
	if hasFs then
		local ok, res = pcall(readfile, pathOf(name))
		if not ok then
			return nil, "could not read"
		end
		json = res
	else
		json = mem[name]
	end
	if type(json) ~= "string" then
		return nil, "not found"
	end
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(json)
	end)
	if not ok or type(decoded) ~= "table" then
		return nil, "file is damaged"
	end
	return dec(decoded.data or {}), nil, json
end

local function deleteConfig(name)
	if hasFs then
		return pcall(delfile, pathOf(name))
	end
	mem[name] = nil
	return true
end

-- ---------------------------------------------------------
-- the panel
-- ---------------------------------------------------------
function M.build(page, ctx)
	local mk = ctx.Make
	local T = ctx.Theme or {}
	local Hub = ctx.Hub
	local NO_DRAG = ctx.NoDragTag or "HubNoDrag"

	local C = {
		FACE_BOTTOM = T.FACE_BOTTOM or Color3.fromRGB(18, 18, 22),
		INNER_LINE = T.INNER_LINE or Color3.fromRGB(40, 40, 46),
		OUTLINE = T.OUTLINE or Color3.fromRGB(70, 70, 80),
		TEXT_IDLE = T.TEXT_IDLE or Color3.fromRGB(120, 120, 128),
		TEXT_HOVER = T.TEXT_HOVER or Color3.fromRGB(190, 190, 198),
		TEXT_ACTIVE = T.TEXT_ACTIVE or Color3.fromRGB(255, 255, 255),
	}
	local fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local PAD, GAP, BTN_H, BOX_H, STATUS_H = 10, 4, 22, 24, 14
	local W, H = ctx.Width, ctx.Height

	local function tw(obj, props)
		TweenService:Create(obj, fast, props):Play()
	end

	local function tag(obj)
		pcall(function()
			obj:AddTag(NO_DRAG)
		end)
	end

	local selected = nil -- the picked config
	local rows = {} -- [name] = { button, label, line }
	local statusLabel, nameBox, listFrame
	local deleteArmed = nil

	local function setStatus(text, bad)
		if statusLabel then
			statusLabel.Text = text
			statusLabel.TextColor3 = bad and Color3.fromRGB(200, 110, 110) or C.TEXT_IDLE
		end
	end

	-- ---- layout ----
	local btnW3 = math.floor((W - PAD * 2 - GAP * 2) / 3)
	local btnW2 = math.floor((W - PAD * 2 - GAP) / 2)
	local boxY = PAD
	local listY = boxY + BOX_H + 6
	local btn2Y = H - PAD - STATUS_H - 4 - BTN_H
	local btn1Y = btn2Y - GAP - BTN_H
	local listH = math.max(40, btn1Y - 6 - listY)
	local statusY = H - PAD - STATUS_H

	-- name box
	local nameBack = mk("Frame", {
		Name = "NameBack", BackgroundColor3 = C.FACE_BOTTOM, BorderSizePixel = 0, ZIndex = 4,
		Position = UDim2.fromOffset(PAD, boxY), Size = UDim2.fromOffset(W - PAD * 2, BOX_H),
	}, page)
	mk("UIStroke", { Color = C.INNER_LINE, Thickness = 1 }, nameBack)
	tag(nameBack)
	nameBox = mk("TextBox", {
		Name = "NameBox", BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, ClearTextOnFocus = false,
		Text = "", PlaceholderText = "config name", PlaceholderColor3 = Color3.fromRGB(85, 85, 94),
		Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0), Font = Enum.Font.Gotham, TextSize = 12,
		TextColor3 = C.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Left,
	}, nameBack)
	tag(nameBox)
	nameBox.Focused:Connect(function()
		nameBox.TextColor3 = C.TEXT_ACTIVE
	end)
	nameBox.FocusLost:Connect(function()
		nameBox.TextColor3 = C.TEXT_HOVER
		local clean = sanitize(nameBox.Text)
		nameBox.Text = clean
	end)

	-- list of configs
	local listBack = mk("Frame", {
		Name = "ListBack", BackgroundColor3 = C.FACE_BOTTOM, BorderSizePixel = 0, ZIndex = 4,
		Position = UDim2.fromOffset(PAD, listY), Size = UDim2.fromOffset(W - PAD * 2, listH),
	}, page)
	mk("UIStroke", { Color = C.INNER_LINE, Thickness = 1 }, listBack)
	tag(listBack)
	listFrame = mk("ScrollingFrame", {
		Name = "List", BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Active = true,
		Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4), ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.OUTLINE, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.Never,
	}, listBack)
	tag(listFrame)
	mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, listFrame)
	local emptyLabel = mk("TextLabel", {
		Name = "Empty", BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Text = "no configs yet",
		Size = UDim2.fromScale(1, 1), Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Color3.fromRGB(85, 85, 94),
	}, listBack)

	-- status line
	statusLabel = mk("TextLabel", {
		Name = "Status", BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Text = "",
		Position = UDim2.fromOffset(PAD + 1, statusY), Size = UDim2.fromOffset(W - PAD * 2, STATUS_H),
		Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = C.TEXT_IDLE, TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, page)

	-- ---- list handling ----
	local function paintRows()
		for name, r in pairs(rows) do
			local on = (name == selected)
			tw(r.label, { TextColor3 = on and C.TEXT_ACTIVE or C.TEXT_IDLE })
			tw(r.line, { Color = on and C.OUTLINE or C.INNER_LINE })
		end
	end

	local function pick(name)
		selected = name
		deleteArmed = nil
		if name then
			nameBox.Text = name
		end
		paintRows()
	end

	local function refreshList()
		for _, r in pairs(rows) do
			r.button:Destroy()
		end
		rows = {}
		local names = listConfigs()
		emptyLabel.Visible = #names == 0
		if selected and not exists(selected) then
			selected = nil
		end
		for i, name in ipairs(names) do
			local button = mk("TextButton", {
				Name = "Cfg" .. i, AutoButtonColor = false, Selectable = false, Text = "", LayoutOrder = i, ZIndex = 6,
				BackgroundColor3 = C.FACE_BOTTOM, BorderSizePixel = 0, Size = UDim2.new(1, -4, 0, 20),
			}, listFrame)
			tag(button)
			local line = mk("UIStroke", { Color = C.INNER_LINE, Thickness = 1 }, button)
			local label = mk("TextLabel", {
				BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 7, Active = false, Text = name,
				Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0), Font = Enum.Font.Gotham, TextSize = 12,
				TextColor3 = C.TEXT_IDLE, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
			}, button)
			rows[name] = { button = button, label = label, line = line }
			button.MouseEnter:Connect(function()
				if name ~= selected then
					tw(label, { TextColor3 = C.TEXT_HOVER })
				end
			end)
			button.MouseLeave:Connect(function()
				tw(label, { TextColor3 = name == selected and C.TEXT_ACTIVE or C.TEXT_IDLE })
			end)
			button.Activated:Connect(function()
				pick(name)
			end)
		end
		paintRows()
	end

	-- ---- buttons ----
	local buttons = {}
	local function makeButton(text, x, y, w, onClick)
		local button = mk("TextButton", {
			Name = text .. "Button", AutoButtonColor = false, Selectable = false, Text = "",
			BackgroundColor3 = C.FACE_BOTTOM, BorderSizePixel = 0, ZIndex = 4,
			Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, BTN_H),
		}, page)
		tag(button)
		mk("UIStroke", { Color = C.INNER_LINE, Thickness = 1 }, button)
		local label = mk("TextLabel", {
			Name = "Label", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Text = text,
			Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.TEXT_IDLE, ZIndex = 5, Active = false,
		}, button)
		button.MouseEnter:Connect(function()
			tw(label, { TextColor3 = C.TEXT_HOVER })
		end)
		button.MouseLeave:Connect(function()
			tw(label, { TextColor3 = C.TEXT_IDLE })
		end)
		button.Activated:Connect(onClick)
		buttons[text] = label
		return label
	end

	local function resetDelete()
		deleteArmed = nil
		if buttons.Delete then
			buttons.Delete.Text = "Delete"
		end
	end

	local function nameToUse()
		local n = sanitize(nameBox.Text)
		if n == "" and selected then
			n = selected
		end
		return n
	end

	local function doSave()
		resetDelete()
		local name = nameToUse()
		if name == "" then
			setStatus("type a name first", true)
			return
		end
		local existed = exists(name)
		local ok, err = writeConfig(name, Hub.Snapshot())
		if not ok then
			setStatus("save failed: " .. tostring(err), true)
			return
		end
		selected = name
		nameBox.Text = name
		refreshList()
		setStatus((existed and "saved over '" or "saved '") .. name .. "'")
	end

	local function doLoad()
		resetDelete()
		local name = selected or sanitize(nameBox.Text)
		if name == "" or not exists(name) then
			setStatus("pick a config to load", true)
			return
		end
		local data, err = readConfig(name)
		if not data then
			setStatus("load failed: " .. tostring(err), true)
			return
		end
		selected = name
		nameBox.Text = name
		paintRows()
		Hub.ApplyConfig(data)
		setStatus("loaded '" .. name .. "'")
	end

	local function doNew()
		resetDelete()
		local name = sanitize(nameBox.Text)
		if name == "" or exists(name) then
			local base = name ~= "" and name or "config"
			local i = 2
			name = base .. " " .. i
			while exists(name) do
				i = i + 1
				name = base .. " " .. i
			end
			name = string.sub(name, 1, MAX_NAME + 4)
		end
		local ok, err = writeConfig(name, {})
		if not ok then
			setStatus("could not create: " .. tostring(err), true)
			return
		end
		selected = name
		nameBox.Text = name
		refreshList()
		setStatus("created '" .. name .. "' (default settings)")
	end

	local function doRename()
		resetDelete()
		if not selected then
			setStatus("pick a config to rename", true)
			return
		end
		local new = sanitize(nameBox.Text)
		if new == "" then
			setStatus("type the new name", true)
			return
		end
		if new == selected then
			setStatus("that is already its name")
			return
		end
		if exists(new) then
			setStatus("'" .. new .. "' already exists", true)
			return
		end
		local data, err = readConfig(selected)
		if not data then
			setStatus("rename failed: " .. tostring(err), true)
			return
		end
		local ok, werr = writeConfig(new, data)
		if not ok then
			setStatus("rename failed: " .. tostring(werr), true)
			return
		end
		deleteConfig(selected)
		local old = selected
		selected = new
		refreshList()
		setStatus("renamed '" .. old .. "' to '" .. new .. "'")
	end

	local function doDelete()
		if not selected then
			setStatus("pick a config to delete", true)
			return
		end
		if deleteArmed ~= selected then
			deleteArmed = selected
			buttons.Delete.Text = "Sure?"
			local mine = selected
			task.delay(2, function()
				if deleteArmed == mine then
					resetDelete()
				end
			end)
			return
		end
		local name = selected
		resetDelete()
		deleteConfig(name)
		selected = nil
		nameBox.Text = ""
		refreshList()
		setStatus("deleted '" .. name .. "'")
	end

	makeButton("Save", PAD, btn1Y, btnW3, doSave)
	makeButton("Load", PAD + btnW3 + GAP, btn1Y, btnW3, doLoad)
	makeButton("New", PAD + (btnW3 + GAP) * 2, btn1Y, btnW3, doNew)
	makeButton("Rename", PAD, btn2Y, btnW2, doRename)
	makeButton("Delete", PAD + btnW2 + GAP, btn2Y, btnW2, doDelete)

	refreshList()
	if not hasFs then
		setStatus("no file access: configs last until you rejoin", true)
	end

	return {
		Unload = function() end,
	}
end

return M
