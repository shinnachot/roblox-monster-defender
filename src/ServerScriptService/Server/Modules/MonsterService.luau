-- MonsterService: spawn, AI (กติกาเปลี่ยนเป้าหมาย GDD ข้อ 7), ดาเมจ, กระสุน, ของดรอป และการตายของ monster
-- แบบของ monster กำหนดใน GameConfig.Monsters:
--   ประชิด (มี AttackRange), ยิงไกล (มี Ranged), ตัวฮีล (มี Healer), Boss (Boss = true: ฟันกวาด + เรียกลูกน้อง + กระโดดตะครุบถ้ามี Pounce)
--     Boss ที่มี FireLine: เส้นไฟยาวไปทางเป้า, ที่มี Phase2: HP ถึงเกณฑ์แล้วคำราม + คูลดาวน์สั้นลง + เรียกลูกน้อง (ครั้งเดียว)
--   ตัวระเบิด (มี Bomber): วิ่งเข้าหาเป้า หยุดเตือน แล้วระเบิดตัวเอง
--   ตัวถือโล่ (มี Shield): ประชิดที่หันโล่เข้าหาเป้าด้วยความเร็วจำกัด — การโจมตีจากด้านหน้าถูกกัน (ResolveHit)
--   ท่าโจมตีจัดด้วยโค้ด (AttackAnim.Pose): server ตั้ง attribute AttackAt = เวลา server ที่เริ่มท่า ให้ client จัดท่าเอง
--   โมเดลสี่ขา (attribute Quadruped): ไม่มีคลิปอนิเมชัน — ท่าวิ่ง/งับอยู่ใน Client/QuadrupedPose, ตายแล้วล้มตะแคง
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = ReplicatedStorage.Remotes
local Assets = ReplicatedStorage.Assets

local PlayerService = require(script.Parent.PlayerService)
local BaseService = require(script.Parent.BaseService)
local MonsterNav = require(script.Parent.MonsterNav)
local GateService = require(script.Parent.GateService)

local MonsterService = {}

local folder = workspace:WaitForChild("Monsters")
local pickupFolder = workspace:WaitForChild("Pickups")
local active = {} -- [Model] = monster data
local activeCount = 0
local pickups = {} -- [Model] = { Arrows, ExpiresAt }
local rng = Random.new()

-- ทางเข้าเดียวด้านหน้า (-Z): monster ที่ยังอยู่นอกลานป้อม (Z < GATE_Z) ยังตี/ยิงฐานไม่ได้
-- เส้นทางเดิน (อ้อมที่กำบัง, ผ่านประตู, ขึ้นบันไดกำแพง) คำนวณโดย MonsterNav
local GATE_Z = Config.Map.GateZ
local GROUND_ROOT_Y = 3 -- ความสูง root ของตัวที่ยืนบนพื้น
local BOSS_SIGHT_RANGE = 90

local DISABLED_STATES = {
	Enum.HumanoidStateType.Climbing,
	Enum.HumanoidStateType.Swimming,
	Enum.HumanoidStateType.Seated,
	Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.PlatformStanding,
}

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function loadTrack(animator, name, priority, looped)
	local animation = name and Assets.Animations:FindFirstChild(name)
	if not animation then
		return nil
	end
	local track = animator:LoadAnimation(animation)
	track.Priority = priority
	track.Looped = looped
	return track
end

local function playerFromPart(part)
	local node = part
	while node and node ~= workspace do
		local player = Players:GetPlayerFromCharacter(node)
		if player then
			return player
		end
		node = node.Parent
	end
	return nil
end

function MonsterService.GetFromPart(part)
	local node = part
	while node and node.Parent ~= folder do
		node = node.Parent
	end
	return node and active[node] and node or nil
end

function MonsterService.GetActive()
	return active
end

function MonsterService.Count()
	return activeCount
end

---------------------------------------------------------------- spawn

local function attachWeapon(model, weapon)
	local hand = model:FindFirstChild(weapon.Hand .. "Hand")
	local template = Assets.Weapons:FindFirstChild(weapon.Model)
	if not hand or not template then
		return
	end
	local held = template:Clone()
	held.Name = "HeldWeapon"
	if weapon.Scale then
		held:ScaleTo(held:GetScale() * weapon.Scale)
	end
	local attachment = hand:FindFirstChild(weapon.Hand .. "GripAttachment")
	local weld = Instance.new("Weld")
	weld.Part0 = hand
	weld.Part1 = held.PrimaryPart
	weld.C0 = attachment and attachment.CFrame or CFrame.new()
	weld.Parent = held.PrimaryPart
	held.Parent = model
end

-- ตัวถือโล่: หมุนตัวด้วย AlignOrientation ที่จำกัดความเร็ว (แทนการหันตามทิศเดินทันทีของ Humanoid)
local function attachTurner(root, hum, shield)
	hum.AutoRotate = false
	local attachment = Instance.new("Attachment")
	attachment.Name = "TurnAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = root.AssemblyMass * 150 -- จำกัดไว้: ถ้าไม่จำกัด ผู้เล่นที่พุ่งชนจะถูกดีดกระเด็น
	align.MaxAngularVelocity = math.rad(shield.TurnSpeed)
	align.Responsiveness = 100
	align.CFrame = root.CFrame.Rotation
	align.Parent = root
	return align
end

