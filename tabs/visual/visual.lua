-- tabs/visual/visual.lua  (repo: rreruinz/why148modulesset, path: tabs/visual/visual.lua)
-- Roblox Lua. Built into the "Visuals" tab of the main panel by hub_panels.lua.
--
-- Same look as tabs/combat/combat.lua, but only two background panels side by side (no Silent / Trigger tabs):
--   * LEFT  "Visuals": built from tabs/visual/visual1.lua  (downloaded from the same repo)
--   * RIGHT "Visuals continued": built from tabs/visual/visual2.lua  (downloaded from the same repo)
-- Both boxes start at the same height and end at the bottom of the page, with a title above each.
--
-- hub_panels.lua calls  build(page, ctx)  once. ctx = { Make, Theme, Load, Width, Height, NoDragTag }
-- visual1.lua and visual2.lua each return a module with  build(page, ctx)  (optionally returning a table with an
-- Unload function, which is called when this tab is unloaded). Their ctx has Width / Height = the size of the
-- empty body frame they are given.
--
-- build() returns { Visual1 = <Frame>, Visual2 = <Frame>, Unload = function }

local Module = {}

function Module.build(page, ctx)
	local mk = ctx.Make
	local T = ctx.Theme or {}
	local CollectionService = game:GetService("CollectionService")
	local NO_DRAG = ctx.NoDragTag or "HubNoDrag" -- tagged objects never start dragging the panel

	local PAD, GAP = 10, 10 -- space around the boxes / between the two columns
	local TITLE_H = 16 -- room above each box for its title

	-- titles shown above the two boxes
	local LEFT_TITLE, RIGHT_TITLE = "Visuals", "Visuals continued"

	-- box look: lighter at the top, darker at the bottom (keep the difference small)
	local BOX_TOP = Color3.fromRGB(28, 28, 32)
	local BOX_BOTTOM = Color3.fromRGB(12, 12, 14)
	local BOX_LINE = Color3.fromRGB(48, 48, 55)
	local TEXT_ON = T.TEXT_ACTIVE or Color3.fromRGB(255, 255, 255)

	-- a dark box with the soft top-to-bottom gradient and a thin outline
	local function makeBox(x, y, w, h, name)
		-- an overlay over the dotted background: tagged NO_DRAG (presses on it never drag the panel) and Active
		-- so clicks do not go through it
		local box = mk("Frame", {
			Name = name, BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0, Active = true,
			Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), ZIndex = 1,
		}, page)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(BOX_TOP, BOX_BOTTOM) }, box)
		mk("UIStroke", {
			Color = BOX_LINE, Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter,
		}, box)
		CollectionService:AddTag(box, NO_DRAG)
		return box
	end

	local function makeTitle(text, x, w)
		mk("TextLabel", {
			Name = text .. "Title", BackgroundTransparency = 1, BorderSizePixel = 0, Text = text, Font = Enum.Font.Gotham,
			TextSize = 12, TextColor3 = TEXT_ON, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center,
			Position = UDim2.fromOffset(x + 1, PAD), Size = UDim2.fromOffset(w, TITLE_H),
		}, page)
	end

	local function makeBody(box, name)
		return mk("Frame", {
			Name = name, BackgroundTransparency = 1, BorderSizePixel = 0,
			Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 1, -16),
		}, box)
	end

	local colW = math.floor((ctx.Width - PAD * 2 - GAP) / 2)
	local boxY = PAD + TITLE_H
	local boxH = ctx.Height - PAD * 2 - TITLE_H -- both boxes end at the bottom of the page
	local leftX, rightX = PAD, PAD + colW + GAP

	makeTitle(LEFT_TITLE, leftX, colW)
	makeTitle(RIGHT_TITLE, rightX, colW)
	local body1 = makeBody(makeBox(leftX, boxY, colW, boxH, "Visual1Box"), "Visual1Body")
	local body2 = makeBody(makeBox(rightX, boxY, colW, boxH, "Visual2Box"), "Visual2Body")
	local innerW, innerH = colW - 16, boxH - 16

	-- ---------------------------------------------------------
	-- load visual1.lua (left box) and visual2.lua (right box) from the repo and build them into their bodies
	-- ---------------------------------------------------------
	local LOADS = {
		{ file = "tabs/visual/visual1.lua", body = body1 },
		{ file = "tabs/visual/visual2.lua", body = body2 },
		-- the pop-out with the 3D copy of your character: needs the tab page itself (it opens while the tab is shown)
		{ file = "tabs/visual/selfplayermodel.lua", body = page },
	}

	local handles = {}
	for _, info in ipairs(LOADS) do
		task.spawn(function()
			local mod, err = ctx.Load(info.file)
			if not mod then
				warn("[visual] " .. info.file .. " failed to load: " .. tostring(err))
				return
			end
			if type(mod.build) ~= "function" then
				warn("[visual] " .. info.file .. " has no build function")
				return
			end
			local sub = { Make = mk, Theme = T, Load = ctx.Load, Width = innerW, Height = innerH, NoDragTag = NO_DRAG, Parent = ctx }
			local ok, res = pcall(mod.build, info.body, sub)
			if not ok then
				warn("[visual] " .. info.file .. " error: " .. tostring(res))
			elseif type(res) == "table" then
				handles[#handles + 1] = res
			end
		end)
	end

	return {
		Visual1 = body1,
		Visual2 = body2,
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
