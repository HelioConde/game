--!nocheck
-- O jogo inteiro, de ponta a ponta: o cliente de verdade (init.client, Game e todas as
-- telas) contra o servidor de verdade (Saves, Rules, Store, Metrics), num Roblox de
-- mentira rigoroso (roblox.luau), jogado por uma pessoa de mentira (pessoa.luau).
--
--   lune run tests/jogo                    tudo, um depois do outro
--   lune run tests/jogo vitoria            um fluxo, nos três aparelhos
--   lune run tests/jogo vitoria toque 7    um fluxo, um aparelho, uma semente
--   lune run tests/jogo lista | xargs -P 6 -L 1 lune run tests/jogo      em paralelo
--
-- Não prova: aparência, som, FPS, nem que o Roblox de verdade se comporta igual.
local R = require("@lune/roblox")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Pessoa = require("@self/pessoa")
local Roblox = require("@self/roblox")

local VIEW = {
	teclado = R.Vector2.new(1280, 720),
	toque = R.Vector2.new(844, 390),
	controle = R.Vector2.new(1920, 1080),
}
local DEVICES = { "teclado", "toque", "controle" }
local ID = 77

local current -- o mundo e a pessoa de agora, para contar o que houve se der erro

-- Entra no jogo. `store` é o banco: o mesmo de antes é "sair e voltar".
local function enter(device, seed, store, change)
	math.randomseed(seed)
	local W = Roblox.new({
		db = store,
		view = VIEW[device],
		touch = device == "toque",
		lifo = seed % 2 == 0,
		userId = ID,
	})
	local P = Pessoa.new(W, device, seed * 977 + 13)
	P.hitch = 0.004
	W.onLoad["src/shared/Dungeon"] = function(Dungeon)
		local real = Dungeon.new
		Dungeon.new = function(...)
			P.dungeon = real(...)
			return P.dungeon
		end
	end
	current = { W = W, P = P }
	if change then
		change(W)
	end
	W.join(ID, (enter_ or 0) * 1000)
	enter_ = (enter_ or 0) + 1
	return P, W
end

local function saved(W)
	local raw = W.db[`Perfis/u_{ID}`]
	return if raw then serde.decode("json", raw).data else nil
end
local function same(a, b, what, P)
	if a ~= b then
		P.fail(`{what}: esperava {b}, veio {a}`)
	end
end

-- Jeitos de jogar: a luta é de verdade, mas a força é escolhida pelo teste.
local function strong(h)
	h.hp, h.power = h.maxHp, 40
	h.mana = math.max(h.mana, 100)
end
local function weak(h, d)
	if h.state ~= "dead" and #d.mobs > 0 then
		h.hp = math.min(h.hp, 1)
	end
	h.power = 0.01
end

-- Passos que vários fluxos usam ------------------------------------------------------
local function toCamp(P)
	P.waitFor("o botão Iniciar da entrada", 10, function()
		return P.W.client("Entry").isOpen() and P.find("Iniciar", true)
	end)
	P.wait(0.4)
	if P.device == "toque" then
		P.press("Iniciar", true)
	else
		P.tap("ok")
	end
	P.see("JOGAR")
	same(P.W.client("Entry").isOpen(), false, "entrada aberta no acampamento", P)
	P.did("chegou ao acampamento")
end
local function toGate(P)
	P.wait(0.3)
	if P.device == "toque" then
		P.press("JOGAR", true)
	else
		P.tap("play")
	end
	P.waitFor("a ficha da masmorra", 2, function()
		return P.W.client("Gate").isOpen()
	end)
	P.see("Seu recorde")
	P.did("abriu a ficha da masmorra")
end
local function startRun(P)
	local before = P.dungeon
	P.wait(0.4)
	if P.device == "toque" then
		P.press("Iniciar", true)
	else
		P.tap("ok")
	end
	P.waitFor("a partida começar", 5, function()
		return P.dungeon ~= before and not P.W.client("Gate").isOpen()
	end)
	P.waitFor("a luta andar", 5, function()
		return P.dungeon.time > 0.3
	end)
	P.did(`começou a dificuldade {P.dungeon.mission}`)
