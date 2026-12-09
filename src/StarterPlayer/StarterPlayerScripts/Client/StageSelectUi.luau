-- StageSelectUi: หน้าเลือกด่าน (Sprint 2 งานที่ 0b) — modal กลางจอ เปิดจาก LobbyUi (K / ปุ่ม Choose stage)
-- การ์ดทุกด่านแถวเดียว (จอแคบเลื่อนซ้าย-ขวาได้): รูปฉาก, "Stage N", ชื่อธีมสีประจำด่าน, ✓ ถ้าผ่านแล้ว
--   ด่านที่ล็อค: รูปสีเทา + กุญแจ เลือกไม่ได้ (แตะแล้วบอกวิธีปลดล็อค)
--   หัวหน้าทีมแตะการ์ด = เลือกด่าน (server ตรวจ), ลูกทีมดูได้อย่างเดียว
-- ปุ่ม Play = เริ่มหาผู้เล่นแล้วปิด modal; ปิดด้วย K ซ้ำ (LobbyUi), Esc หรือ ✕
-- รูปฉากอยู่ใน Config.Stages[n].Image (ไม่มี = พื้นสีธีม)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))
local PartyUi = require(script.Parent:WaitForChild("PartyUi"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))

local StageSelectUi = {}

local FONT = Font.fromEnum(Enum.Font.GothamBold)
local PANEL_COLOR = Color3.fromRGB(20, 22, 28)
local GREEN = Color3.fromRGB(70, 160, 80)
local DISABLED = Color3.fromRGB(70, 74, 80)
local LOCKED_TINT = Color3.fromRGB(85, 85, 85)

-- ขนาดตามหน่วยออกแบบ (ย่อทั้งก้อนด้วย UIScale ตามจอ)
local CARD_W, CARD_H, IMAGE_H, GAP = 160, 178, 96, 14
local MODAL_H = 316
local PAD = 18

local player = Players.LocalPlayer
local options = {}
local gui, modal, scale, scroller, hintLabel, playButton
local cards = {} -- [stage] = { Frame, Stroke, Scale, Image, Lock, Check }
local hintUntil = 0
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

local function stageCount()
	return #Config.Waves.Stages
end

local function unlocked()
	return options.UnlockedStage and options.UnlockedStage() or 1
end

local function setHint(message, seconds)
	hintLabel.Text = message
	hintUntil = os.clock() + (seconds or 2.5)
end

-- ขนาด modal ตามจอ: ย่อให้สูงพอดีจอเตี้ย (มือถือแนวนอน) และกว้างไม่เกินจอ
local function layout()
	local view = workspace.CurrentCamera.ViewportSize
	local fullWidth = stageCount() * (CARD_W + GAP) - GAP + PAD * 2 + 4 -- +4: ไม่ให้แถบเลื่อนโผล่เมื่อพอดีจอ
	local s = math.clamp(math.min(view.Y / (MODAL_H + 40), (view.X - 24) / fullWidth), 0.6, 1)
	scale.Scale = s
	local width = math.min(fullWidth, (view.X - 24) / s)
	modal.Size = UDim2.fromOffset(width, MODAL_H)
	scroller.ScrollBarThickness = width < fullWidth and 4 or 0 -- แถบเลื่อนเฉพาะตอนการ์ดล้นจอ
end

local function selectStage(stage)
	local state = PartyUi.GetState()
	if not state then
		return
	end
	if stage > unlocked() then
		setHint(string.format("Win Stage %d to unlock", stage - 1), 3)
		return
	end
	if not PartyUi.IsLeader() then
		setHint("The team leader picks the stage", 2.5)
		return
	end
	if state.Status ~= "Idle" then
		return
	end
	if stage ~= state.Stage then
		task.spawn(PartyUi.Action, "SetStage", stage)
	end
end

local function play()
	local action = options.PlayAction and options.PlayAction()
	if action == "Play" then
		task.spawn(PartyUi.Action, "Play")
		StageSelectUi.Close()
	end
end