-- options: { Stage = เลข stage, PlayerCount = จำนวนผู้เล่น } (ความแข็งตามด่าน + HP Boss x จำนวนผู้เล่น)
function MonsterService.Spawn(kind, position, options)
	local cfg = Config.Monsters[kind]
	options = options or {}
	local stage = options.Stage or 1
	local playerCount = options.PlayerCount or 1

	local model = Assets.Monsters[cfg.Template]:Clone()
	model.Name = kind
	if cfg.Scale and cfg.Scale ~= 1 then
		model:ScaleTo(cfg.Scale)
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	hum.WalkSpeed = cfg.WalkSpeed
	for _, state in DISABLED_STATES do
		hum:SetStateEnabled(state, false)
	end
	if cfg.Weapon then
		attachWeapon(model, cfg.Weapon)
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = "Monsters"
		end
	end
	model:PivotTo(CFrame.lookAt(position, position + Vector3.new(0, 0, 1)))
	model.Parent = folder
	root:SetNetworkOwner(nil)
	local turner = cfg.Shield and attachTurner(root, hum, cfg.Shield)
	if cfg.Shield then
		model:SetAttribute("ShieldArc", cfg.Shield.Arc) -- client: ท่าถือโล่ + ลูกธนูเด้ง
	end

	local maxHP, damageScale
	if cfg.Boss then
		maxHP = cfg.HP * playerCount * (1 + (cfg.StageHPScale or 0) * (stage - 1))
		damageScale = 1 + (cfg.StageDamageScale or 0) * (stage - 1)
	else
		-- monster ธรรมดาแข็งขึ้นตามด่าน (Config.StageScaling)
		maxHP = math.round(cfg.HP * (1 + Config.StageScaling.HP * (stage - 1)))
		damageScale = 1 + Config.StageScaling.Damage * (stage - 1)
	end

	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local m = {
		Model = model,
		Hum = hum,
		Root = root,
		Kind = kind,
		Cfg = cfg,
		HP = maxHP,
		MaxHP = maxHP,
		Turner = turner, -- AlignOrientation ของตัวถือโล่ (nil = หันได้ทันที)
		Radius = root.Size.X / 2, -- รัศมีลำตัวโดยประมาณ (ตัวใหญ่ตีโดนได้จากไกลกว่า)
		DamageScale = damageScale,
		Stage = stage,
		PlayerCount = playerCount,
		Target = nil, -- Player ที่กำลังไล่ตี (nil = เดินไปตีฐาน)
		DamageBy = {}, -- [Player] = ดาเมจสะสม (Boss ใช้เลือกเป้า)
		LaneX = math.clamp(position.X, -Config.Map.LaneHalfWidth, Config.Map.LaneHalfWidth), -- เลนที่เดินเข้าหาป้อม (ตามจุดเกิด)
		NextAttack = 0,
		BusyUntil = 0,
		Cover = nil, -- monster ยิงไกล: ที่กำบังที่กำลังใช้ { Box, Sign, RecheckAt, Deadline }
		NoCoverUntil = 0,
		BlindSince = nil, -- เริ่มมองไม่เห็นเป้าบนกำแพงตั้งแต่เมื่อไร
		IgnorePlayer = nil, -- ผู้เล่นที่เลิกสนใจชั่วคราว (มองไม่เห็น)
		IgnoreUntil = 0,
		AimUntil = nil, -- monster ยิงไกล: เวลาที่จะลั่น
		AimPlayer = nil,
		NextSummon = os.clock() + (cfg.Summon and cfg.Summon.Interval * 0.5 or 0),
		NextPounce = os.clock() + (cfg.Pounce and cfg.Pounce.Interval * 0.5 or 0),
		NextHeal = os.clock() + (cfg.Healer and cfg.Healer.Interval * 0.5 or 0),
		NextFireLine = os.clock() + (cfg.FireLine and cfg.FireLine.Interval * 0.5 or 0),
		Summon = cfg.Summon, -- เฟส 2 เปลี่ยนเป็น Phase2.Summon
		CooldownScale = 1, -- เฟส 2 ลดลง
		Enraged = false, -- เข้าเฟส 2 แล้ว
		Dead = false,
		Walk = loadTrack(animator, "MonsterWalk", Enum.AnimationPriority.Movement, true),
		Attack = cfg.AttackAnim and loadTrack(animator, cfg.AttackAnim.Name, Enum.AnimationPriority.Action, false),
		Death = cfg.DeathAnim and loadTrack(animator, cfg.DeathAnim.Name, Enum.AnimationPriority.Action4, false),
	}

	hum.Running:Connect(function(speed)
		if m.Dead or not m.Walk then
			return
		end
		if speed > 0.5 then
			if not m.Walk.IsPlaying then
				m.Walk:Play(0.2, 1, cfg.WalkSpeed / 12)
			end
		else
			m.Walk:Stop(0.2)
		end
	end)

	model:SetAttribute("MaxHP", maxHP) -- ไว้ตรวจความแข็งตามด่านตอนทดสอบ
	if cfg.Boss then
		workspace:SetAttribute("BossName", cfg.DisplayName or kind)
		workspace:SetAttribute("BossMaxHP", maxHP)
		workspace:SetAttribute("BossHP", maxHP)
		Remotes.WorldSound:FireAllClients(cfg.AttackSound, position)
	end

	active[model] = m
	activeCount += 1
	return model
end

---------------------------------------------------------------- ของดรอป

local function dropArrows(position, amount)
	local model = Assets.Weapons.Arrow:Clone()
	model.Name = "ArrowPickup"
	model.PrimaryPart.Anchored = true
	-- ปักเฉียงอยู่บนพื้น
	local ground = Vector3.new(position.X, 1.6, position.Z)
	model:PivotTo(CFrame.lookAt(ground, ground + Vector3.new(0.3, -1, 0.2)))
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.fromRGB(255, 220, 90)
	highlight.OutlineColor = Color3.fromRGB(255, 240, 160)
	highlight.FillTransparency = 0.4
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = model
	model:SetAttribute("Arrows", amount)
	model.Parent = pickupFolder
	pickups[model] = { Arrows = amount, ExpiresAt = os.clock() + Config.Pickup.Lifetime }
end

local function updatePickups(now)
	for model, pickup in pickups do
		if now >= pickup.ExpiresAt or not model.Parent then
			pickups[model] = nil
			model:Destroy()
		else
			local position = model:GetPivot().Position
			for _, player in Players:GetPlayers() do
				local char, _, root = PlayerService.GetTargetParts(player)
				if char and flat(root.Position - position).Magnitude <= Config.Pickup.Range then
					player:SetAttribute("Arrows", (player:GetAttribute("Arrows") or 0) + pickup.Arrows)
					Remotes.WorldSound:FireAllClients("Pickup", position)
					pickups[model] = nil
					model:Destroy()
					break
				end
			end
		end
	end
end

---------------------------------------------------------------- ดาเมจ / ตาย

-- exploded = ระเบิดตัวเอง (Ember Imp): ตัวหายทันที ไม่มีเสียง/ท่าตาย
local function kill(m, killer, exploded)
	m.Dead = true
	active[m.Model] = nil
	activeCount -= 1

	m.Hum.WalkSpeed = 0
	m.Root.Anchored = true
	m.Model:SetAttribute("AimAt", nil)
	m.Model:SetAttribute("ShieldArc", nil)
	m.Model:SetAttribute("AttackAt", nil)
	m.Model:SetAttribute("FuseUntil", nil) -- client: ยกเลิกวงเตือนของตัวระเบิดที่ถูกฆ่าทัน
	if exploded then
		m.Model:Destroy()
		return
	end
	if m.Cfg.Bomber then
		Remotes.FireEffect:FireAllClients("Puff", m.Root.Position)
	end
	for _, part in m.Model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanQuery = false
			part.CanCollide = false
		end
	end
	if m.Walk then
		m.Walk:Stop(0.1)
	end
	if m.Attack then
		m.Attack:Stop(0.1)
	end
	local seg = m.Cfg.DeathAnim
	if m.Death and seg then
		m.Death:Play(0.1, 1, seg.Speed)
		m.Death.TimePosition = seg.Start
		task.delay((seg.Hold - seg.Start) / seg.Speed, function()
			m.Death:AdjustSpeed(0)
		end)
	elseif m.Model:GetAttribute("Quadruped") then
		-- สี่ขา: ล้มตะแคงลงพื้น
		local rest = m.Root.CFrame * CFrame.new(0, -(m.Hum.HipHeight + m.Root.Size.Y / 2) * 0.55, 0) * CFrame.Angles(0, 0, math.rad(85))
		TweenService:Create(m.Root, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = rest }):Play()
	end
	Remotes.WorldSound:FireAllClients(m.Cfg.DeathSound, m.Root.Position)
	Debris:AddItem(m.Model, m.Cfg.Boss and 5 or 3)

	if killer then
		PlayerService.AddStat(killer, "Kills", 1)
	end
	if m.Cfg.Boss then
		workspace:SetAttribute("BossHP", nil)
		workspace:SetAttribute("BossMaxHP", nil)
		workspace:SetAttribute("BossName", nil)
	end
	local drop = m.Cfg.Drop
	if drop and rng:NextNumber() < drop.Chance then
		dropArrows(m.Root.Position, drop.Arrows)
	end
end

-- โล่กันไหม: toAttacker = ทิศจาก monster ไปหาที่มาของการโจมตี; คืน (ดาเมจหลังกัน, ถูกกันไหม)
function MonsterService.ResolveHit(model, amount, toAttacker, isRanged)
	local m = active[model]
	local shield = m and m.Cfg.Shield
	if not shield or not Config.ShieldBlocks(m.Root.CFrame.LookVector, toAttacker, shield.Arc) then
		return amount, false
	end
	Remotes.MonsterBlocked:FireAllClients(model)
	return math.round(amount * (1 - (isRanged and shield.RangedBlock or shield.MeleeBlock))), true
