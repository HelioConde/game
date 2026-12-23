--!strict
-- Lado do aparelho do progresso salvo: manda pedidos e recebe a ficha pronta.
-- Nada daqui decide XP, nível ou item; quem decide é o servidor.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Missions = require(ReplicatedStorage.Shared.Missions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

export type Profile = Remotes.View
export type Summary = { won: boolean, area: number, kills: number, letter: string }

local SaveClient = {}

-- O servidor ignora quem pede demais (Saves: 5 trocas por segundo, 15 de folga).
-- Quem troca de roupa bem rápido entra na fila aqui, em vez de perder o pedido.
local GEAR_GAP, GEAR_BURST = 0.25, 10

local latest: Profile? = nil
local gearAt = 0 -- hora em que a fila de trocas acaba

local function send(name: string, ...: any)
	-- em outra linha de execução: se o servidor ainda não criou as mensagens, o
	-- jogo não fica parado esperando
	task.spawn(function(...: any)
		Remotes.get(name):FireServer(...)
	end, ...)
end

local function sendGear(name: string, ...: any)
	local now = os.clock()
	gearAt = math.max(gearAt, now) + GEAR_GAP
	local wait = gearAt - now - GEAR_GAP * GEAR_BURST
	if wait > 0 then
		task.delay(wait, send, name, ...)
	else
		send(name, ...)
	end
end

-- onProfile é chamado ao carregar e a cada mudança. Fim de partida aceito: o campo
-- `runs` sobe 1, e `gained` e `drops` trazem o XP e as peças dela.
function SaveClient.start(onProfile: (Profile) -> ())
	task.spawn(function()
		Remotes.get(Remotes.PROFILE).OnClientEvent:Connect(function(profile: Profile)
			latest = profile
			onProfile(profile)
		end)
	end)
end

function SaveClient.runStart(mission: number)
	send(Remotes.RUN_START, mission)
end

-- Uma vez por partida, ao ganhar ou perder. `run` é a contagem de Missions.newRun e
-- Missions.event; vitória e nota saem do resumo. Sem ele a partida vale, mas não
-- conta para desafios nem recordes.
function SaveClient.runEnd(summary: Summary, run: Missions.Run?)
	if run then
		run.won, run.letter = summary.won, summary.letter
	end
	send(Remotes.RUN_END, summary.won, summary.area, summary.kills, summary.letter, run)
end

-- Recebe o prêmio de um desafio pronto. O XP chega na próxima ficha.
function SaveClient.claim(id: string)
	send(Remotes.CLAIM, id)
end

-- As 3 linhas de desafio para uma dificuldade: o prêmio e o limite de tempo mudam
-- com ela. Vazio enquanto carrega.
function SaveClient.missions(mission: number): { Missions.Challenge }
	return if latest then Missions.active(latest.challenges, mission) else {}
end

function SaveClient.equip(uid: number)
	sendGear(Remotes.EQUIP, uid)
end

-- uid nil volta a mostrar o que está equipado.
function SaveClient.setLook(slot: string, uid: number?)
	sendGear(Remotes.LOOK, slot, uid)
end

-- "carregando" até a primeira ficha chegar. "salvo" quer dizer que as gravações
-- estão funcionando; a última mudança pode levar alguns segundos para ir.
function SaveClient.status(): string
	return if latest then latest.status else "carregando"
end

return SaveClient
