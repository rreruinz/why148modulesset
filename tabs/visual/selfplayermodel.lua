-- tabs/visual/selfplayermodel.lua  (repo: rreruinz/why148modulesset, path: tabs/visual/selfplayermodel.lua)
-- Roblox Lua. Loaded by tabs/visual/visual.lua through ctx.Load.
--
-- A pop-out panel that slides out to the RIGHT of the main panel while the Visuals tab is open (same height as the
-- main panel, narrower). It shows a live 3D copy of YOUR character in a ViewportFrame, so you can preview visuals
-- without looking at other players first. It has the same double outline as the main ui.
--   * left drag  = turn the model left / right (it only turns sideways, never up / down)
--   * right drag (or shift + drag) = move the view sideways / up / down        * mouse wheel = zoom
--   * it is built from your avatar's outfit (clothes, colors, accessories) and rebuilds when that changes
--
-- Other visuals can use the copy through  getgenv().Y1_SELFMODEL :
--   .Viewport, .Camera, .GetModel()            the ViewportFrame, its camera and the current clone (or nil)
--   .OnModel = { function(model) ... end }     called (pcall) every time a new clone was built
--   .Reset()  .Show(true/false/nil)            default view / force open (nil = follow the tab again)
--
-- The mist is kept clear over the pop-out: it registers itself with the hub (ctx.Hub, or getgenv().HUB_UI when the
-- ctx it was built with does not carry the hub), so the pop-out is never fogged.
--
-- (It is a still preview of your avatar - it does not copy your movement.)
-- build(page, ctx): `page` is the Visuals tab page (its Visible flag decides when the pop-out is open).
-- Returns { Unload = function }

local Module = {}

