--!nocheck
-- Confere o progresso salvo com um Roblox de mentira (relógio, DataStore e
-- jogadores falsos): lune run tests/save
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")

------------------------------------------------------------ Roblox de mentira

local now = 1000 -- segundos; os.time e os.clock andam juntos
local sleeping = {}
local function resume(co, ...)
	local ok, problem = coroutine.resume(co, ...)
	if not ok then
		error(debug.traceback(co, problem), 0)
	end
end
local task = {
	wait = function(t)
		table.insert(sleeping, { at = now + math.max(t or 0, 1 / 60), co = coroutine.running() })
		return coroutine.yield()
	end,
	spawn = function(f, ...)
		resume(coroutine.create(f), ...)
	end,
	delay = function(t, f, ...)
		local args = { ... }
		table.insert(sleeping, {
			at = now + t,
			co = coroutine.create(function()
				f(table.unpack(args))
			end),
		})
	end,
}
local function pass(seconds)
	local stop = now + seconds
	while true do
		local first
		for i, s in sleeping do
			if s.at <= stop and (not first or s.at < sleeping[first].at) then
				first = i
			end
		end
		if not first then
			break
		end
		local s = table.remove(sleeping, first)
		now = math.max(now, s.at)
		resume(s.co)
	end
	now = stop
end

local function signal()
	local list = {}
	return {
		Connect = function(_, f)
			table.insert(list, f)
		end,
		fire = function(...)
			for _, f in list do
				task.spawn(f, ...)
			end
		end,
	}
end

-- O banco guarda texto JSON, como o de verdade: tabela torta aparece aqui.
local db = {}
local failing, noStore, studio = 0, false, false
local writes = 0
local bank = {
	UpdateAsync = function(_, key, change)
		task.wait(0.1)
		if failing > 0 then
			failing -= 1
			error("502: DataStore fora do ar")
		end
		local new, ids = change(if db[key] then serde.decode("json", db[key]) else nil)
		if new ~= nil then
			assert(type(ids) == "table" and ids[1], "faltou o id do dono")
			db[key] = serde.encode("json", new)
			writes += 1
		end
		return new
	end,
}
local function stored(id)
	return db[`u_{id}`] and serde.decode("json", db[`u_{id}`])
end

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local guid, quiet = 0, true
local sent, meterDown, warnings = {}, false, 0 -- medições
local function meter(kind)
	return function(_, player, ...)
		assert(not studio, "mediu no Studio")
		assert(not meterDown, "AnalyticsService fora do ar")
		table.insert(sent, { kind = kind, id = player.UserId, ... })
	end
end
local function newServer()
	local remotes, players, closing = {}, {}, nil
	local function instance(class)
		local o = { ClassName = class }
		if class == "RemoteEvent" then
			o.OnServerEvent = signal()
			o.FireClient = function(_, player, view)
				-- quem recebe nunca pode mexer na ficha do servidor
				player.view = serde.decode("json", serde.encode("json", view))
				player.got += 1
				player.arrived.fire(player.view)
			end
		end
		return setmetatable({}, {
			__index = o,
			__newindex = function(self, k, v)
				o[k] = v
				if k == "Name" and class == "RemoteEvent" then
					remotes[v] = self
				end
			end,
		})
	end
	local added, removing = signal(), signal()
	local services = {
		ReplicatedStorage = {
			Shared = setmetatable({}, {
				__index = function(_, k)
					return "shared/" .. k
				end,
			}),
		},
		Players = {
			PlayerAdded = added,
			PlayerRemoving = removing,
			GetPlayers = function()
				return {}
			end,
		},
		HttpService = {
			GenerateGUID = function()
				guid += 1
				return `visita-{guid}`
			end,
		},
		RunService = {
			IsStudio = function()
				return studio
			end,
		},
		AnalyticsService = {
			LogCustomEvent = meter("evento"),
			LogOnboardingFunnelStepEvent = meter("funil"),
		},
		DataStoreService = {
			GetDataStore = function()
				assert(not noStore, "You must publish this place to the web to access DataStore")
				return bank
			end,
		},
	}
	local cache = {}
	local env = {
		game = {
			GetService = function(_, name)
				return assert(services[name], name)
			end,
			BindToClose = function(_, f)
				closing = f
			end,
		},
		task = task,
		os = {
			time = function()
				return math.floor(now)
			end,
			clock = function()
				return now
			end,
		},
		Enum = {
			AnalyticsCustomFieldKeys = {
				CustomField01 = { Name = "um" },
				CustomField02 = { Name = "dois" },
				CustomField03 = { Name = "tres" },
			},
		},
		warn = function(...)
			warnings += 1
			if not quiet then
				print(...)
			end
		end,
		Instance = { new = instance },
		Random = {
			new = function()
				return {
					NextInteger = function(_, a, b)
						return math.random(a, b)
					end,
				}
			end,
		},
	}
	local function load(path)
		if cache[path] == nil then
			local folder = string.match(path, "^(.*)/")
			local e = table.clone(env)
			e.require = function(p)
				return load((string.gsub(p, "^%./", folder .. "/")))
			end
			local source = fs.readFile(`src/{path}.luau`)
			cache[path] = luau.load(source, {
				debugName = path,
				environment = setmetatable(e, { __index = getfenv(0) }),
				injectGlobals = true,
			})()
		end
		return cache[path]
	end
	load("server/Systems/Saves").start()

	local server = { load = load }
	function server.join(id)
		local player = { UserId = id, got = 0, arrived = signal() }
		players[player] = true
		added.fire(player)
		return player
	end
	function server.leave(player)
		players[player] = nil
		removing.fire(player)
	end
	function server.send(player, name, ...)
		remotes[name].OnServerEvent.fire(player, ...)
	end
	-- o SaveClient de verdade, no aparelho deste jogador
	function server.client(player)
		local function child(name)
			return {
				FireServer = function(_, ...)
					remotes[name].OnServerEvent.fire(player, ...)
				end,
				OnClientEvent = player.arrived,
			}
		end
		services.ReplicatedStorage.WaitForChild = function()
			return {
				WaitForChild = function(_, name)
					return child(name)
				end,
			}
		end
		cache["client/Controllers/SaveClient"] = nil
		return load("client/Controllers/SaveClient")
	end
	function server.close()
		task.spawn(closing)
	end
	return server
