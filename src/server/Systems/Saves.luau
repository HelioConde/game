--!strict
-- O progresso de cada jogador enquanto ele está no servidor. A ficha daqui é a
-- única que vale; o aparelho só recebe cópias e manda pedidos.
--
-- Entrar: carrega com trava. Se não der, joga com uma ficha provisória que NUNCA é
-- gravada, avisa "sem salvar" e continua tentando; quando a de verdade abre, ela
-- entra no lugar da provisória.
-- Durante: grava logo depois de uma mudança e, no mínimo, a cada AUTOSAVE.
-- Sair ou servidor fechando: grava e solta a trava.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Loot = require(ReplicatedStorage.Shared.Loot)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Rules = require("./Rules")
local Store = require("./Store")

local AUTOSAVE = 60 -- também renova a trava; tem que ser bem menor que Store.STALE
local SAVE_GAP = 10 -- a mesma chave não pode ser gravada toda hora
local BUSY_TRIES, BUSY_WAIT = 6, 5 -- espera o servidor anterior terminar de gravar
local RETRY = 30
local CLOSE_LIMIT = 25 -- o Roblox dá 30 s para fechar

type Bucket = { tokens: number, at: number }
type Session = {
	player: Player,
	id: string, -- dono da trava; novo a cada visita, mesmo no mesmo servidor
	profile: Rules.Profile?,
	real: boolean, -- veio do DataStore e pode ser gravada
	healthy: boolean, -- a última gravação deu certo
	dirty: boolean,
	busy: boolean, -- gravando agora
	savedAt: number,
	loading: boolean, -- `join` ainda está cuidando da abertura
	gone: boolean,
	run: { mission: number, at: number }?,
	runs: number,
	drops: { Loot.Item },
	gained: number,
	completed: { string },
	record: Missions.NewRecord,
	playing: number?, -- última dificuldade começada nesta visita
	buckets: { [string]: Bucket },
}

local Saves = {}

local store: DataStore? = nil
local sessions: { [Player]: Session } = {}
local remotes: { [string]: RemoteEvent } = {}
local random = Random.new()

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = copy(v)
	end
	return out
end

local function send(s: Session)
	local p = s.profile
	if not p or s.gone then
		return
	end
	local view: Remotes.View = {
		version = p.version,
		level = p.level,
		xp = p.xp,
		mission = p.mission,
		ranks = p.ranks,
		bag = p.bag,
		status = if s.real and s.healthy then "salvo" else "sem salvar",
		runs = s.runs,
		drops = s.drops,
		gained = s.gained,
		missions = Missions.active(p.missions, s.playing or p.mission),
		completed = s.completed,
		record = s.record,
		records = p.missions.records,
		challenges = p.missions,
	}
	remotes[Remotes.PROFILE]:FireClient(s.player, view)
end

------------------------------------------------------------------- gravar

local function save(s: Session, release: boolean)
	while s.busy do
		task.wait()
	end
	local ds, profile = store, s.profile
	if not ds or not profile or not s.real then
		return
	end
	s.busy = true
	s.dirty = false
	s.savedAt = os.clock()
	local result = Store.save(ds, s.player.UserId, s.id, copy(profile), release)
	s.busy = false
	local before = s.healthy
	s.healthy = result == "ok"
	if result == "error" then
		s.dirty = true
	elseif result == "lost" then
		warn(`[Salvar] a ficha de {s.player.UserId} foi aberta em outro servidor`)
		s.real = false
	end
	if s.healthy ~= before then
		send(s)
	end
end

local function keepSaving(s: Session)
	while not s.gone and s.real do
		task.wait(2)
		local since = os.clock() - s.savedAt
		if not s.gone and (since >= AUTOSAVE or s.dirty and since >= SAVE_GAP) then
			save(s, false)
		end
	end
end

------------------------------------------------------------- entrar e sair

-- Uma rodada de tentativas. Devolve true se abriu, false se ainda vale tentar
-- depois, nil se não adianta.
local function open(s: Session, ds: DataStore): boolean?
	for try = 1, BUSY_TRIES do
		local result, profile = Store.load(ds, s.player.UserId, s.id)
		if result == "ok" and profile then
			s.profile, s.real, s.healthy = profile, true, true
			s.savedAt = os.clock()
			return true
		elseif result == "bad" then
			return nil
		elseif result == "error" or s.gone then
			return false
		end
		if try < BUSY_TRIES then
			task.wait(BUSY_WAIT)
		end
	end
	return false
end

