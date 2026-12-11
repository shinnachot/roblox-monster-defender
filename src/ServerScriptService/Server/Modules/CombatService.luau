-- CombatService: รับคำสั่งต่อสู้จาก client แล้วตรวจสอบ + คิดดาเมจฝั่ง server ทั้งหมด
-- client ทำแค่ animation/เสียง/เอฟเฟกต์ของตัวเอง (GDD ข้อ 0: server-authoritative)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = ReplicatedStorage.Remotes
local CollectionService = game:GetService("CollectionService")

-- หุ่นฝึกใน Lobby (tag "TrainingDummy"): โดนได้ไม่จำกัด แสดงตัวเลข damage เหมือน monster
local function dummyFromPart(part)
	local node = part
	while node and node ~= workspace do
		if CollectionService:HasTag(node, "TrainingDummy") then
			return node
		end
		node = node.Parent
	end
	return nil
end

local function hitDummy(player, dummy, amount, isHead, position, weapon)
	Remotes.DamageDealt:FireClient(player, position, amount, isHead, weapon)
	-- ส่ายเล็กน้อยให้รู้ว่าโดน
	dummy:SetAttribute("HitAt", workspace:GetServerTimeNow())
end

local PlayerService = require(script.Parent.PlayerService)
local MonsterService = require(script.Parent.MonsterService)

local CombatService = {}

local SWING_TOLERANCE = 0.15 -- เผื่อ latency
local ROLL_TOLERANCE = 0.2

-- ลูกธนู: client เห็น monster ช้ากว่า server ~0.2 วิ (ห่าง ~2 studs ตอนเดิน) — ยิงจากบนกำแพงลงมาจึงพลาดบ่อย
-- client จึงแจ้งตอนลูกธนูที่เห็นบนจอโดน monster (ArrowHit) แล้ว server ตรวจว่าสมเหตุสมผลก่อนคิดดาเมจ:
-- จุดที่โดนต้องอยู่บนวิถีลูกธนูจริง และใกล้ตำแหน่ง monster ฝั่ง server พอ (เผื่อระยะที่เดินได้ใน ~0.35 วิ)
-- ลูกธนูแต่ละดอกทำดาเมจได้ครั้งเดียว ไม่ว่าจะมาจากการจำลองฝั่ง server หรือจาก client
local HIT_PATH_TOLERANCE = 4 -- studs: จุดที่ client แจ้ง ห่างจากวิถีจริงได้ไม่เกินนี้
local HIT_LAG_SECONDS = 0.35 -- เผื่อระยะที่ monster เดินได้ระหว่างที่ภาพฝั่ง client ตามหลัง
local HIT_MARGIN = 2.5 -- studs
local SHOT_CLAIM_GRACE = 1.5 -- วินาทีหลังลูกธนูฝั่ง server จบ ที่ยังรับการแจ้งจาก client

local shots = {} -- [Player] = { [shotId] = shot }

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function isUnitVector(v)
	return typeof(v) == "Vector3" and v == v and math.abs(v.Magnitude - 1) < 0.01
end

-- ทำดาเมจ monster + ส่งตัวเลขให้คนตี; toAttacker = ทิศจาก monster ไปหาที่มาของการโจมตี (ใช้ตรวจโล่)
local function strikeMonster(player, model, amount, toAttacker, isRanged, position, isHead, weaponName)
	local dealt, blocked = MonsterService.ResolveHit(model, amount, toAttacker, isRanged)
	if MonsterService.Damage(model, dealt, player) then
		Remotes.DamageDealt:FireClient(player, position, dealt, isHead and not blocked, weaponName, blocked)
	end
end

---------------------------------------------------------------- อาวุธประชิด (ดาบ / หอก)

-- เป้าที่ตำแหน่ง pos (รัศมีลำตัว radius) อยู่ในพื้นที่โจมตีของท่านี้ไหม
--   ดาบ: มุมกวาด ArcDegrees ในระยะ Range
--   หอก (มี Width): กล่องแคบยาวตามทิศที่หัน — โดนทุกตัวที่อยู่ในแนวแทง
local function inMeleeArea(cfg, range, origin, look, pos, radius)
	local offset = pos - origin
	if math.abs(offset.Y) > 8 then
		return false
	end
	local to = flat(offset)
	local dist = to.Magnitude
	if dist < 2.5 + radius then
		return true -- ชิดตัว: โดนเสมอ
	end
	if cfg.Width then
		local along = to:Dot(look)
		local side = math.abs(to:Dot(Vector3.new(-look.Z, 0, look.X)))
		return along > 0 and along <= range - 1 + radius and side <= cfg.Width + radius
	end
	return dist <= range - 1 + radius and to.Unit:Dot(look) >= math.cos(math.rad(cfg.ArcDegrees / 2))