end

local START, END, EQUIP, LOOK = "InicioPartida", "FimPartida", "Equipar", "Visual"
local CLAIM, COLLECT, TITLE, ROOM = "Receber", "ReceberConjunto", "Titulo", "Sala"
local one = newServer()
local Rules = one.load("server/Systems/Rules")
local Store = one.load("server/Systems/Store")
local Loot = one.load("shared/Loot")
local Missions = one.load("shared/Missions")
local Titles = one.load("shared/Titles")
local Metrics = one.load("server/Systems/Metrics")
local Outfits = one.load("shared/Outfits")
local Dungeon = one.load("shared/Dungeon")
local Config = one.load("shared/Config")
local Progress = one.load("shared/Progress")
local Stage = one.load("shared/Stage")
local ROOMS = #Stage.rooms
local NAN, INF = 0 / 0, math.huge
local HOSTILE = { NAN, INF, -INF, -1, 0, 0.5, 1e18, "1", "", true, {}, { 1 }, function() end }

local function killsToWin()
	local n = 0
	for _, room in Stage.rooms do
		for _, wave in room.waves do
			n += #wave
		end
	end
	return n
end
local WIN = killsToWin()

--------------------------------------------------------------- regras puras

-- Fichas antigas, novas demais e estragadas
do
	assert(Rules.migrate(Rules.newProfile()), "ficha nova tem que ser válida")
	for _, bad in { NAN, 5, "x", true, {}, { version = "1" }, { version = NAN }, { version = 99 } } do
		assert(Rules.migrate(bad) == nil, "aceitou ficha estragada")
	end
	assert(Rules.migrate(nil) == nil)
	for _, key in { "level", "xp", "mission", "ranks", "bag" } do
		for _, value in { NAN, -1, "7", INF, function() end } do
			local p = Rules.newProfile()
			p[key] = value
			assert(Rules.migrate(p) == nil, `aceitou {key} = {value}`)
		end
		local p = Rules.newProfile()
		p[key] = nil
		assert(Rules.migrate(p) == nil, `aceitou ficha sem {key}`)
	end
	local p = Rules.newProfile()
	p.bag.items = { { uid = 1 } }
	assert(Rules.migrate(p) == nil, "aceitou item quebrado")

	-- a corrente de migração anda um passo por vez, e um erro nela não perde nada
	local real = Rules.VERSION
	Rules.VERSION = real + 2
	local function old()
		local o = Rules.newProfile()
		o.version, o.level, o.nivel = real, nil, 9
		return o
	end
	assert(Rules.migrate(old()) == nil, "faltava o passo e mesmo assim aceitou")
	Rules.MIGRATIONS[real] = function(data)
		data.level, data.nivel = data.nivel, nil
		return data
	end
	Rules.MIGRATIONS[real + 1] = function(data)
		data.level += 1
		return data
	end
	local new = Rules.migrate(old())
	assert(new and new.level == 10 and new.nivel == nil and new.version == real + 2)
	Rules.MIGRATIONS[real + 1] = function()
		error("passo com defeito")
	end
	assert(Rules.migrate(old()) == nil, "migração quebrada foi aceita")
	Rules.VERSION = real
	Rules.MIGRATIONS[real], Rules.MIGRATIONS[real + 1] = nil, nil
end

-- Ficha da versão 1, como foi gravada antes dos desafios: abre sem perder nada
local V1 = [[{"version":1,"level":7,"xp":123,"mission":4,"ranks":{"1":"S","2":"B","3":"C"},
	"bag":{"items":[{"uid":1,"piece":"guardia_peito","slot":"peito","rarity":"raro","level":1,
	"stats":{"hp":10,"power":0,"mana":0}},{"uid":2,"piece":"guardia_botas","slot":"botas",
	"rarity":"comum","level":2,"stats":{"hp":3,"power":0,"mana":6}}],
	"equipped":{"peito":1},"look":{"botas":2},"nextUid":3,"pity":5}}]]
