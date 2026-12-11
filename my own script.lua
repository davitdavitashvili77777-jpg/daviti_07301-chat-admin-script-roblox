local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/xHeptc/Kavo-UI-Library/main/source.lua"))()

local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local LocalPlayer = Players.LocalPlayer

local FLY_SPEED = 50
local WALK_SPEED = 16

-- Settings state
local prefix = ";"
local silent = false

-- Snapshot existing GUIs so we can find the one Kavo creates
local containers = { game:GetService("CoreGui") }
if gethui then table.insert(containers, gethui()) end
local before = {}
for _, c in ipairs(containers) do
	for _, g in ipairs(c:GetChildren()) do before[g] = true end
end

local Window = Library.CreateLib("daviti_07301`s admin hub", "Ocean")

local function findHubGui()
	for _, c in ipairs(containers) do
		for _, gui in ipairs(c:GetChildren()) do
			if not before[gui] and gui:IsA("ScreenGui") then
				return gui
			end
		end
	end
end

-- Remember where the last tap/click started (used for the ripple)
local lastPos = Vector2.new(0, 0)
UIS.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		lastPos = Vector2.new(input.Position.X, input.Position.Y)
	end
end)

-- Drag helper (mouse + touch)
local function makeDraggable(handle, target)
	local dragging, dragStart, startPos
	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = target.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			target.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end)
end

task.spawn(function()
	task.wait(0.5)
	local gui = findHubGui()
	local main = gui and gui:FindFirstChild("Main", true)
	if main then
		makeDraggable(main:FindFirstChild("MainHeader") or main, main)
	end
end)