end

local function meleeHit(player, weaponName, seg)
	local char, _, root = PlayerService.GetCharacterParts(player)
	local st = PlayerService.GetState(player)
	if not char or not st or st.Equipped ~= weaponName then
		return
	end
	local cfg = Config.Weapons[weaponName]
	local damage = math.round(seg.Damage * PlayerService.DamageBonus(player, weaponName)) -- โบนัสอัพเกรด +3%/เลเวล
	local range = seg.Range or cfg.Range
	local origin = root.Position
	local look = flat(root.CFrame.LookVector).Unit

	local hits = {}
	for model, m in MonsterService.GetActive() do
		-- ระยะวัดถึงผิวลำตัว (monster ตัวใหญ่มีรัศมีมากกว่า)
		if inMeleeArea(cfg, range, origin, look, m.Root.Position, m.Radius or 1) then
			table.insert(hits, model)
		end
	end
	for _, dummy in CollectionService:GetTagged("TrainingDummy") do
		local body = dummy.PrimaryPart
		if body and inMeleeArea(cfg, range, origin, look, body.Position, dummy:GetAttribute("Radius") or 1) then
			hitDummy(player, dummy, damage, false, body.Position + Vector3.new(0, 3, 0), weaponName)
		end
	end
	for _, model in hits do
		local head = model:FindFirstChild("Head")
		local numberPos = (head and head.Position or model:GetPivot().Position) + Vector3.new(0, 1.5, 0)
		strikeMonster(player, model, damage, origin - model:GetPivot().Position, false, numberPos, false, weaponName)
	end
end

-- Remote SwordSwing ใช้กับอาวุธประชิดทุกชิ้น (ชื่อเดิมจากตอนมีแต่ดาบ)
local function onMeleeSwing(player, comboIndex)
	local st = PlayerService.GetState(player)
	local weaponName = st and st.Equipped
	local cfg = weaponName and Config.Weapons[weaponName]
	if not cfg or cfg.Kind ~= "Melee" or st.Blocking or st.ChargeStart or not PlayerService.GetCharacterParts(player) then
		return -- ยกโล่/ชาร์จอยู่ฟันไม่ได้
	end
	local now = os.clock()
	if now < st.NextSwing - SWING_TOLERANCE then
		return -- กดเร็วกว่าคูลดาวน์
	end
	local index = 1
	if typeof(comboIndex) == "number" and comboIndex == st.ComboIndex + 1 and cfg.Combo[comboIndex]
		and now - st.LastSwingEnd <= cfg.ComboReset + 0.3 then
		index = comboIndex
	end
	local seg = cfg.Combo[index]
	local hitDelay, duration = Config.SegmentTiming(seg)
	st.ComboIndex = index
	st.NextSwing = now + duration * 0.8
	st.LastSwingEnd = now + duration
	st.SwingCount = (st.SwingCount or 0) + 1
	-- ให้ client อื่นเปิดแสงตามอาวุธของผู้เล่นคนนี้ ("ท่า:ลำดับ" — ลำดับทำให้ค่าเปลี่ยนทุกครั้งที่ฟัน)
	player:SetAttribute("MeleeSwing", index .. ":" .. st.SwingCount)
	task.delay(hitDelay, meleeHit, player, weaponName, seg)
end

---------------------------------------------------------------- ท่ารอง: ชาร์จพุ่งแทง (หอก)

local CHARGE_TOLERANCE = 0.25 -- เผื่อ latency ตอนปล่อยปุ่ม

local function specialCfg(st)
	local cfg = st and st.Equipped and Config.Weapons[st.Equipped]
	return cfg and cfg.Special
end

-- ทุกอย่างที่อยู่ในแนวพุ่ง: กล่องยาว length กว้าง ±width จาก origin ตามทิศ dir
-- คืน { target, along } เรียงตามระยะ — ดาเมจเกิดตอนตัวผู้เล่นพุ่งไปถึง
local function dashTargets(origin, dir, length, width)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local found = {}
	local function check(target, pos, radius, isDummy)
		local offset = pos - origin
		if math.abs(offset.Y) > 8 then
			return
		end
		local to = flat(offset)
		local along = to:Dot(dir)
		if along > -radius and along <= length + radius and math.abs(to:Dot(side)) <= width + radius then
			table.insert(found, { Target = target, Along = math.max(along, 0), Dummy = isDummy })
		end
	end
	for model, m in MonsterService.GetActive() do
		check(model, m.Root.Position, m.Radius or 1, false)
	end
	for _, dummy in CollectionService:GetTagged("TrainingDummy") do
		if dummy.PrimaryPart then
			check(dummy, dummy.PrimaryPart.Position, dummy:GetAttribute("Radius") or 1, true)
		end
	end
	return found
