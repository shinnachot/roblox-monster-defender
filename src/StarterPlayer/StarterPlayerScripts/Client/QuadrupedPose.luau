-- QuadrupedPose: ท่าของ monster สี่ขา (Dire Wolf) จัดด้วยโค้ดทุกเฟรม (ทำงานเอง)
--   โมเดล rig เอง (attribute Quadruped): ข้อต่อ Motor6D ทุกข้อหมุนรอบแกน X ของข้อ = ก้ม/เงย (บวก = ปลายแกว่งไปข้างหน้า)
--     ลำตัว: RootJoint, WaistJoint, HipsJoint, ChestJoint; คอ/หัว: Neck1-3Joint, HeadJoint, JawJoint
--     ขาหน้า (L/R): Shoulder, Upperarm, Forearm (ข้อศอก), Wrist, PawF + "Joint"
--     ขาหลัง (L/R): Thigh, Calf (เข่า), Foot (ข้อเท้า), PawH + "Joint"; หาง: Tail1-6Joint
--   วิ่ง: ควบแบบหมาป่า (ขาหลังคู่ แล้วขาหน้าคู่ ห่างกันครึ่งรอบ) ตามความเร็วจริงของตัว
--     แต่ละขา: ช่วงเหยียบพื้นกวาดไปข้างหลัง, ช่วงยกพับเข่า/ข้อศอกแล้วเหวี่ยงมาข้างหน้า; หลังงอ-ยืด หัวโยกสวน หางลู่
--   งับ: server ตั้ง attribute AttackAt = เวลา server ที่เริ่มท่า; เวลาของท่าอ่านจาก Config.Monsters[ชื่อ].AttackAnim
--     (Windup = ย่อตัว อ้าปาก, Strike = พุ่งไปข้างหน้ากดหัวงับ หุบปาก, Recover = กลับท่าเดิม)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local QuadrupedPose = {}

local folder = workspace:WaitForChild("Monsters")
local rigs = setmetatable({}, { __mode = "k" }) -- [Model] = rig
local retryAt = setmetatable({}, { __mode = "k" }) -- [Model] = เวลาที่จะลองหาข้อต่อใหม่ (ยัง replicate มาไม่ครบ)

local STRIDE = 11 -- ระยะทาง (studs) ต่อการควบครบหนึ่งรอบ
local FULL_SPEED = 14 -- ความเร็วที่ท่าวิ่งเต็มที่
local DUTY = 0.45 -- สัดส่วนของรอบที่เท้าแตะพื้น
local OFFSET = { BL = 0, BR = 0.1, FL = 0.5, FR = 0.6 } -- จังหวะของแต่ละขาในรอบ (ควบ)
local rad = math.rad
local TAU = math.pi * 2

local JOINTS = {
	"RootJoint", "WaistJoint", "HipsJoint", "ChestJoint", "Neck1Joint", "Neck2Joint", "Neck3Joint", "HeadJoint", "JawJoint",
	"ShoulderLJoint", "UpperarmLJoint", "ForearmLJoint", "WristLJoint", "PawFLJoint",
	"ShoulderRJoint", "UpperarmRJoint", "ForearmRJoint", "WristRJoint", "PawFRJoint",
	"ThighLJoint", "CalfLJoint", "FootLJoint", "PawHLJoint",
	"ThighRJoint", "CalfRJoint", "FootRJoint", "PawHRJoint",
	"Tail1Joint", "Tail2Joint", "Tail3Joint", "Tail4Joint", "Tail5Joint", "Tail6Joint",
}

local function getRig(model)
	local rig = rigs[model]
	if rig then
		return rig
	end
	if retryAt[model] and os.clock() < retryAt[model] then
		return nil
	end
	-- ชิ้นส่วนอาจ replicate มาไม่ครบตอนเห็นโมเดลครั้งแรก -> ไม่ครบก็ลองใหม่ทีหลัง (ห้ามจำว่า "ไม่ใช่ rig")
	local j = {}
	for _, name in JOINTS do
		local m = model:FindFirstChild(name, true)
		if not m then
			retryAt[model] = os.clock() + 0.25
			return nil
		end
		j[name] = m
	end
	if not model.PrimaryPart then
		retryAt[model] = os.clock() + 0.25
		return nil
	end
	rig = {
		Root = model.PrimaryPart,
		J = j,
		Phase = math.random(),
		Wag = math.random() * TAU,
		Breath = math.random() * TAU,
		Amp = 0,
	}
	rigs[model] = rig
	return rig
end

-- คืน (ย่อตัว 0..1, พุ่ง 0..1) ของท่างับ ณ ตอนนี้
local function biteWeights(model, seg)
	local at = model:GetAttribute("AttackAt")
	if not at or not seg or not seg.Windup then
		return 0, 0
	end
	local t = workspace:GetServerTimeNow() - at
	local windup, strike, recover = seg.Windup, seg.Strike, seg.Recover
	if t < 0 or t > windup + strike + recover then
		return 0, 0
	end
	if t < windup then
		return t / windup, 0
	end
	if t < windup + strike then
		local k = (t - windup) / strike
		return 1 - k, k
	end
	return 0, 1 - (t - windup - strike) / recover
end

local function smooth(x)
	return x * x * (3 - 2 * x)
end

-- มุมของขาหนึ่งข้างที่จังหวะ p (0..1): (เหวี่ยง -1..1 บวก = ไปข้างหน้า, ยก 0..1)
local function legCycle(p)
	if p < DUTY then
		return 1 - 2 * (p / DUTY), 0 -- เท้าแตะพื้น: กวาดจากหน้าไปหลัง
	end
	local s = (p - DUTY) / (1 - DUTY)
	return -1 + 2 * smooth(s), math.sin(math.pi * s) -- ยกขาพับแล้วเหวี่ยงกลับมาข้างหน้า
