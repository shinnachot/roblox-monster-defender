-- VillagerService: ฉากเปิดด่าน — ชาวบ้านวิ่งหนี monster จากถนนเข้ามาหลบในป้อม (ตั้งค่าใน Config.Villagers)
-- เป็นฉากอย่างเดียว: ไม่ชนอะไร (CanCollide/CanQuery = false) จึงไม่ขวางผู้เล่น ลูกธนู หรือการหาทางของ monster
-- และ monster ไม่สนใจชาวบ้าน — อยู่ในป้อมจนจบแมตช์ (WaveService เรียก Clear)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PathfindingService = game:GetService("PathfindingService")

local Config = require(ReplicatedStorage.Shared.GameConfig)
local Assets = ReplicatedStorage.Assets

local VillagerService = {}

local Cfg = Config.Villagers
local rng = Random.new()
local generation = 0 -- เพิ่มทุกครั้งที่ Clear: เธรดของรอบก่อนหยุดเอง
local expected = 0 -- จำนวนชาวบ้านของรอบนี้ (0 = ไม่มีฉากชาวบ้าน)
local spawned = 0

local folder = workspace:FindFirstChild("Villagers") or Instance.new("Folder")
folder.Name = "Villagers"
folder.Parent = workspace

local function loadTrack(animator, name, looped)
	local animation = Assets.Animations:FindFirstChild(name)
	if not animation then
		return nil
	end
	local track = animator:LoadAnimation(animation)
	track.Looped = looped
	return track
end

