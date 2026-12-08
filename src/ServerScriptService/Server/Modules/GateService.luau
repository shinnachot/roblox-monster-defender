-- GateService: ประตูไม้สองบานที่ช่องทางเข้าหน้าป้อม + คันโยกด้านใน (ตั้งค่าใน Config.Gate)
--   เริ่มแมตช์: เปิดอยู่ -> ชาวบ้านเข้ามาครบ (หรือครบ AutoCloseTimeout) -> ปิดเอง
--   คันโยก: ผู้เล่นที่ยืนอยู่ด้านในเท่านั้นที่เปิด/ปิดได้
--   ปิดอยู่ = กั้น monster (MonsterService ให้ตัวที่อยู่ข้างนอกตีประตูแทน), HP หมด = พังถาวรจนจบแมตช์
-- สถานะเผยแพร่เป็น attribute บน workspace: GateState (Open/Closed/Broken), GateHP, GateMaxHP
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = ReplicatedStorage.Remotes
local VillagerService = require(script.Parent.VillagerService)

local GateService = {}

local Cfg = Config.Gate
local OPEN_ANGLE = 92
local HINGE_INSET = 0.6 -- บานพับเข้าไปแนบผนังช่องประตูได้พอดี ไม่จมเข้าไปในกำแพง
local WOOD = { Color3.fromRGB(112, 74, 44), Color3.fromRGB(96, 63, 37) }
local IRON = Color3.fromRGB(58, 58, 64)

local state = nil
local generation = 0

local function newPart(props, parent)
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		part[key] = value
	end
	part.Parent = parent
	return part
end

-- บานประตูหนึ่งบาน: side = -1 บานซ้าย (บานพับที่ X ติดลบ), 1 บานขวา; เก็บชิ้นส่วนเป็น offset จากบานพับ
local function buildDoor(model, side)
	local width = Cfg.HalfWidth - HINGE_INSET
	local height = Cfg.Height
	local hinge = CFrame.new(side * width, Cfg.FloorY, Cfg.PlaneZ)
	local toward = -side -- บานยื่นเข้าหากลางช่องประตู
	local parts = {}
	local planks = 4
	for i = 1, planks do
		local plank = newPart({
			Name = "Plank",
			Size = Vector3.new(width / planks - 0.04, height, 1),
			Color = WOOD[i % 2 + 1],
			Material = Enum.Material.WoodPlanks,
		}, model)
		table.insert(parts, { plank, CFrame.new(toward * width * (i - 0.5) / planks, height / 2, 0) })
	end
	for _, y in { 2, height / 2, height - 2 } do
		local band = newPart({
			Name = "Band",
			Size = Vector3.new(width - 0.3, 0.7, 1.3),
			Color = IRON,
			Material = Enum.Material.Metal,
		}, model)
		table.insert(parts, { band, CFrame.new(toward * width / 2, y, 0) })
	end
	return { Hinge = hinge, Parts = parts, Side = side }
end

local function setAngle(angle)
	state.Angle = angle
	for _, door in state.Doors do
		local pivot = door.Hinge * CFrame.Angles(0, math.rad(angle * door.Side), 0)
		for _, entry in door.Parts do
			entry[1].CFrame = pivot * entry[2]
		end
	end
end

local function buildHealthBar(model)
	local anchor = newPart({
		Name = "HealthAnchor",
		Size = Vector3.new(1, 1, 1),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CFrame = CFrame.new(0, Cfg.FloorY + Cfg.Height + 6, Cfg.PlaneZ - 1),
	}, model)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(9, 0, 1.4, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 170
	gui.LightInfluence = 0
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	back.BackgroundTransparency = 0.25
	back.BorderSizePixel = 0
	back.Parent = gui
	Instance.new("UICorner", back).CornerRadius = UDim.new(0.3, 0)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Position = UDim2.fromScale(0.02, 0.15)
	fill.Size = UDim2.fromScale(0.96, 0.7)
	fill.BackgroundColor3 = Color3.fromRGB(210, 150, 60)
	fill.BorderSizePixel = 0
	fill.Parent = back
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0.3, 0)
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Parent = back
	gui.Parent = anchor
	return gui, fill, label
