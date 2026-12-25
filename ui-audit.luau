-- Toblox UI v0.3
-- Toblox UI: audits all UI across the devices in Studio's Device Simulator.
-- Edit: checks StarterGui and the ScreenGuis in ReplicatedStorage.
-- Play (Client datamodel): checks PlayerGui, including script-created UI.
-- Usage (require a fresh clone each time):
--   local T = require(game.ServerStorage.TobloxAudit:Clone())
--   T.audit()              findings + layout of the affected ScreenGuis; never modifies the UI
--   T.fix(gui)             applies the safe automatic fixes to gui (undoable) and queues their list
--   T.audit({ layout = false })   re-audit without the layout dump

-- Usability criteria, adjustable per project. Screen sizes come from Studio.
local CONFIG = {
	minTouch = 44, -- minimum side of a touch button
	minText = 12, -- minimum legible text height
	tolerance = 2, -- px of slack before reporting
	covered = 0.25, -- covered fraction that triggers a report
	stretch = 0.2, -- tolerated aspect ratio variation for images
	maxLines = 150,
}
local TOL = CONFIG.tolerance

local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local StarterGui = game:GetService("StarterGui")
local ContentProvider = game:GetService("ContentProvider")
local player = game:GetService("Players").LocalPlayer

local found, order, notes = {}, {}, {}
local function report(severity, label, problem, device)
	local key = `{severity} | {label} | {problem}`
	if not found[key] then
		found[key] = {}
		table.insert(order, key)
	end
	if device and not table.find(found[key], device) then
		table.insert(found[key], device)
	end
end

local function prop(o, name)
	local ok, value = pcall(function()
		return (o :: any)[name]
	end)
	return if ok then value else nil
end

local function rect(o)
	local p, s = o.AbsolutePosition, o.AbsoluteSize
	return { x1 = p.X, y1 = p.Y, x2 = p.X + s.X, y2 = p.Y + s.Y }
end

local function area(r)
	return math.max(0, r.x2 - r.x1) * math.max(0, r.y2 - r.y1)
end

local function intersect(a, b)
	return { x1 = math.max(a.x1, b.x1), y1 = math.max(a.y1, b.y1), x2 = math.min(a.x2, b.x2), y2 = math.min(a.y2, b.y2) }
end

local function outside(r, box)
	return r.x1 < box.x1 - TOL or r.y1 < box.y1 - TOL or r.x2 > box.x2 + TOL or r.y2 > box.y2 + TOL
end

local function strokeOf(o)
	local s = o:FindFirstChildOfClass("UIStroke")
	return s and s.Enabled and s.Transparency < 1 and s.Thickness > 0
end

local function imageOf(o)
	if o:IsA("ImageLabel") or o:IsA("ImageButton") then
		return o.Image
	end
	return nil
end

