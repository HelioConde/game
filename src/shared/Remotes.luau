--!strict
-- Mensagens entre o aparelho e o servidor. Só o servidor cria os RemoteEvents.
-- Do aparelho para o servidor vão PEDIDOS; quem decide e guarda é o servidor.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Collection = require("./Collection")
local Loot = require("./Loot")
local Missions = require("./Missions")
local Titles = require("./Titles")

-- O que o jogador vê do próprio progresso. É uma cópia: mudar aqui não muda nada
-- no servidor.
export type View = {
	version: number,
	level: number,
	xp: number,
	mission: number, -- a mais alta já liberada
	ranks: { [string]: string }, -- missão (em texto) -> melhor rank
	bag: Loot.Bag,
	status: string, -- "salvo" | "sem salvar"
	runs: number, -- sobe 1 a cada fim de partida aceito nesta visita
	drops: { Loot.Item }, -- o que caiu no baú da última partida (vazio se perdeu)
	gained: number, -- XP que o servidor deu na última partida
	-- Desafios e recordes. Para as linhas de outra dificuldade: SaveClient.missions(n)
	missions: { Missions.Challenge }, -- os 3 da vez, para a última dificuldade começada
	completed: { string }, -- ids que ficaram prontos na última partida aceita
	record: Missions.NewRecord, -- também da última partida aceita
	records: { [string]: Missions.Record }, -- missão (em texto) -> melhor tempo e nota
	challenges: Missions.State, -- de onde saem as linhas de qualquer dificuldade
	-- Para as telas: SaveClient.titles() e SaveClient.collection()
	titles: Titles.State,
	collection: Collection.State,
	newTitles: { string }, -- ganhos na última partida aceita ou no último prêmio
}

local FOLDER = "Mensagens"

local Remotes = {
	RUN_START = "InicioPartida", -- (missão)
	RUN_END = "FimPartida", -- (venceu, sala, mortes, rank, Missions.Run)
	CLAIM = "Receber", -- (id do desafio)
	COLLECT = "ReceberConjunto", -- (nome do conjunto)
	TITLE = "Titulo", -- (id ou nil para esconder)
	ROOM = "Sala", -- (número da sala): só para as medições
	EQUIP = "Equipar", -- (uid)
	LOOK = "Visual", -- (espaço, uid ou nil)
	PROFILE = "Perfil", -- servidor -> aparelho: View
}

-- Só no servidor, uma vez.
function Remotes.create(): { [string]: RemoteEvent }
	local folder = Instance.new("Folder")
	folder.Name = FOLDER
	local out: { [string]: RemoteEvent } = {}
	for _, name in
		{
			Remotes.RUN_START,
			Remotes.RUN_END,
			Remotes.CLAIM,
			Remotes.COLLECT,
			Remotes.TITLE,
			Remotes.ROOM,
			Remotes.EQUIP,
			Remotes.LOOK,
			Remotes.PROFILE,
		}
	do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		out[name] = remote
	end
	folder.Parent = ReplicatedStorage
	return out
end

-- No aparelho: espera o servidor criar.
function Remotes.get(name: string): RemoteEvent
	return ReplicatedStorage:WaitForChild(FOLDER):WaitForChild(name) :: RemoteEvent
end

return Remotes
