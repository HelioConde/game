--!nocheck
-- Regras que não podem quebrar. Roda sozinho no começo de tests/sim.
local Config = require("../src/shared/Config")
local Dungeon = require("../src/shared/Dungeon")
local Progress = require("../src/shared/Progress")

local STEP = Config.STEP
local LAST = Dungeon.ROOMS

-- Sala de treino: sem ondas novas; `list` = { { tipo, distância da heroína, altura } }
local function arena(list, area, x)
	local d = Dungeon.new(1, Progress.new(), 5)
	d.area, d.started = area or 1, true
	d.hero.x = x or (d.area - 1) * 80 + 40
	for _, one in list do
		local m = {
			x = d.hero.x + one[2],
			y = one[3] or 0,
			vx = 0,
			vy = 0,
			air = false,
			drop = 0,
			id = 1000 + #d.mobs,
			kind = one[1],
			dir = -1,
			hp = 1e6,
			maxHp = 1e6,
			damage = 1,
			state = "walk",
			t = 0,
			dur = 0,
			hitBy = 0,
			struck = false,
			move = "smash",
			moving = false,
			juggle = 0,
			summoned = true,
			armor = 0,
			calm = 0,
			thrown = 0,
			notes = 0,
			noteT = 0,
			recent = {},
		}
		table.insert(d.mobs, m)
	end
	return d
end

-- Põe notas do Eco num monstro, como se já tivesse levado `count` golpes de 10.
local function mark(m, count)
	m.notes, m.noteT, m.recent = count, Config.NOTES.TIME, {}
	for i = 1, count do
		m.recent[i] = 10
	end
end

-- Avança `seconds`; `act(inp, i, d)` aperta botões e `seen(evento, d)` olha o que houve.
local function go(d, seconds, act, seen)
	for i = 1, math.floor(seconds / STEP + 0.5) do
		local inp = Dungeon.noInput()
		if act then
			act(inp, i, d)
		end
		Dungeon.step(d, inp, STEP)
		for _, e in d.events do
			if seen then
				seen(e, d)
			end
		end
		table.clear(d.events)
	end
end

local function count(kind, tag)
	local n = { value = 0 }
	return n,
		function(e)
			if e.kind == kind and (tag == nil or e.tag == tag) then
				n.value += 1
			end
		end
end

-- Segurar e soltar o ataque dispara o especial do nível carregado
for want, holdFor in { 0.8, 1.2, 1.7 } do
	local d = arena({ { "geleca", 24 } })
	d.hero.mana = 300
	local cast = 0
	go(d, 3, function(inp, i)
		inp.attack, inp.hold = i == 1, i / 60 < holdFor
		d.hero.inv = 1
		mark(d.mobs[1], 1)
	end, function(e)
		if e.kind == "skill" then
			cast = e.amount
		end
	end)
	assert(cast == want, `segurar {holdFor}s soltou nível {cast}, esperado {want}`)
end

-- Esquiva ainda em recarga não pode jogar fora a carga
do
	local d = arena({ { "geleca", 38 } })
	d.hero.mana = 300
	go(d, 1.2, function(inp, i)
		inp.hold = true
		d.hero.dashCd = 1
		inp.dash = i == 60
	end)
	assert(d.hero.state == "charge" and d.hero.charge > 1.5, "esquiva em recarga cancelou a carga")
end

-- Raízes do chefe: prendem quem está no chão, erram quem pula
for _, jump in { false, true } do
	local d = arena({ { "chefe", 40 } }, LAST, (LAST - 1) * 80 + 10)
	local boss = d.mobs[1]
	boss.state, boss.move, boss.dur = "windup", "roots", 0.5
	local caught = false
	go(d, 0.75, function(inp, i)
		inp.jump = jump and i == 22
		caught = caught or d.hero.rooted
	end)
	assert(caught == not jump, "raízes não respeitam o pulo")
end

-- Presa nas raízes ela não pode apanhar: não teria como desviar
do
	local d = arena({ { "chefe", 40 }, { "geleca", 5 } }, LAST, (LAST - 1) * 80 + 10)
	d.mobs[1].state, d.mobs[1].move, d.mobs[1].dur = "windup", "roots", 0.1
	go(d, 1.6, function(_, _, dd)
		local slime = dd.mobs[2]
		slime.x, slime.dir = dd.hero.x + 1, -1
		if dd.hero.state == "hurt" then
			slime.state, slime.t, slime.dur, slime.struck = "strike", 0, 0.3, false
			assert(dd.hero.hurts <= 1, "apanhou presa nas raízes")
		end
	end)
	assert(d.hero.hurts >= 1, "raízes não acertaram")
