-- tabs/combat/aim.lua  (repo: rreruinz/why148modulesset, path: tabs/combat/aim.lua)
-- Roblox Lua. Built into the left "Aim" box of the Combat tab by combat.lua (ctx.Load("tabs/combat/aim.lua")).
--
-- 1) TRAINER: a grid with one big dot that spawns at random places. Your mouse is tracked from the moment the
--    dot appears until you click it. Do that 25 times. Then every path you made is drawn as a green line.
-- 2) PROFILE: it keeps your 25 REAL moves (as shapes) and learns your reaction time, Fitts' law timing,
--    top speed, tremor and how far from the center you click. It is saved to y1_aim_profile.json and loaded
--    again next time.
-- 3) AIMBOT (Q toggles it). v2, built to look like a hand and not like a script:
--      * a reaction delay (sometimes a bit longer), then the move is a REPLAY of one of your own recorded moves,
--        stretched to the new distance and direction. Your real speed changes, curves, hesitations, overshoots
--        and endpoint miss come with it. Every move uses a different one of your moves, slightly varied.
--      * the replay is measured against the target, so it follows a moving target, and it learns the mouse gain
--        (screen px per mouse px) by itself, so it works with any sensitivity.
--      * after arriving it does NOT lock on. It holds like a hand does: the aim point wanders around the center,
--        and every ~0.1-0.3 s it decides, with some noise, whether it is off enough to correct. A correction is a
--        short smooth burst that covers about 70-95% of the error, so it lands a little short, then corrects again.
--      * a hard speed limit from your own top speed, small tremor, short pauses, and a delay after a kill.
--
-- build(page, ctx): ctx = { Make, Theme, Load, Width, Height, NoDragTag }
-- Live settings:  getgenv().Y1_AIM.Key = Enum.KeyCode.E   .FOV = 200   .Speed = 1.2   .Human = 1.5
--                 .TeamCheck = false   .AimPart = "Head" or "HumanoidRootPart"   .Enabled = true / false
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
	local HttpService = game:GetService("HttpService")
	local Workspace = game:GetService("Workspace")
	local localPlayer = Players.LocalPlayer
	local NO_DRAG = ctx.NoDragTag or "HubNoDrag"

	local W, H = ctx.Width, ctx.Height
	local TRIALS = 25
	local DOT = 34 -- diameter of the target dot in px
	local GRID = 22 -- grid cell size in px
	local FILE = "y1_aim_profile.json"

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
		Human = 1, -- how much wander / noise / variation (0.5 = steadier, 2 = sloppier)
	}
	if genv then
		genv.Y1_AIM = CFG
	end

	local Profile = genv and genv.Y1_AIM_PROFILE or nil
	local loadedFromFile = false
	if not Profile then
		pcall(function()
			if typeof(isfile) == "function" and typeof(readfile) == "function" and isfile(FILE) then
				local p = HttpService:JSONDecode(readfile(FILE))
				if type(p) == "table" and type(p.templates) == "table" and #p.templates > 0 and type(p.reaction) == "number" then
					Profile = p
					loadedFromFile = true
				end
			end
		end)
	end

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
	local areaH = math.max(130, H - 264)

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
	local showPaths = true
	local restartBtn = button("Restart", 0, y, half, 22, function() end)
	local pathsBtn = button("Paths: on", half + 6, y, W - half - 6, 22, function() end)
	pathsBtn.set(true)
	y = y + 22 + 6

	local statsLbl = label("", 0, y, W, 50, TEXT_OFF, Enum.TextXAlignment.Left, 11)
	statsLbl.TextWrapped = true
	statsLbl.TextYAlignment = Enum.TextYAlignment.Top
	y = y + 50 + 6

	label("Aimbot (humanized)", 0, y, W, 14, TEXT_ON, Enum.TextXAlignment.Left, 12)
	y = y + 14 + 4

	local aimBtn = button("Aimbot: OFF  [Q]", 0, y, W, 22, function() end)
	y = y + 22 + 4

	local teamBtn = button("Team check", 0, y, half, 22, function() end)
	local partBtn = button("Aim: Head", half + 6, y, W - half - 6, 22, function() end)
	y = y + 22 + 4

	local function stepper(yy, fmt, get, set, lo, hi, step)
		local lbl = label("", 26, yy, W - 52, 22, TEXT_OFF, Enum.TextXAlignment.Center, 12)
		local function refresh()
			lbl.Text = fmt(get())
		end
		local function snap(v)
			return math.clamp(math.floor(v / step + 0.5) * step, lo, hi)
		end
		button("-", 0, yy, 22, 22, function()
			set(snap(get() - step))
			refresh()
		end)
		button("+", W - 22, yy, 22, 22, function()
			set(snap(get() + step))
			refresh()
		end)
		refresh()
	end

	stepper(y, function(v)
		return string.format("FOV  %d px", v)
	end, function()
		return CFG.FOV
	end, function(v)
		CFG.FOV = v
	end, 60, 600, 20)
	y = y + 22 + 4
	stepper(y, function(v)
		return string.format("Speed  %.1fx", v)
	end, function()
		return CFG.Speed
	end, function(v)
		CFG.Speed = v
	end, 0.5, 2, 0.1)
	y = y + 22 + 4
	stepper(y, function(v)
		return string.format("Human  %.1fx", v)
	end, function()
		return CFG.Human
	end, function(v)
		CFG.Human = v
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
		local reacts, mts, ids, arcs, osAmts, tremors, misses, peaks = {}, {}, {}, {}, {}, {}, {}, {}
		local templates = {}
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
				mts[#mts + 1] = math.max(tr.time - t0, 0.05)
				ids[#ids + 1] = math.log(D / DOT + 1, 2)

				-- the move itself, as a shape: time since the move started, progress along the line (u) and
				-- sideways (l), both as a fraction of the distance. This is what the aimbot replays.
				local pts, base = {}, nil
				local umax, lmax, lsign = 0, 0, 1
				for _, s in ipairs(smp) do
					if s.t >= t0 then
						base = base or s.t
						local d = s.p - tr.start
						local u, l = d:Dot(dir) / D, d:Dot(perp) / D
						pts[#pts + 1] = { s.t - base, u, l }
						if u > umax then
							umax = u
						end
						if math.abs(l) > lmax then
							lmax = math.abs(l)
							lsign = l >= 0 and 1 or -1
						end
					end
				end
				if #pts >= 3 and pts[#pts][1] > 0.04 then
					templates[#templates + 1] = { D = D, T = pts[#pts][1], pts = pts }
				end
				arcs[#arcs + 1] = lmax
				if lsign > 0 then
					signPos = signPos + 1
				end
				if umax - 1 > 0.03 then
					osCount = osCount + 1
					osAmts[#osAmts + 1] = math.min(umax - 1, 0.25)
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

				-- top speed: the fastest stretch of at least 60 ms
				local peak = 0
				for i = 1, #smp do
					if smp[i].t >= t0 then
						for j = i + 1, #smp do
							local dtj = smp[j].t - smp[i].t
							if dtj >= 0.06 then
								local sp = (smp[j].p - smp[i].p).Magnitude / dtj
								if sp > peak then
									peak = sp
								end
								break
							end
						end
					end
				end
				peaks[#peaks + 1] = peak
			end
			misses[#misses + 1] = (tr.click - tr.target).Magnitude
		end

		local prof = { trials = #list, valid = valid, templates = templates }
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
		prof.peak = math.clamp(avg(peaks, 1500) * 1.3, 500, 8000)
		return prof
	end

	local function refreshStats()
		if not Profile then
			statsLbl.Text = "No profile yet. Hit " .. TRIALS .. " dots and the aimbot learns how you move."
			return
		end
		statsLbl.Text = string.format(
			"reaction %d ms   move %.2f + %.2f * ID s\ntop speed %d px/s   arc %.1f%%   overshoot %d%%\ntremor %.2f px   miss %.1f px   (%d moves kept)",
			math.floor(Profile.reaction * 1000 + 0.5), Profile.a, Profile.b, math.floor(Profile.peak + 0.5), Profile.arc * 100,
			math.floor(Profile.osProb * 100 + 0.5), Profile.tremor, Profile.miss, #Profile.templates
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
		pcall(function()
			if typeof(writefile) == "function" then
				writefile(FILE, HttpService:JSONEncode(Profile))
			end
		end)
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

	-- ---------------------------------------------------------
	-- aimbot
	-- ---------------------------------------------------------
	local plan = nil
	local acc = Vector2.zero
	local gainK, gainNum, gainDen = 1, 0, 0 -- screen px the view moves per mouse px (learned while moving)
	local lastApplied, ePrev = Vector2.zero, nil
	local idleUntil, flashUntil = 0, 0
	local lastTemplate = nil

	local function gauss()
		return math.sqrt(-2 * math.log(math.max(math.random(), 1e-6))) * math.cos(2 * math.pi * math.random())
	end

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
		ePrev, lastApplied = nil, Vector2.zero
		aimBtn.set(on)
		aimBtn.setText(on and "Aimbot: ON  [Q]" or "Aimbot: OFF  [Q]")
	end

	local function restart()
		data = {}
		clearPaths()
		Profile = nil
		if genv then
			genv.Y1_AIM_PROFILE = nil
		end
		pcall(function()
			if typeof(isfile) == "function" and typeof(delfile) == "function" and isfile(FILE) then
				delfile(FILE)
			end
		end)
		CFG.Enabled = false
		plan = nil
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

	-- a move that did not come from the trainer: minimum-jerk shape, used only if no recorded move exists
	local function synthTemplate()
		local pts = {}
		for i = 0, 20 do
			local x = i / 20
			pts[#pts + 1] = { x * 0.3, 10 * x ^ 3 - 15 * x ^ 4 + 6 * x ^ 5, 0.04 * math.sin(math.pi * x) }
		end
		return { D = 200, T = 0.3, pts = pts }
	end

	-- one of YOUR recorded moves, picked at random from the ones closest in distance (never the same twice in a row)
	local function pickTemplate(D0)
		local list = Profile.templates
		if type(list) ~= "table" or #list == 0 then
			return synthTemplate()
		end
		local ranked = {}
		for i, tm in ipairs(list) do
			ranked[i] = { tm = tm, d = math.abs(math.log(math.max(tm.D, 1) / math.max(D0, 1))) }
		end
		table.sort(ranked, function(a, b)
			return a.d < b.d
		end)
		local cnt = math.min(6, #ranked)
		local idx = math.random(1, cnt)
		if cnt > 1 and ranked[idx].tm == lastTemplate then
			idx = idx % cnt + 1
		end
		lastTemplate = ranked[idx].tm
		return lastTemplate
	end

	local function sampleTemplate(tm, tau)
		local pts = tm.pts
		if tau <= 0 then
			return pts[1][2], pts[1][3]
		end
		for i = 2, #pts do
			local b = pts[i]
			if tau <= b[1] then
				local a = pts[i - 1]
				local span = b[1] - a[1]
				local f = span > 0 and (tau - a[1]) / span or 1
				return a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f
			end
		end
		local last = pts[#pts]
		return last[2], last[3]
	end

	local function fitts(D)
		return Profile.a + Profile.b * math.log(D / 24 + 1, 2)
	end

	local function newPlan(target, pos, cursor)
		local rnd = math.random
		local Hm = CFG.Human
		local D0 = math.max((pos - cursor).Magnitude, 8)
		local tm = pickTemplate(D0)

		-- how long the move takes: your Fitts' law time for this distance, with the pace of the recorded move
		local own = math.max(fitts(math.max(tm.D, 1)), 0.05)
		local want = fitts(D0) * (0.85 + 0.3 * rnd()) * math.clamp(tm.T / own, 0.7, 1.4) ^ 0.5 / math.max(CFG.Speed, 0.1)
		local ts = math.clamp(want, 0.08, 1.5) / tm.T

		local delay = Profile.reaction * (0.75 + 0.5 * rnd())
		if rnd() < 0.4 then
			delay = delay + 0.05 + 0.1 * rnd() -- sometimes it takes a moment longer to react
		end

		local endErr = Vector2.zero
		if rnd() < 0.1 * Hm then -- now and then the move lands clearly off and has to be corrected
			local ang = rnd() * math.pi * 2
			endErr = Vector2.new(math.cos(ang), math.sin(ang)) * Profile.miss * (1.5 + 2 * rnd())
		end

		return {
			target = target, tm = tm, ts = ts, tStart = os.clock() + delay, applied = Vector2.zero,
			ls = (0.8 + 0.4 * rnd()) * ((rnd() < 0.12) and -1 or 1), endErr = endErr,
			drift = Vector2.new(gauss(), gauss()) * Profile.miss * 0.4 * Hm,
			stage = 1, burst = nil, nextDecision = 0,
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
		dt = math.min(dt, 0.05)
		local now = os.clock()
		if now < idleUntil then
			return
		end
		local Hm = CFG.Human
		local cursor = cursorPos(cam)

		-- the target: keep it while it is alive and near; when it is gone, wait a human moment before the next one
		local aimRaw = nil
		if plan then
			aimRaw = screenOf(plan.target, cam)
			if not aimRaw or (aimRaw - cursor).Magnitude > CFG.FOV * 1.6 then
				plan = nil
				idleUntil = now + 0.15 + math.random() * 0.25
				return
			end
		end
		if not plan then
			local target, pos = pickTarget(cam, cursor)
			if not target then
				return
			end
			plan = newPlan(target, pos, cursor)
			aimRaw = pos
			ePrev, lastApplied = nil, Vector2.zero
		end

		-- learn the mouse gain: how many screen px the aim point moved for the mouse px that were sent last frame
		local eRaw = aimRaw - cursor
		if ePrev and lastApplied.Magnitude >= 1.5 then
			gainNum = gainNum * 0.97 + (ePrev - eRaw):Dot(lastApplied)
			gainDen = gainDen * 0.97 + lastApplied:Dot(lastApplied)
			if gainDen > 60 then
				gainK = math.clamp(gainNum / gainDen, 0.15, 5)
			end
		end
		ePrev = eRaw

		-- the aim point is never held on the exact center: it wanders around it (slow random walk)
		local sigma = Profile.miss * 0.5 * Hm
		plan.drift = plan.drift + (-plan.drift / 0.7) * dt + Vector2.new(gauss(), gauss()) * sigma * math.sqrt(2 * dt / 0.7)

		local e = aimRaw + plan.drift - cursor
		if now < plan.tStart then
			return -- reacting
		end

		local moveScreen = Vector2.zero
		if plan.stage == 1 then
			-- replay one of your own moves, measured against the target as it is right now
			local tm = plan.tm
			local tau = (now - plan.tStart) / plan.ts
			local u, l = sampleTemplate(tm, tau)
			local etot = e + plan.applied * gainK -- the whole way from where the move started to the target
			local dn = etot.Magnitude
			if dn > 0.5 then
				local dirN = etot / dn
				local perpN = Vector2.new(-dirN.Y, dirN.X)
				local w = math.clamp(tau / tm.T, 0, 1)
				local desired = dirN * (u * dn) + perpN * (l * dn * plan.ls) + plan.endErr * (w * w)
				moveScreen = desired - plan.applied * gainK
			end
			if tau >= tm.T then
				plan.stage = 2
				plan.nextDecision = now + 0.05 + math.random() * 0.08
			end
		else
			-- holding: short smooth correction bursts, decided every ~0.1-0.3 s from a noisy look at the error
			if plan.burst then
				local b = plan.burst
				local tn = math.clamp((now - b.t0) / b.dur, 0, 1)
				local mj = tn * tn * tn * (10 - 15 * tn + 6 * tn * tn) -- minimum jerk
				moveScreen = b.vec * (mj - b.mj)
				b.mj = mj
				if tn >= 1 then
					plan.burst = nil
					plan.nextDecision = now + 0.06 + math.random() * 0.16
				end
			elseif now >= plan.nextDecision then
				local seen = e + Vector2.new(gauss(), gauss()) * (0.04 * e.Magnitude + Profile.miss * 0.15) * Hm
				local dz = (2 + Profile.miss * 0.35) * (0.7 + 0.6 * math.random())
				if seen.Magnitude > dz then
					local vec = seen * (0.7 + 0.25 * math.random()) -- covers most of it, lands a little short
					local dur = math.clamp(0.06 + 0.0012 * vec.Magnitude, 0.06, 0.2) / math.max(CFG.Speed, 0.1)
					plan.burst = { t0 = now, dur = dur, vec = vec, mj = 0 }
				else
					plan.nextDecision = now + 0.08 + math.random() * 0.14
					if math.random() < 0.04 then
						plan.nextDecision = plan.nextDecision + 0.2 + math.random() * 0.3 -- a short pause
					end
				end
			end
		end

		-- to mouse pixels, tremor, speed limit
		local move = moveScreen / gainK
		local tt = now
		move = move + Vector2.new(math.noise(tt * 8, plan.seedA, 0), math.noise(tt * 8, plan.seedB, 1)) * Profile.tremor * Hm * 0.9
		local cap = Profile.peak * dt * 1.2 * math.max(CFG.Speed, 1)
		if move.Magnitude > cap then
			move = move.Unit * cap
		end

		acc = acc + move
		local ix = acc.X >= 0 and math.floor(acc.X) or math.ceil(acc.X)
		local iy = acc.Y >= 0 and math.floor(acc.Y) or math.ceil(acc.Y)
		lastApplied = Vector2.new(ix, iy)
		if ix ~= 0 or iy ~= 0 then
			acc = acc - lastApplied
			plan.applied = plan.applied + lastApplied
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

			if shown and state.pending and #data < TRIALS and not Profile then
				spawnDot()
			end

			if shown then
				local p = mouseInArea()
				local inside = p.X >= 0 and p.Y >= 0 and p.X <= area.AbsoluteSize.X and p.Y <= area.AbsoluteSize.Y
				marker.Visible = inside and state.active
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
		state.pending = false
		caption.Text = loadedFromFile and "Profile loaded from file. Restart to retrain." or "Profile loaded. Restart to retrain."
		caption.TextColor3 = GREEN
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
