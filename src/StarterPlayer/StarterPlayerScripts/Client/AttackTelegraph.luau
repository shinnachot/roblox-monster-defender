-- AttackTelegraph: วาดพื้นที่โจมตีสีแดงบนพื้นก่อนท่าฟันกวาดของ Boss จะโดน (ทำงานเอง)
--   พื้นแดงจาง = รัศมี/มุมที่โดนจริง, สีแดงเข้มค่อยๆ ขยายจากตัว Boss จนเต็มวง = จังหวะที่ดาเมจลง
--   รูปทรงตรงกับการคิดดาเมจใน MonsterService.meleeAttack (วงกวาด + วงกลมเล็กรัศมี 3 รอบตัว)
--   ShowLine = สี่เหลี่ยมยาว (เส้นไฟของ Magma Golem); ทั้งสองแบบคืนฟังก์ชันยกเลิก (เช่น Ember Imp ถูกฆ่าก่อนระเบิด)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local RED = Color3.fromRGB(255, 40, 30)
local THICK = 0.05
local SLICE_DEG = 15
local INNER_RADIUS = 3

local AttackTelegraph = {}

local function newPart(class, parent, transparency)
	local part = Instance.new(class)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = RED
	part.Transparency = transparency
	part.Parent = parent
	return part
end

-- สามเหลี่ยม a,b,c ด้วย WedgePart สองชิ้น
local function setTriangle(w1, w2, a, b, c)
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	w1.Size = Vector3.new(THICK, height, math.abs(ab:Dot(back)))
	w1.CFrame = CFrame.fromMatrix((a + b) / 2, right, up, back)
	w2.Size = Vector3.new(THICK, height, math.abs(ac:Dot(back)))
	w2.CFrame = CFrame.fromMatrix((a + c) / 2, -right, up, -back)
end

-- วงกวาด (sector) ที่ปรับรัศมีได้
local function newSector(parent, transparency, arcDeg)
	local slices = math.max(1, math.ceil(arcDeg / SLICE_DEG))
	local wedges = {}
	for i = 1, slices do
		wedges[i] = { newPart("WedgePart", parent, transparency), newPart("WedgePart", parent, transparency) }
	end
	local disc = newPart("Part", parent, transparency)
	disc.Shape = Enum.PartType.Cylinder
	return function(center, look, radius)
		local step = math.rad(arcDeg) / slices
		local start = -math.rad(arcDeg) / 2
		local function point(angle)
			local dir = CFrame.Angles(0, angle, 0):VectorToWorldSpace(look)
			return center + dir * radius
		end
		for i, pair in wedges do
			setTriangle(pair[1], pair[2], center, point(start + (i - 1) * step), point(start + i * step))
		end
		local d = math.min(radius, INNER_RADIUS) * 2
		disc.Size = Vector3.new(THICK, d, d)
		disc.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	end
end

local function groundY(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { workspace:FindFirstChild("Monsters") }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position, Vector3.new(0, -40, 0), params)
	return hit and hit.Position.Y or position.Y - 3
end

-- เรียก setFill(0..1) ทุกเฟรมจนครบ duration แล้ววาบจางหาย; คืนฟังก์ชันยกเลิก
local function run(model, duration, setFill)
	model.Parent = workspace
	local started = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - started) / duration, 0, 1)
		setFill(t)
		if t >= 1 then
			conn:Disconnect()
			-- จังหวะโดน: สว่างวาบแล้วจางหาย
			local fadeStart = os.clock()
			conn = RunService.RenderStepped:Connect(function()
				local f = math.clamp((os.clock() - fadeStart) / 0.25, 0, 1)
				for _, part in model:GetChildren() do
					part.Transparency = 0.1 + 0.9 * f
				end
				if f >= 1 then
					conn:Disconnect()
					model:Destroy()
				end
			end)
		end
	end)
	return function()
		conn:Disconnect()
		model:Destroy()
	end
end

function AttackTelegraph.Show(rootCFrame, radius, arcDeg, duration)
	local look = rootCFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.01 then
		return
	end
	look = look.Unit
	local pos = rootCFrame.Position
	local center = Vector3.new(pos.X, groundY(pos) + 0.08, pos.Z)

	local model = Instance.new("Model")
	model.Name = "AttackTelegraph"
	local area = newSector(model, 0.75, arcDeg)
	local fill = newSector(model, 0.35, arcDeg)
	area(center, look, radius)
	fill(center + Vector3.new(0, 0.02, 0), look, 0.1)
	return run(model, duration, function(t)
		fill(center + Vector3.new(0, 0.02, 0), look, math.max(0.1, radius * t))
	end)
end

-- สี่เหลี่ยมยาวจาก startCFrame ไปข้างหน้า length กว้าง width; สีเข้มวิ่งจากต้นไปปลาย
function AttackTelegraph.ShowLine(startCFrame, length, width, duration)
	local pos = startCFrame.Position
	local look = (startCFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local ground = Vector3.new(pos.X, groundY(pos) + 0.08, pos.Z)
	local cf = CFrame.lookAt(ground, ground + look)
	local model = Instance.new("Model")
	model.Name = "AttackTelegraph"
	local area = newPart("Part", model, 0.75)
	area.Size = Vector3.new(width, THICK, length)
	area.CFrame = cf * CFrame.new(0, 0, -length / 2)
	local fill = newPart("Part", model, 0.35)
	return run(model, duration, function(t)
		local l = math.max(0.1, length * t)
		fill.Size = Vector3.new(width, THICK, l)
		fill.CFrame = cf * CFrame.new(0, 0.02, -l / 2)
	end)
end

Remotes:WaitForChild("AttackTelegraph").OnClientEvent:Connect(AttackTelegraph.Show)
task.spawn(function()
	Remotes:WaitForChild("LineTelegraph").OnClientEvent:Connect(AttackTelegraph.ShowLine)
end)

return AttackTelegraph