end

local function onSpecial(player, action, direction)
	local st = PlayerService.GetState(player)
	local special = specialCfg(st)
	if not special or special.Kind ~= "ChargeDash" then
		return
	end
	local now = os.clock()
	if action == "Start" then
		local _, _, root = PlayerService.GetCharacterParts(player)
		if root and not st.Blocking and now >= (st.SpecialReadyAt or 0) - CHARGE_TOLERANCE then
			st.ChargeStart = now
		end
	elseif action == "Cancel" then
		st.ChargeStart = nil
	elseif action == "Release" then
		local start = st.ChargeStart
		st.ChargeStart = nil
		local char, _, root = PlayerService.GetCharacterParts(player)
		if not start or not char or now - start < special.ChargeTime - CHARGE_TOLERANCE or not isUnitVector(direction) then
			return
		end
		local dir = flat(direction)
		if dir.Magnitude < 0.5 then
			return
		end
		dir = dir.Unit
		st.SpecialReadyAt = now + special.Cooldown
		st.SwingCount = (st.SwingCount or 0) + 1
		-- ให้ client อื่นเล่นท่าพุ่ง + แสงสีทองของผู้เล่นคนนี้
		player:SetAttribute("SpecialDash", st.SwingCount)

		-- ระยะพุ่งจริงหยุดที่กำแพง (เหมือนฝั่ง client)
		local origin = root.Position
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { char, workspace:FindFirstChild("Monsters") }
		local wall = workspace:Raycast(origin, dir * special.Distance, params)
		local distance = wall and math.max(wall.Distance - 1.5, 0) or special.Distance
		local weaponName = st.Equipped
		local damage = math.round(special.Damage * PlayerService.DamageBonus(player, weaponName))
		for _, hit in dashTargets(origin, dir, distance + special.Reach, special.Width) do
			-- ดาเมจเกิดตอนพุ่งไปถึงตัวนั้น (ตัวละ 1 ครั้ง)
			local delay = math.clamp(hit.Along / math.max(distance, 1), 0, 1) * special.Duration
			task.delay(delay, function()
				local target = hit.Target
				if not target.Parent then
					return
				end
				if hit.Dummy then
					local body = target.PrimaryPart
					if body then
						hitDummy(player, target, damage, false, body.Position + Vector3.new(0, 3, 0), weaponName)
					end
					return
				end
				local head = target:FindFirstChild("Head")
				local numberPos = (head and head.Position or target:GetPivot().Position) + Vector3.new(0, 1.5, 0)
				strikeMonster(player, target, damage, -dir, false, numberPos, false, weaponName)
			end)
		end
	end
end

---------------------------------------------------------------- ธนู

local function onBowDrawStart(player)
	local st = PlayerService.GetState(player)
	if not st or st.Equipped ~= "Bow" or not PlayerService.GetCharacterParts(player) then
		return
	end
	if (player:GetAttribute("Arrows") or 0) <= 0 then
		return
	end
	PlayerService.SetDrawStart(player, os.clock())
end

local function onBowCancel(player)
	local st = PlayerService.GetState(player)
	if st then
		PlayerService.SetDrawStart(player, nil)
	end
end

-- มุมเงยตอนง้าง (เรเดียน) ส่งต่อให้ client อื่นจัดท่าแขนตาม
local function onBowAimPitch(player, pitch)
	local st = PlayerService.GetState(player)
	if not st or not st.DrawStart or type(pitch) ~= "number" or pitch ~= pitch then
		return
	end
	player:SetAttribute("BowPitch", math.clamp(pitch, -1.4, 1.4))
end

-- ทำดาเมจจากลูกธนู 1 ดอก (ครั้งเดียวต่อดอก)
local function applyArrowHit(player, shot, model, isHead, position)
	if shot.Done then
		return
	end
	shot.Done = true
	local amount = math.round(shot.Damage * (isHead and Config.HeadshotMultiplier or 1))
	strikeMonster(player, model, amount, -shot.Velocity, true, position + Vector3.new(0, 1, 0), isHead, shot.Weapon)
end

local function isHeadPart(part)
	return part.Name == "Head" or part:FindFirstAncestorWhichIsA("Accessory") ~= nil
end

