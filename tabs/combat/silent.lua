-- tabs/combat/silent.lua  (tabs/combat page, built by combat.lua inside the Hub)
-- ASCII only, conservative syntax (no += and no continue).
--
-- Same look as aim.lua / trigger.lua (same pop-outs, same key box, same checks) but for SILENT AIM:
--   [#] Silent Aim          [V]   [#] = square gradient button (click to turn on / off)
--   [ ] Require Tool               the key box on the right: click it, press a key (Esc / Backspace clears)
--
-- WHAT THIS ACTUALLY DOES
--   Silent aim does not move the camera or the mouse. It keeps a live "best target" the same way aim.lua
--   does (FOV circle, Target By, Aim Part, checks, Sticky Target, prediction), then feeds that target into
--   whatever the game itself reads to decide what a shot hits. Two ways to feed it, picked with the
--   "Method" drop-down:
--
--     Regular  = hooks __index on game so that reading  Mouse.Hit  (a CFrame) or  Mouse.Target  (an Instance)
--                on the LocalPlayer's PlayerMouse returns the locked target instead of whatever is really
--                under the cursor. This is the classic method and is what works for tools whose LocalScript
--                aims with  mouse.Hit  /  mouse.Target  directly (this is how most simple Tool-based guns,
--                the Bad Business / Da Hood style included, read where to shoot).
--
--     Raycast  = hooks __namecall on game so that any  workspace:Raycast(origin, direction, params)  call
--                gets a faked RaycastResult (a plain table with Instance / Position / Normal / Material /
--                Distance, since a real RaycastResult can't be constructed by hand) pointed at the locked
--                target, instead of whatever the real ray would have hit. This is for tools whose
--                LocalScript casts its own ray for hit detection rather than reading the mouse.
--
--   Both hooks are installed once, at creation, and sit inert (pure pass-through to the original
--   __index / __namecall) whenever Silent Aim is off, not armed, has no target, or a Hit Chance roll fails.
--   Only the method picked in the drop-down is ever allowed to actually replace a value; the other one keeps
--   passing every call straight through.
--
-- ZEE HOOD: NOT MEASURED, SAY SO -- this file does not know, and has not been told, which of the two paths
--   zee hood's own gun LocalScripts actually use (or whether they use something else entirely, such as a
--   custom aiming module). Both hooks are implemented completely and correctly against the real Roblox /
--   executor APIs, but which one (if either) lines up with zee hood's own guns is unverified. The three
--   guns named in trigger.lua ([Double-Barrel SG], [TacticalShotgun], [Revolver]) are Tool instances, which
--   is weak evidence for "Regular" (mouse.Hit is the normal way a Tool's LocalScript reads an aim point),
--   but it is evidence, not a measurement.
--   Fastest verification: open the tool's LocalScript in an explorer (Dex / Insight / whatever your
--   executor ships) and search for "Mouse.Hit", "Mouse.Target" and "Raycast(". Whichever one actually
--   appears tells you which Method to pick. Until then, flip Method and watch api:GetDebug() -- it reports
--   hookInstalled, hookMethodUsable (whether this executor could even install that hook) and redirectCount
--   (how many times that hook has actually fired), so you can see from the numbers whether a hook is being
--   hit at all before you ever pull the trigger in-game.
--
-- EXECUTOR REQUIREMENTS
--   Regular needs __index to be hookable on game (hookmetamethod, or getrawmetatable + setreadonly).
--   Raycast needs __namecall AND getnamecallmethod. Either missing on this executor: that Method silently
--   does nothing (passthrough only) and api:GetDebug().hookMethodUsable[method] is false -- never a fake
--   "it's working". newcclosure is used to wrap the hook functions when the executor has it (this is what
--   most executors expect for a __namecall hook); if yours instead needs hookfunction specifically for
--   __namecall, tell me the executor name and I will adjust the install path.
--
-- TARGETING: same engine as aim.lua -- FOV circle, Target By (Closest to Cursor / Distance / Health), Aim
--   Part (Head / Torso / arms / legs / Closest / Randomized), Sticky Target, Prediction X / Y, Visible /
--   Team / Forcefield / Knocked / Health checks, Distance min / max. See aim.lua's own header for the exact
--   rules; they are not repeated per-row here.
--
-- HIT CHANCE: 0..100, rolled at most once every 50 ms (not once per hook call) so a single shot's several
--   reads of Mouse.Hit, or a single shot's several Raycast calls, land on the same decision.
--
-- RIGHT-CLICK a row (or left-click a row that has no square) to open its pop-out, floating just under the
--   row, same as aim.lua / trigger.lua. Click outside to close; Escape closes a drop-down first, then the
--   pop-out.
--
-- Build signature (what the Hub calls): Silent.build(page, ctx) -> { Api = silent, Unload = fn }
-- ctx (from the Hub): Make, Theme, NoDragTag

local CONFIG = {
	Enabled = false, Key = Enum.KeyCode.V, Mode = "Toggle", Method = "Regular", AimPart = "Head",
	TargetBy = "Closest to Cursor", CrosshairMode = "Auto", RequireTool = false, Sticky = false,
	MinDist = 0, MaxDist = 1000, FovPx = 150, ShowFov = false, FovColor = Color3.fromRGB(255, 255, 255), FovTransparency = 50,
	FovFillColor = Color3.fromRGB(255, 255, 255), FovFill = 0,
	PredXOn = false, PredX = 10, PredYOn = false, PredY = 10, MaxLeadStuds = 40,
	VisibleCheck = false, TeamCheck = false, ForceFieldCheck = false, HealthCheck = false, MinHealth = 20,
	KnockedCheck = false, HitChance = 100,
}

local RANGES = {
	MinDist = { 0, 5000 }, MaxDist = { 0, 5000 }, MinHealth = { 0, 100 }, FovPx = { 10, 800 }, FovTransparency = { 0, 100 }, FovFill = { 0, 100 },
	PredX = { 1, 20 }, PredY = { 1, 20 }, MaxLeadStuds = { 0, 60 }, HitChance = { 0, 100 },
}

-- Prediction: seconds of the target's movement added per step of the 1..20 slider (same as aim.lua)
local PRED_SEC = 0.015
-- the hit-chance roll is re-used for this long (seconds) so one shot's several reads agree with each other
local ROLL_HOLD = 0.05

local ENUMS = {
	Mode = { "Hold", "Toggle", "Always" },
	Method = { "Regular", "Raycast" },
	AimPart = { "Head", "Torso", "Right Arm", "Left Arm", "Right Leg", "Left Leg", "Closest", "Randomized" },
	TargetBy = { "Closest to Cursor", "Distance", "Health" },
	CrosshairMode = { "Auto", "Cursor", "Center" },
}

local BOOLS = {
	Enabled = true, RequireTool = true, Sticky = true, ShowFov = true, VisibleCheck = true, TeamCheck = true,
	ForceFieldCheck = true, HealthCheck = true, KnockedCheck = true, PredXOn = true, PredYOn = true,
}

-- The mouse side buttons as keybinds. A keybind is normally an Enum.KeyCode or an Enum.UserInputType; a side
-- button is one of these tables instead (always these same two tables, so == works). vk = Windows virtual-key code.
local SIDE = {
	{ kind = "side", name = "Mouse4", vk = 0x05 }, -- back button
	{ kind = "side", name = "Mouse5", vk = 0x06 }, -- forward button
}
local SIDE_BY_NAME = {}
for i = 1, #SIDE do
	SIDE_BY_NAME[SIDE[i].name] = SIDE[i]
end

---------------------------------------------------------------------
-- THE ENGINE
---------------------------------------------------------------------
local function createSilent(userOpts)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UIS = game:GetService("UserInputService")
	local player = Players.LocalPlayer
	local STEP_NAME = string.format("Y1SilentStep_%d_%d", math.floor(os.clock() * 1000), math.random(1, 1000000))

	local S = {}
	for k, v in pairs(CONFIG) do
		S[k] = v
	end

	local running, armed = true, false
	local conns, stateCbs, lastNote = {}, {}, ""
	local target = nil -- { plr, info, part, point, off, dist, health }
	local lockPlr = nil -- the sticky lock: the player stayed on until he is no longer valid

	local function notify()
		local key = tostring(S.Enabled) .. tostring(armed) .. tostring(target ~= nil)
		if key == lastNote then
			return
		end
		lastNote = key
		for i = 1, #stateCbs do
			pcall(stateCbs[i], S.Enabled, armed, target ~= nil)
		end
	end

	-- Reading the mouse side buttons (see the top of the file, same as aim.lua / trigger.lua).
	local okK, keyPressed = pcall(function()
		return iskeypressed
	end)
	if not okK or type(keyPressed) ~= "function" then
		okK, keyPressed = pcall(function()
			return iskeydown
		end)
	end
	if not okK or type(keyPressed) ~= "function" then
		keyPressed = nil
	end
	local okA, rbxActive = pcall(function()
		return isrbxactive
	end)
	if not okA or type(rbxActive) ~= "function" then
		rbxActive = nil
	end
	local sideFailed = false

	-- true / false = the side button is down / up, nil = it cannot be read here
	local function readSide(sb)
		if keyPressed == nil or sideFailed then
			return nil
		end
		if rbxActive ~= nil then
			local okW, active = pcall(rbxActive)
			if okW and active == false then
				return false
			end
		end
		local ok, down = pcall(keyPressed, sb.vk)
		if not ok then
			sideFailed = true
			return nil
		end
		if type(down) == "number" then
			return down ~= 0
		end
		return down == true
	end

	local function holdingTool()
		local char = player.Character
		return char and char:FindFirstChildOfClass("Tool") or nil
	end

	local function setArmed(v)
		if not S.Enabled or not running then
			v = false
		end
		armed = v
		if not v then
			target, lockPlr = nil, nil
		end
		notify()
	end

	local function refreshArmed()
		setArmed(S.Enabled and S.Mode == "Always")
	end

	-- The keybind was pressed / released (by a keyboard key, a mouse button, or a side button).
	local function bindDown()
		if not running or not S.Enabled or S.Mode == "Always" then
			return
		end
		setArmed(S.Mode == "Hold" or not armed)
	end

	local function bindUp()
		if running and S.Mode == "Hold" then
			setArmed(false)
		end
	end

	-- A side button never arrives as an input event, so while one is the keybind it is checked every frame.
	local sideDown = false
	local function pollSide()
		local key = S.Key
		if type(key) ~= "table" then
			sideDown = false
			return
		end
		local down = readSide(key)
		if down == nil then
			return
		end
		if down and not sideDown then
			sideDown = true
			bindDown()
		elseif not down and sideDown then
			sideDown = false
			bindUp()
		end
	end

	---------------------------------------------------------------------
	-- checks (same rules as aim.lua / trigger.lua)
	---------------------------------------------------------------------
	local clsCache = {}

	local function isKnocked(char)
		local be = char:FindFirstChild("BodyEffects")
		if be == nil then
			local folder = workspace:FindFirstChild("Players")
			local model = folder and folder:FindFirstChild(char.Name)
			be = model and model:FindFirstChild("BodyEffects")
		end
		local ko = be and be:FindFirstChild("K.O")
		return (ko and ko:IsA("BoolValue") and ko.Value) or false
	end

	-- "ok" = can be aimed at, anything else = not a target
	local function classify(plr, char, hum)
		local c = clsCache[char]
		if c ~= nil then
			return c
		end
		local result = "ok"
		if hum.Health <= 0 or (S.KnockedCheck and isKnocked(char)) then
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

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.IgnoreWater = true
	local exBuf = {}

	-- set true for the one workspace:Raycast call below so our own Raycast hook (Method = "Raycast") never
	-- redirects our own visibility check: that check needs the real ray, not the faked one.
	local suppressHook = false

	-- true when nothing solid is between origin and point (other players and invisible parts do not count)
	local function visible(origin, point, char)
		local d = point - origin
		local m = d.Magnitude
		if m < 0.1 then
			return true
		end
		local dir = d.Unit * (m + 1.5)
		table.clear(exBuf)
		if player.Character then
			exBuf[1] = player.Character
		end
		for _ = 1, 10 do
			rayParams.FilterDescendantsInstances = exBuf
			suppressHook = true
			local res = workspace:Raycast(origin, dir, rayParams)
			suppressHook = false
			if res == nil then
				return true
			end
			local inst = res.Instance
			if inst:IsDescendantOf(char) then
				return true
			end
			local model = inst:FindFirstAncestorOfClass("Model")
			local hum = model and model:FindFirstChildOfClass("Humanoid")
			if hum then
				exBuf[#exBuf + 1] = model
			elseif inst.Transparency >= 0.95 and not inst.CanCollide then
				exBuf[#exBuf + 1] = inst
			else
				return false
			end
		end
		return false
	end

	local function refPoint(cam)
		local m = S.CrosshairMode
		if m == "Center" or (m == "Auto" and UIS.MouseBehavior == Enum.MouseBehavior.LockCenter) then
			local vs = cam.ViewportSize
			return Vector2.new(vs.X / 2, vs.Y / 2)
		end
		return UIS:GetMouseLocation()
	end

	local function originPos(cam)
		local char = player.Character
		local rootPart = char and char:FindFirstChild("HumanoidRootPart")
		return rootPart and rootPart.Position or cam.CFrame.Position
	end

	-- where a moving target will be: its velocity times a lead time, per screen axis (same as aim.lua)
	local function leadVector(info, cam)
		local stamp = os.clock()
		if info.sv == nil or stamp - info.svAt > 0.25 then
			info.sv, info.svAt = info.root.AssemblyLinearVelocity, stamp
		elseif stamp - info.svAt > 0.001 then
			info.sv = info.sv:Lerp(info.root.AssemblyLinearVelocity, 0.25)
			info.svAt = stamp
		end
		local vel = info.sv
		if vel.Magnitude < 1 then
			return Vector3.new(0, 0, 0)
		end
		local tx = S.PredXOn and (S.PredX * PRED_SEC) or 0
		local ty = S.PredYOn and (S.PredY * PRED_SEC) or 0
		if tx <= 0 and ty <= 0 then
			return Vector3.new(0, 0, 0)
		end
		local tz = math.max(tx, ty)
		local right, up, look = cam.CFrame.RightVector, cam.CFrame.UpVector, cam.CFrame.LookVector
		local a = right * (vel:Dot(right) * tx) + up * (vel:Dot(up) * ty) + look * (vel:Dot(look) * tz)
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
		local hum, root = char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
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

	-- the body parts, by the name shown in the Aim Part list. R15 and R6 characters are both handled (same
	-- list as aim.lua).
	local PART_NAMES = {
		["Head"] = { "Head" },
		["Torso"] = { "UpperTorso", "Torso", "HumanoidRootPart" },
		["Right Arm"] = { "RightUpperArm", "Right Arm", "RightLowerArm", "RightHand" },
		["Left Arm"] = { "LeftUpperArm", "Left Arm", "LeftLowerArm", "LeftHand" },
		["Right Leg"] = { "RightUpperLeg", "Right Leg", "RightLowerLeg", "RightFoot" },
		["Left Leg"] = { "LeftUpperLeg", "Left Leg", "LeftLowerLeg", "LeftFoot" },
	}
	local BODY_KEYS = { "Head", "Torso", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }

	-- one body part of a character (looked up once, then remembered), or nil
	local function getPart(info, key)
		local cache = info.parts
		if cache == nil then
			cache = {}
			info.parts = cache
		end
		local p = cache[key]
		if p ~= nil and p.Parent == info.char then
			return p
		end
		local names = PART_NAMES[key]
		for i = 1, #names do
			local found = info.char:FindFirstChild(names[i])
			if found and found:IsA("BasePart") then
				cache[key] = found
				return found
			end
		end
		return nil
	end

	-- the part to aim at, or nil
	local function pickPart(cam, info, ref, keep)
		local want = S.AimPart
		if PART_NAMES[want] then
			return getPart(info, want) or getPart(info, "Torso") or getPart(info, "Head")
		end

		if want == "Randomized" then
			-- a random body part, picked again every 0.6 - 1.4 seconds (not every frame: that would shake)
			local stamp = os.clock()
			if info.rndKey == nil or info.rndUntil == nil or stamp >= info.rndUntil then
				info.rndKey = BODY_KEYS[math.random(1, #BODY_KEYS)]
				info.rndUntil = stamp + 0.6 + math.random() * 0.8
			end
			return getPart(info, info.rndKey) or getPart(info, "Torso") or getPart(info, "Head")
		end

		-- Closest: whichever body part is nearest the crosshair on screen
		local best, bestOff = nil, nil
		for i = 1, #BODY_KEYS do
			local p = getPart(info, BODY_KEYS[i])
			if p then
				local v = cam:WorldToViewportPoint(p.Position)
				local off = (Vector2.new(v.X, v.Y) - ref).Magnitude
				if bestOff == nil or off < bestOff then
					best, bestOff = p, off
				end
			end
		end
		-- keep the part aimed at last frame unless another one is clearly closer (no flipping)
		if keep and best and keep ~= best and keep.Parent == info.char then
			local kv = cam:WorldToViewportPoint(keep.Position)
			if (Vector2.new(kv.X, kv.Y) - ref).Magnitude <= bestOff + 12 then
				return keep
			end
		end
		return best
	end

	-- full check of one player: returns a target record, or nil when the player can not be aimed at right now
	-- relaxed = the sticky lock: no FOV circle and no distance limit (the target stays locked wherever he is)
	local function evaluate(cam, plr, info, ref, myPos, relaxed)
		if classify(plr, info.char, info.hum) ~= "ok" then
			return nil
		end
		local d = (info.root.Position - myPos).Magnitude
		if not relaxed and (d < S.MinDist or d > S.MaxDist) then
			return nil
		end
		local part = pickPart(cam, info, ref, target and target.plr == plr and target.part or nil)
		if not part then
			return nil
		end
		local point = part.Position + leadVector(info, cam)
		local v = cam:WorldToViewportPoint(point)
		if v.Z <= 0 then
			return nil -- behind the camera: nothing to redirect a shot toward
		end
		local screen = Vector2.new(v.X, v.Y)
		local off = (screen - ref).Magnitude
		if not relaxed and off > S.FovPx then
			return nil
		end
		if S.VisibleCheck and not visible(cam.CFrame.Position, point, info.char) then
			return nil
		end
		return { plr = plr, info = info, part = part, point = point, off = off, dist = d, health = info.hum.Health }
	end

	-- lower is better: Target By decides what counts
	local function score(t)
		local by = S.TargetBy
		if by == "Distance" then
			return t.dist -- nearest to you
		elseif by == "Health" then
			return t.health -- lowest health
		end
		return t.off -- closest to the cursor / crosshair
	end

	local function step()
		if not running or not armed then
			lockPlr = nil
			if target ~= nil then
				target = nil
				notify()
			end
			return
		end
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		if S.RequireTool and holdingTool() == nil then
			target, lockPlr = nil, nil
			notify()
			return
		end
		table.clear(clsCache)
		local ref, myPos = refPoint(cam), originPos(cam)

		local best = nil
		local locked = false
		if S.Sticky and lockPlr then
			-- the lock holds while the player is valid; walls / off screen only pause (best stays nil)
			local info = lockPlr.Parent and getInfo(lockPlr)
			if info and classify(lockPlr, info.char, info.hum) == "ok" then
				locked = true
				best = evaluate(cam, lockPlr, info, ref, myPos, true)
			else
				lockPlr = nil -- dead, knocked, blocked by a check or gone: let go
			end
		elseif not S.Sticky then
			lockPlr = nil
		end

		if not locked then
			local bestScore = nil
			local all = Players:GetPlayers()
			for i = 1, #all do
				local plr = all[i]
				local info = plr ~= player and getInfo(plr)
				if info then
					local t = evaluate(cam, plr, info, ref, myPos)
					if t then
						local sc = score(t)
						if bestScore == nil or sc < bestScore then
							best, bestScore = t, sc
						end
					end
				end
			end

			-- do not hop between two players that score about the same: switch only when clearly better
			if best and target and target.plr ~= best.plr and target.plr.Parent then
				local curInfo = getInfo(target.plr)
				local cur = curInfo and evaluate(cam, target.plr, curInfo, ref, myPos)
				if cur and score(best) > score(cur) * 0.75 then
					best = cur
				end
			end
			if S.Sticky and best then
				lockPlr = best.plr -- lock on: from now on only this player
			end
		end

		local had = target ~= nil
		target = best
		if had ~= (target ~= nil) then
			notify()
		end
	end

	---------------------------------------------------------------------
	-- REDIRECT HOOKS
	---------------------------------------------------------------------
	local hookMode = nil -- nil / "modern" (hookmetamethod) / "legacy" (getrawmetatable)
	local oldIndex, oldNamecall = nil, nil
	local indexUsable, raycastUsable = false, false -- could this executor install / drive that hook at all
	local redirectCount, lastRedirectAt = 0, -10
	local rollAt, rollOk = -10, false

	-- the single gating decision both hooks use: nil = pass through untouched, a target record = redirect to it
	local function wantRedirect()
		if not (running and armed and S.Enabled) then
			return nil
		end
		local t = target
		if t == nil or t.part == nil or t.part.Parent == nil then
			return nil
		end
		local now = os.clock()
		if now - rollAt > ROLL_HOLD then
			rollAt = now
			rollOk = math.random(1, 100) <= S.HitChance
		end
		if not rollOk then
			return nil
		end
		return t
	end

	local function wrapClosure(fn)
		local okNC, nc = pcall(function()
			return newcclosure
		end)
		if okNC and type(nc) == "function" then
			local okW, wrapped = pcall(nc, fn)
			if okW and type(wrapped) == "function" then
				return wrapped
			end
		end
		return fn
	end

	local function indexHook(self, key)
		if key == "Hit" or key == "Target" then
			if S.Method == "Regular" then
				local okMouse, isMouse = pcall(function()
					return self:IsA("Mouse")
				end)
				if okMouse and isMouse then
					local t = wantRedirect()
					if t then
						redirectCount = redirectCount + 1
						lastRedirectAt = os.clock()
						if key == "Target" then
							return t.part
						end
						return CFrame.new(t.point)
					end
				end
			end
		end
		return oldIndex(self, key)
	end

	local okGN, gnm = pcall(function()
		return getnamecallmethod
	end)
	if not (okGN and type(gnm) == "function") then
		gnm = nil
	end

	local function namecallHook(self, ...)
		if gnm ~= nil and not suppressHook then
			local okM, method = pcall(gnm)
			if okM and method == "Raycast" and self == workspace and S.Method == "Raycast" then
				local t = wantRedirect()
				if t then
					local args = { ... }
					local origin, dir = args[1], args[2]
					if typeof(origin) == "Vector3" and typeof(dir) == "Vector3" then
						redirectCount = redirectCount + 1
						lastRedirectAt = os.clock()
						local point = t.point
						local toPoint = point - origin
						local mat = Enum.Material.Plastic
						pcall(function()
							mat = t.part.Material
						end)
						return {
							Instance = t.part,
							Position = point,
							Normal = (toPoint.Magnitude > 0.01) and -toPoint.Unit or Vector3.new(0, 1, 0),
							Material = mat,
							Distance = toPoint.Magnitude,
						}
					end
				end
			end
		end
		return oldNamecall(self, ...)
	end

	local function installHooks()
		local wrappedIndex, wrappedNamecall = wrapClosure(indexHook), wrapClosure(namecallHook)

		local okHM, hm = pcall(function()
			return hookmetamethod
		end)
		if okHM and type(hm) == "function" then
			local ok1, old1 = pcall(hm, game, "__index", wrappedIndex)
			local ok2, old2 = pcall(hm, game, "__namecall", wrappedNamecall)
			if ok1 and ok2 and type(old1) == "function" and type(old2) == "function" then
				oldIndex, oldNamecall, hookMode = old1, old2, "modern"
			end
		end

		if hookMode == nil then
			local okRaw, getraw = pcall(function()
				return getrawmetatable
			end)
			local okSet, setro = pcall(function()
				return setreadonly
			end)
			if okRaw and okSet and type(getraw) == "function" and type(setro) == "function" then
				local okMt, mt = pcall(getraw, game)
				if okMt and mt then
					local okOldI, oi = pcall(function()
						return mt.__index
					end)
					local okOldN, on = pcall(function()
						return mt.__namecall
					end)
					if okOldI and okOldN and type(oi) == "function" and type(on) == "function" then
						oldIndex, oldNamecall = oi, on
						local okPatch = pcall(function()
							setro(mt, false)
							mt.__index = wrappedIndex
							mt.__namecall = wrappedNamecall
							setro(mt, true)
						end)
						if okPatch then
							hookMode = "legacy"
						end
					end
				end
			end
		end

		indexUsable = hookMode ~= nil
		raycastUsable = hookMode ~= nil and gnm ~= nil
		if hookMode == nil then
			warn("[silent] could not hook __index / __namecall on this executor (no hookmetamethod and no "
				.. "getrawmetatable + setreadonly). Silent Aim will compute targets but cannot redirect anything.")
		elseif gnm == nil then
			warn("[silent] this executor has no getnamecallmethod, so the Raycast method cannot work. "
				.. "Use the Regular method instead, or tell me the executor name.")
		end
	end

	local function uninstallHooks()
		if hookMode == "modern" then
			pcall(function()
				hookmetamethod(game, "__index", oldIndex)
				hookmetamethod(game, "__namecall", oldNamecall)
			end)
		elseif hookMode == "legacy" then
			pcall(function()
				local okRaw, getraw = pcall(function()
					return getrawmetatable
				end)
				local okSet, setro = pcall(function()
					return setreadonly
				end)
				if okRaw and okSet then
					local mt = getraw(game)
					setro(mt, false)
					mt.__index = oldIndex
					mt.__namecall = oldNamecall
					setro(mt, true)
				end
			end)
		end
		hookMode = nil
	end

	installHooks()

	pcall(function()
		RunService:UnbindFromRenderStep(STEP_NAME)
	end)
	-- as early as possible in the frame, so the target is fresh before any game script reads Mouse.Hit or
	-- casts its own ray this same frame
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.First.Value - 1, function()
		step()
	end)
	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		pollSide() -- a mouse side button as the keybind
	end)

	local function matches(input, bind)
		if type(bind) == "table" then
			return false -- a side button never comes through UserInputService (pollSide handles it)
		end
		if bind.EnumType == Enum.KeyCode then
			return input.KeyCode == bind
		end
		return input.UserInputType == bind
	end

	conns[#conns + 1] = UIS.InputBegan:Connect(function(input, processed)
		if not running or not S.Enabled or S.Mode == "Always" or not matches(input, S.Key) then
			return
		end
		if processed and S.Key.EnumType == Enum.KeyCode then
			return
		end
		bindDown()
	end)

	conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
		if running and S.Mode == "Hold" and matches(input, S.Key) then
			bindUp()
		end
	end)

	local api = { Settings = S }

	function api:Set(name, value)
		if type(name) ~= "string" or CONFIG[name] == nil then
			return false
		end
		if name == "Key" then
			if type(value) == "string" and SIDE_BY_NAME[value] then
				value = SIDE_BY_NAME[value] -- "Mouse4" / "Mouse5"
			end
			local isSide = type(value) == "table" and SIDE_BY_NAME[value.name] == value
			if not isSide and (typeof(value) ~= "EnumItem" or (value.EnumType ~= Enum.KeyCode and value.EnumType ~= Enum.UserInputType)) then
				return false
			end
			S.Key = value
			sideDown = isSide and (readSide(value) == true) or false
			setArmed(false)
			return true
		end
		if name == "FovColor" or name == "FovFillColor" then
			if typeof(value) ~= "Color3" then
				return false
			end
			S[name] = value
			return true
		end
		if ENUMS[name] then
			for _, opt in ipairs(ENUMS[name]) do
				if opt == value then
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
		if RANGES[name] and type(value) == "number" then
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

	-- name of the player currently locked for redirecting, nil = no target
	function api:GetTarget()
		return target and target.plr.Name or nil
	end

	-- can the mouse side buttons be read on this executor? (needs iskeypressed or iskeydown)
	function api:SideButtonsAvailable()
		return keyPressed ~= nil and not sideFailed
	end

	-- true / false = a side button (one of SIDE) is down / up, nil = it cannot be read
	function api:ReadSide(sb)
		return readSide(sb)
	end

	function api:OnState(fn)
		if type(fn) == "function" then
			stateCbs[#stateCbs + 1] = fn
		end
	end

	-- honest status for verifying this in the real game: which hook is installed, whether each Method could
	-- even be driven on this executor, and how many times a redirect has actually fired.
	function api:GetDebug()
		return {
			hookInstalled = hookMode ~= nil,
			hookMode = hookMode,
			hookMethodUsable = { Regular = indexUsable, Raycast = raycastUsable },
			redirectCount = redirectCount,
			lastRedirectAt = lastRedirectAt,
			hasTarget = target ~= nil,
			targetName = target and target.plr.Name or nil,
		}
	end

	function api:Unload()
		if not running then
			return
		end
		running, armed, S.Enabled, target, lockPlr = false, false, false, nil, nil
		pcall(function()
			RunService:UnbindFromRenderStep(STEP_NAME)
		end)
		uninstallHooks()
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns, stateCbs = {}, {}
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
local Silent = {}

local KEY_SHORT = {
	LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift", RightShift = "RShift",
	LeftAlt = "LAlt", RightAlt = "RAlt", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
	Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Return = "Enter", Backquote = "`",
}

local function sl(key, name, step, fmt)
	return { key = key, name = name, step = step, fmt = fmt, min = RANGES[key][1], max = RANGES[key][2] }
end

-- switch = the setting the square turns on / off, key = shows the key box, dropdown = an enum setting shown as
-- a drop-down box, inline = sliders right under the row, panel = what the row's pop-out holds
local SECTIONS = {
	{ title = "silent", rows = {
		{ id = "silent", title = "Silent Aim", switch = "Enabled", key = true, panel = "main" },
		{ id = "tool", title = "Require Tool", switch = "RequireTool" },
		{ id = "sticky", title = "Sticky Target", switch = "Sticky" },
	} },
	{ title = "options", rows = {
		{ id = "method", title = "Method", dropdown = "Method", dropW = 115 },
		{ id = "part", title = "Aim Part", dropdown = "AimPart", dropW = 135 },
		{ id = "targetby", title = "Target By", dropdown = "TargetBy", dropW = 135 },
		{ id = "cross", title = "Crosshair", dropdown = "CrosshairMode", dropW = 135 },
	} },
	{ title = "fov", rows = {
		{ id = "fov", title = "Show FOV", switch = "ShowFov", swatch = "FovColor", panel = "fovcolor",
			inline = { sl("FovPx", "Radius", 5, "%d px") } },
	} },
	{ title = "checks", rows = {
		{ id = "visible", title = "Visible Check", switch = "VisibleCheck" },
		{ id = "team", title = "Team Check", switch = "TeamCheck" },
		{ id = "ff", title = "Forcefield Check", switch = "ForceFieldCheck" },
		{ id = "knocked", title = "Knocked Check", switch = "KnockedCheck", note = "[zee hood only]" },
		{ id = "health", title = "Health Check", switch = "HealthCheck",
			inline = { sl("MinHealth", "Min Health", 1, "%d") } },
	} },
	{ title = "tuning", rows = {
		{ id = "chance", title = "Hit Chance", inline = { sl("HitChance", "Chance", 5, "%d%%") } },
		{ id = "predx", title = "Prediction X-Axis", switch = "PredXOn", inline = { sl("PredX", "Amount", 1, "%d") } },
		{ id = "predy", title = "Prediction Y-Axis", switch = "PredYOn", inline = { sl("PredY", "Amount", 1, "%d") } },
		{ id = "dist", title = "Distance",
			inline = { sl("MinDist", "Min", 5, "%d"), sl("MaxDist", "Max", 5, "%d") } },
	} },
}

function Silent.build(container, ctx)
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
	local listening = nil    -- the key box that waits for a key
	local dragSlider = nil   -- set while a slider is being dragged
	local panel, drop = nil, nil   -- the open pop-out and the open drop-down list: { outer, inner, anchor, w, id }
	local showInList = {}    -- [row id] = bool, visual only for now
	local swatches = {}      -- [color setting] = the little color box on its row

	-- a second copy from an older run is stopped first
	local okEnv, env = pcall(getgenv)
	if not okEnv or type(env) ~= "table" then
		env = nil
	end
	if env and env.Y1_SILENT then
		pcall(function()
			env.Y1_SILENT:Unload()
		end)
	end
	local api = createSilent(CONFIG)
	if env then
		env.Y1_SILENT = api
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

	local list = mk("ScrollingFrame", {
		Name = "SilentList", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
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
	-- FOV circle: a round outline around the crosshair, as big as the FovPx radius (same as aim.lua)
	---------------------------------------------------------------------
	local fovGui = Instance.new("ScreenGui")
	fovGui.Name = "Y1SilentFov"
	fovGui.ResetOnSpawn = false
	fovGui.IgnoreGuiInset = true -- positions are plain viewport pixels
	fovGui.DisplayOrder = 1000
	fovGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local okH, hui = pcall(function()
		return gethui()
	end)
	if okH and typeof(hui) == "Instance" then
		fovGui.Parent = hui
	else
		fovGui.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	end
	local fov = mk("Frame", {
		Name = "SilentFov", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.fromOffset(0, 0), Visible = false, ZIndex = 60, Active = false,
	}, fovGui)
	mk("UICorner", { CornerRadius = UDim.new(1, 0) }, fov)
	local fovLine = stroke(fov, T.OUTLINE)

	local function refPointForFov(cam)
		local m = api:Get("CrosshairMode")
		if m == "Center" or (m == "Auto" and UIS.MouseBehavior == Enum.MouseBehavior.LockCenter) then
			local vs = cam.ViewportSize
			return Vector2.new(vs.X / 2, vs.Y / 2)
		end
		return UIS:GetMouseLocation()
	end

	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		if not running then
			return
		end
		if not (api:Get("ShowFov") and api:Get("Enabled")) then
			fov.Visible = false
			return
		end
		local cam = workspace.CurrentCamera
		if not cam then
			fov.Visible = false
			return
		end
		local ref = refPointForFov(cam)
		local r = api:Get("FovPx")
		fov.Size = UDim2.fromOffset(r * 2, r * 2)
		fov.Position = UDim2.fromOffset(ref.X, ref.Y)
		fovLine.Color = api:Get("FovColor")
		fovLine.Transparency = api:Get("FovTransparency") / 100
		fov.BackgroundColor3 = api:Get("FovFillColor")
		fov.BackgroundTransparency = 1 - api:Get("FovFill") / 100 -- 0 = no fill (invisible), 100 = solid
		fov.Visible = true
	end)

	---------------------------------------------------------------------
	-- FLOATS (identical mechanics to aim.lua / trigger.lua)
	---------------------------------------------------------------------
	local function newFloat(anchor, w, z, pad, gap)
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

	local function stepFloat(f)
		if not isShown(f.anchor) then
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
		elseif t == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape and not listening then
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
	-- small controls (identical to aim.lua)
	---------------------------------------------------------------------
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

	local function makeSliderTrack(parent, props)
		props.BackgroundColor3, props.BorderSizePixel = T.FACE_BOTTOM, 0
		local track = mk("Frame", props, parent)
		stroke(track, T.OUTLINE)
		local fill = mk("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, track)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.TEXT_ACTIVE, T.TEXT_IDLE) }, fill)
		return track, fill
	end

	local function nameWidth(str)
		local ok, size = pcall(function()
			return TextService:GetTextSize(str, 12, Enum.Font.Gotham, Vector2.new(1000, 100))
		end)
		return math.ceil(ok and size.X or (#str * 7))
	end

	local function addInlineSlider(parent, order, spec, labelW)
		labelW = labelW or 56
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, parent)
		text(row, spec.name, UDim2.fromOffset(0, 0), UDim2.fromOffset(labelW + 4, ROW_H), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		local valLbl = text(row, "", UDim2.new(1, -56, 0, 0), UDim2.fromOffset(44, ROW_H), Enum.Font.Gotham, 12, T.TEXT_HOVER,
			Enum.TextXAlignment.Center)
		valLbl.Visible = false
		local valBox = mk("TextBox", {
			Text = "", ClearTextOnFocus = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			Position = valLbl.Position, Size = valLbl.Size, Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = T.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Center,
		}, row)
		local track, fill = makeSliderTrack(row, {})
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, -5), Size = UDim2.new(1, 0, 0, 18) }, track)

		local function refresh()
			local v = api:Get(spec.key)
			fill.Size = UDim2.new((v - spec.min) / (spec.max - spec.min), 0, 1, 0)
			valLbl.Text = string.format(spec.fmt, v)
			if not valBox:IsFocused() then
				valBox.Text = valLbl.Text
			end
		end
		local function setValue(v)
			v = spec.min + math.floor((v - spec.min) / spec.step + 0.5) * spec.step
			api:Set(spec.key, math.clamp(v, spec.min, spec.max))
			refresh()
		end
		valBox.Focused:Connect(function()
			valBox.Text = string.format("%g", api:Get(spec.key))
			valBox.TextColor3 = T.TEXT_ACTIVE
		end)
		valBox.FocusLost:Connect(function()
			local n = tonumber(string.match(valBox.Text, "-?%d+%.?%d*"))
			valBox.TextColor3 = T.TEXT_HOVER
			if n then
				setValue(math.clamp(n, spec.min, spec.max))
			else
				refresh()
			end
			valBox.Text = string.format(spec.fmt, api:Get(spec.key))
		end)
		local function setFromX(px)
			local w = track.AbsoluteSize.X
			if w > 0 then
				setValue(spec.min + math.clamp((px - track.AbsolutePosition.X) / w, 0, 1) * (spec.max - spec.min))
			end
		end
		hit.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragSlider = setFromX
				setFromX(input.Position.X)
			end
		end)

		local function stepButton(str, x, dir)
			local b = mk("TextButton", {
				Text = str, AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.new(1, x, 0, 0),
				Size = UDim2.fromOffset(12, ROW_H), Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = T.TEXT_IDLE,
			}, row)
			local token = 0
			b.MouseEnter:Connect(function()
				b.TextColor3 = T.TEXT_HOVER
			end)
			b.MouseLeave:Connect(function()
				token = token + 1
				b.TextColor3 = T.TEXT_IDLE
			end)
			b.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					token = token + 1
					local mine = token
					setValue(api:Get(spec.key) + dir * spec.step)
					task.spawn(function()
						task.wait(0.35)
						while running and token == mine do
							setValue(api:Get(spec.key) + dir * spec.step)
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
				track.Position = UDim2.new(0, labelW + 8, 0, 6)
				track.Size = UDim2.new(1, -(labelW + 8 + 76), 0, 8)
			end
		end
		row:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
		layout()
		refresh()
	end

	local function addShowInList(parent, order, rowId)
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
		text(row, "show in list", UDim2.fromOffset(0, 0), UDim2.new(1, -30, 1, 0), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		makeSquare(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0) }, showInList[rowId] or false,
			function(on)
				showInList[rowId] = on
			end)
	end

	local function makeDropdownBox(row, key, width)
		local box = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(width or 100, 20),
			BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0, ZIndex = 3,
		}, row)
		stroke(box, Color3.fromRGB(33, 33, 39))
		local valLbl = text(box, string.lower(tostring(api:Get(key))), UDim2.fromOffset(8, 0), UDim2.new(1, -20, 1, 0), Enum.Font.Gotham, 12, T.TEXT_HOVER)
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
			for i, opt in ipairs(ENUMS[key]) do
				local chosen = api:Get(key) == opt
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
					api:Set(key, opt)
					valLbl.Text = string.lower(opt)
					closeDrop()
				end)
			end
			showFloat(f)
		end)
		return box
	end

	local function addModeDropdown(parent, order)
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
		text(row, "mode", UDim2.fromOffset(0, 0), UDim2.new(0.5, 0, 1, 0), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		makeDropdownBox(row, "Mode", 100)
	end

	local function refreshSwatches()
		for key, sw in pairs(swatches) do
			sw.BackgroundColor3 = api:Get(key)
		end
	end

	local function hexOf(c)
		return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
	end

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

	local function addColorPicker(parent, order, colorKey, alphaKey, alphaLabel)
		local SQ_H, BAR_W = 96, 14
		local h, s, v = api:Get(colorKey):ToHSV()

		local holder = mk("Frame", {
			LayoutOrder = order, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		}, parent)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, holder)

		local area = mk("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, SQ_H), BackgroundTransparency = 1 }, holder)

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

		local hexRow = mk("Frame", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, holder)
		local hexBack = mk("Frame", { Size = UDim2.new(1, -34, 1, 0), BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0 }, hexRow)
		stroke(hexBack, Color3.fromRGB(33, 33, 39))
		local hexBox = mk("TextBox", {
			Text = "", PlaceholderText = "#RRGGBB", ClearTextOnFocus = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			Position = UDim2.fromOffset(7, 0), Size = UDim2.new(1, -10, 1, 0), Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = T.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Left,
		}, hexBack)
		text(hexRow, "hex", UDim2.new(1, -30, 0, 0), UDim2.fromOffset(30, 20), Enum.Font.Gotham, 12, T.TEXT_IDLE, Enum.TextXAlignment.Right)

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
			api:Set(colorKey, Color3.fromHSV(h, s, v))
			refreshSwatches()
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

		addInlineSlider(holder, 3, sl(alphaKey, alphaLabel or "Transparency", 1, "%d"), nameWidth(alphaLabel or "Transparency"))

		place()
	end

	local function fillPanel(inner, row)
		if row.panel == "main" then
			addShowInList(inner, 1, row.id)
			addModeDropdown(inner, 2)
		elseif row.panel == "fovcolor" then
			local tabs = mk("Frame", {
				LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 24), BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0,
			}, inner)
			stroke(tabs, Color3.fromRGB(33, 33, 39))
			local pill = mk("Frame", {
				Name = "Selected", BackgroundColor3 = WHITE, BorderSizePixel = 0,
				Position = UDim2.new(0, 2, 0, 2), Size = UDim2.new(0.5, -3, 1, -4), ZIndex = 2,
			}, tabs)
			mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.FACE_TOP, T.FACE_BOTTOM) }, pill)
			stroke(pill, T.INNER_LINE)
			local SLIDE = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			local body = mk("Frame", {
				LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
			}, inner)
			local buttons, current = {}, nil
			local function show(which)
				if current == which then
					return
				end
				current = which
				for name, b in pairs(buttons) do
					tw(b, FAST, { TextColor3 = name == which and T.TEXT_ACTIVE or T.TEXT_IDLE })
				end
				tw(pill, SLIDE, { Position = which == "outline" and UDim2.new(0, 2, 0, 2) or UDim2.new(0.5, 1, 0, 2) })
				body:ClearAllChildren()
				if which == "outline" then
					addColorPicker(body, 1, "FovColor", "FovTransparency")
				else
					addColorPicker(body, 1, "FovFillColor", "FovFill", "Fill")
				end
			end
			for i, name in ipairs({ "outline", "fill" }) do
				local b = mk("TextButton", {
					Text = name, AutoButtonColor = false, Size = UDim2.fromScale(0.5, 1), Position = UDim2.fromScale(i == 1 and 0 or 0.5, 0),
					BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3,
					Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.TEXT_IDLE,
				}, tabs)
				buttons[name] = b
				b.MouseEnter:Connect(function()
					if current ~= name then
						tw(b, FAST, { TextColor3 = T.TEXT_HOVER })
					end
				end)
				b.MouseLeave:Connect(function()
					if current ~= name then
						tw(b, FAST, { TextColor3 = T.TEXT_IDLE })
					end
				end)
				b.Activated:Connect(function()
					show(name)
				end)
			end
			show("outline")
		end
	end

	local function toggleRowPanel(anchor, row)
		if panel and panel.id == row.id then
			closePanel()
			return
		end
		closePanel()
		local f = newFloat(anchor, PANEL_W, 80, 8, 8)
		f.id = row.id
		panel = f
		fillPanel(f.inner, row)
		showFloat(f)
	end

	---------------------------------------------------------------------
	-- key box (identical mechanics to aim.lua / trigger.lua)
	---------------------------------------------------------------------
	local function keyText()
		local k = api:Get("Key")
		if k == nil or k == Enum.KeyCode.Unknown then
			return "[None]"
		end
		if type(k) == "table" then
			return "[" .. k.name .. "]"
		end
		if k.EnumType == Enum.KeyCode then
			return "[" .. (KEY_SHORT[k.Name] or k.Name) .. "]"
		end
		return "[" .. string.gsub(k.Name, "Button", "") .. "]"
	end

	local function keyColor()
		return api:Get("Key") == Enum.KeyCode.Unknown and T.TEXT_IDLE or T.TEXT_HOVER
	end

	local function keyWidth(str)
		local ok, size = pcall(function()
			return TextService:GetTextSize(str, 12, Enum.Font.Gotham, Vector2.new(1000, 100))
		end)
		return math.max(30, math.ceil((ok and size.X or (#str * 7)) + 10))
	end

	local function fitKey(btn, str)
		btn.Text = str
		tw(btn, FAST, { Size = UDim2.fromOffset(keyWidth(str), ROW_H) })
	end

	local function finishListen(value)
		local btn = listening
		if not btn then
			return
		end
		listening = nil
		api:Set("Key", value)
		btn.TextColor3 = keyColor()
		fitKey(btn, keyText())
	end

	conns[#conns + 1] = UIS.InputBegan:Connect(function(input)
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
		finishListen(value)
	end)

	local sideHeld, watching = {}, nil
	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		if not running then
			return
		end
		if not listening then
			watching = nil
			return
		end
		if not api:SideButtonsAvailable() then
			return
		end
		if watching ~= listening then
			watching = listening
			for i = 1, #SIDE do
				sideHeld[i] = api:ReadSide(SIDE[i]) == true
			end
			return
		end
		for i = 1, #SIDE do
			local down = api:ReadSide(SIDE[i]) == true
			if down and not sideHeld[i] then
				finishListen(SIDE[i])
				return
			end
			sideHeld[i] = down
		end
	end)

	---------------------------------------------------------------------
	-- rows (identical mechanics to aim.lua)
	---------------------------------------------------------------------
	local function buildRow(parent, order, row)
		local r = mk("Frame", { Name = row.id, LayoutOrder = order, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, parent)
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Size = UDim2.fromScale(1, 1) }, r)
		local labelX = row.switch and 20 or 0
		local nameLbl = text(r, row.title, UDim2.fromOffset(labelX, 0), UDim2.new(1, -labelX - 70, 1, 0), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		nameLbl.ZIndex = 2

		if row.dropdown then
			local dw = row.dropW or 160
			nameLbl.Size = UDim2.new(1, -(dw + 10), 1, 0)
			makeDropdownBox(r, row.dropdown, dw)
		end

		if row.note then
			local nl = text(r, row.note, UDim2.fromOffset(labelX + nameWidth(row.title) + 6, 0), UDim2.fromOffset(110, ROW_H),
				Enum.Font.Gotham, 10, Color3.fromRGB(85, 85, 94))
			nl.ZIndex = 2
		end

		local anchor = r
		local on = row.switch and api:Get(row.switch) and true or false
		local function openThis()
			if row.panel then
				toggleRowPanel(anchor, row)
			end
		end
		hit.MouseButton2Click:Connect(openThis)
		if not row.switch and row.panel then
			hit.MouseButton1Click:Connect(openThis)
		end

		if row.switch then
			if on then
				nameLbl.TextColor3 = T.TEXT_ACTIVE
			end
			local box = makeSquare(r, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), ZIndex = 2 }, on,
				function(v)
					on = v
					api:Set(row.switch, v)
					tw(nameLbl, FAST, { TextColor3 = v and T.TEXT_ACTIVE or T.TEXT_IDLE })
				end)
			box.MouseButton2Click:Connect(openThis)
		end

		if row.swatch then
			local sw = mk("TextButton", {
				Name = "Swatch", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(18, 12), BackgroundColor3 = api:Get(row.swatch),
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
			swatches[row.swatch] = sw
			anchor = sw
		end

		if row.key then
			local k = mk("TextButton", {
				AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(keyWidth(keyText()), ROW_H), BackgroundTransparency = 1, Font = Enum.Font.Gotham,
				TextSize = 12, Text = keyText(), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 2, TextColor3 = keyColor(),
			}, r)
			k.MouseEnter:Connect(function()
				if listening ~= k then
					k.TextColor3 = T.TEXT_ACTIVE
				end
			end)
			k.MouseLeave:Connect(function()
				if listening ~= k then
					k.TextColor3 = keyColor()
				end
			end)
			k.Activated:Connect(function()
				local wasMe = listening == k
				if listening then
					fitKey(listening, keyText())
					listening = nil
				end
				if wasMe then
					return
				end
				listening = k
				k.TextColor3 = T.TEXT_ACTIVE
				fitKey(k, "[...]")
			end)
			k.MouseButton2Click:Connect(openThis)
			anchor = k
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
		if si > 1 then
			mk("Frame", {
				Name = "Divider" .. si, LayoutOrder = si * 2 - 1, Size = UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = T.INNER_LINE, BorderSizePixel = 0,
			}, list)
		end
		local box = mk("Frame", {
			Name = sec.title, LayoutOrder = si * 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1, BorderSizePixel = 0,
		}, list)
		mk("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2) }, box)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, box)
		local head = mk("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1 }, box)
		text(head, sec.title, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 14), Enum.Font.GothamBold, 12, T.TEXT_ACTIVE)
		local n = 1
		for _, row in ipairs(sec.rows) do
			n = n + 1
			buildRow(box, n, row)
			local labelW = 0
			for _, spec in ipairs(row.inline or {}) do
				labelW = math.max(labelW, nameWidth(spec.name))
			end
			for _, spec in ipairs(row.inline or {}) do
				n = n + 1
				addInlineSlider(box, n, spec, labelW)
			end
		end
	end

	local function unload()
		if not running then
			return
		end
		running = false
		closePanel()
		pcall(function()
			api:Unload()
		end)
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		if env and env.Y1_SILENT == api then
			env.Y1_SILENT = nil
		end
		if fov.Parent then
			fovGui:Destroy()
		end
		if list.Parent then
			list:Destroy()
		end
	end

	return { Api = api, Unload = unload }
end

return Silent
