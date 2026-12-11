-- EmberFx: ภาพของ monster ด่าน 5 (ทำงานเอง)
--   Ember Imp: attribute FuseUntil (เวลา server ที่จะระเบิด) + FuseRadius -> วงแดง + ตัวกระพริบถี่ขึ้น; attribute หายก่อนเวลา = ถูกฆ่าทัน ยกเลิกวง
--   Magma Golem: attribute Enraged (เฟส 2) -> ตัวแดงขึ้น ไฟลุกทั้งตัว
--   Remotes.FireEffect: "Explosion" (จุด, รัศมี) | "Line" (CFrame, ยาว, กว้าง) | "Puff" (จุด)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local AttackTelegraph = require(script.Parent:WaitForChild("AttackTelegraph"))

local EmberFx = {}

local folder = workspace:WaitForChild("Monsters")
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local FIRE_COLOR = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 225, 130)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 120, 30)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 25, 10)),
})
local FADE = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.6, 0.5), NumberSequenceKeypoint.new(1, 1) })

local function newEmitter(props)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Transparency = FADE
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-60, 60)
	emitter.Rate = 0
	for key, value in props do
		emitter[key] = value
	end
	return emitter
end

-- กล่องใส่อนุภาค (มองไม่เห็น) ที่ลบตัวเองเมื่อครบ life
local function newHolder(cframe, size, life)
	local part = Instance.new("Part")
	part.Name = "EmberFx"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = cframe
	part.Parent = workspace
	Debris:AddItem(part, life)
	return part
end

local function burst(holder, fireCount, smokeCount, size, speed)
	local fire = newEmitter({
		Texture = FIRE, Color = FIRE_COLOR, LightEmission = 0.8, LightInfluence = 0,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.5), NumberSequenceKeypoint.new(0.3, size), NumberSequenceKeypoint.new(1, size * 0.3) }),
		Lifetime = NumberRange.new(0.3, 0.6), Speed = NumberRange.new(speed * 0.4, speed), SpreadAngle = Vector2.new(180, 180), Drag = 4,
	})
	fire.Parent = holder
	fire:Emit(fireCount)
	local smoke = newEmitter({
		Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(70, 55, 50)), LightInfluence = 0.5,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.5), NumberSequenceKeypoint.new(1, size * 1.4) }),
		Lifetime = NumberRange.new(0.6, 1.2), Speed = NumberRange.new(speed * 0.2, speed * 0.5), SpreadAngle = Vector2.new(180, 180), Drag = 3,
		Acceleration = Vector3.new(0, 6, 0),
	})
	smoke.Parent = holder
	smoke:Emit(smokeCount)
end

local function flashLight(holder, range)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 130, 50)
	light.Range = range
	light.Brightness = 6
	light.Shadows = false
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.35), { Brightness = 0 }):Play()
end

local effects = {}

function effects.Explosion(position, radius)
	local holder = newHolder(CFrame.new(position), Vector3.one, 1.5)
	burst(holder, 35, 14, radius * 0.5, radius * 3)
	flashLight(holder, radius * 3)
	-- ลูกไฟขยายเต็มรัศมีที่โดนจริง
	local ball = newHolder(CFrame.new(position), Vector3.one * 2, 0.4)
	ball.Shape = Enum.PartType.Ball
	ball.Material = Enum.Material.Neon
	ball.Color = Color3.fromRGB(255, 130, 40)
	ball.Transparency = 0.35
	TweenService:Create(ball, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * radius * 2, Transparency = 1 }):Play()
end

