--!strict
-- Impacto barato: formas de blocos e sons que já vêm com o Roblox.
--
-- As peças dos efeitos saem de um estoque fixo (POOL) e são reaproveitadas. Numa
-- luta longa o jogo nunca passa desse número: se faltar, o efeito mais velho some.
-- Tudo nasce em z = 3 a 4, na frente dos bonecos, e dura menos de 1 segundo.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Fx = {}

local rgb = Color3.fromRGB
local WHITE = rgb(255, 255, 255)
local CREAM = rgb(255, 244, 200)
local GOLD = rgb(255, 214, 84)
local ORANGE = rgb(255, 160, 60)
local TEAL = rgb(120, 236, 214)
local CYAN = rgb(110, 230, 255)
local BLUE = rgb(96, 170, 255)
local GREEN = rgb(120, 240, 130)

-- Cor dos pedaços de cada monstro ao morrer.
local MOB_COLORS: { [string]: { Color3 } } = {
	geleca = { rgb(70, 170, 235), rgb(150, 215, 255) },
	cogumelo = { rgb(150, 84, 205), rgb(250, 232, 200) },
	guaxinim = { rgb(150, 146, 160), rgb(232, 226, 222), rgb(90, 190, 90) },
	chefe = { rgb(168, 118, 78), rgb(214, 180, 58), rgb(255, 214, 80) },
}

--------------------------------------------------------------------- sons

-- Só arquivos da pasta content/sounds do Roblox atual (lista de arquivos da versão
-- 0.751). Os antigos swordslash, snap, collide, splat, victory e
-- electronicpingshort não estão mais lá. `notes` toca o mesmo som em várias
-- velocidades, uma depois da outra: é assim que um clique vira melodia.
type SoundDef = { file: string, volume: number, notes: { number }, gap: number? }
local SOUNDS: { [string]: SoundDef } = {
	shoot = { file = "action_jump.mp3", volume = 0.2, notes = { 2.3 } },
	hit = { file = "action_jump_land.mp3", volume = 0.6, notes = { 1.9 } },
	heavy = { file = "impact_explosion_03.mp3", volume = 0.35, notes = { 1.7 } },
	kick = { file = "action_jump_land.mp3", volume = 0.9, notes = { 1.1 } },
	pierce = { file = "impact_explosion_03.mp3", volume = 0.3, notes = { 2.6 } },
	rain = { file = "impact_water.mp3", volume = 0.25, notes = { 2.4 } },
	splat = { file = "impact_water.mp3", volume = 0.4, notes = { 1.6 } },
	jump = { file = "action_jump.mp3", volume = 0.3, notes = { 1.2 } },
	good = { file = "volume_slider.ogg", volume = 0.5, notes = { 1, 1.5 }, gap = 0.07 },
	alert = { file = "volume_slider.ogg", volume = 0.6, notes = { 0.7, 0.7 }, gap = 0.09 },
	heal = { file = "volume_slider.ogg", volume = 0.45, notes = { 1.5, 1.9 }, gap = 0.1 },
	open = { file = "volume_slider.ogg", volume = 0.5, notes = { 1, 1.26, 1.5 }, gap = 0.09 },
	level = { file = "volume_slider.ogg", volume = 0.6, notes = { 1, 1.26, 1.5, 2 }, gap = 0.08 },
	win = {
		file = "volume_slider.ogg",
		volume = 0.6,
		notes = { 1, 1, 1.26, 1.5, 1.26, 2 },
		gap = 0.13,
	},
}

local loaded: { [string]: { Sound } } = {}

function Fx.start()
	for name, def in SOUNDS do
		local voices: { Sound } = {}
		for i = 1, #def.notes do
			local s = Instance.new("Sound")
			s.Name = `{name}{i}`
			s.SoundId = `rbxasset://sounds/{def.file}`
			s.Volume = def.volume
			s.Parent = SoundService
			voices[i] = s
		end
		loaded[name] = voices
	end
end

function Fx.sound(name: string)
	local def, voices = SOUNDS[name], loaded[name]
	if not def or not voices then
		return
	end
	-- som de uma nota só varia um pouco, para a repetição não cansar
	local vary = if #voices == 1 then 0.92 + math.random() * 0.16 else 1
	for i, s in voices do
		local function play()
			s.PlaybackSpeed = def.notes[i] * vary
			s.TimePosition = 0
			s:Play()
		end
		if i == 1 then
			play()
		else
			task.delay((i - 1) * (def.gap or 0.1), play)
		end
	end
