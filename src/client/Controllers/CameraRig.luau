--!strict
-- Câmera 2D de verdade: sempre reta, de lado, olhando para -Z, e tão longe que a
-- perspectiva some. Ela só desliza para os lados e um pouco para cima.

local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local FOV = 8 -- quanto menor, mais "chapado" fica
-- No toque, mostra mais terra embaixo: os botões ficam sobre ela, e não sobre os
-- inimigos.
local TOUCH = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local HEIGHT, MIN_WIDTH = if TOUCH then 32 else 31, 40 -- área visível, em studs
local GROUND = if TOUCH then 0.29 else 0.16 -- parte da tela, embaixo, que é chão
-- Zoom do jogador (scroll do mouse): 1 é o normal, menor é mais perto.
local ZOOM_MIN, ZOOM_MAX, ZOOM_STEP, ZOOM_SPEED = 0.7, 1.25, 0.08, 12
local MAX_WIDTH = 78 -- não mostra além da sala (80 studs)
local LOOK, LOOK_SPEED = 4.5, 2.2 -- mostra mais o lado para onde o herói corre
local FOLLOW_X, FOLLOW_Y = 9, 4
local RISE_FROM, RISE, RISE_MAX = 8, 0.45, 4 -- só sobe quando o herói está no alto
local CLOSE_HEIGHT, CLOSE_AT, CLOSE_LIFT = 10, 0.19, 3 -- retrato: aproxima e deixa o herói à esquerda da tela
local SHAKE, SHAKE_DECAY, SHAKE_MAX = 0.4, 7, 3

local CameraRig = {}

local fresh = true -- o próximo quadro pula direto para o alvo
local lastX = 0
local look = 0
local posX, goalX = 0, 0
local posY, goalY = 0, 0
local shake, clock = 0, 0
local portrait, zoom = false, 0
local closeAt, closeHigh, closeLift = CLOSE_AT, CLOSE_HEIGHT, CLOSE_LIFT
local shot: { x: number, y: number, height: number }? = nil -- enquadramento fixo
local closeX, closeY, closeH = 0, 0, CLOSE_HEIGHT -- o último enquadramento de perto
local wantScale, scale = 1, 1
local shakeScale = 1

-- Persegue um alvo que andou de `from` até `to` neste quadro. A conta é exata:
-- dá o mesmo resultado a 30, 60 ou 144 quadros por segundo.
local function follow(pos: number, from: number, to: number, speed: number, dt: number): number
	local lag = (to - from) / dt / speed
	return to - lag + (pos - from + lag) * math.exp(-speed * dt)
end

function CameraRig.reset(x: number)
	fresh = true
	lastX = x
	look = 0
	shake = 0
end

-- Aproxima no herói (tela de armadura), sem girar a câmera.
-- `at`: onde ele fica na largura da tela (0 a 1); `high`: altura visível em studs;
-- `lift`: altura do centro da imagem.
function CameraRig.portrait(on: boolean, at: number?, high: number?, lift: number?)
	portrait = on
	if on then
		closeAt, closeHigh = at or CLOSE_AT, high or CLOSE_HEIGHT
		closeLift = lift or CLOSE_LIFT
	end
end

-- Enquadramento fixo: meio da tela em (x, y) e `height` studs de altura. Serve para a
-- tela de entrada, a apresentação do chefe e a pose de vitória. Sem nada, volta.
-- `cut` corta direto, sem deslizar.
function CameraRig.focus(x: number?, y: number?, height: number?, cut: boolean?)
	shot = if x and y and height then { x = x, y = y, height = height } else nil
	if cut then
		zoom = if shot or portrait then 1 else 0
	end
end

-- Um passo por "clique" da rodinha: positivo aproxima, negativo afasta.
function CameraRig.scroll(steps: number)
	if not portrait and not shot then
		wantScale = math.clamp(wantScale - steps * ZOOM_STEP, ZOOM_MIN, ZOOM_MAX)
	end
end

-- Configurações da pessoa, de 0 a 1. `zoom`: 0 é mais perto; `tremor`: 0 desliga.
function CameraRig.settings(zoomTo: number, tremor: number)
	wantScale = ZOOM_MIN + (ZOOM_MAX - ZOOM_MIN) * math.clamp(zoomTo, 0, 1)
	shakeScale = math.clamp(tremor, 0, 1)
end

function CameraRig.shake(amount: number)
	shake = math.min(SHAKE_MAX, math.max(shake, amount * shakeScale))
end

function CameraRig.update(x: number, y: number, left: number, right: number, dt: number): number
	local camera = Workspace.CurrentCamera
	dt = math.clamp(dt, 1 / 1000, 0.1)

	local view = camera.ViewportSize
	local aspect = math.max(1, view.X) / math.max(1, view.Y)
	scale += (wantScale - scale) * (1 - math.exp(-ZOOM_SPEED * dt))
	local base = math.min(math.max(HEIGHT, MIN_WIDTH / aspect), MAX_WIDTH / aspect)
	local height = math.min(base * scale, MAX_WIDTH / aspect)
	local width = height * aspect

	-- parado, guarda o último lado: a tela não fica indo e voltando durante a luta
	local speed = (x - lastX) / dt
	lastX = x
	if math.abs(speed) > 8 then
		look += (math.sign(speed) * LOOK - look) * (1 - math.exp(-LOOK_SPEED * dt))
	end

	local toX = (left + right) / 2
	if right - left > width then
		toX = math.clamp(x + look, left + width / 2, right - width / 2)
	end
	local toY = height * (0.5 - GROUND)
	toY += math.clamp((y - RISE_FROM) * RISE, 0, RISE_MAX)

	if fresh then
		fresh = false
		posX, posY = toX, toY
	else
		posX = follow(posX, goalX, toX, FOLLOW_X, dt)
		posY = follow(posY, goalY, toY, FOLLOW_Y, dt)
	end
	goalX, goalY = toX, toY

	clock += dt
	shake *= math.exp(-SHAKE_DECAY * dt)
	if shake < 0.02 then
		shake = 0
	end
	local size = shake * SHAKE
	local sx = (math.sin(clock * 71) + math.sin(clock * 113 + 1)) / 2 * size
	local sy = (math.sin(clock * 89 + 2) + math.sin(clock * 131)) / 2 * size

	zoom += ((if portrait or shot then 1 else 0) - zoom) * (1 - math.exp(-10 * dt))
	if shot then
		closeX, closeY, closeH = shot.x, shot.y, shot.height
	elseif portrait then
		closeX = x + (0.5 - closeAt) * closeHigh * aspect
		closeY, closeH = y + closeLift, closeHigh
	end
	local viewX = posX + (closeX - posX) * zoom
	local viewY = posY + (closeY - posY) * zoom
	local seen = height + (closeH - height) * zoom

	local distance = seen / 2 / math.tan(math.rad(FOV / 2))
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FOV
	camera.CFrame = CFrame.new(viewX + sx, viewY + sy, distance) -- sem rotação nenhuma
	camera.Focus = CFrame.new(viewX, viewY, 0)
	return viewX
end

return CameraRig
