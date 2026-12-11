-- HealFx: ภาพตอน Bog Shaman ฮีล (server ยิง Remotes.MonsterHealed มาให้ทุกคน)
--   วงแสงเขียวขยายออกจากเท้าตัวฮีลจนถึงรัศมีฮีล + เส้นเขียวจากไม้เท้าไปหาตัวที่ได้ฮีล
--   + ตัวที่ได้ฮีลเรืองเขียวแวบหนึ่ง + ตัวเลข "+25" สีเขียวลอยขึ้น
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local DamageNumbers = require(script.Parent:WaitForChild("DamageNumbers"))

local HealFx = {}

local GREEN = Color3.fromRGB(110, 255, 140)
local LIFETIME = 0.8

local function rootOf(model)
	return model and model.Parent and (model.PrimaryPart or model:FindFirstChild("HumanoidRootPart"))
end

-- จุดปล่อยเส้นฮีล: ลูกแก้วบนไม้เท้า (ถ้ามี) ไม่งั้นเหนือหัว
local function sourcePart(shaman)
	local held = shaman:FindFirstChild("HeldWeapon")
	local orb = held and held:FindFirstChild("Orb")
	if orb then
		return orb, Vector3.zero
	end
	local root = rootOf(shaman)
	return root, Vector3.new(0, 2.5, 0)
end

local function ring(position, radius)
	local disc = Instance.new("Part")
	disc.Name = "HealRing"
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Shape = Enum.PartType.Cylinder
	disc.Material = Enum.Material.Neon
	disc.Color = GREEN
	disc.Transparency = 0.35
	disc.Size = Vector3.new(0.15, 3, 3)
	disc.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	disc.Parent = workspace
	local info = TweenInfo.new(LIFETIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(disc, info, { Size = Vector3.new(0.15, radius * 2, radius * 2), Transparency = 1 }):Play()
	Debris:AddItem(disc, LIFETIME + 0.1)
end

local function beam(fromPart, fromOffset, toPart)
	local a0 = Instance.new("Attachment")
	a0.Position = fromOffset
	a0.Parent = fromPart
	local a1 = Instance.new("Attachment")
	a1.Parent = toPart
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Color = ColorSequence.new(GREEN)
	b.LightEmission = 1
	b.LightInfluence = 0
	b.FaceCamera = true
	b.Width0 = 0.5
	b.Width1 = 0.25
	b.Segments = 12
	b.CurveSize0 = 2
	b.CurveSize1 = -1
	b.Transparency = NumberSequence.new(0.1)
	b.Parent = a0
	-- จางลงทีละขั้น (Beam tween ค่า NumberSequence ไม่ได้)
	task.spawn(function()
		for i = 1, 8 do
			task.wait(LIFETIME / 8)
			if not b.Parent then
				break
			end
			b.Transparency = NumberSequence.new(0.1 + 0.9 * i / 8)
		end
		a0:Destroy()
		a1:Destroy()
	end)
end

local function glow(model)
	local h = Instance.new("Highlight")
	h.FillColor = GREEN
	h.OutlineColor = Color3.fromRGB(210, 255, 220)
	h.FillTransparency = 0.45
	h.OutlineTransparency = 0.2
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = model
	TweenService:Create(h, TweenInfo.new(LIFETIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	Debris:AddItem(h, LIFETIME + 0.1)
end

local function onHealed(shaman, healed, radius)
	local root = rootOf(shaman)
	if not root then
		return
	end
	local hum = shaman:FindFirstChildOfClass("Humanoid")
	local feet = root.Position - Vector3.new(0, (hum and hum.HipHeight or 2) + root.Size.Y / 2 - 0.2, 0)
	ring(feet, radius)
	local from, offset = sourcePart(shaman)
	for _, entry in healed do
		local model, amount = entry[1], entry[2]
		local target = rootOf(model)
		if target then
			beam(from, offset, target)
			glow(model)
			DamageNumbers.Show(target.Position + Vector3.new(0, 2.5, 0), amount, false, GREEN, "+" .. amount)
		end
	end
end

-- server สร้าง remote ตอน MonsterService.Init: รอแบบไม่บล็อกสคริปต์หลัก
task.spawn(function()
	ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MonsterHealed").OnClientEvent:Connect(onHealed)
end)

return HealFx