end

------------------------------------------------------------------- blocos

-- Bloco brilhante que fica com quem pediu (flechas, poções, avisos no chão).
function Fx.block(size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	return p
end

local POOL = 160
type Slot = { part: Part, use: number, tween: Tween? }
local slots: { Slot } = {}
local cursor = 0
local folder: Folder? = nil

-- Próxima peça, em rodízio: a escolhida é sempre a usada há mais tempo.
local function take(size: Vector3, color: Color3): Slot
	cursor = cursor % POOL + 1
	local known: Slot? = slots[cursor]
	local slot: Slot
	if known and known.part.Parent then
		slot = known
	else
		if not folder or not folder.Parent then
			local f = Instance.new("Folder")
			f.Name = "Efeitos"
			f.Parent = Workspace
			folder = f
		end
		slot = { part = Fx.block(size, color), use = 0, tween = nil }
		slot.part.Parent = folder
		slots[cursor] = slot
	end
	local old = slot.tween
	if old then
		old:Cancel()
	end
	slot.use += 1
	slot.part.Size = size
	slot.part.Color = color
	return slot
end

-- Uma peça que vai de um lugar e tamanho a outro e some. `fade` termina invisível.
local function fly(
	from: CFrame,
	to: CFrame,
	size: Vector3,
	last: Vector3,
	color: Color3,
	time: number,
	fade: boolean?,
	delay: number?,
	clear: number? -- transparência no começo
)
	local slot = take(size, color)
	local part, use = slot.part, slot.use
	part.CFrame = from
	local function go()
		if slot.use ~= use then
			return -- já virou outro efeito
		end
		part.Transparency = clear or 0
		local info = TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local goal: { [string]: any } = { CFrame = to, Size = last }
		if fade then
			goal.Transparency = 1
		end
		local tween = TweenService:Create(part, info, goal)
		slot.tween = tween
		tween:Play()
		task.delay(time, function()
			if slot.use == use then
				part.Transparency = 1
				slot.tween = nil
			end
		end)
	end
	if delay and delay > 0 then
		part.Transparency = 1
		task.delay(delay, go)
	else
		go()
	end
end

------------------------------------------------------------------- formas

local THIN = 0.05

local function spin(x: number, y: number, angle: number, z: number?): CFrame
	return CFrame.new(x, y, z or 3) * CFrame.Angles(0, 0, angle)
end

-- Brilho em cruz: quatro pontas que encolhem.
local function star(x: number, y: number, size: number, angle: number, color: Color3, time: number)
	for i = 0, 1 do
		local cf = spin(x, y, angle + i * math.pi / 2, 3.6)
		local thick = size * 0.13
		fly(cf, cf, Vector3.new(size, thick, 0.3), Vector3.new(size * 0.4, THIN, 0.3), color, time)
	end
end

-- Losango oco que abre: onda de impacto.
local function ring(
	x: number,
	y: number,
	from: number,
	to: number,
	color: Color3,
	time: number,
	delay: number?
)
	for i = 0, 3 do
		local a = math.pi / 4 + i * math.pi / 2
		local dx, dy = math.cos(a) * 0.707, math.sin(a) * 0.707
		fly(
			spin(x + dx * from, y + dy * from, a + math.pi / 2, 3.2),
			spin(x + dx * to, y + dy * to, a + math.pi / 2, 3.2),
			Vector3.new(from * 1.42, 0.45, 0.3),
			Vector3.new(to * 1.42, THIN, 0.3),
			color,
			time,
			true,
			delay
		)
	end
end

-- Riscos que saem voando em leque. `angle` é o meio do leque e `spread`, a abertura.
local function streaks(
	x: number,
	y: number,
	angle: number,
	spread: number,
	count: number,
	reach: number,
	color: Color3,
	time: number
)
	for i = 1, count do
		local a = angle + ((i - 0.5) / count - 0.5) * spread + (math.random() - 0.5) * 0.2
		local far = reach * (0.7 + math.random() * 0.3)
		local cf = spin(x, y, a)
		local size = Vector3.new(reach * 0.35, 0.28, 0.28)
		fly(
			cf * CFrame.new(reach * 0.15, 0, 0),
			cf * CFrame.new(far, 0, 0),
			size,
			Vector3.new(THIN, 0.1, 0.1),
			color,
			time
		)
	end
end

-- Pedaços quadrados que giram.
local function chunks(
	x: number,
	y: number,
	count: number,
	reach: number,
	size: number,
	colors: { Color3 },
	time: number
)
	for i = 1, count do
		local a = (i + math.random() * 0.6) / count * math.pi * 2
		local far = reach * (0.55 + math.random() * 0.45)
		fly(
			spin(x + math.cos(a) * 0.6, y + math.sin(a) * 0.6, a),
			spin(x + math.cos(a) * far, y + math.sin(a) * far + 1, a + 3),
			Vector3.new(size, size, 0.4),
			Vector3.new(THIN, THIN, 0.4),
			colors[(i - 1) % #colors + 1],
			time
		)
	end
end

-- Sinais de "+" que sobem.
local function pluses(x: number, y: number, count: number, wide: number, color: Color3)
	for i = 1, count do
		local px = x + ((i - 0.5) / count - 0.5) * wide
		local py, rise = y + math.random() * 1.5, 3 + math.random() * 1.5
		for k = 0, 1 do
			local a = k * math.pi / 2
			fly(
				spin(px, py, a),
				spin(px, py + rise, a),
				Vector3.new(1.2, 0.36, 0.3),
				Vector3.new(0.7, 0.2, 0.3),
				color,
				0.6,
				true,
				(i - 1) * 0.06
			)
		end
	end
end

-- Coluna de luz que afina.
local function pillar(x: number, y: number, wide: number, tall: number, color: Color3, time: number)
	local cf = CFrame.new(x, y + tall / 2, -4) -- atrás dos bonecos
	fly(
		cf,
		cf,
		Vector3.new(wide, tall, 0.3),
		Vector3.new(THIN, tall, 0.3),
		color,
		time,
		true,
		0,
		0.55
	)
end

------------------------------------------------------------ efeitos antigos

function Fx.spark(at: Vector3, big: boolean, color: Color3)
	if big then
		star(at.X, at.Y, 4, math.random() * math.pi, WHITE, 0.14)
		chunks(at.X, at.Y, 7, 6, 0.8, { color }, 0.35)
	else
		chunks(at.X, at.Y, 4, 3, 0.5, { color }, 0.2)
	end
end

-- Faixa que nasce no chão e sobe: pancada, raízes, onda de choque.
function Fx.wave(x: number, y: number, width: number, height: number, color: Color3)
	fly(
		CFrame.new(x, y + 0.2, 2),
		CFrame.new(x, y + height / 2, 2),
		Vector3.new(width, 0.4, 1),
		Vector3.new(width, height, 1),
		color,
		0.35,
		true
	)
end

------------------------------------------------------------- efeitos novos

-- Acerto da heroína. `kind` aceita o `pose` do golpe em Config.ATTACKS:
-- "strong", "kick", "pierce", "rain"; qualquer outro é flecha comum. `dir` é o lado
-- para onde o golpe vai (1 ou -1).
function Fx.hit(kind: string, at: Vector3, dir: number)
	local x, y = at.X, at.Y
	local ahead = if dir < 0 then math.pi else 0
	if kind == "strong" then
		star(x, y, 6, math.pi / 4, WHITE, 0.16)
		ring(x, y, 1, 4.5, ORANGE, 0.28)
		streaks(x, y, ahead, 1.4, 5, 7, GOLD, 0.3)
	elseif kind == "kick" then
		-- achatado e para a frente: empurrão, não furo
		star(x, y, 4, 0, WHITE, 0.12)
		streaks(x, y, ahead, 0.7, 4, 8, TEAL, 0.24)
		for i = 0, 2 do
			local cf = spin(x + dir * i * 1.1, y, 0)
			local tall = 4.5 - i
			fly(
				cf,
				cf * CFrame.new(dir * 3, 0, 0),
				Vector3.new(0.4, tall, 0.3),
				Vector3.new(THIN, tall * 0.6, 0.3),
				WHITE,
				0.2,
				true,
				i * 0.03
			)
		end
	elseif kind == "pierce" then
		-- risco que atravessa o monstro de lado a lado
		local cf = spin(x + dir * 2, y, 0, 3.6)
		fly(cf, cf, Vector3.new(13, 0.7, 0.3), Vector3.new(16, THIN, 0.3), CYAN, 0.22)
		ring(x, y, 0.6, 3, WHITE, 0.2)
		streaks(x + dir, y, ahead, 0.5, 3, 7, CYAN, 0.26)
	elseif kind == "rain" then
		-- risco que cai e respinga para cima
		fly(
			spin(x, y + 5, math.pi / 2, 3.6),
			spin(x, y, math.pi / 2, 3.6),
			Vector3.new(7, 0.35, 0.3),
			Vector3.new(1, THIN, 0.3),
			BLUE,
			0.14
		)
		streaks(x, y - 1, math.pi / 2, 2, 4, 3.6, CYAN, 0.24)
	else
		star(x, y, 2.6, math.random() * math.pi, WHITE, 0.12)
		streaks(x, y, ahead + math.pi, 1.6, 3, 3.4, CREAM, 0.18)
	end
end

-- Momento em que o especial sai (1 leque, 2 perfurante, 3 tempestade).
function Fx.skill(level: number, at: Vector3, dir: number)
	local x, y = at.X, at.Y
	local ahead = if dir < 0 then math.pi else 0
	if level >= 3 then
		pillar(x, y - 3, 5, 30, BLUE, 0.6)
		ring(x, y, 1, 8, CYAN, 0.45)
		streaks(x, y + 1, math.pi / 2, 0.8, 7, 14, CYAN, 0.45)
	elseif level == 2 then
		ring(x + dir * 2, y, 0.6, 4, CYAN, 0.3)
		ring(x + dir * 4, y, 0.6, 3, WHITE, 0.3, 0.06)
		streaks(x + dir * 2, y, ahead, 0.35, 4, 12, CYAN, 0.35)
	else
		star(x + dir * 2, y, 4, math.pi / 4, WHITE, 0.16)
		streaks(x + dir * 2, y, ahead, 1.5, 6, 8, GOLD, 0.3)
	end
end

-- Monstro derrotado: estoura em pedaços da cor dele. `kind` é o tipo do monstro.
function Fx.death(at: Vector3, kind: string)
	local x, y = at.X, at.Y
	local colors = MOB_COLORS[kind] or { WHITE }
	if kind == "chefe" then
		star(x, y + 2, 14, math.pi / 4, WHITE, 0.4)
		for i = 0, 2 do
			ring(x, y + 2, 1.5, 9 + i * 3, colors[i + 1], 0.6, i * 0.14)
		end
		chunks(x, y + 2, 20, 14, 1.8, colors, 0.9)
		pillar(x, 0, 9, 34, GOLD, 0.9)
		return
	end
	star(x, y, 5, 0, WHITE, 0.16)
	chunks(x, y, 9, 5.5, 1.1, colors, 0.42)
	ring(x, y, 0.8, 3.4, colors[#colors], 0.3)
end

-- Subiu de nível. `at` é o pé da heroína.
function Fx.levelUp(at: Vector3)
	pillar(at.X, at.Y, 7, 30, GOLD, 0.8)
	ring(at.X, at.Y + 3, 1, 7, GOLD, 0.5)
	ring(at.X, at.Y + 3, 1, 5, WHITE, 0.5, 0.12)
	streaks(at.X, at.Y + 1, math.pi / 2, 1.2, 7, 10, CREAM, 0.6)
end

-- Cura: poção ou volta da heroína. `at` é o meio do corpo.
function Fx.heal(at: Vector3)
	pluses(at.X, at.Y - 2, 5, 5, GREEN)
	ring(at.X, at.Y, 3, 1, GREEN, 0.35)
end

-- Caminho livre: setas na frente da heroína e luz na passagem (x da divisa).
function Fx.open(at: Vector3, exitX: number)
	pillar(exitX, 0, 8, 30, GOLD, 0.9)
	for i = 0, 3 do
		for _, side in { -1, 1 } do
			local cf = spin(at.X + 6 + i * 2.6, at.Y + 4 + side * 0.62, side * -math.pi / 4)
			fly(
				cf,
				CFrame.new(1.6, 0, 0) * cf,
				Vector3.new(2.1, 0.5, 0.3),
				Vector3.new(2.1, 0.3, 0.3),
				GOLD,
				0.7,
				true,
				i * 0.12
			)
		end
	end
end

return Fx
