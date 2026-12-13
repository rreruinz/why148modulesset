-- main/players.lua  (repo: rreruinz/why148modulesset, path: main/players.lua)
-- ASCII only, conservative syntax (no += and no continue).
--
-- The PLAYERS panel: a player look-up. Built by hub_panels.lua into the Players panel (config.module), and also
-- loaded by tabs/visual/visual2.lua, which calls Module.Connect(api) to link the roles to the ESP colors.
--
--   [ search players ...                    ]
--   +--------------------------------------+
--   | Display (username)           client  |   <- you: always first, can not be picked
--   | Display (username)           neutral |   <- everyone else (A-Z). neutral / friend / enemy / target
--   | ...                                  |
--   +--------------------------------------+
--   | [picture]  user     name             |   <- shown when a player is picked (click again to un-pick)
--   |            display  Display          |
--   |            id       123456           |
--   |            age      1234 days        |
--   | health [=========----]    72 / 100   |
--   | [Spectate] [Teleport] [Fling]        |
--   | [Friend]   [Enemy]    [Target]       |
--   +--------------------------------------+
--
--   * Search filters the list by display name or username (you stay on top).
--   * Spectate: the camera follows that player (click again to stop). Teleport: moves you next to them.
--     Fling: for a moment you stick to them and spin very fast, then you are put back where you were.
--   * Friend / Enemy / Target set the player's ROLE (click the lit one again for neutral). The roles are handed to
--     visuals2.lua (getgenv().Y1_ESPCOLORS:SetPlayerRole), which colors that player in the ESP when its type is on.
--     Roles are kept here too, so they survive visuals2.lua being rebuilt, and they are saved in a hub config.
--
-- Shared state (both copies of this file - the panel and the one visual2.lua loads - use it):
--   getgenv().Y1_PLAYERS_STATE = { roles = { [UserId] = "Friendly" | "Enemy" | "Target" }, listeners, api }
--
-- Build signature (what the hub calls): Players.build(page, ctx) -> { Unload = fn }
-- ctx (from the hub): Make, Theme, NoDragTag, Hub, Width, Height

local Module = {}

local ROLES = { "Friendly", "Enemy", "Target" } -- the role names visuals2.lua knows
local ROLE_LABEL = { Friendly = "friend", Enemy = "enemy", Target = "target" } -- shown in the list
local ROLE_BUTTON = { Friendly = "Friend", Enemy = "Enemy", Target = "Target" } -- shown on the buttons
local ROLE_COLOR = {
	Friendly = Color3.fromRGB(90, 220, 120),
	Enemy = Color3.fromRGB(235, 90, 90),
	Target = Color3.fromRGB(235, 200, 70),
}
local FLING_SECONDS = 1.6

---------------------------------------------------------------------
-- shared state + the link to visuals2.lua
---------------------------------------------------------------------
local function genvTable()
	local ok, g = pcall(getgenv)
	if ok and type(g) == "table" then
		return g
	end
	return _G
end

local function shared()
	local g = genvTable()
	local s = g.Y1_PLAYERS_STATE
	if type(s) ~= "table" then
		s = { roles = {}, listeners = {}, api = nil }
		g.Y1_PLAYERS_STATE = s
	end
	return s, g
end

-- hands one player's role to visuals2.lua (role = nil clears it)
local function pushOne(userId, role)
	local _, g = shared()
	local api = g.Y1_ESPCOLORS
	if type(api) == "table" and type(api.SetPlayerRole) == "function" then
		pcall(api.SetPlayerRole, api, userId, role)
	end
end

-- visuals2.lua calls this with its api (and this file calls it itself when it finds a new api)
local function connect(api)
	local s = shared()
	if type(api) ~= "table" or s.api == api then
		return
	end
	s.api = api
	for id, role in pairs(s.roles) do
		pcall(api.SetPlayerRole, api, id, role)
	end
	if type(api.OnChange) == "function" then
		pcall(api.OnChange, api, function(kind)
			if kind == "players" then
				for i = 1, #s.listeners do
					pcall(s.listeners[i])
				end
			end
		end)
	end
end
Module.Connect = connect

