-- BlockFx: ภาพ/เสียงตอน monster ใช้โล่กันการโจมตี (server ยิง Remotes.MonsterBlocked มาให้ทุกคน)
--   ประกายน้ำแข็งแตกจากหน้าโล่ + โล่สว่างวาบ + เสียงโลหะ (ตัวหนังสือ BLOCK แสดงจาก DamageDealt เฉพาะคนตี)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Sfx = require(script.Parent:WaitForChild("Sfx"))

local BlockFx = {}

local ICE = Color3.fromRGB(190, 235, 255)

local function sparks(cframe)
	local attachment = Instance.new("Attachment")
	attachment.Parent = workspace.Terrain
	attachment.WorldCFrame = cframe
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(Color3.new(1, 1, 1), ICE)
	emitter.LightEmission = 0.8
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0) })
	emitter.Lifetime = NumberRange.new(0.25, 0.5)
	emitter.Speed = NumberRange.new(10, 20)
	emitter.SpreadAngle = Vector2.new(60, 60)
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Acceleration = Vector3.new(0, -35, 0)
	emitter.Rate = 0
	emitter.Parent = attachment
	emitter:Emit(18)
	Debris:AddItem(attachment, 0.8)
end

local function onBlocked(model)
	local shield = model and model.Parent and model:FindFirstChild("FrostShield")
	if not shield then
		return
	end
	local front = shield.CFrame * CFrame.new(0, 0, -shield.Size.Z / 2 - 0.2)
	sparks(front)
	Sfx.Play("FrostBlock", front.Position)
	local flash = Instance.new("Highlight")
	flash.Adornee = shield
	flash.FillColor = ICE
	flash.OutlineColor = Color3.new(1, 1, 1)
	flash.FillTransparency = 0.35
	flash.DepthMode = Enum.HighlightDepthMode.Occluded
	flash.Parent = shield
	TweenService:Create(flash, TweenInfo.new(0.2), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	Debris:AddItem(flash, 0.25)
end

-- server สร้าง remote ตอน MonsterService.Init: รอแบบไม่บล็อกสคริปต์หลัก
task.spawn(function()
	ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MonsterBlocked").OnClientEvent:Connect(onBlocked)
end)

return BlockFx