local function simulateArrow(player, shot)
	local origin, velocity = shot.Origin, shot.Velocity
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character) -- ไม่มี friendly fire
		end
	end
	params.FilterDescendantsInstances = ignore

	local gravity = Vector3.new(0, -shot.Gravity, 0)
	local pos, vel, elapsed = origin, velocity, 0
	while elapsed < shot.MaxFlightTime do
		local dt = RunService.Heartbeat:Wait()
		elapsed += dt
		local step = vel * dt + 0.5 * gravity * dt * dt
		local result = workspace:Raycast(pos, step, params)
		if result then
			local model = MonsterService.GetFromPart(result.Instance)
			if model then
				applyArrowHit(player, shot, model, isHeadPart(result.Instance), result.Position)
			else
				local dummy = dummyFromPart(result.Instance)
				if dummy and not shot.Done then
					shot.Done = true
					local isHead = result.Instance.Name == "Head"
					local amount = math.round(shot.Damage * (isHead and Config.HeadshotMultiplier or 1))
					hitDummy(player, dummy, amount, isHead, result.Position + Vector3.new(0, 1, 0), shot.Weapon)
				end
			end
			break
		end
		pos += step
		vel += gravity * dt
	end
	-- เก็บไว้อีกครู่เผื่อ client แจ้งว่าโดน (ฝั่ง client เห็น monster ช้ากว่า)
	task.delay(SHOT_CLAIM_GRACE, function()
		local list = shots[player]
		if list and list[shot.Id] == shot then
			list[shot.Id] = nil
		end
	end)
end

-- client แจ้งว่าลูกธนูที่เห็นบนจอโดน monster: ตรวจวิถีและตำแหน่ง monster ฝั่ง server ก่อนคิดดาเมจ
local function onArrowHit(player, shotId, model, isHead, hitPosition)
	if type(shotId) ~= "number" or typeof(model) ~= "Instance" or typeof(hitPosition) ~= "Vector3" or hitPosition ~= hitPosition then
		return
	end
	local shot = shots[player] and shots[player][shotId]
	if not shot or shot.Done then
		return
	end
	local m = MonsterService.GetActive()[model]
	if not m or m.Dead then
		return
	end

	-- จุดที่โดนต้องอยู่บนวิถีจริงของลูกธนูดอกนี้
	local flatVelocity = flat(shot.Velocity)
	if flatVelocity.Magnitude < 1 then
		return
	end
	local t = flat(hitPosition - shot.Origin):Dot(flatVelocity.Unit) / flatVelocity.Magnitude
	if t < 0 or t > shot.MaxFlightTime then
		return
	end
	local expected = shot.Origin + shot.Velocity * t + Vector3.new(0, -0.5 * shot.Gravity * t * t, 0)
	if (expected - hitPosition).Magnitude > HIT_PATH_TOLERANCE then
		return
	end

	-- และใกล้ตัว monster ฝั่ง server พอ (เผื่อระยะที่เดินได้ระหว่างที่ภาพฝั่ง client ตามหลัง)
	local _, size = model:GetBoundingBox()
	local root = m.Root.Position
	local reach = math.max(size.X, size.Z) / 2 + m.Cfg.WalkSpeed * HIT_LAG_SECONDS + HIT_MARGIN
	if flat(hitPosition - root).Magnitude > reach or math.abs(hitPosition.Y - root.Y) > size.Y / 2 + HIT_MARGIN then
		return
	end

	-- โดนหัว: จุดที่โดนต้องสูงระดับหัวด้วย (monster เดินบนพื้น ความสูงจึงไม่คลาดตาม lag)
	if isHead == true then
		local head = model:FindFirstChild("Head")
		isHead = head ~= nil and hitPosition.Y >= head.Position.Y - head.Size.Y / 2 - 0.75
	else
		isHead = false
	end
	applyArrowHit(player, shot, model, isHead, hitPosition)
end

-- ปล่อยลูกธนู/ลูกหน้าไม้ 1 ดอก: ลงทะเบียน shot (ให้ client แจ้งโดนได้) แล้วจำลองวิถีฝั่ง server
local function launchShot(player, weaponName, cfg, origin, velocity, damage, shotId)
	local shot = {
		Id = type(shotId) == "number" and shotId or -1, Weapon = weaponName, Origin = origin, Velocity = velocity,
		Damage = damage, Gravity = cfg.Gravity, MaxFlightTime = cfg.MaxFlightTime, Done = false,
	}
	shots[player] = shots[player] or {}
	shots[player][shot.Id] = shot
	Remotes.ArrowFired:FireAllClients(player.UserId, origin, velocity, cfg.Gravity)
	task.spawn(simulateArrow, player, shot)
