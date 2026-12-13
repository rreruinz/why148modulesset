-- tabs/combat/combat.lua  (repo: rreruinz/why148modulesset, path: tabs/combat/combat.lua)
-- Roblox Lua. Built into the "Combat" tab of the main panel by hub_panels.lua.
--
-- Two backgrounds on top of the dots, both dark with a soft gradient (slightly lighter at the top,
-- darker toward the bottom). The top of the left box and the top of the right side's tabs are at the same
-- height, and both end at the bottom of the page, so the right side (tabs + background together) is exactly
-- as tall as the left box:
--   * LEFT:  "Aim". Its page is built from tabs/combat/aim.lua (downloaded from the same repo).
--   * RIGHT: two tabs, "Silent" and "Trigger", joined to the background under them. Their pages are built from
--     tabs/combat/silent.lua and tabs/combat/trigger.lua (downloaded from the same repo).
--
-- hub_panels.lua calls  build(page, ctx)  once. ctx = { Make, Theme, Load, Width, Height }
--   ctx.Make(class, props, parent)   creates an instance
--   ctx.Load(path)                   downloads + runs another file of the repo, returns its module (or nil, error)
-- build() returns a table with the containers and an Unload function:
--   { Aim = <Frame>, Silent = <Frame>, Trigger = <Frame>, Unload = function }
--
-- aim.lua, silent.lua and trigger.lua each return a module with  build(page, ctx)  (optionally returning a
-- table with an Unload function, which is called when this tab is unloaded).

local Module = {}

