-- MonsterPose: ท่าเล็งของ monster ยิงไกล (Skeleton Archer ง้างธนู, Goblin Musketeer ประทับปืน)
--   และท่าหอนของ Boss (Werewolf Alpha: เงยหน้า กางแขน) จาก attribute HowlUntil (เวลา server ที่หอนจบ)
--   และท่าฮีลของ Bog Shaman (ชูไม้เท้าขึ้นฟ้า) จาก attribute HealAt (เวลา server ที่เริ่มฮีล) นาน CAST_TIME
--   และท่าถือโล่ของ Frost Shieldbearer (แขนซ้ายยื่นไปจับโล่หน้าลำตัว) ตลอดที่มี attribute ShieldArc
--   และท่าทุบพื้นของ Magma Golem (ชูสองแขนแล้วฟาดลง) จาก attribute AttackAt + AttackAnim.Pose = "Slam" ใน GameConfig
-- server ตั้ง attribute AimAt (Vector3) + AimKind ("Bow"/"Rifle") บนโมเดลระหว่างเล็ง
-- client แต่ละเครื่องตั้งมุมข้อต่อแขน/คอเองทุกเฟรม (หลัง animation) — ผู้เล่นจึงเห็นว่ากำลังถูกเล็งและหลบทัน
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local MonsterPose = {}

local folder = workspace:WaitForChild("Monsters")
local rigs = setmetatable({}, { __mode = "k" }) -- [Model] = { joints..., Weight }
local CAST_TIME = 0.6

local JOINTS = {
	LeftShoulder = "LeftUpperArm",
	LeftElbow = "LeftLowerArm",
	LeftWrist = "LeftHand",
	RightShoulder = "RightUpperArm",
	RightElbow = "RightLowerArm",
	RightWrist = "RightHand",
	Neck = "Head",
}

local function getRig(model)
	local rig = rigs[model]
	if rig then
		return rig
	end
	local upperTorso = model:FindFirstChild("UpperTorso")
	local head = model:FindFirstChild("Head")
	local rightHand = model:FindFirstChild("RightHand")
	if not upperTorso or not head or not rightHand then
		return nil
	end
	rig = { UpperTorso = upperTorso, Head = head, RightHand = rightHand, Joints = {}, Weight = 0 }
	for jointName, partName in JOINTS do
		local part = model:FindFirstChild(partName)
		rig.Joints[jointName] = part and part:FindFirstChild(jointName)
	end
	rigs[model] = rig
	return rig
end

-- การหมุนของชิ้นส่วนแขน: ปลายแขน (-Y) ชี้ไปทาง direction, ด้านหน้า (-Z) ชี้ใกล้ front ที่สุด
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

local function pose(rig, jointName, parentRotation, desiredRotation)
	local joint = rig.Joints[jointName]
	if joint then
		local target = joint.C0.Rotation:Inverse() * parentRotation:Inverse() * desiredRotation * joint.C1.Rotation
		joint.Transform = joint.Transform:Lerp(target, rig.Weight)
	end
end

