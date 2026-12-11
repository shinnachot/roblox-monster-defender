-- SpecialFx: ภาพของท่ารองอาวุธ (ทำฝั่ง client เท่านั้น)
--   SetChargeGlow: หัวอาวุธเรืองแสงสีทองตามแรงชาร์จ (กะพริบเมื่อชาร์จเต็ม)
--   PlayDash: ตอนพุ่งแทง — ออร่าสีทองรอบตัว, แสงตามหัวหอกหนาขึ้น, เงาสีทองตามหลังตลอดทาง
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local SpecialFx = {}

local GOLD = Color3.fromRGB(255, 200, 60)
local GOLD_LIGHT = Color3.fromRGB(255, 236, 160)
local AFTERIMAGE_EVERY = 0.04 -- วินาทีระหว่างเงาแต่ละชุด
local AFTERIMAGE_FADE = 0.35

local glows = setmetatable({}, { __mode = "k" }) -- [weaponModel] = { Light, Sparkles }

local function tipAttachment(model)
	local grip = model and model.PrimaryPart
	return grip and (grip:FindFirstChild("TrailTip") or grip:FindFirstChild("TrailBase"))
end

-- alpha 0..1 = แรงชาร์จ, nil = ปิดแสง; full = ชาร์จเต็มแล้ว (กะพริบ)
function SpecialFx.SetChargeGlow(model, alpha, full)
	local glow = model and glows[model]
	if alpha == nil then
		if glow then
			glow.Light:Destroy()
			glow.Sparkles:Destroy()
			glows[model] = nil
		end
		return
	end
	if not glow then
		local tip = tipAttachment(model)
		if not tip then
			return
		end
		local light = Instance.new("PointLight")
		light.Color = GOLD
		light.Shadows = false
		light.Parent = tip
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Color = ColorSequence.new(GOLD_LIGHT, GOLD)
		sparkles.LightEmission = 1
		sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
		sparkles.Transparency = NumberSequence.new(0.1, 1)
		sparkles.Lifetime = NumberRange.new(0.25, 0.45)
		sparkles.Speed = NumberRange.new(1, 3)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.Parent = tip
		glow = { Light = light, Sparkles = sparkles }
		glows[model] = glow
	end
	local pulse = full and (0.75 + 0.25 * math.sin(os.clock() * 14)) or 1
	glow.Light.Brightness = (1 + alpha * 5) * pulse
	glow.Light.Range = 3 + alpha * 7
	glow.Sparkles.Rate = full and 60 or alpha * 30
end

-- เงาสีทองของตัวละคร ณ ตำแหน่งปัจจุบัน แล้วค่อยๆ จางหาย
local function spawnAfterimage(char)
	local folder = Instance.new("Folder")
	folder.Name = "DashAfterimage"
	for _, part in char:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and part.Transparency < 1 then
			local ok, ghost = pcall(part.Clone, part)
			if ok and ghost then
				ghost:ClearAllChildren()
				ghost.Anchored = true
				ghost.CanCollide = false
				ghost.CanQuery = false
				ghost.CanTouch = false
				ghost.CastShadow = false
				ghost.Material = Enum.Material.Neon
				ghost.Color = GOLD
				ghost.Transparency = 0.55
				if ghost:IsA("MeshPart") then
					ghost.TextureID = ""
				end
				ghost.CFrame = part.CFrame
				ghost.Parent = folder
				TweenService:Create(ghost, TweenInfo.new(AFTERIMAGE_FADE), { Transparency = 1 }):Play()
			end
		end
	end
	folder.Parent = workspace
	Debris:AddItem(folder, AFTERIMAGE_FADE + 0.05)
end

-- เล่นภาพตอนพุ่ง duration วินาที บนตัวละคร char ที่ถืออาวุธ weaponModel
function SpecialFx.PlayDash(char, weaponModel, duration)
	if not char or not char.Parent then
		return
	end
	-- ออร่าสีทองรอบตัว
	local aura = Instance.new("Highlight")
	aura.FillColor = GOLD
	aura.OutlineColor = GOLD_LIGHT
	aura.FillTransparency = 0.55
	aura.OutlineTransparency = 0
	aura.DepthMode = Enum.HighlightDepthMode.Occluded
	aura.Parent = char
	local root = char:FindFirstChild("HumanoidRootPart")
	local light
	if root then
		light = Instance.new("PointLight")
		light.Color = GOLD
		light.Brightness = 4
		light.Range = 14
		light.Parent = root
	end
	task.delay(duration, function()
		local fade = TweenInfo.new(0.3)
		TweenService:Create(aura, fade, { FillTransparency = 1, OutlineTransparency = 1 }):Play()
		if light then
			TweenService:Create(light, fade, { Brightness = 0 }):Play()
		end
		Debris:AddItem(aura, 0.35)
		if light then
			Debris:AddItem(light, 0.35)
		end
	end)

	-- แสงตามหัวหอก: ขยายริบบิ้นให้หนาขึ้น (เลื่อนจุดโคนลง) และหางยาวขึ้นช่วงพุ่ง
	local grip = weaponModel and weaponModel.PrimaryPart
	local base = grip and grip:FindFirstChild("TrailBase")
	if base then
		local basePosition = base.Position
		base.Position = basePosition - Vector3.new(0, 1.6, 0)
		local trails = {}
		for _, d in weaponModel:GetDescendants() do
			if d:IsA("Trail") then
				table.insert(trails, { Trail = d, Lifetime = d.Lifetime })
				d.Lifetime *= 2.2
				d.Enabled = true
			end
		end
		task.delay(duration + 0.05, function()
			base.Position = basePosition
			for _, t in trails do
				t.Trail.Enabled = false
				t.Trail.Lifetime = t.Lifetime
			end
		end)
	end

	-- เงาสีทองตามหลังตลอดทางที่พุ่ง
	task.spawn(function()
		local t = 0
		while t < duration and char.Parent do
			spawnAfterimage(char)
			t += task.wait(AFTERIMAGE_EVERY)
		end
	end)
end

return SpecialFx