function Module.build(page, ctx)
	local mk = ctx.Make
	local T = ctx.Theme or {}
	local TweenService = game:GetService("TweenService")
	local CollectionService = game:GetService("CollectionService")
	local NO_DRAG = ctx.NoDragTag or "HubNoDrag" -- tagged objects never start dragging the panel (see hub_panels.lua)

	local PAD, GAP = 10, 10 -- space around the boxes / between the two columns
	local TAB_H, TAB_W = 22, 64 -- the Silent / Trigger tabs
	local TITLE_H = 16 -- room above the "Aim" box for its title

	-- box look: lighter at the top, darker at the bottom (keep the difference small)
	local BOX_TOP = Color3.fromRGB(28, 28, 32)
	local BOX_BOTTOM = Color3.fromRGB(12, 12, 14)
	local BOX_LINE = Color3.fromRGB(48, 48, 55)
	local IDLE_TOP = Color3.fromRGB(19, 19, 22)
	local IDLE_BOTTOM = Color3.fromRGB(12, 12, 14)
	local TEXT_ON = T.TEXT_ACTIVE or Color3.fromRGB(255, 255, 255)
	local TEXT_OFF = T.TEXT_IDLE or Color3.fromRGB(135, 135, 145)
	local TEXT_HOVER = T.TEXT_HOVER or Color3.fromRGB(195, 195, 205)

	local function stroke(obj)
		return mk("UIStroke", {
			Color = BOX_LINE, Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter,
		}, obj)
	end

	-- a dark box with the soft top-to-bottom gradient and a thin outline
	local function makeBox(x, y, w, h, name)
		-- the box is an overlay over the dotted background: tagged NO_DRAG (the hub ignores presses on it, so the
		-- hold / drag effect only starts on the dotted background) and Active so clicks do not go through it
		local box = mk("Frame", {
			Name = name, BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0, Active = true,
			Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), ZIndex = 1,
		}, page)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(BOX_TOP, BOX_BOTTOM) }, box)
		stroke(box)
		CollectionService:AddTag(box, NO_DRAG)
		return box
	end

	local colW = math.floor((ctx.Width - PAD * 2 - GAP) / 2)
	local fullH = ctx.Height - PAD * 2 -- the height of a whole column (title / tabs row + box)
	local boxY, boxH = PAD + TITLE_H, fullH - TITLE_H -- the left box; the right side (tabs + background) uses the same top and height
	local leftX, rightX = PAD, PAD + colW + GAP

	-- ---------------------------------------------------------
	-- LEFT: "Aim"
	-- ---------------------------------------------------------
	mk("TextLabel", {
		Name = "AimTitle", BackgroundTransparency = 1, BorderSizePixel = 0, Text = "Aim", Font = Enum.Font.Gotham,
		TextSize = 12, TextColor3 = TEXT_ON, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center,
		Position = UDim2.fromOffset(leftX + 1, PAD), Size = UDim2.fromOffset(colW, TITLE_H),
	}, page)
	local aimBox = makeBox(leftX, boxY, colW, boxH, "AimBox")
	local aimBody = mk("Frame", {
		Name = "AimBody", BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 1, -16),
	}, aimBox)
	local aimW, aimH = colW - 16, boxH - 16

	-- ---------------------------------------------------------
	-- RIGHT: tabs "Silent" and "Trigger" on top of the background. The tabs' height is part of the right side:
	-- the tabs start at the top of the left box, the background starts 1px under the top of the tabs (so they
	-- join it) and both end at the bottom of the left box.
	-- ---------------------------------------------------------
	local rightBoxY = boxY + TAB_H - 1
	local rightBoxH = boxH - (TAB_H - 1)
	local rightBox = makeBox(rightX, rightBoxY, colW, rightBoxH, "TabBox")

	local pageW, pageH = colW - 16, rightBoxH - 16
	local TABS = {
		{ name = "Silent", file = "tabs/combat/silent.lua" },
		{ name = "Trigger", file = "tabs/combat/trigger.lua" },
	}

	local tabs, bodies, handles = {}, {}, {}
	local current = 0

	-- a small strip that hides the box outline under the selected tab, so the tab and the box look like one piece
	local joint = mk("Frame", {
		Name = "Joint", BackgroundColor3 = BOX_TOP, BorderSizePixel = 0, ZIndex = 4,
		Size = UDim2.fromOffset(TAB_W, 2),
		Position = UDim2.fromOffset(rightX, rightBoxY),
	}, page)

	local function paintTabs(animate)
		for i, tab in ipairs(tabs) do
			local active = (i == current)
			tab.gradient.Color = active and ColorSequence.new(BOX_TOP, BOX_TOP) or ColorSequence.new(IDLE_TOP, IDLE_BOTTOM)
			tab.over = tab.over and not active
			local color = active and TEXT_ON or (tab.over and TEXT_HOVER or TEXT_OFF)
			if animate then
				TweenService:Create(tab.button, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextColor3 = color }):Play()
			else
				tab.button.TextColor3 = color
			end
			bodies[i].Visible = active
		end
		joint.Position = UDim2.fromOffset(rightX + (current - 1) * (TAB_W + 2), rightBoxY)
	end

	for i, info in ipairs(TABS) do
		local tabPos, tabSize = UDim2.fromOffset(rightX + (i - 1) * (TAB_W + 2), boxY), UDim2.fromOffset(TAB_W, TAB_H)

		-- the tab's face (gradient + outline) is its own frame BEHIND the button. A UIGradient tints the text of the
		-- object it sits on too, so with the dark gradient on the button itself the text came out black.
		local face = mk("Frame", {
			Name = info.name .. "Face", BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0,
			Position = tabPos, Size = tabSize, ZIndex = 2,
		}, page)
		local tab = { gradient = mk("UIGradient", { Rotation = 90 }, face), over = false }
		stroke(face)
		CollectionService:AddTag(face, NO_DRAG)

		-- the button only carries the text ("Silent" / "Trigger")
		local button = mk("TextButton", {
			Name = info.name, AutoButtonColor = false, Selectable = false, BorderSizePixel = 0, BackgroundTransparency = 1,
			Text = info.name, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = TEXT_OFF,
			Position = tabPos, Size = tabSize, ZIndex = 5,
		}, page)
		tab.button = button
		tabs[i] = tab

		-- this tab's empty page (the module for it is built into it below)
		bodies[i] = mk("Frame", {
			Name = info.name .. "Body", BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false,
			Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 1, -16),
		}, rightBox)

		button.MouseEnter:Connect(function()
			tab.over = true
			paintTabs(true)
		end)
		button.MouseLeave:Connect(function()
			tab.over = false
			paintTabs(true)
		end)
		button.MouseButton1Click:Connect(function()
			game:GetService("GuiService").SelectedObject = nil
			current = i
			paintTabs(true)
		end)
	end
	current = 1
	paintTabs(false)

	-- ---------------------------------------------------------
	-- load aim.lua (left box) and silent.lua / trigger.lua (right tabs) from the repo and build them into their pages
	-- ---------------------------------------------------------
	local LOADS = {
		{ file = "tabs/combat/aim.lua", body = aimBody, w = aimW, h = aimH },
		{ file = TABS[1].file, body = bodies[1], w = pageW, h = pageH },
		{ file = TABS[2].file, body = bodies[2], w = pageW, h = pageH },
	}

	for _, info in ipairs(LOADS) do
		task.spawn(function()
			local mod, err = ctx.Load(info.file)
			if not mod then
				warn("[combat] " .. info.file .. " failed to load: " .. tostring(err))
				return
			end
			if type(mod.build) ~= "function" then
				warn("[combat] " .. info.file .. " has no build function")
				return
			end
			local sub = { Make = mk, Theme = T, Load = ctx.Load, Width = info.w, Height = info.h, NoDragTag = NO_DRAG, Parent = ctx }
			local ok, res = pcall(mod.build, info.body, sub)
			if not ok then
				warn("[combat] " .. info.file .. " error: " .. tostring(res))
			elseif type(res) == "table" then
				handles[#handles + 1] = res
			end
		end)
	end

	return {
		Aim = aimBody,
		Silent = bodies[1],
		Trigger = bodies[2],
		Unload = function()
			for _, h in ipairs(handles) do
				if type(h.Unload) == "function" then
					pcall(h.Unload)
				end
			end
		end,
	}
end

return Module