local function aimPose(rig, aimAt, kind)
	local offset = aimAt - rig.Head.Position
	if offset.Magnitude < 0.5 then
		return
	end
	local aim = offset.Unit
	local right = aim:Cross(Vector3.yAxis)
	if right.Magnitude < 0.01 then
		return
	end
	right = right.Unit
	local up = right:Cross(aim)
	local torso = rig.UpperTorso.CFrame.Rotation

	if kind == "Rifle" then
		-- มือขวาจับปืนหน้าอกขวา ลำกล้องชี้เป้า (ปืนเชื่อมกับมือขวา: ลำกล้อง = ด้านหน้าของมือ)
		local upperArm = limbRotation((right * 0.25 - up * 0.8 - aim * 0.3).Unit, aim)
		local foreArm = limbRotation((aim * 0.6 + up * 0.7 - right * 0.25).Unit, aim)
		local hand = CFrame.fromMatrix(Vector3.zero, up:Cross(-aim), up, -aim)
		pose(rig, "RightShoulder", torso, upperArm)
		pose(rig, "RightElbow", upperArm, foreArm)
		pose(rig, "RightWrist", foreArm, hand)

		-- มือซ้ายประคองใต้ลำกล้อง
		local leftShoulder = rig.Joints.LeftShoulder
		if leftShoulder then
			local shoulder = rig.UpperTorso.CFrame:PointToWorldSpace(leftShoulder.C0.Position)
			local support = rig.RightHand.Position + aim * 1.6 - up * 0.2
			local supportArm = limbRotation((support - shoulder).Unit, up)
			pose(rig, "LeftShoulder", torso, supportArm)
			pose(rig, "LeftElbow", supportArm, supportArm)
			pose(rig, "LeftWrist", supportArm, supportArm)
		end
	else
		-- ธนู: แขนซ้ายเหยียดถือคันธนูชี้เป้า แขนขวางอศอกดึงสาย
		local bowArm = limbRotation(aim, up)
		pose(rig, "LeftShoulder", torso, bowArm)
		pose(rig, "LeftElbow", bowArm, bowArm)
		pose(rig, "LeftWrist", bowArm, bowArm)
		local upperArm = limbRotation((-aim * 0.25 + right * 0.7 + up * 0.35).Unit, up)
		local foreArm = limbRotation((aim * 0.95 - right * 0.55 + up * 0.2).Unit, up)
		pose(rig, "RightShoulder", torso, upperArm)
		pose(rig, "RightElbow", upperArm, foreArm)
		pose(rig, "RightWrist", foreArm, foreArm)
	end
	pose(rig, "Neck", torso, CFrame.lookAt(Vector3.zero, aim))
end

-- หอน: เงยหน้าขึ้นฟ้า แขนกางลงข้างลำตัว
local function howlPose(rig)
	local torso = rig.UpperTorso.CFrame.Rotation
	local look, right, up = torso.LookVector, torso.RightVector, Vector3.yAxis
	pose(rig, "Neck", torso, CFrame.lookAt(Vector3.zero, (look * 0.35 + up).Unit))
	for _, side in { { "Right", 1 }, { "Left", -1 } } do
		local arm = limbRotation((right * side[2] * 0.8 - up * 0.35 + look * 0.3).Unit, look)
		pose(rig, side[1] .. "Shoulder", torso, arm)
		pose(rig, side[1] .. "Elbow", arm, arm)
	end
end

-- ฮีล: ยกมือขวาขึ้นหน้าหัว ไม้เท้าตั้งตรงชูขึ้นฟ้า เงยหน้าเล็กน้อย
-- (ไม้เท้าวางตามแกน +Y ของมือ: หักข้อมือให้ +Y ของมือชี้ขึ้น ไม่งั้นแขนชูแล้วไม้เท้าจะทิ่มลง)
local function castPose(rig)
	local torso = rig.UpperTorso.CFrame.Rotation
	local look, right, up = torso.LookVector, torso.RightVector, Vector3.yAxis
	local upperArm = limbRotation((look * 0.55 + up * 0.75 + right * 0.3).Unit, look)
	local foreArm = limbRotation((up * 0.9 + look * 0.4).Unit, look)
	local hand = limbRotation(-(up + look * 0.15).Unit, look)
	pose(rig, "RightShoulder", torso, upperArm)
	pose(rig, "RightElbow", upperArm, foreArm)
	pose(rig, "RightWrist", foreArm, hand)
	pose(rig, "Neck", torso, CFrame.lookAt(Vector3.zero, (look + up * 0.45).Unit))
end