end

-- Botão apertado durante o congelamento do impacto não se perde
do
	local d = arena({ { "geleca", 20 } })
	d.freeze = 0.3
	local n, seen = count("swing")
	go(d, 0.5, function(inp, i)
		inp.attack = i == 1
	end, seen)
	assert(n.value == 1, "aperto perdido no congelamento")
end

-- Pausa no impacto: só finalizador, embalo e coro, uma por golpe, nunca no chefe
for _, kind in { "geleca", "chefe" } do
	local d = arena({ { kind, 14 } })
	d.mobs[1].state, d.mobs[1].dur, d.mobs[1].x = "rest", 99, 54
	local stops, swing = {}, ""
	go(d, 3, function(inp, i)
		inp.attack = i % 6 == 0 and i < 100
		if kind == "geleca" then
			d.mobs[1].x, d.mobs[1].juggle = 54, 0
		end
	end, function(e)
		if e.kind == "swing" then
			swing = e.tag
		elseif e.kind == "freeze" then
			table.insert(stops, swing)
			assert(e.tag == "hit" and e.amount >= 0.09 and e.amount <= 0.18, "pausa fora da faixa")
		end
	end)
	for _, name in stops do
		assert(name == "g5" or name == "g1", `golpe comum congelou: {name}`)
	end
	assert(if kind == "chefe" then #stops == 0 else #stops >= 1, `{kind}: {#stops} pausas`)
end

-- Especial: mundo parado e nenhum dano durante a pose; só depois sai o som
for level, least in { 0.35, 0.45, 0.6 } do
	local d = arena({ { "geleca", 8 }, { "geleca", 1 } })
	mark(d.mobs[1], 3)
	d.mobs[2].state, d.mobs[2].dur = "strike", 0.3 -- ia acertar no meio da pose
	d.hero.mana = 300
	local stopped, before, hits, after = 0, nil, 0, 0
	go(d, 3, function(inp, i, dd)
		inp.skill = if i == 1 then level else 0
		if dd.freezeKind == "skill" then
			stopped += STEP
			local now = `{dd.time} {dd.mobs[1].x} {dd.mobs[1].t} {dd.hero.hp} {#dd.shots}`
			before = before or now
			assert(now == before, "o mundo andou durante a pose")
			assert(hits == 0, "dano antes da pose acabar")
			assert(dd.freeze <= dd.freezeDur, "duração da parada errada")
		end
		if dd.hero.state == "attack" and dd.freeze <= 0 then
			after += STEP
		end
	end, function(e)
		if e.kind == "hit" then
			hits += 1
		end
	end)
	assert(math.abs(stopped - least) < 0.05, `especial {level} parou {stopped}s`)
	assert(hits > 0, `especial {level} não acertou`)
	assert(after < 1.5, `especial {level} dura demais`)
end

-- Toque antes do golpe sair não fica guardado para o próximo
do
	local d = arena({ { "chefe", 20 } })
	d.mobs[1].state, d.mobs[1].dur = "rest", 99
	local n, seen = count("swing")
	go(d, 1, function(inp, i)
		inp.attack = i == 1 or i == 4
	end, seen)
	assert(n.value == 1, "toque adiantado foi guardado")
end

-- Chute deslizante: com embalo do combo bate mais; saindo parada, normal. Fugindo,
-- não chuta o vazio: vira e atira.
for _, case in { { 1, 1, "d1", true }, { 0, 1, "d1", false }, { 1, -1, "g1", false } } do
	local d = arena({ { "chefe", 14 } })
	d.mobs[1].state, d.mobs[1].dur = "rest", 99
	local shots, dashed, tags, boosts, wait = 0, false, {}, 0, 0
	go(d, 3, function(inp)
		wait -= 1
		if shots < case[1] then
			inp.attack = true
		elseif not dashed and (case[1] == 0 or d.hero.tick > 0) then
			inp.dash, inp.x, dashed, wait = true, case[2], true, 7
		elseif dashed and wait == 0 then
			inp.attack = true
		end
		d.hero.inv = 1
	end, function(e)
		if e.kind == "swing" then
			shots += 1
			tags[shots] = e.tag
		elseif e.kind == "slide" then
			boosts += 1
		end
	end)
	assert(tags[case[1] + 1] == case[3], `esperava {case[3]}, saiu {tags[case[1] + 1]}`)
	assert((boosts == 1) == case[4] and #tags == case[1] + 1, "embalo errado")
end

-- Notas: uma por golpe que acerta, até 5; somem sozinhas; esquiva perfeita vale 3
do
	local d = arena({ { "chefe", 20 } })
	local boss = d.mobs[1]
	boss.state, boss.dur = "rest", 99
	local top, events = 0, 0
	go(d, 2.5, function(inp)
		inp.attack = true
		top = math.max(top, boss.notes)
	end, function(e)
		if e.kind == "note" then
			events += 1
			assert(e.id == boss.id and e.amount >= 1 and e.amount <= Config.NOTES.MAX)
		end
	end)
	assert(top == Config.NOTES.MAX and events > 6, `{top} notas`)
	go(d, Config.NOTES.TIME + 1)
	assert(boss.notes == 0, "as notas não somem")

	d = arena({ { "chefe", 20 }, { "geleca", 3 } })
	d.mobs[1].state, d.mobs[1].dur = "rest", 99
	d.mobs[2].state, d.mobs[2].dur = "strike", 0.3
	d.hero.state, d.hero.inv = "dash", 0.2
	go(d, STEP)
	assert(d.hero.tuned, "esquiva perfeita não afinou")
	table.remove(d.mobs, 2)
	go(d, 2, function(inp, i)
		inp.attack = i == 80
	end)
	assert(d.mobs[1].notes == Config.NOTES.TUNED and not d.hero.tuned, "tiro afinado errado")
end

-- Refrão: uma repetição por nota, meio segundo depois, sem mirar, sem dar mana, sem
-- parar a tela, sem contar para a armadura e sem gerar outras repetições
do
	local d = arena({ { "chefe", 20 }, { "geleca", -15 }, { "geleca", 9 } })
	for _, m in d.mobs do
		m.state, m.dur = "rest", 99
	end
	mark(d.mobs[1], 5)
	mark(d.mobs[2], 2)
	d.hero.mana = 100
	local got, first, juggle = {}, nil, d.mobs[2].juggle
	go(d, 3, function(inp, i)
		inp.skill = if i == 1 then 1 else 0
	end, function(e)
		if e.kind == "echo" then
			first = first or d.time
			got[e.id] = (got[e.id] or 0) + 1
			local want = 10 * Config.REFRAIN.POWER
			assert(math.abs(e.amount - want) <= want * 0.1 + 1, `eco de {e.amount}`)
		elseif e.kind == "freeze" then
			assert(e.tag == "skill", "eco parou a tela")
		end
	end)
	assert(got[1000] == 5 and got[1001] == 2 and got[1002] == nil, "ecos errados")
	assert(
		first > Config.REFRAIN.DELAY and first < Config.REFRAIN.DELAY + 0.15,
		`1º eco em {first}s`
	)
	assert(d.mobs[1].notes == 0 and d.mobs[2].notes == 0 and #d.echoes == 0)
	assert(
		d.hero.mana < 10 and d.mobs[2].juggle == juggle,
		"eco deu mana ou contou para a armadura"
	)
end

-- Vai e Volta: machuca uma vez na ida e outra na volta, sem arrastar ninguém; as
-- notas de todos à frente (também em plataforma) vão para o mais perto da Lia
do
	local function send(list, notes, power)
		local d = arena(list)
		for i, m in d.mobs do
			m.state, m.dur = "rest", 99
			if notes[i] > 0 then
				mark(m, notes[i])
				m.recent[notes[i]] = 10 + i -- cada um com um golpe diferente
			end
		end
		d.hero.mana, d.hero.power = 200, power or 1
		local out, arrived, spare, hits, turned = {}, nil, 0, {}, false
		go(d, 3, function(inp, i)
			inp.skill = if i == 1 then 2 else 0
			for k, m in d.mobs do
				if m.state ~= "dead" then
					m.x, m.y, m.state, m.t, m.dur = 40 + list[k][2], list[k][3] or 0, "rest", 0, 99
				end
				if m.state == "rest" then
					assert(m.vx == 0 or math.abs(m.x - 40 - list[k][2]) < 1, "a onda arrastou")
				end
			end
			for _, s in d.shots do
				turned = turned or s.back
			end
		end, function(e)
			if e.kind == "hit" then
				hits[e.id] = (hits[e.id] or 0) + 1
			elseif e.kind == "noteOut" then
				out[e.id] = e.amount
			elseif e.kind == "noteIn" then
				assert(not arrived, "entregou duas vezes")
				arrived, spare = e, tonumber(e.tag)
			end
		end)
		assert(turned and #d.shots == 0 and d.hero.mana < 10, "onda não voltou ou deu mana")
		return d, out, arrived, spare, hits
	end
	-- 1 nota no perto; 2 e 1 nos outros; um deles em plataforma; um atrás da Lia
	local d, out, arrived, spare, hits = send(
		{ { "geleca", 8 }, { "cogumelo", 20 }, { "guaxinim", 14, 8 }, { "geleca", -12 } },
		{ 0, 1, 1, 3 }
	)
	assert(out[1001] == 2 and out[1002] == 1 and not out[1000] and not out[1003], "recolheu errado")
	assert(arrived.id == 1000 and arrived.amount == 3 and spare == 0, "entregou errado")
	assert(d.mobs[1].notes == 4, `ficou com {d.mobs[1].notes} notas`) -- 1 da ida + 3
	assert(d.mobs[2].notes == 0 and d.mobs[3].notes == 0 and d.mobs[4].notes == 3)
	assert(hits[1000] == 2 and hits[1001] == 2 and not hits[1002] and not hits[1003], "dano errado")
	-- o que não cabe vira dano, e a memória que chega é a dos golpes mais fortes
	local full = { { "geleca", 8 }, { "geleca", 14 }, { "geleca", 20 } }
	d, out, arrived, spare, hits = send(full, { 4, 4, 4 })
	assert(arrived.amount == 10 and spare == 10 and d.mobs[1].notes == 5 and hits[1000] == 3)
	assert(#d.mobs[1].recent == 5 and d.mobs[1].recent[5] == 13, "memória não veio junto")
	-- sozinho: nada para recolher, mas ainda bate duas vezes e marca
	d, out, arrived, spare, hits = send({ { "chefe", 15 } }, { 2 })
	assert(not arrived and d.mobs[1].notes == 3 and hits[1000] == 2, "onda errada com um só")
end

-- Se quem ia receber morre no caminho, as notas vão para o próximo mais perto
do
	local d = arena({ { "geleca", 8 }, { "geleca", 20 }, { "geleca", -10 } })
	for _, m in d.mobs do
		m.state, m.dur = "rest", 99
	end
	d.mobs[1].hp = 40 -- morre na volta da onda
	mark(d.mobs[2], 3)
	d.hero.mana = 200
	local who
	go(d, 3, function(inp, i)
		inp.skill = if i == 1 then 2 else 0
	end, function(e)
		if e.kind == "noteIn" then
			who = e.id
		end
	end)
	assert(who == 1002, `notas perdidas: {who}`)
end

-- Coro: junto bate mais que separado; um marcado só depende das notas; gasta tudo
do
	local function sing(list, notes)
		local d = arena(list)
		for i, m in d.mobs do
			m.state, m.dur = "rest", 99
			mark(m, notes[i])
		end
		d.hero.mana = 300
		local voices, stops = 0, 0
		go(d, 1.5, function(inp, i)
			inp.skill = if i == 1 then 3 else 0
		end, function(e)
			if e.kind == "chorus" then
				voices += 1
				assert(e.amount == Config.CHORUS.RADIUS)
			elseif e.kind == "freeze" and e.tag == "hit" then
				stops += 1
			end
		end)
		for _, m in d.mobs do
			assert(m.notes == 0)
		end
		assert(stops == 1, `{stops} pausas no coro`)
		return 1e6 - d.mobs[1].hp, voices
	end
	local near = sing({ { "geleca", 10 }, { "geleca", 14 }, { "geleca", 6 } }, { 1, 1, 1 })
	local apart = sing({ { "geleca", 10 }, { "geleca", 25 }, { "geleca", -10 } }, { 1, 1, 1 })
	local full, one = sing({ { "chefe", 12 } }, { 5 })
	local thin = sing({ { "chefe", 12 } }, { 1 })
	assert(near > apart * 1.5 and one == 1, "juntar não vale a pena")
	assert(full > thin * 4, "coro no chefe não depende das notas")
end

-- Sem nenhuma nota, Refrão e Coro não gastam mana; a onda sai do mesmo jeito
for level = 1, 3 do
	local d = arena({ { "geleca", 15 } })
	d.mobs[1].state, d.mobs[1].dur = "rest", 99
	d.hero.mana = 300
	local n, seen = count("silent")
	go(d, 0.2, function(inp, i)
		inp.skill = if i == 1 then level else 0
	end, seen)
	assert((d.hero.mana >= 300) == (level ~= 2) and n.value == (if level == 2 then 0 else 1))
end

-- Cada monstro percebe a heroína uma vez, e só de perto ou apanhando
do
	local d = Dungeon.new(1, Progress.new(), 5)
	local seenBy, far = {}, 0
	go(d, 8, function()
		d.hero.inv = 1
	end, function(e)
		if e.kind == "notice" then
			seenBy[e.id] = (seenBy[e.id] or 0) + 1
			far = math.max(far, math.abs(e.x - d.hero.x))
		end
	end)
	local n = 0
	for _, times in seenBy do
		assert(times == 1, "percebeu duas vezes")
		n += 1
	end
	assert(n == 3 and far < Config.NOTICE + 1, `{n} perceberam, a {far}`)
end

-- Pulo duplo: sobe mais que o simples e não renova os tiros
do
	local top = {}
	for n = 1, 2 do
		local d = arena({ { "chefe", 38 } }, 1, 40)
		d.platforms = {}
		d.mobs[1].state, d.mobs[1].dur, top[n] = "rest", 99, 0
		go(d, 2, function(inp, i)
			inp.jump = i == 1 or (n == 2 and i == 26)
			top[n] = math.max(top[n], d.hero.y)
		end)
	end
	assert(top[1] > 9.1 and top[1] < 10.5, `pulo simples {top[1]}`)
	assert(top[2] > 14 and top[2] < 18, `pulo duplo {top[2]}`)
end

-- Pular sem parar não é escudo: os monstros pulam atrás
for _, kind in { "geleca", "cogumelo", "guaxinim", "chefe" } do
	local area = if kind == "chefe" then LAST else 1
	local hurts = 0
	for _, rhythm in { 18, 24, 31, 40 } do
		local d = arena({ { kind, 6 } }, area, (area - 1) * 80 + 40)
		d.platforms = {}
		go(d, 25, function(inp, i)
			inp.jump = i % rhythm == 0
			d.hero.hp = d.hero.maxHp
		end)
		hurts += d.hero.hurts
	end
	assert(hurts >= 6, `{kind} acertou só {hurts} vezes quem não para de pular`)
end

-- Nenhuma flecha passa de 34 studs
do
	local d = arena({ { "guaxinim", 38 } })
	d.mobs[1].state, d.mobs[1].dur = "rest", 99
	d.hero.mana = 300
	local n, seen = count("hit")
	go(d, 4, function(inp, i)
		inp.attack = i % 12 == 0
		d.hero.x = 40
	end, seen)
	assert(n.value == 0, "acertou fora da tela")
end

-- Combo: cinco apertos; o quarto solta duas flechas
do
	local d = arena({ { "chefe", 20 } })
	d.mobs[1].state, d.mobs[1].dur = "rest", 99
	local names, n, seen = {}, count("hit")
	go(d, 1.8, function(inp)
		inp.attack = #names < 5
	end, function(e)
		seen(e)
		if e.kind == "swing" then
			table.insert(names, e.tag)
		end
	end)
	assert(
		table.concat(names, " ") == "g1 g2 g3 g4 g5",
		"combo errado: " .. table.concat(names, " ")
	)
	assert(n.value == 6, `combo acertou {n.value}, esperado 6`)
end

-- Chute de perto, chute deslizante indo para cima, tiro ao fugir
for want, case in { kick = { 1.5, 0 }, d1 = { 14, 1 }, g1 = { 6, -1 } } do
	local d = arena({ { "geleca", case[1] } })
	d.mobs[1].state, d.mobs[1].dur = "rest", 99
	local first
	go(d, 0.6, function(inp, i)
		inp.x = case[2]
		inp.dash = i == 1 and case[2] ~= 0
		inp.attack = i == 8
		d.hero.inv = 1
	end, function(e)
		if e.kind == "swing" then
			first = first or e
		end
	end)
	assert(first and first.tag == want, `esperava {want}, saiu {first and first.tag}`)
	assert(d.mobs[1].hp < 1e6, `{want} não acertou`)
end

-- Desviar vence o combo: apertar pulo ou corrida no meio da rajada sai logo
for _, act in { "jump", "dash" } do
	for at = 10, 70, 3 do
		local d = arena({ { "chefe", 20 } })
		d.mobs[1].state, d.mobs[1].dur = "rest", 99
		local pressed, out = 0, nil
		go(d, 1.6, function(inp, i)
			inp.attack = true
			inp[act] = i == at
			pressed = if i == at then d.time else pressed
		end, function(e)
			if e.kind == act then
				out = out or d.time - pressed
			end
		end)
		assert(
			out and out < 0.12,
			`{act} engolido pelo combo (aperto no passo {at}, saiu em {out}s)`
		)
	end
end

-- Recuar segurando para longe continua mirando em quem persegue
do
	local d = arena({ { "geleca", 15 } })
	go(d, 0.4, function(inp, i)
		inp.x, inp.attack = -1, i == 1
	end)
	assert(d.hero.x < 40 and d.mobs[1].hp < 1e6, "não dá para recuar atirando")
end

-- Sem combo infinito: por mais que apanhe, o monstro sempre volta a atacar
for _, kind in { "geleca", "cogumelo", "guaxinim" } do
	for _, gap in { 1, 3, 8, 11, 14, 18, 24 } do -- ritmo dos apertos, em passos
		for _, style in { "chão", "ar", "corrida" } do
			local d = arena({ { kind, 6 } })
			local quiet, worst, stuck, locked = 0, 0, 0, 0
			go(d, 25, function(inp, i, dd)
				local h, m = dd.hero, dd.mobs[1]
				h.inv, h.hp, h.mana = 1, h.maxHp, 0
				local dx = m.x - h.x
				inp.attack = i % gap == 0
				inp.x = if math.abs(dx) > (if style == "chão" then 12 else 4)
					then math.sign(dx)
					else 0
				inp.jump = style == "ar" and i % 20 == 0
				inp.dash = style == "corrida" and i % 41 == 0
				quiet = if m.state == "windup" and m.t > 0.4 then 0 else quiet + STEP
				worst = math.max(worst, quiet)
				stuck = if m.state == "stun" then stuck + STEP else 0
				locked = math.max(locked, stuck)
			end)
			assert(locked < 3, `{kind} ficou {locked}s cambaleando ({style}, ritmo {gap})`)
			-- quem está sempre pulando sai do alcance deles: aí demora mais
			local most = if style == "ar" then 15 else 9
			assert(worst < most, `{kind} ficou {worst}s sem atacar ({style}, ritmo {gap})`)
		end
	end
end

-- Especiais não dão invencibilidade sem fim, nem no meio de um bando
do
	local pack = {}
	for i = 1, 6 do
		table.insert(pack, { "geleca", (if i % 2 == 0 then 1 else -1) * (4 + i * 2) })
	end
	for level = 1, 3 do
		local d = arena(pack)
		local safe, total = 0, 0
		go(d, 40, function(inp, i, dd)
			local h = dd.hero
			h.hp = h.maxHp
			inp.attack = i % 9 == 0
			inp.skill = if h.mana >= level * 100 then level else 0
			total += 1
			if h.state == "attack" and Config.ATTACKS[h.atk].inv then
				safe += 1
			end
		end)
		assert(
			safe / total < 0.35,
			`especial {level} deixou invencível {safe / total * 100}% do tempo`
		)
	end
end

-- Não dá para morar no ar: três tiros até pousar
do
	local d = arena({ { "chefe", 6 } })
	d.mobs[1].state, d.mobs[1].dur = "rest", 99
	local up, longest, shots, most = 0, 0, 0, 0
	go(d, 20, function(inp, i, dd)
		inp.attack, inp.jump, inp.dash = i % 7 == 0, i % 25 == 0, i % 45 == 0
		up = if dd.hero.air then up + STEP else 0
		shots = if dd.hero.air then shots else 0
		longest = math.max(longest, up)
	end, function(e)
		if e.kind == "swing" and string.sub(e.tag, 1, 1) == "a" then
			shots += 1
			most = math.max(most, shots)
		end
	end)
	assert(longest < 4, `ficou {longest}s no ar`)
	assert(most <= Config.AIR_SHOTS, `{most} tiros sem pousar`)
end

-- Todos do bando têm sua vez de atacar, também os atiradores
do
	local d = arena({
		{ "geleca", -20 },
		{ "geleca", -14 },
		{ "cogumelo", -9 },
		{ "geleca", 9 },
		{ "cogumelo", 14 },
		{ "geleca", 20 },
		{ "guaxinim", 28 },
		{ "guaxinim", -28 },
	})
	local turns = {}
	go(d, 25, function(_, _, dd)
		dd.hero.inv, dd.hero.x = 1, 40
	end, function(e)
		if e.kind == "warn" then
			turns[e.id] = true
		end
	end)
	for _, m in d.mobs do
		assert(turns[m.id], `{m.kind} {m.id} nunca atacou`)
	end
end

-- Plataforma não é esconderijo, e ninguém fica preso em cima dela
do
	local d = arena({ { "geleca", 14 } }, 1, 50)
	d.hero.y = 8
	local n, seen = count("warn")
	go(d, 6, function()
		d.hero.inv = 1
	end, seen)
	assert(n.value > 0 and d.hero.y == 8, "monstro não sobe atrás da heroína")
	d = arena({ { "cogumelo", 1, 8 } }, 1, 50)
	n, seen = count("warn")
	go(d, 6, function()
		d.hero.inv = 1
	end, seen)
	assert(n.value > 0, "monstro preso em cima da plataforma")
	-- atirador e chefe alcançam quem está lá em cima
	for _, case in
		{
			{ "guaxinim", 20, 1, 50, 8 },
			{ "chefe", 40, LAST, (LAST - 1) * 80 + 18, 9 },
			{ "chefe", 0, LAST, (LAST - 1) * 80 + 18, 9 },
		}
	do
		d = arena({ { case[1], case[2] } }, case[3], case[4])
		d.hero.y = case[5]
		go(d, 12)
		assert(d.hero.hurts > 0, `{case[1]} não alcança a plataforma`)
	end
end

-- Atirador em cima da plataforma não trava a sala: desce se ela não o alcança
do
	local d = arena({ { "guaxinim", 0, 13 } }, 4, 3 * 80 + 62)
	go(d, 12, function()
		d.hero.inv = 1
	end)
	assert(d.mobs[1].y == 0, "atirador ficou fora do alcance para sempre")
end

-- Descer da plataforma atravessa; subir por baixo pousa nela
do
	local d = arena({ { "chefe", 28 } }, 1, 50)
	d.mobs[1].state, d.mobs[1].dur = "rest", 99
	go(d, 1.2, function(inp, i)
		inp.jump = i == 1
	end)
	assert(d.hero.y == 8, "não pousou na plataforma")
	go(d, 1, function(inp, i)
		inp.jump, inp.down = i == 1, true
	end)
	assert(d.hero.y == 0, "não desceu da plataforma")
end

-- Poção não some quando a vida está cheia
do
	local d = arena({ { "geleca", 39 } })
	table.insert(
		d.potions,
		{ x = 40, y = 0, vx = 0, vy = 0, air = false, drop = 0, id = 1, life = 12 }
	)
	go(d, 0.2)
	assert(#d.potions == 1, "poção desperdiçada com a vida cheia")
	d.hero.hp = 50
	go(d, 0.2)
	assert(#d.potions == 0 and d.hero.hp == 65, "poção não curou")
end

-- Passar de sala não arrasta corpos, projéteis nem poções
do
	local d = arena({ { "geleca", 3 } }, 1, 77)
	local m = d.mobs[1]
	m.state, m.dur, m.hp, d.wave = "dead", 0.4, 0, 2
	go(d, 0.3, function(inp, i)
		inp.x, inp.dash = 1, i == 2
	end)
	assert(d.area == 2, "não passou de sala")
	for _, other in d.mobs do
		assert(other.id ~= m.id, "corpo atravessou para a sala seguinte")
	end
end

-- Morrer com vida sobrando volta inteira e protegida; sem vida, acaba
do
	local d = arena({ { "geleca", 1 } })
	for left = Config.LIVES - 1, 0, -1 do
		d.hero.hp, d.hero.inv = 1, 0
		d.mobs[1].x, d.mobs[1].state, d.mobs[1].t, d.mobs[1].dur, d.mobs[1].struck =
			d.hero.x, "strike", 0, 0.3, false
		go(d, 0.2)
		assert(d.hero.state == "dead" and d.hero.lives == left, "não morreu direito")
		go(d, 3.6)
		assert(d.lost == (left == 0), "derrota na hora errada")
		assert(left == 0 or d.hero.hp > 0 and d.hero.state ~= "dead", "não reviveu")
	end
end

-- Agarrão desligado até o novo kit da Lia ser aprovado
do
	local d = arena({ { "geleca", 2 } })
	d.mobs[1].state, d.mobs[1].dur = "rest", 99
	local names = {}
	go(d, 0.5, function(inp, i)
		inp.x, inp.attack = if i > 6 then 1 else 0, i == 8
	end, function(e)
		if e.kind == "swing" then
			table.insert(names, e.tag)
		end
	end)
	assert(names[1] == "kick", `agarrão ligado: {names[1]}`)
end

-- Modo campeão: golpes novos só nele, todos com aviso, e o bando cerca
do
	local NEW = { bounce = true, spores = true, burst = true, charge = true, rain = true }
	local WARN = { bounce = 0.45, spores = 0.8, burst = 0.9, charge = 1, rain = 1 }
	for _, champion in { false, true } do
		local used, last = {}, -9
		for area = 1, LAST do
			for seed = 1, 3 do
				local d = Dungeon.new(2, Progress.new(), seed, { champion = champion })
				d.area, d.hero.x = area, (area - 1) * 80 + 40
				local warned, both = {}, false
				last = -9
				go(d, 20, function()
					d.hero.inv, d.hero.x = 1, (area - 1) * 80 + 40
					local left, right = 0, 0
					for _, m in d.mobs do
						if m.state == "strike" and m.t == 0 and NEW[m.move] then
							local lead = d.time - (warned[m.id] or 1e9)
							assert(
								lead > WARN[m.move] - 0.05,
								`{m.move} saiu {lead}s depois do aviso`
							)
						end
						if not Config.MOBS[m.kind].shoots and math.abs(m.x - d.hero.x) < 16 then
							left += if m.x < d.hero.x then 1 else 0
							right += if m.x > d.hero.x then 1 else 0
						end
					end
					both = both or (left > 0 and right > 0)
				end, function(e)
					if e.kind == "warn" then
						warned[e.id] = d.time
						used[e.tag] = true
						if champion and area < LAST and e.tag ~= "bounce" then
							assert(d.time - last > Config.CHAMPION.GAP - 0.02, "dois avisos juntos")
						end
						last = d.time
					end
				end)
				assert(not champion or area == LAST or both, `sala {area}: o bando não cercou`)
			end
		end
		for name in NEW do
			assert(
				(used[name] or false) == champion,
				`{name}: usado = {used[name]}, campeão = {champion}`
			)
		end
	end
end

-- Campeão paga 1,5 de XP; sem a opção, tudo igual ao normal
do
	for _, case in
		{ { nil, 1 }, { { champion = false }, 1 }, { { champion = true }, Config.CHAMPION.XP } }
	do
		local d = Dungeon.new(3, Progress.new(), 7, case[1])
		local want = 0
		go(d, 6, function()
			d.hero.inv, d.hero.power, d.hero.mana = 1, 1e6, 300
		end)
		go(d, 3, function(inp, i)
			d.hero.inv = 1
			inp.attack = i % 9 == 0
		end, function(e)
			if e.kind == "kill" then
				want += math.floor(Config.MOBS[e.tag].xp * 1.6 * case[2])
			end
		end)
		assert(want > 0 and d.xp == want, `XP {d.xp}, esperado {want}`)
	end
end

return true
