-- GameConfig: ค่าสมดุลเริ่มต้นทั้งหมด (GDD ข้อ 0)
-- ค่าในไฟล์นี้คือ default — Experience Configs (ConfigService) key "Balance" ทับได้โดยไม่ต้อง publish (ดูท้ายไฟล์)
-- เวลาใน Anim (Start/Hit/Hold/End) คือวินาทีในคลิป animation ที่สร้างจาก generate_animation
-- (คลิปยาว 3-6 วิ จึงเล่นเฉพาะช่วงที่เป็นท่าจริง แล้วเร่งด้วย Speed)
-- ท่าฟันของอาวุธระยะประชิดแบ่ง 3 ช่วง (ดู SegmentTiming): เงื้อ (Speed) -> ฟาดเร็ว Strike..StrikeEnd (StrikeSpeed)
-- -> ดึงกลับ (RecoverSpeed); แสงตามดาบเปิดเฉพาะช่วงฟาด
-- กฎของเกม: อาวุธระยะประชิดทุกชิ้นต้องฟาดเร็วและมีแสงตามอาวุธ (ใส่ Strike* ในท่า + Trail ในอาวุธ)

local Config = {}

Config.Player = {
	MaxHP = 100,
	RespawnTime = 5,
}

Config.Roll = {
	Distance = 14, -- studs
	Duration = 0.45,
	IFrame = 0.3,
	Cooldown = 3,
	Anim = { Name = "Roll", Start = 0.8, End = 2.6 },
}

Config.HeadshotMultiplier = 1.5

Config.Base = {
	MaxHP = 1000,
	AttackRadius = 9, -- monster หยุดตีฐานเมื่อเข้าใกล้ศูนย์กลางคริสตัลในระยะนี้
}

Config.Weapons = {
	Sword = {
		Slot = 1,
		Kind = "Melee",
		Hand = "Right",
		Range = 9.5, -- ดาบยาวขึ้น 1.3 เท่า (โมเดลใน Assets ถูก scale แล้ว)
		ArcDegrees = 140, -- ท่าฟันกวาดกว้างขึ้น
		ComboReset = 0.9, -- เว้นนานกว่านี้หลังจบจังหวะ = เริ่มคอมโบใหม่
		Combo = {
			-- ท่าฟันจัดด้วยโค้ด (Client/SlashPose + Config.SlashPoses) — เวลาเป็นวินาทีจริง:
			-- เงื้อ (Windup) -> ฟาด (Strike, แสงเปิด) -> ค้าง/คืนท่า (Recover); ดาเมจเกิดที่ HitAt ของช่วงฟาด
			-- คอมโบครบ 3 ท่า ~1.0 วิ; ดาเมจ 12/12/20 ให้ DPS ใกล้เคียงตอนท่ายังช้า
			{ Pose = "ForehandDown", Windup = 0.1, Strike = 0.1, Recover = 0.13, HitAt = 0.6, Damage = 12 },
			{ Pose = "BackhandRise", Windup = 0.09, Strike = 0.1, Recover = 0.12, HitAt = 0.6, Damage = 12 },
			{ Pose = "WideSweep", Windup = 0.17, Strike = 0.12, Recover = 0.2, HitAt = 0.6, Damage = 20 },
		},
		-- แสงตามดาบ: จุดโคน/ปลายใบดาบตามแกน Y ของ Grip (studs) — สี/ความยาวใช้ Config.MeleeTrail
		Trail = { Base = 1.15, Tip = 5.8 },
		-- โล่มือซ้าย: กดค้างคลิกขวาเพื่อยกโล่ — เดินช้า ฟันไม่ได้ ลดดาเมจที่โดนจากด้านหน้า
		Shield = {
			Model = "Shield",
			Hand = "Left", -- ติดที่ท่อนแขนล่างซ้าย (LeftLowerArm)
			BlockReduction = 0.3, -- กันได้ 30% ของดาเมจ (โดน 70%)
			ArcDegrees = 180, -- กันได้เฉพาะการโจมตีจากด้านหน้าในมุมนี้
			WalkSpeed = 8,
		},
	},
	-- หอก: แทงตรงระยะไกล โดนทุกตัวที่อยู่ในแนวแทง (กล่องยาวแคบ) ไม่มีโล่
	-- คอมโบ: แทงระดับเอว -> แทงจากเหนือไหล่ -> พุ่งแทง (ตัวพุ่งไปข้างหน้า Lunge studs, ระยะไกลขึ้น)
	Spear = {
		Kind = "Melee",
		Hand = "Right",
		Range = 12.5, -- studs จากตัวผู้เล่นถึงสุดแนวแทง (วัดถึงผิวลำตัว monster)
		Width = 2.5, -- ครึ่งความกว้างของแนวแทง (studs) — ใช้กล่องแทนมุมกวาดแบบดาบ
		ComboReset = 0.9,
		Combo = {
			{ Pose = "Thrust", Windup = 0.12, Strike = 0.09, Recover = 0.16, HitAt = 0.7, Damage = 14 },
			{ Pose = "HighThrust", Windup = 0.12, Strike = 0.09, Recover = 0.16, HitAt = 0.7, Damage = 14 },
			{ Pose = "Thrust", Windup = 0.15, Strike = 0.1, Recover = 0.2, HitAt = 0.7, Damage = 18 },
		},
		Trail = { Base = 4.5, Tip = 6.1 }, -- เฉพาะหัวหอก
		-- ท่ารอง (คลิกขวา / ปุ่ม Charge บนมือถือ): กดค้างชาร์จ ChargeTime วินาที แล้วปล่อยปุ่มเพื่อพุ่งแทง
		--   ปล่อยก่อนเต็ม = ยกเลิก (ไม่เสียคูลดาวน์); เต็มแล้วถือค้างได้ไม่จำกัด
		--   พุ่ง Distance studs ใน Duration วินาที ทะลุทุกตัวในแนวกว้าง Width (ครึ่งความกว้าง) ตัวละตัวครั้งเดียว
		Special = {
			Kind = "ChargeDash",
			Label = "Charge", -- ข้อความปุ่มบนมือถือ
			ChargeTime = 2,
			WalkSpeed = 8, -- ระหว่างชาร์จ
			Distance = 18,
			Duration = 0.3,
			Width = 3,
			Reach = 4, -- ปลายหอกยื่นเลยจุดหยุด
			Damage = 60,
			Cooldown = 6,
			Pose = "LungeThrust",
		},
	},
	-- หน้าไม้: คลิกยิงทันที 1 ดอก (ไม่ต้องง้าง) แรงกว่าธนู วิถีราบกว่า แต่บรรจุใหม่ช้า — ใช้ลูกธนูชุดเดียวกับธนู
	-- กดค้างคลิกขวา = เล็งซูม (เดินช้าลง); ถือประทับบ่าด้วยสองมือ (Client/CrossbowPose)
	Crossbow = {
		Kind = "Crossbow",
		Hand = "Right",
		UsesArrows = true,
		Damage = 70,
		ReloadTime = 1.8, -- วินาทีหลังยิงจนยิงนัดต่อไปได้
		Speed = 230, -- studs/s
		Gravity = 25,
		MaxFlightTime = 5,
		AimWalkSpeed = 10,
	},
	Bow = {
		Slot = 2,
		Kind = "Bow",
		Hand = "Left",
		UsesArrows = true,
		-- ลูกธนูไม่ได้มากับธนู: ซื้อเป็นชุดใน loadout (Items.ExtraArrows)
		ChargeTime = 1.0, -- วินาทีจนง้างสุด
		MinCharge = 0.15, -- ง้างน้อยกว่านี้ = ยกเลิก ไม่เสียลูกธนู
		MinDamage = 12,
		MaxDamage = 45,
		-- ระยะยิงไกลสุดบนพื้นราบ = Speed^2 / Gravity (ง้างสุด ~1,000 studs, ง้างน้อยสุด ~230)
		-- client ยกมุมยิงชดเชยให้ลูกธนูไปตกที่จุดเล็ง (ดู BowAim)
		MinSpeed = 90, -- studs/s
		MaxSpeed = 190,
		Gravity = 35,
		MaxFlightTime = 6,
		DrawWalkSpeed = 8,
		-- ท่าง้างจัดด้วย IK ฝั่ง client (ดู BowAim) — ไม่ใช้คลิป animation
		DrawPose = {
			BodyYaw = 70, -- องศาที่ลำตัวหันข้าง (ไหล่ซ้ายนำเข้าหาเป้า)
			ArmReach = 2.0, -- ระยะจากไหล่ซ้ายถึงคันธนู
			Raise = 0.25, -- ยกเส้นลูกธนูขึ้นจากไหล่ให้ถึงระดับคาง
			StringRest = 0.5, -- มือขวาห่างคันธนูตอนยังไม่ดึง
			DrawLength = 1.9, -- ดึงสายถอยเพิ่มเมื่อง้างสุด
		},
	},
}

