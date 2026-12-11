-- Weather: สภาพอากาศตามด่าน (workspace attribute "Weather" จาก ArenaService)
--   "Snow" = หิมะตกในกล่องที่ตามกล้อง (อนุภาคน้อยแต่ดูเต็มจอ) — เห็นเฉพาะเครื่องตัวเอง
--   "Embers" = สะเก็ดไฟลอยขึ้นช้า ๆ ตามลม จากกล่องใต้กล้อง
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Weather = {}

local HEIGHT = 22 -- สูงเหนือกล้อง
local AHEAD = 18 -- เลื่อนไปข้างหน้ากล้อง

local cloud = nil
local follow = nil
local current = nil -- ชนิดที่แสดงอยู่

local function newSnow(touch)
	local snow = Instance.new("ParticleEmitter")
	snow.Texture = "rbxasset://textures/particles/smoke_main.dds"
	snow.Color = ColorSequence.new(Color3.new(1, 1, 1))
	snow.LightInfluence = 0.3
	snow.LightEmission = 0.4
	snow.Size = NumberSequence.new(0.2)
	snow.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.1, 0.1), NumberSequenceKeypoint.new(0.9, 0.2), NumberSequenceKeypoint.new(1, 1) })
	snow.EmissionDirection = Enum.NormalId.Bottom
	snow.Speed = NumberRange.new(8, 12)
	snow.Lifetime = NumberRange.new(3, 4)
	snow.Acceleration = Vector3.new(2.5, 0, 1) -- ลมพัดเฉียง
	snow.Rotation = NumberRange.new(0, 360)
	snow.Rate = touch and 140 or 320 -- มือถือลดจำนวน
	return snow
end

local function newEmbers(touch)
	local embers = Instance.new("ParticleEmitter")
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 180, 80), Color3.fromRGB(255, 60, 10))
	embers.LightInfluence = 0
	embers.LightEmission = 1
	embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.05) })
	embers.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.1), NumberSequenceKeypoint.new(1, 1) })
	embers.EmissionDirection = Enum.NormalId.Top
	embers.Speed = NumberRange.new(3, 6)
	embers.SpreadAngle = Vector2.new(30, 30)
	embers.Lifetime = NumberRange.new(3, 5)
	embers.Acceleration = Vector3.new(2, 0.5, 0.8)
	embers.Rate = touch and 35 or 80
	return embers
end

-- Offset = ความสูงของกล่องเทียบกับกล้อง
local KINDS = {
	Snow = { New = newSnow, Offset = HEIGHT },
	Embers = { New = newEmbers, Offset = -8 },
}

local function start(kind)
	cloud = Instance.new("Part")
	cloud.Name = "WeatherCloud"
	cloud.Size = Vector3.new(110, 1, 110)
	cloud.Transparency = 1
	cloud.Anchored = true
	cloud.CanCollide = false
	cloud.CanQuery = false
	cloud.CanTouch = false
	cloud.CastShadow = false
	local offset = KINDS[kind].Offset
	KINDS[kind].New(UserInputService.PreferredInput == Enum.PreferredInput.Touch).Parent = cloud
	cloud.Parent = workspace
	follow = RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local look = camera.CFrame.LookVector
		cloud.Position = camera.CFrame.Position + Vector3.new(look.X * AHEAD, offset, look.Z * AHEAD)
	end)
end

local function update()
	local kind = workspace:GetAttribute("Weather")
	kind = KINDS[kind] and kind or nil
	if kind == current then
		return
	end
	if cloud then
		follow:Disconnect()
		cloud:Destroy()
		cloud, follow = nil, nil
	end
	current = kind
	if kind then
		start(kind)
	end
end

workspace:GetAttributeChangedSignal("Weather"):Connect(update)
update()

return Weather
