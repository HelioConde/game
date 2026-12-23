--!strict
-- Boneco provisório de blocos. Sem animação de verdade: só poses, o bastante
-- para ler a luta. "flat" vai de 0 (3D) a 1 (figurinha).

local Workspace = game:GetService("Workspace")

export type Pose = {
	hip: number, -- sobe/desce o corpo
	lean: number, -- inclina para trás (+) ou frente (-)
	tilt: number, -- inclina de lado
	armR: number,
	armL: number,
	legR: number,
	legL: number,
	spread: number, -- abre braços e pernas (estrela)
}

export type Limb = { part: Part, size: Vector3, joint: Vector3, offset: Vector3, key: string }

export type Doll = {
	model: Model,
	highlight: Highlight,
	limbs: { Limb },
	pose: Pose,
	flat: number,
	flash: number,
	scale: number,
}

local Doll = {}

local THIN = 0.06
local HIP = 2.2
local INK = Color3.fromRGB(20, 16, 30)

function Doll.pose(): Pose
	return { hip = 0, lean = 0, tilt = 0, armR = 0, armL = 0, legR = 0, legL = 0, spread = 0 }
end

function Doll.new(color: Color3, dark: Color3, scale: number): Doll
	local model = Instance.new("Model")
	model.Name = "Boneco"
	local limbs: { Limb } = {}
	local skin = Color3.fromRGB(255, 214, 170)
	local black = Color3.fromRGB(30, 26, 40)

	local function add(key: string, size: Vector3, joint: Vector3, offset: Vector3, c: Color3)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = size * scale
		p.Color = c
		p.Parent = model
		table.insert(limbs, {
			part = p,
			size = size * scale,
			joint = joint * scale,
			offset = offset * scale,
			key = key,
		})
	end

	add("body", Vector3.new(2, 2, 1.2), Vector3.zero, Vector3.new(0, 1, 0), color)
	add("body", Vector3.new(1.9, 1.7, 1.7), Vector3.zero, Vector3.new(0, 2.85, 0), skin)
	add("body", Vector3.new(2, 0.6, 1.8), Vector3.zero, Vector3.new(0, 3.75, 0.05), dark)
	-- os olhos passam das laterais da cabeça para aparecer também de perfil
	add("body", Vector3.new(0.5, 0.6, 0.3), Vector3.zero, Vector3.new(0.73, 2.95, -0.75), black)
	add("body", Vector3.new(0.5, 0.6, 0.3), Vector3.zero, Vector3.new(-0.73, 2.95, -0.75), black)
	add(
		"armR",
		Vector3.new(0.8, 1.5, 0.8),
		Vector3.new(1.4, 1.8, 0),
		Vector3.new(0, -0.6, 0),
		color
	)
	add(
		"armL",
		Vector3.new(0.8, 1.5, 0.8),
		Vector3.new(-1.4, 1.8, 0),
		Vector3.new(0, -0.6, 0),
		color
	)
	add("armR", Vector3.new(1.1, 1.1, 1.1), Vector3.new(1.4, 1.8, 0), Vector3.new(0, -1.7, 0), dark)
	add(
		"armL",
		Vector3.new(1.1, 1.1, 1.1),
		Vector3.new(-1.4, 1.8, 0),
		Vector3.new(0, -1.7, 0),
		dark
	)
	add("legR", Vector3.new(0.9, 2.2, 0.9), Vector3.new(0.52, 0, 0), Vector3.new(0, -1.1, 0), dark)
	add("legL", Vector3.new(0.9, 2.2, 0.9), Vector3.new(-0.52, 0, 0), Vector3.new(0, -1.1, 0), dark)

	local highlight = Instance.new("Highlight")
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 1
	highlight.OutlineColor = INK
	highlight.OutlineTransparency = 0
	highlight.Parent = model
	model.Parent = Workspace

	return {
		model = model,
		highlight = highlight,
		limbs = limbs,
		pose = Doll.pose(),
		flat = 0,
		flash = 0,
		scale = scale,
	}
end

-- front = true achata de frente para a câmera (pose de "esborrachado");
-- senão achata de perfil, que é como se luta no 2D.
function Doll.draw(
	doll: Doll,
	pos: Vector3,
	dir: Vector3,
	target: Pose,
	flat: number,
	front: boolean,
	dt: number
)
	local k = 1 - math.exp(-28 * dt)
	local cur = doll.pose :: any
	for key, value in target :: any do
		cur[key] += (value - cur[key]) * k
	end
	doll.flat += (flat - doll.flat) * (1 - math.exp(-16 * dt))
	doll.flash = math.max(0, doll.flash - dt)

	local p = doll.pose
	local depth = 1 - doll.flat * (1 - THIN)
	-- no achatado, rotações para fora do plano deixariam o boneco furando a parede
	local pitch = if front then 1 - doll.flat else 1
	local side = if front then 1 else 1 - doll.flat
	local scale = if front then Vector3.new(1, 1, depth) else Vector3.new(depth, 1, 1)

	local base = CFrame.lookAt(pos, pos + dir)
	local hips = CFrame.new(0, (HIP + p.hip) * doll.scale, 0)
		* CFrame.Angles(p.lean * pitch, 0, p.tilt * side)
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}
	for i, limb in doll.limbs do
		local swing, out = 0, 0
		if limb.key ~= "body" then
			swing = cur[limb.key]
			local sign = if limb.joint.X > 0 then 1 else -1
			out = p.spread * sign * (if limb.key == "armR" or limb.key == "armL" then 1.9 else 0.7)
		end
		local cf = hips
			* CFrame.new(limb.joint)
			* CFrame.Angles(swing * pitch, 0, out * side)
			* CFrame.new(limb.offset)
		local size = limb.size * scale
		if not limb.part.Size:FuzzyEq(size, 0.001) then
			limb.part.Size = size
		end
		parts[i] = limb.part
		frames[i] = base * (cf.Rotation + cf.Position * scale)
	end
	Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)

	doll.highlight.FillTransparency = if doll.flash > 0 then 0.15 else 1
	-- contorno preto no 3D (traço de anime), branco de adesivo no 2D
	doll.highlight.OutlineColor = INK:Lerp(Color3.new(1, 1, 1), doll.flat)
end

function Doll.destroy(doll: Doll)
	doll.model:Destroy()
end

return Doll