local function join(player: Player)
	if sessions[player] then
		return
	end
	local s: Session = {
		player = player,
		id = HttpService:GenerateGUID(false),
		profile = nil,
		real = false,
		healthy = false,
		dirty = false,
		busy = false,
		savedAt = 0,
		loading = true,
		gone = false,
		run = nil,
		runs = 0,
		drops = {},
		gained = 0,
		completed = {},
		record = { time = false, letter = false, first = false },
		playing = nil,
		buckets = {},
	}
	sessions[player] = s

	local ds = store
	local opened: boolean? = nil
	if ds then
		opened = open(s, ds)
		while opened == false and not s.gone do
			if not s.profile then
				s.profile = Rules.newProfile() -- provisória
				send(s)
			end
			if RunService:IsStudio() then
				break
			end
			local again = os.clock() + RETRY
			while os.clock() < again and not s.gone do
				task.wait(0.5)
			end
			if not s.gone then
				opened = open(s, ds)
			end
		end
	end
	s.loading = false
	if s.gone then
		-- saiu enquanto carregava: só devolve a trava
		save(s, true)
		sessions[player] = nil
		return
	end
	if not s.profile then
		s.profile = Rules.newProfile()
	end
	send(s)
	if opened then
		keepSaving(s)
	end
end

local function leave(player: Player)
	local s = sessions[player]
	if not s or s.gone then
		return
	end
	s.gone = true
	if s.loading then
		return -- `join` percebe e termina a limpeza
	end
	save(s, true) -- ficha provisória não é gravada
	sessions[player] = nil
end

local function closeServer()
	for player in sessions do
		task.spawn(leave, player)
	end
	local start = os.clock()
	while next(sessions) and os.clock() - start < CLOSE_LIMIT do
		task.wait(0.1)
	end
end

------------------------------------------------------------------ pedidos

-- Limite de pedidos: `rate` por segundo, com folga de `burst`.
local function allow(s: Session, key: string, rate: number, burst: number): boolean
	local now = os.clock()
	local b: Bucket = s.buckets[key] or { tokens = burst, at = now }
	s.buckets[key] = b
	b.tokens = math.min(burst, b.tokens + (now - b.at) * rate)
	b.at = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

local function on(name: string, rate: number, burst: number, act: (Session, ...unknown) -> ())
	remotes[name].OnServerEvent:Connect(function(player: Player, ...: unknown)
		local s = sessions[player]
		if s and not s.gone and allow(s, name, rate, burst) then
			act(s, ...)
		end
	end)
end

local function connect()
	on(Remotes.RUN_START, 0.5, 4, function(s, mission)
		local p = s.profile
		-- ainda carregando: a primeira missão está sempre liberada
		s.run = if Rules.canStart(mission, if p then p.mission else 1)
			then { mission = mission :: number, at = os.clock() }
			else nil
		if s.run then
			s.playing = s.run.mission
		end
	end)

	on(Remotes.RUN_END, 0.5, 4, function(s, won, area, kills, letter, raw)
		local p, run = s.profile, s.run
		local summary = Rules.readSummary(won, area, kills, letter)
		if not p or not run or not summary then
			return
		end
		s.run = nil -- um começo vale um fim
		local seed = random:NextInteger(1, 2147483647)
		local elapsed = os.clock() - run.at
		local reward, reason = Rules.finish(p, run.mission, summary, elapsed, seed)
		if reward then
			s.runs += 1
			s.drops, s.gained = reward.drops, reward.xp
			local problem: string?
			s.completed, s.record, problem = Rules.track(p, run.mission, summary, raw, elapsed)
			if problem then
				warn(`[Salvar] desafios de {s.player.UserId} não contaram: {problem}`)
			end
			s.dirty = true
		else
			warn(`[Salvar] partida de {s.player.UserId} recusada: {reason}`)
		end
		send(s)
	end)

	-- recusado também responde, para a tela voltar ao que vale
	on(Remotes.CLAIM, 2, 6, function(s, id)
		if s.profile and Rules.claim(s.profile, id) then
			s.dirty = true
		end
		send(s)
	end)

	on(Remotes.EQUIP, 5, 15, function(s, uid)
		if s.profile and Rules.equip(s.profile, uid) then
			s.dirty = true
		end
		send(s)
	end)

	on(Remotes.LOOK, 5, 15, function(s, slot, uid)
		if s.profile and Rules.setLook(s.profile, slot, uid) then
			s.dirty = true
		end
		send(s)
	end)
end

function Saves.start()
	store = Store.open()
	remotes = Remotes.create()
	connect()
	Players.PlayerRemoving:Connect(leave)
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		task.spawn(join, player)
	end
	game:BindToClose(closeServer)
end

return Saves
