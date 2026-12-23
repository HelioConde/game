--!nocheck
-- Confere Missions.luau: lune run tests/missions
local serde = require("@lune/serde")

local Config = require("../src/shared/Config")
local Dungeon = require("../src/shared/Dungeon")
local Missions = require("../src/shared/Missions")
local Progress = require("../src/shared/Progress")
local Rank = require("../src/shared/Rank")

local REPEATABLE, KNOWN = {}, {}
for _, def in Missions.NORMAL do
	KNOWN[def.id] = def
end
for _, def in Missions.REPEAT do
	assert(not KNOWN[def.id], "id repetido")
	KNOWN[def.id], REPEATABLE[def.id] = def, true
end

local function run(fields)
	local r = Missions.newRun(1)
	for k, v in fields or {} do
		r[k] = v
	end
	return r
end
local function great(mission)
	return run({
		mission = mission or 1,
		won = true,
		time = 90,
		letter = "SS",
		maxCombo = 200,
		perfects = 12,
		killsByKind = { chefe = 1, cogumelo = 40, guaxinim = 25, geleca = 30 },
	})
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
local function stored(state)
	return serde.decode("json", serde.encode("json", state))
end
local function find(list, id)
	for _, c in list do
		if c.id == id then
			return c
		end
	end
	return nil
end