end

-- คืน (โดนจริงไหม, ตายไหม) — ดาเมจ 0 (โล่กันหมด) ยังนับว่าโดนตี: หันมาหาคนตี
function MonsterService.Damage(model, amount, attacker)
	local m = active[model]
	if not m or m.Dead then
		return false, false
	end
	local dealt = math.min(amount, m.HP)
	m.HP -= amount
	if attacker then
		m.DamageBy[attacker] = (m.DamageBy[attacker] or 0) + dealt
		PlayerService.AddStat(attacker, "Damage", math.round(dealt))
		if not m.Cfg.Boss then
			m.Target = attacker -- โดนผู้เล่นตี -> หันไปตีผู้เล่นคนนั้น
		end
	end
	if m.Cfg.Boss then
		workspace:SetAttribute("BossHP", math.max(0, math.ceil(m.HP)))
	end
	if m.HP <= 0 then
		kill(m, attacker)
		return true, true
	end
	return true, false
end

function MonsterService.ClearAll()
	for model, m in active do
		m.Dead = true
		model:Destroy()
	end
	table.clear(active)
	activeCount = 0
	folder:ClearAllChildren()
	table.clear(pickups)
	pickupFolder:ClearAllChildren()
	workspace:SetAttribute("BossHP", nil)
	workspace:SetAttribute("BossMaxHP", nil)
	workspace:SetAttribute("BossName", nil)
end

---------------------------------------------------------------- AI: ส่วนกลาง

local function face(m, targetPos, yawDegrees)
	local pos = m.Root.Position
	local to = flat(targetPos - pos)
	if to.Magnitude > 0.1 then
		if m.Turner then
			m.Turner.CFrame = CFrame.lookAt(Vector3.zero, to) -- ค่อย ๆ หมุนไปตามความเร็วที่จำกัด
			return
		end
		m.Root.CFrame = CFrame.lookAt(pos, pos + to) * CFrame.Angles(0, -math.rad(yawDegrees or 0), 0)
	end
end

-- หันหน้าเข้าหา targetPos พอจะตีได้ไหม (มีผลเฉพาะตัวถือโล่ที่หมุนช้า ตัวอื่นหันได้ทันที)
local function canStrike(m, targetPos)
	local shield = m.Cfg.Shield
	return not shield or Config.ShieldBlocks(m.Root.CFrame.LookVector, targetPos - m.Root.Position, shield.AttackArc)
end

local function stop(m)
	m.Hum:MoveTo(m.Root.Position)
end

-- เดินไปหาฐาน (ผ่านประตูหน้าก่อน); คืนระยะราบถึงศูนย์กลางฐาน หรือ nil ถ้ายังอยู่นอกกำแพง
local function distanceToBase(m)
	local pos = m.Root.Position
	if pos.Z < GATE_Z then
		return nil
	end
	return flat(BaseService.GetPosition() - pos).Magnitude
end

-- ระยะที่ monster ประชิดตีถึงฐาน (ตัวใหญ่ตีถึงจากไกลกว่า)
local function baseReach(m)
	return Config.Base.AttackRadius + math.max(0, (m.Cfg.AttackRange or 5) - 5)
end

-- เดินไปหาฐาน: เป้าคือจุดบนวงรอบคริสตัลด้านที่ตัวเองเดินมา (ศูนย์กลางคริสตัลเดินไปถึงไม่ได้)
local function moveTowardBase(m, now)
	-- ยังอยู่กลางสนาม: เดินตามเลนของตัวเอง (กระจายซ้าย/กลาง/ขวา) แล้วค่อยบีบเข้าประตูตอนใกล้ป้อม
	if m.Root.Position.Z < Config.Map.LaneEndZ - 6 then
		MonsterNav.MoveTo(m, Vector3.new(m.LaneX, GROUND_ROOT_Y, Config.Map.LaneEndZ), now)
		return
	end
	local base = BaseService.GetPosition()
	local away = flat(m.Root.Position - base)
	local dir = away.Magnitude > 0.1 and away.Unit or -Vector3.zAxis
	MonsterNav.MoveTo(m, Vector3.new(base.X, GROUND_ROOT_Y, base.Z) + dir * (baseReach(m) - 1), now)
end

-- ผู้เล่นที่ขวางทางอยู่ข้างหน้าในระยะ AggroFrontRange (ไม่นับคนที่อยู่ต่างระดับ เช่น บนกำแพง)
local function findBlockingPlayer(m)
	local pos = m.Root.Position
	local look = flat(m.Root.CFrame.LookVector)
	local best, bestDist
	for _, player in Players:GetPlayers() do
		local char, _, root = PlayerService.GetTargetParts(player)
		if char and not GateService.Separates(pos, root.Position) then
			local to = flat(root.Position - pos)
			local dist = to.Magnitude
			local sameLevel = math.abs(root.Position.Y - pos.Y) <= Config.AI.MeleeHeightReach
			if sameLevel and dist <= Config.AI.AggroFrontRange and (dist < 2 or to.Unit:Dot(look) > 0.2) then
				if not bestDist or dist < bestDist then
					best, bestDist = player, dist
				end
			end
		end
	end
	return best
end

-- ตรวจเป้าหมายปัจจุบัน: ผู้เล่นตาย/ล้ม/หนีไกลเกิน -> กลับไปหาฐาน; คืน root ของเป้าหมายถ้ายังใช้ได้
-- เป้าที่อยู่บนกำแพงไม่มีระยะเลิกไล่: ไล่จนกว่าจะล้ม หรือลงมาแล้วหนีไกลเกิน leash
local function validateTarget(m, leash)
	if not m.Target then
		return nil
	end
	local char, _, root = PlayerService.GetTargetParts(m.Target)
	-- ประตูปิดกั้นอยู่: เดินไปหาไม่ได้ (ตัวยิงไกลยังยิงคนบนกำแพงต่อได้)
	if char and GateService.Separates(m.Root.Position, root.Position)
		and not (m.Cfg.Ranged and MonsterNav.IsElevated(root.Position))
	then
		char = nil
	end
	if char and (MonsterNav.IsElevated(root.Position) or flat(root.Position - m.Root.Position).Magnitude <= leash) then
		return root
	end
	m.Target = nil
	return nil
end

---------------------------------------------------------------- AI: ประชิด