end
local function win(P)
	P.god = strong
	if not P.fightUntilEnd() then
		P.fail("a heroína forte perdeu")
	end
	P.did("venceu")
end
local function lose(P)
	P.god = weak
	if P.fightUntilEnd(120) then
		P.fail("a heroína fraca venceu")
	end
	P.god = nil
	P.did("perdeu")
end
local function chestThenResult(P, equip)
	local Reward, Result = P.W.client("Reward"), P.W.client("Result")
	P.waitFor("o baú abrir", 8, Reward.isOpen)
	P.see("BAÚ DO CHEFE")
	P.see("CONTINUAR", 10)
	P.wait(0.5)
	if equip then
		P.see("EQUIPAR")
		if P.device == "toque" then
			P.press("EQUIPAR", true)
		else
			P.tap("worn")
		end
		P.see("EQUIPADO")
		P.did("equipou no baú")
	end
	if P.device == "toque" then
		P.press("CONTINUAR", true)
	else
		P.tap("ok")
	end
	P.waitFor("o resultado", 5, Result.isOpen)
	P.see("Missão completa")
	P.did("viu o resultado")
	P.wait(1.5) -- ninguém aperta antes de ler; a tela ignora o primeiro instante
end
local function resultToCamp(P)
	P.wait(0.6)
	P.press("Acampamento", true)
	P.see("JOGAR")
	same(P.W.client("Result").isOpen(), false, "resultado aberto no acampamento", P)
	P.did("voltou ao acampamento")
end
-- Botão da barra do acampamento: tecla, ou o nome dele no toque.
local function bar(P, key, name)
	if P.device == "toque" then
		P.press(name, true)
	else
		P.wait(0.2)
		P.tap(key)
	end
end
local function closeTop(P, name)
	local screen = P.W.client(name)
	P.wait(0.4)
	if P.device == "toque" then
		-- o X não tem texto: é o quadro ativo mais perto do canto de cima, à direita
		local view, best, far = VIEW.toque, nil, 1e9
		for _, f in P.W.activeFrames(name) do
			local x, y = f.x + f.w / 2, f.y + f.h / 2
			local dist = (view.X - x) + y
			if f.w < 90 and f.h < 90 and dist < far then
				best, far = f, dist
			end
		end
		if not best then
			P.fail(`{name} não tem X para fechar`)
		end
		P.clickAt(best.x + best.w / 2, best.y + best.h / 2, `o X de {name}`, best.px)
	else
		P.tap("back")
	end
	P.waitFor(`{name} fechar`, 3, function()
		return not screen.isOpen()
	end)
end

-- Fluxos ------------------------------------------------------------------------------
local flows = {}