-- ท่าฟันของอาวุธระยะประชิด (จัดด้วยโค้ดใน Client/SlashPose) — keyframe: ท่าเตรียม, กลางวง, จบวง
-- Arm/Blade = { ขวา, ขึ้น, หน้า } ในพื้นที่ตัวละคร, Yaw = บิดเอว (องศา, บวก = ซ้าย)
-- อาวุธประชิดชิ้นใหม่ใช้ท่าเหล่านี้ซ้ำได้ หรือเพิ่มท่าใหม่ที่นี่
Config.SlashPoses = {
	-- ฟันเฉียงลง: ดาบชูขึ้นทางขวา -> ฟาดเฉียงผ่านหน้า -> จบต่ำทางซ้าย
	ForehandDown = {
		{ Arm = { 0.55, 0.8, 0.1 }, Blade = { 0.15, 1, -0.35 }, Yaw = -25 },
		{ Arm = { 0.2, 0.25, 1 }, Blade = { -0.55, 0.35, 0.75 }, Yaw = 0 },
		{ Arm = { -0.55, -0.35, 0.75 }, Blade = { -0.9, -0.35, -0.25 }, Yaw = 35 },
	},
	-- ฟันย้อนขึ้น: จากต่ำทางซ้าย -> กวาดผ่านหน้า -> จบสูงทางขวา
	BackhandRise = {
		{ Arm = { -0.6, -0.3, 0.7 }, Blade = { -0.85, -0.3, -0.4 }, Yaw = 35 },
		{ Arm = { 0.15, 0.1, 1 }, Blade = { 0.5, 0.35, 0.8 }, Yaw = 0 },
		{ Arm = { 0.7, 0.45, 0.45 }, Blade = { 0.55, 0.8, -0.25 }, Yaw = -30 },
	},
	-- ท่าปิด: ง้างไปด้านหลังขวา -> กวาดแนวราบกว้างระดับอก -> จบทางซ้าย
	WideSweep = {
		{ Arm = { 0.85, 0.25, -0.2 }, Blade = { 0.4, 0.15, -0.9 }, Yaw = -45 },
		{ Arm = { 0.1, 0.15, 1 }, Blade = { -0.6, 0.05, 0.8 }, Yaw = 0 },
		{ Arm = { -0.75, 0.1, 0.55 }, Blade = { -0.95, 0, -0.2 }, Yaw = 45 },
	},
	-- หอก: ดึงมือกลับข้างสะโพก หัวหอกชี้หน้า -> ดันแขนตรงไปข้างหน้า
	Thrust = {
		{ Arm = { 0.45, -0.55, -0.35 }, Blade = { 0.05, 0.05, 1 }, Yaw = -30 },
		{ Arm = { 0.3, -0.25, 0.6 }, Blade = { 0, 0.02, 1 }, Yaw = -5 },
		{ Arm = { 0.1, 0, 1 }, Blade = { -0.02, 0, 1 }, Yaw = 20 },
	},
	-- หอก: ยกเหนือไหล่ แล้วแทงเฉียงลงไปข้างหน้า
	HighThrust = {
		{ Arm = { 0.55, 0.6, -0.4 }, Blade = { 0.05, -0.1, 1 }, Yaw = -30 },
		{ Arm = { 0.3, 0.45, 0.6 }, Blade = { 0, -0.12, 1 }, Yaw = -5 },
		{ Arm = { 0.1, 0.25, 1 }, Blade = { 0, -0.18, 1 }, Yaw = 20 },
	},
	-- หอก: ง้างลึก บิดตัวมาก แล้วพุ่งแทงสุดแขน
	LungeThrust = {
		{ Arm = { 0.55, -0.45, -0.6 }, Blade = { 0.08, 0.05, 1 }, Yaw = -50 },
		{ Arm = { 0.3, -0.2, 0.7 }, Blade = { 0, 0.02, 1 }, Yaw = -10 },
		{ Arm = { 0.05, 0.02, 1 }, Blade = { -0.02, 0, 1 }, Yaw = 30 },
	},
}

-- แสงตามอาวุธระยะประชิด (ใช้ร่วมกันทุกชิ้น; อาวุธแต่ละชิ้น override สีได้ด้วย Trail.Color)
Config.MeleeTrail = {
	Color = { Color3.fromRGB(255, 214, 110), Color3.fromRGB(255, 160, 40) }, -- ทองเข้ม: ต้นแสง -> หาง
	EdgeColor = Color3.fromRGB(255, 244, 205), -- เส้นสว่างที่ขอบปลายดาบ
	Transparency = 0.25, -- ตอนเริ่ม (จางจนหายตามอายุ)
	Lifetime = 0.16,
	EdgeWidth = 0.35, -- ความกว้างเส้นขอบ (studs จากปลายดาบ)
	LightEmission = 0.6,
}

-- เกราะ: ค่าเกราะ (Durability) รับดาเมจก่อนทั้งหมด เกราะหมดแล้วจึงเริ่มลด HP
-- ไม่ฟื้นระหว่างด่าน; ได้เกราะใหม่ตอนเริ่มแมตช์ และตอน respawn ที่ฐาน (จบ wave โดยไม่มีใครชุบ)
-- Model = โมเดลใน Assets.Armors ที่สวมบนตัวละครตอนเกราะยังเหลือ (หลุดร่วงเมื่อเกราะหมด)
Config.Armors = {
	Leather = { Name = "Leather Armor", Durability = 25, Model = "LeatherArmor" },
	Chain = { Name = "Chain Armor", Model = "ChainArmor", Durability = 50 },
	Iron = { Name = "Iron Armor", Model = "IronArmor", Durability = 75 },
	LegendArmor = { Name = "Legendary Armor", Model = "LegendArmor", Durability = 100 },
}

---------------------------------------------------------------- Progression (เฟส 3, GDD ข้อ 3-5)

-- Rank ตาม EXP (เรียงจากต่ำไปสูง) — ตกแรงก์ไม่ได้
-- Icon = ไอคอนบนป้าย rank เหนือหัวผู้เล่น / กระดานอันดับ
Config.Ranks = {
	{ Id = "Bronze", Name = "Bronze", Icon = "🥉", MinExp = 0, Color = Color3.fromRGB(205, 127, 50) },
	{ Id = "Silver", Name = "Silver", Icon = "🥈", MinExp = 500, Color = Color3.fromRGB(200, 205, 215) },
	{ Id = "Gold", Name = "Gold", Icon = "🥇", MinExp = 1500, Color = Color3.fromRGB(255, 205, 60) },
	{ Id = "Platinum", Name = "Platinum", Icon = "💎", MinExp = 4000, Color = Color3.fromRGB(120, 225, 230) },
	{ Id = "Legend", Name = "Legend", Icon = "👑", MinExp = 10000, Color = Color3.fromRGB(200, 110, 255) },
}