-- hitGate = ตีประตูป้อมแทนฐาน (เมื่อไม่มีเป้าผู้เล่น)
local function meleeAttack(m, now, targetPlayer, targetPos, hitGate)
	local cfg = m.Cfg
	local seg = cfg.AttackAnim
	local hitDelay, duration = Config.SegmentTiming(seg)
	-- ฟันกวาด: ยืนนิ่งโชว์พื้นที่โจมตีสีแดงก่อน (lead วินาที) แล้วค่อยเริ่มท่าฟัน
	local lead = cfg.Sweep and cfg.Sweep.Telegraph or 0
	m.NextAttack = now + cfg.AttackCooldown * m.CooldownScale + lead
	m.BusyUntil = now + lead + duration
	stop(m)
	face(m, targetPos)
	if cfg.Sweep then
		Remotes.AttackTelegraph:FireAllClients(m.Root.CFrame, cfg.Sweep.Radius, cfg.Sweep.ArcDegrees, lead + hitDelay)
	end
	task.delay(lead, function()
		if m.Dead then
			return
		end
		if seg.Pose then
			m.Model:SetAttribute("AttackAt", workspace:GetServerTimeNow()) -- client จัดท่าเอง
		end
		if m.Attack then
			m.Attack:Play(0.1, 1, seg.Speed)
			m.Attack.TimePosition = seg.Start
			task.delay(duration, function()
				if not m.Dead then
					m.Attack:Stop(0.2)
				end
			end)
		end
		Remotes.WorldSound:FireAllClients(cfg.AttackSound, m.Root.Position)
	end)

	task.delay(lead + hitDelay, function()
		if m.Dead then
			return
		end
		local origin = m.Root.Position
		if cfg.HitSound then
			Remotes.WorldSound:FireAllClients(cfg.HitSound, origin)
		end
		local damage = math.round(cfg.Damage * m.DamageScale)
		if cfg.Sweep then
			-- ฟันกวาดเป็นวง: โดนทุกคนในรัศมีและอยู่ในมุมกวาด
			local look = flat(m.Root.CFrame.LookVector).Unit
			local minDot = math.cos(math.rad(cfg.Sweep.ArcDegrees / 2))
			for _, player in Players:GetPlayers() do
				local char, _, root = PlayerService.GetTargetParts(player)
				if char then
					local to = flat(root.Position - origin)
					local sameLevel = math.abs(root.Position.Y - origin.Y) <= Config.AI.MeleeHeightReach + 3
					if sameLevel and to.Magnitude <= cfg.Sweep.Radius and (to.Magnitude < 3 or to.Unit:Dot(look) >= minDot) then
						PlayerService.Damage(player, damage, origin)
					end
				end
			end
			if not targetPlayer then
				if hitGate then
					GateService.Damage(math.round(cfg.BaseDamage * m.DamageScale))
				else
					BaseService.Damage(math.round(cfg.BaseDamage * m.DamageScale))
				end
			end
		elseif targetPlayer then
			local char, _, root = PlayerService.GetTargetParts(targetPlayer)
			if char
				and flat(root.Position - origin).Magnitude <= cfg.AttackRange + 2
				and math.abs(root.Position.Y - origin.Y) <= Config.AI.MeleeHeightReach
				and canStrike(m, root.Position) -- อ้อมไปข้างหลังตัวถือโล่ทัน = ไม่โดน
			then
				PlayerService.Damage(targetPlayer, damage, origin)
			end
		elseif hitGate then
			GateService.Damage(math.round(cfg.BaseDamage * m.DamageScale))
		else
			BaseService.Damage(math.round(cfg.BaseDamage * m.DamageScale))
		end
	end)
end

local function meleeChase(m, now, targetRoot)
	local offset = targetRoot.Position - m.Root.Position
	local reach = Config.AI.MeleeHeightReach + (m.Cfg.Boss and 3 or 0)
	if flat(offset).Magnitude <= m.Cfg.AttackRange and math.abs(offset.Y) <= reach then
		if now >= m.NextAttack and canStrike(m, targetRoot.Position) then
			meleeAttack(m, now, m.Target, targetRoot.Position)
		else
			stop(m)
			face(m, targetRoot.Position)
		end
	elseif not MonsterNav.MoveTo(m, targetRoot.Position, now) then
		m.Target = nil -- เดินไปไม่ถึง (เช่น ยืนบนเชิงเทิน) -> กลับไปหาฐาน
	end
end

-- เดินไปหน้าประตูป้อมที่ปิดอยู่ (กระจายซ้าย/ขวาตามเลนของตัวเอง) หยุดห่างบานประตู standOff
local function moveTowardGate(m, now, standOff, spreadX)
	if m.Root.Position.Z < Config.Map.LaneEndZ - 6 then
		MonsterNav.MoveTo(m, Vector3.new(m.LaneX, GROUND_ROOT_Y, Config.Map.LaneEndZ), now)
		return
	end
	local x = math.clamp(m.LaneX / Config.Map.LaneHalfWidth * spreadX, -spreadX, spreadX)
	local face = GateService.FacePoint(Vector3.new(x, GROUND_ROOT_Y, 0))
	MonsterNav.MoveTo(m, Vector3.new(x, GROUND_ROOT_Y, face.Z - standOff), now)
end

-- ประตูปิดกั้นทางเข้าฐาน: ฟันประตูจนกว่าจะพัง
local function meleeGate(m, now)
	local pos = m.Root.Position
	local facePoint = GateService.FacePoint(pos)
	local reach = m.Cfg.AttackRange or 5
	if flat(facePoint - pos).Magnitude <= reach + 0.5 then
		if now >= m.NextAttack and canStrike(m, facePoint) then
			meleeAttack(m, now, nil, facePoint, true)
		else
			stop(m)
			face(m, facePoint)
		end
	else
		moveTowardGate(m, now, math.max(1.5, reach - 1.5), Config.Gate.HalfWidth - 2)
	end
end

local function meleeBase(m, now)
	if GateService.Separates(m.Root.Position, BaseService.GetPosition()) then
		meleeGate(m, now)
		return
	end
	local dist = distanceToBase(m)
	local reach = baseReach(m)
	if dist and dist <= reach then
		if now >= m.NextAttack and canStrike(m, BaseService.GetPosition()) then
			meleeAttack(m, now, nil, BaseService.GetPosition())
		else
			stop(m)
		end
	else
		moveTowardBase(m, now)
	end
end

local function updateMelee(m, now)
	local targetRoot = validateTarget(m, Config.AI.LeashRange)
	if not targetRoot and not m.Cfg.IgnoreBlockers then
		local blocker = findBlockingPlayer(m)
		if blocker then
			m.Target = blocker
			targetRoot = blocker.Character.HumanoidRootPart
		end
	end
	if m.Turner then
		face(m, targetRoot and targetRoot.Position or BaseService.GetPosition()) -- หันโล่เข้าหาเป้าตลอด แม้กำลังเดินอ้อม
	end
	if targetRoot then
		meleeChase(m, now, targetRoot)
	else
		meleeBase(m, now)
	end
end

---------------------------------------------------------------- AI: ตัวฮีล (Bog Shaman)

-- ผู้เล่นบนพื้นระดับเดียวกันที่ใกล้ที่สุดในระยะ range (ไม่นับคนที่ประตูกั้นอยู่)
local function nearestPlayerWithin(m, range)
	local pos = m.Root.Position
	local best, bestDist
	for _, player in Players:GetPlayers() do
		local char, _, root = PlayerService.GetTargetParts(player)
		if char and not GateService.Separates(pos, root.Position)
			and math.abs(root.Position.Y - pos.Y) <= Config.AI.MeleeHeightReach
		then
			local dist = flat(root.Position - pos).Magnitude
			if dist <= range and (not bestDist or dist < bestDist) then
				best, bestDist = root, dist
			end
		end
	end
	return best
end

-- พวกที่ฮีลให้ได้: ไม่ใช่ตัวเอง ไม่ใช่บอส ไม่ใช่ตัวฮีลด้วยกัน
local function healable(m, other)
	return other ~= m and not other.Dead and not other.Cfg.Boss and not other.Cfg.Healer
end