-- O próprio Roblox de mentira: aceita o que é certo e recusa o que é errado.
function flows.mentira(device, seed)
	local P, W = enter(device, seed, {})
	local GOOD = {
		"local p = Instance.new('Part') assert(p.Size == Vector3.new(4, 1, 2) and p.CFrame == CFrame.new()) assert(not p.Anchored and p.CanCollide)",
		"local p = Instance.new('Part') p.Material = Enum.Material.Neon p.Color = Color3.new() p:Destroy() p:Destroy()",
		"local f = Instance.new('Frame') f.Size = UDim2.fromScale(1, 1) local l = Instance.new('TextLabel') l.Parent = f assert(f:GetChildren()[1] == l and l:IsA('GuiObject'))",
		"assert(typeof(Instance.new('Folder')) == 'Instance' and typeof(Vector3.zero) == 'Vector3')",
		"local t = { [Enum.KeyCode.Z] = 1 } assert(t[Enum.KeyCode.Z] == 1)",
	}
	local BAD = {
		{ "Instance.new('Prat')", "não existe" },
		{ "Instance.new('BasePart')", "não é permitido" },
		{ "Instance.new('Part').Colour = 1", "não existe" },
		{ "local x = Instance.new('Part').Foo", "não tem" },
		{ "Instance.new('Part').Transparency = '1'", "quer Float32" },
		{ "Instance.new('Part').Size = Vector2.new(1, 1)", "quer Vector3" },
		{ "Instance.new('Part').Material = Enum.Material.Madeira", "não existe" },
		{ "Instance.new('Part').Material = Enum.KeyCode.Z", "Enum.KeyCode" },
		{ "Instance.new('Part').CFrame = CFrame.new(0 / 0, 0, 0)", "NaN" },
		{ "Instance.new('TextLabel').Text = nil", "veio nil" },
		{ "Instance.new('Frame').AbsoluteSize = Vector2.new()", "só de leitura" },
		{ "local p = Instance.new('Part') p:Destroy() p.Transparency = 1", "destruído" },
		{
			"local p, f = Instance.new('Part'), Instance.new('Folder') f:Destroy() p.Parent = f",
			"destruído",
		},
		{
			"local p = Instance.new('Part') p:Destroy() game:GetService('Workspace'):BulkMoveTo({ p }, { CFrame.new() })",
			"destruído",
		},
		{
			"local p, f = Instance.new('Part'), Instance.new('Folder') p.Parent = f f:Destroy() p.Transparency = 1",
			"destruído",
		},
		{ "game:GetService('Servico')", "não existe" },
		{ "Instance.new('Part'):Girar()", "não tem" },
		{ "naoExiste()", "não existe" },
		{
			"game:GetService('TweenService'):Create(Instance.new('Part'), TweenInfo.new(1), { Sise = 1 })",
			"não existe",
		},
		{ "require('./NaoExiste')", "não existe" },
	}
	for _, code in GOOD do
		local problem = W.try(code)
		if problem then
			P.fail(`recusou o que é certo: {code}\n  {problem}`)
		end
	end
	for _, one in BAD do
		local problem = W.try(one[1])
		if not problem then
			P.fail(`aceitou o que o Roblox recusa: {one[1]}`)
		elseif not string.find(problem, one[2], 1, true) then
			P.fail(`recusou {one[1]} pelo motivo errado: {problem}`)
		end
	end
end

-- Primeira vez: entrada, acampamento, dicas, vitória, baú, missão, próxima dificuldade.
function flows.vitoria(device, seed)
	local store = {}
	local P, W = enter(device, seed, store)
	toCamp(P)
	toGate(P)
	startRun(P)
	-- sem fazer nada, a primeira dica aparece
	P.waitFor("a primeira dica", 6, function()
		return P.find("anda")
			or P.find("Anda")
			or P.find("Arraste")
			or P.find("atira")
			or P.find("andar")
	end)
	P.did("viu a primeira dica")
	win(P)
	chestThenResult(P, true)
	local Result = W.client("Result")
	same(P.find("Nenhuma peça desta vez"), nil, "o baú deu peça e o resultado diz que não", P)
	P.press("Receber", true)
	P.see("Recebido", 5)
	P.did("recebeu uma missão")
	P.wait(2)
	local data = P.waitFor("a gravação", 20, function()
		local now = saved(W)
		return if now
				and now.mission == 2
				and next(now.bag.equipped)
				and next(now.missions.claimed)
			then now
			else nil
	end)
	same(data.titles.wins, 1, "vitórias salvas", P)
	P.press("2", false)
	P.waitFor("a dificuldade 2 começar", 5, function()
		return P.dungeon.mission == 2 and not Result.isOpen() and P.dungeon.time > 0.3
	end)
	P.did("começou a dificuldade 2 direto do resultado")
	-- o aparelho e o servidor concordam: nível, e a roupa do baú valendo na luta
	P.god = nil
	local now = saved(W)
	local plus = W.shared("Loot").stats(now.bag)
	same(
		P.dungeon.hero.maxHp,
		W.shared("Progress").maxHp(now) + plus.hp,
		`vida com a roupa nova (nível {now.level})`,
		P
	)
	P.wait(1)
	local funnel = 0
	for _, e in W.sent do
		funnel += if e.kind == "funil" then 1 else 0
	end
	same(funnel, 6, "passos da primeira vez medidos", P)
end

