--!strict
-- Números de dano. Cada um procura um lugar livre perto do golpe, então dois "5"
-- seguidos nunca viram "55". Os textos são reaproveitados, sem criar nem destruir.

local Workspace = game:GetService("Workspace")

local Ui = require("./Ui")

local Numbers = {}

type Number = {
	label: TextLabel,
	alive: boolean,
	t: number,
	x: number, -- centro, em pixels
	y: number,
	w: number,
	h: number,
}

local MAX = 14 -- na tela ao mesmo tempo
local LIFE, POP, FADE = 0.7, 0.1, 0.1
local RISE = 0.07 -- alturas de tela por segundo; igual para todos, para não se alcançarem
local ROWS = 5
local SLANT = -7 -- números inclinados, como golpe
local TOP = 0.2 -- acima disto fica o caminho da masmorra

local layer: Frame
local pool: { Number } = {}

-- Também ao refazer a tela: os textos antigos foram embora com ela.
function Numbers.start(parent: Frame)
	layer = parent
	table.clear(pool)
end

local function taken(x: number, y: number, w: number, h: number): Number?
	for _, n in pool do
		if n.alive and math.abs(n.x - x) < (n.w + w) / 2 and math.abs(n.y - y) < (n.h + h) / 2 then
			return n
		end
	end
	return nil
end

-- Do ponto do golpe para os lados e depois para cima.
local function place(x: number, y: number, w: number, h: number, view: Vector2): (number, number)
	for row = 0, ROWS - 1 do
		for _, side in { 0, 1, -1 } do
			local px, py = x + side * (w + 2), y - row * (h + 2)
			local inside = px > w / 2 and px < view.X - w / 2 and py > view.Y * TOP
			if inside and not taken(px, py, w, h) then
				return px, py
			end
		end
	end
	-- tudo cheio: o novo vale mais que os velhos
	local old = taken(x, y, w, h)
	while old do
		old.alive = false
		old.label.Visible = false
		old = taken(x, y, w, h)
	end
	return x, y
end

local function take(): Number
	local oldest: Number? = nil
	for _, n in pool do
		if not n.alive then
			return n
		elseif not oldest or n.t > oldest.t then
			oldest = n
		end
	end
	if oldest and #pool >= MAX then
		return oldest
	end
	local label = Ui.write({ frame = layer, w = 1, h = 1 }, 0, 0, 0, 0, "", Ui.WHITE)
	Ui.outline(label, Ui.NIGHT, 3)
	label.Rotation = SLANT
	label.AnchorPoint = Ui.MID
	label.SizeConstraint = Enum.SizeConstraint.RelativeYY
	local new = { label = label, alive = false, t = 0, x = 0, y = 0, w = 0, h = 0 }
	table.insert(pool, new)
	return new
end

local function draw(n: Number, height: number)
	local k = if n.t < POP then 1.35 - 0.35 * n.t / POP else math.clamp((LIFE - n.t) / FADE, 0, 1)
	n.label.Position = UDim2.fromOffset(n.x, n.y)
	n.label.Size = UDim2.fromScale(n.w / height * k, n.h / height * k)
end

-- point em pixels; size é a altura do texto em alturas de tela.
function Numbers.show(point: Vector3, text: string, size: number, color: Color3)
	local view = Workspace.CurrentCamera.ViewportSize
	local n = take()
	n.alive = false -- se veio de um antigo, o lugar dele está livre
	n.w, n.h = (#text * 0.66 + 0.25) * size * view.Y, size * view.Y
	n.x, n.y = place(point.X, point.Y, n.w, n.h, view)
	n.t = 0
	n.alive = true
	n.label.Text = text
	n.label.TextColor3 = color
	n.label.Visible = true
	draw(n, view.Y)
end

function Numbers.update(dt: number)
	local height = Workspace.CurrentCamera.ViewportSize.Y
	for _, n in pool do
		if n.alive then
			n.t += dt
			n.y -= RISE * height * dt
			if n.t >= LIFE then
				n.alive = false
				n.label.Visible = false
			else
				draw(n, height)
			end
		end
	end
end

return Numbers