local function buildCard(stage)
	local theme = Config.Stages[stage] or {}
	local color = theme.Color or Color3.fromRGB(120, 120, 120)
	local frame = make("TextButton", {
		Name = "Stage" .. stage,
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		BackgroundColor3 = Color3.fromRGB(34, 37, 45),
		BorderSizePixel = 0,
		AutoButtonColor = true,
		Text = "",
		LayoutOrder = stage,
	}, nil)
	corner(frame, 10)
	local stroke = make("UIStroke", { Thickness = 1, Color = Color3.fromRGB(70, 74, 82), ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, frame)
	local cardScale = make("UIScale", { Scale = 1 }, frame)

	-- รูปฉาก (ไม่มีรูป = พื้นสีธีม)
	local image = make("ImageLabel", {
		Size = UDim2.new(1, -12, 0, IMAGE_H),
		Position = UDim2.fromOffset(6, 6),
		BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.35),
		BorderSizePixel = 0,
		Image = theme.Image or "",
		ScaleType = Enum.ScaleType.Crop,
	}, frame)
	corner(image, 7)
	local lock = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, BorderSizePixel = 0, Visible = false, ZIndex = 2 }, image)
	corner(lock, 7)
	text({ Size = UDim2.fromScale(1, 1), Text = "🔒", TextSize = 34, TextStrokeTransparency = 1, ZIndex = 3 }, lock)
	local check = text({ Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, -3, 0, 3), AnchorPoint = Vector2.new(1, 0), Text = "✅", TextSize = 22, TextStrokeTransparency = 1, Visible = false, ZIndex = 2 }, image)

	text({ Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, IMAGE_H + 12), Text = "Stage " .. stage, TextSize = 21 }, frame)
	text({ Size = UDim2.new(1, -10, 0, 20), Position = UDim2.fromOffset(5, IMAGE_H + 40), Text = theme.Name or "", TextSize = 15, TextColor3 = color, TextScaled = false }, frame)
	text({ Size = UDim2.new(1, -10, 0, 16), Position = UDim2.fromOffset(5, IMAGE_H + 60), Text = "", TextSize = 12, TextColor3 = Color3.fromRGB(175, 175, 175), Name = "Sub" }, frame)

	frame.Activated:Connect(function()
		selectStage(stage)
	end)
	frame.Parent = scroller
	cards[stage] = { Frame = frame, Stroke = stroke, Scale = cardScale, Image = image, Lock = lock, Check = check, Color = color, Sub = frame.Sub }
end

function StageSelectUi.Refresh()
	if not modal or not modal.Visible then
		return
	end
	local state = PartyUi.GetState()
	if state and state.Status ~= "Idle" then
		StageSelectUi.Close() -- ทีมเริ่มหาผู้เล่นแล้ว (หัวหน้ากด Play) -> ดูสถานะที่แผงขวาแทน
		return
	end
	local open = unlocked()
	local cleared = (player:GetAttribute("UnlockedStage") or 1) - 1 -- ✓ ตามข้อมูลจริง (ไม่นับ DebugUnlockAll)
	local selected = state and state.Stage or 1
	local leader = PartyUi.IsLeader()
	for stage, card in cards do
		local locked = stage > open
		local isSelected = stage == selected
		card.Lock.Visible = locked
		card.Check.Visible = stage <= cleared
		card.Image.ImageColor3 = locked and LOCKED_TINT or Color3.new(1, 1, 1)
		card.Image.BackgroundColor3 = locked and Color3.fromRGB(50, 50, 50) or card.Color:Lerp(Color3.new(0, 0, 0), 0.35)
		card.Stroke.Color = isSelected and card.Color or Color3.fromRGB(70, 74, 82)
		card.Stroke.Thickness = isSelected and 4 or 1
		card.Scale.Scale = isSelected and 1.06 or 1
		card.Frame.ZIndex = isSelected and 2 or 1
		card.Sub.Text = locked and "Locked" or (stage <= cleared and "Cleared" or "")
	end

	-- ปุ่ม Play ตามสถานะทีม (LobbyUi เป็นคนตัดสิน)
	local action = options.PlayAction and options.PlayAction()
	local label, info = "Play", options.PlayInfo and options.PlayInfo() or ""
	if not leader then
		label = "Waiting for leader"
		info = "The team leader picks the stage and starts the game"
	elseif not touch then
		label = "Play (Enter)"
	end
	playButton.Text = label
	playButton.Active = action == "Play"
	playButton.AutoButtonColor = action == "Play"
	playButton.BackgroundColor3 = action == "Play" and GREEN or DISABLED
	if os.clock() > hintUntil then
		hintLabel.Text = info
	end
end

function StageSelectUi.IsOpen()
	return modal ~= nil and modal.Visible
end

