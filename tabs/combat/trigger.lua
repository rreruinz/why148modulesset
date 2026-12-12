-- trigger.lua  (tabs/combat page, built by combat.lua inside the Hub)
-- ASCII only, conservative syntax (no += and no continue).
--
-- The engine (createTriggerbot) is unchanged. The page is a short list in the Hub's own theme:
--
--   triggerbot                       a small header with a thin line under it
--   [#] Triggerbot          [...]    [#] = square gradient button (click to turn on / off)
--   [ ] Require Tool                 the key box on the right: click it, press a key (Esc / Backspace clears)
--   ...
--
-- RIGHT-CLICK a row (or left-click a row that has no square) to open its panel: it fades and grows in,
-- anchored to the bottom left of that row, so it floats just under the row instead of beside it. It smoothly
-- resizes to fit whatever is inside it, every time that changes (for example the mode list opening).
--   * the key box: narrow "[...]" while you are picking a key, and smoothly widens to fit "[LeftShift]" (or
--     whatever you set) once it is set.
--   * Triggerbot's panel: a "show in list" row (a tiny gradient square, does nothing yet - for later) and a
--     "mode" row with a real drop-down (hold / toggle / always, defaults to hold) that opens its list under
--     itself with the same smooth resize.
--   * Fire Method, Hit Part and Crosshair are rows of their own with a vertical list of their options.
--   * the other panels hold sliders.
-- Close a panel by clicking anywhere outside its row, or with Escape.
--
-- Build signature (what the Hub calls): Trigger.build(page, ctx) -> { Api = triggerbot, Unload = fn }
-- ctx (from the Hub): Make, Theme, Load, Width, Height, NoDragTag

local CONFIG = {
	Enabled = false,
	Key = Enum.KeyCode.T,
	Mode = "Toggle",
	HitPart = "Any",
	FireMethod = "Tool Activate",
	RequireTool = false,
	MinDist = 0,
	MaxDist = 1000,
	TeamCheck = true,
	ForceFieldCheck = true,
	HealthCheck = false,
	MinHealth = 20,
	KnockedCheck = false,
	DelayMs = 0,
	RandomDelay = false,
	RandMin = 10,
	RandMax = 60,
	ReleaseMs = 15,
	CooldownMs = 0,
	GraceMs = 50,
	HitboxPx = 6,
	LeadMs = 40,
	AutoLead = false,
	MaxLeadStuds = 10,
	Rings = 2,
	RingRays = 8,
	LosRays = 7,
	MaxCandidates = 6,
	CrosshairMode = "Auto",
}

local RANGES = {
	MinDist = { 0, 5000 }, MaxDist = { 0, 5000 }, MinHealth = { 0, 100 },
	DelayMs = { 0, 1000 }, RandMin = { 0, 1000 }, RandMax = { 0, 1000 },
	ReleaseMs = { 0, 2000 }, CooldownMs = { 0, 5000 }, GraceMs = { 0, 1000 },
	HitboxPx = { 0, 60 }, LeadMs = { 0, 500 }, MaxLeadStuds = { 0, 60 },
	Rings = { 0, 5 }, RingRays = { 4, 16 }, LosRays = { 1, 8 }, MaxCandidates = { 1, 16 },
}

local ENUMS = {
	Mode = { "Hold", "Toggle", "Always" },
	HitPart = { "Any", "Head", "Body" },
	FireMethod = { "Tool Activate", "Mouse Click" },
	CrosshairMode = { "Auto", "Cursor", "Center" },
}

local BOOLS = {
	Enabled = true, RequireTool = true, TeamCheck = true, ForceFieldCheck = true,
	HealthCheck = true, KnockedCheck = true, RandomDelay = true, AutoLead = true,
}

local function slab(o, d, h, tmin, tmax)
	if math.abs(d) < 1e-9 then
		if o < -h or o > h then
			return false, tmin, tmax
		end
		return true, tmin, tmax
	end
	local t1 = (-h - o) / d
	local t2 = (h - o) / d
	if t1 > t2 then
		t1, t2 = t2, t1
	end
	if t1 > tmin then
		tmin = t1
	end
	if t2 < tmax then
		tmax = t2
	end
	return tmin <= tmax, tmin, tmax
end

local function rayBox(origin, dir, cf, half)
	local lo = cf:PointToObjectSpace(origin)
	local ld = cf:VectorToObjectSpace(dir)
	local ok, t0, t1 = slab(lo.X, ld.X, half.X, 0, math.huge)
	if not ok then
		return nil
	end
	ok, t0, t1 = slab(lo.Y, ld.Y, half.Y, t0, t1)
	if not ok then
		return nil
	end
	ok, t0, t1 = slab(lo.Z, ld.Z, half.Z, t0, t1)
	if not ok then
		return nil
	end
	return t0
end

---------------------------------------------------------------------
-- THE ENGINE (unchanged)
---------------------------------------------------------------------
local function createTriggerbot(userOpts)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UserInputService = game:GetService("UserInputService")
	local player = Players.LocalPlayer

	local STEP_NAME = string.format("Y1TriggerStep_%d_%d", math.floor(os.clock() * 1000), math.random(1, 1000000))

	local S = {}
	for k, v in pairs(CONFIG) do
		S[k] = v
	end

	local running = true
	local armed = false
	local firing = false
	local firingTool = nil
	local firingMethod = "Tool"
	local mouseVia = "exec"
	local mouseIgnoreUntil = 0
	local waitStart = nil
	local fireStart = 0
	local lastShot = -1000
	local lastHit = -1000
	local curDelay = 0
	local conns = {}
	local stateCbs = {}
	local lastNote = ""

	local det = { hit = false, stage = nil, rays = 0, candidates = 0 }

	local function notify()
		local key = tostring(S.Enabled) .. tostring(armed) .. tostring(firing)
		if key == lastNote then
			return
		end
		lastNote = key
		for i = 1, #stateCbs do
			pcall(stateCbs[i], S.Enabled, armed, firing)
		end
	end

	local mousePress = nil
	local mouseRelease = nil
	do
		local okP, fnP = pcall(function()
			return mouse1press
		end)
		local okR, fnR = pcall(function()
			return mouse1release
		end)
		if okP and type(fnP) == "function" then
			mousePress = fnP
		end
		if okR and type(fnR) == "function" then
			mouseRelease = fnR
		end
	end

	local vim = nil
	pcall(function()
		vim = game:GetService("VirtualInputManager")
	end)

	local function holdingTool()
		local char = player.Character
		if not char then
			return nil
		end
		return char:FindFirstChildOfClass("Tool")
	end

	local function vimButton(down)
		if vim == nil then
			return false
		end
		local m = UserInputService:GetMouseLocation()
		local ok = pcall(function()
			vim:SendMouseButtonEvent(m.X, m.Y, 0, down, game, 0)
		end)
		return ok
	end

	local function pressFire()
		if S.FireMethod == "Mouse Click" then
			if S.RequireTool and holdingTool() == nil then
				return false
			end
			firingTool = nil
			if mousePress ~= nil and mouseRelease ~= nil then
				mouseVia = "exec"
				mouseIgnoreUntil = os.clock() + 0.3
				if pcall(mousePress) then
					firingMethod = "Mouse"
					return true
				end
			end
			mouseVia = "vim"
			mouseIgnoreUntil = os.clock() + 0.3
			if vimButton(true) then
				firingMethod = "Mouse"
				return true
			end
			return false
		end

		local tool = holdingTool()
		if not tool then
			return false
		end
		firingMethod = "Tool"
		firingTool = tool
		tool:Activate()
		return true
	end

	local function releaseFire()
		if firingMethod == "Mouse" then
			mouseIgnoreUntil = os.clock() + 0.3
			if mouseVia == "exec" then
				if mouseRelease then
					pcall(mouseRelease)
				end
			else
				vimButton(false)
			end
			return
		end
		local tool = firingTool
		firingTool = nil
		if tool and tool.Parent then
			tool:Deactivate()
		end
	end

	local function stopFiring()
		if firing then
			firing = false
			releaseFire()
			notify()
		end
		waitStart = nil
	end

	local function setArmed(v)
		if not S.Enabled or not running then
			v = false
		end
		armed = v
		if not v then
			stopFiring()
		end
		notify()
	end

	local function refreshArmed()
		if S.Enabled and S.Mode == "Always" then
			setArmed(true)
		else
			setArmed(false)
		end
	end

	local clsCache = {}

	local function isKnocked(char)
		local be = char:FindFirstChild("BodyEffects")
		if be == nil then
			local folder = workspace:FindFirstChild("Players")
			local model = nil
			if folder then
				model = folder:FindFirstChild(char.Name)
			end
			if model then
				be = model:FindFirstChild("BodyEffects")
			end
		end
		if be then
			local ko = be:FindFirstChild("K.O")
			if ko and ko:IsA("BoolValue") then
				return ko.Value
			end
		end
		return false
	end

	local function classify(plr, char, hum)
		local c = clsCache[char]
		if c ~= nil then
			return c
		end
		local result = "ok"
		if hum.Health <= 0 then
			result = "skip"
		elseif S.KnockedCheck and isKnocked(char) then
			result = "skip"
		elseif S.TeamCheck and plr.Team ~= nil and plr.Team == player.Team then
			result = "block"
		elseif S.ForceFieldCheck and char:FindFirstChildOfClass("ForceField") then
			result = "block"
		elseif S.HealthCheck then
			local maxHp = hum.MaxHealth
			if maxHp <= 0 then
				maxHp = 100
			end
			if hum.Health / maxHp * 100 < S.MinHealth then
				result = "block"
			end
		end
		clsCache[char] = result
		return result
	end

	local function isHeadPart(inst)
		if inst.Name == "Head" then
			return true
		end
		if inst:FindFirstAncestorOfClass("Accessory") then
			local weld = inst:FindFirstChildWhichIsA("Weld")
			if weld and weld.Part1 and weld.Part1.Name == "Head" then
				return true
			end
		end
		return false
	end

	local function partAllowed(inst)
		if S.HitPart == "Head" then
			return isHeadPart(inst)
		elseif S.HitPart == "Body" then
			return not isHeadPart(inst)
		end
		return true
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.IgnoreWater = true
	local exBuf = {}
	local rayCount = 0

	local function trace(origin, dir)
		table.clear(exBuf)
		local own = player.Character
		if own then
			exBuf[1] = own
		end
		for i = 1, 14 do
			rayParams.FilterDescendantsInstances = exBuf
			rayCount = rayCount + 1
			local res = workspace:Raycast(origin, dir, rayParams)
			if res == nil then
				return nil
			end
			local inst = res.Instance
			local model = inst:FindFirstAncestorOfClass("Model")
			local hum = nil
			if model then
				hum = model:FindFirstChildOfClass("Humanoid")
			end
			if hum then
				local plr = Players:GetPlayerFromCharacter(model)
				if plr ~= nil and plr ~= player and classify(plr, model, hum) == "skip" then
					exBuf[#exBuf + 1] = model
				else
					return res, model, plr, hum
				end
			elseif inst.Transparency >= 0.95 and not inst.CanCollide then
				exBuf[#exBuf + 1] = inst
			else
				return res, nil, nil, nil
			end
		end
		return nil
	end

	local function evalRay(origin, dir, myPos)
		local res, model, plr, hum = trace(origin, dir)
		if res == nil or plr == nil then
			return false
		end
		if classify(plr, model, hum) ~= "ok" then
			return false
		end
		local root = model:FindFirstChild("HumanoidRootPart")
		local p = res.Position
		if root then
			p = root.Position
		end
		local d = (p - myPos).Magnitude
		if d < S.MinDist or d > S.MaxDist then
			return false
		end
		return partAllowed(res.Instance)
	end

	local function seen(origin, point, char)
		local d = point - origin
		local m = d.Magnitude
		if m < 0.1 then
			return true
		end
		local res = trace(origin, d.Unit * (m + 1.5))
		if res == nil then
			return true
		end
		return res.Instance:IsDescendantOf(char)
	end

	local function refPoint(cam)
		local m = S.CrosshairMode
		if m == "Center" or (m == "Auto" and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter) then
			local vs = cam.ViewportSize
			return Vector2.new(vs.X / 2, vs.Y / 2)
		end
		return UserInputService:GetMouseLocation()
	end

	local function originPos(cam)
		local char = player.Character
		local rootPart = nil
		if char then
			rootPart = char:FindFirstChild("HumanoidRootPart")
		end
		if rootPart then
			return rootPart.Position
		end
		return cam.CFrame.Position
	end

	local pingMs = 0
	local pingAt = -10
	local function readPing(now)
		if now - pingAt < 0.5 then
			return
		end
		pingAt = now
		pcall(function()
			local item = game:GetService("Stats").Network.ServerStatsItem["Data Ping"]
			pingMs = item:GetValue()
		end)
	end

	local function leadSeconds()
		local ms = S.LeadMs
		if S.AutoLead then
			ms = ms + pingMs * 0.5
		end
		return ms / 1000
	end

	local function leadVector(root, lead)
		local vel = root.AssemblyLinearVelocity
		if vel.Magnitude < 1 then
			return Vector3.new(0, 0, 0)
		end
		local a = vel * lead
		if a.Magnitude > S.MaxLeadStuds then
			a = a.Unit * S.MaxLeadStuds
		end
		return a
	end

	local infoCache = {}
	local function getInfo(plr)
		local char = plr.Character
		if not char then
			return nil
		end
		local c = infoCache[plr]
		if c and c.char == char and c.hum.Parent == char and c.root.Parent == char then
			return c
		end
		local hum = char:FindFirstChildOfClass("Humanoid")
		local root = char:FindFirstChild("HumanoidRootPart")
		if not hum or not root then
			return nil
		end
		c = { plr = plr, char = char, hum = hum, root = root }
		infoCache[plr] = c
		return c
	end
	conns[#conns + 1] = Players.PlayerRemoving:Connect(function(plr)
		infoCache[plr] = nil
	end)

	local candBuf = {}
	local function buildCandidates(cam, ref, myPos, lead)
		table.clear(candBuf)
		local vs = cam.ViewportSize
		local tanHalf = math.tan(math.rad(cam.FieldOfView) * 0.5)
		local camPos = cam.CFrame.Position
		local look = cam.CFrame.LookVector
		local tol = S.HitboxPx
		local all = Players:GetPlayers()
		for i = 1, #all do
			local plr = all[i]
			if plr ~= player then
				local info = getInfo(plr)
				if info and classify(plr, info.char, info.hum) == "ok" then
					local rp = info.root.Position
					local d = (rp - myPos).Magnitude
					if d >= S.MinDist and d <= S.MaxDist then
						local z = (rp - camPos):Dot(look)
						if z > 0.5 then
							local v = cam:WorldToViewportPoint(rp)
							local studsPerPx = (2 * z * tanHalf) / vs.Y
							local ahead = leadVector(info.root, lead)
							local bound = (5 + ahead.Magnitude) / studsPerPx + tol * 2 + 12
							local off = (Vector2.new(v.X, v.Y) - ref).Magnitude
							if off <= bound then
								candBuf[#candBuf + 1] = {
									info = info,
									off = off,
									pad = tol * studsPerPx,
									ahead = ahead,
								}
							end
						end
					end
				end
			end
		end
		for i = 2, #candBuf do
			local item = candBuf[i]
			local j = i - 1
			while j >= 1 and candBuf[j].off > item.off do
				candBuf[j + 1] = candBuf[j]
				j = j - 1
			end
			candBuf[j + 1] = item
		end
	end

	local function boxConfirmed(origin, dir, part, t, cand)
		local ahead = cand.ahead
		local hs = part.Size * 0.5
		local pcf = part.CFrame
		local P = origin + dir * t
		local lp = pcf:PointToObjectSpace(P - ahead)
		local q = Vector3.new(
			math.clamp(lp.X, -hs.X, hs.X),
			math.clamp(lp.Y, -hs.Y, hs.Y),
			math.clamp(lp.Z, -hs.Z, hs.Z)
		)
		local pts = {
			q,
			Vector3.new(0, 0, 0),
			Vector3.new(hs.X * 0.7, 0, 0),
			Vector3.new(-hs.X * 0.7, 0, 0),
			Vector3.new(0, hs.Y * 0.7, 0),
			Vector3.new(0, -hs.Y * 0.7, 0),
			Vector3.new(0, 0, hs.Z * 0.7),
			Vector3.new(0, 0, -hs.Z * 0.7),
		}
		local n = math.min(S.LosRays, #pts)
		for i = 1, n do
			if seen(origin, pcf:PointToWorldSpace(pts[i]), cand.info.char) then
				return true
			end
		end
		return false
	end

	local function boxStage(ray, cands, count)
		local origin = ray.Origin
		local dir = ray.Direction
		local maxT = S.MaxDist + 100
		for i = 1, count do
			local cand = cands[i]
			local char = cand.info.char
			local pad = cand.pad
			local grow = Vector3.new(pad, pad, pad)
			local kids = char:GetChildren()
			for k = 1, #kids do
				local part = kids[k]
				if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
					local isHead = (part.Name == "Head")
					local allowed = (S.HitPart == "Any") or ((S.HitPart == "Head") == isHead)
					if allowed then
						local cf = part.CFrame + cand.ahead
						local half = part.Size * 0.5 + grow
						local t = rayBox(origin, dir, cf, half)
						if t ~= nil and t <= maxT then
							if boxConfirmed(origin, dir, part, t, cand) then
								return true
							end
						end
					end
				end
			end
		end
		return false
	end

	local function ringStage(cam, ref, myPos)
		local tol = S.HitboxPx
		if tol <= 0 or S.Rings <= 0 then
			return false
		end
		local range = S.MaxDist + 100
		local rays = S.RingRays
		for r = 1, S.Rings do
			local rad = tol * r / S.Rings
			local turn = 0
			if r % 2 == 0 then
				turn = math.pi / rays
			end
			for a = 0, rays - 1 do
				local ang = (a / rays) * 2 * math.pi + turn
				local ray = cam:ViewportPointToRay(ref.X + math.cos(ang) * rad, ref.Y + math.sin(ang) * rad)
				if evalRay(ray.Origin, ray.Direction * range, myPos) then
					return true
				end
			end
		end
		return false
	end

	local function detect(now)
		local cam = workspace.CurrentCamera
		det.hit = false
		det.stage = nil
		det.rays = 0
		det.candidates = 0
		if not cam then
			return
		end
		table.clear(clsCache)
		rayCount = 0
		readPing(now)

		local ref = refPoint(cam)
		local myPos = originPos(cam)
		local lead = leadSeconds()

		buildCandidates(cam, ref, myPos, lead)
		det.candidates = #candBuf
		if #candBuf == 0 then
			return
		end

		local ray = cam:ViewportPointToRay(ref.X, ref.Y)
		local range = S.MaxDist + 100

		if evalRay(ray.Origin, ray.Direction * range, myPos) then
			det.hit = true
			det.stage = "center"
		elseif boxStage(ray, candBuf, math.min(#candBuf, S.MaxCandidates)) then
			det.hit = true
			det.stage = "box"
		elseif ringStage(cam, ref, myPos) then
			det.hit = true
			det.stage = "ring"
		end
		det.rays = rayCount
	end

	local function rollDelay()
		if S.RandomDelay then
			local lo = math.min(S.RandMin, S.RandMax)
			local hi = math.max(S.RandMin, S.RandMax)
			return lo + math.random() * (hi - lo)
		end
		return S.DelayMs
	end

	local function tick(now)
		if not running or not armed then
			return
		end
		local hit = det.hit
		if hit then
			lastHit = now
		end
		local near = hit or (now - lastHit) * 1000 <= S.GraceMs

		if firing then
			local done = false
			local held = (now - fireStart) * 1000
			if S.ReleaseMs > 0 then
				if held >= S.ReleaseMs then
					done = true
				end
			else
				if not near then
					done = true
				end
			end
			if firingMethod == "Tool" and (firingTool == nil or firingTool.Parent ~= player.Character) then
				done = true
			end
			if done then
				stopFiring()
				if hit then
					if S.RandomDelay then
						curDelay = rollDelay()
						waitStart = now
					else
						curDelay = S.DelayMs
						waitStart = now - curDelay / 1000
					end
				end
			end
			return
		end

		if not near then
			waitStart = nil
			return
		end
		if not hit and waitStart == nil then
			return
		end

		if waitStart == nil then
			waitStart = now
			curDelay = rollDelay()
		end
		local need = S.DelayMs
		if S.RandomDelay then
			need = curDelay
		end
		if (now - waitStart) * 1000 >= need and (now - lastShot) * 1000 >= S.CooldownMs then
			if pressFire() then
				firing = true
				fireStart = now
				lastShot = now
				waitStart = nil
				notify()
			end
		end
	end

	local function renderStep()
		if not running or not armed then
			return
		end
		local now = os.clock()
		detect(now)
		tick(now)
	end

	pcall(function()
		RunService:UnbindFromRenderStep(STEP_NAME)
	end)
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 2, renderStep)

	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		tick(os.clock())
	end)

	local function matches(input, bind)
		if bind.EnumType == Enum.KeyCode then
			return input.KeyCode == bind
		end
		return input.UserInputType == bind
	end

	conns[#conns + 1] = UserInputService.InputBegan:Connect(function(input, processed)
		if not running or not S.Enabled or S.Mode == "Always" then
			return
		end
		if not matches(input, S.Key) then
			return
		end
		if S.Key == Enum.UserInputType.MouseButton1 and os.clock() < mouseIgnoreUntil then
			return
		end
		local isMouseBind = S.Key.EnumType ~= Enum.KeyCode
		if processed and not isMouseBind then
			return
		end
		if S.Mode == "Hold" then
			setArmed(true)
		else
			setArmed(not armed)
		end
	end)

	conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
		if running and S.Mode == "Hold" and matches(input, S.Key) then
			if S.Key == Enum.UserInputType.MouseButton1 and os.clock() < mouseIgnoreUntil then
				return
			end
			setArmed(false)
		end
	end)

	local api = { Settings = S }

	function api:Set(name, value)
		if type(name) ~= "string" or CONFIG[name] == nil then
			return false
		end
		if name == "Key" then
			if typeof(value) ~= "EnumItem" then
				return false
			end
			if value.EnumType ~= Enum.KeyCode and value.EnumType ~= Enum.UserInputType then
				return false
			end
			S.Key = value
			setArmed(false)
			return true
		end
		if ENUMS[name] then
			local list = ENUMS[name]
			for i = 1, #list do
				if list[i] == value then
					S[name] = value
					if name == "Mode" then
						refreshArmed()
					end
					return true
				end
			end
			return false
		end
		if BOOLS[name] then
			if type(value) ~= "boolean" then
				return false
			end
			S[name] = value
			if name == "Enabled" then
				refreshArmed()
			end
			return true
		end
		if RANGES[name] then
			if type(value) ~= "number" then
				return false
			end
			S[name] = math.clamp(value, RANGES[name][1], RANGES[name][2])
			return true
		end
		return false
	end

	function api:Get(name)
		return S[name]
	end

	function api:SetEnabled(on)
		api:Set("Enabled", on and true or false)
	end

	function api:IsEnabled()
		return S.Enabled
	end

	function api:IsArmed()
		return armed
	end

	function api:IsFiring()
		return firing
	end

	function api:OnState(fn)
		if type(fn) == "function" then
			stateCbs[#stateCbs + 1] = fn
		end
	end

	function api:GetDebug()
		return { stage = det.stage, rays = det.rays, candidates = det.candidates, hit = det.hit }
	end

	function api:Unload()
		if not running then
			return
		end
		stopFiring()
		running = false
		armed = false
		S.Enabled = false
		pcall(function()
			RunService:UnbindFromRenderStep(STEP_NAME)
		end)
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		stateCbs = {}
		notify()
	end

	if type(userOpts) == "table" then
		for k, v in pairs(userOpts) do
			api:Set(k, v)
		end
	end
	refreshArmed()

	return api
end

---------------------------------------------------------------------
-- THE PAGE
---------------------------------------------------------------------
local Trigger = {}

local KEY_SHORT = {
	LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift", RightShift = "RShift",
	LeftAlt = "LAlt", RightAlt = "RAlt", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
	Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Return = "Enter", Backquote = "`",
}

local function sl(key, name, step, fmt)
	return { key = key, name = name, step = step, fmt = fmt, min = RANGES[key][1], max = RANGES[key][2] }
end

-- switch = the setting the square turns on / off. key = shows the key box. panel = what the panel under the row holds.
local SECTIONS = {
	{ title = "triggerbot", rows = {
		{ id = "trigger", title = "Triggerbot", switch = "Enabled", key = true, panel = "trigger" },
		{ id = "tool", title = "Require Tool", switch = "RequireTool" },
		{ id = "rdelay", title = "Random Delay", switch = "RandomDelay", panel = {
			sliders = { sl("RandMin", "Min", 5, "%d ms"), sl("RandMax", "Max", 5, "%d ms") } } },
		{ id = "lead", title = "Auto Lead", switch = "AutoLead", panel = {
			sliders = { sl("LeadMs", "Lead", 5, "%d ms"), sl("MaxLeadStuds", "Max Lead", 1, "%d") } } },
	} },
	{ title = "options", rows = {
		{ id = "fire", title = "Fire Method", show = "FireMethod", panel = { chips = { { key = "FireMethod" } } } },
		{ id = "part", title = "Hit Part", show = "HitPart", panel = { chips = { { key = "HitPart" } } } },
		{ id = "cross", title = "Crosshair", show = "CrosshairMode", panel = { chips = { { key = "CrosshairMode" } } } },
	} },
	{ title = "checks", rows = {
		{ id = "team", title = "Team Check", switch = "TeamCheck" },
		{ id = "ff", title = "Forcefield Check", switch = "ForceFieldCheck" },
		{ id = "health", title = "Health Check", switch = "HealthCheck", panel = {
			sliders = { sl("MinHealth", "Min Health", 1, "%d") } } },
		{ id = "knocked", title = "Knocked Check", switch = "KnockedCheck" },
	} },
	{ title = "tuning", rows = {
		{ id = "delay", title = "Delay", panel = {
			sliders = { sl("DelayMs", "Delay", 5, "%d ms"), sl("ReleaseMs", "Release", 5, "%d ms"),
				sl("CooldownMs", "Cooldown", 10, "%d ms"), sl("GraceMs", "Grace", 5, "%d ms") } } },
		{ id = "dist", title = "Distance", panel = {
			sliders = { sl("MinDist", "Min", 5, "%d"), sl("MaxDist", "Max", 5, "%d") } } },
		{ id = "detect", title = "Detection", panel = {
			sliders = { sl("HitboxPx", "Hitbox", 1, "%d px"), sl("Rings", "Rings", 1, "%d"), sl("RingRays", "Ring Rays", 1, "%d"),
				sl("LosRays", "Line Rays", 1, "%d"), sl("MaxCandidates", "Targets", 1, "%d") } } },
	} },
}

function Trigger.build(container, ctx)
	local T = ctx.Theme
	local mk = ctx.Make
	local TweenService = game:GetService("TweenService")
	local UserInputService = game:GetService("UserInputService")
	local GuiService = game:GetService("GuiService")
	local CollectionService = game:GetService("CollectionService")
	local TextService = game:GetService("TextService")

	local ROW_H = 20
	local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local RESIZE = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local OPEN = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local CLOSE = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	local running = true
	local conns = {}
	local listening = nil   -- the key box that waits for a key
	local showInList = {}   -- [row id] = bool, visual only for now

	-- a second copy from an older run is stopped first
	local okEnv, env = pcall(getgenv)
	if not okEnv or type(env) ~= "table" then
		env = nil
	end
	if env and env.Y1_TRIGGERBOT then
		pcall(function()
			env.Y1_TRIGGERBOT:Unload()
		end)
	end
	local api = createTriggerbot(CONFIG)
	if env then
		env.Y1_TRIGGERBOT = api
	end

	local function tw(obj, info, props)
		TweenService:Create(obj, info, props):Play()
	end

	local function text(parent, str, pos, size, font, ts, color, align)
		return mk("TextLabel", {
			BackgroundTransparency = 1, BorderSizePixel = 0, Position = pos, Size = size, Font = font,
			Text = str, TextSize = ts, TextColor3 = color, TextXAlignment = align or Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, parent)
	end

	-- the same point as AbsolutePosition uses (the Hub's ScreenGui does not ignore the top bar)
	local function pressPoint(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			return Vector2.new(input.Position.X, input.Position.Y)
		end
		return UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
	end

	local function insideRect(obj, p)
		local a, s = obj.AbsolutePosition, obj.AbsoluteSize
		return p.X >= a.X and p.X <= a.X + s.X and p.Y >= a.Y and p.Y <= a.Y + s.Y
	end

	---------------------------------------------------------------------
	-- the list
	---------------------------------------------------------------------
	local list = mk("ScrollingFrame", {
		Name = "TriggerList", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		ScrollBarThickness = 3, ScrollBarImageColor3 = T.OUTLINE, CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
	}, container)
	CollectionService:AddTag(list, ctx.NoDragTag)
	mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, list)
	mk("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 2) }, list)

	---------------------------------------------------------------------
	-- the panel that opens UNDER a row, inside the list: outer (ClipsDescendants, fades, is resized to
	-- match) holds inner (AutomaticSize Y). Whatever grows or shrinks inner (a dropdown opening, a slider
	-- added) is picked up by the watcher below and the outer box smoothly resizes to match every time.
	---------------------------------------------------------------------
	local openPanel = nil   -- { outer, inner, anchor, id }
	local valueLabels = {}  -- [setting key] = the label on a row that shows its current value
	local PANEL_W = 170

	-- the Hub draws its panels with IgnoreGuiInset off, so AbsolutePosition already matches the mouse here
	local screenGui = container:FindFirstAncestorOfClass("ScreenGui") or container

	-- keeps the panel glued under its anchor (the keybind box when the row has one, else the row itself),
	-- right-aligned to the anchor's right edge, on screen, every frame
	local function placePanel(p)
		local a = p.anchor.AbsolutePosition
		local sz = p.anchor.AbsoluteSize
		local vp = screenGui.AbsoluteSize
		local w = PANEL_W
		local x = math.clamp(a.X + sz.X - w, 4, math.max(4, vp.X - w - 4))
		local y = a.Y + sz.Y + 4
		p.outer.Position = UDim2.fromOffset(math.floor(x), math.floor(y))
	end

	local function refreshValues()
		for key, lbl in pairs(valueLabels) do
			lbl.Text = "[" .. tostring(api:Get(key)) .. "]"
		end
	end

	local function closePanelNow()
		if not openPanel then
			return
		end
		local p = openPanel
		openPanel = nil
		tw(p.outer, CLOSE, { Size = UDim2.fromOffset(PANEL_W, 0), GroupTransparency = 1 })
		task.delay(CLOSE.Time + 0.03, function()
			if p.outer then
				pcall(function()
					p.outer:Destroy()
				end)
			end
		end)
	end

	-- a small filled triangle (the drop-down caret), built from 1px rows
	local function makeCaret(parent, open)
		local holder = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(8, 6),
			BackgroundTransparency = 1, BorderSizePixel = 0,
		}, parent)
		local bits = {}
		for i = 0, 2 do
			local len = 7 - i * 2
			local f = mk("Frame", { Position = UDim2.fromOffset(i, i), Size = UDim2.fromOffset(len, 1), BackgroundColor3 = T.TEXT_IDLE, BorderSizePixel = 0 }, holder)
			bits[#bits + 1] = f
		end
		local function paint(up, color)
			holder.Rotation = up and 180 or 0
			for i = 1, #bits do
				bits[i].BackgroundColor3 = color
			end
		end
		paint(open, T.TEXT_IDLE)
		return paint
	end

	-- an option, one under the other; the chosen one is lit (used for Fire Method / Hit Part / Crosshair)
	local function addChips(parent, order, def)
		local options = ENUMS[def.key]
		local holder = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, #options * 22 - 2), BackgroundTransparency = 1 }, parent)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, holder)
		local btns = {}
		local function paint()
			local now = api:Get(def.key)
			for i = 1, #options do
				local on = (options[i] == now)
				btns[i].face.BackgroundTransparency = on and 0 or 1
				btns[i].line.Transparency = on and 0 or 1
				btns[i].btn.TextColor3 = on and T.TEXT_ACTIVE or T.TEXT_IDLE
			end
		end
		for i = 1, #options do
			local face = mk("Frame", {
				LayoutOrder = i, Size = UDim2.new(1, 0, 0, 20), BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0,
			}, holder)
			mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.FACE_TOP, T.FACE_BOTTOM) }, face)
			local line = mk("UIStroke", { Color = T.OUTLINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, face)
			local btn = mk("TextButton", {
				Text = options[i], BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), AutoButtonColor = false,
				Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.TEXT_IDLE, TextXAlignment = Enum.TextXAlignment.Left,
			}, face)
			mk("UIPadding", { PaddingLeft = UDim.new(0, 8) }, btn)
			btns[i] = { face = face, line = line, btn = btn }
			btn.MouseEnter:Connect(function()
				if api:Get(def.key) ~= options[i] then
					btn.TextColor3 = T.TEXT_HOVER
				end
			end)
			btn.MouseLeave:Connect(paint)
			btn.Activated:Connect(function()
				api:Set(def.key, options[i])
				paint()
				refreshValues()
			end)
		end
		paint()
	end

	local function addSlider(parent, order, spec)
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1 }, parent)
		text(row, spec.name, UDim2.fromOffset(0, 0), UDim2.new(0.55, 0, 0, 14), Enum.Font.Gotham, 11, T.TEXT_IDLE)
		local valLbl = text(row, "", UDim2.new(0.55, 0, 0, 0), UDim2.new(0.45, 0, 0, 14), Enum.Font.Gotham, 11, T.TEXT_HOVER,
			Enum.TextXAlignment.Right)
		local track = mk("Frame", { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0 }, row)
		local fill = mk("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = T.TEXT_ACTIVE, BorderSizePixel = 0 }, track)
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 11), Size = UDim2.new(1, 0, 0, 16) }, row)
		local function refresh()
			local v = api:Get(spec.key)
			fill.Size = UDim2.new((v - spec.min) / (spec.max - spec.min), 0, 1, 0)
			valLbl.Text = string.format(spec.fmt, v)
		end
		local function setFromX(px)
			local w = track.AbsoluteSize.X
			if w <= 0 then
				return
			end
			local fr = math.clamp((px - track.AbsolutePosition.X) / w, 0, 1)
			local v = spec.min + math.floor(fr * (spec.max - spec.min) / spec.step + 0.5) * spec.step
			api:Set(spec.key, math.clamp(v, spec.min, spec.max))
			refresh()
		end
		hit.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragSlider = setFromX
				setFromX(input.Position.X)
			end
		end)
		refresh()
	end

	-- "show in list" row: a tiny gradient square (does nothing yet) + the label
	local function addShowInList(parent, order, rowId)
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
		text(row, "show in list", UDim2.fromOffset(0, 0), UDim2.new(1, -30, 1, 0), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		local box = mk("TextButton", {
			AutoButtonColor = false, Text = "", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(12, 12), BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0,
		}, row)
		local line = mk("UIStroke", { Color = T.INNER_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, box)
		local fill = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 2 }, box)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.TEXT_ACTIVE, T.TEXT_IDLE) }, fill)
		local on = showInList[rowId] or false
		local function paint()
			tw(fill, FAST, { BackgroundTransparency = on and 0 or 1 })
			tw(line, FAST, { Color = on and T.OUTLINE or T.INNER_LINE })
		end
		paint()
		box.MouseEnter:Connect(function()
			if not on then
				tw(line, FAST, { Color = T.OUTLINE })
			end
		end)
		box.MouseLeave:Connect(function()
			tw(line, FAST, { Color = on and T.OUTLINE or T.INNER_LINE })
		end)
		box.Activated:Connect(function()
			on = not on
			showInList[rowId] = on
			paint()
		end)
	end

	-- the mode row: a real drop-down (hold / toggle / always). Opening it adds a vertical list right under
	-- it (inside the same panel), so the panel's own resize watcher grows the whole box to fit.
	local function addModeDropdown(parent, order)
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
		text(row, "mode", UDim2.fromOffset(0, 0), UDim2.new(0.5, 0, 1, 0), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		local box = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(100, 20),
			BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0,
		}, row)
		local line = mk("UIStroke", { Color = T.INNER_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, box)
		local valLbl = text(box, string.lower(api:Get("Mode")), UDim2.fromOffset(8, 0), UDim2.new(1, -20, 1, 0),
			Enum.Font.Gotham, 12, T.TEXT_HOVER)
		local setCaret = makeCaret(box, false)
		local click = mk("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, box)

		local BOX_W = 100
		local list2Order = order + 1
		-- its own row, just wide enough to hold a BOX_W list right-aligned under the mode box
		local list2Row = mk("Frame", { LayoutOrder = list2Order, Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1 }, parent)
		local list2 = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(BOX_W, 0),
			BackgroundTransparency = 1, ClipsDescendants = true,
		}, list2Row)
		local open = false
		local btns = {}
		local function paintOptions()
			local now = api:Get("Mode")
			for i = 1, #ENUMS.Mode do
				local on = (ENUMS.Mode[i] == now)
				btns[i].face.BackgroundTransparency = on and 0.85 or 1
				btns[i].btn.TextColor3 = on and T.TEXT_ACTIVE or T.TEXT_IDLE
			end
		end
		for i, opt in ipairs(ENUMS.Mode) do
			local f = mk("Frame", {
				Position = UDim2.fromOffset(0, (i - 1) * 20), Size = UDim2.new(1, 0, 0, 20),
				BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 1, BorderSizePixel = 0,
			}, list2)
			local btn = mk("TextButton", {
				Text = string.lower(opt), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), AutoButtonColor = false,
				Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.TEXT_IDLE, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 2,
			}, f)
			mk("UIPadding", { PaddingLeft = UDim.new(0, 8) }, btn)
			btns[i] = { face = f, btn = btn }
			btn.MouseEnter:Connect(function()
				tw(f, FAST, { BackgroundTransparency = 0.85 })
				if api:Get("Mode") ~= opt then
					btn.TextColor3 = T.TEXT_HOVER
				end
			end)
			btn.MouseLeave:Connect(function()
				tw(f, FAST, { BackgroundTransparency = (api:Get("Mode") == opt) and 0.85 or 1 })
				if api:Get("Mode") ~= opt then
					btn.TextColor3 = T.TEXT_IDLE
				end
			end)
			btn.Activated:Connect(function()
				api:Set("Mode", opt)
				valLbl.Text = string.lower(opt)
				paintOptions()
				open = false
				setCaret(false, T.TEXT_IDLE)
				tw(list2, RESIZE, { Size = UDim2.fromOffset(BOX_W, 0) })
			end)
		end
		paintOptions()
		click.Activated:Connect(function()
			open = not open
			setCaret(open, T.TEXT_HOVER)
			tw(list2, RESIZE, { Size = UDim2.fromOffset(BOX_W, open and (#ENUMS.Mode * 20) or 0) })
		end)
		list2:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			list2Row.Size = UDim2.new(1, 0, 0, list2.AbsoluteSize.Y)
		end)
	end

	-- builds the content of one row's panel into `inner`
	local function fillPanel(inner, row)
		if row.panel == "trigger" then
			addShowInList(inner, 1, row.id)
			addModeDropdown(inner, 2)
		elseif row.panel.chips then
			for i, c in ipairs(row.panel.chips) do
				addChips(inner, i, c)
			end
		elseif row.panel.sliders then
			for i, sspec in ipairs(row.panel.sliders) do
				addSlider(inner, i, sspec)
			end
		end
	end

	-- builds a fresh floating panel just under `anchor` (the row's frame)
	local function toggleRowPanel(anchor, row)
		if openPanel and openPanel.id == row.id then
			closePanelNow()
			return
		end
		closePanelNow()

		local outer = mk("CanvasGroup", {
			Name = "Panel", BackgroundColor3 = T.PANEL_BG, BorderSizePixel = 0, ClipsDescendants = true,
			Size = UDim2.fromOffset(PANEL_W, 0), GroupTransparency = 1, ZIndex = 80, Active = true,
		}, screenGui)
		CollectionService:AddTag(outer, ctx.NoDragTag)
		mk("UIStroke", { Color = T.INNER_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, outer)
		local inner = mk("Frame", {
			Name = "Inner", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		}, outer)
		mk("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, inner)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, inner)

		fillPanel(inner, row)
		openPanel = { outer = outer, inner = inner, anchor = anchor, id = row.id }
		placePanel(openPanel)
		local target = inner.AbsoluteSize.Y
		outer.Size = UDim2.fromOffset(PANEL_W, 0)
		tw(outer, OPEN, { Size = UDim2.fromOffset(PANEL_W, target), GroupTransparency = 0 })
	end

	-- clicking anywhere outside the open row's wrap closes it; so does Escape and hiding this page
	conns[#conns + 1] = UserInputService.InputBegan:Connect(function(input)
		if not running or not openPanel then
			return
		end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.MouseButton2 or t == Enum.UserInputType.Touch then
			local p = pressPoint(input)
			if not insideRect(openPanel.outer, p) and not insideRect(openPanel.anchor, p) then
				closePanelNow()
			end
		elseif t == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape and not listening then
			closePanelNow()
		end
	end)
	conns[#conns + 1] = game:GetService("RunService").RenderStepped:Connect(function()
		if openPanel and not list.Visible then
			closePanelNow()
		end
	end)

	local dragSlider = nil
	conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
		if dragSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			dragSlider(input.Position.X)
		end
	end)
	conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragSlider = nil
		end
	end)

	-- the open panel's box smoothly resizes to match `inner` whenever its content changes height
	-- (the mode list opening / closing, or anything else added to it later)
	conns[#conns + 1] = game:GetService("RunService").Heartbeat:Connect(function()
		if openPanel then
			if not openPanel.anchor.Visible or not openPanel.anchor:IsDescendantOf(game) then
				closePanelNow()
				return
			end
			placePanel(openPanel)
			local want = openPanel.inner.AbsoluteSize.Y
			if math.abs(openPanel.outer.Size.Y.Offset - want) > 0.5 and openPanel.outer.GroupTransparency < 0.5 then
				tw(openPanel.outer, RESIZE, { Size = UDim2.fromOffset(PANEL_W, want) })
			end
		end
	end)

	---------------------------------------------------------------------
	-- key box: "[None]" until set, narrows to "[...]" while you pick a key, then smoothly widens to fit
	-- whatever it ends up showing. Click it, then press a key (Escape / Backspace clears it, Mouse 2 / 3 work too).
	---------------------------------------------------------------------
	local function keyText()
		local k = api:Get("Key")
		if k == nil or k == Enum.KeyCode.Unknown then
			return "[None]"
		end
		if k.EnumType == Enum.KeyCode then
			return "[" .. (KEY_SHORT[k.Name] or k.Name) .. "]"
		end
		return "[" .. string.gsub(k.Name, "Button", "") .. "]"
	end

	local function keyWidth(str)
		local ok, size = pcall(function()
			return TextService:GetTextSize(str, 12, Enum.Font.Gotham, Vector2.new(1000, 100))
		end)
		local w = (ok and size.X or (#str * 7)) + 10
		return math.max(30, math.ceil(w))
	end

	conns[#conns + 1] = UserInputService.InputBegan:Connect(function(input)
		if not running or not listening then
			return
		end
		local t, value = input.UserInputType, nil
		if t == Enum.UserInputType.Keyboard then
			if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
				value = Enum.KeyCode.Unknown
			elseif input.KeyCode ~= Enum.KeyCode.Unknown then
				value = input.KeyCode
			else
				return
			end
		elseif t == Enum.UserInputType.MouseButton2 or t == Enum.UserInputType.MouseButton3 then
			value = t
		else
			return
		end
		local btn = listening
		listening = nil
		api:Set("Key", value)
		local txt = keyText()
		btn.Text = txt
		btn.TextColor3 = (value == Enum.KeyCode.Unknown) and T.TEXT_IDLE or T.TEXT_HOVER
		tw(btn, FAST, { Size = UDim2.fromOffset(keyWidth(txt), ROW_H) })
	end)

	---------------------------------------------------------------------
	-- rows
	---------------------------------------------------------------------
	local function buildRow(parent, order, row)
		local r = mk("Frame", { Name = row.id, LayoutOrder = order, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, parent)
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, r)
		local labelX = row.switch and 20 or 0
		local nameLbl = text(r, row.title, UDim2.fromOffset(labelX, 0), UDim2.new(1, -labelX - 70, 1, 0), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		nameLbl.ZIndex = 2

		local keyAnchor = r   -- the keybind box / value hint sets this below, once it is created
		local function openThis()
			if row.panel then
				toggleRowPanel(keyAnchor, row)
			end
		end
		hit.MouseButton2Click:Connect(openThis)
		if not row.switch and row.panel then
			hit.MouseButton1Click:Connect(openThis)
		end

		local on = row.switch and api:Get(row.switch) and true or false
		if row.switch then
			local box = mk("TextButton", {
				AutoButtonColor = false, Text = "", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0),
				Size = UDim2.fromOffset(12, 12), BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0, ZIndex = 2,
			}, r)
			local line = mk("UIStroke", { Color = T.INNER_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, box)
			local fill = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3 }, box)
			mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.TEXT_ACTIVE, T.TEXT_IDLE) }, fill)
			local function paint()
				tw(fill, FAST, { BackgroundTransparency = on and 0 or 1 })
				tw(line, FAST, { Color = on and T.OUTLINE or T.INNER_LINE })
				tw(nameLbl, FAST, { TextColor3 = on and T.TEXT_ACTIVE or T.TEXT_IDLE })
			end
			if on then
				fill.BackgroundTransparency = 0
				line.Color = T.OUTLINE
				nameLbl.TextColor3 = T.TEXT_ACTIVE
			end
			box.MouseEnter:Connect(function()
				if not on then
					tw(line, FAST, { Color = T.OUTLINE })
				end
			end)
			box.MouseLeave:Connect(function()
				tw(line, FAST, { Color = on and T.OUTLINE or T.INNER_LINE })
			end)
			box.Activated:Connect(function()
				on = not on
				api:Set(row.switch, on)
				paint()
			end)
			box.MouseButton2Click:Connect(openThis)
		end

		if row.key then
			local startText = keyText()
			local k = mk("TextButton", {
				AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(keyWidth(startText), ROW_H), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12,
				Text = startText, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 2,
				TextColor3 = (api:Get("Key") == Enum.KeyCode.Unknown) and T.TEXT_IDLE or T.TEXT_HOVER,
			}, r)
			k.MouseEnter:Connect(function()
				if listening ~= k then
					k.TextColor3 = T.TEXT_ACTIVE
				end
			end)
			k.MouseLeave:Connect(function()
				if listening ~= k then
					k.TextColor3 = (api:Get("Key") == Enum.KeyCode.Unknown) and T.TEXT_IDLE or T.TEXT_HOVER
				end
			end)
			k.Activated:Connect(function()
				if listening == k then
					listening = nil
					k.Text = keyText()
					tw(k, FAST, { Size = UDim2.fromOffset(keyWidth(k.Text), ROW_H) })
					return
				end
				if listening then
					local prevText = keyText()
					listening.Text = prevText
					tw(listening, FAST, { Size = UDim2.fromOffset(keyWidth(prevText), ROW_H) })
				end
				listening = k
				k.Text = "[...]"
				k.TextColor3 = T.TEXT_ACTIVE
				tw(k, FAST, { Size = UDim2.fromOffset(keyWidth("[...]"), ROW_H) })
			end)
			k.MouseButton2Click:Connect(function()
				if row.panel then
					toggleRowPanel(k, row)
				end
			end)
			keyAnchor = k
		elseif row.panel and not row.switch then
			local shownText = row.show and ("[" .. tostring(api:Get(row.show)) .. "]") or "[...]"
			local hintLbl = text(r, shownText, UDim2.new(1, -110, 0, 0), UDim2.fromOffset(110, ROW_H), Enum.Font.Gotham, 12, T.TEXT_IDLE, Enum.TextXAlignment.Right)
			hintLbl.ZIndex = 2
			if row.show then
				valueLabels[row.show] = hintLbl
			end
			keyAnchor = hintLbl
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

	for si, sec in ipairs(SECTIONS) do
		local box = mk("Frame", {
			Name = sec.title, LayoutOrder = si, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = T.PANEL_BG, BorderSizePixel = 0,
		}, list)
		mk("UIStroke", { Color = T.INNER_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, box)
		mk("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, box)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, box)

		local head = mk("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1 }, box)
		text(head, sec.title, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 14), Enum.Font.GothamBold, 12, T.TEXT_ACTIVE)
		mk("Frame", { Position = UDim2.fromOffset(0, 15), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = T.INNER_LINE, BorderSizePixel = 0 }, head)

		for ri, row in ipairs(sec.rows) do
			buildRow(box, 1 + ri, row)
		end
	end

	---------------------------------------------------------------------
	-- unload
	---------------------------------------------------------------------
	local function unload()
		if not running then
			return
		end
		running = false
		closePanelNow()
		pcall(function()
			api:Unload()
		end)
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		if env and env.Y1_TRIGGERBOT == api then
			env.Y1_TRIGGERBOT = nil
		end
		if list and list.Parent then
			list:Destroy()
		end
	end

	return { Api = api, Unload = unload }
end

return Trigger