end

local function refreshBar()
	local ratio = state.HP / Cfg.MaxHP
	state.Fill.Size = UDim2.fromScale(0.96 * ratio, 0.7)
	state.Fill.BackgroundColor3 = ratio > 0.5 and Color3.fromRGB(210, 150, 60)
		or ratio > 0.25 and Color3.fromRGB(220, 110, 50)
		or Color3.fromRGB(210, 50, 45)
	state.Label.Text = string.format("Gate %d / %d", math.ceil(state.HP), Cfg.MaxHP)
end

local function setLeverPose(open)
	local tilt = math.rad(open and -40 or 40)
	local base = state.LeverBase.CFrame
	local pivot = base * CFrame.new(0, 0.6, 0) * CFrame.Angles(tilt, 0, 0)
	state.LeverStick.CFrame = pivot * CFrame.new(0, 1.3, 0)
	state.LeverKnob.CFrame = pivot * CFrame.new(0, 2.6, 0)
	state.Prompt.ActionText = open and "Close Gate" or "Open Gate"
end

function GateService.IsInside(position)
	return position.Z > Cfg.PlaneZ
end

-- ประตูปิด (หรือกำลังปิด) และยังไม่พัง: ด้านนอกกับด้านในถูกแยกกัน
function GateService.IsBlocking()
	return state ~= nil and not state.Broken and not state.Open
end

-- ประตูปิดกั้นระหว่างสองจุดนี้ (อยู่คนละด้าน)
function GateService.Separates(a, b)
	return GateService.IsBlocking() and GateService.IsInside(a) ~= GateService.IsInside(b)
end

-- จุดบนหน้าบานประตู (ด้านนอก) ที่ใกล้ position ที่สุด
function GateService.FacePoint(position, y)
	local limit = Cfg.HalfWidth - 1.5
	return Vector3.new(math.clamp(position.X, -limit, limit), y or position.Y, Cfg.PlaneZ - 0.6)
end

function GateService.IsGatePart(instance)
	return state ~= nil and not state.Broken and instance:IsDescendantOf(state.Model)
end

function GateService.SetOpen(open)
	if not state or state.Broken or state.Open == open then
		return
	end
	state.Open = open
	workspace:SetAttribute("GateState", open and "Open" or "Closed")
	setLeverPose(open)
	Remotes.WorldSound:FireAllClients("Slam", Vector3.new(0, 4, Cfg.PlaneZ))
	local token = {}
	state.SwingToken = token
	local from, to = state.Angle, open and OPEN_ANGLE or 0
	local duration = Cfg.SwingTime * math.abs(to - from) / OPEN_ANGLE
	local started = os.clock()
	task.spawn(function()
		while state and state.SwingToken == token and not state.Broken do
			local t = duration > 0 and math.clamp((os.clock() - started) / duration, 0, 1) or 1
			local eased = 1 - (1 - t) * (1 - t)
			setAngle(from + (to - from) * eased)
			if t >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
	end)
end

local function shatter()
	state.Broken = true
	state.SwingToken = nil
	workspace:SetAttribute("GateState", "Broken")
	workspace:SetAttribute("GateHP", 0)
	state.Prompt.Enabled = false
	state.Bar:Destroy()
	Remotes.WorldSound:FireAllClients("Slam", Vector3.new(0, 4, Cfg.PlaneZ))
	local rng = Random.new()
	for _, door in state.Doors do
		for _, entry in door.Parts do
			local part = entry[1]
			part.CanQuery = false
			part.Anchored = false
			part.AssemblyLinearVelocity = Vector3.new(rng:NextNumber(-8, 8), rng:NextNumber(6, 14), rng:NextNumber(14, 26))
			part.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-4, 4), rng:NextNumber(-4, 4), rng:NextNumber(-4, 4))
		end
	end
	local gen = generation
	task.delay(2.5, function()
		if gen ~= generation or not state then
			return
		end
		-- เศษประตูไม่ขวางทาง monster: จางแล้วหายไป
		for _, door in state.Doors do
			for _, entry in door.Parts do
				entry[1].CanCollide = false
				entry[1].Transparency = 0.5
			end
		end
		task.wait(1.5)
		if gen == generation and state then
			for _, door in state.Doors do
				for _, entry in door.Parts do
					entry[1]:Destroy()
				end
			end
		end
	end)