-- Find a button by its text (backup method)
local function findButton(title)
	local gui = findHubGui()
	if not gui then return end
	for _, d in ipairs(gui:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text == title then
			local node = d
			for _ = 1, 4 do
				if node:IsA("GuiButton") and node ~= d then return node end
				if not node.Parent or node.Parent == gui then break end
				node = node.Parent
			end
			return d.Parent
		end
	end
end

-- Main method: remember which buttons exist, then find the new one Kavo adds
local function snapshotButtons()
	local set = {}
	local gui = findHubGui()
	if gui then
		for _, d in ipairs(gui:GetDescendants()) do
			if d:IsA("GuiButton") then set[d] = true end
		end
	end
	return set
end

local function newButtonSince(set)
	local gui = findHubGui()
	if not gui then return end
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiButton") and not set[d] then
			-- skip buttons that live inside another new button (like the info icon)
			if not (d.Parent and d.Parent:IsA("GuiButton") and not set[d.Parent]) then
				return d
			end
		end
	end
end

-- Find a whole section frame by its title (used to hide/show it)
local function findSectionFrame(title)
	local gui = findHubGui()
	if not gui then return end
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("TextLabel") and d.Text == title then
			local node = d
			while node.Parent and node.Parent ~= gui and not node.Parent:IsA("ScrollingFrame") do
				node = node.Parent
			end
			if node.Parent and node.Parent:IsA("ScrollingFrame") then
				return node
			end
		end
	end
end

-- True if the object and all its parents are visible (tab open, menu shown)
local function isShown(obj)
	local n = obj
	while n do
		if n:IsA("GuiObject") and not n.Visible then return false end
		if n:IsA("ScreenGui") and not n.Enabled then return false end
		n = n.Parent
	end
	return true
end

-- Send a message in chat (works with the new and the old Roblox chat)
local function sendChat(msg)
	pcall(function()
		if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
			local channel = TextChatService.TextChannels:FindFirstChild("RBXGeneral")
			if channel then channel:SendAsync(msg) end
		else
			local events = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
			local say = events and events:FindFirstChild("SayMessageRequest")
			if say then say:FireServer(msg, "All") end
		end
	end)
end

-- Types a command in chat using the chosen prefix (does nothing in silent mode)
local function runCommand(name)
	if silent then return end
	sendChat(prefix .. name)
end

-- ===== Touch effects =====

-- Press squish: shrinks a little, then bounces back (doesn't move neighbors)
local function pressEffect(obj, amount)
	if not obj then return end
	local s = obj:FindFirstChild("PressScale")
	if not s then
		s = Instance.new("UIScale")
		s.Name = "PressScale"
		s.Parent = obj
	end
	s.Scale = 1
	local down = TweenService:Create(s, TweenInfo.new(0.07), { Scale = amount or 0.95 })
	down:Play()
	down.Completed:Connect(function()
		TweenService:Create(s, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end)
end

-- Ripple: a circle that spreads out from where you tapped
local function rippleEffect(btn)
	if not btn then return end
	local clip = Instance.new("Frame")
	clip.BackgroundTransparency = 1
	clip.Size = UDim2.new(1, 0, 1, 0)
	clip.ClipsDescendants = true
	clip.Active = false
	clip.ZIndex = 499
	local clipCorner = Instance.new("UICorner")
	clipCorner.CornerRadius = UDim.new(0, 4)
	clipCorner.Parent = clip
	clip.Parent = btn

	local x = math.clamp(lastPos.X - btn.AbsolutePosition.X, 0, btn.AbsoluteSize.X)
	local circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromOffset(x, btn.AbsoluteSize.Y / 2)
	circle.Size = UDim2.fromOffset(0, 0)
	circle.BackgroundColor3 = Color3.new(1, 1, 1)
	circle.BackgroundTransparency = 0.55
	circle.BorderSizePixel = 0
	circle.ZIndex = 500
	local circleCorner = Instance.new("UICorner")
	circleCorner.CornerRadius = UDim.new(1, 0)
	circleCorner.Parent = circle
	circle.Parent = clip

	local size = btn.AbsoluteSize.X * 2
	local tween = TweenService:Create(circle, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
	})
	tween:Play()
	tween.Completed:Connect(function() clip:Destroy() end)
end

-- Quick white flash
local function flashEffect(btn)
	if not btn then return end
	local flash = Instance.new("Frame")
	flash.Size = UDim2.new(1, 0, 1, 0)
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 0.75
	flash.BorderSizePixel = 0
	flash.Active = false
	flash.ZIndex = 498
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = flash
	flash.Parent = btn
	local tween = TweenService:Create(flash, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
	tween:Play()
	tween.Completed:Connect(function() flash:Destroy() end)
end

local function clickEffect(btn)
	flashEffect(btn)
	rippleEffect(btn)
	pressEffect(btn, 0.96)
end

-- Popup message
local toastGui = Instance.new("ScreenGui")
toastGui.Name = "HubToasts"
toastGui.ResetOnSpawn = false
toastGui.Parent = gethui and gethui() or game:GetService("CoreGui")

local function notify(text)
	local toast = Instance.new("TextLabel")
	toast.AnchorPoint = Vector2.new(0.5, 1)
	toast.Position = UDim2.new(0.5, 0, 1, 40)
	toast.Size = UDim2.new(0, 240, 0, 36)
	toast.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	toast.BackgroundTransparency = 0.1
	toast.TextColor3 = Color3.new(1, 1, 1)
	toast.Font = Enum.Font.GothamBold
	toast.TextSize = 14
	toast.Text = text
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = toast
	toast.Parent = toastGui

	TweenService:Create(toast, TweenInfo.new(0.25, Enum.EasingStyle.Back), {
		Position = UDim2.new(0.5, 0, 1, -30),
	}):Play()
	task.delay(1.8, function()
		local out = TweenService:Create(toast, TweenInfo.new(0.25), {
			Position = UDim2.new(0.5, 0, 1, 40),
			BackgroundTransparency = 1,
			TextTransparency = 1,
		})
		out:Play()
		out.Completed:Connect(function() toast:Destroy() end)
	end)
end

-- Tab: player (everything lives under "universal scripts")
local GREEN = Color3.fromRGB(80, 220, 100)
local RED = Color3.fromRGB(235, 70, 70)
local Tab = Window:NewTab("player")
local Section = Tab:NewSection("universal scripts")

local toggles = {}

local function setIndicator(t)
	if t.label and t.label.Parent then
		t.label.Text = t.on and "ON" or "OFF"
		t.label.TextColor3 = t.on and GREEN or RED
		-- pop animation
		local s = t.label:FindFirstChild("PopScale")
		if not s then
			s = Instance.new("UIScale")
			s.Name = "PopScale"
			s.Parent = t.label
		end
		s.Scale = 1.5
		TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		return
	end
	t.handle:UpdateButton(t.title .. (t.on and " [ON]" or " [OFF]"))
end

local function createIndicator(t)
	local btn = t.btn or findButton(t.title)
	if not btn then
		setIndicator(t)
		return
	end
	t.btn = btn
	local label = Instance.new("TextLabel")
	label.Name = "StateIndicator"
	label.AnchorPoint = Vector2.new(1, 0.5)
	label.Position = UDim2.new(1, -34, 0.5, 0)
	label.Size = UDim2.new(0, 40, 0, 20)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.ZIndex = 50
	label.Parent = btn
	t.label = label
	setIndicator(t)
end

-- cmdOn / cmdOff are command names WITHOUT the prefix
local function newToggle(title, desc, cmdOn, cmdOff, enable, disable)
	local t = { title = title, on = false }
	local snap = snapshotButtons()
	t.handle = Section:NewButton(title, desc, function()
		clickEffect(t.btn)
		if t.on then
			t.on = false
			pcall(disable)
			runCommand(cmdOff)
			notify(title .. " disabled")
		else
			local ok = enable()
			if ok == false then
				notify("Couldn't enable " .. title)
				return
			end
			t.on = true
			runCommand(cmdOn)
			notify(title .. " enabled")
		end
		setIndicator(t)
	end)
	t.btn = newButtonSince(snap) -- the real button Kavo just made
	table.insert(toggles, t)
	return t
end

-- Button 1: Infinite jump (chat: infjump / uninfjump)
local jumpConn
newToggle("infinite jump", "jump infinitely", "infjump", "uninfjump", function()
	jumpConn = UIS.JumpRequest:Connect(function()
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end)
end, function()
	if jumpConn then
		jumpConn:Disconnect()
		jumpConn = nil
	end
end)

-- Button 2: Fly (chat: fly / unfly)
-- Keyboard: Space = up, LeftShift = down. Mobile: look up/down while moving.
local flyConn, flyBV, flyBG
local function stopFly()
	if flyConn then flyConn:Disconnect() flyConn = nil end
	if flyBV then flyBV:Destroy() flyBV = nil end
	if flyBG then flyBG:Destroy() flyBG = nil end
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp then hrp.AssemblyLinearVelocity = Vector3.zero end
	if hum then hum.PlatformStand = false end
end

local flyToggle = newToggle("fly", "lets you fly", "fly", "unfly", function()
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum then return false end

	flyBV = Instance.new("BodyVelocity")
	flyBV.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
	flyBV.P = 1e5
	flyBV.Velocity = Vector3.zero
	flyBV.Parent = hrp

	flyBG = Instance.new("BodyGyro")
	flyBG.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
	flyBG.P = 1e4
	flyBG.CFrame = hrp.CFrame
	flyBG.Parent = hrp

	hum.PlatformStand = true

	flyConn = RunService.RenderStepped:Connect(function()
		local cam = workspace.CurrentCamera
		local md = hum.MoveDirection
		local look, right = cam.CFrame.LookVector, cam.CFrame.RightVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		local flatRight = Vector3.new(right.X, 0, right.Z)
		if flatLook.Magnitude > 0 then flatLook = flatLook.Unit end
		if flatRight.Magnitude > 0 then flatRight = flatRight.Unit end

		local dir = look * md:Dot(flatLook) + right * md:Dot(flatRight)
		if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.new(0, 1, 0) end
		if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then dir -= Vector3.new(0, 1, 0) end
		if dir.Magnitude > 1 then dir = dir.Unit end

		-- exact speed = slider value, applied every frame
		local velocity = dir * FLY_SPEED
		flyBV.Velocity = velocity
		hrp.AssemblyLinearVelocity = velocity
		flyBG.CFrame = cam.CFrame
	end)
end, stopFly)

-- Button 3: Walk speed (chat: speed / unspeed)
-- Re-applied every frame so games can't reset it, and it carries over after respawn.
local walkConn, origWalk
local walkToggle = newToggle("walk speed", "changes how fast you run", "speed", "unspeed", function()
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return false end
	origWalk = hum.WalkSpeed
	walkConn = RunService.Heartbeat:Connect(function()
		local c = LocalPlayer.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		if h then h.WalkSpeed = WALK_SPEED end
	end)
end, function()
	if walkConn then
		walkConn:Disconnect()
		walkConn = nil
	end
	local c = LocalPlayer.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if h then h.WalkSpeed = origWalk or 16 end
end)

-- Fly turns itself off when you respawn
LocalPlayer.CharacterAdded:Connect(function()
	if flyToggle.on then
		flyToggle.on = false
		stopFly()
		setIndicator(flyToggle)
	end
end)

-- Slider menu: "•••" button on a toggle that slides a small slider panel down
local function createSliderMenu(t, labelText, minVal, maxVal, getValue, setValue)
	local gui = findHubGui()
	local targetBtn = t.btn or findButton(t.title)
	if not gui or not targetBtn then
		warn("[hub] no button found for the slider on: " .. t.title)
		return
	end

	local dots = Instance.new("TextButton")
	dots.Name = "SliderMenuButton"
	dots.AnchorPoint = Vector2.new(1, 0.5)
	dots.Position = UDim2.new(1, -80, 0.5, 0)
	dots.Size = UDim2.new(0, 28, 0, 20)
	dots.BackgroundTransparency = 1
	dots.Text = "•••"
	dots.TextColor3 = Color3.new(1, 1, 1)
	dots.Font = Enum.Font.GothamBold
	dots.TextSize = 12
	dots.ZIndex = 60
	dots.Parent = targetBtn

	local PANEL_H = 64

	local panel = Instance.new("Frame")
	panel.Name = "SliderPanel"
	panel.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	panel.BorderSizePixel = 0
	panel.ClipsDescendants = true
	panel.Size = UDim2.fromOffset(0, 0)
	panel.Visible = false
	panel.ZIndex = 200
	local panelCorner = Instance.new("UICorner")
	panelCorner.CornerRadius = UDim.new(0, 6)
	panelCorner.Parent = panel
	panel.Parent = gui

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.new(0, 10, 0, 6)
	label.Size = UDim2.new(1, -20, 0, 18)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.ZIndex = 201
	label.Parent = panel

	local hit = Instance.new("Frame")
	hit.BackgroundTransparency = 1
	hit.Position = UDim2.new(0, 10, 0, 28)
	hit.Size = UDim2.new(1, -20, 0, 30)
	hit.Active = true
	hit.ZIndex = 201
	hit.Parent = panel

	local bar = Instance.new("Frame")
	bar.Position = UDim2.new(0, 0, 0.5, -3)
	bar.Size = UDim2.new(1, 0, 0, 6)
	bar.BackgroundColor3 = Color3.fromRGB(70, 70, 85)
	bar.BorderSizePixel = 0
	bar.ZIndex = 202
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(1, 0)
	barCorner.Parent = bar
	bar.Parent = hit

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(80, 160, 255)
	fill.BorderSizePixel = 0
	fill.ZIndex = 203
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill
	fill.Parent = bar

	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Size = UDim2.fromOffset(18, 18)
	knob.BackgroundColor3 = Color3.new(1, 1, 1)
	knob.BorderSizePixel = 0
	knob.ZIndex = 204
	local knobCorner = Instance.new("UICorner")
	knobCorner.CornerRadius = UDim.new(1, 0)
	knobCorner.Parent = knob
	knob.Parent = hit

	local function growKnob(big)
		TweenService:Create(knob, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = big and UDim2.fromOffset(26, 26) or UDim2.fromOffset(18, 18),
		}):Play()
	end

	local function applyRel(rel)
		rel = math.clamp(rel, 0, 1)
		local value = math.floor(minVal + rel * (maxVal - minVal) + 0.5)
		setValue(value)
		label.Text = labelText .. ": " .. value
		fill.Size = UDim2.new(rel, 0, 1, 0)
		knob.Position = UDim2.new(rel, 0, 0.5, 0)
	end
	applyRel((getValue() - minVal) / (maxVal - minVal))

	local dragging = false
	local function updateFromX(x)
		applyRel((x - hit.AbsolutePosition.X) / math.max(hit.AbsoluteSize.X, 1))
	end
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			growKnob(true)
			updateFromX(input.Position.X)
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			updateFromX(input.Position.X)
		end
	end)
	UIS.InputEnded:Connect(function(input)
		if (input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch) and dragging then
			dragging = false
			growKnob(false)
		end
	end)

	-- slide down / up
	local open = false
	local follow

	local function place()
		panel.Position = UDim2.fromOffset(
			targetBtn.AbsolutePosition.X - gui.AbsolutePosition.X,
			targetBtn.AbsolutePosition.Y - gui.AbsolutePosition.Y + targetBtn.AbsoluteSize.Y + 2
		)
	end

	dots.MouseButton1Click:Connect(function()
		pressEffect(dots, 0.8)
		open = not open
		if open then
			local w = targetBtn.AbsoluteSize.X
			panel.Size = UDim2.fromOffset(w, 0)
			place()
			panel.Visible = true
			TweenService:Create(panel, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Size = UDim2.fromOffset(w, PANEL_H),
			}):Play()
			follow = RunService.RenderStepped:Connect(function()
				if isShown(targetBtn) then
					panel.Visible = true
					place()
				else
					panel.Visible = false
				end
			end)
		else
			local tw = TweenService:Create(panel, TweenInfo.new(0.15), {
				Size = UDim2.fromOffset(panel.AbsoluteSize.X, 0),
			})
			tw:Play()
			tw.Completed:Connect(function()
				if not open then
					panel.Visible = false
					if follow then
						follow:Disconnect()
						follow = nil
					end
				end
			end)
		end
	end)
end

-- Tab: settings
local SettingsTab = Window:NewTab("settings")

local ModeSection = SettingsTab:NewSection("chat mode")
ModeSection:NewToggle("silent mode", "hides the prefix chooser and doesn't type commands in chat", function(state)
	silent = state
	local frame = findSectionFrame("command prefix")
	if frame then frame.Visible = not state end
	notify(state and "Silent mode on" or "Silent mode off")
end)

local PrefixSection = SettingsTab:NewSection("command prefix")
PrefixSection:NewDropdown("choose prefix", "pick what the chat commands start with", { ";", ":", "/" }, function(choice)
	prefix = choice
	notify("Prefix set to " .. choice)
end)

-- Add the ON/OFF indicators and the slider menus once the menu has been built
task.spawn(function()
	task.wait(0.6)
	for _, t in ipairs(toggles) do
		createIndicator(t)
	end
	createSliderMenu(flyToggle, "fly speed", 1, 300,
		function() return FLY_SPEED end,
		function(v) FLY_SPEED = v end)
	createSliderMenu(walkToggle, "walk speed", 1, 300,
		function() return WALK_SPEED end,
		function(v) WALK_SPEED = v end)
end)