-- Weather: สภาพอากาศตามด่าน (workspace attribute "Weather" จาก ArenaService)
--   "Snow" = หิมะตกในกล่องที่ตามกล้อง (อนุภาคน้อยแต่ดูเต็มจอ) — เห็นเฉพาะเครื่องตัวเอง
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Weather = {}

local HEIGHT = 22 -- สูงเหนือกล้อง
local AHEAD = 18 -- เลื่อนไปข้างหน้ากล้อง

local cloud = nil
local follow = nil

local function start()
	cloud = Instance.new("Part")
	cloud.Name = "SnowCloud"
	cloud.Size = Vector3.new(110, 1, 110)
	cloud.Transparency = 1
	cloud.Anchored = true
	cloud.CanCollide = false
	cloud.CanQuery = false
	cloud.CanTouch = false
	cloud.CastShadow = false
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
	snow.Rate = UserInputService.PreferredInput == Enum.PreferredInput.Touch and 140 or 320 -- มือถือลดจำนวน
	snow.Parent = cloud
	cloud.Parent = workspace
	follow = RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local look = camera.CFrame.LookVector
		cloud.Position = camera.CFrame.Position + Vector3.new(look.X * AHEAD, HEIGHT, look.Z * AHEAD)
	end)
end

local function update()
	local snowing = workspace:GetAttribute("Weather") == "Snow"
	if snowing and not cloud then
		start()
	elseif not snowing and cloud then
		follow:Disconnect()
		cloud:Destroy()
		cloud, follow = nil, nil
	end
end

workspace:GetAttributeChangedSignal("Weather"):Connect(update)
update()

return Weather