-- Does the object draw anything by itself?
local function paints(o)
	if o.AbsoluteSize.X <= 0 or o.AbsoluteSize.Y <= 0 then
		return false
	end
	if o:IsA("CanvasGroup") and o.GroupTransparency >= 1 then
		return false
	end
	if o.BackgroundTransparency < 1 or strokeOf(o) then
		return true
	end
	local image = imageOf(o)
	if image and image ~= "" and o.ImageTransparency < 1 then
		return true
	end
	if (o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox")) then
		local text = o.Text
		if o:IsA("TextBox") and text == "" then
			text = o.PlaceholderText
		end
		return text ~= "" and o.TextTransparency < 1
	end
	if o:IsA("ViewportFrame") or o:IsA("VideoFrame") then
		return true
	end
	return o:IsA("ScrollingFrame") and o.ScrollBarThickness > 0 and o.ScrollBarImageTransparency < 1
end

local function blocksInput(o)
	return o:IsA("GuiButton") or o:IsA("TextBox") or o.Active
end

-- Draw order. ponytail: equal ZIndex falls back to GetChildren order, which is approximate.
local function drawOrder(gui, root)
	local list = {}
	local function walk(parent)
		local children = {}
		for i, c in parent:GetChildren() do
			if c:IsA("GuiObject") then
				table.insert(children, { o = c, i = i })
			end
		end
		table.sort(children, function(a, b)
			if a.o.ZIndex ~= b.o.ZIndex then
				return a.o.ZIndex < b.o.ZIndex
			end
			return a.i < b.i
		end)
		for _, c in children do
			table.insert(list, c.o)
			walk(c.o)
		end
	end
	walk(root)
	if gui.ZIndexBehavior == Enum.ZIndexBehavior.Global then
		local index = {}
		for i, o in list do
			index[o] = i
		end
		table.sort(list, function(a, b)
			if a.ZIndex ~= b.ZIndex then
				return a.ZIndex < b.ZIndex
			end
			return index[a] < index[b]
		end)
	end
	return list
end

local function nameOf(o, root)
	local parts = {}
	while o and o ~= root do
		table.insert(parts, 1, o.Name)
		o = o.Parent
	end
	return table.concat(parts, ".")
end

local function sanitizedClone(child)
	if child:IsA("LuaSourceContainer") then
		return nil
	end
	local copy = child:Clone()
	if copy then
		for _, d in copy:GetDescendants() do
			if d:IsA("LuaSourceContainer") then
				d:Destroy()
			end
		end
	end
	return copy
end

local ratios, images = {}, {}

local function check(gui, device, holder)
	local insets = prop(gui, "ScreenInsets")
	local useInset = not gui.IgnoreGuiInset and insets ~= Enum.ScreenInsets.None
	local topLeft, bottomRight = GuiService:GetGuiInset()
	local inset = if useInset then topLeft + bottomRight else Vector2.zero

	local screen = Instance.new("Frame")
	screen.BackgroundTransparency = 1
	screen.Size = UDim2.fromOffset(device.size.X - inset.X, device.size.Y - inset.Y)
	screen.Parent = holder
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = screen
	for _, child in gui:GetChildren() do
		local copy = sanitizedClone(child)
		if copy then
			copy.Parent = root
		end
	end
	task.wait()
	task.wait() -- AutomaticSize and layouts need a second frame

	local screenRect = rect(screen)
	local list = drawOrder(gui, root)
	local info = {}
	for _, o in list do
		local parent = info[o.Parent]
		local r = rect(o)
		local clip = if parent then parent.childClip else screenRect
		local clips = o.ClipsDescendants or o:IsA("ScrollingFrame")
		info[o] = {
			r = r,
			shown = o.Visible and (not parent or parent.shown),
			scroll = (parent and parent.scroll) or (o.Parent:IsA("ScrollingFrame")),
			clip = clip,
			childClip = if clips then intersect(clip, r) else clip,
			paints = paints(o),
		}
	end

	for index, o in list do
		local i = info[o]
		local r = i.r
		local label = gui.Name .. "." .. nameOf(o, root) .. (if i.shown then "" else " (hidden)")
		local w, h = r.x2 - r.x1, r.y2 - r.y1
		local interactive = o:IsA("GuiButton") or o:IsA("TextBox")
		local matters = i.paints or interactive

		if matters then
			if w <= 0 or h <= 0 then
				report("MEDIUM", label, "zero size", device.name)
			elseif not i.scroll and outside(r, screenRect) then
				report("HIGH", label, if area(intersect(r, screenRect)) == 0 then "completely off screen" else "partly off screen", device.name)
			elseif not i.scroll and i.clip ~= screenRect and outside(r, i.clip) then
				report("MEDIUM", label, "clipped by its container", device.name)
			end
		end

		if interactive and device.touch and math.min(w, h) < CONFIG.minTouch then
			report("HIGH", label, `button smaller than {CONFIG.minTouch}px`, device.name)
		end

		if i.shown and not i.paints and o:IsA("GuiButton") then
			local hasPaint = false
			for _, d in o:GetDescendants() do
				if info[d] and info[d].paints then
					hasPaint = true
					break
				end
			end
			if not hasPaint then
				report("MEDIUM", label, "invisible button capturing touches", device.name)
			end
		elseif i.shown and not i.paints and o.Active and not o:IsA("ScrollingFrame") and area(r) > 0 then
			report("MEDIUM", label, "invisible Active object blocking touches", device.name)
		elseif not i.paints and not interactive and #o:GetChildren() == 0 then
			report("LOW", label, "ghost object (draws nothing, no children)", device.name)
		end

		local image = imageOf(o)
		if image then
			if image == "" then
				report("LOW", label, "image without asset", device.name)
			else
				images[image] = images[image] or label
				if o.ImageTransparency >= 1 then
					report("LOW", label, "fully transparent image", device.name)
				elseif w > 0 and h > 0 then
					if o.ScaleType == Enum.ScaleType.Stretch and not o:FindFirstChildOfClass("UIAspectRatioConstraint") then
						local entry = ratios[label] or {}
						ratios[label] = entry
						table.insert(entry, { ratio = w / h, device = device.name })
					end
					local source = prop(o, "ContentImageSize")
					local crop = o.ImageRectSize
					if crop.X > 0 then
						source = crop
					end
					if source and source.X > 0 and o.ScaleType ~= Enum.ScaleType.Slice and o.ScaleType ~= Enum.ScaleType.Tile
						and (w > source.X * 1.5 or h > source.Y * 1.5) then
						report("LOW", label, "upscaled image, may look blurry", device.name)
					end
				end
			end
		end

		if (o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox")) and o.Text ~= "" and o.TextTransparency < 1 then
			if not o.TextFits then
				report("HIGH", label, "text does not fit", device.name)
			elseif (o.TextScaled and o.TextBounds.Y < CONFIG.minText) or (not o.TextScaled and o.TextSize < CONFIG.minText) then
				report("MEDIUM", label, "illegible text", device.name)
			end
		end

		-- Is something drawn on top covering a button or a text?
		local visible = intersect(r, i.clip)
		if i.shown and area(visible) > 0 and (interactive or o:IsA("TextLabel")) then
			for j = index + 1, #list do
				local top = list[j]
				local t = info[top]
				if t.shown and (t.paints or blocksInput(top)) and not top:IsDescendantOf(o) then
					local hit = area(intersect(visible, intersect(t.r, t.clip))) / area(visible)
					if hit > CONFIG.covered then
						report("HIGH", label, `covered by {nameOf(top, root)}`, device.name)
						break
					end
				end
			end
		end

		if o:IsA("ScrollingFrame") and o.ScrollingEnabled then
			local canvas, window = o.AbsoluteCanvasSize, o.AbsoluteWindowSize
			local maxX, maxY, ghost = 0, 0, nil
			local ghostY = 0
			for _, d in o:GetDescendants() do
				local di = info[d]
				if di and di.shown then
					local bottom = di.r.y2 - r.y1 + o.CanvasPosition.Y
					if di.paints then
						maxX = math.max(maxX, di.r.x2 - r.x1 + o.CanvasPosition.X)
						maxY = math.max(maxY, bottom)
					elseif bottom > ghostY then
						ghostY, ghost = bottom, d
					end
				end
			end
			local direction = o.ScrollingDirection
			if direction ~= Enum.ScrollingDirection.X and canvas.Y > window.Y + TOL and canvas.Y > maxY + window.Y * 0.25 then
				local cause = if ghost and ghostY > maxY then `; stretched by invisible object {nameOf(ghost, root)}` else "; check CanvasSize"
				report("HIGH", label, "empty vertical scroll" .. cause, device.name)
			end
			if direction ~= Enum.ScrollingDirection.Y and canvas.X > window.X + TOL and canvas.X > maxX + window.X * 0.25 then
				report("HIGH", label, "empty horizontal scroll", device.name)
			end
			if maxY > canvas.Y + TOL or maxX > canvas.X + TOL then
				report("HIGH", label, "content unreachable by scrolling", device.name)
			end
		end
	end
	screen:Destroy()
end

-- Devices: the Device Simulator's own, measured with the real viewport.
local function withDevices(run)
	local ok, sim = pcall(game.GetService, game, "StudioDeviceSimulatorService")
	local listOk, ids
	if ok then
		listOk, ids = pcall(sim.GetDeviceListAsync, sim)
	end
	if not listOk then
		table.insert(notes, "WARNING: no access to the Device Simulator; only the current viewport was checked.")
		local size = workspace.CurrentCamera.ViewportSize
		run({ name = `viewport {size.X}x{size.Y}`, size = size, touch = true })
		return
	end

	local original = sim:GetDeviceAsync()
	local originalOrientation = if original ~= "default" then sim:GetOrientationAsync() else nil
	local allowed = StarterGui.ScreenOrientation
	local orientations = {}
	if allowed ~= Enum.ScreenOrientation.Portrait then
		table.insert(orientations, Enum.ScreenOrientation.LandscapeLeft)
	end
	if allowed == Enum.ScreenOrientation.Portrait or allowed == Enum.ScreenOrientation.Sensor then
		table.insert(orientations, Enum.ScreenOrientation.Portrait)
	end

	local seen = {}
	local success, err = pcall(function()
		for _, id in ids do
			local data = sim:GetDeviceInfoAsync(id)
			local form = data.DeviceForm
			local touch = (form == Enum.DeviceForm.Phone or form == Enum.DeviceForm.Tablet)
				and not string.find(data.Name, "TV") -- Studio lists Android TV as a touch form
			sim:SetDeviceAsync(id)
			for _, orientation in (if touch then orientations else { Enum.ScreenOrientation.LandscapeLeft }) do
				if touch then
					sim:SetOrientationAsync(orientation)
				end
				task.wait(0.2) -- viewport updates are async
				local size = workspace.CurrentCamera.ViewportSize
				local key = `{size.X}x{size.Y}{touch}`
				if not seen[key] then
					seen[key] = true
					run({ name = `{data.Name} {size.X}x{size.Y}`, size = size, touch = touch })
				end
			end
		end
	end)
	if original == "default" then
		sim:StopSimulationAsync()
	else
		sim:SetDeviceAsync(original)
		sim:SetOrientationAsync(originalOrientation)
	end
	if not success then
		error(err)
	end
end

-- Compact property dump, so the caller can write the fix without inspecting the tree.
local function dump(gui, lines)
	local function dim(u)
		return `{math.round(u.X.Scale * 1000) / 1000},{u.X.Offset},{math.round(u.Y.Scale * 1000) / 1000},{u.Y.Offset}`
	end
	local function walk(parent, depth)
		for _, o in parent:GetChildren() do
			if #lines > CONFIG.maxLines then
				return
			end
			local line = string.rep(" ", depth) .. o.Name .. ":" .. o.ClassName
			if o:IsA("GuiObject") then
				line ..= ` P({dim(o.Position)}) S({dim(o.Size)})`
				if o.AnchorPoint ~= Vector2.zero then
					line ..= ` A({o.AnchorPoint})`
				end
				if o.ZIndex ~= 1 then
					line ..= ` Z{o.ZIndex}`
				end
				if not o.Visible then
					line ..= " hidden"
				end
				if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
					line ..= ` text[{utf8.len(o.Text) or #o.Text}]` .. (if o.TextScaled then "scaled" else tostring(o.TextSize))
				end
				table.insert(lines, line)
				walk(o, depth + 1)
			elseif o:IsA("UIBase") then
				table.insert(lines, line)
			end
		end
	end
	table.insert(lines, `LAYOUT {gui:GetFullName()} | P/S = xScale,xOffset,yScale,yOffset; text[length]size`)
	walk(gui, 1)
end

local function audit(options)
	local guis = {}
	local sources = if RunService:IsRunning() and player
		then { player:WaitForChild("PlayerGui") }
		else { StarterGui, game:GetService("ReplicatedStorage") }
	for _, source in sources do
		for _, d in source:GetDescendants() do
			if d:IsA("ScreenGui") then
				table.insert(guis, d)
			end
		end
	end

	local holder = Instance.new("ScreenGui")
	holder.Name = "TobloxAudit"
	holder.Archivable = false
	holder.IgnoreGuiInset = true
	if not pcall(function()
		holder.Parent = game:GetService("CoreGui")
	end) then
		holder.Parent = if player then player.PlayerGui else StarterGui
	end

	local total = 0
	local ok, err = pcall(withDevices, function(device)
		total += 1
		for _, gui in guis do
			check(gui, device, holder)
		end
	end)
	holder:Destroy()
	if not ok then
		error(err)
	end

	-- Images that stretch differently between devices
	for label, entries in ratios do
		local low, high = entries[1], entries[1]
		for _, e in entries do
			low = if e.ratio < low.ratio then e else low
			high = if e.ratio > high.ratio then e else high
		end
		if high.ratio / low.ratio > 1 + CONFIG.stretch then
			report("MEDIUM", label, "image distorts between screens", low.device)
			report("MEDIUM", label, "image distorts between screens", high.device)
		end
	end

	-- Assets that fail to load
	local ids = {}
	for id in images do
		table.insert(ids, id)
	end
	if #ids > 0 then
		pcall(ContentProvider.PreloadAsync, ContentProvider, ids, function(id, status)
			if status ~= Enum.AssetFetchStatus.Success and images[id] then
				report("HIGH", images[id], `asset fails to load ({id})`)
			end
		end)
	end

	-- One line per object: every problem with how many sizes it hits and one example.
	local rank = { HIGH = 1, MEDIUM = 2, LOW = 3 }
	local objects, byLabel, affected = {}, {}, {}
	for _, key in order do
		local severity, label, problem = string.match(key, "^(%u+) | (.-) | (.*)$")
		local entry = byLabel[label]
		if not entry then
			entry = { label = label, severity = severity, problems = {} }
			byLabel[label] = entry
			table.insert(objects, entry)
		end
		if rank[severity] < rank[entry.severity] then
			entry.severity = severity
		end
		local devices = found[key]
		local where = if #devices == 0 then "" elseif #devices == total then " (all)" else ` ({#devices}/{total}, e.g. {devices[1]})`
		table.insert(entry.problems, problem .. where)
		if severity ~= "LOW" then
			affected[string.match(label, "^[^.]+")] = true
		end
	end
	table.sort(objects, function(a, b)
		if a.severity ~= b.severity then
			return rank[a.severity] < rank[b.severity]
		end
		return a.label < b.label
	end)

	local lines = { `Toblox UI: {#guis} ScreenGui, {total} screen sizes, {#order} findings in {#objects} objects` }
	for _, note in notes do
		table.insert(lines, note)
	end
	for i, entry in objects do
		if i > CONFIG.maxLines then
			table.insert(lines, `... and {#objects - CONFIG.maxLines} more objects; fix these and run again.`)
			break
		end
		table.insert(lines, `{entry.severity} {entry.label} | {table.concat(entry.problems, "; ")}`)
	end
	if not (options and options.layout == false) then
		for _, gui in guis do
			if affected[gui.Name] then
				dump(gui, lines)
			end
		end
	end
	return table.concat(lines, "\n")
end

-- Safe automatic fixes. Arrangement (overlaps, reflow) is left to the caller.
local function fix(gui)
	local History = game:GetService("ChangeHistoryService")
	local recording = History:TryBeginRecording("Toblox fix")
	local function changed(o, what)
		table.insert(notes, `FIXED {o.Name}: {what}`)
	end
	local ok, err = pcall(function()
		for _, o in gui:GetDescendants() do
			if not o:IsA("GuiObject") then
				continue
			end
			local size = o.Size
			local isText = o:IsA("TextLabel") or o:IsA("TextButton")

			-- Fixed-size root panels: fill small screens, keep the design size as maximum.
			if o.Parent == gui and size.X.Scale == 0 and size.Y.Scale == 0 and (size.X.Offset > 320 or size.Y.Offset > 280)
				and not o:FindFirstChildOfClass("UISizeConstraint") then
				local limit = Instance.new("UISizeConstraint")
				limit.MaxSize = Vector2.new(size.X.Offset, size.Y.Offset)
				limit.Parent = o
				o.Size = UDim2.fromScale(0.95, 0.95)
				changed(o, `0.95 scale, max {size.X.Offset}x{size.Y.Offset}`)
			end

			if o:IsA("GuiButton") then
				local function grow(d)
					return if d.Scale == 0 and d.Offset > 0 and d.Offset < CONFIG.minTouch then UDim.new(0, CONFIG.minTouch) else d
				end
				local new = UDim2.new(grow(size.X), grow(size.Y))
				if new ~= size then
					o.Size = new
					changed(o, `touch size {new.X.Offset}x{new.Y.Offset}`)
				end
			end

			if isText and o.Text ~= "" and not o.TextScaled and not o.TextFits then
				local limit = Instance.new("UITextSizeConstraint")
				limit.MaxTextSize = math.max(o.TextSize, CONFIG.minText)
				limit.MinTextSize = CONFIG.minText
				limit.Parent = o
				o.TextWrapped = true
				o.TextScaled = true
				changed(o, "text wraps and scales; its box may still need to grow")
			end

			-- Invisible leaves that stretch a scroll beyond its painted content.
			if o:IsA("ScrollingFrame") then
				local bottom, ghosts = 0, {}
				for _, d in o:GetDescendants() do
					if d:IsA("GuiObject") and d.Visible then
						local y = d.AbsolutePosition.Y + d.AbsoluteSize.Y
						if paints(d) then
							bottom = math.max(bottom, y)
						elseif #d:GetChildren() == 0 and not blocksInput(d) then
							table.insert(ghosts, { o = d, y = y })
						end
					end
				end
				for _, g in ghosts do
					if g.y > bottom + o.AbsoluteWindowSize.Y * 0.25 then
						g.o.Visible = false
						changed(g.o, "hidden, it stretched the scroll")
					end
				end
			end
		end
	end)
	if recording then
		History:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end
	if not ok then
		error(err)
	end
end

return { audit = audit, fix = fix }