-- Perder e tentar de novo: nada some, o XP conta, a mesma dificuldade recomeça.
function flows.derrota(device, seed)
	local P, W = enter(device, seed, {})
	toCamp(P)
	toGate(P)
	startRun(P)
	P.god = strong
	P.waitFor("limpar a primeira sala", 60, function()
		if P.dungeon.kills < 3 then
			P.fight()
		end
		return P.dungeon.kills >= 3
	end)
	lose(P)
	P.waitFor("o resultado", 10, W.client("Result").isOpen)
	P.see("Quase!")
	P.wait(0.8)
	if device == "toque" then
		P.press("De novo", false)
	else
		P.tap("ok")
	end
	local first = P.dungeon
	P.waitFor("a segunda tentativa", 5, function()
		return P.dungeon.time > 0.3 and not P.dungeon.lost
	end)
	same(P.dungeon.mission, 1, "dificuldade depois de perder", P)
	same(P.dungeon.hero.lives, 3, "vidas na nova tentativa", P)
	P.did("tentou de novo")
	P.god = strong
	P.waitFor("a gravação da derrota", 25, function()
		local now = saved(W)
		if now and (now.xp > 0 or now.level > 1) then
			return true
		end
		P.fight()
		return false
	end)
	P.release()
	return first
end

-- Sair no meio pelo menu; e o menu na luta para o tempo.
function flows.menu(device, seed)
	local P, W = enter(device, seed, {})
	toCamp(P)
	toGate(P)
	startRun(P)
	P.god = strong
	P.waitFor("matar alguém", 60, function()
		if P.dungeon.kills < 2 then
			P.fight()
		end
		return P.dungeon.kills >= 2
	end)
	P.release()
	local Menu = W.client("Menu")
	local function open()
		if device == "toque" then
			-- o botão de menu não tem texto: quadro ativo mais alto do HUD
			local best
			for _, f in W.activeFrames("Hud") do
				if f.y < VIEW.toque.Y * 0.4 and f.w < 90 and (not best or f.y < best.y) then
					best = f
				end
			end
			if not best then
				P.fail("a luta não tem botão de menu no toque")
			end
			P.clickAt(best.x + best.w / 2, best.y + best.h / 2, "o botão de menu", best.px)
		else
			P.tap("menu")
		end
		P.waitFor("o menu abrir", 2, Menu.isOpen)
	end
	open()
	local time, x = P.dungeon.time, P.dungeon.hero.x
	P.wait(1.5)
	same(P.dungeon.time, time, "o tempo andou com o menu aberto", P)
	P.did("o menu parou a luta")
	-- mexer na configuração e continuar
	P.press("Configuração", true)
	P.see("Distância da câmera")
	if device ~= "toque" then
		for _ = 1, 3 do
			P.tap("down")
			P.wait(0.1)
		end
		P.tap("left")
	end
	P.wait(0.3)
	P.press("Continuar", true)
	P.waitFor("a luta voltar", 2, function()
		return not Menu.isOpen() and P.dungeon.time > time
	end)
	same(math.abs(P.dungeon.hero.x - x) < 6, true, "a heroína ficou no lugar", P)
	-- agora sair de verdade; primeiro desiste de sair
	open()
	P.wait(0.3)
	P.press("Voltar ao acampamento", true)
	P.see("A partida atual termina aqui.")
	P.press("Não", true)
	P.gone("A partida atual termina aqui.")
	P.press("Voltar ao acampamento", true)
	P.wait(0.2)
	P.press("Sim", true)
	P.see("JOGAR")
	same(Menu.isOpen(), false, "menu aberto no acampamento", P)
	P.did("voltou ao acampamento pelo menu")
	P.wait(8) -- nada pode aparecer sozinho depois
	for _, name in { "Result", "Reward", "Gate" } do
		same(W.client(name).isOpen(), false, `{name} abriu sozinho no acampamento`, P)
	end
	same(P.dungeon.mission, 1, "dificuldade", P)
	-- e o jogo continua normal
	toGate(P)
	startRun(P)
	win(P)
	chestThenResult(P, false)
	resultToCamp(P)
end

