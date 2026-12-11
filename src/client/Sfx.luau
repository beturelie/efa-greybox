--!strict
-- 音效。每种声音一个槽（Config.Sounds）：
--   槽里填了素材库 ID 就播那个声音；留空就用 Roblox 内置的临时声音（只是占位）。
-- 防延迟：所有声音开局就建好、预加载，按键当帧在本机直接 Play，不经过服务器，也不临时 Clone。
-- 注意：Studio 里测试本身会有约 0.1 秒的声音延迟（Roblox 开发者论坛多人实测），发布后的正式游戏里会小很多。

local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Sfx = {}

local PING = "rbxasset://sounds/electronicpingshort.wav"
local CLICK = "rbxasset://sounds/clickfast.wav"
local SWOOSH = "rbxasset://sounds/swoosh.wav"
local THUD = "rbxasset://sounds/action_jump_land.mp3"

local pool: { [string]: { Sound } } = {}
local cursor: { [string]: number } = {}
local function ensure(id: string)
	if pool[id] then
		return
	end
	local list = {}
	for _ = 1, 5 do
		local s = Instance.new("Sound")
		s.SoundId = id
		-- 去掉尖锐的高频（Lydia：Roblox 自带的叮、咔哒太刺耳），声音变圆、变闷一点
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = -22
		eq.MidGain = -5
		eq.LowGain = 3
		eq.Parent = s
		s.Parent = SoundService
		table.insert(list, s)
	end
	pool[id] = list
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
	end)
end
for _, id in { PING, CLICK, SWOOSH, THUD } do
	ensure(id)
end