-- ฮีลทุกตัวที่เจ็บอยู่ในรัศมี; ไม่มีใครเจ็บ = รอเช็กใหม่เร็ว ๆ (ไม่เสียรอบ)
local function tryHeal(m, now)
	local h = m.Cfg.Healer
	if now < m.NextHeal then
		return false
	end
	local pos = m.Root.Position
	local healed = {}
	for _, other in active do
		if healable(m, other) and other.HP < other.MaxHP and flat(other.Root.Position - pos).Magnitude <= h.Radius then
			local amount = math.min(h.Amount, other.MaxHP - other.HP)
			other.HP += amount
			table.insert(healed, { other.Model, math.round(amount) })
		end
	end
	if #healed == 0 then
		m.NextHeal = now + 0.5
		return false
	end
	m.NextHeal = now + h.Interval
	stop(m)
	m.BusyUntil = now + h.CastTime
	m.Model:SetAttribute("HealAt", workspace:GetServerTimeNow()) -- client: ชูไม้เท้า
	Remotes.MonsterHealed:FireAllClients(m.Model, healed, h.Radius)
	Remotes.WorldSound:FireAllClients(m.Cfg.HealSound, pos)
	return true
end

-- พวกที่อยู่หน้าสุด (ใกล้ฐานที่สุด) ในระยะ range
local function frontAlly(m, range)
	local base = BaseService.GetPosition()
	local pos = m.Root.Position
	local best, bestDist
	for _, other in active do
		if healable(m, other) and flat(other.Root.Position - pos).Magnitude <= range then
			local dist = flat(other.Root.Position - base).Magnitude
			if not bestDist or dist < bestDist then
				best, bestDist = other, dist
			end
		end
	end
	return best
end

local function updateHealer(m, now)
	local h = m.Cfg.Healer
	-- โดนตี: ตีสวนเฉพาะคนตีที่อยู่ประชิด (ไม่ไล่ตามออกไป)
	local targetRoot = validateTarget(m, h.FleeRange + 4)
	if targetRoot and flat(targetRoot.Position - m.Root.Position).Magnitude <= m.Cfg.AttackRange + 1 then
		meleeChase(m, now, targetRoot)
		return
	end
	-- ผู้เล่นเข้ามาใกล้ -> ถอยหนีออกจากผู้เล่น
	local threat = nearestPlayerWithin(m, h.FleeRange)
	if threat then
		local away = flat(m.Root.Position - threat.Position)
		away = away.Magnitude > 0.1 and away.Unit or -Vector3.zAxis
		MonsterNav.MoveTo(m, m.Root.Position + away * h.FleeDistance, now)
		return
	end
	if tryHeal(m, now) then
		return
	end
	local ally = frontAlly(m, h.FollowRange)
	if not ally then
		meleeBase(m, now) -- ไม่เหลือพวกให้ฮีลแล้ว -> เดินไปตีฐานเอง
		return
	end
	-- ยืนหลังตัวหน้าสุด (ฝั่งที่ห่างฐาน) ให้อยู่ในรัศมีฮีล
	local base = BaseService.GetPosition()
	local allyPos = ally.Root.Position
	local back = flat(allyPos - base)
	back = back.Magnitude > 0.1 and back.Unit or -Vector3.zAxis
	local spot = Vector3.new(allyPos.X, GROUND_ROOT_Y, allyPos.Z) + back * h.FollowDistance
	if GateService.Separates(m.Root.Position, base) then
		spot = Vector3.new(spot.X, spot.Y, math.min(spot.Z, Config.Gate.PlaneZ - h.GateStandOff))
	end
	if flat(spot - m.Root.Position).Magnitude <= 2.5 then
		stop(m)
		face(m, allyPos)
	else
		MonsterNav.MoveTo(m, spot, now)
	end
end

---------------------------------------------------------------- AI: ตัวระเบิด (Ember Imp)

-- ระเบิด: โดนผู้เล่นทุกคนในรัศมี (ประตูที่ปิดอยู่กันคนละฝั่งได้) + ประตู/ฐานถ้าอยู่ในรัศมี; ไม่โดน monster
local function explode(m)
	local b = m.Cfg.Bomber
	local pos = m.Root.Position
	kill(m, nil, true)
	Remotes.FireEffect:FireAllClients("Explosion", pos, b.Radius)
	Remotes.WorldSound:FireAllClients(m.Cfg.HitSound, pos)
	local damage = math.round(b.Damage * m.DamageScale)
	for _, player in Players:GetPlayers() do
		local char, _, root = PlayerService.GetTargetParts(player)
		if char and (root.Position - pos).Magnitude <= b.Radius and not GateService.Separates(pos, root.Position) then
			PlayerService.Damage(player, damage, pos)
		end
	end
	local structureDamage = math.round(m.Cfg.BaseDamage * m.DamageScale)
	if GateService.IsBlocking() and flat(GateService.FacePoint(pos) - pos).Magnitude <= b.Radius then
		GateService.Damage(structureDamage)
	end
	-- AttackRadius = ระยะยืนตีฐานของตัวปกติ (ตีถึง 5 studs): ผิวฐานอยู่ใกล้กว่านั้น 5
	local base = BaseService.GetPosition()
	if not GateService.Separates(pos, base) and flat(base - pos).Magnitude <= Config.Base.AttackRadius - 5 + b.Radius then
		BaseService.Damage(structureDamage)
	end
end

local function lightFuse(m, now)
	local b = m.Cfg.Bomber
	m.BusyUntil = math.huge -- ยืนเตือนจนระเบิด (หรือถูกฆ่าก่อน)
	stop(m)
	-- client: วงแดง + ตัวกระพริบ (Client/EmberFx); attribute หาย = ถูกฆ่าทัน ยกเลิกวง
	m.Model:SetAttribute("FuseRadius", b.Radius)
	m.Model:SetAttribute("FuseUntil", workspace:GetServerTimeNow() + b.Fuse)
	Remotes.WorldSound:FireAllClients(m.Cfg.AttackSound, m.Root.Position)
	task.delay(b.Fuse, function()
		if not m.Dead then
			explode(m)
		end
	end)
end

-- เป้า: ผู้เล่นบนพื้นที่ใกล้สุดในระยะ -> ประตูที่ปิดอยู่ -> ฐาน
local function updateBomber(m, now)
	local b = m.Cfg.Bomber
	local pos = m.Root.Position
	local targetRoot = now >= m.IgnoreUntil and nearestPlayerWithin(m, b.DetectRange)
	if targetRoot then
		if flat(targetRoot.Position - pos).Magnitude <= b.TriggerRange then
			lightFuse(m, now)
			return
		end
		if MonsterNav.MoveTo(m, targetRoot.Position, now) then
			return
		end
		m.IgnoreUntil = now + 2 -- เดินไปหาไม่ได้ -> ไปหาประตู/ฐานก่อน
	end
	local base = BaseService.GetPosition()
	if GateService.Separates(pos, base) then
		if flat(GateService.FacePoint(pos) - pos).Magnitude <= b.TriggerRange then
			lightFuse(m, now)
		else
			moveTowardGate(m, now, b.TriggerRange - 3, Config.Gate.HalfWidth - 2)
		end
		return
	end
	local dist = distanceToBase(m)
	if dist and dist <= Config.Base.AttackRadius - 5 + b.TriggerRange then
		lightFuse(m, now)
	else
		moveTowardBase(m, now)
	end
end

---------------------------------------------------------------- AI: Boss