local function buildVillager(index)
	local desc = Instance.new("HumanoidDescription")
	local skin = Cfg.SkinColors[rng:NextInteger(1, #Cfg.SkinColors)]
	local shirt = Cfg.ShirtColors[(index - 1) % #Cfg.ShirtColors + 1]
	local pants = Cfg.PantsColors[rng:NextInteger(1, #Cfg.PantsColors)]
	desc.HeadColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.TorsoColor = shirt
	desc.LeftLegColor = pants
	desc.RightLegColor = pants
	local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok then
		warn("[VillagerService] build failed:", model)
		return nil
	end
	model.Name = "Villager"
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
		end
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.BreakJointsOnDeath = false
	hum.WalkSpeed = Cfg.Speed * rng:NextNumber(0.9, 1.1)
	hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	return model, hum
end

-- ป้ายข้อความเหนือหัวตอนวิ่งหนี
local function shout(model, text)
	local head = model:FindFirstChild("Head")
	if not head then
		return nil
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(140, 32)
	gui.StudsOffset = Vector3.new(0, 2.2, 0)
	gui.MaxDistance = 140
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = text
	label.Parent = gui
	gui.Parent = head
	return gui
end

local function moveAndWait(hum, root, position, gen)
	local travel = (position - root.Position).Magnitude / math.max(hum.WalkSpeed, 1)
	-- MoveTo หมดเวลาเองที่ 8 วินาที: ช่วงทางยาวกว่านั้นต้องสั่งซ้ำ
	while travel > 6 and gen == generation and hum.Parent do
		hum:MoveTo(position)
		task.wait(5)
		travel = (position - root.Position).Magnitude / math.max(hum.WalkSpeed, 1)
	end
	hum:MoveTo(position)
	local done = false
	local conn = hum.MoveToFinished:Connect(function()
		done = true
	end)
	local deadline = os.clock() + travel + 2
	while not done and os.clock() < deadline and gen == generation and hum.Parent do
		task.wait(0.05)
	end
	conn:Disconnect()
end

-- เส้นทางจากจุดเริ่มถึงจุดหลบ (อ้อมหิน/กำแพงเตี้ย ผ่านประตูหน้า); หาไม่ได้ -> วิ่งตรงผ่านประตู
local function route(from, to)
	local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = false, WaypointSpacing = 8 })
	local ok = pcall(path.ComputeAsync, path, from, to)
	if ok and path.Status == Enum.PathStatus.Success then
		local points = {}
		for _, waypoint in path:GetWaypoints() do
			table.insert(points, waypoint.Position)
		end
		return points
	end
	warn("[VillagerService] no path, running straight:", path.Status)
	local y = to.Y
	return { Vector3.new(0, y, Config.Map.LaneEndZ), Vector3.new(0, y, Config.Map.GateZ + 10), to }
end

-- จุดเริ่มวิ่งที่ไม่ทับสิ่งกีดขวางของสนาม (ด่าน 2+ มีกองฟาง/ตอไม้ในช่วงนี้) — สุ่มใหม่สูงสุด 12 ครั้ง
local function pickStart()
	local params = OverlapParams.new()
	params.RespectCanCollide = true
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder }
	local start
	for _ = 1, 12 do
		start = Vector3.new(rng:NextNumber(-Cfg.StartSpreadX, Cfg.StartSpreadX), 4, Cfg.StartZ - rng:NextNumber(0, Cfg.StartDepth))
		if #workspace:GetPartBoundsInBox(CFrame.new(start), Vector3.new(4, 5, 4), params) == 0 then
			break
		end
	end
	return start
end

local function runVillager(index, gen)
	local model, hum = buildVillager(index)
	if not model or gen ~= generation then
		if model then
			model:Destroy()
		end
		return
	end
	local start = pickStart()
	local col = (index - 1) % Cfg.ShelterColumns
	local row = math.floor((index - 1) / Cfg.ShelterColumns)
	local shelter = Cfg.Shelter
		+ Vector3.new((col - (Cfg.ShelterColumns - 1) / 2) * Cfg.ShelterSpacing, 0, row * Cfg.ShelterSpacing)
		+ Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))

	model:PivotTo(CFrame.lookAt(start, start + Vector3.new(0, 0, 1)))
	model.Parent = folder
	spawned += 1
	local root = model:FindFirstChild("HumanoidRootPart")
	pcall(root.SetNetworkOwner, root, nil)

	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local walk = loadTrack(animator, "MonsterWalk", true)
	local idle = loadTrack(animator, "MonsterIdle", true)
	if walk then
		walk:Play(0.2, 1, hum.WalkSpeed / 12)
	end
	local bubble = shout(model, Cfg.Shouts[rng:NextInteger(1, #Cfg.Shouts)])

	for _, point in route(start, shelter) do
		if gen ~= generation or not model.Parent then
			return
		end
		moveAndWait(hum, root, point, gen)
	end
	if gen ~= generation or not model.Parent then
		return
	end
	-- ถึงที่หลบ: หยุดวิ่ง หันหน้าไปทางประตู แล้วยืนรอ
	hum:MoveTo(root.Position)
	if walk then
		walk:Stop(0.3)
	end
	if idle then
		idle:Play(0.3)
	end
	if bubble then
		bubble.TextLabel.Text = Cfg.SafeShout
		task.delay(3, function()
			bubble:Destroy()
		end)
	end
	task.wait(0.2)
	local pos = root.Position
	root.CFrame = CFrame.lookAt(pos, Vector3.new(pos.X, pos.Y, Config.Map.GateZ))
	root.Anchored = true
end

-- เริ่มฉากชาวบ้านหนีเข้าป้อม (เฉพาะ stage ที่ตั้งไว้ใน Config.Villagers.Stages)
function VillagerService.StartIntro(stage)
	VillagerService.Clear()
	if not Cfg.Stages[stage] then
		return
	end
	local gen = generation
	expected = Cfg.Count
	for index = 1, Cfg.Count do
		task.delay((index - 1) * Cfg.Stagger, runVillager, index, gen)
	end
end

function VillagerService.Clear()
	generation += 1
	expected, spawned = 0, 0
	folder:ClearAllChildren()
end

-- ชาวบ้านทุกคนของรอบนี้ออกวิ่งแล้ว และเข้ามาเลย Z = minZ (ผ่านประตูเข้ามาในป้อม) ครบทุกคน (ไม่มีชาวบ้าน = true)
function VillagerService.AllInside(minZ)
	if spawned < expected then
		return false
	end
	for _, model in folder:GetChildren() do
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and root.Position.Z < minZ then
			return false
		end
	end
	return true
end

return VillagerService
