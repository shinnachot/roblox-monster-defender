-- Builds workspace.Map.Fort.Decor (fort interior dressing). Run in Studio Edit mode via execute_luau;
-- re-running replaces the old Decor model. Interior is X/Z -55..55 (front wall/gate at Z = -55).
-- Kept clear on purpose: gate->crystal path (|X| < 11), crystal plaza (r 15), spawn (0, 22),
-- villager shelter (|X| < 10, Z 32..50), stairs + their feet (|X| 14..50, Z -56..-38), gate lever (11.5, -53).
local fort = workspace.Map.Fort
local old = fort:FindFirstChild("Decor")
if old then
	old:Destroy()
end
local root = Instance.new("Model")
root.Name = "Decor"
local rng = Random.new(7)

local C = {
	wood = Color3.fromRGB(120, 82, 50),
	darkWood = Color3.fromRGB(86, 58, 36),
	iron = Color3.fromRGB(60, 60, 66),
	stone = Color3.fromRGB(150, 146, 138),
	red = Color3.fromRGB(165, 38, 42),
	gold = Color3.fromRGB(222, 178, 72),
	crystal = Color3.fromRGB(205, 120, 255),
	cream = Color3.fromRGB(232, 220, 190),
	hay = Color3.fromRGB(214, 182, 92),
	leaf = Color3.fromRGB(78, 150, 70),
	leaf2 = Color3.fromRGB(104, 172, 84),
	path = Color3.fromRGB(176, 158, 128),
}

local function group(name, parent)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent or root
	return m
end

local function part(parent, size, cf, color, material, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if props then
		for k, v in props do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- decoration with no gameplay effect: no collision, arrows/raycasts pass through
local GHOST = { CanCollide = false, CanQuery = false, CanTouch = false }
local FLAT = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }

