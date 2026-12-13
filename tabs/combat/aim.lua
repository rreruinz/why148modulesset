-- tabs/combat/aim.lua  (repo: rreruinz/why148modulesset, path: tabs/combat/aim.lua)
-- Roblox Lua. Built into the left "Aim" box of the Combat tab by combat.lua (ctx.Load("tabs/combat/aim.lua")).
--
-- 1) TRAINER: a grid with one big dot that spawns at random places. Your mouse is tracked from the moment the
--    dot appears until you click it. Do that 25 times. Then every path you made is drawn as a green line.
-- 2) PROFILE: from those 25 paths it learns how YOU move: reaction time, how long a move takes for a given
--    distance (Fitts' law), the speed curve of a move (fast start, slow finish), how much your paths curve,
--    how often you overshoot and by how much, hand tremor, and how far from the center you usually click.
-- 3) AIMBOT: press Q to switch it on / off. It picks the closest enemy to your cursor (inside the FOV) and
--    moves the mouse with mousemoverel using your own numbers: a reaction delay, then a move with your speed
--    curve, your arc, sometimes an overshoot, a bit of tremor, and it never lands on the exact center.
--
-- build(page, ctx): ctx = { Make, Theme, Load, Width, Height, NoDragTag }
-- Live settings:  getgenv().Y1_AIM.Key = Enum.KeyCode.E   .FOV = 200   .Speed = 1.2   .TeamCheck = false
--                 .AimPart = "Head" or "HumanoidRootPart"   .Enabled = true / false
-- Needs an executor with mousemoverel for the aimbot part (the trainer works without it).

local Module = {}

