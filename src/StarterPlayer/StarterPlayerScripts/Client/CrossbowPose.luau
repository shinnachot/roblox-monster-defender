-- CrossbowPose: ท่าถือหน้าไม้ประทับบ่าด้วยสองมือ ตลอดเวลาที่ถือ (จัดด้วยโค้ด ไม่ใช้คลิป animation)
--   มือขวาจับด้ามใกล้ไก ตัวหน้าไม้ชี้ตามทิศเล็ง ส่วนพานท้ายพาดเข้าหาไหล่
--   มือซ้ายเอื้อมไปประคองใต้ตัวหน้าไม้ด้านหน้า
-- ทิศเล็ง: ผู้เล่นเอง = ทิศกล้อง, ผู้เล่นอื่น = ทิศที่ตัวหัน (ระนาบ)
-- ทับเฉพาะแขนสองข้าง ขายังเดินตาม animation ปกติ; หยุดเมื่อล้ม
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CrossbowPose = {}

local camera = workspace.CurrentCamera
local localPlayer = Players.LocalPlayer

local JOINTS = {
	RightShoulder = "RightUpperArm",
	RightElbow = "RightLowerArm",
	RightWrist = "RightHand",
	LeftShoulder = "LeftUpperArm",
	LeftElbow = "LeftLowerArm",
	LeftWrist = "LeftHand",
	Waist = "UpperTorso",
}

local rigs = {} -- [character] = { Joints, LowerTorso, Root }

local function getRig(char)
	local rig = rigs[char]
	if rig then
		return rig
	end
	local lowerTorso = char:FindFirstChild("LowerTorso")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not lowerTorso or not root then
		return nil
	end
	local joints = {}
	for jointName, partName in JOINTS do
		local part = char:FindFirstChild(partName)
		local joint = part and part:FindFirstChild(jointName)
		if not joint then
			return nil
		end
		joints[jointName] = joint
	end
	rig = { Joints = joints, LowerTorso = lowerTorso, Root = root }
	rigs[char] = rig
	char.Destroying:Once(function()
		rigs[char] = nil
	end)
	return rig
end

-- การหมุนของชิ้นส่วนแขนที่ทำให้แกน -Y (ปลายแขน) ชี้ตาม direction และแกน -Z ชี้ใกล้ front ที่สุด
local function limbRotation(direction, front)
	local yAxis = -direction
	local zAxis = -front
	zAxis -= zAxis:Dot(yAxis) * yAxis
	if zAxis.Magnitude < 1e-3 then
		zAxis = Vector3.xAxis - Vector3.xAxis:Dot(yAxis) * yAxis
	end
	zAxis = zAxis.Unit
	return CFrame.fromMatrix(Vector3.zero, yAxis:Cross(zAxis), yAxis, zAxis)
end

local function applyJoint(joint, parentRotation, desiredRotation)
	joint.Transform = joint.C0.Rotation:Inverse() * parentRotation:Inverse() * desiredRotation * joint.C1.Rotation
end

-- ความยาวกระดูกแขน: จากข้อต่อหนึ่งถึงข้อต่อถัดไป (ในพื้นที่ของชิ้นส่วนนั้น)
local function boneLength(fromJoint, toJoint)
	return (toJoint.C0.Position - fromJoint.C1.Position).Magnitude
end

-- แขนสองท่อนเอื้อมจาก shoulder ไปถึง target: ศอกงอออกไปทาง bend
local function solveArm(shoulder, target, upperLength, lowerLength, bend)
	local toTarget = target - shoulder
	local distance = math.clamp(toTarget.Magnitude, 0.05, upperLength + lowerLength - 0.01)
	local dir = toTarget.Unit
	-- กฎโคไซน์: มุมระหว่างแขนท่อนบนกับเส้นไหล่-เป้า
	local cosA = (upperLength ^ 2 + distance ^ 2 - lowerLength ^ 2) / (2 * upperLength * distance)
	local angle = math.acos(math.clamp(cosA, -1, 1))
	local side = bend - bend:Dot(dir) * dir
	side = side.Magnitude > 1e-3 and side.Unit or Vector3.yAxis
	local upperDir = dir * math.cos(angle) + side * math.sin(angle)
	local elbow = shoulder + upperDir * upperLength
	return upperDir, (shoulder + dir * distance - elbow).Unit