-- ไอเท็มใน loadout: key = id ที่เก็บใน DataStore (ห้ามเปลี่ยนชื่อ key), Name = ข้อความที่แสดง
-- Kind: Weapon / Armor / Ammo / Consumable; Upgradable = สุ่มได้ชิ้นส่วนและอัพเกรดได้
-- Repeatable = ใส่ใน loadout ซ้ำได้หลายชิ้น; Order = ลำดับการ์ดในหน้า Loadout
-- Model = โมเดลใน Assets.Weapons (เกราะ: Assets.Armors) ที่แสดงบนการ์ด (ไม่มี = ใช้ Icon แทน), Desc = คำอธิบายสั้นบนการ์ด
-- TouchDesc = คำอธิบายแทน Desc บนจอสัมผัส (เมื่อ Desc พูดถึงปุ่มคีย์บอร์ด/เมาส์)
-- Available = false: ยังไม่มีระบบต่อสู้จริง — แสดงเป็น "เร็ว ๆ นี้" ใส่ loadout ไม่ได้
Config.Items = {
	-- ดาบมาคู่กับโล่เสมอ (ไม่มีโล่แยกใน loadout) — ดู Config.Weapons.Sword.Shield
	Sword = { Name = "Sword & Shield", Rank = "Bronze", Cost = 3, Kind = "Weapon", Upgradable = true, Order = 1, Model = "Sword", Desc = "3-hit combo, hold right-click to block", TouchDesc = "3-hit combo, hold the Shield button to block" },
	Bow = { Name = "Bow", Rank = "Bronze", Cost = 3, Kind = "Weapon", Upgradable = true, Order = 2, Model = "Bow", Desc = "Hold to draw, long range — comes with 1 arrow pack" },
	-- ลูกธนู: ใส่ได้เฉพาะเมื่อมีธนู และมีธนูต้องมีอย่างน้อย 1 ชุด (Progression.ValidateLoadout)
	ExtraArrows = { Name = "Arrows", Rank = "Bronze", Cost = 1, Kind = "Ammo", Repeatable = true, Arrows = 12, Order = 3, Model = "Arrow", Desc = "12 arrows per pack" },
	Potion = { Name = "Healing Potion", Model = "HealingPotion", Rank = "Bronze", Cost = 2, Kind = "Consumable", Charges = 2, Heal = 50, Order = 5, Icon = "🧪", Desc = "2 bottles, +50 HP each (F key)", TouchDesc = "2 bottles, +50 HP each (tap the potion slot to drink)" },
	Leather = { Name = "Leather Armor", Rank = "Bronze", Cost = 2, Kind = "Armor", Upgradable = true, Order = 6, Model = "LeatherArmor", Icon = "🦺", Desc = "Armor 25" },
	Spear = { Name = "Spear", Model = "Spear", Rank = "Silver", Cost = 4, Kind = "Weapon", Upgradable = true, Order = 7, Icon = "🔱", Desc = "Long-reach thrusts that pierce a line of enemies — hold right-click to charge a golden dash", TouchDesc = "Long-reach thrusts that pierce a line of enemies — hold Charge to charge a golden dash" },
	Chain = { Name = "Chain Armor", Model = "ChainArmor", Rank = "Silver", Cost = 4, Kind = "Armor", Upgradable = true, Order = 8, Icon = "⛓️", Desc = "Armor 50" },
	Crossbow = { Name = "Crossbow", Model = "Crossbow", Rank = "Gold", Cost = 4, Kind = "Weapon", Upgradable = true, Order = 9, Icon = "🏹", Desc = "Click to fire a heavy bolt, slow reload — hold right-click to aim. Uses arrow packs", TouchDesc = "Tap Shoot to fire a heavy bolt, slow reload. Uses arrow packs" },
	Hammer = { Name = "Warhammer", Model = "Warhammer", Rank = "Gold", Cost = 5, Kind = "Weapon", Upgradable = true, Order = 10, Icon = "🔨", Desc = "Heavy smash", Available = false },
	Musket = { Name = "Musket", Rank = "Platinum", Cost = 4, Kind = "Weapon", Upgradable = true, Order = 11, Model = "Musket", Desc = "Sniper, 3s reload", Available = false },
	Iron = { Name = "Iron Armor", Model = "IronArmor", Rank = "Platinum", Cost = 6, Kind = "Armor", Upgradable = true, Order = 12, Icon = "🛡️", Desc = "Armor 75" },
	LegendSword = { Name = "Legendary Sword", Model = "LegendSword", Rank = "Legend", Cost = 5, Kind = "Weapon", Upgradable = true, Order = 13, Icon = "⚔️", Desc = "", Available = false },
	LegendArmor = { Name = "Legendary Armor", Model = "LegendArmor", Rank = "Legend", Cost = 7, Kind = "Armor", Upgradable = true, Order = 14, Icon = "👑", Desc = "Armor 100" },
}

Config.Loadout = {
	Points = 12,
	MaxWeapons = 5, -- สลับอาวุธปุ่ม 1-5
	-- ชุดเริ่มต้นเมื่อยังไม่เคยจัด (12 แต้ม)
	Starter = { "Sword", "Bow", "ExtraArrows", "ExtraArrows", "Leather", "Potion" },
}

Config.Rewards = {
	-- EXP ต่อด่าน: ชนะ +10% (100 -> 110), แพ้โดนหักน้อยลง 10% (-40 -> -36) ให้ไต่ rank เร็วขึ้น
	Win = { Parts = { 3, 5 }, ExpPerStage = 110 },
	-- NoLossRanks: rank เริ่มต้นแพ้แล้วไม่เสีย EXP (ผู้เล่นใหม่ไม่ท้อ)
	Lose = { Parts = { 1, 2 }, ExpPerStage = -36, NoLossRanks = { "Bronze", "Silver" } },
	-- ชิ้นส่วนเพิ่ม 10% ทั้งแพ้และชนะ: จำนวนที่สุ่มได้ x1.1 แล้วปัดแบบสุ่ม (เฉลี่ยได้เพิ่ม 10% พอดี)
	PartsBonus = 0.1,
}

Config.Upgrade = {
	Costs = { 5, 8, 12, 16, 20 }, -- ชิ้นส่วนที่ใช้อัพเป็นเลเวล 1..5
	BonusPerLevel = 0.03, -- อาวุธ = ดาเมจ, เกราะ = ค่าเกราะ
}