-- เส้นไฟ: สี่เหลี่ยม Length x Width จากตัว Boss ไปทางเป้า (ทิศล็อกตอนเริ่มเตือน กลิ้งออกข้างหลบได้)
local function tryFireLine(m, now, targetRoot)
	local f = m.Cfg.FireLine
	local origin = m.Root.Position
	local to = targetRoot and flat(targetRoot.Position - origin)
	if not to or to.Magnitude > f.Length or to.Magnitude < 0.5 then
		return false -- ไม่มีใครในระยะ: ไว้รอบหน้า
	end
	m.NextFireLine = now + f.Interval * m.CooldownScale
	m.BusyUntil = now + f.Telegraph + f.Recover
	stop(m)
	face(m, targetRoot.Position)
	local start = CFrame.lookAt(origin, origin + to)
	Remotes.LineTelegraph:FireAllClients(start, f.Length, f.Width, f.Telegraph)
	Remotes.WorldSound:FireAllClients(m.Cfg.AttackSound, origin)
	-- ใช้ท่าทุบพื้นเดียวกัน ให้มือถึงพื้นพร้อมไฟพุ่ง
	local hitDelay = Config.SegmentTiming(m.Cfg.AttackAnim)
	task.delay(math.max(0, f.Telegraph - hitDelay), function()
		if not m.Dead then
			m.Model:SetAttribute("AttackAt", workspace:GetServerTimeNow())
		end
	end)
	task.delay(f.Telegraph, function()
		if m.Dead then
			return
		end
		Remotes.FireEffect:FireAllClients("Line", start, f.Length, f.Width)
		Remotes.WorldSound:FireAllClients("Explosion", origin)
		local damage = math.round(f.Damage * m.DamageScale)
		for _, player in Players:GetPlayers() do
			local char, _, root = PlayerService.GetTargetParts(player)
			if char and not GateService.Separates(origin, root.Position) then
				local offset = start:PointToObjectSpace(root.Position)
				if offset.Z <= 0 and offset.Z >= -f.Length and math.abs(offset.X) <= f.Width / 2
					and math.abs(offset.Y) <= Config.AI.MeleeHeightReach + 3
				then
					PlayerService.Damage(player, damage, origin)
				end
			end
		end
	end)
	return true
end

-- เข้าเฟส 2 (ครั้งเดียว): ยืนคำราม ไม่โจมตี แล้วคูลดาวน์ทุกท่าสั้นลง + เริ่มเรียกลูกน้อง
local function enterPhase2(m, now)
	local p = m.Cfg.Phase2
	m.Enraged = true
	m.CooldownScale = p.CooldownScale
	m.Summon = p.Summon
	local ready = now + p.RoarTime
	m.NextSummon = ready
	m.BusyUntil = ready
	stop(m)
	m.Model:SetAttribute("HowlUntil", workspace:GetServerTimeNow() + p.RoarTime)
	m.Model:SetAttribute("Enraged", true) -- client: ตัวแดงขึ้น + ไฟลุก (Client/EmberFx)
	Remotes.WorldSound:FireAllClients(m.Cfg.RoarSound or m.Cfg.AttackSound, m.Root.Position)
end

-- กระโดดตะครุบ: จุดลง = ตำแหน่งผู้เล่นตอนเริ่มเตือน (ไม่ตามเป้า) ผู้เล่นจึงกลิ้งหนีออกจากวงได้
local function pounceTarget(m)
	local p = m.Cfg.Pounce
	local pos = m.Root.Position
	local best, bestScore
	for _, player in Players:GetPlayers() do
		local char, _, root = PlayerService.GetTargetParts(player)
		if char and not MonsterNav.IsElevated(root.Position) and not GateService.Separates(pos, root.Position) then
			local dist = flat(root.Position - pos).Magnitude
			if dist >= p.MinRange and dist <= p.Range then
				-- เป้าปัจจุบันก่อน ไม่งั้นคนที่ใกล้สุด
				local score = (player == m.Target and 1000 or 0) - dist
				if not bestScore or score > bestScore then
					best, bestScore = root, score
				end
			end
		end
	end
	return best
end

local function tryPounce(m, now)
	local p = m.Cfg.Pounce
	local targetRoot = pounceTarget(m)
	if not targetRoot then
		m.NextPounce = now + 1 -- ยังไม่มีใครอยู่ในระยะ: ลองใหม่เร็ว ๆ
		return false
	end
	m.NextPounce = now + p.Interval
	m.BusyUntil = now + p.Telegraph + p.AirTime + p.Recover
	local landing = Vector3.new(targetRoot.Position.X, m.Root.Position.Y, targetRoot.Position.Z)
	stop(m)
	face(m, landing)
	Remotes.AttackTelegraph:FireAllClients(CFrame.lookAt(landing, landing + flat(landing - m.Root.Position)), p.Radius, 360, p.Telegraph + p.AirTime)
	Remotes.WorldSound:FireAllClients(m.Cfg.AttackSound, m.Root.Position)

	task.delay(p.Telegraph, function()
		if m.Dead then
			return
		end
		-- ลอยเป็นเส้นโค้งไปยังจุดลง (anchor ระหว่างลอย ไม่ให้ฟิสิกส์/ทางเดินดึงกลับ)
		local start = m.Root.CFrame
		local look = flat(landing - start.Position)
		local rot = look.Magnitude > 0.1 and CFrame.lookAt(Vector3.zero, look) or start.Rotation
		m.Root.Anchored = true
		local t0 = os.clock()
		while not m.Dead do
			local t = math.min(1, (os.clock() - t0) / p.AirTime)
			local pos = start.Position:Lerp(landing, t) + Vector3.new(0, p.Height * 4 * t * (1 - t), 0)
			m.Root.CFrame = CFrame.new(pos) * rot
			if t >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		if m.Dead then
			return
		end
		m.Root.Anchored = false
		Remotes.WorldSound:FireAllClients(m.Cfg.HitSound or "Slam", landing)
		local damage = math.round(p.Damage * m.DamageScale)
		for _, player in Players:GetPlayers() do
			local char, _, root = PlayerService.GetTargetParts(player)
			if char and flat(root.Position - landing).Magnitude <= p.Radius
				and math.abs(root.Position.Y - landing.Y) <= Config.AI.MeleeHeightReach + 3
			then
				PlayerService.Damage(player, damage, landing)
			end
		end
		m.NextAttack = math.max(m.NextAttack, os.clock() + p.Recover)
	end)
	return true
end