end

local function poseRig(rig, aim)
	local j = rig.Joints
	local look = Vector3.new(aim.X, 0, aim.Z)
	if look.Magnitude < 0.01 then
		return
	end
	look = look.Unit
	local up = Vector3.yAxis
	local right = look:Cross(up)

	-- ลำตัวบนตามผลของ animation เฟรมนี้ (ไม่บิดเอวเพิ่ม)
	local waist = j.Waist
	local torsoCF = rig.LowerTorso.CFrame * waist.C0 * waist.Transform * waist.C1:Inverse()
	local torsoRot = torsoCF.Rotation

	-- มือขวา: หน้าไหล่ขวาระดับไหล่ (พานท้ายพาดบ่า) หน้าไม้ชี้ตามทิศเล็ง
	local rShoulder = torsoCF * j.RightShoulder.C0.Position
	local rUpper = boneLength(j.RightShoulder, j.RightElbow)
	local rLower = boneLength(j.RightElbow, j.RightWrist)
	local handTarget = rShoulder + look * 1.0 - right * 0.45 + up * 0.05 + aim * 0.2
	local rUpperDir, rLowerDir = solveArm(rShoulder, handTarget, rUpper, rLower, -up + right * 0.6)
	local rUpperRot = limbRotation(rUpperDir, look)
	local rLowerRot = limbRotation(rLowerDir, look)
	applyJoint(j.RightShoulder, torsoRot, rUpperRot)
	applyJoint(j.RightElbow, rUpperRot, rLowerRot)

	-- มือหมุนให้ Grip ของหน้าไม้: แกน +Y = ทิศเล็ง, แกน +Z = ขึ้น (ตามโมเดลใน Assets.Weapons.Crossbow)
	local gripWeld = rig.Weld
	local gripUp = up - up:Dot(aim) * aim
	gripUp = gripUp.Magnitude > 1e-3 and gripUp.Unit or look
	local gripRot = CFrame.fromMatrix(Vector3.zero, aim:Cross(gripUp), aim, gripUp)
	local handRot = gripWeld and gripRot * gripWeld.C0.Rotation:Inverse() or rLowerRot
	applyJoint(j.RightWrist, rLowerRot, handRot)

	-- มือซ้าย: ประคองใต้หน้าไม้ ห่างจากมือขวาไปข้างหน้าตามทิศเล็ง
	local lShoulder = torsoCF * j.LeftShoulder.C0.Position
	local lUpper = boneLength(j.LeftShoulder, j.LeftElbow)
	local lLower = boneLength(j.LeftElbow, j.LeftWrist)
	local rightHand = rShoulder + rUpperDir * rUpper + rLowerDir * rLower
	local support = rightHand + aim * 1.25 - gripUp * 0.35
	local lUpperDir, lLowerDir = solveArm(lShoulder, support, lUpper, lLower, -up - right * 0.6)
	local lUpperRot = limbRotation(lUpperDir, look)
	local lLowerRot = limbRotation(lLowerDir, look)
	applyJoint(j.LeftShoulder, torsoRot, lUpperRot)
	applyJoint(j.LeftElbow, lUpperRot, lLowerRot)
	applyJoint(j.LeftWrist, lLowerRot, limbRotation(lLowerDir, -gripUp))
end

local function holdingCrossbow(player)
	local char = player.Character
	if not char or player:GetAttribute("Equipped") ~= "Crossbow" or player:GetAttribute("Downed") then
		return nil
	end
	local weapon = char:FindFirstChild("HeldWeapon")
	local weld = weapon and weapon.PrimaryPart and weapon.PrimaryPart:FindFirstChild("GripWeld")
	if not weld then
		return nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	return char, weld
end

-- Stepped ทำงานหลัง animation ของเฟรมนั้น จึงเขียนทับ Transform ได้
RunService.Stepped:Connect(function()
	for _, player in Players:GetPlayers() do
		local char, weld = holdingCrossbow(player)
		local rig = char and getRig(char)
		if rig then
			rig.Weld = weld
			local aim
			if player == localPlayer then
				aim = camera.CFrame.LookVector
			else
				aim = rig.Root.CFrame.LookVector
			end
			poseRig(rig, aim.Unit)
		end
	end
end)

return CrossbowPose