local function play(id: string, volume: number, speed: number)
	ensure(id)
	local list = pool[id]
	local i = ((cursor[id] or 0) % #list) + 1
	cursor[id] = i
	local s = list[i]
	s.Volume = volume
	s.PlaybackSpeed = speed
	s.TimePosition = 0
	s:Play()
end

local function semi(n: number): number
	return 2 ^ (n / 12)
end

local function arpeggio(notes: { number }, gap: number, volume: number)
	task.spawn(function()
		for _, n in notes do
			play(PING, volume, semi(n))
			task.wait(gap)
		end
	end)
end

-- 槽：自定义 ID（能加载成功才用）
local slots: { [string]: { id: string, volume: number, ok: boolean } } = {}
function Sfx.setSlot(key: string, id: string)
	local def
	for _, d in Config.Sounds do
		if d.key == key then
			def = d
		end
	end
	if not def then
		return
	end
	id = string.gsub(id, "%s", "")
	if id ~= "" and tonumber(id) then
		id = "rbxassetid://" .. id
	end
	def.id = id
	if id == "" then
		slots[key] = nil
		return
	end
	ensure(id)
	slots[key] = { id = id, volume = def.volume, ok = true }
	task.spawn(function()
		local s = pool[id][1]
		local t0 = os.clock()
		while not s.IsLoaded and os.clock() - t0 < 6 do
			task.wait(0.1)
		end
		if not s.IsLoaded then
			warn(string.format("[EFA] 音效「%s」的 ID %s 加载不了（可能不是公开声音），先用内置的", def.name, id))
			if slots[key] and slots[key].id == id then
				slots[key].ok = false
			end
		end
	end)
end
for _, d in Config.Sounds do
	if d.id ~= "" then
		Sfx.setSlot(d.key, d.id)
	end
end

-- 返回 true = 用了自定义声音
local function custom(key: string): boolean
	local s = slots[key]
	if s and s.ok then
		play(s.id, s.volume, 1)
		return true
	end
	return false
end

-- 拾取：很轻的一下「嗒」，和提示音（叮）分开
function Sfx.pickup()
	if not custom("pickup") then
		play(CLICK, 0.12, 0.75)
	end
end

function Sfx.pickupHigh()
	if not custom("pickupHigh") then
		play(CLICK, 0.14, 0.75)
		task.delay(0.07, function()
			play(CLICK, 0.12, 1.0)
		end)
	end
end

-- 超高价值：一串亮的上行音
function Sfx.pickupSuper()
	if not custom("pickupSuper") then
		play(CLICK, 0.14, 0.75)
		arpeggio({ 0, 7, 12, 19 }, 0.06, 0.22)
	end
end

-- 提示：解锁、复活点、换班
function Sfx.notify()
	if not custom("notify") then
		arpeggio({ -12, -5, 0 }, 0.08, 0.22)
	end
end
Sfx.unlock = Sfx.notify

function Sfx.deposit()
	if not custom("deposit") then
		arpeggio({ -12, -8, -5, 0 }, 0.09, 0.3)
	end
end

function Sfx.quotaMet()
	if not custom("quotaMet") then
		task.spawn(function()
			for _, n in { -12, -8, -5, 0, -5, 0, 4, 7, 12 } do
				play(PING, 0.35, semi(n))
				task.wait(0.11)
			end
		end)
	end
end

function Sfx.drop()
	play(SWOOSH, 0.2, 0.8)
end

function Sfx.denied()
	play(CLICK, 0.2, 0.5)
end

function Sfx.tick(urgency: number)
	play(CLICK, 0.05 + 0.06 * urgency, 0.6 + 0.3 * urgency)
end

function Sfx.knock()
	if not custom("knock") then
		play(THUD, 0.5, 0.7)
		play(SWOOSH, 0.3, 0.6)
	end
end

-- 重箱子落地：沉闷的一声
function Sfx.boxThud(strength: number?)
	local k = math.clamp(strength or 1, 0.3, 1)
	local s = slots.boxThud
	if s and s.ok then
		play(s.id, s.volume * k, 1)
	else
		play(THUD, 0.7 * k, 0.45)
	end
end

function Sfx.boxReturn()
	if not custom("boxReturn") then
		play(SWOOSH, 0.3, 0.55)
	end
end

function Sfx.lifeLost()
	if not custom("lifeLost") then
		arpeggio({ -5, -9, -14 }, 0.12, 0.22)
	end
end

-- 坐滑梯：一长段呼啸
function Sfx.slide()
	if not custom("slide") then
		play(SWOOSH, 0.35, 0.5)
		task.delay(1.6, function()
			play(SWOOSH, 0.3, 0.6)
		end)
		task.delay(3.2, function()
			play(SWOOSH, 0.3, 0.7)
		end)
	end
end

function Sfx.heal()
	do
		return -- Lydia：回血不要任何声音
	end
	play(PING, 0.08, semi(0))
end

-- 紫雾：音量用面板里 Config.Fog 的值
local function slotPlay(key: string, volume: number, speed: number): boolean
	local s = slots[key]
	if s and s.ok then
		play(s.id, volume, speed)
		return true
	end
	return false
end

function Sfx.drainTick()
	local v = Config.Fog.TickVolume
	if v <= 0 then
		return
	end
	if not slotPlay("drainTick", v, 0.95 + math.random() * 0.1) then
		play(CLICK, v * 0.8, 0.45)
		task.delay(0.03, function()
			play(SWOOSH, v * 0.35, 1.8)
		end)
	end
end

function Sfx.heartbeat(speed: number?)
	local v = Config.Fog.HeartVolume
	if v <= 0 then
		return
	end
	local k = speed or 1
	if not slotPlay("heartbeat", v, k) then
		play(THUD, v * 1.4, 0.35 * k)
		task.delay(0.16 / k, function()
			play(THUD, v, 0.3 * k)
		end)
	end
end

-- 嗡嗡声是循环的：进雾开、出雾关
local humSound: Sound? = nil
function Sfx.setHum(on: boolean)
	local v = Config.Fog.HumVolume
	local s = slots.fogHum
	if not (s and s.ok) then
		if humSound then
			humSound:Stop()
		end
		return
	end
	if not humSound or humSound.SoundId ~= s.id then
		if humSound then
			humSound:Destroy()
		end
		local hs = Instance.new("Sound")
		hs.SoundId = s.id
		hs.Looped = true
		hs.Parent = SoundService
		humSound = hs
	end
	local hs = humSound :: Sound
	hs.Volume = v
	if on and v > 0 then
		if not hs.IsPlaying then
			hs:Play()
		end
	elseif hs.IsPlaying then
		hs:Stop()
	end
end
function Sfx.fogHum()
	Sfx.setHum(true)
	task.delay(3, function()
		Sfx.setHum(false)
	end)
end

-- 达标：全屏庆祝
function Sfx.celebrate()
	if not custom("celebrate") then
		task.spawn(function()
			for _, n in { 0, 4, 7, 12, 7, 12, 16, 19, 24 } do
				play(PING, 0.4, semi(n - 12))
				task.wait(0.09)
			end
			play(PING, 0.45, semi(12))
			play(PING, 0.35, semi(7))
		end)
	end
end

-- 额外撤离点大门打开：一段欢快的小旋律
function Sfx.gateOpen()
	if not custom("gateOpen") then
		task.spawn(function()
			local tune = { 0, 4, 7, 4, 9, 7, 12, 11, 12, 16, 19 }
			local lens = { 0.11, 0.11, 0.11, 0.11, 0.16, 0.11, 0.22, 0.11, 0.11, 0.16, 0.4 }
			for i, n in tune do
				play(PING, 0.38, semi(n - 5))
				if i == #tune then
					play(PING, 0.3, semi(n - 12))
				end
				task.wait(lens[i])
			end
		end)
	end
end

function Sfx.challengeStart()
	if not custom("challengeStart") then
		arpeggio({ 0, 5, 10 }, 0.07, 0.3)
	end
end

function Sfx.lever()
	if not custom("lever") then
		play(CLICK, 0.35, 0.45)
		play(PING, 0.18, semi(7))
	end
end

function Sfx.challengeFail()
	if not custom("challengeFail") then
		arpeggio({ 0, -4, -8 }, 0.12, 0.28)
	end
end

function Sfx.coin()
	if not custom("coin") then
		arpeggio({ 12, 19 }, 0.07, 0.3)
	end
end

-- 节拍平台：倒数的「嗒」（越来越高）和换组的「咚」
function Sfx.beatTick(i: number)
	play(CLICK, 0.22, 0.7 + 0.12 * i)
	play(PING, 0.12, semi(-7 + 2 * i))
end
function Sfx.beatSwitch()
	play(PING, 0.28, semi(-12))
	play(THUD, 0.25, 1.3)
end

-- 试听（面板用）
function Sfx.preview(key: string)
	local f = (Sfx :: any)[key]
	if typeof(f) == "function" then
		f()
	end
end

return Sfx