Config.Monsters = {
	Goblin = {
		Template = "Goblin",
		Scale = 0.85,
		HP = 60,
		Damage = 10,
		BaseDamage = 10,
		WalkSpeed = 11,
		AttackRange = 5,
		AttackCooldown = 1.6,
		-- ใช้คลิปฟาดจากเหนือหัว (คลิป GoblinAttack ที่ generate ได้ขยับน้อยเกินไป) — เงื้อ 0.5 วิ ให้ผู้เล่นกลิ้งหลบทัน
		AttackAnim = { Name = "SwordSlash3", Start = 0.5, Hit = 1.25, End = 1.8, Speed = 1.5 },
		DeathAnim = { Name = "GoblinDeath", Start = 0.7, Hold = 2.3, Speed = 1.6 },
		AttackSound = "GoblinAttack",
		DeathSound = "GoblinDeath",
	},

	-- มองหาผู้เล่นในรัศมี 90 studs แล้วเดินเข้าไปยิงจากระยะ 65 studs, มีโอกาสดรอปลูกธนู (เริ่มเจอ stage 1 คลื่น 2)
	SkeletonArcher = {
		Template = "Skeleton",
		Scale = 1,
		HP = 50,
		BaseDamage = 8,
		WalkSpeed = 10,
		Weapon = { Model = "Bow", Hand = "Left" },
		Ranged = {
			Kind = "Bow", -- ท่าเล็ง + ชนิดกระสุนที่ client แสดง
			Damage = 8,
			Range = 65, -- ระยะยิงผู้เล่น
			DetectRange = 90, -- รัศมีมองหาผู้เล่น (เห็นแล้วเดินเข้าหาจนถึงระยะยิง; ไม่ใส่ = เท่ากับ Range)
			BaseRange = 28, -- ระยะที่หยุดยิงฐาน
			AimTime = 0.9, -- เล็งค้างก่อนยิง (ให้ผู้เล่นเห็นและหลบทัน)
			Cooldown = 2.6,
			Speed = 110,
			Gravity = 20,
			BodyYaw = 70,
		},
		Drop = { Chance = 0.35, Arrows = 3 },
		DeathAnim = { Name = "GoblinDeath", Start = 0.7, Hold = 2.3, Speed = 1.6 },
		AttackSound = "BowRelease",
		DeathSound = "GoblinDeath",
	},

	-- ช้า ถึก ทุบแรง ตีฐานแรง (เริ่มเจอ stage 3)
	OrcBrute = {
		Template = "Orc",
		Scale = 1.35,
		HP = 250,
		Damage = 25,
		BaseDamage = 40,
		WalkSpeed = 7,
		AttackRange = 7,
		AttackCooldown = 2.4,
		AttackAnim = { Name = "SwordSlash3", Start = 0.5, Hit = 1.25, End = 1.8, Speed = 1.0 },
		DeathAnim = { Name = "GoblinDeath", Start = 0.7, Hold = 2.3, Speed = 1.2 },
		AttackSound = "GoblinAttack",
		HitSound = "Slam",
		DeathSound = "GoblinDeath",
	},

	-- ยิงทีละนัด ระยะ 60 studs บรรจุ 3 วิ (เริ่มเจอ stage 4)
	GoblinMusketeer = {
		Template = "Goblin",
		Scale = 0.85,
		HP = 70,
		BaseDamage = 20,
		WalkSpeed = 10,
		Weapon = { Model = "Musket", Hand = "Right" },
		Ranged = {
			Kind = "Rifle",
			Damage = 20,
			Range = 60,
			BaseRange = 34,
			AimTime = 1.2,
			Cooldown = 3,
			Speed = 320,
			Gravity = 0,
			BodyYaw = 15,
		},
		DeathAnim = { Name = "GoblinDeath", Start = 0.7, Hold = 2.3, Speed = 1.6 },
		AttackSound = "MusketShot",
		DeathSound = "GoblinDeath",
	},

	-- Boss: wave 5 ทุก stage — HP x จำนวนผู้เล่น, แข็งขึ้นตาม stage
	-- ฟันกวาดเป็นวง + เรียกลูกน้อง, เลือกตีคนที่ทำดาเมจใส่ตัวเองมากที่สุด
	OrcWarlord = {
		Template = "Orc",
		Scale = 2.1,
		Boss = true,
		DisplayName = "Orc Warlord",
		HP = 1500,
		StageHPScale = 0.25, -- +25% ต่อ stage
		StageDamageScale = 0.15,
		Damage = 30,
		BaseDamage = 60,
		WalkSpeed = 9,
		AttackRange = 9,
		AttackCooldown = 3,
		-- Telegraph: วินาทีที่ยืนนิ่งโชว์พื้นที่โจมตีสีแดงก่อนเริ่มท่าฟัน (ให้ผู้เล่นมีเวลาหลบ)
		Sweep = { Radius = 14, ArcDegrees = 220, Telegraph = 0.8 },
		Summon = { Interval = 18, Kind = "Goblin", Count = 4 },
		Weapon = { Model = "Sword", Hand = "Right", Scale = 1.7 }, -- โมเดลดาบยาวขึ้น 1.3 เท่าแล้ว (1.7 x 1.3 ~ ขนาดเดิม 2.2)
		AttackAnim = { Name = "SwordSlash2", Start = 0.4, Hit = 0.8, End = 1.2, Speed = 0.6 },
		DeathAnim = { Name = "GoblinDeath", Start = 0.7, Hold = 2.3, Speed = 0.9 },
		AttackSound = "BossRoar",
		HitSound = "Slam",
		DeathSound = "BossRoar",
	},

	-- Dire Wolf (ด่าน 2): วิ่งเร็ว มาเป็นฝูง พุ่งเข้าฐาน — ไม่หยุดตีคนที่ขวางทาง หันมาตีเฉพาะคนที่ตีมัน
	-- โมเดลสี่ขา (rig เอง): ท่าวิ่ง/งับจัดด้วยโค้ดใน Client/QuadrupedPose, ล้มตะแคงตอนตาย
	DireWolf = {
		Template = "DireWolf",
		Scale = 1,
		HP = 40,
		Damage = 8,
		BaseDamage = 8,
		WalkSpeed = 20,
		AttackRange = 4,
		AttackCooldown = 1.0,
		Pack = { 3, 4 }, -- เกิดเป็นฝูงละ 3–4 ตัวใกล้กัน (นับรวมในจำนวนของ wave)
		IgnoreBlockers = true, -- ไม่ใช้กติกา "ผู้เล่นขวางทางข้างหน้า" (AI.AggroFrontRange)
		AttackAnim = { Pose = "Bite", Windup = 0.3, Strike = 0.12, Recover = 0.25, HitAt = 0.6 },
		AttackSound = "WolfSnarl",
		DeathSound = "WolfDeath",
	},

	-- ด่าน 3: ตัวฮีล เดินตามหลังกลุ่ม ยืนฮีลพวกเดียวกันรอบตัว ผู้เล่นต้องบุกเข้าไปเก็บก่อน
	-- ผู้เล่นเข้าใกล้ -> ถอยหนี, โดนตี -> ตีสวนด้วยไม้เท้า; ไม่เหลือพวกให้ฮีลแล้วค่อยเดินไปตีฐานเอง
	BogShaman = {
		Template = "Lizard",
		Scale = 0.85,
		DisplayName = "Bog Shaman",
		HP = 80,
		Damage = 6,
		BaseDamage = 6,
		WalkSpeed = 9,
		AttackRange = 5,
		AttackCooldown = 1.6,
		Weapon = { Model = "ShamanStaff", Hand = "Right" },
		Healer = {
			Interval = 4, -- ฮีลทุกกี่วินาที
			Amount = 25,
			Radius = 20, -- ฮีล monster ทุกตัวในรัศมีนี้ (ไม่ฮีลตัวเอง ไม่ฮีลบอส ไม่ฮีล Shaman ด้วยกัน)
			CastTime = 0.5, -- ยืนชูไม้เท้าค้างตอนฮีล
			FollowRange = 90, -- หาพวกที่อยู่หน้าสุดในระยะนี้แล้วเดินตามหลัง
			FollowDistance = 12, -- ยืนห่างหลังตัวหน้าสุดเท่านี้ (อยู่ในรัศมีฮีล)
			GateStandOff = 15, -- ประตูปิด: ไม่เข้าใกล้ประตูเกินนี้ (ตัวที่ฟันประตูยังอยู่ในรัศมีฮีล)
			FleeRange = 12, -- ผู้เล่นเข้ามาใกล้เท่านี้ -> ถอยหนี
			FleeDistance = 10,
		},
		AttackAnim = { Name = "SwordSlash3", Start = 0.5, Hit = 1.25, End = 1.8, Speed = 1.5 },
		DeathAnim = { Name = "GoblinDeath", Start = 0.7, Hold = 2.3, Speed = 1.6 },
		AttackSound = "ShamanHiss",
		HealSound = "ShamanHeal",
		DeathSound = "ShamanDeath",
	},

	-- ด่าน 4: ตัวถือโล่ กันด้านหน้า (ลูกธนูไม่เข้า ดาบเข้า 20%) ต้องอ้อมไปตีข้าง/หลัง
	-- หันโล่เข้าหาเป้าตลอด แต่หมุนตัวช้า (TurnSpeed) ผู้เล่นจึงวิ่งอ้อมได้ทัน — ตีได้เฉพาะคนที่อยู่ด้านหน้า
	FrostShieldbearer = {
		Template = "FrostGuard", -- โล่และหมวกติดมากับโมเดล
		Scale = 1.2,
		DisplayName = "Frost Shieldbearer",
		HP = 180,
		Damage = 18,
		BaseDamage = 20,
		WalkSpeed = 8,
		AttackRange = 6,
		AttackCooldown = 2.0,
		Weapon = { Model = "Warhammer", Hand = "Right", Scale = 0.75 },
		Shield = {
			Arc = 120, -- มุมด้านหน้าที่กันได้ (องศา)
			RangedBlock = 1, -- ลูกธนู/ลูกหน้าไม้: กันหมด
			MeleeBlock = 0.8, -- อาวุธประชิด: กัน 80%
			TurnSpeed = 90, -- องศาต่อวินาที
			AttackArc = 100, -- เป้าต้องอยู่ในมุมหน้านี้ถึงจะเริ่มตี/ตีโดน
		},
		AttackAnim = { Name = "SwordSlash3", Start = 0.5, Hit = 1.25, End = 1.8, Speed = 1.2 },
		DeathAnim = { Name = "GoblinDeath", Start = 0.7, Hold = 2.3, Speed = 1.3 },
		AttackSound = "FrostGuardAttack",
		HitSound = "Slam",
		DeathSound = "FrostGuardDeath",
	},

	-- Boss ด่าน 2: เร็วกว่า Warlord, HP เท่า Warlord ด่าน 1 — ค่าพลังของตัวเอง ไม่คูณตามด่าน
	-- ตะปบครึ่งวงหน้า + กระโดดตะครุบใส่ผู้เล่นบนพื้น (วงเตือนที่จุดลง) + หอนเรียก Dire Wolf
	WerewolfAlpha = {
		Template = "Werewolf",
		Scale = 1.9,
		Boss = true,
		DisplayName = "Werewolf Alpha",
		HP = 1500,
		Damage = 25,
		BaseDamage = 50,
		WalkSpeed = 14,
		AttackRange = 8,
		AttackCooldown = 2.5,
		-- เตือนรวม 0.6 วิ = ยืนโชว์วง 0.3 + ท่าง้างถึงจังหวะโดน 0.3
		Sweep = { Radius = 10, ArcDegrees = 150, Telegraph = 0.3 },
		-- กระโดดตะครุบ: เลือกผู้เล่นบนพื้นในระยะ MinRange..Range -> วงเตือนที่จุดลง Telegraph วิ -> ลอยไป AirTime วิ -> ดาเมจในวง
		Pounce = { Interval = 10, Range = 50, MinRange = 12, Radius = 10, Telegraph = 1.0, AirTime = 0.45, Height = 14, Damage = 35, Recover = 0.6 },
		Summon = { Interval = 20, Kind = "DireWolf", Count = 3, Sound = "WolfHowl", HowlTime = 1.4 },
		AttackAnim = { Name = "SwordSlash2", Start = 0.4, Hit = 0.8, End = 1.2, Speed = 1.33 },
		DeathAnim = { Name = "GoblinDeath", Start = 0.7, Hold = 2.3, Speed = 0.9 },
		AttackSound = "WerewolfRoar",
		HitSound = "Slam",
		DeathSound = "WolfHowl",
	},

	-- ด่าน 5: ตัวระเบิดพลีชีพ วิ่งเข้าหาผู้เล่น/ประตู/ฐาน หยุดเตือน (วงแดง + ตัวกระพริบ) แล้วระเบิด
	-- ฆ่าได้ก่อนเตือนจบ = ไม่ระเบิด; ระเบิดไม่ทำดาเมจใส่ monster ด้วยกัน
	EmberImp = {
		Template = "EmberImp",
		Scale = 0.85,
		DisplayName = "Ember Imp",
		HP = 30,
		BaseDamage = 60, -- ระเบิดใส่ฐาน/ประตู
		WalkSpeed = 16,
		Bomber = {
			Radius = 10,
			Damage = 35, -- ใส่ผู้เล่น
			Fuse = 1.0, -- ยืนเตือนก่อนระเบิด (วินาที)
			DetectRange = 25, -- ผู้เล่นบนพื้นที่ใกล้สุดในระยะนี้เป็นเป้า ไม่มีก็ไปประตู/ฐาน
			TriggerRange = 6, -- เข้าใกล้เป้าเท่านี้ -> เริ่มเตือน
		},
		DeathAnim = { Name = "GoblinDeath", Start = 0.7, Hold = 2.3, Speed = 1.8 },
		AttackSound = "ImpFuse",
		HitSound = "Explosion",
		DeathSound = "ImpDeath",
	},

	-- Boss ด่าน 5 (บอสสุดท้าย): ช้าแต่อึด — ค่าพลังของตัวเอง ไม่คูณตามด่าน
	-- ทุบพื้นรอบตัว + เส้นไฟยาวไปทางเป้า; HP ถึงครึ่ง = เข้าเฟส 2 ครั้งเดียว (คำราม -> คูลดาวน์สั้นลง + เรียก Ember Imp)
	MagmaGolem = {
		Template = "MagmaGolem",
		Scale = 1.45,
		Boss = true,
		DisplayName = "Magma Golem",
		HP = 3000,
		Damage = 35,
		BaseDamage = 80,
		WalkSpeed = 7,
		AttackRange = 9,
		AttackCooldown = 3.5,
		-- เตือน 0.9 วิ = ช่วงชูแขนของท่า Slam ทั้งหมด (วงแดงขึ้นพร้อมเริ่มชูแขน)
		Sweep = { Radius = 12, ArcDegrees = 360, Telegraph = 0 },
		FireLine = { Interval = 8, Length = 40, Width = 6, Damage = 40, Telegraph = 1.0, Recover = 0.5 },
		Phase2 = {
			HPFraction = 0.5,
			RoarTime = 1.5, -- คำรามเปลี่ยนเฟส ระหว่างนี้ไม่โจมตี
			CooldownScale = 0.7, -- คูณคูลดาวน์ของท่าโจมตีทุกท่า
			Summon = { Interval = 15, Kind = "EmberImp", Count = 3 },
		},
		AttackAnim = { Pose = "Slam", Windup = 0.8, Strike = 0.1, Recover = 0.5, HitAt = 1 },
		DeathAnim = { Name = "GoblinDeath", Start = 0.7, Hold = 2.3, Speed = 0.7 },
		AttackSound = "GolemAttack",
		RoarSound = "GolemRoar",
		HitSound = "Slam",
		DeathSound = "GolemDeath",
	},
}