-- Abrir e fechar todas as telas a partir do acampamento, várias vezes, sem vazar nada.
function flows.telas(device, seed)
	local store = {}
	local P, W = enter(device, seed, store)
	toCamp(P)
	toGate(P)
	startRun(P)
	win(P)
	chestThenResult(P, false)
	-- inventário a partir do resultado, e de volta para ele
	local Wardrobe, Result = W.client("Wardrobe"), W.client("Result")
	P.wait(0.6)
	P.press("Equipamento", true)
	P.waitFor("o inventário", 2, Wardrobe.isOpen)
	P.did("abriu o inventário pelo resultado")
	P.see("Equipar melhor")
	P.press("Equipar melhor", true)
	P.see("Tudo no melhor", 2)
	P.press("Visual", true)
	P.wait(0.3)
	P.press("Equipamento", true)
	P.wait(0.3)
	closeTop(P, "Wardrobe")
	P.waitFor("voltar ao resultado", 2, Result.isOpen)
	P.did("equipou e voltou ao resultado")
	resultToCamp(P)
	P.waitFor("a roupa salva", 25, function()
		local now = saved(W)
		return now and next(now.bag.equipped)
	end)

	local base, parts
	for round = 1, 4 do
		-- anda de ponta a ponta
		P.walk(1)
		P.wait(1)
		P.walk(-1)
		P.wait(1)
		P.walk(0)
		-- inventário e personagem
		for _, one in { { "bag", "Inventário" }, { "person", "Personagem" } } do
			bar(P, one[1], one[2])
			P.waitFor(one[2], 2, Wardrobe.isOpen)
			P.wait(0.3)
			closeTop(P, "Wardrobe")
			P.see("JOGAR")
		end
		-- habilidades (ainda não há) e a lista de missões, que abre e fecha
		if device ~= "controle" then
			bar(P, "skills", "Habilidades")
			P.wait(0.2)
			local open = P.find("Floresta Sussurrante") ~= nil
			for _ = 1, 2 do
				bar(P, "list", "Missões")
				P.wait(0.2)
				open = not open
				same(P.find("Floresta Sussurrante") ~= nil, open, "lista de missões", P)
			end
		end
		-- menu
		local Menu = W.client("Menu")
		bar(P, "menu", "Menu")
		P.waitFor("o menu", 2, Menu.isOpen)
		P.wait(0.4)
		if P.find("Voltar ao acampamento") then
			P.fail("o menu do acampamento oferece voltar ao acampamento")
		end
		P.press("Continuar", true)
		P.waitFor("o menu fechar", 2, function()
			return not Menu.isOpen()
		end)
		-- ficha: abre, vai ao inventário, volta para ela, fecha
		toGate(P)
		P.wait(0.4)
		P.press("Equipamento", true)
		P.waitFor("o inventário pela ficha", 2, Wardrobe.isOpen)
		closeTop(P, "Wardrobe")
		P.waitFor("voltar para a ficha", 2, W.client("Gate").isOpen)
		closeTop(P, "Gate")
		P.see("JOGAR")
		P.wait(4)
		-- da segunda volta em diante, nada novo pode sobrar
		if round == 2 then
			base, parts = W.instances, W.count("BasePart")
		elseif round > 2 then
			if W.instances > base + 40 then
				P.fail(`sobram objetos a cada volta: {base} antes, {W.instances} agora`)
			end
			if W.count("BasePart") > parts + 10 then
				P.fail(`sobram peças no cenário: {parts} antes, {W.count("BasePart")} agora`)
			end
		end
	end
	P.did("abriu e fechou tudo 4 vezes, sem sobrar nada")
end