end

local function rot(x, y, z)
	return CFrame.Angles(x or 0, y or 0, z or 0)
end

RunService.Stepped:Connect(function(_, dt)
	for _, model in folder:GetChildren() do
		if model:GetAttribute("Quadruped") then
			local rig = getRig(model)
			if rig then
				local J = rig.J
				local vel = rig.Root.AssemblyLinearVelocity
				local speed = rig.Root.Anchored and 0 or Vector3.new(vel.X, 0, vel.Z).Magnitude
				local a = rig.Amp + (math.clamp(speed / FULL_SPEED, 0, 1) - rig.Amp) * math.min(1, dt * 6)
				rig.Amp = a
				rig.Phase = (rig.Phase + dt * math.max(speed, 0) / STRIDE) % 1
				rig.Wag += dt * (3 + 6 * a)
				rig.Breath += dt * 2.2
				local ph = rig.Phase

				local cfg = Config.Monsters[model.Name]
				local crouch, lunge = biteWeights(model, cfg and cfg.AttackAnim)

				-- ขาหน้า: ไหล่แกว่ง ข้อศอกพับไปข้างหลังตอนยก ข้อมือพับ
				for _, s in { "L", "R" } do
					local swing, lift = legCycle((ph + OFFSET["F" .. s]) % 1)
					swing *= a
					lift *= a
					J["Shoulder" .. s .. "Joint"].Transform = rot(rad(12) * swing - rad(10) * crouch + rad(14) * lunge)
					J["Upperarm" .. s .. "Joint"].Transform = rot(rad(30) * swing + rad(10) * lift)
					J["Forearm" .. s .. "Joint"].Transform = rot(-rad(70) * lift + rad(6) * swing + rad(20) * crouch)
					J["Wrist" .. s .. "Joint"].Transform = rot(-rad(55) * lift - rad(10) * crouch)
					J["PawF" .. s .. "Joint"].Transform = rot(rad(25) * lift - rad(12) * math.max(0, -swing))
				end
				-- ขาหลัง: สะโพกแกว่ง เข่าพับ ข้อเท้าพับตอนยก (ย่อตัวตอนเตรียมงับ)
				for _, s in { "L", "R" } do
					local swing, lift = legCycle((ph + OFFSET["B" .. s]) % 1)
					swing *= a
					lift *= a
					J["Thigh" .. s .. "Joint"].Transform = rot(rad(32) * swing + rad(15) * lift + rad(18) * crouch)
					J["Calf" .. s .. "Joint"].Transform = rot(-rad(40) * lift - rad(8) * swing - rad(30) * crouch)
					J["Foot" .. s .. "Joint"].Transform = rot(rad(45) * lift + rad(18) * crouch)
					J["PawH" .. s .. "Joint"].Transform = rot(-rad(30) * lift)
				end

				-- ลำตัว: กระเด้งสองครั้งต่อรอบ หลังงอ (ตอนขาหลังพุ่ง) แล้วยืด (ตอนขาหน้ายื่น)
				local flex = math.sin(ph * TAU) * a
				local bob = (math.cos(ph * TAU * 2) * 0.5 + 0.5) * 0.45 * a
				local pitch = math.sin(ph * TAU + 0.6) * rad(5) * a
				local breath = math.sin(rig.Breath) * (1 - a)
				rig.J.RootJoint.Transform = CFrame.new(0, bob - crouch * 0.55 + breath * 0.04, -lunge * 1.6)
					* rot(pitch - rad(7) * crouch + rad(4) * lunge)
				J.WaistJoint.Transform = rot(rad(3.5) * flex)
				J.HipsJoint.Transform = rot(rad(4) * flex - rad(6) * crouch)
				J.ChestJoint.Transform = rot(-rad(2.5) * flex + breath * rad(1.2))

				-- คอ/หัว: วิ่งยื่นคอไปข้างหน้าต่ำลง โยกสวนลำตัว; งับ = ง้างหัวขึ้นแล้วกดลงพุ่งไปข้างหน้า
				local headBob = -pitch * 0.8
				local look = math.sin(rig.Breath * 0.37) * rad(10) * (1 - a)
				J.Neck1Joint.Transform = rot(-rad(10) * a + rad(10) * crouch - rad(12) * lunge, look * 0.5)
				J.Neck2Joint.Transform = rot(-rad(4) * a + headBob + rad(8) * crouch - rad(10) * lunge, look * 0.3)
				J.Neck3Joint.Transform = rot(headBob * 0.5 + rad(6) * crouch - rad(8) * lunge)
				J.HeadJoint.Transform = rot(rad(8) * a + rad(8) * crouch - rad(10) * lunge, look * 0.2)
				local jaw = math.max(crouch, lunge > 0.5 and (1 - lunge) * 2 or lunge)
				J.JawJoint.Transform = rot(-rad(32) * jaw - rad(6) * a * (math.sin(ph * TAU * 2) * 0.5 + 0.5))

				-- หาง: วิ่ง = ลู่ไปข้างหลัง แกว่งตามจังหวะ; ยืน = ห้อยแกว่งช้า ๆ
				local wag = math.sin(rig.Wag)
				for i = 1, 6 do
					local k = i / 6
					local lag = math.sin(rig.Wag - k * 1.2)
					J["Tail" .. i .. "Joint"].Transform = rot(
						-(i == 1 and rad(28) * a or rad(4) * a) + rad(3) * math.sin(ph * TAU - k * 2) * a,
						lag * rad(6 + 4 * k) * (0.5 + 0.5 * (1 - a)) + (i == 1 and wag * rad(4) or 0),
						0
					)
				end
			end
		end
	end
end)

return QuadrupedPose