-- โล่ของ monster กันการโจมตีนี้ไหม: look = ทิศที่ monster หัน, toAttacker = ทิศจาก monster ไปหาที่มาของการโจมตี
-- ใช้ทั้ง server (คิดดาเมจ) และ client (ลูกธนูเด้งออกแทนการปักค้าง)
function Config.ShieldBlocks(look, toAttacker, arcDegrees)
	local a, b = Vector3.new(look.X, 0, look.Z), Vector3.new(toAttacker.X, 0, toAttacker.Z)
	if a.Magnitude < 1e-3 or b.Magnitude < 1e-3 then
		return false
	end
	return a.Unit:Dot(b.Unit) >= math.cos(math.rad(arcDegrees / 2))
end

-- ล้ม & ชุบ (GDD ข้อ 8)
Config.Downed = {
	WalkSpeed = 3, -- คลานช้า ๆ
	ReviveTime = 3, -- กดค้าง E
	ReviveRange = 7,
	ReviveHPFraction = 0.3,
	CrawlAnim = "Crawl",
}

Config.Pickup = {
	Range = 5,
	Lifetime = 25,
}

Config.AI = {
	AggroFrontRange = 12, -- ผู้เล่นขวางทางข้างหน้าในระยะนี้ -> หันมาตีผู้เล่น
	LeashRange = 30, -- ผู้เล่นหนีไกลกว่านี้ -> กลับไปหาฐาน (ไม่ใช้กับเป้าที่อยู่บนกำแพง)
	MeleeHeightReach = 7, -- ต่างระดับเกินนี้ตีไม่ถึง (เช่น ผู้เล่นบนกำแพง) ต้องเดินขึ้นไปหา
	-- monster ยิงไกล: หลบหลังที่กำบัง (tag "Cover") ระหว่างบรรจุ แล้วโผล่ออกมายิง
	CoverSearchRadius = 35, -- ใช้ที่กำบังที่อยู่ใกล้ตัวไม่เกินนี้
	CoverMinThreatDistance = 12, -- ไม่ใช้ที่กำบังที่ผู้เล่นยืนติดอยู่
	CoverGiveUpTime = 6, -- เดินไปจุดหลบ/จุดโผล่ไม่ถึงในเวลานี้ -> เลิกใช้ที่กำบังชั่วคราว
	ElevatedStandOff = 20, -- เป้าอยู่บนกำแพง: monster ยิงไกลเข้าใกล้ไม่เกินระยะราบนี้ (ไม่ปีนขึ้นไป)
	BlindGiveUpTime = 5, -- อยู่ในระยะแต่มองไม่เห็นเป้านานเท่านี้ -> เลิกสนใจเป้านั้นชั่วคราว
	TickRate = 0.1,
}