-- Sair e voltar: tudo o que foi ganho continua lá. Depois, joga uma dificuldade antiga.
function flows.volta(device, seed)
	local store = {}
	local P, W = enter(device, seed, store)
	toCamp(P)
	toGate(P)
	startRun(P)
	win(P)
	chestThenResult(P, true)
	P.wait(1)
	W.leave()
	local before = saved(W)
	same(before.mission, 2, "dificuldade salva ao sair", P)
	same(serde.decode("json", W.db[`Perfis/u_{ID}`]).lock, nil, "trava depois de sair", P)

	P, W = enter(device, seed + 1, store)
	toCamp(P)
	P.see(`Pé na Mata`) -- o título da primeira vitória
	P.see(tostring(before.level))
	P.did("voltou outro dia")
	toGate(P)
	same(P.find("Sua nota"), nil, "resultado velho", P)
	-- escolhe a dificuldade 1 de novo
	P.wait(0.5)
	if device == "toque" then
		P.press("1", true)
	else
		P.tap("left")
	end
	startRun(P)
	same(P.dungeon.mission, 1, "dificuldade escolhida", P)
	local worn = 0
	for _ in before.bag.equipped do
		worn += 1
	end
	same(worn >= 1, true, "peça salva", P)
	win(P)
	chestThenResult(P, false)
	P.wait(1)
	W.leave()
	local after = saved(W)
	same(after.mission, 2, "repetir a 1 não muda a mais alta", P)
	same(after.titles.wins, 2, "vitórias somadas", P)
	same(after.level >= before.level, true, "nível não cai", P)
	for slot, uid in before.bag.equipped do
		same(after.bag.equipped[slot], uid, `peça equipada ({slot})`, P)
	end
	P.did("a dificuldade antiga somou sem estragar nada")
end

-- O servidor nunca responde: dá para jogar assim mesmo, com aviso, e nada trava.
function flows.mudo(device, seed)
	local P, W = enter(device, seed, {}, function(W)
		W.silent = true
	end)
	P.see("Carregando")
	P.wait(5)
	same(P.find("Iniciar", true), nil, "deixou entrar antes de tentar carregar", P)
	P.waitFor("desistir de esperar", 45, function()
		return P.find("Jogando sem salvar")
	end)
	P.did("avisou que está jogando sem salvar")
	toCamp(P)
	toGate(P)
	startRun(P)
	P.god = strong
	P.waitFor("matar alguém", 60, function()
		if P.dungeon.kills < 2 then
			P.fight()
		end
		return P.dungeon.kills >= 2
	end)
	lose(P)
	P.waitFor("o resultado sem servidor", 10, W.client("Result").isOpen)
	P.see("Sem resposta do servidor")
	P.did("mostrou o resultado sem o servidor")
	resultToCamp(P)
	-- o servidor volta: a ficha chega e o jogo passa a usá-la
	toGate(P)
	startRun(P)
	W.silent = false
	win(P)
	P.wait(8)
	P.did("o servidor voltou no meio da partida")
end

-- O servidor some no meio: vitória sem resposta, e trocar de roupa sem resposta.
function flows.queda(device, seed)
	local P, W = enter(device, seed, {})
	toCamp(P)
	toGate(P)
	startRun(P)
	win(P)
	chestThenResult(P, false)
	resultToCamp(P)
	W.silent = true
	toGate(P)
	startRun(P)
	win(P)
	P.waitFor("o resultado sem resposta", 12, W.client("Result").isOpen)
	P.see("Sem resposta do servidor")
	P.did("venceu sem resposta")
	W.silent = false
	resultToCamp(P)
	-- volta ao normal: uma partida nova conta
	local runs = saved(W).titles.wins
	toGate(P)
	startRun(P)
	win(P)
	chestThenResult(P, false)
	P.waitFor("a gravação depois da queda", 25, function()
		return saved(W).titles.wins > runs
	end)
	P.did("voltou a salvar")
end

