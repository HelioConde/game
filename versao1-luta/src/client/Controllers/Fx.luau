--!strict
-- Impacto barato: faísca de blocos e sons que já vêm com o Roblox.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Fx = {}

local SOUNDS: { [string]: { id: string, volume: number, speed: number } } = {
	swing = { id = "rbxasset://sounds/swordslash.wav", volume = 0.25, speed = 1.3 },
	hit = { id = "rbxasset://sounds/snap.mp3", volume = 0.7, speed = 1 },
	heavy = { id = "rbxasset://sounds/collide.wav", volume = 1, speed = 0.8 },
	splat = { id = "rbxasset://sounds/splat.wav", volume = 1, speed = 0.9 },
	jump = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.35, speed = 1.2 },
	perfect = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.6, speed = 1.4 },
	alert = { id = "rbxasset://sounds/clickfast.wav", volume = 0.8, speed = 0.8 },
	win = { id = "rbxasset://sounds/victory.wav", volume = 0.5, speed = 1 },
}

local loaded: { [string]: Sound } = {}

function Fx.start()
	for name, def in SOUNDS do
		local s = Instance.new("Sound")
		s.Name = name
		s.SoundId = def.id
		s.Volume = def.volume
		s.Parent = SoundService
		loaded[name] = s
	end
end

function Fx.sound(name: string)
	local s = loaded[name]
	s.PlaybackSpeed = SOUNDS[name].speed * (0.92 + math.random() * 0.16)
	s.TimePosition = 0
	s:Play()
end

function Fx.spark(at: Vector3, big: boolean, color: Color3)
	local count = if big then 9 else 5
	local reach = if big then 6 else 3
	local info =
		TweenInfo.new(if big then 0.35 else 0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _ = 1, count do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Size = Vector3.one * (if big then 0.8 else 0.5)
		p.CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		p.Parent = Workspace
		local goal = p.CFrame * CFrame.new(0, 0, -reach * (0.5 + math.random() * 0.5))
		TweenService:Create(p, info, { CFrame = goal, Size = Vector3.one * 0.05 }):Play()
		task.delay(info.Time, p.Destroy, p)
	end
end

return Fx
