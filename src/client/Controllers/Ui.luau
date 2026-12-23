--!strict
-- Peças de tela usadas por todas as telas: quadro, texto, botão, letra da nota e
-- desenho das peças de roupa com os mesmos blocos que o boneco veste.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Outfits = require(ReplicatedStorage.Shared.Outfits)

local Ui = {
	WHITE = Color3.new(1, 1, 1),
	INK = Color3.fromRGB(28, 24, 40),
	SLATE = Color3.fromRGB(62, 58, 84),
	GREY = Color3.fromRGB(176, 172, 196),
	YELLOW = Color3.fromRGB(255, 214, 64),
	GREEN = Color3.fromRGB(70, 200, 110),
	ORANGE = Color3.fromRGB(240, 130, 40),
	BLUE = Color3.fromRGB(64, 160, 255),
	GOLD = Color3.fromRGB(255, 200, 70),
	MID = Vector2.new(0.5, 0.5),
}

-- Letra da nota, da pior para a melhor.
Ui.LETTERS = {
	F = { place = 1, color = Color3.fromRGB(170, 170, 185) },
	E = { place = 2, color = Color3.fromRGB(205, 205, 215) },
	D = { place = 3, color = Color3.fromRGB(150, 215, 170) },
	C = { place = 4, color = Color3.fromRGB(80, 220, 120) },
	B = { place = 5, color = Color3.fromRGB(64, 160, 255) },
	A = { place = 6, color = Color3.fromRGB(190, 110, 255) },
	S = { place = 7, color = Color3.fromRGB(255, 214, 64) },
	SS = { place = 8, color = Color3.fromRGB(255, 110, 60) },
} :: { [string]: { place: number, color: Color3 } }

-- Desafio da masmorra. `reward` é o texto do prêmio, já pronto.
export type Mission = {
	text: string,
	progress: string,
	done: boolean,
	claimed: boolean?,
	reward: string?,
}
-- Retângulo de um desenho; y cresce para baixo, em qualquer unidade.
export type Flat = { x: number, y: number, w: number, h: number, deg: number, color: Color3 }

function Ui.frame(parent: Instance, pos: UDim2, size: UDim2, color: Color3): Frame
	local f = Instance.new("Frame")
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