function Module.build(page, ctx)
	local mk = ctx.Make
	local T = ctx.Theme or {}
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UserInputService = game:GetService("UserInputService")
	local GuiService = game:GetService("GuiService")
	local TweenService = game:GetService("TweenService")
	local CollectionService = game:GetService("CollectionService")
	local Workspace = game:GetService("Workspace")
	local localPlayer = Players.LocalPlayer
	local NO_DRAG = ctx.NoDragTag or "HubNoDrag"

	local W, H = ctx.Width, ctx.Height
	local TRIALS = 25
	local DOT = 34 -- diameter of the target dot in px
	local GRID = 22 -- grid cell size in px

	local TEXT_ON = T.TEXT_ACTIVE or Color3.fromRGB(255, 255, 255)
	local TEXT_OFF = T.TEXT_IDLE or Color3.fromRGB(135, 135, 145)
	local TEXT_HOVER = T.TEXT_HOVER or Color3.fromRGB(195, 195, 205)
	local LINE = Color3.fromRGB(48, 48, 55)
	local LINE_ON = Color3.fromRGB(120, 120, 132)
	local BTN_FILL = Color3.fromRGB(20, 20, 24)
	local GRID_MINOR = Color3.fromRGB(30, 30, 36)
	local GRID_MAJOR = Color3.fromRGB(42, 42, 50)
	local GREEN = Color3.fromRGB(70, 255, 120)

	local genv = nil
	pcall(function()
		genv = getgenv()
	end)

	-- ---------------------------------------------------------
	-- settings (shared as getgenv().Y1_AIM so they can be changed live)
	-- ---------------------------------------------------------
	local CFG = {
		Enabled = false,
		Key = Enum.KeyCode.Q,
		TeamCheck = true,
		AimPart = "Head",
		FOV = 220, -- px around the cursor / crosshair where a target can be picked
		Speed = 1, -- 1 = your own speed, 1.5 = 50% faster
	}
	if genv then
		genv.Y1_AIM = CFG
	end

	local Profile = genv and genv.Y1_AIM_PROFILE or nil
	local conns = {}
	local function connect(signal, fn)
		local c = signal:Connect(fn)
		conns[#conns + 1] = c
		return c
	end

	-- ---------------------------------------------------------
	-- small ui helpers
	-- ---------------------------------------------------------
	local function stroke(obj, color)
		return mk("UIStroke", {
			Color = color or LINE, Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter,
		}, obj)
	end

	local function label(txt, x, y, w, h, color, align, size, parent)
		return mk("TextLabel", {
			BackgroundTransparency = 1, BorderSizePixel = 0, Text = txt, Font = Enum.Font.Gotham,
			TextSize = size or 12, TextColor3 = color or TEXT_OFF, TextXAlignment = align or Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center, Active = false,
			Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		}, parent or page)
	end

	local function button(txt, x, y, w, h, onClick)
		local btn = mk("TextButton", {
			AutoButtonColor = false, Selectable = false, BorderSizePixel = 0, BackgroundColor3 = BTN_FILL,
			Text = txt, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = TEXT_OFF,
			Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		}, page)
		local st = stroke(btn)
		local api = { btn = btn, on = false, hover = false }
		function api.refresh()
			btn.TextColor3 = api.on and TEXT_ON or (api.hover and TEXT_HOVER or TEXT_OFF)
			st.Color = api.on and LINE_ON or LINE
			btn.BackgroundColor3 = api.on and Color3.fromRGB(30, 30, 36) or (api.hover and Color3.fromRGB(25, 25, 30) or BTN_FILL)
		end
		function api.set(on)
			api.on = on
			api.refresh()
		end
		function api.setText(t)
			btn.Text = t
		end
		btn.MouseEnter:Connect(function()
			api.hover = true
			api.refresh()
		end)
		btn.MouseLeave:Connect(function()
			api.hover = false
			api.refresh()
		end)
		btn.MouseButton1Click:Connect(function()
			GuiService.SelectedObject = nil
			onClick()
		end)
		return api
	end

	local function isShown(o)
		while o do
			if o:IsA("GuiObject") and not o.Visible then
				return false
			end
			if o:IsA("ScreenGui") then
				return o.Enabled
			end
			o = o.Parent
		end
		return false
	end

	-- ---------------------------------------------------------
	-- layout
	-- ---------------------------------------------------------
	local areaTop = 28
	local areaH = math.max(140, H - 238)

	label("Aim trainer", 0, 0, W - 70, 16, TEXT_ON, Enum.TextXAlignment.Left, 12)
	local countLbl = label("0 / " .. TRIALS, W - 70, 0, 70, 16, TEXT_OFF, Enum.TextXAlignment.Right, 12)
	local barBg = mk("Frame", { BackgroundColor3 = Color3.fromRGB(20, 20, 24), BorderSizePixel = 0, Position = UDim2.fromOffset(0, 19), Size = UDim2.fromOffset(W, 4) }, page)
	stroke(barBg)
	local barFill = mk("Frame", { BackgroundColor3 = TEXT_ON, BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0) }, barBg)

	-- the training area: dark box with the soft gradient, grid lines inside
	local area = mk("Frame", {
		Name = "TrainArea", BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0, Active = true, ClipsDescendants = true,
		Position = UDim2.fromOffset(0, areaTop), Size = UDim2.fromOffset(W, areaH),
	}, page)
	mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(24, 24, 28), Color3.fromRGB(10, 10, 12)) }, area)
	stroke(area)
	CollectionService:AddTag(area, NO_DRAG)

	local gridHolder = mk("Frame", { Name = "Grid", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1, Active = false }, area)
	local n = 0
	for x = 0, W, GRID do
		mk("Frame", {
			BackgroundColor3 = (n % 4 == 0) and GRID_MAJOR or GRID_MINOR, BorderSizePixel = 0, ZIndex = 1, Active = false,
			Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(1, areaH),
		}, gridHolder)
		n = n + 1
	end
	n = 0
	for y = 0, areaH, GRID do
		mk("Frame", {
			BackgroundColor3 = (n % 4 == 0) and GRID_MAJOR or GRID_MINOR, BorderSizePixel = 0, ZIndex = 1, Active = false,
			Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(W, 1),
		}, gridHolder)
		n = n + 1
	end

	local caption = label("Click the dot", 6, 4, W - 12, 14, TEXT_OFF, Enum.TextXAlignment.Left, 11, area)
	caption.ZIndex = 8

	-- the target dot
	local dot = mk("TextButton", {
		Name = "Target", AutoButtonColor = false, Selectable = false, Text = "", BackgroundColor3 = Color3.fromRGB(240, 240, 246),
		BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(DOT, DOT), Visible = false, ZIndex = 6,
	}, area)
	mk("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
	stroke(dot, Color3.fromRGB(150, 150, 165))
	local dotScale = mk("UIScale", { Scale = 1 }, dot)
	local dotCore = mk("Frame", {
		BackgroundColor3 = Color3.fromRGB(13, 13, 15), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4, 4), ZIndex = 7, Active = false,
	}, dot)
	mk("UICorner", { CornerRadius = UDim.new(1, 0) }, dotCore)

	-- a small marker that follows the mouse inside the area, so you can see it is being tracked
	local marker = mk("Frame", {
		BackgroundColor3 = TEXT_ON, BackgroundTransparency = 0.35, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(5, 5), ZIndex = 9, Visible = false, Active = false,
	}, area)
	mk("UICorner", { CornerRadius = UDim.new(1, 0) }, marker)

	local pathsHolder = mk("Frame", { Name = "Paths", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 4, Active = false }, area)

	-- buttons, stats
	local y = areaTop + areaH + 8
	local half = math.floor((W - 6) / 2)
	local restartBtn, pathsBtn
	local showPaths = true
	restartBtn = button("Restart", 0, y, half, 22, function() end)
	pathsBtn = button("Paths: on", half + 6, y, W - half - 6, 22, function() end)
	pathsBtn.set(true)
	y = y + 22 + 6

	local statsLbl = label("", 0, y, W, 50, TEXT_OFF, Enum.TextXAlignment.Left, 11)
	statsLbl.TextWrapped = true
	statsLbl.TextYAlignment = Enum.TextYAlignment.Top
	y = y + 50 + 6

	label("Aimbot (humanized)", 0, y, W, 14, TEXT_ON, Enum.TextXAlignment.Left, 12)
	y = y + 14 + 4

	local aimBtn
	aimBtn = button("Aimbot: OFF  [Q]", 0, y, W, 22, function() end)
	y = y + 22 + 4

	local teamBtn = button("Team check", 0, y, half, 22, function() end)
	local partBtn = button("Aim: Head", half + 6, y, W - half - 6, 22, function() end)
	y = y + 22 + 4

	local function stepper(yy, fmt, get, set, lo, hi, step)
		local lbl = label("", 26, yy, W - 52, 22, TEXT_OFF, Enum.TextXAlignment.Center, 12)
		local function refresh()
			lbl.Text = fmt(get())
		end
		button("-", 0, yy, 22, 22, function()
			set(math.max(lo, math.floor((get() - step) / step * 1000 + 0.5) / 1000 * step))
			refresh()
		end)
		button("+", W - 22, yy, 22, 22, function()
			set(math.min(hi, math.floor((get() + step) / step * 1000 + 0.5) / 1000 * step))
			refresh()
		end)
		refresh()
		return refresh
	end

	stepper(y, function(v)
		return string.format("FOV  %d px", v)
	end, function()
		return CFG.FOV
	end, function(v)
		CFG.FOV = v
	end, 60, 600, 20)
	y = y + 22 + 4
	local speedRefresh = stepper(y, function(v)
		return string.format("Speed  %.1fx", v)
	end, function()
		return CFG.Speed
	end, function(v)
		CFG.Speed = math.floor(v * 10 + 0.5) / 10
	end, 0.5, 2, 0.1)

	-- ---------------------------------------------------------
	-- drawing helpers
	-- ---------------------------------------------------------
	local function line(parent, a, b, color, thick, z, transp)
		local d = b - a
		local len = d.Magnitude
		if len < 0.5 then
			return
		end
		mk("Frame", {
			BackgroundColor3 = color, BackgroundTransparency = transp or 0, BorderSizePixel = 0, Active = false,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2),
			Size = UDim2.fromOffset(len + 0.5, thick), Rotation = math.deg(math.atan2(d.Y, d.X)), ZIndex = z,
		}, parent)
	end

	local function mouseInArea()
		local m = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
		return m - area.AbsolutePosition
	end

	-- ---------------------------------------------------------
	-- the profile: everything learned from the 25 paths
	-- ---------------------------------------------------------
	local function posAt(samples, t)
		local cnt = #samples
		if t <= samples[1].t then
			return samples[1].p
		end
		for i = 2, cnt do
			local b = samples[i]
			if t <= b.t then
				local a = samples[i - 1]
				local span = b.t - a.t
				local f = span > 0 and (t - a.t) / span or 1
				return a.p:Lerp(b.p, f)
			end
		end
		return samples[cnt].p
	end

	local function avg(list, default)
		if #list == 0 then
			return default
		end
		local s = 0
		for _, v in ipairs(list) do
			s = s + v
		end
		return s / #list
	end

	local function computeProfile(list)
		local reacts, mts, ids, arcs, osAmts, tremors, misses = {}, {}, {}, {}, {}, {}, {}
		local curveSum = {}
		for k = 0, 10 do
			curveSum[k] = 0
		end
		local valid, signPos, osCount = 0, 0, 0

		for _, tr in ipairs(list) do
			local v = tr.target - tr.start
			local D = v.Magnitude
			local smp = tr.samples
			if D >= 50 and #smp >= 4 then
				valid = valid + 1
				local dir = v.Unit
				local perp = Vector2.new(-dir.Y, dir.X)

				-- reaction: when the mouse first left the start point
				local t0 = tr.time
				for _, s in ipairs(smp) do
					if (s.p - tr.start).Magnitude >= 4 then
						t0 = s.t
						break
					end
				end
				t0 = math.clamp(t0, 0.1, math.max(tr.time - 0.05, 0.1))
				reacts[#reacts + 1] = t0
				local mt = math.max(tr.time - t0, 0.05)
				mts[#mts + 1] = mt
				ids[#ids + 1] = math.log(D / DOT + 1, 2)

				-- how far along the straight line / how far to the side, over the whole move
				local umax, lmax, lsign = 0, 0, 1
				for _, s in ipairs(smp) do
					if s.t >= t0 then
						local d = s.p - tr.start
						local u = d:Dot(dir) / D
						local l = d:Dot(perp)
						if u > umax then
							umax = u
						end
						if math.abs(l) > lmax then
							lmax = math.abs(l)
							lsign = l >= 0 and 1 or -1
						end
					end
				end
				arcs[#arcs + 1] = lmax / D
				if lsign > 0 then
					signPos = signPos + 1
				end
				if umax - 1 > 0.03 then
					osCount = osCount + 1
					osAmts[#osAmts + 1] = math.min(umax - 1, 0.25)
				end

				-- progress along the line at 11 equal moments of the move (the speed curve)
				for k = 0, 10 do
					local pk = posAt(smp, t0 + (tr.time - t0) * k / 10)
					curveSum[k] = curveSum[k] + (pk - tr.start):Dot(dir) / D
				end

				-- tremor: sideways wobble that is not part of the curve
				local sum, cnt = 0, 0
				for i = 2, #smp - 1 do
					if smp[i].t >= t0 then
						local r = smp[i].p - (smp[i - 1].p + smp[i + 1].p) * 0.5
						sum = sum + math.abs(r:Dot(perp))
						cnt = cnt + 1
					end
				end
				if cnt > 0 then
					tremors[#tremors + 1] = sum / cnt * 0.5
				end
			end
			misses[#misses + 1] = (tr.click - tr.target).Magnitude
		end

		local prof = { trials = #list, valid = valid }

		-- speed curve c[0..10]: 0 at the start of the move, 1 at the end
		local curve = {}
		local c0, c10 = 0, 1
		if valid > 0 then
			c0, c10 = curveSum[0] / valid, curveSum[10] / valid
		end
		if valid >= 5 and c10 - c0 > 0.3 then
			for k = 0, 10 do
				local c = (curveSum[k] / valid - c0) / (c10 - c0)
				curve[k] = math.clamp(c, 0, 1)
				if k > 0 and curve[k] < curve[k - 1] then
					curve[k] = curve[k - 1]
				end
			end
			curve[0], curve[10] = 0, 1
		else
			for k = 0, 10 do
				local x = k / 10
				curve[k] = 3 * x * x - 2 * x * x * x
			end
		end
		prof.curve = curve

		prof.reaction = math.clamp(avg(reacts, 0.22), 0.1, 0.8)

		-- move time = a + b * log2(distance / width + 1)  (Fitts' law), fitted to your moves
		local mtAvg, idAvg = avg(mts, 0.35), avg(ids, 2)
		local a, b = 0.1, (mtAvg - 0.1) / math.max(idAvg, 0.5)
		if valid >= 8 then
			local cov, var = 0, 0
			for i = 1, #ids do
				cov = cov + (ids[i] - idAvg) * (mts[i] - mtAvg)
				var = var + (ids[i] - idAvg) ^ 2
			end
			if var > 0.05 then
				local bb = cov / var
				if bb > 0.03 and bb < 0.4 then
					b = bb
					a = mtAvg - bb * idAvg
				end
			end
		end
		prof.a = math.clamp(a, 0, 0.3)
		prof.b = math.clamp(b, 0.03, 0.4)

		prof.arc = math.clamp(avg(arcs, 0.05), 0, 0.3)
		prof.signBias = valid > 0 and math.clamp(signPos / valid, 0.15, 0.85) or 0.5
		prof.osProb = valid > 0 and (osCount / valid) or 0.1
		prof.osAmt = avg(osAmts, 0.05)
		prof.tremor = math.clamp(avg(tremors, 0.6), 0, 2.5)
		prof.miss = math.clamp(avg(misses, 5), 1, 20)
		return prof
	end

	local function refreshStats()
		if not Profile then
			statsLbl.Text = "No profile yet. Hit " .. TRIALS .. " dots and the aimbot learns how you move."
			return
		end
		statsLbl.Text = string.format(
			"reaction %d ms   move %.2f + %.2f * ID s\narc %.1f%%   overshoot %d%% (%.1f%%)\ntremor %.2f px   miss %.1f px   (%d moves)",
			math.floor(Profile.reaction * 1000 + 0.5), Profile.a, Profile.b, Profile.arc * 100,
			math.floor(Profile.osProb * 100 + 0.5), Profile.osAmt * 100, Profile.tremor, Profile.miss, Profile.valid
		)
	end

	-- ---------------------------------------------------------
	-- trainer
	-- ---------------------------------------------------------
	local data = {}
	local state = { pending = true, active = false, samples = {}, startPos = Vector2.zero, dotPos = Vector2.zero, spawnT = 0, prev = nil }

	local function updateCounter()
		countLbl.Text = #data .. " / " .. TRIALS
		barFill.Size = UDim2.new(math.clamp(#data / TRIALS, 0, 1), 0, 1, 0)
	end

	local function clearPaths()
		for _, c in ipairs(pathsHolder:GetChildren()) do
			c:Destroy()
		end
	end

	local function drawPaths()
		clearPaths()
		for _, tr in ipairs(data) do
			local last = nil
			for i, s in ipairs(tr.samples) do
				if not last or (s.p - last).Magnitude >= 3 or i == #tr.samples then
					if last then
						line(pathsHolder, last, s.p, GREEN, 2, 4, 0.15)
					end
					last = s.p
				end
			end
			local mark = mk("Frame", {
				BackgroundColor3 = TEXT_ON, BackgroundTransparency = 0.3, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(tr.target.X, tr.target.Y), Size = UDim2.fromOffset(5, 5), ZIndex = 5, Active = false,
			}, pathsHolder)
			mk("UICorner", { CornerRadius = UDim.new(1, 0) }, mark)
		end
	end

	local function finish()
		state.active = false
		dot.Visible = false
		marker.Visible = false
		caption.Text = "Done. Your paths in green. Press Q for the aimbot."
		caption.TextColor3 = GREEN
		drawPaths()
		pathsHolder.Visible = showPaths
		Profile = computeProfile(data)
		if genv then
			genv.Y1_AIM_PROFILE = Profile
		end
		refreshStats()
	end

	local function spawnDot()
		local aw, ah = area.AbsoluteSize.X, area.AbsoluteSize.Y
		local pos
		for _ = 1, 30 do
			local c = Vector2.new(math.random(DOT, math.max(DOT + 1, aw - DOT)), math.random(DOT, math.max(DOT + 1, ah - DOT)))
			pos = c
			if not state.prev or (c - state.prev).Magnitude >= 90 then
				break
			end
		end
		dot.Position = UDim2.fromOffset(pos.X, pos.Y)
		dot.Visible = true
		dotScale.Scale = 0.4
		TweenService:Create(dotScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

		state.dotPos = pos
		state.spawnT = os.clock()
		state.startPos = mouseInArea()
		state.samples = { { t = 0, p = state.startPos } }
		state.active = true
		state.pending = false
	end

	dot.MouseButton1Down:Connect(function()
		if not state.active then
			return
		end
		local t = os.clock() - state.spawnT
		local p = mouseInArea()
		state.samples[#state.samples + 1] = { t = t, p = p }
		data[#data + 1] = { samples = state.samples, start = state.startPos, target = state.dotPos, time = t, click = p }
		state.prev = state.dotPos
		state.active = false
		updateCounter()
		if #data >= TRIALS then
			finish()
		else
			spawnDot()
		end
	end)

	local function restart()
		data = {}
		clearPaths()
		Profile = nil
		if genv then
			genv.Y1_AIM_PROFILE = nil
		end
		CFG.Enabled = false
		aimBtn.set(false)
		aimBtn.setText("Aimbot: OFF  [Q]")
		state.prev = nil
		state.active = false
		state.pending = true
		dot.Visible = false
		caption.Text = "Click the dot"
		caption.TextColor3 = TEXT_OFF
		updateCounter()
		refreshStats()
	end

	restartBtn.btn.MouseButton1Click:Connect(restart)
	pathsBtn.btn.MouseButton1Click:Connect(function()
		showPaths = not showPaths
		pathsHolder.Visible = showPaths
		pathsBtn.set(showPaths)
		pathsBtn.setText(showPaths and "Paths: on" or "Paths: off")
	end)

	-- ---------------------------------------------------------
	-- aimbot
	-- ---------------------------------------------------------
	local plan = nil
	local acc = Vector2.zero
	local flashUntil = 0

	local function moveMouse(dx, dy)
		if typeof(mousemoverel) == "function" then
			pcall(mousemoverel, dx, dy)
		end
	end

	local function setEnabled(on)
		if on and not Profile then
			statsLbl.Text = "Train first: hit all " .. TRIALS .. " dots, then press Q."
			flashUntil = os.clock() + 2.5
			return
		end
		if on and typeof(mousemoverel) ~= "function" then
			statsLbl.Text = "This executor has no mousemoverel, so the aimbot cannot move the mouse."
			flashUntil = os.clock() + 3
			return
		end
		CFG.Enabled = on
		plan = nil
		acc = Vector2.zero
		aimBtn.set(on)
		aimBtn.setText(on and "Aimbot: ON  [Q]" or "Aimbot: OFF  [Q]")
	end

	aimBtn.btn.MouseButton1Click:Connect(function()
		setEnabled(not CFG.Enabled)
	end)
	teamBtn.set(CFG.TeamCheck)
	teamBtn.btn.MouseButton1Click:Connect(function()
		CFG.TeamCheck = not CFG.TeamCheck
		teamBtn.set(CFG.TeamCheck)
	end)
	partBtn.btn.MouseButton1Click:Connect(function()
		CFG.AimPart = (CFG.AimPart == "Head") and "HumanoidRootPart" or "Head"
		partBtn.setText(CFG.AimPart == "Head" and "Aim: Head" or "Aim: Body")
	end)

	connect(UserInputService.InputBegan, function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == CFG.Key then
			setEnabled(not CFG.Enabled)
		end
	end)

	local function sameTeam(p)
		if not CFG.TeamCheck then
			return false
		end
		if p.Team ~= nil and localPlayer.Team ~= nil then
			return p.Team == localPlayer.Team
		end
		return false
	end

	local function targetPart(p)
		local char = p.Character
		if not char then
			return nil
		end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then
			return nil
		end
		return char:FindFirstChild(CFG.AimPart) or char:FindFirstChild("HumanoidRootPart")
	end

	local function screenOf(p, cam)
		local part = targetPart(p)
		if not part then
			return nil
		end
		local sp = cam:WorldToViewportPoint(part.Position)
		if sp.Z <= 0 then
			return nil
		end
		return Vector2.new(sp.X, sp.Y)
	end

	local function cursorPos(cam)
		if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
			return cam.ViewportSize / 2
		end
		return UserInputService:GetMouseLocation()
	end

	local function pickTarget(cam, cursor)
		local best, bestPos, bestD = nil, nil, nil
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= localPlayer and not sameTeam(p) then
				local pos = screenOf(p, cam)
				if pos then
					local d = (pos - cursor).Magnitude
					if d <= CFG.FOV and (not bestD or d < bestD) then
						best, bestPos, bestD = p, pos, d
					end
				end
			end
		end
		return best, bestPos
	end

	local function sOf(p)
		local c = Profile.curve
		p = math.clamp(p, 0, 1)
		local x = p * 10
		local i = math.floor(x)
		if i >= 10 then
			return c[10]
		end
		return c[i] + (c[i + 1] - c[i]) * (x - i)
	end

	local function bumpOf(p)
		return math.sin(math.pi * math.clamp((p - 0.6) / 0.4, 0, 1))
	end

	local function newPlan(target, pos, cursor)
		local e = pos - cursor
		local D0 = e.Magnitude
		local dir = D0 > 0.001 and e.Unit or Vector2.new(1, 0)
		local rnd = math.random
		local id = math.log(D0 / 24 + 1, 2)
		local mt = (Profile.a + Profile.b * id) * (0.9 + 0.2 * rnd()) / math.max(CFG.Speed, 0.1)
		local ang = rnd() * math.pi * 2
		local missR = Profile.miss * 0.6 * math.sqrt(rnd())
		return {
			target = target, t0 = os.clock(), delay = Profile.reaction * (0.8 + 0.4 * rnd()),
			dur = math.clamp(mt, 0.08, 1.2), D0 = D0, dir = dir, perp = Vector2.new(-dir.Y, dir.X),
			arc = Profile.arc * (0.5 + rnd()), sign = (rnd() < Profile.signBias) and 1 or -1,
			osD = (rnd() < Profile.osProb) and (Profile.osAmt * D0 * (0.6 + 0.8 * rnd())) or 0,
			off = Vector2.new(math.cos(ang), math.sin(ang)) * missR,
			remPrev = 1, Lprev = 0, bumpPrev = 0, stage = 1,
			seedA = rnd() * 50 + 0.37, seedB = rnd() * 50 + 0.71,
		}
	end

	local function aimStep(dt)
		if not CFG.Enabled or not Profile then
			plan = nil
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		local cam = Workspace.CurrentCamera
		if not cam then
			return
		end
		local cursor = cursorPos(cam)

		local aim = nil
		if plan then
			aim = screenOf(plan.target, cam)
			if not aim or (aim - cursor).Magnitude > CFG.FOV * 1.6 then
				plan = nil
			end
		end
		if not plan then
			local target, pos = pickTarget(cam, cursor)
			if not target then
				return
			end
			plan = newPlan(target, pos, cursor)
			aim = pos
		end

		local e = aim + plan.off - cursor
		local now = os.clock() - plan.t0
		if now < plan.delay then
			return
		end

		local move = Vector2.zero
		if plan.stage == 1 then
			local p = math.clamp((now - plan.delay) / plan.dur, 0, 1)
			local rem = 1 - sOf(p)
			local g = (plan.remPrev > 0.001) and (rem / plan.remPrev) or 0
			move = e * (1 - g)
			local L = plan.sign * plan.arc * plan.D0 * math.sin(math.pi * p)
			move = move + plan.perp * (L - plan.Lprev)
			local bump = bumpOf(p)
			move = move + plan.dir * (plan.osD * (bump - plan.bumpPrev))
			plan.remPrev, plan.Lprev, plan.bumpPrev = math.max(rem, 0), L, bump
			if p >= 1 then
				plan.stage = 2
			end
		else
			if e.Magnitude > 2 then
				move = e * math.clamp(dt * 9, 0, 1)
			end
		end

		local tt = os.clock()
		move = move + Vector2.new(math.noise(tt * 7, plan.seedA, 0), math.noise(tt * 7, plan.seedB, 1)) * Profile.tremor * 0.9

		acc = acc + move
		local ix = acc.X >= 0 and math.floor(acc.X) or math.ceil(acc.X)
		local iy = acc.Y >= 0 and math.floor(acc.Y) or math.ceil(acc.Y)
		if ix ~= 0 or iy ~= 0 then
			acc = acc - Vector2.new(ix, iy)
			moveMouse(ix, iy)
		end
	end

	-- ---------------------------------------------------------
	-- one loop: trainer sampling + aimbot
	-- ---------------------------------------------------------
	local failed = false
	connect(RunService.RenderStepped, function(dt)
		local ok, err = pcall(function()
			local shown = isShown(area)

			if shown and state.pending and #data < TRIALS then
				spawnDot()
			end

			if shown then
				local p = mouseInArea()
				local inside = p.X >= 0 and p.Y >= 0 and p.X <= area.AbsoluteSize.X and p.Y <= area.AbsoluteSize.Y
				marker.Visible = inside and (state.active or #data < TRIALS)
				marker.Position = UDim2.fromOffset(p.X, p.Y)

				if state.active then
					local t = os.clock() - state.spawnT
					local last = state.samples[#state.samples]
					if (p - last.p).Magnitude >= 1 or t - last.t >= 0.1 then
						state.samples[#state.samples + 1] = { t = t, p = p }
					end
				end
			end

			if flashUntil > 0 and os.clock() > flashUntil then
				flashUntil = 0
				refreshStats()
			end

			aimStep(dt)
		end)
		if not ok and not failed then
			failed = true
			warn("[aim] " .. tostring(err))
		end
	end)

	updateCounter()
	refreshStats()
	if Profile then
		caption.Text = "Profile loaded from this session. Restart to retrain."
	end

	return {
		Unload = function()
			CFG.Enabled = false
			plan = nil
			for _, c in ipairs(conns) do
				pcall(function()
					c:Disconnect()
				end)
			end
			conns = {}
			if genv and genv.Y1_AIM == CFG then
				genv.Y1_AIM = nil
			end
		end,
	}
end

return Module