-- แผนที่: ป้อมอยู่กลาง (0,0), ประตูเดียวด้านหน้า (-Z), จุดเกิด monster ห่างประตู ~300 studs
Config.Map = {
	GateZ = -55, -- ผิวด้านในของกำแพงหน้า: Z น้อยกว่านี้ = ยังอยู่นอกลานป้อม
	LaneEndZ = -110, -- monster เดินตามเลนของตัวเอง (X ตามจุดเกิด) จนถึง Z นี้ แล้วจึงบีบเข้าประตู
	LaneHalfWidth = 80, -- เลนอยู่ในช่วง X = -80..80
	WallMinY = 11, -- ตำแหน่งที่สูงกว่านี้ = อยู่บนกำแพง/ป้อมมุม (ทางเดินบนกำแพงสูง 16)
}

-- ประตูป้อม (GateService): เปิดอยู่ตอนเริ่ม -> ปิดเองเมื่อชาวบ้านเข้ามาครบ, ผู้เล่นเปิด/ปิดด้วยคันโยกด้านใน
-- ปิดอยู่: monster ข้างนอกตีประตูแทนฐาน (ดาเมจ = BaseDamage) พลังหมด = พังทันที ศัตรูบุกเข้าได้
Config.Gate = {
	Stages = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true },
	MaxHP = 300,
	PlaneZ = -66, -- ตำแหน่งบานประตู (ผิวนอกกำแพงหน้า = -67): Z มากกว่านี้ = ด้านใน
	HalfWidth = 8, -- ช่องประตู X = -8..8
	Height = 14,
	FloorY = 0.2,
	SwingTime = 1.2,
	AutoCloseTimeout = 25, -- ชาวบ้านยังเข้าไม่ครบก็ปิดเองเมื่อครบเวลานี้ (วินาทีหลังเริ่มแมตช์)
	Lever = Vector3.new(11.5, 0.2, -53), -- คันโยกด้านใน ข้างช่องประตู
	LeverRange = 8,
}

-- ฉากเปิดด่าน: ชาวบ้านวิ่งหนี monster เข้ามาหลบในป้อมช่วงนับถอยหลัง (VillagerService)
Config.Villagers = {
	Stages = { [1] = true, [2] = true, [3] = true },
	Count = 6,
	Stagger = 0.35, -- ออกวิ่งห่างกันคนละเท่านี้ (วินาที)
	Speed = 20,
	StartZ = -150, -- เริ่มบนถนนหน้าป้อม พอให้เห็นจากประตู/กำแพง และถึงป้อมก่อน wave 1
	StartDepth = 25,
	StartSpreadX = 18,
	Shelter = Vector3.new(0, 3, 38), -- จุดหลบท้ายป้อม (หลังจุดเกิดผู้เล่น)
	ShelterColumns = 3,
	ShelterSpacing = 4,
	Shouts = { "Help!", "Run!", "Monsters are coming!", "Open the gate!" },
	SafeShout = "Please protect us!",
	SkinColors = { Color3.fromRGB(234, 184, 146), Color3.fromRGB(204, 142, 105), Color3.fromRGB(160, 100, 70), Color3.fromRGB(255, 204, 153) },
	ShirtColors = { Color3.fromRGB(150, 85, 50), Color3.fromRGB(70, 110, 60), Color3.fromRGB(180, 160, 110), Color3.fromRGB(90, 90, 140), Color3.fromRGB(160, 60, 60), Color3.fromRGB(120, 120, 120) },
	PantsColors = { Color3.fromRGB(90, 65, 45), Color3.fromRGB(60, 60, 60), Color3.fromRGB(110, 90, 70) },
}

-- ทีม + หาผู้เล่นข้าม server (GDD ข้อ 2 Party & Matchmaking, เฟส 4)
Config.Party = {
	MaxSize = 3,
	InviteTimeout = 20, -- คำชวนหมดอายุ (วินาที)
	QueueTime = 30, -- หาผู้เล่นจากทุก lobby server นานเท่านี้ แล้วเริ่มด้วยจำนวนที่มี
	PollInterval = 2, -- รอบตรวจคิวใน MemoryStore
	ClaimTimeout = 15, -- ทีมที่ถูกจับคู่แล้วรอ host ส่งรหัส server นานสุดเท่านี้ ก่อนกลับไปหาใหม่
	ArrivalTimeout = 25, -- server แมตช์รอทุกคนมาถึงนานสุด (นับจากคนแรกมาถึง)
	ReunionTime = 60, -- กลับ Lobby แล้วรวมทีมเดิมให้เองภายในเวลานี้
}

