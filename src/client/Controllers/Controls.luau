--!strict
-- Teclado, mouse, controle e toque viram o mesmo Dungeon.Input.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Dungeon = require(ReplicatedStorage.Shared.Dungeon)

local Controls = {}

local DOUBLE_TAP = 0.25

local ACTIONS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Z] = "attack",
	[Enum.KeyCode.J] = "attack",
	[Enum.KeyCode.ButtonX] = "attack",
	[Enum.KeyCode.Up] = "jump",
	[Enum.KeyCode.W] = "jump",
	[Enum.KeyCode.Space] = "jump",
	[Enum.KeyCode.ButtonA] = "jump",
	[Enum.KeyCode.LeftShift] = "dash",
	[Enum.KeyCode.RightShift] = "dash",
	[Enum.KeyCode.K] = "dash",
	[Enum.KeyCode.ButtonB] = "dash",
	[Enum.KeyCode.One] = "skill1",
	[Enum.KeyCode.Two] = "skill2",
	[Enum.KeyCode.Three] = "skill3",
	[Enum.KeyCode.ButtonY] = "skill1",
	[Enum.KeyCode.ButtonR1] = "skill2",
	[Enum.KeyCode.ButtonR2] = "skill3",
}
local SIDES: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.Left] = -1,
	[Enum.KeyCode.A] = -1,
	[Enum.KeyCode.DPadLeft] = -1,
	[Enum.KeyCode.Right] = 1,
	[Enum.KeyCode.D] = 1,
	[Enum.KeyCode.DPadRight] = 1,
}
local DOWN: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.Down] = true,
	[Enum.KeyCode.S] = true,
	[Enum.KeyCode.DPadDown] = true,
}
-- Só valem em painel. O A do controle é pulo no jogo, mas confirma menu.
local CONFIRM: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.Return] = true,
	[Enum.KeyCode.KeypadEnter] = true,
	[Enum.KeyCode.ButtonA] = true,
}

local pressed: { [string]: boolean } = {} -- apertos ainda não lidos
local confirmed = false
local holders: { [any]: boolean? } = {} -- quem está segurando o ataque (tecla, mouse, toque)
local sides: { [Enum.KeyCode]: number } = {} -- teclas de lado seguradas
local downs: { [Enum.KeyCode]: boolean } = {}
local lastSide = 0 -- segurando os dois lados, vale o último
local nudge = 0 -- toque tão rápido que já soltou antes da leitura
local tapSide, tapAt = 0, -1
local padX, padDown = 0, false
local touchX, touchDown = 0, false
local device = if UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	then "toque"
	else "teclado"

local function tap(side: number)
	local now = os.clock()
	if side == tapSide and now - tapAt <= DOUBLE_TAP then
		pressed.dash = true
		tapSide = 0 -- o terceiro toque não emenda outra corrida
	else
		tapSide, tapAt = side, now
	end
	lastSide, nudge = side, side
end

-- Alavanca vira -1, 0 ou 1: corrida sempre cheia e sem tremer na borda.
local function lean(before: number, x: number): number
	local side = if math.abs(x) > (if before ~= 0 then 0.2 else 0.35) then math.sign(x) else 0
	if side ~= 0 and side ~= before then
		tap(side)
	end
	return side
end

local function releaseAll()
	table.clear(sides)
	table.clear(downs)
	padX, padDown, touchX, touchDown = 0, false, 0, false
	Controls.clear()
end

function Controls.press(action: string)
	pressed[action] = true
	if action == "attack" then
		holders.touch = true
	end
end

function Controls.release(action: string)
	if action == "attack" then
		holders.touch = nil
	end
end

function Controls.stick(x: number, down: boolean)
	touchX = lean(touchX, x)
	touchDown = down
end

-- Esquece os apertos e a carga; quem já segura uma direção continua andando.
function Controls.clear()
	table.clear(pressed)
	table.clear(holders)
	confirmed = false
	nudge, tapSide = 0, 0
end

-- O que a pessoa está usando agora: "teclado" (e mouse), "controle" ou "toque".
function Controls.device(): string
	return device
end

function Controls.confirm(): boolean
	local yes = confirmed or pressed.attack == true
	if yes then
		Controls.clear()
	end
	return yes
end

function Controls.read(): Dungeon.Input
	local left, right = false, false
	for _, side in sides do
		left = left or side < 0
		right = right or side > 0
	end
	local x = (if right then 1 else 0) - (if left then 1 else 0)
	if left and right then
		x = lastSide
	end
	x = math.clamp(x + padX + touchX, -1, 1)
	if x == 0 then
		x = nudge
	end
	local input: Dungeon.Input = {
		x = x,
		down = next(downs) ~= nil or padDown or touchDown,
		attack = pressed.attack == true,
		hold = next(holders) ~= nil,
		jump = pressed.jump == true,
		dash = pressed.dash == true,
		skill = if pressed.skill3
			then 3
			elseif pressed.skill2 then 2
			elseif pressed.skill1 then 1
			else 0,
	}
	table.clear(pressed)
	confirmed = false -- Enter no meio do jogo não pode fechar o próximo painel
	nudge = 0
	return input
end

function Controls.start()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Gamepad1 then
			device = "controle"
		elseif kind == Enum.UserInputType.Touch then
			device = "toque"
		elseif kind == Enum.UserInputType.Keyboard or kind == Enum.UserInputType.MouseButton1 then
			device = "teclado"
		end
		if processed then
			return
		end
		if kind == Enum.UserInputType.MouseButton1 then
			pressed.attack = true
			holders.mouse = true
			return
		end
		local key = input.KeyCode
		local action, side = ACTIONS[key], SIDES[key]
		confirmed = confirmed or CONFIRM[key] == true
		if action then
			pressed[action] = true
			if action == "attack" then
				holders[key] = true
			end
		elseif side then
			sides[key] = side
			tap(side)
		elseif DOWN[key] then
			downs[key] = true
		end
	end)
	-- Soltar vale sempre, mesmo com o chat ou o menu por cima.
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holders.mouse = nil
		else
			holders[input.KeyCode] = nil
			sides[input.KeyCode] = nil
			downs[input.KeyCode] = nil
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			padX = lean(padX, input.Position.X)
			padDown = input.Position.Y < -0.6
		end
	end)
	UserInputService.WindowFocusReleased:Connect(releaseAll)
end

return Controls