local function cyl(parent, length, diameter, cf, color, material, props)
	local p = part(parent, Vector3.new(length, diameter, diameter), cf, color, material, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function ball(parent, d, pos, color, material, props)
	local p = part(parent, Vector3.new(d, d, d), CFrame.new(pos), color, material, props)
	p.Shape = Enum.PartType.Ball
	return p
end

local UP = CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis X -> Y

local function fire(parent, pos, size, range)
	local holder = part(parent, Vector3.new(0.4, 0.4, 0.4), CFrame.new(pos), C.gold, Enum.Material.Neon, {
		Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false,
	})
	holder.Name = "Flame"
	local f = Instance.new("Fire")
	f.Size = size
	f.Heat = size * 2
	f.Color = Color3.fromRGB(255, 140, 40)
	f.SecondaryColor = Color3.fromRGB(255, 60, 20)
	f.Parent = holder
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = range
	light.Brightness = 1.6
	light.Shadows = false
	light.Parent = holder
end

-- frame helper: place a local-space builder at pos, front (local -Z) facing `facing`
local function frameAt(pos, facing)
	return CFrame.lookAt(pos, pos + facing)
end

---------------------------------------------------------------- ground
local ground = group("Ground")
local GY = 0.32 -- courtyard top is 0.3
local plaza = cyl(ground, 0.06, 32, CFrame.new(0, GY, 0) * UP, Color3.fromRGB(168, 162, 150), Enum.Material.Pavement, FLAT)
plaza.Name = "Plaza"
cyl(ground, 0.05, 33.6, CFrame.new(0, GY - 0.01, 0) * UP, Color3.fromRGB(98, 94, 88), Enum.Material.Slate, FLAT)
-- inlaid crystal ring around the plaza
for i = 0, 15 do
	local a = i / 16 * math.pi * 2
	local p = Vector3.new(math.cos(a) * 14.2, GY + 0.04, math.sin(a) * 14.2)
	part(ground, Vector3.new(0.9, 0.05, 0.9), CFrame.new(p) * CFrame.Angles(0, a + math.rad(45), 0), C.crystal, Enum.Material.Neon, FLAT)
end
part(ground, Vector3.new(10, 0.05, 40), CFrame.new(0, GY, -35), C.path, Enum.Material.Pavement, FLAT).Name = "GatePath"
part(ground, Vector3.new(11, 0.04, 40.4), CFrame.new(0, GY - 0.01, -35), Color3.fromRGB(110, 100, 84), Enum.Material.Slate, FLAT)
part(ground, Vector3.new(8, 0.05, 18), CFrame.new(0, GY, 24), C.path, Enum.Material.Pavement, FLAT).Name = "BackPath"
part(ground, Vector3.new(30, 0.05, 6), CFrame.new(-31, GY, 0), C.path, Enum.Material.Pavement, FLAT).Name = "MarketPath"
part(ground, Vector3.new(26, 0.05, 6), CFrame.new(29, GY, -8), C.path, Enum.Material.Pavement, FLAT).Name = "YardPath"
-- training yard sand
part(ground, Vector3.new(16, 0.05, 50), CFrame.new(46, GY, -6), Color3.fromRGB(196, 170, 120), Enum.Material.Sand, FLAT).Name = "YardSand"
-- garden corners
for _, sx in { -1, 1 } do
	local g = group("Garden", ground)
	local c = Vector3.new(sx * 44, GY, 44)
	cyl(g, 0.06, 22, CFrame.new(c) * UP, Color3.fromRGB(86, 140, 64), Enum.Material.Grass, FLAT)
	for _ = 1, 22 do
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(2, 9.5)
		local p = c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if math.abs(p.X) < 54 and p.Z < 54 then
			local colors = { Color3.fromRGB(240, 90, 110), Color3.fromRGB(250, 220, 80), Color3.fromRGB(150, 120, 240), Color3.fromRGB(255, 255, 255) }
			part(g, Vector3.new(0.12, 0.7, 0.12), CFrame.new(p + Vector3.new(0, 0.35, 0)), Color3.fromRGB(70, 130, 60), Enum.Material.Grass, GHOST)
			ball(g, 0.5, p + Vector3.new(0, 0.8, 0), colors[rng:NextInteger(1, #colors)], Enum.Material.SmoothPlastic, GHOST)
		end
	end
	-- bushes along the garden edge
	for i = 1, 5 do
		local a = math.rad(200 + i * 28) * sx
		local p = c + Vector3.new(math.cos(a) * 9, 0.9, math.sin(a) * 9)
		if math.abs(p.X) < 53.5 and p.Z < 53.5 then
			ball(g, rng:NextNumber(2.2, 3), p, i % 2 == 0 and C.leaf or C.leaf2, Enum.Material.Grass)
		end
	end
	-- blocky tree matching the forest outside
	local t = c + Vector3.new(sx * 3, 0, 3)
	part(g, Vector3.new(1.6, 10, 1.6), CFrame.new(t + Vector3.new(0, 5, 0)), C.darkWood, Enum.Material.Wood)
	for _, l in { { 0, 11, 0, 8 }, { 2, 13, 1, 6 }, { -2, 12.5, -1.5, 5.5 }, { 0.5, 15, -0.5, 4.5 } } do
		part(g, Vector3.new(l[4], l[4] * 0.8, l[4]), CFrame.new(t + Vector3.new(l[1], l[2], l[3])) * CFrame.Angles(0, rng:NextNumber(0, 1), 0), C.leaf, Enum.Material.Grass)
	end
end

---------------------------------------------------------------- props
local function crate(parent, pos, s, yaw)
	local cf = CFrame.new(pos + Vector3.new(0, s / 2, 0)) * CFrame.Angles(0, yaw or 0, 0)
	part(parent, Vector3.new(s, s, s), cf, C.wood, Enum.Material.WoodPlanks).Name = "Crate"
	for _, y in { -1, 1 } do
		part(parent, Vector3.new(s + 0.08, 0.25, s + 0.08), cf * CFrame.new(0, y * (s / 2 - 0.15), 0), C.darkWood, Enum.Material.Wood, GHOST)
	end
end

local function barrel(parent, pos)
	local cf = CFrame.new(pos + Vector3.new(0, 1.5, 0)) * UP
	cyl(parent, 3, 2.4, cf, C.wood, Enum.Material.WoodPlanks).Name = "Barrel"
	for _, y in { -1, 0, 1 } do
		cyl(parent, 0.25, 2.5, CFrame.new(pos + Vector3.new(0, 1.5 + y * 1.05, 0)) * UP, C.iron, Enum.Material.Metal, GHOST)
	end
	cyl(parent, 0.05, 2.2, CFrame.new(pos + Vector3.new(0, 3.01, 0)) * UP, C.darkWood, Enum.Material.Wood, GHOST)
end

local function hay(parent, pos, yaw)
	local cf = CFrame.new(pos + Vector3.new(0, 1, 0)) * CFrame.Angles(0, yaw or 0, 0)
	part(parent, Vector3.new(3.4, 2, 2.2), cf, C.hay, Enum.Material.Grass).Name = "Hay"
	for _, x in { -0.9, 0.9 } do
		part(parent, Vector3.new(0.15, 2.05, 2.25), cf * CFrame.new(x, 0, 0), Color3.fromRGB(150, 110, 60), Enum.Material.Fabric, GHOST)
	end
end

local function cluster(pos, seed)
	local g = group("Supplies")
	local r = Random.new(seed)
	crate(g, pos, 2.6, r:NextNumber(-0.3, 0.3))
	crate(g, pos + Vector3.new(2.8, 0, 0.4), 2.2, r:NextNumber(-0.3, 0.3))
	crate(g, pos + Vector3.new(0.6, 2.6, 0.2), 1.8, r:NextNumber(-0.5, 0.5))
	barrel(g, pos + Vector3.new(-2.6, 0, 1.6))
	barrel(g, pos + Vector3.new(1.6, 0, 3))
end

---------------------------------------------------------------- refugee camp (back)
local camp = group("Camp")
local function tent(pos, facing, color)
	local g = group("Tent", camp)
	local base = frameAt(pos, facing)
	local theta = math.rad(56)
	local L = 7.2
	for _, side in { -1, 1 } do
		part(g, Vector3.new(L, 0.25, 10), base * CFrame.new(side * 2, 3, 0) * CFrame.Angles(0, 0, -side * theta), color, Enum.Material.Fabric)
	end
	part(g, Vector3.new(0.4, 6.4, 0.4), base * CFrame.new(0, 3.2, -5.1), C.darkWood, Enum.Material.Wood)
	part(g, Vector3.new(0.4, 6.4, 0.4), base * CFrame.new(0, 3.2, 5.1), C.darkWood, Enum.Material.Wood)
	part(g, Vector3.new(0.3, 0.3, 10.6), base * CFrame.new(0, 6.1, 0), C.darkWood, Enum.Material.Wood, GHOST)
	-- back flap + bedrolls inside
	part(g, Vector3.new(5.6, 0.2, 2.2), base * CFrame.new(-1.3, 0.45, 1.5), Color3.fromRGB(120, 90, 160), Enum.Material.Fabric, GHOST)
	part(g, Vector3.new(5.6, 0.2, 2.2), base * CFrame.new(1.3, 0.45, 1.5) * CFrame.Angles(0, 0.08, 0), Color3.fromRGB(90, 130, 170), Enum.Material.Fabric, GHOST)
	cyl(g, 1.8, 0.9, base * CFrame.new(-1.3, 0.75, 3.6) * CFrame.Angles(0, math.rad(90), 0), C.cream, Enum.Material.Fabric, GHOST)
end
tent(Vector3.new(-24, 0.3, 45), Vector3.new(0.3, 0, -1), Color3.fromRGB(214, 200, 168))
tent(Vector3.new(24, 0.3, 45), Vector3.new(-0.3, 0, -1), Color3.fromRGB(196, 140, 110))

local function campfire(pos)
	local g = group("Campfire", camp)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		part(g, Vector3.new(0.9, 0.6, 0.9), CFrame.new(pos + Vector3.new(math.cos(a) * 1.7, 0.3, math.sin(a) * 1.7)) * CFrame.Angles(0, a, 0.2), C.stone, Enum.Material.Slate)
	end
	for i = 0, 2 do
		local a = i / 3 * math.pi
		cyl(g, 2.8, 0.45, CFrame.new(pos + Vector3.new(0, 0.45, 0)) * CFrame.Angles(0, a, 0.25), C.darkWood, Enum.Material.Wood, GHOST)
	end
	fire(g, pos + Vector3.new(0, 0.9, 0), 4, 22)
	for _, a in { 0.4, 2.4, 4.2 } do
		local p = pos + Vector3.new(math.cos(a) * 4.6, 0.55, math.sin(a) * 4.6)
		cyl(g, 3.6, 1.1, CFrame.lookAt(p, Vector3.new(pos.X, p.Y, pos.Z)), C.wood, Enum.Material.Wood) -- log bench, tangential
	end
end
campfire(Vector3.new(-22, 0.3, 31))

local function well(pos)
	local g = group("Well", camp)
	cyl(g, 2.6, 7, CFrame.new(pos + Vector3.new(0, 1.3, 0)) * UP, C.stone, Enum.Material.Cobblestone)
	cyl(g, 0.1, 5.6, CFrame.new(pos + Vector3.new(0, 2.56, 0)) * UP, Color3.fromRGB(50, 110, 160), Enum.Material.Glass, { CanCollide = false, Transparency = 0.15 })
	for _, x in { -3.2, 3.2 } do
		part(g, Vector3.new(0.5, 6, 0.5), CFrame.new(pos + Vector3.new(x, 3, 0)), C.darkWood, Enum.Material.Wood)
	end
	cyl(g, 7, 0.4, CFrame.new(pos + Vector3.new(0, 5.2, 0)), C.darkWood, Enum.Material.Wood, GHOST)
	for _, s in { -1, 1 } do
		part(g, Vector3.new(8, 0.25, 3), CFrame.new(pos + Vector3.new(0, 6.7, s * 1.2)) * CFrame.Angles(s * math.rad(-32), 0, 0), C.red, Enum.Material.WoodPlanks)
	end
	part(g, Vector3.new(0.08, 2.2, 0.08), CFrame.new(pos + Vector3.new(0.8, 4.1, 0)), Color3.fromRGB(140, 120, 90), Enum.Material.Fabric, GHOST)
	cyl(g, 0.9, 0.9, CFrame.new(pos + Vector3.new(0.8, 2.9, 0)) * UP, C.wood, Enum.Material.Wood, GHOST)
end
well(Vector3.new(30, 0.3, 28))

cluster(Vector3.new(-14, 0.3, 51), 1)
cluster(Vector3.new(13, 0.3, 51), 2)
hay(camp, Vector3.new(-33, 0.3, 50), 0.2)
hay(camp, Vector3.new(-33, 2.3, 50.3), -0.1)
hay(camp, Vector3.new(34, 0.3, 50), -0.2)

---------------------------------------------------------------- market (left wall)
local market = group("Market")
local AWNINGS = {
	{ C.red, C.cream },
	{ Color3.fromRGB(50, 90, 170), C.cream },
	{ Color3.fromRGB(60, 140, 70), C.cream },
	{ Color3.fromRGB(220, 150, 40), Color3.fromRGB(120, 60, 30) },
}
local GOODS = {
	{ Color3.fromRGB(220, 60, 50), Color3.fromRGB(240, 190, 60), Color3.fromRGB(110, 180, 60) }, -- fruit
	{ Color3.fromRGB(200, 180, 140), Color3.fromRGB(170, 120, 70) }, -- bread
	{ Color3.fromRGB(80, 200, 220), Color3.fromRGB(230, 90, 200), Color3.fromRGB(120, 240, 120) }, -- potions
	{ Color3.fromRGB(150, 150, 160) }, -- ironware
}
local function stall(pos, facing, index)
	local g = group("Stall", market)
	local base = frameAt(pos, facing)
	local colors = AWNINGS[(index - 1) % #AWNINGS + 1]
	part(g, Vector3.new(7, 2.6, 2.2), base * CFrame.new(0, 1.3, -0.6), C.wood, Enum.Material.WoodPlanks)
	part(g, Vector3.new(7.3, 0.3, 2.5), base * CFrame.new(0, 2.75, -0.6), C.darkWood, Enum.Material.Wood)
	for _, x in { -3.4, 3.4 } do
		for _, z in { -1.8, 1.9 } do
			part(g, Vector3.new(0.4, z < 0 and 6.2 or 7.4, 0.4), base * CFrame.new(x, z < 0 and 3.1 or 3.7, z), C.darkWood, Enum.Material.Wood)
		end
	end
	local stripes = 6
	for i = 1, stripes do
		local x = -3.9 + (i - 0.5) * (7.8 / stripes)
		part(g, Vector3.new(7.8 / stripes, 0.2, 4.6), base * CFrame.new(x, 6.75, 0.05) * CFrame.Angles(math.rad(-15), 0, 0), colors[i % 2 + 1], Enum.Material.Fabric)
	end
	-- scalloped front edge
	for i = 1, stripes do
		local x = -3.9 + (i - 0.5) * (7.8 / stripes)
		part(g, Vector3.new(7.8 / stripes - 0.1, 0.6, 0.1), base * CFrame.new(x, 5.85, -2.2), colors[i % 2 + 1], Enum.Material.Fabric, GHOST)
	end
	local goods = GOODS[(index - 1) % #GOODS + 1]
	for i = 1, 9 do
		local p = base * CFrame.new(rng:NextNumber(-3, 3), 3.25, rng:NextNumber(-1.4, 0.2))
		if index % #GOODS == 3 then
			part(g, Vector3.new(0.45, 0.8, 0.45), p * CFrame.new(0, 0.1, 0), goods[rng:NextInteger(1, #goods)], Enum.Material.Glass, GHOST)
		elseif index % #GOODS == 0 then
			part(g, Vector3.new(0.3, 0.2, 1.6), p * CFrame.Angles(0, rng:NextNumber(0, 3), 0), goods[1], Enum.Material.Metal, GHOST)
		else
			ball(g, 0.6, p.Position, goods[rng:NextInteger(1, #goods)], Enum.Material.SmoothPlastic, GHOST)
		end
	end
	crate(g, (base * CFrame.new(4.8, 0, 0.6)).Position, 1.8, 0.3)
	barrel(g, (base * CFrame.new(-4.9, 0, 0.8)).Position)
end
for i, z in { -28, -12, 12, 28 } do
	stall(Vector3.new(-50, 0.3, z), Vector3.xAxis, i)
end
cluster(Vector3.new(-50, 0.3, 40), 3)

---------------------------------------------------------------- training yard (right wall)
local yard = group("TrainingYard")
local function dummy(pos, facing)
	local g = group("Dummy", yard)
	local base = frameAt(pos, facing)
	part(g, Vector3.new(2.2, 0.4, 2.2), base * CFrame.new(0, 0.2, 0), C.darkWood, Enum.Material.Wood)
	part(g, Vector3.new(0.5, 5.4, 0.5), base * CFrame.new(0, 2.9, 0), C.darkWood, Enum.Material.Wood)
	cyl(g, 2.8, 1.9, base * CFrame.new(0, 4, 0) * UP, Color3.fromRGB(190, 160, 110), Enum.Material.Fabric)
	part(g, Vector3.new(4.4, 0.45, 0.45), base * CFrame.new(0, 4.8, 0), C.wood, Enum.Material.Wood)
	ball(g, 1.5, (base * CFrame.new(0, 6.2, 0)).Position, Color3.fromRGB(200, 170, 120), Enum.Material.Fabric)
	for _, y in { 3.2, 4.6 } do
		cyl(g, 0.15, 2, base * CFrame.new(0, y, 0) * UP, Color3.fromRGB(120, 80, 50), Enum.Material.Fabric, GHOST)
	end
end
local function target(pos, facing)
	local g = group("ArcheryTarget", yard)
	local base = frameAt(pos, facing)
	local face = base * CFrame.new(0, 4, 0) * CFrame.Angles(math.rad(-12), 0, 0)
	cyl(g, 0.6, 5, face * CFrame.Angles(0, math.rad(90), 0), C.hay, Enum.Material.Grass)
	for i, ring in { { 4.2, C.cream }, { 3.2, C.red }, { 2.2, C.cream }, { 1.2, C.red }, { 0.5, C.gold } } do
		cyl(g, 0.05, ring[1], face * CFrame.new(0, 0, -0.3 - i * 0.012) * CFrame.Angles(0, math.rad(90), 0), ring[2], Enum.Material.Fabric, FLAT)
	end
	for _, x in { -1.6, 1.6 } do
		part(g, Vector3.new(0.35, 5.2, 0.35), base * CFrame.new(x, 2.4, 0.4) * CFrame.Angles(math.rad(-12), 0, 0), C.darkWood, Enum.Material.Wood)
	end
	part(g, Vector3.new(0.35, 5, 0.35), base * CFrame.new(0, 2.2, 1.8) * CFrame.Angles(math.rad(22), 0, 0), C.darkWood, Enum.Material.Wood)
	-- arrows stuck in it
	for _ = 1, 3 do
		local off = face * CFrame.new(rng:NextNumber(-1.2, 1.2), rng:NextNumber(-1.2, 1.2), -0.9)
		part(g, Vector3.new(0.08, 0.08, 1.6), off * CFrame.Angles(rng:NextNumber(-0.15, 0.15), rng:NextNumber(-0.15, 0.15), 0), C.wood, Enum.Material.Wood, GHOST)
	end
end
local function rack(pos, facing)
	local g = group("WeaponRack", yard)
	local base = frameAt(pos, facing)
	for _, x in { -2.6, 2.6 } do
		part(g, Vector3.new(0.4, 4.6, 0.8), base * CFrame.new(x, 2.3, 0), C.darkWood, Enum.Material.Wood)
	end
	part(g, Vector3.new(5.6, 0.35, 0.8), base * CFrame.new(0, 3.9, 0), C.wood, Enum.Material.Wood)
	part(g, Vector3.new(5.6, 0.35, 1.2), base * CFrame.new(0, 0.7, 0), C.wood, Enum.Material.Wood)
	for i = 1, 4 do
		local x = -2 + (i - 1) * 1.33
		if i % 2 == 1 then -- sword
			part(g, Vector3.new(0.12, 3.2, 0.35), base * CFrame.new(x, 2.6, -0.45), Color3.fromRGB(200, 205, 215), Enum.Material.Metal, GHOST)
			part(g, Vector3.new(0.9, 0.15, 0.3), base * CFrame.new(x, 4.25, -0.45), C.gold, Enum.Material.Metal, GHOST)
			part(g, Vector3.new(0.18, 0.7, 0.18), base * CFrame.new(x, 4.65, -0.45), C.darkWood, Enum.Material.Wood, GHOST)
		else -- spear
			part(g, Vector3.new(0.18, 5.6, 0.18), base * CFrame.new(x, 3.3, -0.45), C.wood, Enum.Material.Wood, GHOST)
			part(g, Vector3.new(0.3, 0.8, 0.12), base * CFrame.new(x, 6.4, -0.45), Color3.fromRGB(200, 205, 215), Enum.Material.Metal, GHOST)
		end
	end
	-- round shield leaning on it
	cyl(g, 0.25, 2.6, base * CFrame.new(3.6, 1.4, -0.4) * CFrame.Angles(0, math.rad(90), math.rad(10)), C.red, Enum.Material.Wood, GHOST)
	cyl(g, 0.3, 0.8, base * CFrame.new(3.6, 1.45, -0.55) * CFrame.Angles(0, math.rad(90), math.rad(10)), C.iron, Enum.Material.Metal, GHOST)
end
for _, z in { -26, -16, -6 } do
	dummy(Vector3.new(40, 0.3, z), -Vector3.xAxis)
end
target(Vector3.new(52, 0.3, 8), -Vector3.xAxis)
target(Vector3.new(52, 0.3, 18), -Vector3.xAxis)
rack(Vector3.new(53.4, 0.3, -24), -Vector3.xAxis)
rack(Vector3.new(53.4, 0.3, -12), -Vector3.xAxis)
hay(yard, Vector3.new(46, 0.3, 4), 1.2)
hay(yard, Vector3.new(46, 0.3, 22), 1.4)
cluster(Vector3.new(48, 0.3, 36), 4)

---------------------------------------------------------------- banners, torches, braziers, flags
local walls = group("WallDressing")
-- point on an inner wall face: (along, height) + outward normal into the courtyard
local function onWall(side, along, y)
	if side == "L" then
		return Vector3.new(-54.9, y, along), Vector3.xAxis
	elseif side == "R" then
		return Vector3.new(54.9, y, along), -Vector3.xAxis
	elseif side == "B" then
		return Vector3.new(along, y, 54.9), -Vector3.zAxis
	end
	return Vector3.new(along, y, -54.9), Vector3.zAxis
end

local function banner(side, along)
	local g = group("Banner", walls)
	local pos, n = onWall(side, along, 15)
	local base = frameAt(pos, n)
	part(g, Vector3.new(5, 0.3, 0.3), base * CFrame.new(0, 0, -0.3), C.iron, Enum.Material.Metal, GHOST)
	for _, x in { -2.6, 2.6 } do
		ball(g, 0.5, (base * CFrame.new(x, 0, -0.3)).Position, C.gold, Enum.Material.Metal, GHOST)
	end
	part(g, Vector3.new(4, 8, 0.12), base * CFrame.new(0, -4.1, -0.3), C.red, Enum.Material.Fabric, GHOST)
	part(g, Vector3.new(4.02, 0.35, 0.15), base * CFrame.new(0, -0.5, -0.3), C.gold, Enum.Material.Fabric, GHOST)
	part(g, Vector3.new(4.02, 0.35, 0.15), base * CFrame.new(0, -7.6, -0.3), C.gold, Enum.Material.Fabric, GHOST)
	-- swallowtail
	for _, x in { -1, 1 } do
		part(g, Vector3.new(1.42, 1.42, 0.12), base * CFrame.new(x, -8.1, -0.3) * CFrame.Angles(0, 0, math.rad(45)), C.red, Enum.Material.Fabric, GHOST)
	end
	part(g, Vector3.new(1.9, 1.9, 0.14), base * CFrame.new(0, -3.9, -0.4) * CFrame.Angles(0, 0, math.rad(45)), C.gold, Enum.Material.Fabric, GHOST)
	part(g, Vector3.new(1.2, 1.2, 0.16), base * CFrame.new(0, -3.9, -0.45) * CFrame.Angles(0, 0, math.rad(45)), C.crystal, Enum.Material.Neon, GHOST)
end

local function torch(side, along)
	local g = group("WallTorch", walls)
	local pos, n = onWall(side, along, 8)
	local base = frameAt(pos, n)
	part(g, Vector3.new(0.8, 1.2, 0.3), base * CFrame.new(0, 0, -0.15), C.iron, Enum.Material.Metal, GHOST)
	part(g, Vector3.new(0.25, 0.25, 1.2), base * CFrame.new(0, 0, -0.75), C.iron, Enum.Material.Metal, GHOST)
	part(g, Vector3.new(0.35, 1.8, 0.35), base * CFrame.new(0, 0.6, -1.3) * CFrame.Angles(math.rad(-15), 0, 0), C.darkWood, Enum.Material.Wood, GHOST)
	fire(g, (base * CFrame.new(0, 1.7, -1.55)).Position, 1.6, 16)
end

for _, z in { -32, -16, 16, 32 } do
	banner("L", z)
	banner("R", z)
end
for _, x in { -40, -12, 12, 40 } do
	banner("B", x)
end
banner("F", -11.5)
banner("F", 11.5)
for _, z in { -40, -24, 0, 24, 44 } do
	torch("L", z)
	torch("R", z)
end
for _, x in { -48, -26, -4, 4, 26, 48 } do
	torch("B", x)
end
for _, x in { -9.5, 9.5 } do
	torch("F", x)
end

local function brazier(pos)
	local g = group("Brazier", walls)
	part(g, Vector3.new(2.2, 0.5, 2.2), CFrame.new(pos + Vector3.new(0, 0.25, 0)), C.stone, Enum.Material.Slate)
	part(g, Vector3.new(1.4, 2.8, 1.4), CFrame.new(pos + Vector3.new(0, 1.9, 0)), C.stone, Enum.Material.Slate)
	cyl(g, 0.9, 2.8, CFrame.new(pos + Vector3.new(0, 3.6, 0)) * UP, C.iron, Enum.Material.Metal)
	cyl(g, 0.1, 2.3, CFrame.new(pos + Vector3.new(0, 4.06, 0)) * UP, Color3.fromRGB(255, 120, 40), Enum.Material.Neon, GHOST)
	fire(g, pos + Vector3.new(0, 4.3, 0), 3, 20)
end
for _, sx in { -1, 1 } do
	for _, sz in { -1, 1 } do
		brazier(Vector3.new(sx * 12.5, 0.3, sz * 12.5))
	end
end

-- tower flags: on each corner pavilion roof
local flags = group("TowerFlags")
for _, pav in fort.Towers:GetChildren() do
	local cf, size = pav:GetBoundingBox()
	local top = Vector3.new(cf.Position.X, cf.Position.Y + size.Y / 2, cf.Position.Z)
	part(flags, Vector3.new(0.35, 7, 0.35), CFrame.new(top + Vector3.new(0, 3.3, 0)), C.darkWood, Enum.Material.Wood, GHOST)
	ball(flags, 0.7, top + Vector3.new(0, 6.9, 0), C.gold, Enum.Material.Metal, GHOST)
	local outward = Vector3.new(math.sign(top.X), 0, 0)
	local flagCf = CFrame.new(top + Vector3.new(0, 5.4, 0) + outward * 2.5)
	part(flags, Vector3.new(5, 2.8, 0.12), flagCf, C.red, Enum.Material.Fabric, GHOST)
	part(flags, Vector3.new(1.2, 1.2, 0.14), flagCf * CFrame.Angles(0, 0, math.rad(45)), C.gold, Enum.Material.Fabric, GHOST)
end

root.Parent = fort
local n = 0
for _, d in root:GetDescendants() do
	if d:IsA("BasePart") then
		n += 1
	end
end
return "Decor parts: " .. n