end

function GateService.Damage(amount)
	if not GateService.IsBlocking() or amount <= 0 then
		return
	end
	state.HP = math.max(0, state.HP - amount)
	workspace:SetAttribute("GateHP", math.ceil(state.HP))
	Remotes.WorldSound:FireAllClients("BaseHit", Vector3.new(0, 5, Cfg.PlaneZ - 1))
	if state.HP <= 0 then
		shatter()
	else
		refreshBar()
	end
end

local function buildLever(model)
	local pos = Cfg.Lever
	local base = newPart({
		Name = "LeverBase",
		Size = Vector3.new(1.6, 1.2, 1.6),
		Color = IRON,
		Material = Enum.Material.Metal,
		CFrame = CFrame.new(pos + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, math.rad(90), 0),
	}, model)
	state.LeverBase = base
	state.LeverStick = newPart({
		Name = "LeverStick",
		Size = Vector3.new(0.35, 2.6, 0.35),
		Color = WOOD[1],
		Material = Enum.Material.Wood,
		CanCollide = false,
	}, model)
	state.LeverKnob = newPart({
		Name = "LeverKnob",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.7, 0.7, 0.7),
		Color = Color3.fromRGB(200, 45, 40),
		CanCollide = false,
	}, model)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Gate Lever"
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = Cfg.LeverRange
	prompt.RequiresLineOfSight = false
	prompt.Parent = base
	state.Prompt = prompt
	local gen = generation
	prompt.Triggered:Connect(function(player)
		if gen ~= generation or not state or state.Broken or os.clock() < state.LeverReadyAt then
			return
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root or not GateService.IsInside(root.Position) then
			return -- เปิด/ปิดได้จากด้านในเท่านั้น
		end
		state.LeverReadyAt = os.clock() + Cfg.SwingTime
		GateService.SetOpen(not state.Open)
	end)
end

-- เริ่มแมตช์: สร้างประตู (เฉพาะ stage ที่ตั้งไว้) เปิดอยู่ แล้วปิดเองเมื่อชาวบ้านเข้ามาครบ
function GateService.Setup(stage)
	GateService.Clear()
	if not Cfg.Stages[stage] then
		return
	end
	local model = Instance.new("Model")
	model.Name = "FortGate"
	state = {
		Model = model,
		Open = true,
		Broken = false,
		HP = Cfg.MaxHP,
		Angle = OPEN_ANGLE,
		LeverReadyAt = 0,
	}
	state.Doors = { buildDoor(model, -1), buildDoor(model, 1) }
	state.Bar, state.Fill, state.Label = buildHealthBar(model)
	buildLever(model)
	setAngle(OPEN_ANGLE)
	setLeverPose(true)
	refreshBar()
	model.Parent = workspace
	workspace:SetAttribute("GateMaxHP", Cfg.MaxHP)
	workspace:SetAttribute("GateHP", Cfg.MaxHP)
	workspace:SetAttribute("GateState", "Open")

	local gen = generation
	task.spawn(function()
		local deadline = os.clock() + Cfg.AutoCloseTimeout
		task.wait(2)
		while gen == generation and os.clock() < deadline do
			if VillagerService.AllInside(Cfg.PlaneZ + 14) then
				break
			end
			task.wait(0.25)
		end
		if gen == generation then
			GateService.SetOpen(false)
		end
	end)
end

function GateService.Clear()
	generation += 1
	if state then
		state.Model:Destroy()
		state = nil
	end
	workspace:SetAttribute("GateState", nil)
	workspace:SetAttribute("GateHP", nil)
	workspace:SetAttribute("GateMaxHP", nil)
end

return GateService
