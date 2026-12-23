--!strict
-- Faixas curtas de começo e fim de partida: "Pronto" (nome da masmorra, chefe, a Lia e
-- as habilidades) e "Missão completa". Somem sozinhas; qualquer toque ou tecla adianta.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Controls = require("./Controls")
local Fx = require("./Fx")
local Stage = require(ReplicatedStorage.Shared.Stage)
local Ui = require("./Ui")

local Banner = {}

local WHITE, NIGHT, LINE, DIM, CYAN = Ui.WHITE, Ui.NIGHT, Ui.LINE, Ui.DIM, Ui.CYAN
local READY, DONE = 1.3, 1.7 -- quanto cada uma dura
local GUARD = 0.2 -- o toque que iniciou a partida não pula a faixa
local SKILLS = { "refrao", "vaivolta", "coro" }

type Box = Ui.Box
type Face = { root: Frame, start: () -> () }

local screen: ScreenGui? = nil
local view = Vector2.zero
local readyFace: Face
local doneFace: Face
local readyText: TextLabel
local current: Frame? = nil
local finished: () -> () = function() end
local turn = 0
local since = 0

local function finish()
	local old = current
	if not old then
		return
	end
	current = nil
	turn += 1
	old.Visible = false
	Ui.cover("Banner", false)
	Controls.clear()
	finished()
end

local function skip()
	if current and os.clock() - since >= GUARD then
		finish()
	end
end

local function newRoot(target: ScreenGui, clear: number): Box
	local back = Ui.frame(target, UDim2.new(), UDim2.fromScale(1, 1), NIGHT)
	back.BackgroundTransparency = clear
	back.Active = true
	back.Visible = false
	local all = Ui.whole(back)
	Ui.onTap(all, skip)
	return all
end

local function buildReady(target: ScreenGui): Face
	local all = newRoot(target, 0.45)
	local W, H = all.w, all.h
	local k = math.min(W / 1100, H / 560)
	local h = 176 * k
	local band = Ui.box(all, 0, H * 0.4 - h / 2, W, h, NIGHT)
	band.frame.BackgroundTransparency = 0.12
	for _, y in { 0, h - 1.5 } do
		Ui.box(band, 0, y, W, 1.5, LINE)
	end
	Ui.ornate(band, W / 2, 48 * k, 44 * k, Stage.name, WHITE, 460 * k, 110 * k)
	readyText = Ui.write(band, W / 2 - 200 * k, 82 * k, 400 * k, 22 * k, "", CYAN)
	Ui.write(band, W / 2 - 200 * k, 122 * k, 400 * k, 18 * k, "Chefe", DIM)
	Ui.write(band, W / 2 - 200 * k, 142 * k, 400 * k, 22 * k, Stage.boss, Ui.CORAL)

	-- quem vai lutar
	local y = H * 0.4 + h / 2 + 26 * k
	local pill = Ui.capsule(all, W / 2 - 60 * k, y, 120 * k, 32 * k, "Lia", false)
	pill.frame.Active = false
	local r = 27 * k
	for i, icon in SKILLS do
		local x, cy = W / 2 + (i - 2) * 74 * k, y + 72 * k
		Ui.hexagon(all, x, cy, r, CYAN)
		Ui.hexagon(all, x, cy, r * 0.88, Color3.fromRGB(22, 74, 128))
		Ui.icon(all, x, cy, r * 0.92, icon, WHITE)
	end
	return {
		root = all.frame,
		start = function()
			local size = band.frame.Size
			band.frame.Size = UDim2.fromScale(0, size.Y.Scale)
			Ui.tween(band.frame, 0.18, Enum.EasingStyle.Quad, { Size = size })
			Fx.sound("caminho")
		end,
	}
end

local function buildDone(target: ScreenGui): Face
	local all = newRoot(target, 0.45)
	local W, H = all.w, all.h
	local k = math.min(W / 1100, H / 560)
	-- anéis de som atrás do texto
	local rings: { { box: Box, size: number } } = {}
	for i = 1, 3 do
		local size = (150 + i * 95) * k
		local ring = Ui.box(all, W / 2 - size / 2, H / 2 - size / 2, size, size)
		ring.frame.AnchorPoint = Ui.MID
		ring.frame.Position = UDim2.fromScale(0.5, 0.5)
		Ui.round(ring.frame, 0.5)
		Ui.outline(ring.frame, Color3.fromRGB(40, 92 + i * 16, 128 + i * 14), 5 * k)
		rings[i] = { box = ring, size = size }
	end
	local text = Ui.box(all, 0, H / 2 - 60 * k, W, 120 * k)
	text.frame.AnchorPoint = Ui.MID
	text.frame.Position = UDim2.fromScale(0.5, 0.5)
	Ui.ornate(text, W / 2, 60 * k, 92 * k, "Missão completa", WHITE, 640 * k, 90 * k)
	return {
		root = all.frame,
		start = function()
			for i, ring in rings do
				local full = UDim2.fromScale(ring.size / W, ring.size / H)
				ring.box.frame.Size = UDim2.fromScale(0, 0)
				Ui.tween(ring.box.frame, 0.35 + i * 0.2, Enum.EasingStyle.Quad, { Size = full })
			end
			local size = UDim2.fromScale(1, 120 * k / H)
			text.frame.Size = UDim2.fromScale(1.6, size.Y.Scale * 1.6)
			Ui.tween(text.frame, 0.22, Enum.EasingStyle.Quad, { Size = size })
			Fx.sound("vitoria")
		end,
	}
end

-- Monta sem mostrar. Chame durante o carregamento: depois, abrir é na hora.
function Banner.prepare()
	local target = screen
	if not target then
		target = Ui.screen("Banner")
		screen = target
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if not processed and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
				skip()
			end
		end)
	end
	local now = Workspace.CurrentCamera.ViewportSize
	if view ~= now then
		if view ~= Vector2.zero then
			readyFace.root:Destroy()
			doneFace.root:Destroy()
		end
		view = now
		readyFace = buildReady(target :: ScreenGui)
		doneFace = buildDone(target :: ScreenGui)
	end
end

local function show(face: Face, time: number, onDone: () -> ())
	if current then
		current.Visible = false
	end
	turn += 1
	local mine = turn
	current, finished, since = face.root, onDone, os.clock()
	face.root.Visible = true
	Ui.cover("Banner", true)
	face.start()
	task.delay(time, function()
		if turn == mine then
			finish()
		end
	end)
end

function Banner.ready(difficulty: number, onDone: () -> ())
	Banner.prepare()
	readyText.Text = `Dificuldade {difficulty}`
	show(readyFace, READY, onDone)
end

function Banner.complete(onDone: () -> ())
	Banner.prepare()
	show(doneFace, DONE, onDone)
end

function Banner.isOpen(): boolean
	return current ~= nil
end

return Banner