local function kept(new)
	local old = serde.decode("json", V1)
	for _, key in { "level", "xp", "mission" } do
		assert(new[key] == old[key], `a migração perdeu {key}`)
	end
	for m, letter in old.ranks do
		assert(new.ranks[m] == letter, "a migração perdeu notas")
	end
	assert(#new.bag.items == 2 and new.bag.nextUid == 3 and new.bag.pity == 5)
	assert(new.bag.equipped.peito == 1 and new.bag.look.botas == 2)
	for i, item in old.bag.items do
		for key, value in item do
			if key ~= "stats" then
				assert(new.bag.items[i][key] == value, "a migração mexeu na mochila")
			end
		end
		assert(new.bag.items[i].stats.hp == item.stats.hp)
	end
end
do
	local new = Rules.migrate(serde.decode("json", V1))
	assert(new and new.version == Rules.VERSION)
	kept(new)
	assert(new.missions.records["1"].letter == "S" and new.missions.records["3"].letter == "C")
	assert(new.missions.records["1"].time == nil and next(new.missions.claimed) == nil)
	-- desafio estragado se conserta sozinho; o resto da ficha fica
	for _, bad in { NAN, "x", {}, { ready = { vencer = 1e9 }, records = 3 }, function() end } do
		local p = serde.decode("json", V1)
		p.version, p.missions = Rules.VERSION, bad
		local fixed = Rules.migrate(p)
		assert(fixed and #Missions.active(fixed.missions, 1) == 3)
		kept(fixed)
	end
end

-- Ficha da versão 2: também abre sem perder nada, e ganha o que já merecia
local function v2()
	local p = serde.decode("json", V1)
	p.version = 2
	p.missions = {
		claimed = { vencer = true, combo40 = true },
		ready = { esquivas5 = 3 },
		progress = { cogumelos40 = 22, r_chefe2 = 1 },
		tries = { notaB = 2 },
		turn = 4,
		records = {
			["1"] = { time = 131.5, letter = "S" },
			["2"] = { time = 160, letter = "B" },
			["3"] = { letter = "C" },
		},
	}
	return p
end
do
	local new = Rules.migrate(v2())
	assert(new and new.version == 3)
	kept(new)
	for name, value in v2().missions do
		assert(same(value, new.missions[name]), `a migração perdeu {name}`)
	end
	assert(
		new.missions.claimed.vencer and new.missions.ready.esquivas5 == 3 and new.missions.turn == 4
	)
	assert(new.missions.progress.cogumelos40 == 22 and new.missions.tries.notaB == 2)
	assert(new.missions.records["1"].time == 131.5)
	-- títulos e coleção saem do que já existia
	assert(
		new.titles.wins == 3 and new.titles.owned.v1 and new.titles.owned.s1 and new.titles.owned.d3
	)
	assert(new.titles.shown == "v1" and new.collection.found.guardia_peito == 2)
	assert(new.funnel == Metrics.DONE, "quem já jogava entrou no funil de novato")
	assert(next(new.skills.ups) == nil and #new.skills.loadouts == 0 and new.skills.using == 1)
	assert(next(new.champion) == nil)
	-- abrir de novo não muda mais nada
	local again = Rules.migrate(serde.decode("json", serde.encode("json", new)))
	assert(again.titles.wins == 3 and again.missions.progress.cogumelos40 == 22)
	kept(again)

	-- campos novos estragados se consertam e não trancam a ficha
	for _, key in { "titles", "collection", "skills", "champion", "funnel" } do
		for _, bad in
			{
				NAN,
				INF,
				-1,
				0.5,
				"x",
				true,
				{},
				{ { 1 } },
				{ owned = 1, found = 1, paid = 1, ups = 1, loadouts = 1 },
			}
		do
			local p = serde.decode("json", serde.encode("json", new))
			p[key] = bad
			local fixed = Rules.migrate(p)
			assert(fixed, `{key} estragado trancou a ficha`)
			kept(fixed)
			assert(#Titles.LIST >= 1 and type(fixed.funnel) == "number" and fixed.funnel % 1 == 0)
		end
		local p = serde.decode("json", serde.encode("json", new))
		p[key] = nil
		kept(Rules.migrate(p))
	end
	-- o lugar da árvore guarda o que é válido e só isso
	local p = Rules.newProfile()
	p.skills = {
		ups = { refrao = 4, solo = 9, x = NAN, [3] = 1, coro = 2 },
		using = 7,
		loadouts = { { ["1"] = "refrao", ["2"] = 5, ["9"] = "z" }, {}, {}, { ["1"] = "sobra" } },
	}
	p.champion = { ["1"] = { time = 90, letter = "A" }, ["2"] = { time = -1 }, x = 1 }
	p = Rules.migrate(p)
	assert(
		p.skills.ups.refrao == 4
			and p.skills.ups.coro == 2
			and not p.skills.ups.solo
			and not p.skills.ups.x
	)
	assert(
		#p.skills.loadouts == 3
			and p.skills.loadouts[1]["1"] == "refrao"
			and not p.skills.loadouts[1]["2"]
	)
	assert(p.skills.using == 1 and p.champion["1"].letter == "A" and not p.champion["2"])
end

-- Pedido de começar e resumo: só passa o que faz sentido
do
	assert(Rules.canStart(1, 1) and Rules.canStart(2, 3) and not Rules.canStart(4, 3))
	for _, bad in HOSTILE do
		assert(not Rules.canStart(bad, 50), `começou a missão {bad}`)
		assert(not Rules.readSummary(bad == true and 1 or bad, ROOMS, WIN, "S"))
		assert(not Rules.readSummary(true, bad, WIN, "S"))
		assert(bad == 0 or not Rules.readSummary(false, 1, bad, "S"))
		assert(not Rules.readSummary(true, ROOMS, WIN, bad))
	end
	assert(not Rules.canStart(nil, 5) and not Rules.readSummary(nil, nil, nil, nil))
	assert(not Rules.readSummary(true, ROOMS - 1, WIN, "S"), "venceu fora da sala do chefe")
	assert(
		not Rules.readSummary(false, ROOMS + 1, 0, "S")
			and not Rules.readSummary(true, ROOMS, WIN, "SSS")
	)
	assert(Rules.readSummary(false, 1, 0, "F") and Rules.readSummary(true, ROOMS, WIN, "SS"))
end

-- Prêmio: recusa não muda nada; mentira nas mortes não rende mais XP
do
	local function finish(won, area, kills, elapsed, letter)
		local p = Rules.newProfile()
		local before = serde.encode("json", p)
		local reward, reason = Rules.finish(
			p,
			1,
			{ won = won, area = area, kills = kills, letter = letter or "C" },
			elapsed,
			5
		)
		if not reward then
			assert(serde.encode("json", p) == before and reason, "recusa mexeu na ficha")
		end
		return reward, p
	end
	assert(not finish(true, ROOMS, WIN, 5), "venceu em 5 segundos")
	assert(not finish(true, ROOMS, WIN - 1, 200), "venceu sem matar todos")
	assert(not finish(false, 1, 7, 3), "perdeu as 3 vidas em 3 segundos")
	assert(not finish(false, 3, 0, 200), "chegou na sala 3 sem matar ninguém")
	local lost, p = finish(false, 1, 3, 9)
	assert(lost and lost.xp > 0 and #lost.drops == 0 and p.mission == 1 and next(p.ranks) == nil)
	assert(finish(false, 1, 7, 9).xp > lost.xp, "o XP não depende das mortes")
	assert(finish(false, 1, 1e6, 9).xp == finish(false, 1, 7, 9).xp, "mortes demais renderam XP")
	assert(finish(true, ROOMS, 1e6, 200).xp == finish(true, ROOMS, WIN + 3, 200).xp)
	local win, q = finish(true, ROOMS, WIN, 200, "S")
	assert(
		#win.drops >= 1 and #q.bag.items == #win.drops and q.mission == 2 and q.ranks["1"] == "S"
	)
	assert(finish(true, ROOMS, WIN, 200, "SS").xp > finish(true, ROOMS, WIN, 200, "C").xp)
	-- rank pior não apaga o melhor, e missão antiga não tranca a nova
	q.mission = 7
	Rules.finish(q, 1, { won = true, area = ROOMS, kills = WIN, letter = "D" }, 200, 6)
	assert(q.ranks["1"] == "S" and q.mission == 7)
	q.mission = Rules.MAX_MISSION
	Rules.finish(q, q.mission, { won = true, area = ROOMS, kills = WIN * 9, letter = "D" }, 999, 6)
	assert(q.mission == Rules.MAX_MISSION and Rules.migrate(q))
end

-- O resumo de uma vitória comum, para testar o que o servidor confere
local function runOf(mission, letter, time, fields)
	local run = Missions.newRun(mission)
	run.won, run.letter, run.time, run.maxCombo = true, letter, time, 45
	run.killsByKind = { chefe = 1, cogumelo = 16, geleca = WIN - 17 }
	for k, v in fields or {} do
		run[k] = v
	end
	return run
end

-- Desafios e recordes: só conta o que bate com a partida aceita
do
	local function track(raw, elapsed, letter)
		local p = Rules.newProfile()
		local before = serde.encode("json", p)
		local s = { won = true, area = ROOMS, kills = WIN, letter = letter or "A" }
		local ids, record, problem = Rules.track(p, 1, s, raw, elapsed or 150)
		if problem then
			assert(serde.encode("json", p) == before and #ids == 0, "recusa mexeu na ficha")
			assert(not record.time and not record.letter and not record.first)
		end
		return p.missions, ids, record, problem
	end
	local state, ids, record, problem = track(runOf(1, "A", 140))
	assert(not problem and table.find(ids, "vencer") and table.find(ids, "combo40"))
	assert(record.first and record.time and record.letter)
	assert(state.records["1"].time == 140 and state.records["1"].letter == "A")

	-- o tempo fica entre o mínimo possível e o relógio do servidor + 2 s
	local floor = Rules.minSeconds({ won = true, area = ROOMS, kills = WIN, letter = "A" })
	state = track(runOf(1, "A", 1))
	assert(math.abs(state.records["1"].time - floor) < 0.01, "recorde abaixo do possível")
	state = track(runOf(1, "A", 151.5), 150)
	assert(state.records["1"].time == 151.5, "a folga de 2 s não valeu")
	state = track(runOf(1, "A", 9000), 150)
	assert(state.records["1"].time == 152, "tempo maior que o relógio do servidor")

	for _, bad in
		{
			runOf(1, "SS", 140), -- nota diferente da que foi aceita
			runOf(1, "A", 140, { won = false }),
			runOf(1, "A", 140, { killsByKind = { chefe = 1, cogumelo = WIN } }), -- soma errada
			runOf(1, "A", 140, { killsByKind = { cogumelo = WIN } }), -- venceu sem o chefe
			runOf(1, "A", NAN),
			runOf(1, "A", 140, { maxCombo = INF }),
			{},
		}
	do
		local _, _, _, why = track(bad)
		assert(why, "resumo torto contou")
	end
	for _, bad in HOSTILE do
		local _, _, _, why = track(bad)
		assert(why)
	end
	assert(select(4, track(nil)))
	-- número absurdo, mesmo com a soma certa
	local p = Rules.newProfile()
	local s = { won = true, area = ROOMS, kills = 5000, letter = "A" }
	local run = runOf(1, "A", 140, { killsByKind = { chefe = 1, guaxinim = 4999 } })
	assert(#Rules.track(p, 1, s, run, 150) == 0 and next(p.missions.progress) == nil)

	-- prêmio: uma vez só, e sobe de nível
	p = Rules.newProfile()
	p.missions.ready.vencer, p.xp = 1, 40
	assert(Rules.claim(p, "vencer") and p.level == 2 and p.xp == 30)
	for _, id in { "vencer", "combo40", "nada" } do
		assert(not Rules.claim(p, id))
	end
	for _, id in HOSTILE do
		assert(not Rules.claim(p, id))
	end
	assert(not Rules.claim(p, nil) and p.level == 2 and p.xp == 30 and Rules.migrate(p))
end

-- Peça garantida, conjunto e títulos: uma vez só, e sem mexer na garantia do baú
do
	local p = Rules.newProfile()
	p.missions.ready.notaA, p.bag.pity = 2, 6
	assert(Rules.claim(p, "notaA") and not Rules.claim(p, "notaA"))
	local item = p.bag.items[1]
	assert(
		#p.bag.items == 1
			and item.piece == "guardia_arma"
			and item.rarity == "epico"
			and item.level == 2
	)
	assert(p.bag.pity == 6 and p.collection.found.guardia_arma == 4 and Rules.equip(p, item.uid))
	assert(not Rules.collect(p, "guardia"), "pagou conjunto incompleto")
	for _, piece in Outfits.SETS.guardia do
		p.collection.found[piece] = 1
	end
	local level, xp = p.level, p.xp
	for _, bad in HOSTILE do
		assert(not Rules.collect(p, bad) and not Rules.showTitle(p, bad))
	end
	assert(Rules.collect(p, "guardia") and (p.level > level or p.xp > xp))
	assert(not Rules.collect(p, "guardia"), "pagou o conjunto 2 vezes")
	local new = Rules.award(p)
	assert(#new == 1 and new[1] == "c1" and p.titles.shown == "c1" and #Rules.award(p) == 0)
	assert(Rules.showTitle(p, nil) and not p.titles.shown and Rules.showTitle(p, "c1"))
	assert(not Rules.showTitle(p, "v60"), "mostrou título que não tem")
	assert(Rules.migrate(p))
end

-- Contra partidas de verdade: um robô forte demais joga e o resultado dele tem que
-- ser aceito, com o XP batendo com o que a tela mostrou
do
	local fastest = INF
	for mission = 1, 6 do
		for seed = 1, 6 do
			local d = Dungeon.new(mission, Progress.new(), seed * 97)
			local h, real, n = d.hero, 0, 0
			local run = Missions.newRun(mission)
			local function track(s)
				run.won, run.letter, run.time, run.maxCombo = s.won, s.letter, d.time, h.maxCombo
				local _, record, problem = Rules.track(Rules.newProfile(), mission, s, run, real)
				assert(not problem, `resumo honesto recusado: {problem} (sala {d.area})`)
				return record
			end
			while not d.won do
				h.power, h.maxHp, h.hp, h.mana = 1e4, 1e6, 1e6, 300
				local near, far = nil, 1e9
				for _, m in d.mobs do
					if m.state ~= "dead" and math.abs(m.x - h.x) < far then
						near, far = m, math.abs(m.x - h.x)
					end
				end
				local input = Dungeon.noInput()
				n += 1
				if near then
					input.x = math.sign(near.x - h.x)
					input.attack = n % 4 == 0
					input.skill = if n % 30 == 0 then 3 else 0
					input.jump = near.y > h.y + 3 and n % 20 == 0
				else
					input.x, input.dash = 1, n % 10 == 0
				end
				Dungeon.step(d, input, Config.STEP)
				for _, e in d.events do
					Missions.event(run, e.kind, e.tag)
				end
				table.clear(d.events)
				real += Config.STEP
				assert(real < 600, "o robô travou")

				-- perder a qualquer momento também tem que ser aceito
				if n % 240 == 0 then
					local s = { won = false, area = d.area, kills = d.kills, letter = "C" }
					local reward, reason =
						Rules.finish(Rules.newProfile(), mission, s, math.max(real, 8), 1)
					assert(reward, `derrota honesta recusada: {reason} (sala {d.area})`)
					assert(not track(s).time, "derrota virou recorde")
				end
			end
			fastest = math.min(fastest, real)
			local s = { won = true, area = d.area, kills = d.kills, letter = "C" }
			local reward, reason = Rules.finish(Rules.newProfile(), mission, s, real, 1)
			assert(reward, `vitória honesta recusada: {reason} ({real} s)`)
			assert(track(s).first)
			local off = math.abs(reward.xp - d.xp) / d.xp
			assert(
				off <= (if mission == 1 then 0 else 0.08),
				`XP: servidor {reward.xp}, jogo {d.xp}, missão {mission}`
			)
		end
	end
	local floor = Rules.minSeconds({ won = true, area = ROOMS, kills = WIN, letter = "C" })
	print(
		string.format(
			"vitória mais rápida do robô invencível: %.0f s; mínimo aceito: %.0f s",
			fastest,
			floor
		)
	)
end

--------------------------------------------------------- servidor de ponta a ponta

local function win(server, player, mission, letter)
	server.send(player, START, mission)
	pass(120)
	server.send(player, END, true, ROOMS, WIN + (mission - 1) * 40, letter or "A")
end

-- Jogar, equipar, sair e voltar
do
	local p = one.join(1)
	pass(1)
	assert(p.view.status == "salvo" and p.view.level == 1 and p.view.runs == 0)
	win(one, p, 1)
	assert(p.view.runs == 1 and p.view.mission == 2 and #p.view.drops >= 1 and p.view.gained > 0)
	local item = p.view.drops[1]
	one.send(p, EQUIP, item.uid)
	assert(p.view.bag.equipped[item.slot] == item.uid)
	one.send(p, LOOK, item.slot, item.uid)
	assert(p.view.bag.look[item.slot] == item.uid)
	one.send(p, LOOK, item.slot, nil)
	assert(p.view.bag.look[item.slot] == nil)
	pass(15)
	assert(stored(1).data.mission == 2 and stored(1).lock, "não gravou durante a partida")
	local last = p.view
	one.leave(p)
	pass(1)
	assert(not stored(1).lock, "saiu e não soltou a trava")
	p = one.join(1)
	pass(1)
	assert(
		p.view.xp == last.xp
			and p.view.level == last.level
			and p.view.bag.equipped[item.slot] == item.uid
	)
	one.leave(p)
	pass(5)
end

-- O mesmo caminho pelo SaveClient, como o jogo vai usar
do
	local p = one.join(10)
	local save = one.client(p)
	local views = {}
	save.start(function(view)
		table.insert(views, view)
	end)
	assert(save.status() == "carregando")
	pass(1)
	assert(save.status() == "salvo" and #views == 1)
	save.runStart(1)
	pass(100)
	save.runEnd({ won = true, area = ROOMS, kills = WIN, letter = "S" })
	local view = views[#views]
	assert(view.runs == 1 and view.ranks["1"] == "S" and #view.drops >= 1)
	local item = view.drops[1]
	save.equip(item.uid)
	save.setLook(item.slot, item.uid)
	assert(
		views[#views].bag.equipped[item.slot] == item.uid
			and views[#views].bag.look[item.slot] == item.uid
	)
	save.setLook(item.slot, nil)
	assert(views[#views].bag.look[item.slot] == nil)
	-- trocar de roupa feito louco: nenhum pedido se perde, a ordem fica e a última vale
	pass(5)
	local answers = #views
	for i = 1, 60 do
		save.setLook(item.slot, if i % 2 == 0 then item.uid else nil)
	end
	pass(30)
	assert(#views - answers == 60, `só {#views - answers} das 60 trocas tiveram resposta`)
	assert(views[#views].bag.look[item.slot] == item.uid)
	-- a chamada antiga, sem a contagem, valeu a partida mas não os desafios
	assert(#view.completed == 0 and view.records["1"] == nil and #view.missions == 3)

	-- com a contagem: desafios prontos, recorde e prêmio
	save.runStart(1)
	pass(150)
	local run = runOf(1, "?", 140)
	save.runEnd({ won = true, area = ROOMS, kills = WIN, letter = "B" }, run)
	view = views[#views]
	assert(view.runs == 2 and table.find(view.completed, "vencer"))
	assert(view.record.first and view.record.time and view.records["1"].time == 140)
	local row = view.missions[1]
	assert(
		row.id == "vencer" and row.ready and row.progress == row.goal and row.xp > 0 and row.text
	)
	local level, xp = view.level, view.xp
	save.claim("vencer")
	view = views[#views]
	assert(view.xp ~= xp or view.level > level, "o prêmio não chegou")
	level, xp = view.level, view.xp
	save.claim("vencer")
	view = views[#views]
	assert(view.level == level and view.xp == xp, "pagou 2 vezes")
	assert(view.missions[1].id ~= "vencer" and #view.missions == 3)

	-- repetir uma dificuldade antiga: melhora o recorde e não tranca a mais alta
	assert(view.mission == 2)
	save.runStart(2)
	pass(150)
	save.runEnd({ won = false, area = 1, kills = 0, letter = "F" }, Missions.newRun(2))
	view = views[#views]
	assert(view.runs == 3 and not view.record.time and #view.completed == 0)
	save.runStart(1)
	pass(150)
	save.runEnd({ won = true, area = ROOMS, kills = WIN, letter = "C" }, runOf(1, "?", 100))
	view = views[#views]
	assert(view.runs == 4 and view.mission == 2, "repetir a 1 trancou a 2")
	assert(view.record.time and not view.record.letter and not view.record.first)
	assert(view.records["1"].time == 100 and view.records["1"].letter == "B")
	-- as linhas de cada dificuldade saem do mesmo estado
	assert(#save.missions(1) == 3 and save.missions(2)[1].id == save.missions(1)[1].id)
	assert(save.missions(3)[1].xp >= save.missions(1)[1].xp)
	-- o mesmo resumo torto não derruba a partida
	save.runStart(1)
	pass(150)
	save.runEnd({ won = true, area = ROOMS, kills = WIN + 1, letter = "S" }, runOf(1, "?", 50))
	view = views[#views]
	assert(view.runs == 5 and view.gained > 0 and #view.completed == 0 and not view.record.time)
	assert(view.records["1"].time == 100)

	local last = view
	one.leave(p)
	pass(5)
	p = one.join(10)
	pass(1)
	assert(p.view.records["1"].time == 100 and p.view.records["1"].letter == "S")
	assert(p.view.challenges.claimed.vencer and p.view.xp == last.xp, "sair perdeu os desafios")
	one.leave(p)
	pass(5)
end

-- Quem jogava antes dos desafios entra e continua de onde parou
do
	table.clear(sent)
	db.u_11 = `\{"data":{V1}}`
	local p = one.join(11)
	pass(1)
	assert(p.view.status == "salvo" and p.view.version == 3 and p.view.records["2"].letter == "B")
	kept(p.view)
	one.leave(p)
	pass(5)
	assert(stored(11).data.version == 3)
	for _, e in sent do
		assert(e.kind ~= "funil", "quem já jogava entrou no funil de novato")
	end
	kept(stored(11).data)
end

-- Mensagens hostis: nada quebra e nada é ganho
do
	local p = one.join(2)
	pass(1)
	local clean = serde.encode("json", stored(2).data)
	for _, name in { START, END, CLAIM, COLLECT, TITLE, ROOM, EQUIP, LOOK } do
		for _, a in HOSTILE do
			for _, b in HOSTILE do
				one.send(p, name, a, b, a, b)
				pass(3)
			end
		end
		one.send(p, name)
	end
	-- fim sem começo; missão trancada; rápido demais; dois fins para um começo
	pass(10)
	one.send(p, END, true, ROOMS, WIN, "SS")
	one.send(p, START, 2)
	pass(200)
	one.send(p, END, true, ROOMS, WIN, "SS")
	pass(10)
	one.send(p, START, 1)
	pass(3)
	one.send(p, END, true, ROOMS, WIN, "SS", runOf(1, "SS", 3))
	pass(200)
	one.send(p, END, true, ROOMS, WIN, "SS")
	assert(p.view.runs == 0 and p.view.level == 1 and p.view.xp == 0 and #p.view.bag.items == 0)
	pass(70)
	local data = stored(2).data
	assert(data.funnel <= 2, "mensagem hostil andou no funil")
	data.funnel = serde.decode("json", clean).funnel
	assert(same(data, serde.decode("json", clean)), "mensagem hostil mudou a ficha")
	assert(
		#data.bag.items == 0
			and next(data.titles.owned) == nil
			and next(data.collection.found) == nil
	)

	-- enxurrada: o limite segura
	win(one, p, 1)
	local got = p.got
	for _ = 1, 5000 do
		one.send(p, EQUIP, 1)
	end
	assert(p.got - got <= 15, "o limite de pedidos não segurou")
	-- resumos hostis numa partida que vale: nada quebra e nenhum desafio anda
	local before = serde.encode("json", p.view.challenges)
	for _, bad in HOSTILE do
		one.send(p, START, 1)
		pass(150)
		one.send(p, END, true, ROOMS, WIN, "C", bad)
		assert(#p.view.completed == 0 and serde.encode("json", p.view.challenges) == before)
	end
	one.leave(p)
	pass(5)
end

-- Medições: o caminho de quem joga pela primeira vez, na ordem e uma vez só
do
	local function of(id, kind, name)
		local out = {}
		for _, e in sent do
			if e.id == id and e.kind == kind and (not name or e[1] == name) then
				table.insert(out, e)
			end
		end
		return out
	end
	table.clear(sent)
	local p = one.join(12)
	local save = one.client(p)
	local views = {}
	save.start(function(view)
		table.insert(views, view)
	end)
	pass(1)
	assert(#of(12, "funil") == 1 and stored(12))
	save.runStart(1)
	save.room(2)
	save.room(2)
	save.room(5) -- pulou: não vale
	assert(#of(12, "funil") == 3 and #of(12, "evento", "sala_alcancada") == 1)
	local got = #views
	pass(40)
	save.runEnd({ won = false, area = 3, kills = 20, letter = "D" })
	assert(#views == got + 1 and of(12, "evento", "partida_fim")[1][3].dois == "derrota na sala 3")
	save.runStart(1)
	assert(#of(12, "funil") == 3, "perder e tentar de novo não é passo novo")
	pass(150)
	save.runEnd({ won = true, area = ROOMS, kills = WIN, letter = "A" }, runOf(1, "?", 140))
	local view = views[#views]
	assert(#of(12, "funil") == 5 and #of(12, "evento", "chegou_no_chefe") == 1)
	assert(#of(12, "evento", "primeira_vez_bau") == 1)
	-- a mesma vitória na tela: títulos, coleção e o que fica à mostra
	assert(
		table.find(view.newTitles, "v1")
			and table.find(view.newTitles, "a1")
			and view.titles.shown == "v1"
	)
	local album = save.collection()
	assert(album.found == #view.drops or album.found >= 1)
	assert(album.total > album.found and album.percent < 100 and #album.sets >= 2)
	local rows = save.titles()
	assert(rows[1].owned and rows[1].shown and rows[2].progress == 1 and rows[2].goal == 5)
	save.setTitle("a1")
	assert(views[#views].titles.shown == "a1")
	save.setTitle("v60")
	assert(views[#views].titles.shown == "a1", "mostrou título que não tem")
	save.setTitle(nil)
	assert(views[#views].titles.shown == nil)
	save.collect("guardia")
	assert(views[#views].xp == view.xp, "pagou conjunto incompleto")
	save.equip(view.drops[1].uid)
	save.equip(view.drops[1].uid)
	assert(#of(12, "evento", "primeira_vez_vestir") == 1)
	save.runStart(1)
	pass(30)
	save.room(2)
	one.leave(p)
	pass(5)
	local steps = of(12, "funil")
	assert(#steps == Metrics.DONE)
	for i, e in steps do
		assert(e[1] == i and e[2] == Metrics.FUNNEL[i], "funil fora de ordem")
	end
	local quit = of(12, "evento", "saiu_no_meio")
	assert(#quit == 1 and quit[1][3].dois == "sala 2" and quit[1][2] == 30)
	assert(#of(12, "evento", "visita") == 1)
	-- voltou outro dia: o funil não recomeça
	p = one.join(12)
	pass(1)
	win(one, p, 1)
	one.leave(p)
	pass(5)
	assert(#of(12, "funil") == Metrics.DONE, "o funil recomeçou")
	-- só textos nos campos, e nunca dado da pessoa
	for _, e in sent do
		if e.kind == "evento" then
			assert(type(e[1]) == "string" and #e[1] <= 50 and type(e[2]) == "number")
			for _, value in e[3] do
				assert(
					type(value) == "string"
						and #value <= 50
						and not string.find(value, "12", 1, true)
				)
			end
		end
	end

	-- medição fora do ar não atrapalha partida nem gravação, e avisa uma vez só
	meterDown, warnings = true, 0
	p = one.join(13)
	pass(1)
	win(one, p, 1)
	one.leave(p)
	pass(5)
	assert(stored(13).data.mission == 2 and not stored(13).lock, "medir quebrou o salvamento")
	assert(warnings <= 2, `avisou {warnings} vezes`)
	meterDown = false
end

-- Trocar de servidor rápido: o segundo espera a trava; nada se perde
local two = newServer()
do
	local a = one.join(3)
	pass(1)
	win(one, a, 1)
	local b = two.join(3)
	pass(8)
	assert(b.view == nil, "abriu a ficha que ainda era do outro servidor")
	one.leave(a)
	pass(10)
	assert(b.view and b.view.mission == 2 and b.view.status == "salvo", "perdeu a última partida")
	two.leave(b)
	pass(5)
end

-- Servidor que caiu: a trava vence. O antigo, se voltar, não grava por cima
do
	local a = one.join(4)
	pass(1)
	local e = stored(4)
	e.lock = { id = "servidor-que-caiu", at = math.floor(now) }
	db.u_4 = serde.encode("json", e)
	local b = two.join(4)
	pass(40)
	assert(b.view.status == "sem salvar", "jogar sem salvar tem que avisar")
	pass(200)
	assert(b.view.status == "salvo", "a trava velha não venceu")
	win(two, b, 1)
	pass(15)
	win(one, a, 1, "SS")
	pass(70)
	assert(a.view.status == "sem salvar", "o servidor sem trava não avisou")
	assert(stored(4).data.ranks["1"] == "A", "o servidor sem trava gravou por cima")
	one.leave(a)
	two.leave(b)
	pass(5)
end

-- DataStore fora do ar: nunca grava ficha nova por cima da antiga
do
	db.u_5 = db.u_1
	local before = db.u_5
	failing = INF
	local p = one.join(5)
	pass(20)
	assert(p.view.status == "sem salvar" and p.view.level == 1)
	win(one, p, 1)
	assert(p.view.runs == 1 and db.u_5 == before, "gravou sem ter carregado")
	for _, e in sent do
		assert(e.id ~= 5 or e.kind ~= "funil", "ficha provisória entrou no funil de novato")
	end
	failing = 0
	pass(45)
	assert(p.view.status == "salvo" and p.view.mission == 2, "não voltou a abrir a ficha")
	-- cai no meio: avisa, e grava quando voltar
	win(one, p, 1, "SS")
	failing = INF
	pass(30)
	assert(p.view.status == "sem salvar")
	failing = 0
	pass(30)
	assert(p.view.status == "salvo" and stored(5).data.ranks["1"] == "SS")
	-- uma falha solta não aparece para ninguém
	failing = 1
	one.leave(p)
	pass(5)
	assert(not stored(5).lock)
end

-- Ficha ilegível: joga sem salvar e o que estava guardado fica intacto
do
	for id, raw in
		{
			[6] = '{"data":{"version":99,"tesouro":1}}',
			[7] = '{"data":{"version":1,"level":"x"}}',
			[8] = '"texto"',
		}
	do
		db[`u_{id}`] = raw
		local p = one.join(id)
		pass(3)
		win(one, p, 1)
		pass(100)
		assert(p.view.status == "sem salvar" and p.view.runs == 1)
		one.leave(p)
		pass(40)
		assert(db[`u_{id}`] == raw, "gravou por cima de ficha que não soube ler")
	end
end

-- Sair no meio do carregamento devolve a trava; fechar o servidor grava todos
do
	local p = one.join(9)
	one.leave(p)
	pass(10)
	assert(stored(9) and not stored(9).lock, "trava esquecida")
	local all = {}
	for id = 20, 39 do
		all[id] = two.join(id)
	end
	pass(1)
	for _, q in all do
		two.send(q, START, 1)
	end
	pass(100)
	for _, q in all do
		two.send(q, END, true, ROOMS, WIN, "B")
	end
	two.close()
	pass(3)
	for id in all do
		assert(stored(id).data.mission == 2 and not stored(id).lock, "fechou sem gravar")
	end
end

-- Ritmo: parado, uma gravação por minuto; e nunca duas em menos de 6 s
do
	local p = one.join(50)
	pass(1)
	local before = writes
	pass(600)
	assert(
		writes - before >= 8 and writes - before <= 11,
		`gravou {writes - before} vezes em 10 min`
	)
	one.leave(p)
	pass(5)
end

-- Studio sem acesso às APIs: tudo funciona, só não grava
do
	studio, noStore = true, true
	local s = newServer()
	local p = s.join(60)
	pass(1)
	assert(p.view.status == "sem salvar")
	win(s, p, 1)
	assert(p.view.runs == 1 and p.view.mission == 2)
	s.send(p, EQUIP, p.view.drops[1].uid)
	assert(next(p.view.bag.equipped))
	s.close()
	pass(1)
	assert(db.u_60 == nil)
	-- lugar publicado, mas com as APIs desligadas: a chamada é que falha
	noStore, failing = false, INF
	s = newServer()
	p = s.join(61)
	pass(20)
	win(s, p, 1)
	assert(p.view.status == "sem salvar" and p.view.runs == 1)
	s.leave(p)
	failing = 0
end
assert(Store.STALE > 120, "a trava vence antes da próxima gravação")
print("tudo certo")
