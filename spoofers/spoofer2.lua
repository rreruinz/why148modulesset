-- spoofer2.lua  (Y1 Misc > Extras > Quality Of Life: the Ping Spoofer)
-- ASCII only, conservative syntax (no += and no continue).
--
-- This is the old pingspoofer.lua with the look of the Extras page: a gradient square + name, the description under it,
-- then the Ping / Jitter / Speed inline sliders and the live readouts. No box, no pop-up, no three dots.
--
-- ONE METHOD: value override. Every place the ping is READ or DRAWN gets your number instead of the real one:
--   1) Performance Stats overlay (Esc > Settings): every Ping number in CoreGui is rewritten (text, graph, dot).
--   2) StatsItem:GetValue / GetValueString for "Data Ping" / "Ping" and Player:GetNetworkPing() (scripts).
-- It only changes what this client reports. It does not touch your real connection.
-- Needs CoreGui access (overlay) and hookmetamethod + newcclosure + getnamecallmethod (scripts); the box says which part
-- is not active.  Jitter: +/- 0..100 ms, random ups and drops. Speed: 1 (slow) .. 10 (fast) = how often it jumps.
--
-- Build signature: Spoofer.build(parent, T, H, ctx) -> { Root = frame, Box = settings box, Unload = fn }

local Spoofer = {}