function effects.Line(startCFrame, length, width)
	local look = (startCFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local origin = Vector3.new(startCFrame.Position.X, 1.2, startCFrame.Position.Z)
	-- ไฟพุ่งไล่จากตัว Boss ไปปลายเส้น
	local count = math.ceil(length / 5)
	for index = 1, count do
		task.delay((index - 1) * 0.02, function()
			local point = origin + look * ((index - 0.5) * length / count)
			local holder = newHolder(CFrame.lookAt(point, point + look), Vector3.new(width, 1, length / count), 1.4)
			burst(holder, 16, 3, width * 0.8, 12)
			if index % 3 == 1 then
				flashLight(holder, 18)
			end
		end)
	end
end

function effects.Puff(position)
	burst(newHolder(CFrame.new(position), Vector3.one, 1.4), 0, 8, 1.6, 6)
end

-- ชนวนของ Imp: กระพริบถี่ขึ้นเรื่อย ๆ จนระเบิด
local function onFuse(model)
	local fuseUntil = model:GetAttribute("FuseUntil")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not fuseUntil or not root then
		return
	end
	local duration = math.max(0.1, fuseUntil - workspace:GetServerTimeNow())
	local cancel = AttackTelegraph.Show(root.CFrame, model:GetAttribute("FuseRadius") or 10, 360, duration)
	local flash = Instance.new("Highlight")
	flash.FillColor = Color3.fromRGB(255, 235, 150)
	flash.OutlineColor = Color3.fromRGB(255, 90, 20)
	flash.FillTransparency = 1
	flash.DepthMode = Enum.HighlightDepthMode.Occluded
	flash.Parent = model
	local started = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - started
		-- model ถูกลบ = ระเบิดแล้ว (ปล่อยวงให้วาบจบเอง); attribute หายแต่ตัวยังอยู่ = ถูกฆ่าทัน
		if not model.Parent or not model:GetAttribute("FuseUntil") or elapsed > duration + 0.5 then
			conn:Disconnect()
			flash:Destroy()
			if model.Parent and cancel then
				cancel()
			end
			return
		end
		local t = elapsed / duration
		local phase = (3 * t + 4 * t * t) * math.pi * 2 -- 3 -> 11 ครั้ง/วินาที
		flash.FillTransparency = 0.55 - 0.45 * math.sin(phase)
	end)
end

local function enrage(model)
	if model:FindFirstChild("RageGlow") then
		return
	end
	local glow = Instance.new("Highlight")
	glow.Name = "RageGlow"
	glow.FillColor = Color3.fromRGB(255, 45, 10)
	glow.OutlineColor = Color3.fromRGB(255, 130, 40)
	glow.FillTransparency = 1
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = model
	TweenService:Create(glow, TweenInfo.new(1.2), { FillTransparency = 0.6 }):Play()
	local torso = model:FindFirstChild("UpperTorso")
	if torso then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 70, 20)
		light.Range = 28
		light.Brightness = 3
		light.Shadows = false
		light.Parent = torso
	end
	for _, name in { "UpperTorso", "LeftLowerArm", "RightLowerArm" } do
		local part = model:FindFirstChild(name)
		if part then
			newEmitter({
				Texture = FIRE, Color = FIRE_COLOR, LightEmission = 0.8, LightInfluence = 0, Rate = 14,
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 0.4) }),
				Lifetime = NumberRange.new(0.5, 0.9), Speed = NumberRange.new(2, 5), Acceleration = Vector3.new(0, 10, 0),
			}).Parent = part
		end
	end
end

local function watch(model)
	if model.Name == "EmberImp" then
		model:GetAttributeChangedSignal("FuseUntil"):Connect(function()
			onFuse(model)
		end)
	elseif model.Name == "MagmaGolem" then
		model:GetAttributeChangedSignal("Enraged"):Connect(function()
			enrage(model)
		end)
		if model:GetAttribute("Enraged") then
			enrage(model)
		end
	end
end

folder.ChildAdded:Connect(watch)
for _, model in folder:GetChildren() do
	watch(model)
end

-- server สร้าง remote ตอน MonsterService.Init: รอแบบไม่บล็อกสคริปต์หลัก
task.spawn(function()
	ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("FireEffect").OnClientEvent:Connect(function(kind, ...)
		local effect = effects[kind]
		if effect then
			effect(...)
		end
	end)
end)

return EmberFx
