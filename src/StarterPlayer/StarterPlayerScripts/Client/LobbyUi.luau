-- LobbyUi: UI ตอนอยู่ Lobby — rank + แถบ EXP, เลือกด่าน (ได้ถึงด่านที่ปลดล็อค), ปุ่ม เล่น
-- ปุ่มลัด Loadout มุมขวาบน (คอมกด L)
-- ซ่อนทั้งหมดเมื่ออยู่ในแมตช์ (attribute InMatch บน Player) หรืออยู่ใน server แมตช์ (workspace.ServerMode = "Match")
-- เฟส 4: ด่านกับปุ่มเล่นเป็นของทีม (PartyUi) — หัวหน้าเลือกด่าน/กดเล่น, ไม่ครบ 3 คน -> หาผู้เล่น 30 วิ
--   คอม: K = เล่น / เริ่มเลย, X = ยกเลิกการหา
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GameConfig"))
local Progression = require(Shared:WaitForChild("Progression"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local PartyUi = require(script.Parent:WaitForChild("PartyUi"))

local LobbyUi = {}

-- เรียกเมื่อผู้เล่นเปิดคลังอาวุธ (ตั้งโดย Client) — nil = ยังไม่มีหน้า Loadout
LobbyUi.OnOpenLoadout = nil

local FONT = Font.fromEnum(Enum.Font.GothamBold)
local PANEL_COLOR = Color3.fromRGB(20, 22, 28)
local ACCENT = Color3.fromRGB(255, 196, 64)

local player = Players.LocalPlayer
local gui
local rankLabel, expFill, expLabel
local stageLabel, stageHint, playButton, cancelButton, statusLabel, leftButton, rightButton
local stagePanel, loadoutButton, themeLabel, themeStroke
local statusUntil = 0
local playAction = nil -- คำสั่งของปุ่มเล่นตอนนี้: "Play" / "StartNow" / nil
local touch = false

local function make(className, props, parent)
	local inst = Instance.new(className)
	for key, value in props do
		inst[key] = value
	end
	inst.Parent = parent
	return inst
end

local function corner(parent, radius)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function text(props, parent)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.FontFace = FONT
	props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
	props.TextStrokeTransparency = props.TextStrokeTransparency or 0.5
	return make("TextLabel", props, parent)
end

local function button(props, parent)
	props.FontFace = FONT
	props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
	props.AutoButtonColor = true
	props.BorderSizePixel = 0
	local b = make("TextButton", props, parent)
	corner(b, 8)
	return b
end

local function unlockedStage()
	local unlocked = player:GetAttribute("UnlockedStage") or 1
	if RunService:IsStudio() and workspace:GetAttribute("DebugUnlockAll") == true then
		unlocked = workspace:GetAttribute("StageCount") or #Config.Waves.Stages
	end
	return unlocked
end

local function setStatus(message, seconds)
	statusLabel.Text = message
	statusUntil = os.clock() + (seconds or 3)
end

local function changeStage(delta)
	local state = PartyUi.GetState()
	if not state or not PartyUi.IsLeader() or state.Status ~= "Idle" then
		return
	end
	local stage = math.clamp(state.Stage + delta, 1, #Config.Waves.Stages)
	if stage ~= state.Stage then
		task.spawn(PartyUi.Action, "SetStage", stage)
	end
end

local function press()
	if playAction then
		local action = playAction
		playAction = nil -- กันกดซ้ำจนกว่าสถานะใหม่จะมา
		task.spawn(PartyUi.Action, action)
	end
end

local function cancel()
	local state = PartyUi.GetState()
	if state and PartyUi.IsLeader() and (state.Status == "Searching" or state.Status == "Found") then
		task.spawn(PartyUi.Action, "Cancel")
	end
end

local function openLoadout()
	if not gui.Enabled then
		return
	end
	if LobbyUi.OnOpenLoadout then
		LobbyUi.OnOpenLoadout()
	else
		setStatus("Loadout screen coming soon", 3)
	end
end

local function secondsUntil(serverTime)
	return math.max(0, math.ceil((serverTime or 0) - workspace:GetServerTimeNow()))
end

function LobbyUi.Refresh()
	if not gui then
		return
	end
	gui.Enabled = player:GetAttribute("InMatch") ~= true and workspace:GetAttribute("ServerMode") ~= "Match"
	if not gui.Enabled then
		return
	end

	-- rank + EXP
	local exp = player:GetAttribute("Exp") or 0
	local rank = Progression.Rank(exp)
	local nextRank = Progression.NextRank(exp)
	rankLabel.Text = rank.Name
	rankLabel.TextColor3 = rank.Color or ACCENT
	if nextRank then
		local span = nextRank.MinExp - rank.MinExp
		expFill.Size = UDim2.fromScale(math.clamp((exp - rank.MinExp) / span, 0, 1), 1)
		expLabel.Text = string.format("EXP %d / %d  → %s", exp, nextRank.MinExp, nextRank.Name)
	else
		expFill.Size = UDim2.fromScale(1, 1)
		expLabel.Text = string.format("EXP %d  (max rank)", exp)
	end

	-- ด่าน + ปุ่มเล่นตามสถานะทีม
	local state = PartyUi.GetState()
	if not state then
		stageLabel.Text = "..."
		stageHint.Text = ""
		leftButton.Visible = false
		rightButton.Visible = false
		playButton.Visible = false
		cancelButton.Visible = false
		playAction = nil
		return
	end
	local leader = PartyUi.IsLeader()
	local status = state.Status
	local idle = status == "Idle"
	local stage = state.Stage
	stageLabel.Text = string.format("Stage %d", stage)
	stageLabel.TextColor3 = Color3.new(1, 1, 1)
	-- ชื่อธีม + สีประจำด่าน (Config.Stages)
	local theme = Config.Stages[stage]
	themeLabel.Text = theme and theme.Name or ""
	themeLabel.TextColor3 = theme and theme.Color or Color3.new(1, 1, 1)
	themeStroke.Color = theme and theme.Color or Color3.fromRGB(80, 80, 80)
	if leader then
		stageHint.Text = stage < unlockedStage() and "5 waves — the last wave has a Boss" or "Highest unlocked stage — win to unlock the next"
	else
		stageHint.Text = stage > unlockedStage() and "Leader's pick — win to unlock this stage too" or "The team leader picks the stage"
	end
	leftButton.Visible = leader and idle and stage > 1
	rightButton.Visible = leader and idle and stage < math.min(unlockedStage(), #Config.Waves.Stages)

	local fortBusy = RunService:IsStudio() and (workspace:GetAttribute("MatchPhase") or "Lobby") ~= "Lobby"
	local label, action, info
	if idle then
		if leader then
			label = touch and "Play" or "Play (K)"
			action = not fortBusy and "Play" or nil
			info = fortBusy and "Other players are fighting at the fort — wait for the match to end"
				or (#state.Members < state.MaxSize and "Team under 3: will search for players for 30s" or "")
		else
			label = "Waiting for leader"
			info = "The team leader starts the game"
		end
	elseif status == "Searching" then
		label = leader and (touch and "Start now" or "Start now (K)") or "Searching for players..."
		action = leader and "StartNow" or nil
		info = string.format("Searching %d / %d — starting in %ds", state.Found or #state.Members, state.MaxSize, secondsUntil(state.Deadline))
	elseif status == "Found" then
		label = "Team found"
		info = "Matched with other players — starting soon..."
	else
		label = "Joining stage..."
		info = "Moving to the stage..."
	end
	if os.clock() > statusUntil then
		statusLabel.Text = info or ""
	end
	playButton.Visible = true
	playButton.Text = label
	playAction = action
	playButton.Active = action ~= nil
	playButton.AutoButtonColor = action ~= nil
	playButton.BackgroundColor3 = action == "StartNow" and Color3.fromRGB(200, 140, 40)
		or (action and Color3.fromRGB(70, 160, 80) or Color3.fromRGB(70, 74, 80))
	cancelButton.Visible = leader and (status == "Searching" or status == "Found")
	-- ปุ่มยกเลิกซ่อนอยู่ -> เลื่อนข้อความสถานะขึ้นและหดแผง
	local statusY = cancelButton.Visible and 164 or 136
	statusLabel.Position = UDim2.fromOffset(8, statusY)
	stagePanel.Size = UDim2.fromOffset(210, statusY + (statusLabel.Text ~= "" and 32 or 4))
end

-- จอสัมผัส: ย่อแผงตามความสูงจอ (มือถือแนวนอนสูง ~340-400 px → 0.65 เท่า, แท็บเล็ตเต็มขนาด)
-- ไม่ย่อต่ำกว่า 0.65: ตัวหนังสือ 12 px เหลือ ~8 px (0.55 เดิมเล็กจนอ่านไม่ออกบน Galaxy A06)
local function touchScale(target)
	local scale = Instance.new("UIScale")
	local camera = workspace.CurrentCamera
	local function rescale()
		scale.Scale = math.clamp(camera.ViewportSize.Y / 660, 0.65, 1)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()
	scale.Parent = target
end

function LobbyUi.Init(options)
	touch = options ~= nil and options.Touch == true
	gui = make("ScreenGui", { Name = "LobbyUi", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4 }, player:WaitForChild("PlayerGui"))

	-- บนกลาง: rank + แถบ EXP
	local rankPanel = make("Frame", { Size = UDim2.fromOffset(340, 74), Position = UDim2.new(0.5, 0, 0, touch and 12 or 44), AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = PANEL_COLOR, BackgroundTransparency = 0.25, BorderSizePixel = 0 }, gui)
	corner(rankPanel, 10)
	rankLabel = text({ Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 4), Text = "", TextSize = 28 }, rankPanel)
	local expBack = make("Frame", { Size = UDim2.new(1, -28, 0, 22), Position = UDim2.fromOffset(14, 42), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0 }, rankPanel)
	corner(expBack, 6)
	expFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = ACCENT, BorderSizePixel = 0 }, expBack)
	corner(expFill, 6)
	expLabel = text({ Size = UDim2.fromScale(1, 1), Text = "", TextSize = 15, ZIndex = 2 }, expBack)

	-- ขวาบน: ปุ่มลัดเปิดคลังอาวุธ (Loadout) / ขวากลาง: เลือกด่าน + เล่น
	-- จอสัมผัส: ทั้งสองอยู่ในคอลัมน์มุมขวาบน (หนีปุ่มควบคุมมุมล่าง) ย่อตามขนาดจอ
	local rightColumn
	if touch then
		rightColumn = make("Frame", { Size = UDim2.fromOffset(210, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(1, -12, 0, 12), AnchorPoint = Vector2.new(1, 0), BackgroundTransparency = 1 }, gui)
		make("UIListLayout", { Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder }, rightColumn)
	end

	loadoutButton = make("TextButton", { Name = "LoadoutButton", Size = UDim2.fromOffset(touch and 150 or 168, 46), Position = UDim2.new(1, -24, 0, 44), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = PANEL_COLOR, BackgroundTransparency = 0.15, BorderSizePixel = 0, AutoButtonColor = true, Text = "", LayoutOrder = 1 }, rightColumn or gui)
	corner(loadoutButton, 10)
	make("UIStroke", { Color = ACCENT, Thickness = 2, Transparency = 0.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, loadoutButton)
	local iconBack = make("Frame", { Size = UDim2.fromOffset(34, 34), Position = UDim2.new(0, 6, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = ACCENT, BorderSizePixel = 0 }, loadoutButton)
	corner(iconBack, 17)
	text({ Size = UDim2.fromScale(1, 1), Text = "⚔️", TextSize = 20, TextStrokeTransparency = 1 }, iconBack)
	text({ Size = UDim2.new(1, -48, 1, 0), Position = UDim2.fromOffset(46, 0), Text = "Loadout", TextSize = 19, TextXAlignment = Enum.TextXAlignment.Left }, loadoutButton)
	if not touch then
		-- คอม: เมาส์ถูกล็อกกลางจอ -> ใช้ปุ่ม L
		local key = make("Frame", { Size = UDim2.fromOffset(22, 22), Position = UDim2.new(1, -8, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = Color3.fromRGB(55, 58, 66), BorderSizePixel = 0 }, loadoutButton)
		corner(key, 5)
		text({ Size = UDim2.fromScale(1, 1), Text = "L", TextSize = 14, TextColor3 = ACCENT, TextStrokeTransparency = 1 }, key)
	end

	local panel = make("Frame", { Size = UDim2.fromOffset(210, 196), Position = UDim2.new(1, -24, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = PANEL_COLOR, BackgroundTransparency = 0.2, BorderSizePixel = 0, LayoutOrder = 2 }, rightColumn or gui)
	stagePanel = panel
	corner(panel, 10)
	text({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 6), Text = "Choose stage", TextSize = 13, TextColor3 = Color3.fromRGB(190, 190, 190) }, panel)
	leftButton = button({ Size = UDim2.fromOffset(30, 30), Position = UDim2.fromOffset(10, 26), Text = "◀", TextSize = 15, BackgroundColor3 = Color3.fromRGB(55, 58, 66) }, panel)
	rightButton = button({ Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -40, 0, 26), Text = "▶", TextSize = 15, BackgroundColor3 = Color3.fromRGB(55, 58, 66) }, panel)
	stageLabel = text({ Size = UDim2.new(1, -90, 0, 30), Position = UDim2.fromOffset(45, 26), Text = "", TextSize = 22 }, panel)
	themeLabel = text({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 56), Text = "", TextSize = 14 }, panel)
	themeStroke = make("UIStroke", { Thickness = 2, Transparency = 0.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, panel)
	stageHint = text({ Size = UDim2.new(1, -16, 0, 28), Position = UDim2.fromOffset(8, 72), Text = "", TextSize = 12, TextWrapped = true, TextColor3 = Color3.fromRGB(195, 195, 195) }, panel)
	playButton = button({ Size = UDim2.new(1, -20, 0, 34), Position = UDim2.fromOffset(10, 102), Text = touch and "Play" or "Play (K)", TextSize = 19, BackgroundColor3 = Color3.fromRGB(70, 160, 80) }, panel)
	cancelButton = button({ Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 138), Text = touch and "Cancel" or "Cancel (X)", TextSize = 13, BackgroundColor3 = Color3.fromRGB(150, 60, 55), Visible = false }, panel)
	statusLabel = text({ Size = UDim2.new(1, -16, 0, 28), Position = UDim2.fromOffset(8, 136), Text = "", TextSize = 12, TextWrapped = true, TextColor3 = Color3.fromRGB(255, 200, 120) }, panel)
	if touch then
		touchScale(rankPanel)
		touchScale(rightColumn)
	end

	leftButton.Activated:Connect(function()
		changeStage(-1)
	end)
	rightButton.Activated:Connect(function()
		changeStage(1)
	end)
	playButton.Activated:Connect(press)
	cancelButton.Activated:Connect(cancel)
	-- คอม: เมาส์ถูกล็อกกลางจอ จึงใช้ปุ่ม K เริ่ม / X ยกเลิก
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not gui.Enabled or (LobbyUi.IsBlocked and LobbyUi.IsBlocked()) then
			return
		end
		if input.KeyCode == Enum.KeyCode.K then
			press()
		elseif input.KeyCode == Enum.KeyCode.X then
			cancel()
		elseif input.KeyCode == Enum.KeyCode.L then
			openLoadout()
		end
	end)
	PartyUi.Changed:Connect(function()
		statusUntil = 0
		LobbyUi.Refresh()
	end)

	-- คลังอาวุธ: เปิดได้จากจุดในลาน, ปุ่มมุมขวาบน หรือปุ่ม L
	local prompt = workspace:WaitForChild("Lobby"):WaitForChild("LoadoutStation"):WaitForChild("PromptPart"):WaitForChild("LoadoutPrompt")
	prompt.Triggered:Connect(openLoadout)
	loadoutButton.Activated:Connect(openLoadout)

	-- หุ่นฝึกส่ายเมื่อโดน (server ตั้ง attribute HitAt)
	for _, dummy in game:GetService("CollectionService"):GetTagged("TrainingDummy") do
		local rest = dummy:GetPivot()
		local token = 0
		dummy:GetAttributeChangedSignal("HitAt"):Connect(function()
			token += 1
			local mine = token
			dummy:PivotTo(rest * CFrame.Angles(math.rad(-8), 0, 0))
			task.delay(0.12, function()
				if token == mine then
					dummy:PivotTo(rest)
				end
			end)
		end)
	end

	-- ปลดล็อคด่านใหม่ -> หัวหน้าทีมเลื่อนไปด่านสูงสุดให้เอง
	player:GetAttributeChangedSignal("UnlockedStage"):Connect(function()
		local state = PartyUi.GetState()
		if state and PartyUi.IsLeader() and state.Status == "Idle" and state.Stage < unlockedStage() then
			task.spawn(PartyUi.Action, "SetStage", unlockedStage())
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.15 then
			elapsed = 0
			LobbyUi.Refresh()
		end
	end)
	LobbyUi.Refresh()
end

return LobbyUi