end

-- หน้าไม้: ยิงทันที (ไม่ต้องง้าง) แล้วต้องรอบรรจุ ReloadTime ก่อนนัดต่อไป
local function fireCrossbow(player, st, char, direction, shotId)
	local cfg = Config.Weapons.Crossbow
	local now = os.clock()
	if now < (st.NextShot or 0) - SWING_TOLERANCE or not isUnitVector(direction) then
		return
	end
	local arrows = player:GetAttribute("Arrows") or 0
	local head = char:FindFirstChild("Head")
	if arrows <= 0 or not head then
		return
	end
	st.NextShot = now + cfg.ReloadTime
	if PlayerService.InMatch(player) then
		player:SetAttribute("Arrows", arrows - 1) -- ใน Lobby ยิงได้ไม่จำกัด
	end
	local damage = cfg.Damage * PlayerService.DamageBonus(player, "Crossbow")
	launchShot(player, "Crossbow", cfg, head.Position + direction * 1.5, direction * cfg.Speed, damage, shotId)
end

-- Remote BowFire ใช้ทั้งธนู (ปล่อยหลังง้าง) และหน้าไม้ (ยิงทันที)
local function onBowFire(player, direction, shotId)
	local st = PlayerService.GetState(player)
	local char = PlayerService.GetCharacterParts(player)
	if st and char and st.Equipped == "Crossbow" then
		fireCrossbow(player, st, char, direction, shotId)
		return
	end
	if not st or not char or st.Equipped ~= "Bow" or not st.DrawStart then
		return
	end
	local drawStart = st.DrawStart
	PlayerService.SetDrawStart(player, nil)
	if not isUnitVector(direction) then
		return
	end
	local arrows = player:GetAttribute("Arrows") or 0
	if arrows <= 0 then
		return
	end
	local cfg = Config.Weapons.Bow
	local charge = math.clamp((os.clock() - drawStart) / cfg.ChargeTime, 0, 1)
	if charge < cfg.MinCharge then
		return
	end
	local head = char:FindFirstChild("Head")
	if not head then
		return
	end
	if PlayerService.InMatch(player) then
		player:SetAttribute("Arrows", arrows - 1) -- ใน Lobby ยิงได้ไม่จำกัด
	end

	-- ยิ่งง้างนานยิ่งแรงและบินไกล
	local speed = cfg.MinSpeed + (cfg.MaxSpeed - cfg.MinSpeed) * charge
	local damage = (cfg.MinDamage + (cfg.MaxDamage - cfg.MinDamage) * charge) * PlayerService.DamageBonus(player, "Bow")
	launchShot(player, "Bow", cfg, head.Position + direction * 1.5, direction * speed, damage, shotId)
end

---------------------------------------------------------------- กลิ้งหลบ

local function onRoll(player)
	local st = PlayerService.GetState(player)
	if not st or not PlayerService.GetCharacterParts(player) then
		return
	end
	local now = os.clock()
	if now - st.LastRoll < Config.Roll.Cooldown - ROLL_TOLERANCE then
		return
	end
	st.LastRoll = now
	st.IFrameUntil = now + Config.Roll.IFrame
	st.ChargeStart = nil -- กลิ้ง = ยกเลิกการชาร์จ
	PlayerService.SetDrawStart(player, nil)
	PlayerService.SetBlocking(player, false)
end

function CombatService.Init()
	Remotes.Equip.OnServerEvent:Connect(PlayerService.Equip)
	Remotes.SwordSwing.OnServerEvent:Connect(onMeleeSwing)
	Remotes.BowDrawStart.OnServerEvent:Connect(onBowDrawStart)
	Remotes.BowCancel.OnServerEvent:Connect(onBowCancel)
	Remotes.BowFire.OnServerEvent:Connect(onBowFire)
	local aimPitch = Remotes:FindFirstChild("BowAimPitch") or Instance.new("UnreliableRemoteEvent")
	aimPitch.Name = "BowAimPitch"
	aimPitch.Parent = Remotes
	aimPitch.OnServerEvent:Connect(onBowAimPitch)
	Remotes.ArrowHit.OnServerEvent:Connect(onArrowHit)
	Players.PlayerRemoving:Connect(function(player)
		shots[player] = nil
	end)
	Remotes.Roll.OnServerEvent:Connect(onRoll)
	local special = Remotes:FindFirstChild("WeaponSpecial") or Instance.new("RemoteEvent")
	special.Name = "WeaponSpecial"
	special.Parent = Remotes
	special.OnServerEvent:Connect(onSpecial)
end

return CombatService