-- ทุบพื้น: elapsed = วินาทีตั้งแต่เริ่มท่า; ชูสองแขนช้า ๆ ช่วง Windup แล้วฟาดลงหน้าช่วง Strike ค้างถึงจบ Recover
local function slamPose(rig, seg, elapsed)
	local torso = rig.UpperTorso.CFrame.Rotation
	local look, right, up = torso.LookVector, torso.RightVector, torso.UpVector
	local lift = math.clamp(elapsed / (seg.Windup * 0.7), 0, 1)
	local strike = math.clamp((elapsed - seg.Windup) / seg.Strike, 0, 1)
	-- มุมแขนในระนาบหน้า-บน: -80 (ห้อยลง) -> 115 (ชูเหนือหัว) -> -35 (ทุบลงหน้า)
	local raised = -80 + 195 * (1 - (1 - lift) ^ 2)
	local angle = math.rad(raised + (-35 - raised) * strike * strike)
	local direction = look * math.cos(angle) + up * math.sin(angle)
	local front = up * math.cos(angle) - look * math.sin(angle)
	for _, side in { { "Right", 1 }, { "Left", -1 } } do
		local arm = limbRotation((direction + right * side[2] * 0.2).Unit, front)
		pose(rig, side[1] .. "Shoulder", torso, arm)
		pose(rig, side[1] .. "Elbow", arm, arm)
	end
end

local function slamSegment(model)
	local cfg = Config.Monsters[model.Name]
	local seg = cfg and cfg.AttackAnim
	return seg and seg.Pose == "Slam" and seg or nil
end

-- ถือโล่: ต้นแขนซ้ายเฉียงลงหน้า ท่อนแขนยื่นไปหลังโล่ (โล่เชื่อมกับลำตัวในโมเดล)
local function shieldPose(rig)
	local torso = rig.UpperTorso.CFrame.Rotation
	local look, right, up = torso.LookVector, torso.RightVector, torso.UpVector
	local upperArm = limbRotation((look * 0.55 - up * 0.8 + right * 0.05).Unit, look)
	local foreArm = limbRotation((look * 0.9 + right * 0.35 + up * 0.15).Unit, up)
	pose(rig, "LeftShoulder", torso, upperArm)
	pose(rig, "LeftElbow", upperArm, foreArm)
	pose(rig, "LeftWrist", foreArm, foreArm)
end

RunService.Stepped:Connect(function(_, dt)
	local serverNow = workspace:GetServerTimeNow()
	for _, model in folder:GetChildren() do
		if model:GetAttribute("ShieldArc") then
			local rig = getRig(model)
			if rig then
				rig.Weight = 1
				shieldPose(rig)
			end
			continue
		end
		local aimAt = model:GetAttribute("AimAt")
		local howlUntil = model:GetAttribute("HowlUntil")
		local howling = howlUntil ~= nil and howlUntil > serverNow
		local healAt = model:GetAttribute("HealAt")
		local casting = healAt ~= nil and serverNow - healAt < CAST_TIME
		local attackAt = model:GetAttribute("AttackAt")
		local slam = attackAt and slamSegment(model)
		local slamming = slam and serverNow - attackAt < slam.Windup + slam.Strike + slam.Recover * 0.6
		local active = aimAt ~= nil or howling or casting or slamming
		local rig = (active or rigs[model]) and getRig(model)
		if rig then
			rig.Weight += ((active and 1 or 0) - rig.Weight) * math.min(1, dt * 12)
			if aimAt then
				rig.LastAim = aimAt
				rig.Mode = "Aim"
			elseif howling then
				rig.Mode = "Howl"
			elseif casting then
				rig.Mode = "Cast"
			elseif slamming then
				rig.Mode = "Slam"
			end
			if rig.Weight > 0.02 then
				if rig.Mode == "Howl" then
					howlPose(rig)
				elseif rig.Mode == "Cast" then
					castPose(rig)
				elseif rig.Mode == "Slam" then
					if slam then
						slamPose(rig, slam, serverNow - attackAt)
					end
				elseif rig.LastAim then
					aimPose(rig, rig.LastAim, model:GetAttribute("AimKind"))
				end
			end
		end
	end
end)

return MonsterPose
