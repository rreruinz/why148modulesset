-- tabs/visual/visual2.lua  (repo: rreruinz/why148modulesset, built by tabs/visual/visual.lua into the RIGHT box)
-- ASCII only, conservative syntax (no += and no continue).
--
-- Same page look as visual1.lua / trigger.lua (square gradient buttons, color boxes, pop-outs, drop-downs).
--
--   visuals
--     Font ........................ [plex v]     the font of the ESP text (UI / System / Plex / Monospace)
--   ----------------------------------------------
--   esp colors                       (every button starts OFF)
--     [#] Target     [set in players]   [color]   click the color box (or right-click the row): color picker
--     [#] Friendly   [set in players]   [color]
--     [#] Enemy      [set in players]   [color]
--   ----------------------------------------------
--   team colors                      (found by itself: every team of the game, kept up to date)
--     [#] <team name>                   [color]   default OFF, default color = the team's own color
--
-- WHAT THEY DO: a type that is switched ON colors every player of that type with its color. Who is a Target /
-- Friendly / Enemy is set in the player list (main/players.lua); here are just the options. A player has one
-- role. If nobody has the role yet the button simply has nothing to color. Priority: Target > Friendly > Enemy >
-- team color.
--
-- CONFIG SAVE / LOAD (main/configsave.lua): the font, the three type buttons + colors and every team's button +
-- color are saved under the id "esp colors" and restored when a config is loaded (same way aim.lua does it).
-- Which player has which role is saved by main/players.lua.
--
-- CONNECTION to visual1.lua (the ESP) and main/players.lua (the player list): everything is shared through
--   getgenv().Y1_ESPCOLORS     (the api below)
--     :FontId() / :GetFont() / :SetFont(name)      Drawing font number (0 UI, 1 System, 2 Plex, 3 Monospace) / name
--     :ColorFor(plr)                                -> Color3, "Target" | "Friendly" | "Enemy" | "Team"   (nil when none applies)
--     :SetPlayerRole(plrOrUserId, role)             role = "Target" | "Friendly" | "Enemy" | nil (clears it)  <- players.lua calls this
--     :GetPlayerRole(plrOrUserId)                   -> role or nil
--     :PlayersWithRole(role)                        -> list of UserIds
--     :IsRoleEnabled(role) / :SetRoleEnabled(role, on) / :GetRoleColor(role) / :SetRoleColor(role, color)
--     :TeamNames()                                  -> names of the teams found, sorted
--     :IsTeamEnabled(name) / :SetTeamEnabled(name, on) / :GetTeamColor(name) / :SetTeamColor(name, color)
--     :OnChange(fn)                                 fn(kind) when something changed: "font", "role", "team", "teams", "players"
--   After building, this file also tries to load "main/players.lua" and, when that module has a Connect(api)
--   function, calls it. (main/players.lua may also just read getgenv().Y1_ESPCOLORS.)
--
-- Build signature (what visual.lua calls): Visual2.build(page, ctx) -> { Api = colors, Unload = fn }
-- ctx: Make, Theme, NoDragTag, Load (and Hub / Parent.Hub for the config save)

local FONTS = { "UI", "System", "Plex", "Monospace" }
local FONT_ID = { UI = 0, System = 1, Plex = 2, Monospace = 3 } -- the Drawing library's Font numbers
local ROLES = { "Target", "Friendly", "Enemy" }
local ROLE_COLOR = {
	Target = Color3.fromRGB(255, 215, 0),
	Friendly = Color3.fromRGB(80, 255, 120),
	Enemy = Color3.fromRGB(255, 80, 80),
}

---------------------------------------------------------------------
-- THE SETTINGS (no gui in here): what visual1.lua and main/players.lua talk to
---------------------------------------------------------------------
local function createColors()
	local Players = game:GetService("Players")
	local TeamsService = game:GetService("Teams")

	local S = { Font = "Plex", Roles = {}, Teams = {} }
	for _, role in ipairs(ROLES) do
		S.Roles[role] = { Enabled = false, Color = ROLE_COLOR[role] }
	end
	local assigned = {} -- [UserId] = role
	local detected = {} -- sorted names of the teams that exist right now
	local listeners, links, alive = {}, {}, true

	local function changed(kind)
		for i = 1, #listeners do
			pcall(listeners[i], kind)
		end
	end

	local function userId(p)
		if type(p) == "number" then
			return p
		end
		if typeof(p) == "Instance" and p:IsA("Player") then
			return p.UserId
		end
		return nil
	end

	local api = { Settings = S }

	-- font
	function api:GetFont()
		return S.Font
	end
	function api:FontId()
		return FONT_ID[S.Font] or 2
	end
	function api:SetFont(name)
		if FONT_ID[name] == nil then
			return false
		end
		S.Font = name
		changed("font")
		return true
	end

	-- the three types
	function api:IsRoleEnabled(role)
		return S.Roles[role] ~= nil and S.Roles[role].Enabled
	end
	function api:SetRoleEnabled(role, on)
		if S.Roles[role] == nil then
			return false
		end
		S.Roles[role].Enabled = on and true or false
		changed("role")
		return true
	end
	function api:GetRoleColor(role)
		return S.Roles[role] and S.Roles[role].Color or nil
	end
	function api:SetRoleColor(role, color)
		if S.Roles[role] == nil or typeof(color) ~= "Color3" then
			return false
		end
		S.Roles[role].Color = color
		changed("role")
		return true
	end

	-- who has which role (set by the player list)
	function api:SetPlayerRole(p, role)
		local id = userId(p)
		if id == nil or (role ~= nil and S.Roles[role] == nil) then
			return false
		end
		assigned[id] = role
		changed("players")
		return true
	end
	function api:GetPlayerRole(p)
		local id = userId(p)
		return id and assigned[id] or nil
	end
	function api:PlayersWithRole(role)
		local out = {}
		for id, r in pairs(assigned) do
			if r == role then
				out[#out + 1] = id
			end
		end
		return out
	end

	-- teams (found by themselves; a team keeps its settings even while it is gone)
	function api:TeamNames()
		local out = {}
		for i = 1, #detected do
			out[i] = detected[i]
		end
		return out
	end
	function api:IsTeamEnabled(name)
		return S.Teams[name] ~= nil and S.Teams[name].Enabled
	end
	function api:SetTeamEnabled(name, on)
		if S.Teams[name] == nil then
			return false
		end
		S.Teams[name].Enabled = on and true or false
		changed("team")
		return true
	end
	function api:GetTeamColor(name)
		return S.Teams[name] and S.Teams[name].Color or Color3.fromRGB(255, 255, 255)
	end
	function api:SetTeamColor(name, color)
		if S.Teams[name] == nil or typeof(color) ~= "Color3" then
			return false
		end
		S.Teams[name].Color = color
		changed("team")
		return true
	end

	-- the color to draw a player in: Target > Friendly > Enemy > team (only the ones that are switched on)
	function api:ColorFor(plr)
		local role = plr and assigned[plr.UserId]
		if role and S.Roles[role] and S.Roles[role].Enabled then
			return S.Roles[role].Color, role
		end
		local team = plr and plr.Team
		if team then
			local ts = S.Teams[team.Name]
			if ts and ts.Enabled then
				return ts.Color, "Team"
			end
		end
		return nil
	end

	function api:OnChange(fn)
		if type(fn) == "function" then
			listeners[#listeners + 1] = fn
		end
	end

	-- look for the teams of the game; new ones start OFF with the team's own color
	local function scanTeams()
		if not alive then
			return
		end
		local names, seen = {}, {}
		for _, team in ipairs(TeamsService:GetChildren()) do
			if team:IsA("Team") then
				if S.Teams[team.Name] == nil then
					S.Teams[team.Name] = { Enabled = false, Color = team.TeamColor.Color }
				end
				if not seen[team.Name] then
					seen[team.Name] = true
					names[#names + 1] = team.Name
				end
			end
		end
		table.sort(names)
		local same = #names == #detected
		if same then
			for i = 1, #names do
				if names[i] ~= detected[i] then
					same = false
				end
			end
		end
		detected = names
		if not same then
			changed("teams")
		end
	end

	local function watchTeam(team)
		if team:IsA("Team") then
			links[#links + 1] = team:GetPropertyChangedSignal("Name"):Connect(scanTeams)
		end
	end
	for _, team in ipairs(TeamsService:GetChildren()) do
		watchTeam(team)
	end
	links[#links + 1] = TeamsService.ChildAdded:Connect(function(team)
		watchTeam(team)
		task.defer(scanTeams)
	end)
	links[#links + 1] = TeamsService.ChildRemoved:Connect(function()
		task.defer(scanTeams)
	end)
	scanTeams()

	function api:Destroy()
		alive = false
		for i = 1, #links do
			pcall(function()
				links[i]:Disconnect()
			end)
		end
		links, listeners = {}, {}
	end

	return api
end

---------------------------------------------------------------------
-- THE PAGE
---------------------------------------------------------------------
local Visual2 = {}

function Visual2.build(container, ctx)
	local T, mk = ctx.Theme, ctx.Make
	local TweenService = game:GetService("TweenService")
	local UIS = game:GetService("UserInputService")
	local RunService = game:GetService("RunService")
	local GuiService = game:GetService("GuiService")
	local CollectionService = game:GetService("CollectionService")
	local TextService = game:GetService("TextService")

	local ROW_H, PANEL_W = 20, 170
	local WHITE = Color3.fromRGB(255, 255, 255)
	local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local RESIZE = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local OPEN = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local CLOSE = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	local running, conns = true, {}
	local dragSlider = nil   -- set while the color picker is being dragged
	local panel, drop = nil, nil   -- the open pop-out and the open drop-down list: { outer, inner, anchor, w, id }

	-- a second copy from an older run is stopped first
	local okEnv, env = pcall(getgenv)
	if not okEnv or type(env) ~= "table" then
		env = nil
	end
	if env and env.Y1_ESPCOLORS and type(env.Y1_ESPCOLORS.Destroy) == "function" then
		pcall(function()
			env.Y1_ESPCOLORS:Destroy()
		end)
	end
	local api = createColors()
	if env then
		env.Y1_ESPCOLORS = api
	end

	-- config save / load (main/configsave.lua): restore the saved settings, and let the hub read the current ones.
	-- Saved: the font, the three types (button + color) and every team (button + color).
	local hubRef = ctx.Hub or (ctx.Parent and ctx.Parent.Hub) or (env and env.HUB_UI)
	local CFG_ID = "esp colors"
	local function cfgGet()
		local S = api.Settings
		local roles, teams = {}, {}
		for _, role in ipairs(ROLES) do
			roles[role] = { Enabled = S.Roles[role].Enabled, Color = S.Roles[role].Color }
		end
		for name, t in pairs(S.Teams) do
			teams[name] = { Enabled = t.Enabled, Color = t.Color }
		end
		return { Font = S.Font, Roles = roles, Teams = teams }
	end
	if hubRef and type(hubRef.GetPending) == "function" and type(hubRef.Register) == "function" then
		local init = hubRef.GetPending(CFG_ID)
		if type(init) == "table" then
			if type(init.Font) == "string" then
				api:SetFont(init.Font)
			end
			if type(init.Roles) == "table" then
				for _, role in ipairs(ROLES) do
					local r = init.Roles[role]
					if type(r) == "table" then
						if typeof(r.Color) == "Color3" then
							api:SetRoleColor(role, r.Color)
						end
						if r.Enabled ~= nil then
							api:SetRoleEnabled(role, r.Enabled == true)
						end
					end
				end
			end
			if type(init.Teams) == "table" then
				-- a saved team that is not in this game right now keeps its settings (it shows up when the team does)
				local S = api.Settings
				for name, t in pairs(init.Teams) do
					if type(name) == "string" and type(t) == "table" then
						local cur = S.Teams[name]
						if cur == nil then
							cur = { Enabled = false, Color = Color3.fromRGB(255, 255, 255) }
							S.Teams[name] = cur
						end
						if typeof(t.Color) == "Color3" then
							cur.Color = t.Color
						end
						if t.Enabled ~= nil then
							cur.Enabled = t.Enabled == true
						end
					end
				end
			end
		end
		hubRef.Register(CFG_ID, cfgGet)
	else
		hubRef = nil
	end

	local function tw(obj, info, props)
		TweenService:Create(obj, info, props):Play()
	end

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

	-- the same point as AbsolutePosition uses (the Hub's ScreenGui does not ignore the top bar)
	local function pressPoint(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			return Vector2.new(input.Position.X, input.Position.Y)
		end
		return UIS:GetMouseLocation() - GuiService:GetGuiInset()
	end

	local function inRect(obj, p)
		local a, s = obj.AbsolutePosition, obj.AbsoluteSize
		return p.X >= a.X and p.X <= a.X + s.X and p.Y >= a.Y and p.Y <= a.Y + s.Y
	end

	local function nameWidth(str)
		local ok, size = pcall(function()
			return TextService:GetTextSize(str, 12, Enum.Font.Gotham, Vector2.new(1000, 100))
		end)
		return math.ceil(ok and size.X or (#str * 7))
	end

	local list = mk("ScrollingFrame", {
		Name = "EspColorsList", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		ScrollBarThickness = 3, ScrollBarImageColor3 = T.OUTLINE, CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
	}, container)
	CollectionService:AddTag(list, ctx.NoDragTag)
	mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, list)
	mk("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 2) }, list)

	local screenGui = container:FindFirstAncestorOfClass("ScreenGui") or container

	-- false when the object or a parent up to the gui is hidden (page switched away)
	local function isShown(o)
		while o and o ~= screenGui do
			if o:IsA("GuiObject") and not o.Visible then
				return false
			end
			o = o.Parent
		end
		return o ~= nil
	end

	---------------------------------------------------------------------
	-- FLOATS: the pop-out of a row and the pop-out of a drop-down are the same kind of thing: a box that fades
	-- in just under its anchor (right edges level), follows it every frame, and smoothly resizes to fit its
	-- content. A drop-down opens its OWN float, so the row's pop-out never changes size.
	---------------------------------------------------------------------
	local function newFloat(anchor, w, z, pad, gap)
		-- a transparent full-screen button right under the float: while the float is open nothing behind it
		-- can be hovered, clicked, dragged or highlighted. It is removed the moment the float closes.
		local blocker = mk("TextButton", {
			Name = "Blocker", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1), ZIndex = z - 5, Active = true,
		}, screenGui)
		CollectionService:AddTag(blocker, ctx.NoDragTag)
		local outer = mk("CanvasGroup", {
			Name = "Float", BackgroundColor3 = T.PANEL_BG, BorderSizePixel = 0, ClipsDescendants = true,
			Size = UDim2.fromOffset(w, 0), GroupTransparency = 1, ZIndex = z, Active = true,
		}, screenGui)
		CollectionService:AddTag(outer, ctx.NoDragTag)
		stroke(outer)
		local inner = mk("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, outer)
		mk("UIPadding", {
			PaddingLeft = UDim.new(0, pad), PaddingRight = UDim.new(0, pad), PaddingTop = UDim.new(0, pad), PaddingBottom = UDim.new(0, pad),
		}, inner)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, gap) }, inner)
		return { outer = outer, inner = inner, anchor = anchor, w = w, blocker = blocker }
	end

	local function placeFloat(f)
		local a, sz, vp = f.anchor.AbsolutePosition, f.anchor.AbsoluteSize, screenGui.AbsoluteSize
		local x = math.clamp(a.X + sz.X - f.w, 4, math.max(4, vp.X - f.w - 4))
		f.outer.Position = UDim2.fromOffset(math.floor(x), math.floor(a.Y + sz.Y + 4))
	end

	local function showFloat(f)
		placeFloat(f)
		tw(f.outer, OPEN, { GroupTransparency = 0 })
	end

	local function killFloat(f)
		pcall(function()
			f.blocker:Destroy()
		end)
		tw(f.outer, CLOSE, { Size = UDim2.fromOffset(f.w, 0), GroupTransparency = 1 })
		task.delay(CLOSE.Time + 0.03, function()
			pcall(function()
				f.outer:Destroy()
			end)
		end)
	end

	local function closeDrop()
		if drop then
			local f = drop
			drop = nil
			if f.onClose then
				f.onClose()
			end
			killFloat(f)
		end
	end

	local function closePanel()
		closeDrop()
		if panel then
			local f = panel
			panel = nil
			killFloat(f)
		end
	end

	-- keeps one open float glued to its anchor and sized to its content; false when it has to close
	local function stepFloat(f)
		if not f.anchor.Parent or not isShown(f.anchor) then
			return false
		end
		placeFloat(f)
		local want = f.inner.AbsoluteSize.Y
		if math.abs(f.outer.Size.Y.Offset - want) > 0.5 then
			tw(f.outer, RESIZE, { Size = UDim2.fromOffset(f.w, want) })
		end
		return true
	end

	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		if drop and not stepFloat(drop) then
			closeDrop()
		end
		if panel and not stepFloat(panel) then
			closePanel()
		end
	end)

	-- a click outside the drop-down closes only it; a click outside everything closes both. Escape: drop-down first.
	conns[#conns + 1] = UIS.InputBegan:Connect(function(input)
		if not running or not (panel or drop) then
			return
		end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.MouseButton2 or t == Enum.UserInputType.Touch then
			local p = pressPoint(input)
			local inDrop = drop ~= nil and inRect(drop.outer, p)
			local inPanel = panel ~= nil and inRect(panel.outer, p)
			if drop and not inDrop then
				closeDrop()
			end
			if panel and not inPanel and not inDrop then
				closePanel()
			end
		elseif t == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape then
			if drop then
				closeDrop()
			else
				closePanel()
			end
		end
	end)

	conns[#conns + 1] = UIS.InputChanged:Connect(function(input)
		if dragSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local pt = pressPoint(input)
			dragSlider(pt.X, pt.Y)
		end
	end)
	conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragSlider = nil
		end
	end)

	---------------------------------------------------------------------
	-- small controls
	---------------------------------------------------------------------
	-- the little gradient square: lit = on. onChange(on) is called when it is clicked.
	local function makeSquare(parent, props, startOn, onChange)
		props.AutoButtonColor, props.Text, props.Size = false, "", UDim2.fromOffset(12, 12)
		props.BackgroundColor3, props.BorderSizePixel = T.FACE_BOTTOM, 0
		local box = mk("TextButton", props, parent)
		local line = stroke(box)
		local fill = mk("Frame", {
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0,
			ZIndex = (props.ZIndex or 1) + 1,
		}, box)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.TEXT_ACTIVE, T.TEXT_IDLE) }, fill)
		local on = startOn
		local function paint(instant)
			local f, l = on and 0 or 1, on and T.OUTLINE or T.INNER_LINE
			if instant then
				fill.BackgroundTransparency, line.Color = f, l
			else
				tw(fill, FAST, { BackgroundTransparency = f })
				tw(line, FAST, { Color = l })
			end
		end
		paint(true)
		box.MouseEnter:Connect(function()
			if not on then
				tw(line, FAST, { Color = T.OUTLINE })
			end
		end)
		box.MouseLeave:Connect(function()
			paint(false)
		end)
		box.Activated:Connect(function()
			on = not on
			paint(false)
			onChange(on)
		end)
		return box
	end

	-- a small filled triangle (the drop-down caret), built from 1px rows. Returns paint(up, color).
	local function makeCaret(parent)
		local holder = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(8, 6),
			BackgroundTransparency = 1, BorderSizePixel = 0,
		}, parent)
		local bits = {}
		for i = 0, 2 do
			bits[#bits + 1] = mk("Frame", {
				Position = UDim2.fromOffset(i, i), Size = UDim2.fromOffset(7 - i * 2, 1), BackgroundColor3 = T.TEXT_IDLE, BorderSizePixel = 0,
			}, holder)
		end
		return function(up, color)
			holder.Rotation = up and 180 or 0
			for i = 1, #bits do
				bits[i].BackgroundColor3 = color
			end
		end
	end

	-- a box showing the current choice, with a caret. Clicking it opens the choices in their OWN pop-out right
	-- under the box (same width, fade + grow animation). options = list of names, get() / set(name).
	local function makeDropdownBox(row, options, get, set, width)
		local box = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(width or 100, 20),
			BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0, ZIndex = 3,
		}, row)
		stroke(box, Color3.fromRGB(33, 33, 39)) -- faint outline
		local valLbl = text(box, string.lower(tostring(get())), UDim2.fromOffset(8, 0), UDim2.new(1, -20, 1, 0), Enum.Font.Gotham, 12, T.TEXT_HOVER)
		valLbl.ZIndex = 4
		local setCaret = makeCaret(box)
		setCaret(false, T.TEXT_IDLE)
		local click = mk("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, box)

		click.Activated:Connect(function()
			if drop and drop.anchor == box then
				closeDrop()
				return
			end
			closeDrop()
			local f = newFloat(box, box.AbsoluteSize.X, 90, 3, 0)
			f.onClose = function()
				setCaret(false, T.TEXT_IDLE)
			end
			drop = f
			setCaret(true, T.TEXT_HOVER)
			for i, opt in ipairs(options) do
				local chosen = get() == opt
				local b = mk("TextButton", {
					LayoutOrder = i, Text = string.lower(opt), AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 20),
					BackgroundColor3 = WHITE, BackgroundTransparency = chosen and 0.85 or 1, BorderSizePixel = 0,
					Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = chosen and T.TEXT_ACTIVE or T.TEXT_IDLE,
					TextXAlignment = Enum.TextXAlignment.Left,
				}, f.inner)
				mk("UIPadding", { PaddingLeft = UDim.new(0, 5) }, b)
				b.MouseEnter:Connect(function()
					tw(b, FAST, { BackgroundTransparency = 0.85 })
					if not chosen then
						b.TextColor3 = T.TEXT_HOVER
					end
				end)
				b.MouseLeave:Connect(function()
					tw(b, FAST, { BackgroundTransparency = chosen and 0.85 or 1 })
					if not chosen then
						b.TextColor3 = T.TEXT_IDLE
					end
				end)
				b.Activated:Connect(function()
					set(opt)
					valLbl.Text = string.lower(opt)
					closeDrop()
				end)
			end
			showFloat(f)
		end)
		return box
	end

	local function hexOf(c)
		return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
	end

	-- "#RRGGBB", "RRGGBB" or "#RGB" -> Color3, nil when it is not a color
	local function parseHex(str)
		local h = string.match(str, "^%s*#?(%x+)%s*$")
		if not h then
			return nil
		end
		if #h == 3 then
			h = string.sub(h, 1, 1) .. string.sub(h, 1, 1) .. string.sub(h, 2, 2) .. string.sub(h, 2, 2)
				.. string.sub(h, 3, 3) .. string.sub(h, 3, 3)
		end
		if #h ~= 6 then
			return nil
		end
		return Color3.fromRGB(tonumber(string.sub(h, 1, 2), 16), tonumber(string.sub(h, 3, 4), 16), tonumber(string.sub(h, 5, 6), 16))
	end

	-- A color picker: a saturation / brightness square with a hue bar down its right side and a hex box under
	-- it. Drag in the square / on the bar, or type a hex. getColor() / setColor(color3).
	local function addColorPicker(parent, order, getColor, setColor)
		local SQ_H, BAR_W = 96, 14
		local h, s, v = getColor():ToHSV()

		local holder = mk("Frame", {
			LayoutOrder = order, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		}, parent)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, holder)

		local area = mk("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, SQ_H), BackgroundTransparency = 1 }, holder)

		-- saturation (left to right) and brightness (top to bottom) of the current hue
		local sv = mk("Frame", { Size = UDim2.new(1, -(BAR_W + 6), 1, 0), BackgroundColor3 = Color3.fromHSV(h, 1, 1), BorderSizePixel = 0 }, area)
		stroke(sv, T.OUTLINE)
		local white = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, sv)
		mk("UIGradient", { Transparency = NumberSequence.new(0, 1) }, white)
		local black = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0 }, sv)
		mk("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }, black)
		local svMark = mk("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(8, 8), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3,
		}, sv)
		mk("UICorner", { CornerRadius = UDim.new(1, 0) }, svMark)
		mk("UIStroke", { Color = WHITE, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, svMark)
		local svHit = mk("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, sv)

		-- the hue bar
		local hue = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, BAR_W, 1, 0),
			BackgroundColor3 = WHITE, BorderSizePixel = 0,
		}, area)
		stroke(hue, T.OUTLINE)
		local stops = {}
		for i = 0, 6 do
			stops[#stops + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i == 6 and 0 or i / 6, 1, 1))
		end
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(stops) }, hue)
		local hueMark = mk("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(1, 4, 0, 3), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3,
		}, hue)
		mk("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, hueMark)
		local hueHit = mk("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, hue)

		-- the hex box
		local hexRow = mk("Frame", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, holder)
		local hexBack = mk("Frame", { Size = UDim2.new(1, -34, 1, 0), BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0 }, hexRow)
		stroke(hexBack, Color3.fromRGB(33, 33, 39))
		local hexBox = mk("TextBox", {
			Text = "", PlaceholderText = "#RRGGBB", ClearTextOnFocus = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			Position = UDim2.fromOffset(7, 0), Size = UDim2.new(1, -10, 1, 0), Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = T.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Left,
		}, hexBack)
		text(hexRow, "hex", UDim2.new(1, -30, 0, 0), UDim2.fromOffset(30, 20), Enum.Font.Gotham, 12, T.TEXT_IDLE, Enum.TextXAlignment.Right)

		-- moves the markers and colors the square to match h, s, v
		local function place()
			sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
			svMark.Position = UDim2.fromScale(s, 1 - v)
			hueMark.Position = UDim2.fromScale(0.5, h)
			if not hexBox:IsFocused() then
				hexBox.Text = hexOf(Color3.fromHSV(h, s, v))
			end
		end
		local function apply()
			place()
			setColor(Color3.fromHSV(h, s, v))
		end

		local function setSV(px, py)
			local a, sz = sv.AbsolutePosition, sv.AbsoluteSize
			if sz.X <= 0 or sz.Y <= 0 then
				return
			end
			s = math.clamp((px - a.X) / sz.X, 0, 1)
			v = 1 - math.clamp((py - a.Y) / sz.Y, 0, 1)
			apply()
		end
		local function setHue(_, py)
			local a, sz = hue.AbsolutePosition, hue.AbsoluteSize
			if sz.Y <= 0 then
				return
			end
			h = math.clamp((py - a.Y) / sz.Y, 0, 1)
			apply()
		end
		local function startDrag(fn)
			return function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					dragSlider = fn
					local pt = pressPoint(input)
					fn(pt.X, pt.Y)
				end
			end
		end
		svHit.InputBegan:Connect(startDrag(setSV))
		hueHit.InputBegan:Connect(startDrag(setHue))

		hexBox.Focused:Connect(function()
			hexBox.TextColor3 = T.TEXT_ACTIVE
		end)
		hexBox.FocusLost:Connect(function()
			hexBox.TextColor3 = T.TEXT_HOVER
			local c = parseHex(hexBox.Text)
			if c then
				h, s, v = c:ToHSV()
				apply()
			end
			hexBox.Text = hexOf(Color3.fromHSV(h, s, v))
		end)

		place()
	end

	local function toggleRowPanel(anchor, spec)
		if panel and panel.id == spec.id then
			closePanel()
			return
		end
		closePanel()
		local f = newFloat(anchor, PANEL_W, 80, 8, 8)
		f.id = spec.id
		panel = f
		addColorPicker(f.inner, 1, spec.getColor, spec.paintColor)
		showFloat(f)
	end

	---------------------------------------------------------------------
	-- rows. spec = { id, title, note, getOn, setOn (a square on the left), getColor, setColor (a color box on
	-- the right: click it or right-click the row for the picker), dropdown = { options, get, set, width } }
	---------------------------------------------------------------------
	local function buildRow(parent, order, spec)
		local r = mk("Frame", { Name = spec.id, LayoutOrder = order, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, parent)
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Size = UDim2.fromScale(1, 1) }, r)
		local labelX = spec.setOn and 20 or 0
		local reserve = spec.dropdown and ((spec.dropdown.width or 100) + 10) or 70
		local nameLbl = text(r, spec.title, UDim2.fromOffset(labelX, 0), UDim2.new(1, -labelX - reserve, 1, 0), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		nameLbl.ZIndex = 2

		if spec.dropdown then
			makeDropdownBox(r, spec.dropdown.options, spec.dropdown.get, spec.dropdown.set, spec.dropdown.width or 100)
		end

		if spec.note then
			-- small light note right next to the name
			local nl = text(r, spec.note, UDim2.fromOffset(labelX + nameWidth(spec.title) + 6, 0), UDim2.fromOffset(110, ROW_H),
				Enum.Font.Gotham, 10, Color3.fromRGB(85, 85, 94))
			nl.ZIndex = 2
		end

		local anchor = r
		local on = spec.setOn and spec.getOn() or false
		local function openThis()
			if spec.getColor then
				toggleRowPanel(anchor, spec)
			end
		end
		hit.MouseButton2Click:Connect(openThis)

		if spec.setOn then
			if on then
				nameLbl.TextColor3 = T.TEXT_ACTIVE
			end
			local box = makeSquare(r, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), ZIndex = 2 }, on,
				function(v)
					on = v
					spec.setOn(v)
					tw(nameLbl, FAST, { TextColor3 = v and T.TEXT_ACTIVE or T.TEXT_IDLE })
				end)
			box.MouseButton2Click:Connect(openThis)
		end

		if spec.getColor then
			-- the current color, in a box a little wider than the squares; click it for the color picker pop-out
			local sw = mk("TextButton", {
				Name = "Swatch", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(18, 12), BackgroundColor3 = spec.getColor(),
				BorderSizePixel = 0, ZIndex = 2,
			}, r)
			local swLine = stroke(sw)
			sw.MouseEnter:Connect(function()
				tw(swLine, FAST, { Color = T.OUTLINE })
			end)
			sw.MouseLeave:Connect(function()
				tw(swLine, FAST, { Color = T.INNER_LINE })
			end)
			sw.Activated:Connect(openThis)
			-- the picker calls this: stores the color and repaints the box
			spec.paintColor = function(c)
				spec.setColor(c)
				sw.BackgroundColor3 = c
			end
			anchor = sw
		end

		hit.MouseEnter:Connect(function()
			if not on then
				tw(nameLbl, FAST, { TextColor3 = T.TEXT_HOVER })
			end
		end)
		hit.MouseLeave:Connect(function()
			tw(nameLbl, FAST, { TextColor3 = on and T.TEXT_ACTIVE or T.TEXT_IDLE })
		end)
	end

	-- a section: an optional divider above it, a bold title, then its rows (returns the box and the next order)
	local function newSection(order, title, withDivider)
		if withDivider then
			mk("Frame", {
				Name = "Divider" .. title, LayoutOrder = order - 1, Size = UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = T.INNER_LINE, BorderSizePixel = 0,
			}, list)
		end
		local box = mk("Frame", {
			Name = title, LayoutOrder = order, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1, BorderSizePixel = 0,
		}, list)
		mk("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2) }, box)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, box)
		local head = mk("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1 }, box)
		text(head, title, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 14), Enum.Font.GothamBold, 12, T.TEXT_ACTIVE)
		return box
	end

	-- SECTION 1: visuals (the font)
	local visuals = newSection(2, "visuals", false)
	buildRow(visuals, 2, {
		id = "font", title = "Font", note = "[esp text]",
		dropdown = { options = FONTS, width = 100,
			get = function()
				return api:GetFont()
			end,
			set = function(v)
				api:SetFont(v)
			end },
	})

	-- SECTION 2: esp colors (Target / Friendly / Enemy, every button starts off)
	local colors = newSection(4, "esp colors", true)
	for i, role in ipairs(ROLES) do
		buildRow(colors, 1 + i, {
			id = "role" .. role, title = role, note = "[set in players]",
			getOn = function()
				return api:IsRoleEnabled(role)
			end,
			setOn = function(v)
				api:SetRoleEnabled(role, v)
			end,
			getColor = function()
				return api:GetRoleColor(role)
			end,
			setColor = function(c)
				api:SetRoleColor(role, c)
			end,
		})
	end

	-- SECTION 3: team colors (found by themselves, kept up to date)
	local teamBox = newSection(6, "team colors", true)
	local teamRows = mk("Frame", {
		Name = "TeamRows", LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
	}, teamBox)
	mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, teamRows)

	local function rebuildTeams()
		if not running then
			return
		end
		if panel and string.sub(panel.id or "", 1, 5) == "team_" then
			closePanel()
		end
		for _, c in ipairs(teamRows:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local names = api:TeamNames()
		if #names == 0 then
			local none = text(teamRows, "no teams in this game", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, ROW_H), Enum.Font.Gotham, 12, T.TEXT_IDLE)
			none.Name = "NoTeams"
			return
		end
		for i, name in ipairs(names) do
			buildRow(teamRows, i, {
				id = "team_" .. name, title = name,
				getOn = function()
					return api:IsTeamEnabled(name)
				end,
				setOn = function(v)
					api:SetTeamEnabled(name, v)
				end,
				getColor = function()
					return api:GetTeamColor(name)
				end,
				setColor = function(c)
					api:SetTeamColor(name, c)
				end,
			})
		end
	end
	rebuildTeams()
	api:OnChange(function(kind)
		if kind == "teams" then
			task.defer(rebuildTeams)
		end
	end)

	-- connect to the player list: main/players.lua may have a Connect(api) function (it can also just read
	-- getgenv().Y1_ESPCOLORS). If the file is not there (yet) nothing happens.
	if type(ctx.Load) == "function" then
		task.spawn(function()
			local ok, mod = pcall(ctx.Load, "main/players.lua")
			if running and ok and type(mod) == "table" and type(mod.Connect) == "function" then
				pcall(mod.Connect, api)
			end
		end)
	end

	local function unload()
		if not running then
			return
		end
		running = false
		closePanel()
		if hubRef and type(hubRef.Unregister) == "function" then
			hubRef.Unregister(CFG_ID, cfgGet)
		end
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		pcall(function()
			api:Destroy()
		end)
		if env and env.Y1_ESPCOLORS == api then
			env.Y1_ESPCOLORS = nil
		end
		if list.Parent then
			list:Destroy()
		end
	end

	return { Api = api, Unload = unload }
end

return Visual2