---------------------------------------------------------------------
-- the panel
---------------------------------------------------------------------
function Module.build(page, ctx)
	local T, mk = ctx.Theme, ctx.Make
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local CollectionService = game:GetService("CollectionService")
	local LocalPlayer = Players.LocalPlayer
	local NO_DRAG = ctx.NoDragTag or "HubNoDrag"
	local state, genv = shared()
	local hub = ctx.Hub or genv.HUB_UI
	local W, H = ctx.Width, ctx.Height

	local WHITE = Color3.fromRGB(255, 255, 255)
	local PAD, SEARCH_H, ROW_H, DETAIL_H, BTN_H = 8, 22, 20, 150, 22
	local detailW = W - PAD * 2
	local listH = math.max(60, H - PAD - SEARCH_H - 6 - 8 - DETAIL_H - PAD)

	local running, conns = true, {}
	local selectedId = nil -- UserId of the picked player
	local spectating = nil -- UserId being spectated
	local flinging = false

	-- roles loaded from a hub config replace the current ones
	if hub and type(hub.GetPending) == "function" then
		local ok, pend = pcall(hub.GetPending, "players")
		if ok and type(pend) == "table" and type(pend.roles) == "table" then
			local old = {}
			for id in pairs(state.roles) do
				old[#old + 1] = id
			end
			for id in pairs(state.roles) do
				state.roles[id] = nil
			end
			for key, role in pairs(pend.roles) do
				local id = tonumber(key)
				if id and ROLE_LABEL[role] then
					state.roles[id] = role
				end
			end
			for _, id in ipairs(old) do
				if state.roles[id] == nil then
					pushOne(id, nil)
				end
			end
			for id, role in pairs(state.roles) do
				pushOne(id, role)
			end
		end
	end

	local function snapshot() -- what a hub config saves of this panel
		local out = {}
		for id, role in pairs(state.roles) do
			out[tostring(id)] = role
		end
		return { roles = out }
	end
	if hub and type(hub.Register) == "function" then
		pcall(hub.Register, "players", snapshot)
	end

	---------------------------------------------------------------------
	-- small helpers
	---------------------------------------------------------------------
	local function text(parent, str, pos, size, font, ts, color, align)
		return mk("TextLabel", {
			BackgroundTransparency = 1, BorderSizePixel = 0, Position = pos, Size = size, Font = font, Text = str,
			TextSize = ts, TextColor3 = color, TextXAlignment = align or Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, parent)
	end

	local function stroke(parent, color)
		return mk("UIStroke", { Color = color or T.INNER_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
	end

	local function selectedPlayer()
		return selectedId and Players:GetPlayerByUserId(selectedId) or nil
	end

	local function humanoidOf(plr)
		local c = plr and plr.Character
		return c and c:FindFirstChildOfClass("Humanoid") or nil
	end

	---------------------------------------------------------------------
	-- layout: search, list, details
	---------------------------------------------------------------------
	local root = mk("Frame", { Name = "PlayersPage", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromOffset(W, H) }, page)

	-- search box
	local searchBack = mk("Frame", {
		Name = "SearchBox", Position = UDim2.fromOffset(PAD, PAD), Size = UDim2.fromOffset(W - PAD * 2, SEARCH_H),
		BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0,
	}, root)
	stroke(searchBack, Color3.fromRGB(33, 33, 39))
	CollectionService:AddTag(searchBack, NO_DRAG)
	local search = mk("TextBox", {
		Text = "", PlaceholderText = "search players ...", PlaceholderColor3 = T.TEXT_IDLE, ClearTextOnFocus = false,
		BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0),
		Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Left,
	}, searchBack)
	search.Focused:Connect(function()
		search.TextColor3 = T.TEXT_ACTIVE
	end)
	search.FocusLost:Connect(function()
		search.TextColor3 = T.TEXT_HOVER
	end)

	-- the list
	local listFrame = mk("ScrollingFrame", {
		Name = "PlayerList", Position = UDim2.fromOffset(PAD, PAD + SEARCH_H + 6), Size = UDim2.fromOffset(W - PAD * 2, listH),
		BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = T.OUTLINE,
		CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.Never,
	}, root)
	stroke(listFrame)
	CollectionService:AddTag(listFrame, NO_DRAG)
	mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 0) }, listFrame)

	-- the details box (empty until a player is picked)
	local detail = mk("Frame", {
		Name = "PlayerDetails", Position = UDim2.fromOffset(PAD, H - PAD - DETAIL_H), Size = UDim2.fromOffset(detailW, DETAIL_H),
		BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0,
	}, root)
	stroke(detail)
	CollectionService:AddTag(detail, NO_DRAG)
	local placeholder = text(detail, "select a player", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), Enum.Font.Gotham, 12, T.TEXT_IDLE,
		Enum.TextXAlignment.Center)
	local info = mk("Frame", { Name = "Info", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Visible = false }, detail)

	-- picture
	local avatar = mk("ImageLabel", {
		Name = "Avatar", Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(56, 56), BackgroundColor3 = T.FACE_TOP,
		BorderSizePixel = 0, Image = "",
	}, info)
	stroke(avatar)

	-- the four lines next to it
	local keys = { "user", "display", "id", "age" }
	local vals = {}
	for i, key in ipairs(keys) do
		local y = 8 + (i - 1) * 14
		text(info, key, UDim2.fromOffset(74, y), UDim2.fromOffset(46, 14), Enum.Font.Gotham, 11, T.TEXT_IDLE)
		vals[key] = text(info, "", UDim2.fromOffset(120, y), UDim2.fromOffset(detailW - 120 - 8, 14), Enum.Font.Gotham, 11, T.TEXT_HOVER)
	end

	-- health bar
	text(info, "health", UDim2.fromOffset(8, 72), UDim2.fromOffset(40, 14), Enum.Font.Gotham, 11, T.TEXT_IDLE)
	local track = mk("Frame", {
		Position = UDim2.fromOffset(52, 75), Size = UDim2.fromOffset(detailW - 52 - 8 - 62, 8), BackgroundColor3 = T.FACE_TOP, BorderSizePixel = 0,
	}, info)
	stroke(track, T.OUTLINE)
	local fill = mk("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = ROLE_COLOR.Friendly, BorderSizePixel = 0 }, track)
	local healthLbl = text(info, "", UDim2.fromOffset(detailW - 8 - 58, 72), UDim2.fromOffset(58, 14), Enum.Font.Gotham, 11, T.TEXT_HOVER,
		Enum.TextXAlignment.Right)

	-- buttons: face with the hub's gradient, the text on its own button (a gradient would tint the text)
	local function makeButton(label, x, y, w, onClick)
		local b = { active = false, hover = false, label = label }
		b.face = mk("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, BTN_H), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, info)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.FACE_TOP, T.FACE_BOTTOM) }, b.face)
		b.line = stroke(b.face, T.INNER_LINE)
		b.btn = mk("TextButton", {
			Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, BTN_H), BackgroundTransparency = 1, BorderSizePixel = 0,
			AutoButtonColor = false, Selectable = false, Text = label, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.TEXT_IDLE, ZIndex = 2,
		}, info)
		function b.paint()
			b.btn.Text = b.label
			b.btn.TextColor3 = b.active and T.TEXT_ACTIVE or (b.hover and T.TEXT_HOVER or T.TEXT_IDLE)
			b.btn.Font = b.active and Enum.Font.GothamBold or Enum.Font.Gotham
			b.line.Color = b.active and T.OUTLINE or (b.hover and Color3.fromRGB(75, 75, 85) or T.INNER_LINE)
		end
		b.btn.MouseEnter:Connect(function()
			b.hover = true
			b.paint()
		end)
		b.btn.MouseLeave:Connect(function()
			b.hover = false
			b.paint()
		end)
		b.btn.Activated:Connect(onClick)
		b.paint()
		return b
	end

	local bw = math.floor((detailW - 16 - 12) / 3)
	local function bx(i)
		return 8 + (i - 1) * (bw + 6)
	end

	local refreshAll, updateDetail, paintButtons -- (defined below, used by the actions)

	---------------------------------------------------------------------
	-- actions
	---------------------------------------------------------------------
	local function stopSpectate()
		spectating = nil
		local cam = workspace.CurrentCamera
		local mine = humanoidOf(LocalPlayer)
		if cam and mine then
			cam.CameraSubject = mine
		end
		if paintButtons then
			paintButtons()
		end
	end

	local function startSpectate(plr)
		spectating = plr.UserId
		local cam = workspace.CurrentCamera
		local hum = humanoidOf(plr)
		if cam and hum then
			cam.CameraSubject = hum
		end
		paintButtons()
	end

	local function teleportTo(plr)
		local mine = LocalPlayer.Character
		local theirs = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if mine and theirs then
			mine:PivotTo(theirs.CFrame * CFrame.new(0, 0, 4)) -- just behind them
		end
	end

	-- sticks to the player for a moment, spinning very fast, then goes back to where you were
	local function fling(plr)
		if flinging then
			return
		end
		local char = LocalPlayer.Character
		local myRoot = char and char:FindFirstChild("HumanoidRootPart")
		local myHum = char and char:FindFirstChildOfClass("Humanoid")
		if not myRoot or not myHum then
			return
		end
		flinging = true
		paintButtons()
		local home = myRoot.CFrame
		local started = os.clock()
		local link
		link = RunService.Heartbeat:Connect(function()
			local theirs = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
			local over = not running or not theirs or not myRoot.Parent or myHum.Health <= 0 or os.clock() - started > FLING_SECONDS
			if over then
				link:Disconnect()
				if myRoot.Parent then
					myRoot.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
					myRoot.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
					myRoot.CFrame = home
				end
				flinging = false
				if running then
					paintButtons()
				end
				return
			end
			myRoot.CFrame = theirs.CFrame
			myRoot.AssemblyAngularVelocity = Vector3.new(0, 60000, 0)
			myRoot.AssemblyLinearVelocity = Vector3.new(60000, 60000, 60000)
		end)
	end

	local function toggleRole(role)
		local plr = selectedPlayer()
		if not plr then
			return
		end
		local id = plr.UserId
		if state.roles[id] == role then
			state.roles[id] = nil
		else
			state.roles[id] = role
		end
		pushOne(id, state.roles[id])
		refreshAll()
	end

	local btnSpectate = makeButton("Spectate", bx(1), 94, bw, function()
		local plr = selectedPlayer()
		if not plr then
			return
		end
		if spectating == plr.UserId then
			stopSpectate()
		else
			startSpectate(plr)
		end
	end)
	local btnTeleport = makeButton("Teleport", bx(2), 94, bw, function()
		local plr = selectedPlayer()
		if plr then
			teleportTo(plr)
		end
	end)
	local btnFling = makeButton("Fling", bx(3), 94, bw, function()
		local plr = selectedPlayer()
		if plr then
			fling(plr)
		end
	end)
	local roleButtons = {}
	for i, role in ipairs(ROLES) do
		roleButtons[role] = makeButton(ROLE_BUTTON[role], bx(i), 122, bw, function()
			toggleRole(role)
		end)
	end

	function paintButtons()
		local plr = selectedPlayer()
		btnSpectate.active = plr ~= nil and spectating == plr.UserId
		btnSpectate.label = btnSpectate.active and "Stop" or "Spectate"
		btnSpectate.paint()
		btnFling.active = flinging
		btnFling.paint()
		btnTeleport.paint()
		local current = plr and state.roles[plr.UserId] or nil
		for _, role in ipairs(ROLES) do
			roleButtons[role].active = current == role
			roleButtons[role].paint()
		end
	end

	---------------------------------------------------------------------
	-- details
	---------------------------------------------------------------------
	local function ageText(days)
		return tostring(days) .. " days"
	end

	local function updateHealth()
		local plr = selectedPlayer()
		if not plr then
			return
		end
		local hum = humanoidOf(plr)
		if hum then
			local max = hum.MaxHealth > 0 and hum.MaxHealth or 100
			local pct = math.clamp(hum.Health / max, 0, 1)
			fill.Size = UDim2.new(pct, 0, 1, 0)
			fill.BackgroundColor3 = ROLE_COLOR.Enemy:Lerp(ROLE_COLOR.Friendly, pct)
			healthLbl.Text = string.format("%d / %d", math.floor(hum.Health + 0.5), math.floor(max + 0.5))
		else
			fill.Size = UDim2.new(0, 0, 1, 0)
			healthLbl.Text = "-"
		end
	end

	function updateDetail()
		local plr = selectedPlayer()
		if not plr then
			placeholder.Visible = true
			info.Visible = false
			paintButtons()
			return
		end
		placeholder.Visible = false
		info.Visible = true
		avatar.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", plr.UserId)
		vals.user.Text = plr.Name
		vals.display.Text = plr.DisplayName
		vals.id.Text = tostring(plr.UserId)
		vals.age.Text = ageText(plr.AccountAge)
		updateHealth()
		paintButtons()
	end

	---------------------------------------------------------------------
	-- the list
	---------------------------------------------------------------------
	local function addRow(plr, order, isClient)
		local picked = (not isClient) and selectedId == plr.UserId
		local role = (not isClient) and state.roles[plr.UserId] or nil

		local row = mk("TextButton", {
			Name = "Row" .. plr.UserId, LayoutOrder = order, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundColor3 = WHITE,
			BackgroundTransparency = picked and 0.88 or 1, BorderSizePixel = 0, AutoButtonColor = false, Selectable = false, Text = "",
		}, listFrame)
		local baseColor = picked and T.TEXT_ACTIVE or (isClient and T.TEXT_HOVER or T.TEXT_IDLE)
		local nameLbl = text(row, plr.DisplayName .. " (" .. plr.Name .. ")", UDim2.fromOffset(6, 0), UDim2.new(1, -68, 1, 0),
			Enum.Font.Gotham, 12, baseColor)

		local roleText, roleColor = "neutral", T.TEXT_IDLE
		if isClient then
			roleText = "client"
		elseif role then
			roleText, roleColor = ROLE_LABEL[role], ROLE_COLOR[role]
		end
		text(row, roleText, UDim2.new(1, -62, 0, 0), UDim2.new(0, 56, 1, 0), Enum.Font.Gotham, 11, roleColor, Enum.TextXAlignment.Right)

		if isClient then
			return -- you: shown first, but can not be picked
		end
		row.MouseEnter:Connect(function()
			if not picked then
				row.BackgroundTransparency = 0.94
				nameLbl.TextColor3 = T.TEXT_HOVER
			end
		end)
		row.MouseLeave:Connect(function()
			if not picked then
				row.BackgroundTransparency = 1
				nameLbl.TextColor3 = T.TEXT_IDLE
			end
		end)
		row.Activated:Connect(function()
			if selectedId == plr.UserId then
				selectedId = nil
			else
				selectedId = plr.UserId
			end
			refreshAll()
		end)
	end

	local function buildRows()
		for _, c in ipairs(listFrame:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local q = string.lower(search.Text or "")
		local others = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer then
				if q == "" or string.find(string.lower(plr.DisplayName), q, 1, true) or string.find(string.lower(plr.Name), q, 1, true) then
					others[#others + 1] = plr
				end
			end
		end
		table.sort(others, function(a, b)
			return string.lower(a.DisplayName) < string.lower(b.DisplayName)
		end)

		addRow(LocalPlayer, 1, true)
		for i, plr in ipairs(others) do
			addRow(plr, i + 1, false)
		end
		if #others == 0 and q ~= "" then
			local none = text(listFrame, "no players found", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, ROW_H), Enum.Font.Gotham, 12, T.TEXT_IDLE,
				Enum.TextXAlignment.Center)
			none.Name = "NoPlayers"
			none.LayoutOrder = 2
		end
	end

	function refreshAll()
		if not running then
			return
		end
		buildRows()
		updateDetail()
	end

	---------------------------------------------------------------------
	-- events
	---------------------------------------------------------------------
	conns[#conns + 1] = search:GetPropertyChangedSignal("Text"):Connect(buildRows)
	conns[#conns + 1] = Players.PlayerAdded:Connect(function()
		task.defer(refreshAll)
	end)
	conns[#conns + 1] = Players.PlayerRemoving:Connect(function(plr)
		if spectating == plr.UserId then
			stopSpectate()
		end
		if selectedId == plr.UserId then
			selectedId = nil
		end
		task.defer(refreshAll)
	end)

	-- roles changed somewhere else (visuals2.lua): repaint
	local function onRolesChanged()
		if running then
			refreshAll()
		end
	end
	state.listeners[#state.listeners + 1] = onRolesChanged

	local sinceApi, sinceHealth = 0, 0
	conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
		if not running then
			return
		end

		-- keeps the link to visuals2.lua (it may be built after this panel, or rebuilt later)
		sinceApi = sinceApi + dt
		if sinceApi >= 0.5 then
			sinceApi = 0
			local api = genv.Y1_ESPCOLORS
			if type(api) == "table" and api ~= state.api then
				connect(api)
			end
		end

		-- the camera follows the spectated player (also after they respawn)
		if spectating then
			local plr = Players:GetPlayerByUserId(spectating)
			if not plr then
				stopSpectate()
			else
				local hum = humanoidOf(plr)
				local cam = workspace.CurrentCamera
				if hum and cam and cam.CameraSubject ~= hum then
					cam.CameraSubject = hum
				end
			end
		end

		-- the health bar follows the picked player
		sinceHealth = sinceHealth + dt
		if sinceHealth >= 0.1 then
			sinceHealth = 0
			updateHealth()
		end
	end)

	refreshAll()

	local function unload()
		if not running then
			return
		end
		running = false
		if spectating then
			stopSpectate()
		end
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		for i = #state.listeners, 1, -1 do
			if state.listeners[i] == onRolesChanged then
				table.remove(state.listeners, i)
			end
		end
		if hub and type(hub.Unregister) == "function" then
			pcall(hub.Unregister, "players", snapshot)
		end
		if root.Parent then
			root:Destroy()
		end
	end

	return { Unload = unload }
end

return Module