-- ด่าน (Sprint 2): ชื่อ/สีในหน้าเลือกด่าน + สนามรบ + แสงตามธีม (ArenaService)
-- Arena = ชื่อโมเดลใน ServerStorage.Arenas — ยังไม่มีโมเดลของด่านนั้นจะใช้ Stage1 แทน
-- Lighting = ค่าของ Lighting, Atmosphere = ค่าของ Lighting.Atmosphere (ตั้งตอนเริ่มแมตช์, กลับเป็นด่าน 1 ตอนกลับ Lobby)
-- Ambience = SoundId เสียงบรรยากาศวนตลอดแมตช์ (nil = ไม่มี)
-- Weather = สภาพอากาศที่ client แสดง ("Snow", "Embers" หรือ nil)
Config.Stages = {
	[1] = {
		Name = "Borderwood",
		Color = Color3.fromRGB(110, 170, 80),
		Arena = "Stage1",
		Image = "rbxassetid://114181762147967", -- ภาพหน้าเลือกด่าน (ตอนนี้ = สนามด่าน 1 + แสงธีม; ถ่ายใหม่เมื่อสร้างฉากด่านนี้)
		Lighting = { ClockTime = 14.5, Brightness = 3, Ambient = Color3.fromRGB(70, 70, 70), OutdoorAmbient = Color3.fromRGB(70, 70, 70) },
		Atmosphere = { Density = 0.3, Offset = 0.25, Haze = 0, Glare = 0, Color = Color3.fromRGB(199, 199, 199), Decay = Color3.fromRGB(106, 112, 125) },
	},
	[2] = {
		Name = "Autumn Fields",
		Color = Color3.fromRGB(225, 140, 60),
		Arena = "Stage2",
		Image = "rbxassetid://122004687693137", -- ภาพหน้าเลือกด่าน
		Ambience = "rbxassetid://5799870105", -- ลมพัดทุ่ง
		Lighting = { ClockTime = 17.4, Brightness = 2.4, Ambient = Color3.fromRGB(95, 70, 55), OutdoorAmbient = Color3.fromRGB(120, 85, 60) },
		Atmosphere = { Density = 0.35, Offset = 0.2, Haze = 1.2, Glare = 0.6, Color = Color3.fromRGB(240, 190, 140), Decay = Color3.fromRGB(150, 95, 70) },
	},
	[3] = {
		Name = "Mistbog",
		Color = Color3.fromRGB(110, 140, 100),
		Arena = "Stage3",
		Image = "rbxassetid://73869090327015", -- ภาพหน้าเลือกด่าน
		Ambience = "rbxassetid://9112809746", -- กบร้อง + แมลงหวี่ หนองน้ำ
		Lighting = { ClockTime = 15, Brightness = 1.6, Ambient = Color3.fromRGB(70, 80, 65), OutdoorAmbient = Color3.fromRGB(90, 105, 85) },
		-- หมอกต้องไม่หนาจนมองเป้าที่ 65 studs ไม่เห็น (เกณฑ์งานที่ 2)
		Atmosphere = { Density = 0.45, Offset = 0, Haze = 2.5, Glare = 0, Color = Color3.fromRGB(170, 185, 160), Decay = Color3.fromRGB(95, 110, 90) },
	},
	[4] = {
		Name = "Frostpass",
		Color = Color3.fromRGB(140, 200, 240),
		Arena = "Stage4",
		Image = "rbxassetid://122998892274841", -- ภาพหน้าเลือกด่าน
		Ambience = "rbxassetid://9114057128", -- ลมหนาวพัดหวีด
		Weather = "Snow", -- หิมะตกรอบกล้อง (Client/Weather)
		Lighting = { ClockTime = 12.5, Brightness = 3.2, Ambient = Color3.fromRGB(95, 110, 130), OutdoorAmbient = Color3.fromRGB(130, 145, 165) },
		Atmosphere = { Density = 0.38, Offset = 0.15, Haze = 1.5, Glare = 0.3, Color = Color3.fromRGB(215, 230, 245), Decay = Color3.fromRGB(150, 170, 200) },
	},
	[5] = {
		Name = "Ember Caldera",
		Color = Color3.fromRGB(230, 80, 50),
		Arena = "Stage5",
		Image = "rbxassetid://72727327007092", -- ภาพหน้าเลือกด่าน
		Ambience = "rbxassetid://9112823199", -- ลาวาเดือดครืน ๆ
		Weather = "Embers", -- สะเก็ดไฟปลิวรอบกล้อง (Client/Weather)
		-- หัวค่ำ ไม่ใช่เที่ยงคืน: แสงจันทร์ทำหมอกเป็นสีฟ้า; Ambient สว่างไว้ให้เห็น monster บนพื้นหินดำ
		Lighting = { ClockTime = 18.35, Brightness = 2.2, Ambient = Color3.fromRGB(190, 135, 120), OutdoorAmbient = Color3.fromRGB(205, 145, 125) },
		Atmosphere = { Density = 0.36, Offset = 0, Haze = 2.2, Glare = 0.4, Color = Color3.fromRGB(190, 90, 60), Decay = Color3.fromRGB(120, 35, 20) },
	},
}

-- ความยากต่อด่านของ monster ธรรมดา (ไม่ใช้กับ Boss — Boss มี StageHPScale/StageDamageScale ของตัวเอง)
-- HP x (1 + HP x (stage - 1)), ดาเมจใส่ผู้เล่น/ฐาน/ประตู x (1 + Damage x (stage - 1))
Config.StageScaling = {
	HP = 0.05,
	Damage = 0.03,
}

Config.Waves = {
	PlayerScale = { 0.5, 0.75, 1.0 }, -- ตัวคูณจำนวน monster สำหรับ 1/2/3 คน
	StartDelay = 8,
	BreakTime = 8,
	SpawnInterval = 1.2,
	ResultTime = 30, -- เวลาสูงสุดหลังจบแมตช์: ปกติผู้เล่นกลับเองก่อน (ปุ่ม/นับถอยหลัง 5 วิบนหน้าหีบหลังเปิดเสร็จ)
	-- จำนวนต่อ wave สำหรับทีม 3 คน (คูณ PlayerScale ตามจำนวนผู้เล่น; Boss มี 1 ตัวเสมอ)
	-- wave 5 ของทุก stage มี Boss
	Stages = {
		[1] = {
			{ Goblin = 8 },
			{ Goblin = 12, SkeletonArcher = 2 }, -- เริ่มมีตัวยิงไกลตั้งแต่คลื่น 2 ไม่ให้ง่ายเกินไป
			{ Goblin = 14, SkeletonArcher = 3 },
			{ Goblin = 18, SkeletonArcher = 4 },
			{ OrcWarlord = 1, Goblin = 8, SkeletonArcher = 2 },
		},
		[2] = { -- Autumn Fields: Dire Wolf เริ่ม wave 2, บอส Werewolf Alpha
			{ Goblin = 10, SkeletonArcher = 3 },
			{ Goblin = 13, SkeletonArcher = 4, DireWolf = 6 },
			{ Goblin = 14, SkeletonArcher = 5, DireWolf = 8 },
			{ Goblin = 16, SkeletonArcher = 7, DireWolf = 10 },
			{ WerewolfAlpha = 1, Goblin = 8, SkeletonArcher = 4, DireWolf = 4 },
		},
		[3] = { -- Mistbog: Dire Wolf ผสมตั้งแต่ wave 1, Bog Shaman เริ่ม wave 2
			{ Goblin = 10, SkeletonArcher = 4, OrcBrute = 2, DireWolf = 4 },
			{ Goblin = 12, SkeletonArcher = 4, OrcBrute = 2, DireWolf = 4, BogShaman = 1 },
			{ Goblin = 12, SkeletonArcher = 5, OrcBrute = 3, DireWolf = 6, BogShaman = 2 },
			{ Goblin = 14, SkeletonArcher = 6, OrcBrute = 4, DireWolf = 6, BogShaman = 3 },
			{ OrcWarlord = 1, Goblin = 8, SkeletonArcher = 4, OrcBrute = 2, BogShaman = 2 },
		},
		[4] = { -- Frostpass: Musketeer/Wolf/Shaman ผสมตั้งแต่ wave 1, Frost Shieldbearer เริ่ม wave 2
			{ Goblin = 10, SkeletonArcher = 4, OrcBrute = 2, GoblinMusketeer = 2, DireWolf = 4, BogShaman = 1 },
			{ Goblin = 10, SkeletonArcher = 4, OrcBrute = 2, GoblinMusketeer = 3, DireWolf = 4, BogShaman = 1, FrostShieldbearer = 2 },
			{ Goblin = 12, SkeletonArcher = 5, OrcBrute = 3, GoblinMusketeer = 4, DireWolf = 6, BogShaman = 2, FrostShieldbearer = 3 },
			{ Goblin = 12, SkeletonArcher = 6, OrcBrute = 4, GoblinMusketeer = 5, DireWolf = 6, BogShaman = 2, FrostShieldbearer = 4 },
			{ OrcWarlord = 1, Goblin = 8, SkeletonArcher = 4, OrcBrute = 2, GoblinMusketeer = 3, BogShaman = 2, FrostShieldbearer = 3 },
		},
		[5] = { -- Ember Caldera: ทุกชนิดตั้งแต่ wave 1, Ember Imp เริ่ม wave 2, บอส Magma Golem (เฟส 2 เรียก Imp เพิ่ม)
			{ Goblin = 11, SkeletonArcher = 5, OrcBrute = 3, GoblinMusketeer = 3, DireWolf = 6, BogShaman = 1, FrostShieldbearer = 2 },
			{ Goblin = 11, SkeletonArcher = 5, OrcBrute = 4, GoblinMusketeer = 4, DireWolf = 6, BogShaman = 2, FrostShieldbearer = 3, EmberImp = 3 },
			{ Goblin = 11, SkeletonArcher = 6, OrcBrute = 5, GoblinMusketeer = 4, DireWolf = 8, BogShaman = 2, FrostShieldbearer = 4, EmberImp = 5 },
			{ Goblin = 11, SkeletonArcher = 6, OrcBrute = 6, GoblinMusketeer = 5, DireWolf = 8, BogShaman = 3, FrostShieldbearer = 5, EmberImp = 6 },
			{ MagmaGolem = 1, Goblin = 8, SkeletonArcher = 4, OrcBrute = 3, GoblinMusketeer = 4, BogShaman = 2, FrostShieldbearer = 4, EmberImp = 3 },
		},
	},
}