-- Rede lenta e DataStore fora do ar na chegada: joga com a ficha provisória, e a de
-- verdade entra no lugar quando abre, sem perder o que estava guardado.
function flows.lento(device, seed)
	local store = {}
	local P, W = enter(device, seed, store)
	toCamp(P)
	toGate(P)
	startRun(P)
	win(P)
	chestThenResult(P, true)
	P.wait(1)
	W.leave()
	local before = saved(W)

	P, W = enter(device, seed + 1, store, function(W)
		W.latency = 1.2
		W.dbDown = true
	end)
	toCamp(P)
	toGate(P)
	startRun(P)
	same(P.dungeon.mission, 1, "a ficha provisória começa na dificuldade 1", P)
	win(P)
	P.waitFor("o fim da partida com a rede lenta", 15, function()
		return W.client("Reward").isOpen() or W.client("Result").isOpen()
	end)
	if W.client("Reward").isOpen() then
		chestThenResult(P, false)
	end
	P.see("não está sendo salvo")
	P.did("avisou que não está salvando")
	W.dbDown = false
	resultToCamp(P)
	P.waitFor("a ficha de verdade voltar", 60, function()
		return P.find("Pé na Mata")
			and W.modules.client["src/client/Controllers/SaveClient"].status() == "salvo"
	end)
	P.wait(2)
	toGate(P)
	startRun(P)
	same(P.dungeon.mission, 2, "dificuldade da ficha de verdade", P)
	P.wait(1)
	W.leave()
	local after = saved(W)
	same(after.level, before.level, "nível guardado", P)
	same(#after.bag.items, #before.bag.items, "mochila guardada", P)
	P.did("nada do que estava guardado se perdeu")
end

-- Mãos bobas: engasgos, janela sem foco, botões ao acaso em todas as telas.
function flows.baguncca(device, seed)
	local P, W = enter(device, seed, {})
	P.hitch = 0.03
	toCamp(P)
	local names = {
		"attack",
		"jump",
		"dash",
		"ok",
		"back",
		"menu",
		"bag",
		"play",
		"left",
		"right",
		"up",
		"down",
		"worn",
	}
	local runs, last = 0, nil
	P.god = strong
	local stop = W.now + 80
	while W.now < stop do
		local luck = P.chance()
		if P.dungeon ~= last then
			last = P.dungeon
			runs += 1
		end
		if luck < 0.004 then
			W.focusLost()
		elseif luck < 0.3 then
			local view = W.prop(W.camera, "ViewportSize")
			local input = W.pointDown(view.X * P.chance(), view.Y * P.chance())
			P.wait(0.03 + P.chance() * 0.1)
			W.pointUp(input)
		elseif device ~= "toque" and luck < 0.6 then
			P.tap(names[1 + math.floor(P.chance() * #names * 0.999)])
		elseif luck < 0.65 and device ~= "toque" then
			W.wheel(if P.chance() < 0.5 then 1 else -1)
			P.step()
		else
			P.wait(P.chance() * 0.2)
		end
	end
	P.release()
	P.did(`aguentou {math.floor(W.now)} s de botões ao acaso, {runs} partidas começadas`)
end
flows.bagunca = flows.baguncca
flows.baguncca = nil

-- Rodar ---------------------------------------------------------------------------------
local ORDER = {
	"mentira",
	"vitoria",
	"derrota",
	"menu",
	"telas",
	"volta",
	"mudo",
	"queda",
	"lento",
	"bagunca",
}
local flow, device, seed = process.args[1], process.args[2], tonumber(process.args[3] or "") or 1

if flow == "lista" then
	for _, f in ORDER do
		for _, d in DEVICES do
			print(f, d)
		end
	end
	return
end
if flow and not flows[flow] then
	print(`fluxo "{flow}" não existe. Existem: {table.concat(ORDER, ", ")}`)
	process.exit(1)
end
if device and not VIEW[device] then
	print(`aparelho "{device}" não existe. Existem: {table.concat(DEVICES, ", ")}`)
	process.exit(1)
end

local bad = 0
for _, f in if flow then { flow } else ORDER do
	for _, d in if device then { device } else DEVICES do
		local start = os.clock()
		current = nil
		local ok, problem = xpcall(function()
			flows[f](d, seed)
		end, function(e)
			return if type(e) == "string" then e else `{e}\n{debug.traceback()}`
		end)
		local time = string.format("%.0f s", os.clock() - start)
		if ok then
			print(`ok     {f} · {d}  ({time}; {math.floor(current.W.now)} s de jogo)`)
			if flow and #current.W.warnings > 0 then
				print("       avisos: " .. table.concat(current.W.warnings, " / "))
			end
		else
			bad += 1
			print(`FALHOU {f} · {d}  ({time})\n  {string.gsub(problem, "\n", "\n  ")}`)
			if current then
				print("  até aqui:")
				for _, line in current.P.steps do
					print("    " .. line)
				end
				for _, line in current.W.warnings do
					print("    aviso: " .. line)
				end
			end
			print(`  repetir: lune run tests/jogo {f} {d} {seed}`)
		end
	end
end
if bad > 0 then
	process.exit(1)
end