local function updateBoss(m, now)
	local cfg = m.Cfg
	if cfg.Phase2 and not m.Enraged and m.HP <= m.MaxHP * cfg.Phase2.HPFraction then
		enterPhase2(m, now)
		return
	end

	-- เลือกตีคนที่ทำดาเมจใส่ตัวเองมากที่สุด (ที่ยังยืนอยู่); ถ้ายังไม่มีใครตี เลือกคนที่ใกล้สุดในระยะมองเห็น
	-- Boss ไม่โจมตีคนบนกำแพง: ข้ามไปเลือกคนบนพื้น ถ้าไม่มีใครอยู่บนพื้นเลยก็ไปตีฐาน
	local best, bestScore
	for _, player in Players:GetPlayers() do
		local char, _, root = PlayerService.GetTargetParts(player)
		if char and not MonsterNav.IsElevated(root.Position) and not GateService.Separates(m.Root.Position, root.Position) then
			local dealt = m.DamageBy[player] or 0
			local dist = flat(root.Position - m.Root.Position).Magnitude
			local score = dealt > 0 and (1e6 + dealt) or (dist <= BOSS_SIGHT_RANGE and -dist or nil)
			if score and (not bestScore or score > bestScore) then
				best, bestScore = player, score
			end
		end
	end
	m.Target = best

	-- เรียกลูกน้องเป็นระยะ (HowlTime: ยืนหอนก่อน ระหว่างนั้นไม่โจมตี — client เงยหน้าจาก attribute HowlUntil)
	local summon = m.Summon
	if summon and now >= m.NextSummon then
		m.NextSummon = now + summon.Interval
		local scale = Config.Waves.PlayerScale[math.clamp(m.PlayerCount, 1, #Config.Waves.PlayerScale)]
		local count = math.max(1, math.ceil(summon.Count * scale))
		Remotes.WorldSound:FireAllClients(summon.Sound or cfg.AttackSound, m.Root.Position)
		if summon.HowlTime then
			stop(m)
			m.BusyUntil = now + summon.HowlTime
			m.Model:SetAttribute("HowlUntil", workspace:GetServerTimeNow() + summon.HowlTime)
		end
		for index = 1, count do
			local angle = (index / count) * math.pi * 2
			local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * 7
			local pos = m.Root.Position + offset
			MonsterService.Spawn(summon.Kind, Vector3.new(pos.X, 3.5, pos.Z), { Stage = m.Stage, PlayerCount = m.PlayerCount })
		end
		if summon.HowlTime then
			return
		end
	end

	if cfg.Pounce and now >= m.NextPounce and tryPounce(m, now) then
		return
	end

	if cfg.FireLine and now >= m.NextFireLine and tryFireLine(m, now, best and best.Character.HumanoidRootPart) then
		return
	end

	if best then
		meleeChase(m, now, best.Character.HumanoidRootPart)
	else
		meleeBase(m, now)
	end
end

---------------------------------------------------------------- AI: ยิงไกล

local function hasLineOfSight(from, to)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { folder, pickupFolder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	return workspace:Raycast(from, to - from, params) == nil
end

local function eyePosition(m)
	local head = m.Model:FindFirstChild("Head")
	return head and head.Position or m.Root.Position + Vector3.new(0, 1.5, 0)
end

-- ทิศยิงที่ชดเชยแรงโน้มถ่วงให้ไปตกที่ target (ไม่นำหน้าเป้า — ผู้เล่นที่ขยับหลบได้)
local function launchDirection(origin, target, speed, gravity)
	local offset = target - origin
	local flatOffset = flat(offset)
	local distance = flatOffset.Magnitude
	if gravity <= 0 or distance < 1 then
		return offset.Unit
	end
	local v2 = speed * speed
	local discriminant = v2 * v2 - gravity * (gravity * distance * distance + 2 * offset.Y * v2)
	if discriminant < 0 then
		return (flatOffset.Unit + Vector3.yAxis).Unit
	end
	return (flatOffset.Unit + Vector3.yAxis * ((v2 - math.sqrt(discriminant)) / (gravity * distance))).Unit
end

local function simulateProjectile(m, origin, velocity, ranged)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { folder, pickupFolder }
	for _, player in Players:GetPlayers() do
		-- กระสุนทะลุผู้เล่นที่ล้มอยู่ (monster ไม่ตีคนล้ม)
		if player.Character and PlayerService.IsDowned(player) then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore

	local gravity = Vector3.new(0, -ranged.Gravity, 0)
	local pos, vel, elapsed = origin, velocity, 0
	local damage = math.round(ranged.Damage * m.DamageScale)
	while elapsed < 4 do
		local dt = RunService.Heartbeat:Wait()
		elapsed += dt
		local step = vel * dt + 0.5 * gravity * dt * dt
		local result = workspace:Raycast(pos, step, params)
		if result then
			local player = playerFromPart(result.Instance)
			if player then
				PlayerService.Damage(player, damage, origin)
			elseif result.Instance:IsDescendantOf(BaseService.Model) then
				BaseService.Damage(math.round(m.Cfg.BaseDamage * m.DamageScale))
			elseif GateService.IsGatePart(result.Instance) then
				GateService.Damage(math.round(m.Cfg.BaseDamage * m.DamageScale))
			end
			return
		end
		pos += step
		vel += gravity * dt
	end
end

local function fire(m, targetPos)
	local ranged = m.Cfg.Ranged
	local origin = eyePosition(m)
	local direction = launchDirection(origin, targetPos, ranged.Speed, ranged.Gravity)
	origin += direction * 2
	local velocity = direction * ranged.Speed
	Remotes.WorldSound:FireAllClients(m.Cfg.AttackSound, origin)
	Remotes.ArrowFired:FireAllClients(0, origin, velocity, ranged.Gravity, ranged.Kind == "Rifle" and "Bullet" or "Arrow")
	task.spawn(simulateProjectile, m, origin, velocity, ranged)
end

local function stopAiming(m)
	m.AimUntil = nil
	m.AimPlayer = nil
	m.AimPos = nil
	m.Model:SetAttribute("AimAt", nil)
end

local function startAiming(m, now, player, targetPos)
	local ranged = m.Cfg.Ranged
	m.AimUntil = now + ranged.AimTime
	m.AimPlayer = player
	m.AimPos = not player and targetPos or nil -- เป้าคงที่ (ฐาน/ประตู)
	stop(m)
	face(m, targetPos, ranged.BodyYaw)
	-- client จัดท่าเล็งจาก attribute นี้ (ดู MonsterPose)
	m.Model:SetAttribute("AimKind", ranged.Kind)
	m.Model:SetAttribute("AimAt", targetPos)
end

-- ที่กำบังที่กำลังใช้อยู่ (ทบทวนใหม่เป็นระยะ); nil = ไม่มีที่กำบังที่ใช้ได้ในตอนนี้
local function currentCover(m, now, threatPos)
	if MonsterNav.IsElevated(m.Root.Position) or now < m.NoCoverUntil then
		m.Cover = nil
		return nil
	end
	local cover = m.Cover
	if cover and now < cover.RecheckAt and cover.Box.Parent then
		return cover
	end
	local box, sign = MonsterNav.FindCover(m, threatPos, m.Cfg.Ranged.Range)
	if not box then
		m.Cover = nil
		m.NoCoverUntil = now + 1
		return nil
	end
	if cover and cover.Box == box then
		cover.RecheckAt = now + 1.5
		return cover
	end
	cover = { Box = box, Sign = sign, RecheckAt = now + 1.5, Deadline = now + Config.AI.CoverGiveUpTime }
	m.Cover = cover
	return cover
end

local function abandonCover(m, now)
	m.Cover = nil
	m.NoCoverUntil = now + 8
end

-- เป้าคือผู้เล่น: ถ้ามีที่กำบังใกล้ตัว หลบหลังที่กำบังระหว่างบรรจุ -> โผล่ออกมาเล็งยิง -> กลับไปหลบ
-- ไม่มีที่กำบัง: ยืนยิงกลางแจ้ง; เป้าอยู่บนกำแพง: เข้ามาในระยะยิงแต่ไม่ปีนขึ้นไปหา
local function updateRangedVsPlayer(m, now, targetRoot)
	local ranged = m.Cfg.Ranged
	local pos = m.Root.Position
	local targetPos = targetRoot.Position
	local inRange = (targetPos - pos).Magnitude <= ranged.Range
	local canShoot = inRange and hasLineOfSight(eyePosition(m), targetPos)
	local ready = now >= m.NextAttack

	local cover = currentCover(m, now, targetPos)
	if cover then
		m.BlindSince = nil
		local hide, peek = MonsterNav.CoverSpots(cover.Box, targetPos, cover.Sign, pos.Y)
		if now >= cover.Deadline then
			abandonCover(m, now)
		elseif ready then
			if flat(peek - pos).Magnitude > 2 then
				MonsterNav.MoveTo(m, peek, now)
				return
			elseif canShoot then
				cover.Deadline = now + Config.AI.CoverGiveUpTime + ranged.AimTime + ranged.Cooldown
				startAiming(m, now, m.Target, targetPos)
				return
			end
			abandonCover(m, now) -- โผล่แล้วยังยิงไม่ได้
		else
			if flat(hide - pos).Magnitude > 1.5 then
				MonsterNav.MoveTo(m, hide, now)
			else
				cover.Deadline = now + Config.AI.CoverGiveUpTime + ranged.Cooldown
				stop(m)
				face(m, targetPos, ranged.BodyYaw)
			end
			return
		end
	end

	if canShoot then
		m.BlindSince = nil
		if ready then
			startAiming(m, now, m.Target, targetPos)
		else
			stop(m) -- กำลังบรรจุ
			face(m, targetPos, ranged.BodyYaw)
		end
		return
	end

	if MonsterNav.IsElevated(targetPos) and not MonsterNav.IsElevated(pos) then
		local toMonster = flat(pos - targetPos)
		local arrived = toMonster.Magnitude <= Config.AI.ElevatedStandOff + 2
		local moving = true
		if arrived then
			stop(m)
			face(m, targetPos, ranged.BodyYaw)
		else
			local standOff = Vector3.new(targetPos.X, pos.Y, targetPos.Z) + toMonster.Unit * Config.AI.ElevatedStandOff
			moving = MonsterNav.MoveTo(m, standOff, now)
		end
		-- เข้ามาถึงระยะแล้วแต่ยังยิงคนบนกำแพงไม่ได้นานเกินไป (หลบหลังเชิงเทิน/เดินไปไม่ถึง) -> เลิกสนใจชั่วคราว กลับไปหาฐาน
		if inRange or arrived or not moving then
			m.BlindSince = m.BlindSince or now
			if now - m.BlindSince >= Config.AI.BlindGiveUpTime then
				m.IgnorePlayer, m.IgnoreUntil = m.Target, now + 6
				m.Target, m.BlindSince = nil, nil
			end
		else
			m.BlindSince = nil
		end
	else
		m.BlindSince = nil
		MonsterNav.MoveTo(m, targetPos, now) -- เข้าไปให้ถึงระยะ/มองเห็น
	end
end

local function updateRanged(m, now)
	local ranged = m.Cfg.Ranged
	local pos = m.Root.Position
	local eye = eyePosition(m)

	-- กำลังเล็งอยู่: หันตามเป้า แล้วลั่นเมื่อครบเวลา
	if m.AimUntil then
		local targetPos
		if m.AimPlayer then
			local char, _, root = PlayerService.GetTargetParts(m.AimPlayer)
			if not char then
				stopAiming(m) -- เป้าล้ม/หายไป
				return
			end
			targetPos = root.Position + Vector3.new(0, 0.5, 0)
		else
			targetPos = m.AimPos or BaseService.GetPosition() + Vector3.new(0, 7, 0)
		end
		face(m, targetPos, ranged.BodyYaw)
		m.Model:SetAttribute("AimAt", targetPos)
		if now >= m.AimUntil then
			stopAiming(m)
			m.NextAttack = now + ranged.Cooldown
			fire(m, targetPos)
		end
		return
	end

	-- เป้าหมายผู้เล่น: คนที่ตีตัวเอง หรือคนที่มองเห็นในรัศมีค้นหา (DetectRange)
	local detectRange = ranged.DetectRange or ranged.Range
	local targetRoot = validateTarget(m, math.max(Config.AI.LeashRange, detectRange))
	if not targetRoot then
		local bestDist
		for _, player in Players:GetPlayers() do
			local char, _, root = PlayerService.GetTargetParts(player)
			if char and not (m.IgnorePlayer == player and now < m.IgnoreUntil) then
				local dist = (root.Position - pos).Magnitude
				if dist <= detectRange and (not bestDist or dist < bestDist) and hasLineOfSight(eye, root.Position) then
					m.Target, targetRoot, bestDist = player, root, dist
				end
			end
		end
	end

	if targetRoot then
		updateRangedVsPlayer(m, now, targetRoot)
		return
	end
	m.Cover = nil

	-- ประตูปิดกั้นอยู่: ยิงประตูแทนฐาน
	if GateService.Separates(pos, BaseService.GetPosition()) then
		local target = GateService.FacePoint(pos, Config.Gate.FloorY + 6)
		if flat(target - pos).Magnitude <= ranged.BaseRange then
			if now >= m.NextAttack then
				startAiming(m, now, nil, target)
			else
				stop(m)
			end
		else
			moveTowardGate(m, now, ranged.BaseRange - 6, 20)
		end
		return
	end

	-- เป้าหลัก = ฐาน: เข้ามาในระยะแล้วยืนยิง
	local dist = distanceToBase(m)
	if dist and dist <= ranged.BaseRange then
		if now >= m.NextAttack then
			startAiming(m, now, nil, BaseService.GetPosition() + Vector3.new(0, 7, 0))
		else
			stop(m)
		end
	else
		moveTowardBase(m, now)
	end
end

----------------------------------------------------------------

local function update(m, now)
	if m.Dead or now < m.BusyUntil then
		return
	end
	if m.Cfg.Boss then
		updateBoss(m, now)
	elseif m.Cfg.Ranged then
		updateRanged(m, now)
	elseif m.Cfg.Healer then
		updateHealer(m, now)
	elseif m.Cfg.Bomber then
		updateBomber(m, now)
	else
		updateMelee(m, now)
	end
end

function MonsterService.Init()
	-- AttackTelegraph(RemoteEvent -> client): (CFrame ของ root, รัศมี, มุมกวาด, วินาทีถึงจังหวะโดน)
	local telegraph = Remotes:FindFirstChild("AttackTelegraph") or Instance.new("RemoteEvent")
	telegraph.Name = "AttackTelegraph"
	telegraph.Parent = Remotes
	-- MonsterHealed(RemoteEvent -> client): (โมเดลตัวฮีล, { {โมเดลที่ได้ฮีล, จำนวน}, ... }, รัศมีฮีล)
	local healed = Remotes:FindFirstChild("MonsterHealed") or Instance.new("RemoteEvent")
	healed.Name = "MonsterHealed"
	healed.Parent = Remotes
	-- MonsterBlocked(RemoteEvent -> client): (โมเดลที่ใช้โล่กันได้) — ประกายน้ำแข็ง + เสียง (Client/BlockFx)
	local blocked = Remotes:FindFirstChild("MonsterBlocked") or Instance.new("RemoteEvent")
	blocked.Name = "MonsterBlocked"
	blocked.Parent = Remotes
	-- LineTelegraph(RemoteEvent -> client): (CFrame จุดเริ่ม+ทิศ, ยาว, กว้าง, วินาทีถึงจังหวะโดน)
	local line = Remotes:FindFirstChild("LineTelegraph") or Instance.new("RemoteEvent")
	line.Name = "LineTelegraph"
	line.Parent = Remotes
	-- FireEffect(RemoteEvent -> client): ("Explosion", จุด, รัศมี) | ("Line", CFrame, ยาว, กว้าง) | ("Puff", จุด) — Client/EmberFx
	local fireEffect = Remotes:FindFirstChild("FireEffect") or Instance.new("RemoteEvent")
	fireEffect.Name = "FireEffect"
	fireEffect.Parent = Remotes

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < Config.AI.TickRate then
			return
		end
		accumulator = 0
		local now = os.clock()
		-- snapshot: Boss อาจ spawn ลูกน้องระหว่างวน
		local list = {}
		for _, m in active do
			table.insert(list, m)
		end
		for _, m in list do
			local ok, err = pcall(update, m, now)
			if not ok then
				warn("[MonsterService] AI error (" .. m.Kind .. "):", err)
			end
		end
		updatePickups(now)
	end)
end

return MonsterService