-- O que tem que valer em qualquer momento
local function check(state)
	for mission = 1, 5 do
		local list, normals, seen = Missions.active(state, mission), 0, {}
		assert(#list == 3, "tem que haver 3 desafios")
		for _, c in list do
			assert(not seen[c.id], "desafio repetido na lista")
			seen[c.id] = true
			assert(utf8.len(c.text) <= 36, `texto longo demais: {c.text}`)
			assert(c.progress >= 0 and c.progress <= c.goal and c.xp > 0)
			assert(c.ready == (c.progress == c.goal), "pronto e barra não combinam")
			assert(c.repeatable or not state.claimed[c.id], "normal já pago voltou")
			normals += if c.repeatable then 0 else 1
		end
		assert(normals <= 2, "faltou um repetível")
		for id in state.ready do
			assert(seen[id], "prêmio pronto sumiu da lista")
		end
	end
	-- guardar e ler não muda nada
	assert(same(Missions.clean(stored(state)), state), "guardar e ler mudou o estado")
end

-- Começo, prêmio só ao confirmar, e uma vez só
do
	local s = Missions.new()
	check(s)
	assert(Missions.claim(s, "vencer") == nil, "pagou sem cumprir")
	local done = Missions.report(s, run({ maxCombo = 10 }))
	assert(#done == 0)
	done = Missions.report(s, run({ won = true, time = 200, killsByKind = { chefe = 1 } }))
	assert(#done == 1 and done[1].id == "vencer" and done[1].ready)
	check(s)
	assert(#Missions.report(s, run({ won = true, time = 200 })) == 0, "avisou 2 vezes")
	assert(Missions.claim(s, "vencer").xp == KNOWN.vencer.xp)
	assert(Missions.claim(s, "vencer") == nil, "pagou 2 vezes")
	assert(not find(Missions.active(s, 1), "vencer"))
	check(s)
	for _, bad in { 1, true, {}, "nada", "claimed", "__index", 0 / 0 } do
		assert(Missions.claim(s, bad) == nil)
	end
	assert(Missions.claim(s, nil) == nil)
end

-- Somar várias partidas, mesmo perdendo; o prêmio usa a missão em que cumpriu
do
	local s = Missions.new()
	s.claimed = { vencer = true, combo40 = true }
	Missions.report(s, run({ killsByKind = { cogumelo = 16 } }))
	assert(find(Missions.active(s, 1), "cogumelos40").progress == 16)
	Missions.report(s, run({ killsByKind = { cogumelo = 16 } }))
	check(s)
	local done = Missions.report(s, run({ mission = 3, killsByKind = { cogumelo = 16 } }))
	assert(find(done, "cogumelos40"))
	assert(Missions.claim(s, "cogumelos40").xp == math.floor(50 * 1.6))
end

-- Normal empacado cede a vez, mas todos continuam aparecendo
do
	local s, shown = Missions.new(), {}
	for _ = 1, 100 do
		for _, c in Missions.active(s, 1) do
			shown[c.id] = true
		end
		Missions.report(s, run())
		check(s)
	end
	for _, def in Missions.NORMAL do
		assert(shown[def.id], `{def.id} nunca apareceu`)
	end
end

-- Repetíveis: giram, e cada um sai no máximo uma vez por partida
do
	local s, times, paid = Missions.new(), {}, 0
	for _ = 1, 200 do
		local done = Missions.report(s, great())
		assert(#done <= 3)
		for _, c in done do
			assert(Missions.claim(s, c.id))
			times[c.id] = (times[c.id] or 0) + 1
			paid += 1
		end
		check(s)
	end
	for _, def in Missions.NORMAL do
		assert(times[def.id] == 1, `{def.id} saiu {times[def.id]} vezes`)
	end
	for _, def in Missions.REPEAT do
		assert(times[def.id] > 10, `{def.id} quase não aparece`)
	end
	-- sem confirmar nada, nada se perde e a lista não enche
	s = Missions.new()
	for _ = 1, 20 do
		Missions.report(s, great())
	end
	check(s)
	assert(Missions.claim(s, Missions.active(s, 1)[3].id))
end

-- Cada condição, dos dois lados do limite
do
	local CASES = {
		combo40 = { { maxCombo = 40 }, { maxCombo = 39 } },
		esquivas5 = { { perfects = 5 }, { perfects = 4 } },
		notaA = { { won = true, letter = "A" }, { won = true, letter = "B" } },
		notaS = { { won = true, letter = "SS" }, { won = false, letter = "SS" } },
		tempo = {
			{ won = true, mission = 2, time = 175 },
			{ won = true, mission = 1, time = 150.1 },
		},
		vida1 = { { won = true, livesLost = 1 }, { won = true, livesLost = 2 } },
		vida0 = { { won = true }, { won = true, livesLost = 1 } },
		golpes12 = { { won = true, hurts = 12 }, { won = true, hurts = 13 } },
	}
	for id, pair in CASES do
		assert(KNOWN[id].test(run(pair[1])) and not KNOWN[id].test(run(pair[2])), id)
	end
	assert(
		KNOWN.tempo.text(1) == "Vença em até 2:30"
			and KNOWN.tempo.text(3) == "Vença em até 3:20"
	)
end

-- Recordes
do
	local s = Missions.new()
	local n = Missions.record(s, run({ won = false, time = 10, letter = "SS" }))
	assert(not n.time and not n.letter and not Missions.best(s, 1), "derrota virou recorde")
	n = Missions.record(s, run({ won = true, time = 100, letter = "A" }))
	assert(n.first and n.time and n.letter)
	n = Missions.record(s, run({ won = true, time = 100, letter = "A" }))
	assert(not n.first and not n.time and not n.letter, "empate não é recorde")
	n = Missions.record(s, run({ won = true, time = 90, letter = "C" }))
	assert(n.time and not n.letter)
	n = Missions.record(s, run({ won = true, time = 95, letter = "S" }))
	assert(not n.time and n.letter)
	assert(same(Missions.best(s, 1), { time = 90, letter = "S" }) and not Missions.best(s, 2))
	check(s)
	-- notas da ficha antiga: vale a melhor, e o tempo fica vazio até vencer
	s = Missions.clean(nil, { ["1"] = "B", ["2"] = "??", ["900"] = "S", x = 1 })
	assert(same(s.records, { ["1"] = { letter = "B" } }))
	n = Missions.record(s, run({ won = true, time = 100, letter = "C" }))
	assert(n.time and not n.letter and not n.first)
	s = Missions.clean({ records = { ["1"] = { letter = "A" } } }, { ["1"] = "S" })
	assert(s.records["1"].letter == "S")
end

-- Dados guardados estragados, hostis ou antigos
do
	local fresh = Missions.new()
	for _, raw in { false, 0, "x", {}, { claimed = 1, ready = "a", records = false, turn = {} } } do
		assert(same(Missions.clean(raw, raw), fresh))
	end
	local s = Missions.clean({
		claimed = { vencer = true, combo40 = "sim", r_notaB = true, sumiu = true },
		ready = {
			vencer = 1,
			combo40 = 0 / 0,
			cogumelos40 = 2.5,
			esquivas5 = 3,
			notaB = 1,
			tempo = 1,
			r_notaB = 1e9,
			r_chefe2 = 1,
			r_combo60 = 1,
			sumiu = 1,
		},
		progress = { cogumelos40 = 9999, guaxinins25 = -5, r_monstros60 = math.huge, chefe5 = 1.5 },
		tries = { vida0 = 2, vida1 = "9", chefe5 = 3 },
		turn = 99,
		records = {
			["1"] = { time = 0 / 0, letter = "SSS" },
			["2"] = { time = -1, letter = "A" },
			["3"] = { time = 50, letter = {} },
			["0"] = { time = 5 },
			["101"] = { time = 5 },
			["4"] = "x",
		},
		extra = { 1, 2, 3 },
	})
	check(s)
	assert(same(s.claimed, { vencer = true }) and s.turn == 1)
	assert(same(s.ready, { esquivas5 = 3, notaB = 1, r_chefe2 = 1 }))
	assert(same(s.progress, { cogumelos40 = 39 }) and same(s.tries, { vida0 = 2, chefe5 = 3 }))
	assert(same(s.records, { ["2"] = { letter = "A" }, ["3"] = { time = 50 } }))

	-- lixo aleatório nunca quebra nem deixa estado inválido
	math.randomseed(7)
	local ids = { "x", "1", "2" }
	for id in KNOWN do
		table.insert(ids, id)
	end
	local JUNK =
		{ 1, 2, 3, 0, -1, 0.5, 1e300, math.huge, 0 / 0, true, false, "S", "", {}, { time = 3 } }
	for _ = 1, 3000 do
		local raw = { turn = JUNK[math.random(#JUNK)] }
		for _, name in { "claimed", "ready", "progress", "tries", "records" } do
			raw[name] = {}
			for _ = 1, math.random(0, 12) do
				raw[name][ids[math.random(#ids)]] = JUNK[math.random(#JUNK)]
			end
		end
		local clean = Missions.clean(raw, raw.records)
		check(clean)
		Missions.report(clean, great(2))
		check(clean)
	end
end

-- Resumo da partida vindo do aparelho
do
	local good = great()
	good.hurts, good.livesLost = 3, 1
	assert(same(Missions.cleanRun(good, 1), good))
	assert(Missions.cleanRun(good, 4).mission == 4, "a missão é a do servidor")
	assert(Missions.cleanRun(run({ hurts = 9, livesLost = 3, killsByKind = { chefe = 1 } }), 1))
	local BAD = {
		won = { 1, "true" },
		time = { 0 / 0, math.huge, -1, "9", 0 },
		letter = { "Z", 1 },
		maxCombo = { -1, 1.5, 0 / 0 },
		hurts = { 0, 2.5 },
		perfects = { math.huge },
		livesLost = { 3, -1 },
		killsByKind = {
			1,
			{},
			{ chefe = 2 },
			{ chefe = 1, dragao = 1 },
			{ chefe = 1, geleca = -1 },
		},
	}
	for field, values in BAD do
		for _, value in values do
			local bad = table.clone(good)
			bad[field] = value
			assert(Missions.cleanRun(bad, 1) == nil, `aceitou {field} = {value}`)
		end
		local missing = table.clone(good)
		missing[field] = nil
		assert(Missions.cleanRun(missing, 1) == nil, `aceitou sem {field}`)
	end
	for _, raw in { 1, "x", true, {} } do
		assert(Missions.cleanRun(raw, 1) == nil)
	end
	assert(Missions.cleanRun(nil, 1) == nil)
end

-- Partida de verdade: a contagem bate com a da masmorra e o prêmio é modesto
do
	for mission = 1, 4 do
		local save = Progress.new()
		save.level = 1 + (mission - 1) * 3
		local d, r, tally = Dungeon.new(mission, save, 11), Rank.new(), Missions.newRun(mission)
		local steps = 0
		while not d.won and not d.lost do
			steps += 1
			assert(steps < 60 * 900, "fase travou")
			local inp, near = Dungeon.noInput(), nil
			for _, m in d.mobs do
				if
					m.state ~= "dead"
					and (not near or math.abs(m.x - d.hero.x) < math.abs(near.x - d.hero.x))
				then
					near = m
				end
			end
			-- robô forte demais nas 3 primeiras; na 4ª fica parado e perde
			local h = d.hero
			if mission < 4 then
				h.power, h.maxHp, h.hp, h.mana = 1e4, 1e6, 1e6, 300
				if near then
					inp.x = math.sign(near.x - h.x)
					inp.attack = steps % 4 == 0
					inp.skill = if steps % 30 == 0 then 3 else 0
					inp.jump = near.y > h.y + 3 and steps % 20 == 0
				else
					inp.x = 1
				end
			end
			Dungeon.step(d, inp, Config.STEP)
			for _, e in d.events do
				Rank.event(r, e.kind, e.tag, d.hero.combo)
				Missions.event(tally, e.kind, e.tag)
			end
			table.clear(d.events)
		end
		tally.won, tally.time, tally.letter, tally.maxCombo =
			d.won, d.time, Rank.letter(r), d.hero.maxCombo
		local total = 0
		for _, n in tally.killsByKind do
			total += n
		end
		assert(total == d.kills, "mortes por tipo não somam as da masmorra")
		assert(tally.hurts == d.hero.hurts and tally.livesLost == Config.LIVES - d.hero.lives)
		assert(same(Missions.cleanRun(tally, mission), tally), "recusou partida de verdade")
		if d.won then
			for _, def in Missions.NORMAL do
				assert(def.xp * (1 + 0.3 * (mission - 1)) <= d.xp * 0.2, `{def.id} paga demais`)
			end
			for _, def in Missions.REPEAT do
				assert(def.xp * (1 + 0.3 * (mission - 1)) <= d.xp * 0.08, `{def.id} paga demais`)
			end
		end
		print(
			string.format(
				"missão %d: %s, %.0f s, %d mortes, %d XP",
				mission,
				if d.won then "venceu" else "perdeu",
				d.time,
				total,
				d.xp
			)
		)
	end
end
print("OK")