function Module.build(page, ctx)
	local mk = ctx.Make
	local T = ctx.Theme or {}
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UIS = game:GetService("UserInputService")
	local GuiService = game:GetService("GuiService")
	local CollectionService = game:GetService("CollectionService")
	local LocalPlayer = Players.LocalPlayer
	local NO_DRAG = ctx.NoDragTag or "HubNoDrag"

	local screenGui = ctx.ScreenGui
	if not screenGui then
		local p = page
		while p and p.Parent and not p:IsA("ScreenGui") do p = p.Parent end
		screenGui = p
	end
	if not screenGui then
		warn("[selfmodel] no ScreenGui found")
		return { Unload = function() end }
	end

	-- the main panel = the page's ancestor that sits directly under the ScreenGui
	local mainPanel = page
	while mainPanel and mainPanel.Parent and mainPanel.Parent ~= screenGui do mainPanel = mainPanel.Parent end
	if not mainPanel or mainPanel == page then
		warn("[selfmodel] main panel not found")
		return { Unload = function() end }
	end

	local genv = (getgenv and getgenv()) or _G

	-- ---------- look ----------
	local PANEL_W, GAP = 262, 8
	local OUTER_STROKE, INNER_GAP = 2, 7 -- the main ui's double outline: thick outer line, a gap, a thin inner line
	local BOX_TOP = Color3.fromRGB(28, 28, 32)
	local BOX_BOTTOM = Color3.fromRGB(12, 12, 14)
	local BOX_LINE = Color3.fromRGB(48, 48, 55)
	local PANEL_BG = T.PANEL_BG or Color3.fromRGB(13, 13, 15)
	local OUTLINE = T.OUTLINE or Color3.fromRGB(100, 100, 110)
	local INNER_LINE = T.INNER_LINE or Color3.fromRGB(60, 60, 68)
	local TEXT_ON = T.TEXT_ACTIVE or Color3.fromRGB(255, 255, 255)
	local TEXT_DIM = T.TEXT_IDLE or Color3.fromRGB(150, 150, 158)
	local ANIM_TIME = 0.45

	-- outer frame (2px outline) with an inner frame (1px outline) inset by INNER_GAP, like every panel of the hub
	local root = mk("Frame", {
		Name = "SelfModelPanel", BackgroundColor3 = PANEL_BG, BorderSizePixel = 0,
		Active = true, Visible = false, ZIndex = 2, Size = UDim2.fromOffset(0, 300),
	}, screenGui)
	mk("UIStroke", {
		Name = "OuterOutline", Color = OUTLINE, Thickness = OUTER_STROKE,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter,
	}, root)
	CollectionService:AddTag(root, NO_DRAG)

	local inner = mk("Frame", {
		Name = "Inner", BackgroundColor3 = PANEL_BG, BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 2,
		Position = UDim2.fromOffset(INNER_GAP, INNER_GAP), Size = UDim2.new(1, -INNER_GAP * 2, 1, -INNER_GAP * 2),
	}, root)
	mk("UIStroke", {
		Name = "InnerOutline", Color = INNER_LINE, Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter,
	}, inner)

	-- content has a fixed width; the inner frame only reveals it while it grows (smooth slide-out)
	local content = mk("Frame", {
		Name = "Content", BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.new(0, PANEL_W - INNER_GAP * 2, 1, 0), ZIndex = 2,
	}, inner)

	mk("TextLabel", {
		Name = "Title", BackgroundTransparency = 1, BorderSizePixel = 0, Text = "Preview", Font = Enum.Font.Gotham, TextSize = 12,
		TextColor3 = TEXT_ON, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(8, 7), Size = UDim2.new(1, -16, 0, 16), ZIndex = 3,
	}, content)

	-- the preview box takes all the room under the title
	local box = mk("Frame", {
		Name = "ViewBox", BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0, ClipsDescendants = true,
		Position = UDim2.fromOffset(6, 28), Size = UDim2.new(1, -12, 1, -28 - 6), ZIndex = 3,
	}, content)
	mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(BOX_TOP, BOX_BOTTOM) }, box)
	mk("UIStroke", { Color = BOX_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter }, box)

	local viewport = mk("ViewportFrame", {
		Name = "Viewport", BackgroundTransparency = 1, BorderSizePixel = 0, Active = true, Size = UDim2.fromScale(1, 1), ZIndex = 4,
		Ambient = Color3.fromRGB(150, 150, 158), LightColor = Color3.fromRGB(255, 255, 255), LightDirection = Vector3.new(-0.5, -0.8, -0.6),
	}, box)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local status = mk("TextLabel", {
		Name = "Status", BackgroundTransparency = 1, BorderSizePixel = 0, Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = TEXT_DIM,
		Text = "", Position = UDim2.fromScale(0, 0.45), Size = UDim2.new(1, 0, 0, 16), ZIndex = 5,
	}, box)

	-- ---------- camera orbit ----------
	local DEF_YAW, DEF_PITCH, DEF_ZOOM = math.pi, 0.12, 0.86 -- the character faces -Z, so the camera starts in front of it; a little closer
	local yaw, pitch, zoom = DEF_YAW, DEF_PITCH, DEF_ZOOM
	local pan = Vector3.new(0, 0, 0)
	local BASE_DIST, CENTER_Y = 18, 0

	local function resetView()
		yaw, pitch, zoom, pan = DEF_YAW, DEF_PITCH, DEF_ZOOM, Vector3.new(0, 0, 0)
	end

	local function updateCamera()
		local target = Vector3.new(0, CENTER_Y, 0) + pan
		local cp, sp = math.cos(pitch), math.sin(pitch)
		local dir = Vector3.new(math.sin(yaw) * cp, sp, math.cos(yaw) * cp)
		camera.CFrame = CFrame.lookAt(target + dir * (BASE_DIST * zoom), target)
	end

	-- ---------- the avatar preview ----------
	-- A fresh model built from your avatar's HumanoidDescription (clothes, colors, accessories), standing still in a
	-- neutral pose. It does NOT copy how you move. Rebuilt when your outfit or character changes.
	local model = nil
	local api
	local dirty, dirtyAt = true, 0
	local token = 0
	local charConns = {}

	local function clearModel()
		token = token + 1
		if model then
			pcall(function() model:Destroy() end)
		end
		model = nil
	end

	local function finishModel(m)
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
			elseif d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("BillboardGui") then
				pcall(function() d:Destroy() end)
			end
		end
		local hum = m:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
		-- stand at the origin facing -Z, centered on its bounding box
		m:PivotTo(CFrame.new(0, 0, 0))
		local cf, size = m:GetBoundingBox()
		m:PivotTo(CFrame.new(-cf.Position) * m:GetPivot())
		BASE_DIST = math.max(size.Y * 3.4, 17)
	end

	local function rebuild()
		dirty = false
		clearModel()
		local my = token
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum then
			status.Text = "waiting for your character ..."
			return
		end
		status.Text = "loading ..."
		task.spawn(function()
			local m
			local okD, desc = pcall(function() return hum:GetAppliedDescription() end)
			if okD and desc then
				local okM, res = pcall(function() return Players:CreateHumanoidModelFromDescription(desc, hum.RigType) end)
				if okM and res then m = res end
			end
			if not m then -- fallback: a copy of the character (keeps the Humanoid so clothes / colors still show)
				local was = char.Archivable
				char.Archivable = true
				local okC, clone = pcall(function() return char:Clone() end)
				char.Archivable = was
				if okC and clone then m = clone end
			end
			if my ~= token then
				if m then pcall(function() m:Destroy() end) end
				return
			end
			if not m then
				status.Text = "could not build the preview"
				return
			end
			finishModel(m)
			m.Name = "SelfPreview"
			m.Parent = viewport
			model = m
			status.Text = ""
			if type(api.OnModel) == "table" then
				for _, fn in ipairs(api.OnModel) do pcall(fn, m) end
			end
		end)
	end

	local function markDirty()
		dirty = true
		dirtyAt = os.clock()
	end

	local function hookCharacter(char)
		for _, c in ipairs(charConns) do c:Disconnect() end
		charConns = {}
		markDirty()
		if not char then return end
		local function outfit(d)
			if d:IsA("Accessory") or d:IsA("Clothing") or d:IsA("CharacterMesh") or d:IsA("BodyColors") then
				markDirty()
			end
		end
		charConns[#charConns + 1] = char.DescendantAdded:Connect(outfit)
		charConns[#charConns + 1] = char.DescendantRemoving:Connect(outfit)
	end

	local conns = {}
	conns[#conns + 1] = LocalPlayer.CharacterAdded:Connect(function(c) hookCharacter(c) end)
	conns[#conns + 1] = LocalPlayer.CharacterRemoving:Connect(function()
		clearModel()
		status.Text = "waiting for your character ..."
	end)
	hookCharacter(LocalPlayer.Character)

	-- ---------- input: turn / pan / zoom ----------
	-- A press starts a drag; while the button is held the mouse position is read EVERY FRAME and the difference is
	-- used (more dependable than the mouse-move events and their Delta). A press on the preview box is caught from
	-- the ViewportFrame's own event and also from a hit test, so one of them always catches it.
	local p = 0 -- open amount: 0 closed .. 1 open (driven by the animation below)
	local mode, button = nil, nil -- the drag in progress ("turn" / "pan") and the mouse button or finger that started it
	local lastM = Vector2.new(0, 0)
	local touchPos, touchHeld = Vector2.new(0, 0), false

	local function overBox(pos)
		if not root.Visible or p < 0.6 then return false end
		local at, size = box.AbsolutePosition, box.AbsoluteSize
		return pos.X >= at.X and pos.X <= at.X + size.X and pos.Y >= at.Y and pos.Y <= at.Y + size.Y
	end
	local function mouseXY()
		local m = UIS:GetMouseLocation()
		local inset = GuiService:GetGuiInset()
		return Vector2.new(m.X, m.Y - inset.Y) -- same space as AbsolutePosition
	end

	local function beginDrag(newMode, btn, startPos)
		if mode then return end
		mode, button = newMode, btn
		lastM = startPos or UIS:GetMouseLocation()
	end

	local function pressed(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 then
			-- left drag turns the model; shift + left drag moves the view like a right drag
			beginDrag(UIS:IsKeyDown(Enum.KeyCode.LeftShift) and "pan" or "turn", t)
		elseif t == Enum.UserInputType.MouseButton2 then
			beginDrag("pan", t)
		elseif t == Enum.UserInputType.Touch then
			touchHeld, touchPos = true, Vector2.new(input.Position.X, input.Position.Y)
			beginDrag("turn", t, touchPos)
		end
	end

	conns[#conns + 1] = viewport.InputBegan:Connect(pressed) -- from the preview box itself
	conns[#conns + 1] = UIS.InputBegan:Connect(function(input) -- from a hit test, in case the box did not get it
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.MouseButton2 then
			if overBox(mouseXY()) then pressed(input) end
		elseif t == Enum.UserInputType.Touch then
			if overBox(Vector2.new(input.Position.X, input.Position.Y)) then pressed(input) end
		end
	end)
	conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			touchHeld = false
		end
	end)
	conns[#conns + 1] = UIS.InputChanged:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.Touch then
			touchPos = Vector2.new(input.Position.X, input.Position.Y)
		elseif t == Enum.UserInputType.MouseWheel then
			if overBox(mouseXY()) then
				zoom = math.clamp(zoom * (1 - input.Position.Z * 0.1), 0.25, 4)
			end
		end
	end)

	-- runs every frame: follows the mouse while a drag is held, ends it when the button comes up
	local function stepDrag()
		if not mode then return end
		local down, m
		if button == Enum.UserInputType.Touch then
			down, m = touchHeld, touchPos
		else
			down, m = UIS:IsMouseButtonPressed(button), UIS:GetMouseLocation()
		end
		if not down then
			mode, button = nil, nil
			return
		end
		local dx, dy = m.X - lastM.X, m.Y - lastM.Y
		lastM = m
		if mode == "turn" then
			-- only turns the model sideways (left / right); the up / down tilt never changes
			yaw = yaw - dx * 0.012
		else
			-- move the view sideways (any distance on the x axis) and up / down
			local k = 0.003 * BASE_DIST * zoom
			local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
			pan = pan - right * (dx * k) + Vector3.new(0, dy * k, 0)
			pan = Vector3.new(math.clamp(pan.X, -80, 80), math.clamp(pan.Y, -40, 40), math.clamp(pan.Z, -80, 80))
		end
	end

	-- ---------- keep the mist clear over the pop-out ----------
	-- The hub fogs the whole screen except the rectangles registered here. The hub is taken from ctx, or - when the
	-- ctx this module was built with does not carry it (visual.lua may not pass it on) - from getgenv().HUB_UI.
	local registeredWith = nil
	local function findHub()
		local h = ctx.Hub
		if not (h and type(h.AddMistHole) == "function") then
			h = genv.HUB_UI
		end
		if h and type(h.AddMistHole) == "function" then
			return h
		end
		return nil
	end
	local function registerHole()
		if registeredWith then return end
		local h = findHub()
		if h then
			local ok = pcall(h.AddMistHole, root)
			if ok then registeredWith = h end
		end
	end
	registerHole()

	-- ---------- open / close animation, follows the main panel ----------
	local function tabShown()
		local o = page
		while o and o ~= screenGui do
			if o:IsA("GuiObject") and not o.Visible then return false end
			o = o.Parent
		end
		return screenGui.Enabled
	end

	local forced = nil -- nil = follow the tab, true / false = forced

	local function ease(t) return 1 - (1 - t) * (1 - t) * (1 - t) end

	local hb = RunService.Heartbeat:Connect(function(dt)
		if not registeredWith then registerHole() end -- (if the hub was not there yet at build time)
		stepDrag()

		local want = forced
		if want == nil then want = tabShown() end
		if want then
			p = math.min(1, p + dt / ANIM_TIME)
		else
			p = math.max(0, p - dt / ANIM_TIME)
		end

		if p <= 0 then
			if root.Visible then root.Visible = false end
			return
		end

		local e = ease(p)
		local at, size = mainPanel.AbsolutePosition, mainPanel.AbsoluteSize
		local sgAt, sgSize = screenGui.AbsolutePosition, screenGui.AbsoluteSize
		local w = math.floor(PANEL_W * e + 0.5)
		local x = at.X - sgAt.X + size.X + GAP * e
		if x + w > sgSize.X then x = math.max(0, sgSize.X - w) end
		root.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(at.Y - sgAt.Y + 0.5))
		root.Size = UDim2.fromOffset(w, size.Y)
		root.Visible = true

		if dirty and os.clock() - dirtyAt > 0.4 then
			rebuild()
		end

		updateCamera()
	end)

	api = {
		Viewport = viewport,
		Camera = camera,
		OnModel = {},
		GetModel = function() return model end,
		Reset = resetView,
		Show = function(v) forced = v end,
	}
	genv.Y1_SELFMODEL = api

	return {
		Root = root,
		Unload = function()
			hb:Disconnect()
			for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
			for _, c in ipairs(charConns) do pcall(function() c:Disconnect() end) end
			if registeredWith and type(registeredWith.RemoveMistHole) == "function" then
				pcall(registeredWith.RemoveMistHole, root)
			end
			clearModel()
			if genv.Y1_SELFMODEL == api then genv.Y1_SELFMODEL = nil end
			root:Destroy()
		end,
	}
end

return Module