function Ui.round(parent: Instance, scale: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(scale, 0)
	c.Parent = parent
end

function Ui.outline(parent: Instance, color: Color3, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Parent = parent
end

function Ui.label(parent: Instance, pos: UDim2, size: UDim2, text: string, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = Enum.Font.FredokaOne
	l.Text = text
	l.TextScaled = true
	l.TextColor3 = color
	Ui.outline(l, Ui.INK, 2)
	l.Parent = parent
	return l
end

-- Quadro centrado, medido em alturas de tela.
function Ui.centered(parent: Instance, y: number, w: number, h: number, color: Color3): Frame
	local f = Ui.frame(parent, UDim2.fromScale(0.5, y), UDim2.fromScale(w, h), color)
	f.AnchorPoint = Ui.MID
	f.SizeConstraint = Enum.SizeConstraint.RelativeYY
	return f
end

function Ui.isTap(input: InputObject): boolean
	local kind = input.UserInputType
	return (kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1)
		and input.UserInputState ~= Enum.UserInputState.Change -- dedo só passando por cima
end

function Ui.button(
	parent: Instance,
	pos: UDim2,
	size: UDim2,
	color: Color3,
	text: string,
	onTap: () -> ()
): (Frame, TextLabel)
	local b = Ui.frame(parent, pos, size, color)
	b.Active = true
	Ui.round(b, 0.25)
	Ui.outline(b, Ui.INK, 3)
	local l = Ui.label(b, UDim2.fromScale(0.06, 0.2), UDim2.fromScale(0.88, 0.6), text, Ui.WHITE)
	b.InputBegan:Connect(function(input: InputObject)
		if Ui.isTap(input) then
			onTap()
		end
	end)
	return b, l
end

function Ui.tween(
	what: Instance,
	time: number,
	style: Enum.EasingStyle,
	goal: { [string]: any }
): Tween
	local t = TweenService:Create(what, TweenInfo.new(time, style, Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

-- Tela cheia nova, por cima de tudo que já existe.
function Ui.screen(name: string): ScreenGui
	local s = Instance.new("ScreenGui")
	s.Name = name
	s.IgnoreGuiInset = true
	s.ResetOnSpawn = false
	s.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return s
end

-- Quanto encolher os grupos em tela quase quadrada (tablet).
function Ui.fit(): number
	local view = Workspace.CurrentCamera.ViewportSize
	return math.min(1, view.X / math.max(1, view.Y) / 1.75)
end

-- Fundo escuro e ficha central das telas de antes e depois da partida.
function Ui.sheet(screen: ScreenGui): (Frame, Frame)
	local back = Ui.frame(screen, UDim2.new(), UDim2.fromScale(1, 1), Ui.INK)
	back.BackgroundTransparency = 0.45
	back.Active = true
	local k = Ui.fit()
	local sheet = Ui.centered(back, 0.5, 1.66 * k, 0.94 * k, Ui.INK)
	sheet.BackgroundTransparency = 0.06
	Ui.round(sheet, 0.04)
	Ui.outline(sheet, Ui.ORANGE, 3)
	return back, sheet
end

function Ui.clock(t: number): string
	local s = math.floor(t)
	return string.format("%d:%02d", s // 60, s % 60)
end

-- Desenha os retângulos na ordem dada, encaixados no quadro sem deformar. O quadro
-- precisa ser quadrado.
function Ui.draw(parent: Frame, flats: { Flat }, stroke: number)
	local x1, x2, y1, y2 = math.huge, -math.huge, math.huge, -math.huge
	for _, f in flats do
		local a = math.rad(f.deg)
		local c, s = math.abs(math.cos(a)), math.abs(math.sin(a))
		local w, h = (c * f.w + s * f.h) / 2, (s * f.w + c * f.h) / 2
		x1, x2 = math.min(x1, f.x - w), math.max(x2, f.x + w)
		y1, y2 = math.min(y1, f.y - h), math.max(y2, f.y + h)
	end
	local k = 1 / math.max(x2 - x1, y2 - y1)
	for _, f in flats do
		local x, y = 0.5 + (f.x - (x1 + x2) / 2) * k, 0.5 + (f.y - (y1 + y2) / 2) * k
		local b =
			Ui.frame(parent, UDim2.fromScale(x, y), UDim2.fromScale(f.w * k, f.h * k), f.color)
		b.AnchorPoint = Ui.MID
		b.Rotation = f.deg
		Ui.outline(b, Ui.INK, stroke)
	end
end

-- A peça como o boneco veste, achatada: de frente, e o arco de lado.
function Ui.drawPiece(parent: Frame, id: string, character: string)
	local piece = Outfits.PIECES[id]
	local sheet = Outfits.CHARACTERS[character]
	if not piece or not sheet then
		return
	end
	local offsets: { [string]: { number } } = {}
	for _, joint in Outfits.joints(Outfits.new(character)) do
		local up = if joint.parent then offsets[joint.parent] else { 0, 0, 0 }
		offsets[joint.name] = { up[1] + joint.at[1], up[2] + joint.at[2], up[3] + joint.at[3] }
	end

	local bow = piece.slot == "arma"
	local flats: { Flat } = {}
	local depth: { [Flat]: number } = {}
	for _, block in piece.blocks do
		if not bow or block.joint == "bow" then
			local o, at, size = offsets[block.joint], block.at, block.size
			local angle = block.turn or { 0, 0, 0 }
			local rgb = Outfits.color(sheet, block.paint, block.shade)
			local f: Flat = {
				x = if bow then at[2] else -(o[1] + at[1]),
				y = if bow then at[3] else -(o[2] + at[2]),
				w = if bow then size[2] else size[1],
				h = if bow then size[3] else size[2],
				deg = if bow then angle[1] else angle[3],
				color = Color3.fromRGB(rgb[1], rgb[2], rgb[3]),
			}
			depth[f] = if bow then at[1] else o[3] + at[3] - size[3] / 2
			table.insert(flats, f)
		end
	end
	-- do fundo para a frente
	table.sort(flats, function(a, b)
		return depth[a] > depth[b]
	end)
	Ui.draw(parent, flats, 1.5)
end

return Ui