function Spoofer.build(parent, T, H, ctx)
	local Players = game:GetService("Players")
	local UserInputService = game:GetService("UserInputService")
	local RunService = game:GetService("RunService")
	local TweenService = game:GetService("TweenService")
	local Stats = game:GetService("Stats")
	local player = Players.LocalPlayer

	local new, corner, stroke, label = H.new, H.corner, H.stroke, H.label
	local TITLE = "Ping Spoofer"

	local GREEN = Color3.fromRGB(52, 199, 120)
	local AMBER = Color3.fromRGB(232, 176, 70)

	---------------------------------------------------------------------
	-- stop an older copy
	---------------------------------------------------------------------
	local okEnv, genv = pcall(function()
		return getgenv()
	end)
	if okEnv and genv and genv.__Y1_PING_STOP then
		pcall(genv.__Y1_PING_STOP)
	end

	---------------------------------------------------------------------
	-- state
	---------------------------------------------------------------------
	local S = {
		on = false,
		ping = 150,        -- ms you want
		jitter = 25,       -- +/- ms wobble (max 100)
		jitterSpeed = 4,   -- 1 (slow) .. 10 (fast)
	}

	local running = true
	local conns = {}
	local shown = S.ping
	local jitterOff = 0

	-- shared with the hook: the hook is installed only once per game session, even if this module is rebuilt
	local shared = nil
	if okEnv and genv and type(genv.__Y1_PING_SHARED) == "table" then
		shared = genv.__Y1_PING_SHARED
	else
		shared = { on = false, shown = S.ping, reading = false, hooked = false, tried = false }
		if okEnv and genv then
			genv.__Y1_PING_SHARED = shared
		end
	end
	shared.on = false
	shared.shown = S.ping

	local canHook = (type(hookmetamethod) == "function") and (type(newcclosure) == "function")
		and (type(getnamecallmethod) == "function")

	-- the real ping in ms (read by this script, so the hook lets it through)
	local function readReal()
		shared.reading = true
		local ok, v = pcall(function()
			return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		shared.reading = false
		if ok and type(v) == "number" then
			return v
		end
		return 0
	end

	---------------------------------------------------------------------
	-- part 1: scripts (namecall hook)
	---------------------------------------------------------------------
	local function installHook()
		if shared.tried then
			return shared.hooked
		end
		shared.tried = true
		if not canHook then
			return false
		end
		local hookOld = nil
		local ok = pcall(function()
			hookOld = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
				if shared.on and not shared.reading then
					local method = getnamecallmethod()
					if method == "GetValue" or method == "GetValueString" or method == "GetNetworkPing" then
						local ours = false
						if type(checkcaller) == "function" then
							ours = checkcaller()
						end
						if not ours and typeof(self) == "Instance" then
							if method == "GetNetworkPing" then
								if self == player then
									return shared.shown / 1000
								end
							elseif self.ClassName == "StatsItem" then
								local n = self.Name
								if n == "Data Ping" or n == "Ping" then
									if method == "GetValue" then
										return shared.shown
									end
									return string.format("%.2f ms", shared.shown)
								end
							end
						end
					end
				end
				return hookOld(self, ...)
			end))
		end)
		shared.hooked = ok and hookOld ~= nil
		return shared.hooked
	end

	---------------------------------------------------------------------
	-- part 2: Performance Stats overlay (CoreGui text)
	---------------------------------------------------------------------
	local coreGui = nil
	pcall(function()
		coreGui = game:GetService("CoreGui")
	end)
	local coreOk = false
	if coreGui then
		coreOk = pcall(function()
			return #coreGui:GetChildren()
		end)
	end

	local labels = {}      -- [TextLabel] = { conn, busy }
	local labelCount = 0
	local dirty = true
	local lastScan = 0

	local function isTextObj(o)
		return o:IsA("TextLabel") or o:IsA("TextButton")
	end

	-- plain number text, e.g. "45", "45.12", "45 ms", "45.12ms"
	local function isNumberText(t)
		if type(t) ~= "string" then
			return false
		end
		return string.match(t, "^%s*%-?%d[%d%.,]*%s*[mM]?[sS]?%s*$") ~= nil
	end

	-- detail panel lines: "Current: 234 ms" and "Average: 236 ms" (Target is left alone)
	local function isStatLine(t)
		if type(t) ~= "string" then
			return false
		end
		local l = string.lower(t)
		return string.match(l, "^%s*current%s*:%s*%d") ~= nil or string.match(l, "^%s*average%s*:%s*%d") ~= nil
	end

	local function isCurrentLine(t)
		if type(t) ~= "string" then
			return false
		end
		return string.match(string.lower(t), "^%s*current%s*:") ~= nil
	end

	local function isPingTitle(t)
		if type(t) ~= "string" then
			return false
		end
		local l = string.lower(t)
		return string.match(l, "^%s*[%a ]*ping%s*:?%s*$") ~= nil
	end

	-- the same text with its first number replaced by ours (same decimals as the original)
	local function withValue(orig, v)
		local s, e = string.find(orig, "%d[%d%.]*")
		if not s then
			return orig
		end
		local numStr = string.sub(orig, s, e)
		local dec = 0
		local dot = string.find(numStr, ".", 1, true)
		if dot then
			dec = #numStr - dot
		end
		local out = string.format("%." .. tostring(dec) .. "f", math.max(0, v))
		return string.sub(orig, 1, s - 1) .. out .. string.sub(orig, e + 1)
	end

	local function paint(lbl)
		local rec = labels[lbl]
		if not rec or not S.on then
			return
		end
		local cur = lbl.Text
		local want = withValue(cur, shown)
		if want ~= cur then
			rec.busy = true
			lbl.Text = want
			rec.busy = false
		end
	end

	local function watch(lbl)
		if labels[lbl] then
			return
		end
		local rec = { busy = false }
		labels[lbl] = rec
		labelCount = labelCount + 1
		rec.conn = lbl:GetPropertyChangedSignal("Text"):Connect(function()
			if rec.busy then
				return
			end
			paint(lbl)
		end)
	end

	-- number labels inside a container, not counting "skip"
	local function numbersIn(container, skip)
		local out = {}
		local list = container:GetDescendants()
		for i = 1, #list do
			local d = list[i]
			if d ~= skip and isTextObj(d) and (isNumberText(d.Text) or isStatLine(d.Text)) then
				out[#out + 1] = d
			end
		end
		return out
	end

	-- graphs: PS_AnnotatedGraph > PS_BarFrame > Bar_0..Bar_N, each bar Position.Y = 1-h, Size.Y = h (h = value / axis top)
	local graphs = {}      -- [graphFrame] = { bars = {}, conns = {}, top = label, busy = false }
	local graphCount = 0
	local history = {}
	local histCol = {}   -- color each bar got when it was added (old bars keep theirs)
	local axisMax = 100
	local histAcc = 0
	local STEPS = { 100, 150, 200, 300, 400, 500, 750, 1000, 1500, 2000, 5000 }

	-- exact colors and thresholds from Roblox's own Performance Stats code (StatsUtils.GetColorForValue):
	--   value < 0.666 * target  -> green
	--   value < 1.333 * target  -> yellow (yellow-green)
	--   otherwise               -> orange-red
	local C_GOOD = Color3.new(126 / 255, 211 / 255, 33 / 255)
	local C_MID = Color3.new(209 / 255, 211 / 255, 33 / 255)
	local C_BAD = Color3.new(211 / 255, 88 / 255, 33 / 255)
	local PING_TARGET = 50

	local function graphColor(v)
		if v < 0.666 * PING_TARGET then
			return C_GOOD
		elseif v < 1.333 * PING_TARGET then
			return C_MID
		end
		return C_BAD
	end

	-- legend dot next to "Current:" follows the graph color
	local dots = {}   -- [obj] = { prop, orig, conn, busy }
	local dotCount = 0

	local function dotProp(o)
		if o:IsA("ImageLabel") or o:IsA("ImageButton") then
			return "ImageColor3"
		end
		return "BackgroundColor3"
	end

	local function paintDot(o)
		local rec = dots[o]
		if not rec or not S.on then
			return
		end
		local want = graphColor(shown)
		if o[rec.prop] ~= want then
			rec.busy = true
			o[rec.prop] = want
			rec.busy = false
		end
	end

	local function watchDot(o)
		if dots[o] then
			return
		end
		local prop = dotProp(o)
		local rec = { prop = prop, orig = o[prop], busy = false }
		dots[o] = rec
		dotCount = dotCount + 1
		rec.conn = o:GetPropertyChangedSignal(prop):Connect(function()
			if not rec.busy then
				paintDot(o)
			end
		end)
	end

	-- find the small dot sitting on the same row as a "Current:" label
	local function findDot(lbl)
		local c = lbl.Parent
		for _ = 1, 2 do
			if not c or c == coreGui then
				break
			end
			local ly = lbl.AbsolutePosition.Y
			local lh = lbl.AbsoluteSize.Y
			local found = false
			local list = c:GetDescendants()
			for i = 1, #list do
				local o = list[i]
				if o ~= lbl and o:IsA("GuiObject") and not isTextObj(o)
					and o.AbsoluteSize.X > 0 and o.AbsoluteSize.X <= 24
					and o.AbsoluteSize.Y > 0 and o.AbsoluteSize.Y <= 24 then
					local cy = o.AbsolutePosition.Y + o.AbsoluteSize.Y / 2
					if cy >= ly and cy <= ly + lh then
						watchDot(o)
						found = true
					end
				end
			end
			if found then
				return
			end
			c = c.Parent
		end
	end

	-- put the original colors back and stop watching
	local function clearDots()
		for o, rec in pairs(dots) do
			pcall(function()
				rec.conn:Disconnect()
			end)
			pcall(function()
				o[rec.prop] = rec.orig
			end)
			dots[o] = nil
		end
		dotCount = 0
	end

	local HIST_CAP = 240
	local maxBars = 20

	-- the axis follows only the bars you can see, so it drops back down once a spike scrolls out
	local function recalcAxis()
		local m = 0
		for i = math.max(1, #history - maxBars + 1), #history do
			if history[i] > m then
				m = history[i]
			end
		end
		local want = STEPS[#STEPS]
		for i = 1, #STEPS do
			if STEPS[i] >= m * 1.1 then
				want = STEPS[i]
				break
			end
		end
		axisMax = want
	end

	local function pushHistory()
		history[#history + 1] = shown
		histCol[#histCol + 1] = graphColor(shown)
		if #history > HIST_CAP then
			table.remove(history, 1)
			table.remove(histCol, 1)
		end
		recalcAxis()
	end

	-- fill the past with your REAL ping (small natural wobble) so the graph looks continuous
	local function prefillHistory(base)
		history = {}
		histCol = {}
		for i = 1, HIST_CAP do
			local v = math.max(1, base * (1 + (math.random() * 2 - 1) * 0.06))
			history[i] = v
			histCol[i] = graphColor(v)
		end
		recalcAxis()
	end

	local function paintGraph(g)
		local rec = graphs[g]
		if not rec or not S.on then
			return
		end
		rec.busy = true
		local bars = rec.bars
		local n = #bars
		for i = 1, n do
			local bar = bars[i]
			if bar.Parent then
				local idx = #history - (n - i)
				local v = history[idx]
				if v == nil then
					v = history[1] or shown
				end
				local col = histCol[idx]
				if col == nil then
					col = graphColor(v)
				end
				if bar.BackgroundColor3 ~= col then
					bar.BackgroundColor3 = col
				end
				local h = math.clamp(v / axisMax, 0, 1)
				if math.abs(bar.Size.Y.Scale - h) > 0.0005 then
					bar.Position = UDim2.new(bar.Position.X.Scale, bar.Position.X.Offset, 1 - h, 0)
					bar.Size = UDim2.new(bar.Size.X.Scale, bar.Size.X.Offset, h, 0)
				end
			end
		end
		if rec.top and rec.top.Parent then
			local want = string.format("%.2f", axisMax)
			if rec.top.Text ~= want then
				rec.top.Text = want
			end
		end
		rec.busy = false
	end

	local function watchGraph(g)
		if graphs[g] then
			return
		end
		local frame = g:FindFirstChild("PS_BarFrame")
		if not frame then
			return
		end
		local bars = {}
		local kids = frame:GetChildren()
		for i = 1, #kids do
			local n = string.match(kids[i].Name, "^Bar_(%d+)$")
			if n and kids[i]:IsA("GuiObject") then
				bars[#bars + 1] = { n = tonumber(n), o = kids[i] }
			end
		end
		if #bars == 0 then
			return
		end
		table.sort(bars, function(a, b)
			return a.n < b.n
		end)
		local list = {}
		for i = 1, #bars do
			list[i] = bars[i].o
		end
		if #list > maxBars then
			maxBars = #list
		end
		local rec = { bars = list, conns = {}, top = g:FindFirstChild("PS_TopAxisLabel"), busy = false }
		graphs[g] = rec
		graphCount = graphCount + 1
		for i = 1, #list do
			rec.conns[#rec.conns + 1] = list[i]:GetPropertyChangedSignal("Size"):Connect(function()
				if not rec.busy then
					paintGraph(g)
				end
			end)
		end
		if rec.top then
			rec.conns[#rec.conns + 1] = rec.top:GetPropertyChangedSignal("Text"):Connect(function()
				if not rec.busy then
					paintGraph(g)
				end
			end)
		end
	end

	-- the graph that belongs to a ping title label
	local function graphForTitle(d)
		if d.Name == "TitleLabel" then
			-- small panel: its graph is the next PS_AnnotatedGraph after the panel in the same row
			local panel = d.Parent
			local row = panel and panel.Parent
			if row then
				local kids = row:GetChildren()
				local seen = false
				for i = 1, #kids do
					if kids[i] == panel then
						seen = true
					elseif seen and kids[i].Name == "PS_AnnotatedGraph" then
						return kids[i]
					end
				end
			end
			return nil
		end
		-- detail view: the title sits in a Frame next to the big graph
		local box = d.Parent and d.Parent.Parent
		if box then
			return box:FindFirstChild("PS_AnnotatedGraph")
		end
		return nil
	end

	local function scan()
		if not coreOk then
			return
		end
		local list = coreGui:GetDescendants()
		for i = 1, #list do
			local d = list[i]
			if isTextObj(d) then
				local t = d.Text
				local picked = nil

				if isPingTitle(t) then
					local gf = graphForTitle(d)
					if gf then
						watchGraph(gf)
					end
					-- the value sits next to the title: widen the search level by level until numbers appear
					local c = d.Parent
					for _ = 1, 3 do
						if not c or c == coreGui then
							break
						end
						local nums = numbersIn(c, d)
						if #nums == 1 or #nums == 2 then
							picked = nums
							break
						elseif #nums > 2 then
							break
						end
						c = c.Parent
					end
				elseif string.match(string.lower(t), "^%s*[%a ]*ping[%a ]*%s*:?%s*%-?%d") then
					-- one label with both words and number: "Ping: 45 ms"
					picked = { d }
				end

				if picked then
					for j = 1, #picked do
						watch(picked[j])
						if isCurrentLine(picked[j].Text) then
							findDot(picked[j])
						end
					end
				end
			end
		end
	end

	local function clearGraphs()
		for g, rec in pairs(graphs) do
			for i = 1, #rec.conns do
				pcall(function()
					rec.conns[i]:Disconnect()
				end)
			end
			graphs[g] = nil
		end
		graphCount = 0
	end

	local function dropDead()
		for g, rec in pairs(graphs) do
			if not g.Parent then
				for i = 1, #rec.conns do
					pcall(function()
						rec.conns[i]:Disconnect()
					end)
				end
				graphs[g] = nil
				graphCount = graphCount - 1
			end
		end
		for lbl, rec in pairs(labels) do
			if not lbl.Parent then
				pcall(function()
					rec.conn:Disconnect()
				end)
				labels[lbl] = nil
				labelCount = labelCount - 1
			end
		end
		for o, rec in pairs(dots) do
			if not o.Parent then
				pcall(function()
					rec.conn:Disconnect()
				end)
				dots[o] = nil
				dotCount = dotCount - 1
			end
		end
	end

	local function clearLabels()
		clearGraphs()
		clearDots()
		for lbl, rec in pairs(labels) do
			pcall(function()
				rec.conn:Disconnect()
			end)
			labels[lbl] = nil
		end
		labelCount = 0
	end

	if coreOk then
		pcall(function()
			conns[#conns + 1] = coreGui.DescendantAdded:Connect(function()
				dirty = true
			end)
		end)
	end

	local function overlayStep(now)
		dropDead()
		if not S.on then
			return
		end
		if dirty or (now - lastScan) >= 1 then
			dirty = false
			lastScan = now
			pcall(scan)
		end
		for lbl, _ in pairs(labels) do
			paint(lbl)
		end
		for g, _ in pairs(graphs) do
			paintGraph(g)
		end
		for o, _ in pairs(dots) do
			paintDot(o)
		end
	end

	local function onEnabled()
		local r = readReal()
		if r > 0 then
			shown = r
		end
		shared.shown = shown
		prefillHistory(math.max(1, shown))
	end

	-- look: the same rows as the rest of the Extras page. A gradient square + name on top, the description right
	-- under the name, then inline sliders (name |bar| - value +). No header, no inset box, no rounded corners.
	local TextService = game:GetService("TextService")
	local WHITE = Color3.fromRGB(255, 255, 255)
	local C = {
		TEXT_IDLE = T.TEXT_IDLE or Color3.fromRGB(120, 120, 128),
		TEXT_HOVER = T.TEXT_HOVER or Color3.fromRGB(190, 190, 198),
		TEXT_ACTIVE = T.TEXT_ACTIVE or Color3.fromRGB(255, 255, 255),
		FACE_BOTTOM = T.FACE_BOTTOM or Color3.fromRGB(18, 18, 22),
		OUTLINE = T.OUTLINE or Color3.fromRGB(70, 70, 80),
		INNER_LINE = T.INNER_LINE or Color3.fromRGB(40, 40, 46),
	}
	local ROW_H = 20
	local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local function tw(obj, props)
		TweenService:Create(obj, FAST, props):Play()
	end

	local function textWidth(str)
		local ok, size = pcall(function()
			return TextService:GetTextSize(str, 12, Enum.Font.Gotham, Vector2.new(1000, 100))
		end)
		return math.ceil(ok and size.X or (#str * 7))
	end

	local holder = new("Frame", {
		Name = "SpooferHolder",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, parent)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, holder)
	local box = holder

	local orderN = 0
	local function nextOrder()
		orderN = orderN + 1
		return orderN
	end

	-- the row: gradient square + name
	local function makeToggleRow(title, onChange)
		local row = new("Frame", {
			Name = "Row", LayoutOrder = nextOrder(), Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1, BorderSizePixel = 0,
		}, holder)
		local hit = new("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
		}, row)
		local nameLbl = label(row, title, UDim2.fromOffset(20, 0), UDim2.new(1, -20, 1, 0), Enum.Font.Gotham, 12, C.TEXT_IDLE)
		nameLbl.ZIndex = 2

		local sq = new("TextButton", {
			AutoButtonColor = false, Text = "", Size = UDim2.fromOffset(12, 12), AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 0, 0.5, 0), BackgroundColor3 = C.FACE_BOTTOM, BorderSizePixel = 0, ZIndex = 2,
		}, row)
		local ln = new("UIStroke", { Color = C.INNER_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, sq)
		local fl = new("Frame", {
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3,
		}, sq)
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.TEXT_ACTIVE, C.TEXT_IDLE) }, fl)

		local isOn = false
		local function paint()
			tw(fl, { BackgroundTransparency = isOn and 0 or 1 })
			tw(ln, { Color = isOn and C.OUTLINE or C.INNER_LINE })
		end
		sq.MouseEnter:Connect(function()
			if not isOn then
				tw(ln, { Color = C.OUTLINE })
			end
		end)
		sq.MouseLeave:Connect(paint)
		sq.Activated:Connect(function()
			isOn = not isOn
			paint()
			tw(nameLbl, { TextColor3 = isOn and C.TEXT_ACTIVE or C.TEXT_IDLE })
			onChange(isOn)
		end)
		hit.MouseEnter:Connect(function()
			if not isOn then
				tw(nameLbl, { TextColor3 = C.TEXT_HOVER })
			end
		end)
		hit.MouseLeave:Connect(function()
			tw(nameLbl, { TextColor3 = isOn and C.TEXT_ACTIVE or C.TEXT_IDLE })
		end)
		return row
	end

	-- a wrapped line of small text. indent = how far it is pushed in (20 = lined up with the name)
	local function makeNote(text, indent, color)
		local wrap = new("Frame", {
			LayoutOrder = nextOrder(), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1, BorderSizePixel = 0,
		}, holder)
		new("UIPadding", { PaddingLeft = UDim.new(0, indent or 0) }, wrap)
		local n = label(wrap, text, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 0), Enum.Font.Gotham, 11, color or C.TEXT_IDLE)
		n.TextWrapped = true
		n.TextTruncate = Enum.TextTruncate.None
		n.TextYAlignment = Enum.TextYAlignment.Top
		n.AutomaticSize = Enum.AutomaticSize.Y
		return n
	end

	-- inline slider:  name |bar| - value +   Drag the bar, click - / + (hold to repeat) or click the number and type.
	-- When the row is too narrow for the bar next to the name, the bar drops to its own line.
	local sliderLabelW = math.max(textWidth("Ping"), textWidth("Jitter"), textWidth("Speed"))
	local dragSlider = nil
	local function makeSlider(name, minV, maxV, stepV, fmt, get, set)
		local row = new("Frame", {
			Name = name .. "Slider", LayoutOrder = nextOrder(), Size = UDim2.new(1, 0, 0, ROW_H),
			BackgroundTransparency = 1, BorderSizePixel = 0,
		}, holder)
		label(row, name, UDim2.fromOffset(0, 0), UDim2.fromOffset(sliderLabelW + 4, ROW_H), Enum.Font.Gotham, 12, C.TEXT_IDLE)
		local valBox = new("TextBox", {
			Text = "", ClearTextOnFocus = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			Position = UDim2.new(1, -56, 0, 0), Size = UDim2.fromOffset(44, ROW_H), Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = C.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Center,
		}, row)
		local track = new("Frame", { BackgroundColor3 = C.FACE_BOTTOM, BorderSizePixel = 0 }, row)
		new("UIStroke", { Color = C.OUTLINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, track)
		local fill = new("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, track)
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.TEXT_ACTIVE, C.TEXT_IDLE) }, fill)
		local hit = new("TextButton", {
			Text = "", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, -5), Size = UDim2.new(1, 0, 0, 18),
		}, track)

		local function shownText()
			return string.format(fmt, get())
		end
		local function refresh()
			fill.Size = UDim2.new(math.clamp((get() - minV) / (maxV - minV), 0, 1), 0, 1, 0)
			if not valBox:IsFocused() then
				valBox.Text = shownText()
			end
		end
		local function setValue(v)
			v = minV + math.floor((v - minV) / stepV + 0.5) * stepV
			set(math.clamp(v, minV, maxV))
			refresh()
		end
		valBox.Focused:Connect(function()
			valBox.Text = string.format("%g", get())
			valBox.TextColor3 = C.TEXT_ACTIVE
		end)
		valBox.FocusLost:Connect(function()
			local n = tonumber(string.match(valBox.Text, "-?%d+%.?%d*"))
			valBox.TextColor3 = C.TEXT_HOVER
			if n then
				setValue(n) -- clamped between min and max
			end
			valBox.Text = shownText()
			refresh()
		end)
		local function setFromX(px)
			local w = track.AbsoluteSize.X
			if w > 0 then
				setValue(minV + math.clamp((px - track.AbsolutePosition.X) / w, 0, 1) * (maxV - minV))
			end
		end
		hit.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragSlider = setFromX
				setFromX(input.Position.X)
			end
		end)

		local function stepButton(str, x, dir)
			local b = new("TextButton", {
				Text = str, AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.new(1, x, 0, 0),
				Size = UDim2.fromOffset(12, ROW_H), Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = C.TEXT_IDLE,
			}, row)
			local token = 0
			b.MouseEnter:Connect(function()
				b.TextColor3 = C.TEXT_HOVER
			end)
			b.MouseLeave:Connect(function()
				token = token + 1
				b.TextColor3 = C.TEXT_IDLE
			end)
			b.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					token = token + 1
					local mine = token
					setValue(get() + dir * stepV)
					task.spawn(function()
						task.wait(0.35)
						while running and token == mine do
							setValue(get() + dir * stepV)
							task.wait(0.05)
						end
					end)
				end
			end)
			b.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					token = token + 1
				end
			end)
		end
		stepButton("-", -68, -1)
		stepButton("+", -12, 1)

		local function layout()
			if row.AbsoluteSize.X < 200 then
				row.Size = UDim2.new(1, 0, 0, 34)
				track.Position = UDim2.new(0, 0, 0, 23)
				track.Size = UDim2.new(1, 0, 0, 8)
			else
				row.Size = UDim2.new(1, 0, 0, ROW_H)
				track.Position = UDim2.new(0, sliderLabelW + 8, 0, 6)
				track.Size = UDim2.new(1, -(sliderLabelW + 8 + 76), 0, 8)
			end
		end
		row:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
		layout()
		refresh()
	end
	conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
		if dragSlider and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			dragSlider(input.Position.X)
		end
	end)
	conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragSlider = nil
		end
	end)

	makeToggleRow(TITLE, function(on)
		S.on = on
		shared.on = on
		if on then
			onEnabled()
			installHook()
			dirty = true
		else
			clearLabels()
		end
	end)
	makeNote("Changes the ping this client reports (the Performance Stats overlay and scripts). Your real connection is not touched.", 20)

	makeSlider("Ping", 0, 1000, 5, "%d", function() return S.ping end, function(v) S.ping = v end)
	makeSlider("Jitter", 0, 100, 1, "%d", function() return S.jitter end, function(v) S.jitter = v end)
	makeSlider("Speed", 1, 10, 1, "%d", function() return S.jitterSpeed end, function(v) S.jitterSpeed = v end)

	local realLbl = makeNote("Real ping: -", 0)
	local shownLbl = makeNote("Shown ping: -", 0)
	-- (the old hook / overlay status lines are gone on purpose)
	local function statusLines()
	end

	local acc = 0
	local jacc = 0
	local jnext = 1
	local lastJitter = S.jitter
	conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
		if not running then
			return
		end
		jacc = jacc + dt
		-- speed 1 = about every 6s, speed 10 = about every 0.6s, with random variation in the gap
		if S.jitter ~= lastJitter then
			lastJitter = S.jitter
			jacc = jnext
		end
		if jacc >= jnext then
			jacc = 0
			local base = 6.6 - 0.6 * math.max(1, S.jitterSpeed)
			jnext = base * (0.4 + math.random() * 1.2)
			jitterOff = (math.random() * 2 - 1) * S.jitter
		end
		local target = math.max(0, S.ping + jitterOff)
		-- fast snap (about a tenth of a second) so changes read as ups and drops, not smooth slides
		shown = shown + (target - shown) * math.min(1, dt * 20)
		shared.shown = shown

		histAcc = histAcc + dt
		if histAcc >= 0.5 then
			histAcc = 0
			pushHistory()
		end
		overlayStep(os.clock())

		acc = acc + dt
		if acc >= 0.25 then
			acc = 0
			if holder.Parent then
				statusLines()
				realLbl.Text = string.format("Real ping: %d ms", math.floor(readReal() + 0.5))
				if S.on then
					shownLbl.Text = string.format("Shown ping: %d ms", math.floor(shown + 0.5))
				else
					shownLbl.Text = "Shown ping: real"
				end
			end
		end
	end)

	-- also paint right before each frame is drawn, so the engine's update is never visible
	pcall(function()
		conns[#conns + 1] = RunService.RenderStepped:Connect(function()
			if running and S.on then
				for lbl, _ in pairs(labels) do
					paint(lbl)
				end
				for g, _ in pairs(graphs) do
					paintGraph(g)
				end
				for o, _ in pairs(dots) do
					paintDot(o)
				end
			end
		end)
	end)

	local function unload()
		if not running then
			return
		end
		running = false
		S.on = false
		shared.on = false
		clearLabels()
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		pcall(function()
			holder:Destroy()
		end)
		if okEnv and genv and genv.__Y1_PING_STOP == unload then
			genv.__Y1_PING_STOP = nil
		end
	end

	if okEnv and genv then
		genv.__Y1_PING_STOP = unload
	end

	return { Root = holder, Box = box, Unload = unload }
end

return Spoofer
