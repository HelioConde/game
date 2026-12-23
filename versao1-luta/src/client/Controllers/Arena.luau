--!strict
-- Arena de teste: chão e quatro paredes lisas, uma cor para cada.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Walls = require(ReplicatedStorage.Shared.Walls)

local Arena = {}

local COLORS = {
	Color3.fromRGB(150, 84, 214),
	Color3.fromRGB(58, 134, 230),
	Color3.fromRGB(38, 172, 132),
	Color3.fromRGB(240, 150, 52),
}

local folders: { Folder } = {}
local hidden: { boolean } = {}

local function block(parent: Instance, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Parent = parent
	return p
end

-- CFrame colado na parede: X = direita, Y = cima, Z = para dentro da arena.
function Arena.wallCFrame(index: number, u: number, v: number, off: number): CFrame
	local w = Walls.list[index]
	local x, y, z = Walls.point(w, u, v, off)
	return CFrame.fromMatrix(
		Vector3.new(x, y, z),
		Vector3.new(w.tx, 0, w.tz),
		Vector3.yAxis,
		Vector3.new(w.nx, 0, w.nz)
	)
end

function Arena.folder(index: number): Folder
	return folders[index]
end

function Arena.build()
	local root = Instance.new("Folder")
	root.Name = "Arena"
	local size = Walls.HALF * 2
	block(root, Vector3.new(size, 1, size), CFrame.new(0, -0.5, 0), Color3.fromRGB(74, 72, 92))
	-- linhas do chão: ajudam a perceber distância e velocidade
	for i = -2, 2 do
		local line = Color3.fromRGB(96, 94, 118)
		block(root, Vector3.new(0.3, 0.05, size), CFrame.new(i * 10, 0.02, 0), line)
		block(root, Vector3.new(size, 0.05, 0.3), CFrame.new(0, 0.02, i * 10), line)
	end
	for i = 1, #Walls.list do
		local folder = Instance.new("Folder")
		folder.Name = Walls.list[i].name
		folder.Parent = root
		folders[i] = folder
		hidden[i] = false
		local cf = Arena.wallCFrame(i, 0, Walls.HEIGHT / 2, -0.5)
		block(folder, Vector3.new(size, Walls.HEIGHT, 1), cf, COLORS[i])
		local base = Arena.wallCFrame(i, 0, 0.25, 0.05)
		block(folder, Vector3.new(size, 0.5, 0.1), base, Color3.new(1, 1, 1))
	end
	root.Parent = Workspace
end

-- Some com as paredes que ficam entre a câmera e a luta.
function Arena.update(camera: Vector3)
	for i, w in Walls.list do
		local hide = (camera.X - w.cx) * w.nx + (camera.Z - w.cz) * w.nz < 0.5
		if hide ~= hidden[i] then
			hidden[i] = hide
			for _, item in folders[i]:GetDescendants() do
				if item:IsA("BasePart") then
					item.LocalTransparencyModifier = if hide then 1 else 0
				elseif item:IsA("Highlight") then
					item.Enabled = not hide
				end
			end
		end
	end
end

function Arena.clearStickers()
	for _, folder in folders do
		for _, item in folder:GetChildren() do
			if item:GetAttribute("Sticker") then
				item:Destroy()
			end
		end
	end
end

return Arena
