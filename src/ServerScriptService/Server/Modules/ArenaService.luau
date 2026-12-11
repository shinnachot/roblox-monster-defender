-- ArenaService: สนามรบ + แสงตามด่าน (Sprint 2 งานที่ 0)
-- สนามรบของแต่ละด่านเป็นโมเดลใน ServerStorage.Arenas (Stage1..Stage5) วางลงเป็น workspace.Map.Arena
--   ป้อม ฐาน จุดเกิด monster และขอบแผนที่อยู่ใน workspace.Map ตลอด ไม่สลับ
--   ยังไม่มีโมเดลของด่านไหน -> ใช้ Stage1 แทน
-- แสง: ตั้งค่า Lighting + Lighting.Atmosphere ตาม Config.Stages[stage]
-- เสียงบรรยากาศ: workspace attribute "Ambience" = SoundId (MusicController ฝั่ง client เล่นวน)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Lighting = game:GetService("Lighting")

local Config = require(ReplicatedStorage.Shared.GameConfig)

local ArenaService = {}

local ARENA_NAME = "Arena"
local arenas = ServerStorage:WaitForChild("Arenas")
local map = workspace:WaitForChild("Map")
local loadedTemplate = nil -- ชื่อโมเดลที่วางอยู่ตอนนี้

local function stageConfig(stage)
	return Config.Stages[stage] or Config.Stages[1]
end

local function applyProps(instance, props)
	if not instance or not props then
		return
	end
	for key, value in props do
		local ok, err = pcall(function()
			instance[key] = value
		end)
		if not ok then
			warn("[ArenaService] cannot set", instance.Name, key, err)
		end
	end
end

-- วางสนามรบ + ตั้งแสงของด่าน (เรียกซ้ำด้วยด่านเดิมได้ ไม่ clone ใหม่)
function ArenaService.Load(stage)
	local cfg = stageConfig(stage)
	local template = arenas:FindFirstChild(cfg.Arena) or arenas:FindFirstChild(Config.Stages[1].Arena)
	local current = map:FindFirstChild(ARENA_NAME)
	if template and (template.Name ~= loadedTemplate or not current) then
		local arena = template:Clone()
		arena.Name = ARENA_NAME
		arena:SetAttribute("Template", template.Name)
		arena.Parent = map -- วางของใหม่ก่อนลบของเก่า: พื้นไม่หายใต้เท้าผู้เล่น
		if current then
			current:Destroy()
		end
		loadedTemplate = template.Name
	elseif not template then
		warn("[ArenaService] no arena model for stage", stage)
	end

	applyProps(Lighting, cfg.Lighting)
	applyProps(Lighting:FindFirstChildOfClass("Atmosphere"), cfg.Atmosphere)
	workspace:SetAttribute("Ambience", cfg.Ambience)
	workspace:SetAttribute("Weather", cfg.Weather) -- Client/Weather
	workspace:SetAttribute("ArenaStage", stage)
end

function ArenaService.Init()
	ArenaService.Load(1)
end

return ArenaService
