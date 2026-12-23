--!nocheck
-- Confere a árvore de habilidades (Tree.luau): lune run tests/arvore
local Tree = require("../src/shared/Tree")

local NAN = 0 / 0
local JUNK = { NAN, math.huge, -1, 0, 0.5, 5, "x", "3", true, {}, { { 1 } }, function() end }
local FORK = {
	refrao = true,
	diapasao = true,
	tambor = true,
	solo = true,
	orquestra = true,
	arco = true,
}

local function count(t)
	local n = 0
	for _ in t do
		n += 1
	end
	return n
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

-- Liga ou desliga tudo o que a luta sabe fazer.
local function ready(on)
	Tree.PATHS_READY = on
	for id, now in Tree.READY do
		now.base = if not on then 0 elseif FORK[id] then 1 else 4
		now.agudo = if on and FORK[id] then 4 else 0
		now.grave = now.agudo
	end
end

local function empty()
	return { path = nil, ups = {}, forms = {} }
end

local ITEM = {}
for _, item in Tree.ITEMS do
	ITEM[item.id] = item
end

-- Uma composição dentro da lei: pontos, ordem, formas e caminho.
local function legal(level, state)
	assert(state.using == 1 or state.using == 2 or state.using == 3)
	assert(type(state.gift) == "boolean" and #state.sheets == 3 and count(state) == 3)
	for _, sheet in state.sheets do
		assert(sheet.path == nil or sheet.path == "solista" or sheet.path == "regente")
		assert(sheet.path == nil or level >= Tree.PATH_LEVEL)
		assert(Tree.left(level, sheet) >= 0, "pontos demais")
		for id, ups in sheet.ups do
			local item = ITEM[id]
			assert(item and (item.path == "todos" or item.path == sheet.path), "item fechado")
			assert(ups % 1 == 0 and ups >= 1 and ups <= 4)
		end
		for id, form in sheet.forms do
			assert(ITEM[id].forms and sheet.ups[id] >= 2 and (form == "agudo" or form == "grave"))
		end
	end
end

-- O que já está ligado de verdade ------------------------------------------------
do
	for id, now in Tree.READY do
		assert(ITEM[id], `READY tem item desconhecido: {id}`)
		for _, n in now do
			assert(n % 1 == 0 and n >= 0 and n <= 4)
		end
		if FORK[id] then
			assert(now.base <= 1 and now.agudo ~= 1 and now.grave ~= 1, `READY errado em {id}`)
		else
			assert(now.agudo == 0 and now.grave == 0, `{id} não se transforma`)
		end
	end
	legal(1, Tree.new())
	legal(20, Tree.validate(20, Tree.new()))
end

-- Nada pronto: só as 3 habilidades iniciais, nenhum ponto gasto ------------------
ready(false)
do
	local state = Tree.new()
	local sheet = Tree.current(state)
	assert(Tree.spent(sheet) == 0 and not state.gift)
	local rows = Tree.rows(20, sheet)
	assert(#rows == 3)
	for i, id in { "refrao", "vaivolta", "coro" } do
		assert(rows[i].item.id == id and rows[i].item.bar == i and not rows[i].can)
	end
	local ok, why = Tree.spend(20, sheet, "refrao")
	assert(not ok and why == "Em breve")
	assert(not Tree.setPath(20, sheet, "solista") and sheet.path == nil)
	-- quando o Refrão ficar pronto, quem já jogava também ganha o presente, uma vez
	Tree.READY.refrao.base = 1
	state = Tree.validate(9, state)
	assert(state.gift and state.sheets[1].ups.refrao == 1 and Tree.spent(state.sheets[2]) == 0)
	Tree.reset(state.sheets[1])
	state = Tree.validate(9, state)
	assert(Tree.spent(state.sheets[1]) == 0, "deu o presente de novo")
	-- com uma forma só, a escolha ainda não abre
	sheet = state.sheets[1]
	assert(Tree.spend(9, sheet, "refrao"))
	Tree.READY.refrao.agudo = 4
	ok, why = Tree.spend(9, sheet, "refrao", "agudo")
	assert(not ok and why == "Em breve")
	Tree.READY.refrao.grave = 2
	assert(Tree.spend(9, sheet, "refrao", "agudo") and Tree.spend(9, sheet, "refrao"))
	-- a outra forma só vai até o up 2: o ponto que sobra volta
	assert(Tree.choose(sheet, "refrao", "grave") and sheet.ups.refrao == 2)
	assert(select(2, Tree.can(9, sheet, "refrao")) == "Em breve")
	-- o que deixou de estar pronto devolve os pontos
	ready(false)
	assert(Tree.spent(Tree.validate(9, state).sheets[1]) == 0)
end
ready(true)

-- Dados e textos -----------------------------------------------------------------
do
	assert(#Tree.ITEMS == 10 and #Tree.STARTERS == 2 and #Tree.PATHS == 2)
	local ids, names, ups = {}, {}, 0
	local function text(s)
		assert(type(s) == "string" and #s > 0 and utf8.len(s) <= 64, `texto longo: {s}`)
	end
	local function name(s)
		assert(not names[s] and utf8.len(s) <= 18, `nome longo ou repetido: {s}`)
		names[s] = true
	end
	for _, list in { Tree.ITEMS, Tree.STARTERS } do
		for _, item in list do
			assert(not ids[item.id])
			ids[item.id] = true
			name(item.name)
			text(item.text)
			assert((item.kind == "habilidade") == (item.bar > 0))
			for _, up in item.ups do
				text(up)
			end
			if item.forms then
				assert(#item.ups == 1 and FORK[item.id])
				for _, form in item.forms do
					name(form.name)
					assert(#form.ups == 3)
					for _, up in form.ups do
						text(up)
					end
				end
			end
		end
	end
	for _, item in Tree.ITEMS do
		assert(item.forms or #item.ups == 4)
		assert(Tree.READY[item.id], `falta {item.id} em READY`)
		ups += if item.path == "regente" then 0 else 4
	end
	assert(ups == 32, "a pessoa tem que ver 8 itens de 4 ups")
	for _, path in Tree.PATHS do
		assert(utf8.len(path.warn) <= 90 and utf8.len(path.rule) <= 70)
	end
end

-- Pontos por nível ---------------------------------------------------------------
do
	local want = { 1, 2, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12 }
	for level, points in want do
		assert(Tree.points(level) == points, `nível {level}`)
	end
	assert(Tree.points(1e9) == Tree.LIMIT and Tree.points(NAN) == 1 and Tree.points(-3) == 1)
	assert(Tree.nextPoint(1) == 2 and Tree.nextPoint(4) == 6 and Tree.nextPoint(19) == 20)
	assert(Tree.nextPoint(20) == nil and Tree.nextPoint(500) == nil)
end

-- A primeira partida: presente, escolha na porta e caminho -----------------------
do
	local state = Tree.new()
	local sheet = Tree.current(state)
	assert(sheet.ups.refrao == 1 and state.gift and Tree.left(1, sheet) == 0)
	local ok, why = Tree.spend(1, sheet, "refrao", "agudo")
	assert(not ok and why == "Próximo ponto no nível 2")
	local row = Tree.rows(2, sheet)[1]
	assert(row.can and row.asks and row.ups == 1)
	for _, form in { false, "x", 3 } do
		ok, why = Tree.spend(2, sheet, "refrao", form or nil)
		assert(not ok and why == "Escolha agudo ou grave" and sheet.ups.refrao == 1)
	end
	assert(Tree.spend(2, sheet, "refrao", "grave") and sheet.forms.refrao == "grave")
	assert(not Tree.setPath(3, sheet, "solista"))
	ok, why = Tree.can(4, sheet, "solo")
	assert(not ok and why == "Escolha um caminho")
	assert(Tree.setPath(4, sheet, "solista"))
	ok, why = Tree.can(4, sheet, "tambor")
	assert(not ok and why == "É do outro caminho")
	assert(Tree.spend(4, sheet, "diapasao") and Tree.spend(4, sheet, "diapasao", "agudo"))
	assert(not Tree.spend(4, sheet, "arco") and Tree.left(4, sheet) == 0)
	assert(not Tree.spend(20, sheet, "vaivolta") and not Tree.spend(20, sheet, "nada"))
	legal(4, state)
	assert(same(Tree.validate(4, state), state), "validate mudou uma árvore boa")
	local rows = Tree.rows(4, sheet)
	assert(#rows == 8 and rows[2].item.id == "diapasao" and rows[3].item.id == "solo")
end

-- Desfazer e refazer -------------------------------------------------------------
do
	local sheet = empty()
	for _ = 1, 4 do
		assert(Tree.spend(20, sheet, "arco", "agudo"))
	end
	assert(select(2, Tree.can(20, sheet, "arco")) == "No máximo")
	assert(Tree.choose(sheet, "arco", "grave") and sheet.ups.arco == 4, "mudar de forma é grátis")
	for ups = 3, 0, -1 do
		assert(Tree.undo(sheet, "arco") and (sheet.ups.arco or 0) == ups)
		assert((sheet.forms.arco ~= nil) == (ups >= 2))
	end
	assert(not Tree.undo(sheet, "arco") and not Tree.undo(sheet, "nada") and next(sheet.ups) == nil)
	assert(not Tree.choose(sheet, "arco", "agudo") and not Tree.choose(sheet, "bis", "agudo"))
	Tree.setPath(20, sheet, "regente")
	Tree.spend(20, sheet, "bis")
	Tree.reset(sheet)
	assert(Tree.spent(sheet) == 0 and sheet.path == "regente")
end

-- Trocar de caminho: os pontos passam, a forma se escolhe de novo -----------------
do
	local sheet = empty()
	Tree.setPath(20, sheet, "solista")
	for _ = 1, 4 do
		Tree.spend(20, sheet, "diapasao", "grave")
	end
	Tree.spend(20, sheet, "solo")
	Tree.spend(20, sheet, "bis")
	Tree.spend(20, sheet, "bis")
	assert(Tree.setPath(20, sheet, "regente") and Tree.spent(sheet) == 7)
	assert(sheet.ups.tambor == 4 and sheet.ups.orquestra == 1 and sheet.ups.bis == 2)
	assert(not sheet.ups.diapasao and not sheet.forms.diapasao and not sheet.forms.tambor)
	assert(same(Tree.pending(sheet), { "tambor" }))
	assert(Tree.rows(20, sheet)[2].asks)
	assert(select(2, Tree.can(20, sheet, "tambor")) == "Escolha agudo ou grave")
	-- enquanto não escolhe: os pontos ficam guardados e a luta usa o up 1
	local saved = Tree.validate(20, { using = 1, sheets = { sheet }, gift = true })
	assert(same(saved.sheets[1], sheet) and Tree.kit(sheet).ups.tambor == 1)
	assert(Tree.choose(sheet, "tambor", "agudo") and #Tree.pending(sheet) == 0)
	assert(Tree.kit(sheet).ups.tambor == 4 and Tree.kit(sheet).forms.tambor == "agudo")
	local before = Tree.spent(sheet)
	assert(Tree.setPath(20, sheet, "regente") and sheet.forms.tambor, "o mesmo caminho não mexe")
	assert(Tree.spent(sheet) == before)
	assert(not Tree.setPath(20, sheet, "outro") and not Tree.setPath(NAN, sheet, "solista"))
end

-- As 3 composições são separadas --------------------------------------------------
do
	local state = Tree.new()
	assert(Tree.use(state, 2) and not Tree.use(state, 4) and not Tree.use(state, "x"))
	Tree.setPath(20, Tree.current(state), "solista")
	Tree.spend(20, Tree.current(state), "bis")
	assert(
		not state.sheets[1].path and not state.sheets[1].ups.bis and state.sheets[2].ups.bis == 1
	)
	assert(Tree.validate(20, state).using == 2)
end

-- As 6 composições da proposta cabem em 12 pontos ---------------------------------
do
	local builds = {
		{ "solista", refrao = "grave4", diapasao = "grave4", ouvido = "4" },
		{ "solista", solo = "agudo4", compasso = "4", refrao = "agudo2", arco = "agudo2" },
		{ "solista", solo = "grave4", arco = "grave4", diapasao = "grave2", refrao = "grave2" },
		{ "regente", tambor = "agudo4", arco = "agudo4", refrao = "agudo4" },
		{ "regente", orquestra = "grave4", arco = "grave4", bis = "4" },
		{ "regente", passo = "4", tambor = "grave4", ouvido = "2", refrao = "grave2" },
	}
	for _, build in builds do
		local sheet = empty()
		assert(Tree.setPath(20, sheet, build[1]))
		for id, what in build do
			if id ~= 1 then
				local form, ups = string.match(what, "^(%a*)(%d)$")
				for _ = 1, tonumber(ups) do
					assert(Tree.spend(20, sheet, id, form))
				end
			end
		end
		assert(Tree.left(20, sheet) == 0 and not Tree.spend(20, sheet, "compasso"))
		legal(20, { using = 1, gift = true, sheets = { sheet, empty(), empty() } })
	end
end

-- O que a luta lê -----------------------------------------------------------------
do
	local kit = Tree.kit(nil)
	assert(kit.path == "" and same(kit.bars, { "refrao", "vaivolta", "coro" }))
	assert(count(kit.ups) == 10 and count(kit.forms) == 10)
	for id in ITEM do
		assert(kit.ups[id] == 0 and kit.forms[id] == "")
	end
	local sheet = empty()
	Tree.setPath(20, sheet, "regente")
	Tree.spend(20, sheet, "arco")
	Tree.spend(20, sheet, "arco", "grave")
	local before =
		{ path = sheet.path, ups = table.clone(sheet.ups), forms = table.clone(sheet.forms) }
	kit = Tree.kit(sheet)
	assert(same(kit.bars, { "refrao", "tambor", "orquestra" }) and kit.path == "regente")
	assert(kit.ups.arco == 2 and kit.forms.arco == "grave")
	kit.ups.arco = 9
	assert(sheet.ups.arco == 2, "o kit é uma cópia")

	-- Experimentar: não gasta, não muda a composição e não olha o nível
	kit = Tree.trial(sheet, { path = "solista" })
	assert(kit.path == "solista" and kit.bars[2] == "diapasao" and kit.ups.arco == 2)
	kit = Tree.trial(sheet, { id = "refrao", form = "agudo" })
	assert(kit.ups.refrao == 2 and kit.forms.refrao == "agudo" and kit.path == "regente")
	kit = Tree.trial(sheet, { id = "solo", ups = 4, form = "grave" })
	assert(kit.path == "solista" and kit.ups.solo == 4 and kit.forms.solo == "grave")
	kit = Tree.trial(sheet, { id = "bis", ups = 3 })
	assert(kit.ups.bis == 3)
	kit = Tree.trial(sheet, { id = "nada", path = "x", form = "x" })
	assert(same(kit, Tree.kit(sheet)))
	assert(same(sheet, before), "experimentar mudou a composição")
end

-- Entradas estragadas ou mal-intencionadas ----------------------------------------
do
	for _, junk in JUNK do
		legal(9, Tree.validate(9, junk))
		legal(9, Tree.validate(9, { using = junk, sheets = junk, gift = junk }))
		legal(9, Tree.validate(9, { sheets = { junk, junk, junk, junk } }))
		local one = { path = junk, ups = junk, forms = junk }
		legal(9, Tree.validate(9, { sheets = { one } }))
		one = { path = "solista", ups = {}, forms = {} }
		for id in ITEM do
			one.ups[id], one.forms[id] = junk, junk
		end
		legal(9, Tree.validate(9, { sheets = { one, one, one } }))
	end
	legal(1, Tree.validate(NAN, Tree.new()))
	assert(same(Tree.validate(5, nil), Tree.new()))
	-- o lugar guardado antigo da ficha vira uma árvore nova
	assert(same(Tree.validate(5, { ups = {}, loadouts = {}, using = 1 }), Tree.new()))

	-- pontos demais: valem os primeiros da tela, até acabar
	local all = { path = "solista", ups = {}, forms = {} }
	for id in ITEM do
		all.ups[id], all.forms[id] = 4, "agudo"
	end
	local kept = table.clone(all.ups)
	local state = Tree.validate(20, { sheets = { all, all }, gift = true })
	legal(20, state)
	local sheet = state.sheets[1]
	assert(sheet.ups.refrao == 4 and sheet.ups.diapasao == 4 and sheet.ups.solo == 4)
	assert(count(sheet.ups) == 3 and count(sheet.forms) == 3 and same(all.ups, kept))
	state = Tree.validate(3, { sheets = { all }, gift = true })
	assert(state.sheets[1].path == nil and same(state.sheets[1].ups, { refrao = 3 }))

	-- as duas formas de uma vez: nenhuma vale, e o jogo pergunta de novo
	sheet = Tree.validate(20, {
		sheets = { { ups = { arco = 4 }, forms = { arco = { "agudo", "grave" } } } },
		gift = true,
	}).sheets[1]
	assert(sheet.ups.arco == 4 and not sheet.forms.arco and Tree.kit(sheet).ups.arco == 1)

	-- itens do caminho fechado saem
	sheet = Tree.validate(20, {
		sheets = {
			{ path = "regente", ups = { solo = 4, orquestra = 1 }, forms = { solo = "agudo" } },
		},
		gift = true,
	}).sheets[1]
	assert(same(sheet, { path = "regente", ups = { orquestra = 1 }, forms = {} }))

	-- tabela enorme não custa mais que uma pequena
	local huge = { sheets = {}, gift = true }
	local ups = { bis = 2 }
	for i = 1, 300000 do
		ups[`lixo{i}`] = 4
		huge.sheets[i] = { ups = ups }
	end
	local start = os.clock()
	state = Tree.validate(20, huge)
	assert(os.clock() - start < 0.05, "validate percorreu a tabela toda")
	legal(20, state)
	assert(same(state.sheets[3].ups, { bis = 2 }))
end

-- Ao acaso: nada que a tela faça sai da lei ----------------------------------------
do
	math.randomseed(7)
	local ids, forms, paths = {}, { "agudo", "grave" }, { "solista", "regente" }
	for id in ITEM do
		table.insert(ids, id)
	end
	for _ = 1, 300 do
		local state, level = Tree.new(), math.random(1, 24)
		for _ = 1, 60 do
			local sheet = Tree.current(state)
			local id, form = ids[math.random(#ids)], forms[math.random(2)]
			local act = math.random(10)
			if act <= 5 then
				local can = Tree.can(level, sheet, id)
				assert(Tree.spend(level, sheet, id, form) == can, "can e spend discordam")
			elseif act == 6 then
				Tree.undo(sheet, id)
			elseif act == 7 then
				Tree.choose(sheet, id, form)
			elseif act == 8 then
				Tree.setPath(level, sheet, paths[math.random(2)])
			elseif act == 9 then
				Tree.use(state, math.random(3))
			else
				level += 1
			end
			legal(level, state)
			assert(same(Tree.validate(level, state), state), "validate mudou uma árvore boa")
			for _, row in Tree.rows(level, sheet) do
				assert(row.can == (row.why == nil))
			end
		end
		-- a mesma árvore num nível menor continua dentro da lei
		legal(1, Tree.validate(1, state))
	end
end
print("OK")
