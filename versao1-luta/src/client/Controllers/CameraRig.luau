--!strict
-- A câmera é o truque do jogo: atrás do jogador no 3D, de frente para a parede
-- e quase sem perspectiva no 2D.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Walls = require(ReplicatedStorage.Shared.Walls)

local FOV_3D, FOV_2D = 62, 16
local HEIGHT_3D, HEIGHT_2D = 21, 23 -- altura visível, em studs
local WIDTH_2D = 34
local SIDE = math.rad(24) -- câmera de lado, para o jogador não tampar o inimigo

local CameraRig = {}

local yaw = 0
local blend = 0
local focus = Vector3.new(0, 4, 0)
local shake = 0

function CameraRig.reset()
	yaw = 0
	blend = 0
	focus = Vector3.new(0, 4, 0)
end

function CameraRig.shake(amount: number)
	shake = math.max(shake, amount)
end

-- Converte o direcional da tela para uma direção no mundo.
function CameraRig.toWorld(x: number, y: number): (number, number)
	local s, c = math.sin(yaw), math.cos(yaw)
	return x * c - y * s, -x * s - y * c
end

function CameraRig.update(me: Vector3, foe: Vector3, wall: number?, dt: number): Vector3
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable

	local target: Vector3
	if wall then
		local mid = (me + foe) / 2
		local w = Walls.list[wall]
		local u = math.clamp(Walls.project(w, mid.X, mid.Z), -12, 12)
		local x, y, z = Walls.point(w, u, math.clamp(mid.Y * 0.6 + 7, 8, 13), 0)
		target = Vector3.new(x, y, z)
	else
		target = me:Lerp(foe, 0.42) + Vector3.new(0, 3, 0)
		local flatDir = Vector3.new(foe.X - me.X, 0, foe.Z - me.Z)
		if flatDir.Magnitude > 2 then
			local want = math.atan2(-flatDir.X, -flatDir.Z)
			local diff = (want - yaw + math.pi) % (2 * math.pi) - math.pi
			-- perto demais o ângulo muda rápido: gira mais devagar para não enjoar
			local speed = math.clamp(flatDir.Magnitude / 4, 0.6, 3.2)
			yaw += diff * (1 - math.exp(-speed * dt))
		end
	end
	focus = focus:Lerp(target, 1 - math.exp(-9 * dt))

	local goal = if wall then 1 else 0
	local step = dt / 0.5
	blend += math.clamp(goal - blend, -step, step)
	local e = blend * blend * (3 - 2 * blend)

	local rot = CFrame.Angles(0, yaw + SIDE, 0) * CFrame.Angles(math.rad(-24), 0, 0)
	if wall then
		local w = Walls.list[wall]
		CameraRig.lastWall = CFrame.Angles(0, math.atan2(w.nx, w.nz), 0)
	end
	rot = rot:Lerp(CameraRig.lastWall, e)

	local view = camera.ViewportSize
	local aspect = view.X / math.max(1, view.Y)
	local fov = FOV_3D + (FOV_2D - FOV_3D) * e
	local height = HEIGHT_3D + (math.max(HEIGHT_2D, WIDTH_2D / aspect) - HEIGHT_3D) * e
	local distance = height / 2 / math.tan(math.rad(fov / 2))

	shake = math.max(0, shake - dt * 4 * math.max(shake, 0.2))
	local jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * shake

	local cf = CFrame.new(focus) * rot * CFrame.new(jitter + Vector3.new(0, 0, distance))
	camera.FieldOfView = fov
	camera.CFrame = cf
	camera.Focus = CFrame.new(focus)
	return cf.Position
end

CameraRig.lastWall = CFrame.identity

return CameraRig
