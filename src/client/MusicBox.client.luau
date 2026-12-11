--!strict
-- 音乐盒声：蓝花引到的那个额外撤离点里，有一段很轻、慢慢循环的小旋律。
-- 声音是 3D 的（挂在撤离点里的看不见的零件上），离得越近越清楚，隔两三个房间能隐约听到。
-- 用内置的「叮」声换音高拼出来，再滤掉高频，听起来像旧音乐盒。

local RunService = game:GetService("RunService")

local PING = "rbxasset://sounds/electronicpingshort.wav"
-- 一段原创的小调摇篮曲（半音数，0 = 基准音）；0.5 拍 = 一个格子
local TUNE = { 12, 7, 9, 7, 4, 5, 4, 0, 2, 4, 5, 7, 4, -1, 0, -1 }
local BEAT = 0.42
local VOLUME = 0.35

type Box = { spot: BasePart, sounds: { Sound }, i: number }
local boxes: { [BasePart]: Box } = {}

local function make(spot: BasePart)
	local list = {}
	for _ = 1, 4 do
		local s = Instance.new("Sound")
		s.SoundId = PING
		s.Volume = VOLUME
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = 12
		s.RollOffMaxDistance = 170
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = -24
		eq.MidGain = -4
		eq.LowGain = 2
		eq.Parent = s
		local rv = Instance.new("ReverbSoundEffect")
		rv.DecayTime = 1.6
		rv.WetLevel = -6
		rv.Parent = s
		s.Parent = spot
		table.insert(list, s)
	end
	boxes[spot] = { spot = spot, sounds = list, i = 0 }
end

local function track(d: Instance)
	if d:IsA("BasePart") and d.Name == "MusicBoxSpot" then
		make(d)
	end
end
for _, d in workspace:GetDescendants() do
	track(d)
end
workspace.DescendantAdded:Connect(track)

local acc = 0
local step = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < BEAT then
		return
	end
	acc -= BEAT
	step += 1
	-- 每唱完一遍停 4 拍
	local pos = (step - 1) % (#TUNE + 4) + 1
	if pos > #TUNE then
		return
	end
	local n = TUNE[pos]
	for spot, b in boxes do
		if not spot.Parent then
			boxes[spot] = nil
			continue
		end
		b.i = b.i % #b.sounds + 1
		local s = b.sounds[b.i]
		s.PlaybackSpeed = 2 ^ ((n - 5) / 12)
		s.TimePosition = 0
		s:Play()
	end
end)