function StageSelectUi.Open()
	if not modal or StageSelectUi.IsOpen() then
		return
	end
	hintUntil = 0
	modal.Visible = true
	CameraController.MenuOpen = true
	layout()
	StageSelectUi.Refresh()
	-- เลื่อนให้เห็นการ์ดที่เลือกอยู่
	local state = PartyUi.GetState()
	local selected = state and state.Stage or 1
	local x = (selected - 1) * (CARD_W + GAP) - (scroller.AbsoluteSize.X / scale.Scale - CARD_W) / 2
	scroller.CanvasPosition = Vector2.new(math.max(0, x), 0)
end

function StageSelectUi.Close()
	if StageSelectUi.IsOpen() then
		modal.Visible = false
		CameraController.MenuOpen = false
	end
end

function StageSelectUi.Toggle()
	if StageSelectUi.IsOpen() then
		StageSelectUi.Close()
	else
		StageSelectUi.Open()
	end
end

-- opts: { Touch, UnlockedStage = fn -> number, PlayAction = fn -> "Play"/nil, PlayInfo = fn -> string }
function StageSelectUi.Init(opts)
	options = opts or {}
	touch = options.Touch == true
	gui = make("ScreenGui", { Name = "StageSelectUi", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6, Enabled = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))
	modal = make("Frame", {
		Name = "Modal",
		Size = UDim2.fromOffset(800, MODAL_H),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = PANEL_COLOR,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Visible = false,
	}, gui)
	corner(modal, 14)
	make("UIStroke", { Thickness = 2, Color = Color3.fromRGB(80, 84, 94) }, modal)
	scale = make("UIScale", { Scale = 1 }, modal)

	text({ Size = UDim2.new(1, -120, 0, 30), Position = UDim2.fromOffset(PAD, 10), Text = "Choose stage", TextSize = 24, TextXAlignment = Enum.TextXAlignment.Left }, modal)
	local close = make("TextButton", {
		Size = UDim2.fromOffset(38, 38),
		Position = UDim2.new(1, -10, 0, 8),
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = Color3.fromRGB(55, 58, 66),
		BorderSizePixel = 0,
		FontFace = FONT,
		Text = "X",
		TextSize = 18,
		TextColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = true,
	}, modal)
	corner(close, 19)
	close.Activated:Connect(StageSelectUi.Close)
	if not touch then
		text({ Size = UDim2.fromOffset(120, 20), Position = UDim2.new(1, -56, 0, 17), AnchorPoint = Vector2.new(1, 0), Text = "K / Esc to close", TextSize = 12, TextColor3 = Color3.fromRGB(150, 150, 150), TextXAlignment = Enum.TextXAlignment.Right }, modal)
	end

	-- แถวการ์ด (เลื่อนแนวนอนเมื่อจอแคบ) — เผื่อขอบไว้ให้การ์ดที่ขยาย 6% ไม่โดนตัด
	scroller = make("ScrollingFrame", {
		Size = UDim2.new(1, -PAD * 2 + 12, 0, CARD_H + 26), -- เผื่อการ์ดที่ขยาย 6% + แถบเลื่อน
		Position = UDim2.fromOffset(PAD - 6, 50),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 4,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(),
		ElasticBehavior = Enum.ElasticBehavior.Always,
	}, modal)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, GAP), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center }, scroller)
	make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, scroller)
	for stage = 1, stageCount() do
		buildCard(stage)
	end

	-- แถวล่าง: ข้อความ + ปุ่ม Play
	hintLabel = text({ Size = UDim2.new(1, -PAD * 2 - 230, 0, 44), Position = UDim2.new(0, PAD, 1, -56), Text = "", TextSize = 14, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 200, 120) }, modal)
	playButton = make("TextButton", {
		Size = UDim2.fromOffset(210, 44),
		Position = UDim2.new(1, -PAD, 1, -56),
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = GREEN,
		BorderSizePixel = 0,
		FontFace = FONT,
		Text = "Play",
		TextSize = 21,
		TextColor3 = Color3.new(1, 1, 1),
	}, modal)
	corner(playButton, 9)
	playButton.Activated:Connect(play)

	-- Esc ปิด, Enter = Play (คอม)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not StageSelectUi.IsOpen() then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			StageSelectUi.Close()
		elseif not processed and (input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter) then
			play()
		end
	end)
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		if StageSelectUi.IsOpen() then
			layout()
		end
	end)
	PartyUi.Changed:Connect(StageSelectUi.Refresh)
end

return StageSelectUi