-- แปลงช่วงคลิปเป็นเวลาจริง: คืน (เวลาที่ดาเมจเกิด, ความยาวท่า, เวลาเริ่มฟาด, เวลาจบฟาด) เป็นวินาที
-- ท่าที่มี Strike: เงื้อด้วย Speed, ฟาดด้วย StrikeSpeed, ดึงกลับด้วย RecoverSpeed
function Config.SegmentTiming(seg)
	if seg.Pose then
		-- ท่าจัดด้วยโค้ด: เวลาเป็นวินาทีจริงอยู่แล้ว
		local strikeAt = seg.Windup
		local strikeEnd = seg.Windup + seg.Strike
		return strikeAt + seg.Strike * (seg.HitAt or 0.5), strikeEnd + seg.Recover, strikeAt, strikeEnd
	end
	local speed = seg.Speed or 1
	local stop = seg.End or seg.Hold
	if not seg.Strike then
		local hit = seg.Hit and (seg.Hit - seg.Start) / speed or 0
		return hit, (stop - seg.Start) / speed, nil, nil
	end
	local windup = (seg.Strike - seg.Start) / speed
	local strike = (seg.StrikeEnd - seg.Strike) / seg.StrikeSpeed
	local recover = (stop - seg.StrikeEnd) / (seg.RecoverSpeed or speed)
	local hit = windup + (seg.Hit - seg.Strike) / seg.StrikeSpeed
	return hit, windup + strike + recover, windup, windup + strike
end

---------------------------------------------------------------- Balance จาก ConfigService (เฟส 5)
-- Creator Hub > Experience Configs: key "Balance" ชนิด JSON (หรือ String ที่เป็น JSON) เช่น
--   { "Monsters": { "Goblin": { "HP": 70 } }, "Waves": { "Stages": { "1": [ { "Goblin": 10 } ] } }, "Rewards": { "Win": { "ExpPerStage": 120 } } }
-- กติกา: ทับได้เฉพาะค่าตัวเลข/true-false ที่มีอยู่แล้วในไฟล์นี้ (ชนิดต้องตรง) ในหมวด BALANCE_SECTIONS
--   key ที่สะกดผิด/ชนิดไม่ตรง/หมวดอื่น -> ข้ามแล้ว warn ใน Output (ไม่ทำให้เกมพัง); เพิ่ม key ใหม่ไม่ได้
-- อ่านครั้งเดียวตอน server เริ่ม: server แมตช์เป็น reserved server ใหม่ทุกแมตช์ จึงได้ค่าล่าสุดทุกแมตช์
--   (Lobby ได้ค่าใหม่เมื่อเปิด server ใหม่) — ไม่เปลี่ยนกลางแมตช์ เพราะหลายโมดูลเก็บค่าไว้ตั้งแต่ require
-- server ส่ง JSON ที่ใช้จริงให้ client ผ่าน attribute ของ ReplicatedStorage -> สองฝั่งใช้ค่าเดียวกัน
local BALANCE_KEY = "Balance"
local BALANCE_ATTRIBUTE = "BalanceOverrides"
local BALANCE_SECTIONS = {
	Player = true, Roll = true, HeadshotMultiplier = true, Base = true, Weapons = true, Armors = true,
	Items = true, Loadout = true, Rewards = true, Upgrade = true, Monsters = true, Downed = true,
	Pickup = true, AI = true, Ranks = true, Waves = true, StageScaling = true,
}

local function mergeBalance(target, patch, path, stats)
	for key, value in patch do
		local k = key
		-- JSON object มี key เป็นข้อความ ("1") แต่ตารางในไฟล์นี้ใช้เลข [1]
		if target[k] == nil and type(k) == "string" and tonumber(k) ~= nil and target[tonumber(k)] ~= nil then
			k = tonumber(k)
		end
		local current = target[k]
		local where = path .. "." .. tostring(key)
		if type(current) == "table" and type(value) == "table" then
			mergeBalance(current, value, where, stats)
		elseif current ~= nil and type(value) == type(current) and (type(value) == "number" or type(value) == "boolean") then
			target[k] = value
			stats.Applied += 1
		else
			stats.Skipped += 1
			warn(string.format("[Balance] skipped %s (not in defaults or wrong type)", where))
		end
	end
end

local function applyBalance(json)
	if type(json) ~= "string" or json == "" then
		return
	end
	local HttpService = game:GetService("HttpService")
	local ok, patch = pcall(HttpService.JSONDecode, HttpService, json)
	if not ok or type(patch) ~= "table" then
		warn("[Balance] could not parse JSON — using all defaults:", patch)
		return
	end
	local stats = { Applied = 0, Skipped = 0 }
	for section, value in patch do
		if not BALANCE_SECTIONS[section] then
			stats.Skipped += 1
			warn(string.format("[Balance] skipped section %s (cannot be overridden via ConfigService)", tostring(section)))
		elseif type(Config[section]) == "table" and type(value) == "table" then
			mergeBalance(Config[section], value, section, stats)
		elseif type(Config[section]) == type(value) and type(value) == "number" then
			Config[section] = value
			stats.Applied += 1
		else
			stats.Skipped += 1
			warn(string.format("[Balance] skipped %s (wrong type)", tostring(section)))
		end
	end
	print(string.format("[Balance] applied %d values from ConfigService, skipped %d", stats.Applied, stats.Skipped))
end

do
	local RunService = game:GetService("RunService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	if RunService:IsRunning() then -- ไม่ทำใน Edit mode (attribute จะติดไปกับ place)
		if RunService:IsServer() then
			local json = ""
			local ok, result = pcall(function()
				local value = game:GetService("ConfigService"):GetConfigAsync():GetValue(BALANCE_KEY)
				if type(value) == "table" then
					return game:GetService("HttpService"):JSONEncode(value)
				end
				return value
			end)
			if ok and type(result) == "string" then
				json = result
			elseif not ok then
				warn("[Balance] could not load ConfigService — using defaults:", result)
			end
			applyBalance(json)
			ReplicatedStorage:SetAttribute(BALANCE_ATTRIBUTE, json) -- "" = ใช้ค่า default
		else
			-- client: รอค่าที่ server ใช้ (ปกติมีแล้วตั้งแต่เข้าเกม)
			local deadline = os.clock() + 10
			while ReplicatedStorage:GetAttribute(BALANCE_ATTRIBUTE) == nil and os.clock() < deadline do
				task.wait(0.1)
			end
			applyBalance(ReplicatedStorage:GetAttribute(BALANCE_ATTRIBUTE))
		end
	end
end

return Config
