-- tabs/visual/selfplayermodel.lua  (repo: rreruinz/why148modulesset, path: tabs/visual/selfplayermodel.lua)
-- Roblox Lua. Loaded by tabs/visual/visual.lua through ctx.Load.
--
-- A pop-out panel that slides out to the RIGHT of the main panel while the Visuals tab is open (same height as the
-- main panel, narrower). It shows a live 3D copy of YOUR character in a ViewportFrame, so you can preview visuals
-- without looking at other players first.
--   * left drag  = rotate / look around      * right drag = move the view (pan)
--   * mouse wheel = zoom                       * Reset button = back to the default view
--   * the copy mirrors your animations / accessories live and rebuilds itself when your character changes
--
-- Other visuals can use the copy through  getgenv().Y1_SELFMODEL :
--   .Viewport, .Camera, .GetModel()            the ViewportFrame, its camera and the current clone (or nil)
--   .OnModel = { function(model) ... end }     called (pcall) every time a new clone was built
--   .Reset()  .Show(true/false/nil)            default view / force open (nil = follow the tab again)
--
-- build(page, ctx): `page` is the Visuals tab page (its Visible flag decides when the pop-out is open).
-- Returns { Unload = function }

local Module = {}

function Module.build(page, ctx)
	local mk = ctx.Make
	local T = ctx.Theme or {}
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UIS = game:GetService("UserInputService")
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

	-- ---------- look ----------
	local PANEL_W, GAP = 230, 8
	local BOX_TOP = Color3.fromRGB(28, 28, 32)
	local BOX_BOTTOM = Color3.fromRGB(12, 12, 14)
	local BOX_LINE = Color3.fromRGB(48, 48, 55)
	local PANEL_BG = T.PANEL_BG or Color3.fromRGB(16, 16, 19)
	local TEXT_ON = T.TEXT_ACTIVE or Color3.fromRGB(255, 255, 255)
	local TEXT_DIM = T.TEXT_IDLE or Color3.fromRGB(150, 150, 158)
	local ANIM_TIME = 0.45

	local root = mk("Frame", {
		Name = "SelfModelPanel", BackgroundColor3 = PANEL_BG, BorderSizePixel = 0, ClipsDescendants = true,
		Active = true, Visible = false, ZIndex = 2, Size = UDim2.fromOffset(0, 300),
	}, screenGui)
	mk("UIStroke", { Color = BOX_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter }, root)
	CollectionService:AddTag(root, NO_DRAG)

	-- content has a fixed width; the root only reveals it while it grows (smooth slide-out)
	local content = mk("Frame", { Name = "Content", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(0, PANEL_W, 1, 0), ZIndex = 2 }, root)

	mk("TextLabel", {
		Name = "Title", BackgroundTransparency = 1, BorderSizePixel = 0, Text = "Preview", Font = Enum.Font.Gotham, TextSize = 12,
		TextColor3 = TEXT_ON, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(11, 8), Size = UDim2.new(1, -22, 0, 16), ZIndex = 3,
	}, content)

	local box = mk("Frame", {
		Name = "ViewBox", BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0, ClipsDescendants = true,
		Position = UDim2.fromOffset(8, 28), Size = UDim2.new(1, -16, 1, -28 - 52), ZIndex = 3,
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

	local hint = mk("TextLabel", {
		Name = "Hint", BackgroundTransparency = 1, BorderSizePixel = 0, Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = TEXT_DIM,
		Text = "drag: rotate   right drag: move   scroll: zoom", TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.new(0, 11, 1, -46), Size = UDim2.new(1, -22, 0, 14), ZIndex = 3,
	}, content)
	local status = mk("TextLabel", {
		Name = "Status", BackgroundTransparency = 1, BorderSizePixel = 0, Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = TEXT_DIM,
		Text = "", Position = UDim2.fromScale(0, 0.45), Size = UDim2.new(1, 0, 0, 16), ZIndex = 5,
	}, box)

	-- square gradient button like the rest of the hub
	local resetBtn = mk("TextButton", {
		Name = "Reset", BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0, AutoButtonColor = false,
		Text = "Reset view", Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = TEXT_ON,
		Position = UDim2.new(0, 8, 1, -26), Size = UDim2.new(1, -16, 0, 20), ZIndex = 3,
	}, content)
	mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(BOX_TOP, BOX_BOTTOM) }, resetBtn)
	mk("UIStroke", { Color = BOX_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter }, resetBtn)

	-- ---------- camera orbit ----------
	local DEF_YAW, DEF_PITCH = math.pi, 0.12 -- the character faces -Z, so the camera starts in front of it
	local yaw, pitch, zoom = DEF_YAW, DEF_PITCH, 1
	local pan = Vector3.new(0, 0, 0)
	local BASE_DIST, CENTER_Y = 8, 0.2

	local function resetView()
		yaw, pitch, zoom, pan = DEF_YAW, DEF_PITCH, 1, Vector3.new(0, 0, 0)
	end

	local function updateCamera()
		local target = Vector3.new(0, CENTER_Y, 0) + pan
		local cp, sp = math.cos(pitch), math.sin(pitch)
		local dir = Vector3.new(math.sin(yaw) * cp, sp, math.cos(yaw) * cp)
		camera.CFrame = CFrame.lookAt(target + dir * (BASE_DIST * zoom), target)
	end

	-- ---------- the clone of the local character ----------
	local model, realParts, cloneParts = nil, {}, {}
	local api
	local dirty, dirtyAt = true, 0
	local charConns = {}

	local function clearClone()
		if model then
			pcall(function() model:Destroy() end)
		end
		model, realParts, cloneParts = nil, {}, {}
	end

	local function collectParts(m, out)
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then out[#out + 1] = d end
		end
	end

	local function rebuild()
		dirty = false
		clearClone()
		local char = LocalPlayer.Character
		local rootPart = char and char:FindFirstChild("HumanoidRootPart")
		if not char or not rootPart then
			status.Text = "waiting for your character ..."
			return
		end
		local was = char.Archivable
		char.Archivable = true
		local ok, clone = pcall(function() return char:Clone() end)
		char.Archivable = was
		if not ok or not clone then
			status.Text = "could not copy your character"
			return
		end
		local rp, cp = {}, {}
		collectParts(char, rp)
		collectParts(clone, cp)
		if #rp ~= #cp then
			clone:Destroy()
			status.Text = "could not copy your character"
			return
		end
		local junk = {}
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("BillboardGui") or d:IsA("SurfaceGui")
				or d:IsA("ForceField") or d:IsA("Humanoid") or d:IsA("Animator") or d:IsA("BodyMover") then
				junk[#junk + 1] = d
			end
		end
		for _, d in ipairs(junk) do pcall(function() d:Destroy() end) end
		for _, p in ipairs(cp) do
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
		end
		clone.Name = "SelfPreview"
		clone.Parent = viewport
		model, realParts, cloneParts = clone, rp, cp
		status.Text = ""
		if type(api.OnModel) == "table" then
			for _, fn in ipairs(api.OnModel) do pcall(fn, clone) end
		end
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
		charConns[#charConns + 1] = char.DescendantAdded:Connect(function(d)
			if d:IsA("Accessory") or d:IsA("Clothing") or d:IsA("CharacterMesh") or d:IsA("BodyColors") or d:IsA("Tool") or d:IsA("SpecialMesh") or d:IsA("BasePart") then
				markDirty()
			end
		end)
		charConns[#charConns + 1] = char.DescendantRemoving:Connect(function(d)
			if d:IsA("Accessory") or d:IsA("Clothing") or d:IsA("Tool") or d:IsA("BasePart") then
				markDirty()
			end
		end)
	end

	local conns = {}
	conns[#conns + 1] = LocalPlayer.CharacterAdded:Connect(function(c) hookCharacter(c) end)
	conns[#conns + 1] = LocalPlayer.CharacterRemoving:Connect(function()
		clearClone()
		status.Text = "waiting for your character ..."
	end)
	hookCharacter(LocalPlayer.Character)

	-- ---------- input: rotate / pan / zoom ----------
	local dragging, panning = false, false
	conns[#conns + 1] = viewport.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			panning = true
		end
	end)
	conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			panning = false
		end
	end)
	conns[#conns + 1] = UIS.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			local d = input.Delta
			if dragging then
				yaw = yaw - d.X * 0.012
				pitch = math.clamp(pitch + d.Y * 0.012, -1.3, 1.3)
			elseif panning then
				local k = 0.0045 * BASE_DIST * zoom
				local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
				pan = pan - right * (d.X * k) + Vector3.new(0, d.Y * k, 0)
				pan = Vector3.new(math.clamp(pan.X, -4, 4), math.clamp(pan.Y, -4, 4), math.clamp(pan.Z, -4, 4))
			end
		end
	end)
	conns[#conns + 1] = viewport.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			zoom = math.clamp(zoom * (1 - input.Position.Z * 0.1), 0.35, 3)
		end
	end)
	conns[#conns + 1] = resetBtn.MouseButton1Click:Connect(resetView)
	conns[#conns + 1] = resetBtn.MouseEnter:Connect(function() resetBtn.TextColor3 = Color3.fromRGB(255, 255, 255) end)
	conns[#conns + 1] = resetBtn.MouseLeave:Connect(function() resetBtn.TextColor3 = TEXT_ON end)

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
	local p = 0 -- 0 closed .. 1 open
	local registered = false

	local function ease(t) return 1 - (1 - t) * (1 - t) * (1 - t) end

	local hb = RunService.Heartbeat:Connect(function(dt)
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

		if model then
			local char = LocalPlayer.Character
			local rootPart = char and char:FindFirstChild("HumanoidRootPart")
			if rootPart then
				local inv = rootPart.CFrame:Inverse()
				for i = 1, #cloneParts do
					local rpart, cpart = realParts[i], cloneParts[i]
					if rpart and cpart and rpart.Parent and cpart.Parent then
						cpart.CFrame = inv * rpart.CFrame
					end
				end
			end
		end
		updateCamera()
	end)

	-- keep the mist clear over the pop-out too (the main code exposes Hub.AddMistHole)
	local hub = ctx.Hub
	if hub and type(hub.AddMistHole) == "function" then
		pcall(hub.AddMistHole, root)
		registered = true
	end

	api = {
		Viewport = viewport,
		Camera = camera,
		OnModel = {},
		GetModel = function() return model end,
		Reset = resetView,
		Show = function(v) forced = v end,
	}
	local genv = (getgenv and getgenv()) or _G
	genv.Y1_SELFMODEL = api

	return {
		Root = root,
		Unload = function()
			hb:Disconnect()
			for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
			for _, c in ipairs(charConns) do pcall(function() c:Disconnect() end) end
			if registered and hub and type(hub.RemoveMistHole) == "function" then
				pcall(hub.RemoveMistHole, root)
			end
			clearClone()
			if genv.Y1_SELFMODEL == api then genv.Y1_SELFMODEL = nil end
			root:Destroy()
		end,
	}
end

return Module
