--!nocheck
-- Prova de que todo dano dá para evitar: joga olhando o futuro (a masmorra é
-- determinística) e, quando vai apanhar, procura um desvio que funcione.
-- Não usa especiais, que deixam invencível.
--   lune run tests/fuga [missão] [partidas] [campeao]
local Config = require("../src/shared/Config")
local Dungeon = require("../src/shared/Dungeon")
local Progress = require("../src/shared/Progress")

local STEP = Config.STEP
local HORIZON = 84 -- passos olhados à frente
local EVERY = 4

local function clone(v)
	if type(v) ~= "table" then
		return v
	end
	local new = {}
	for k, x in v do
		new[k] = if k == "platforms" or k == "events" then {} else clone(x)
	end
	return new
end

local function fight(d, i)
	local inp, h = Dungeon.noInput(), d.hero
	local best, far = nil, 1e9
	for _, m in d.mobs do
		local dist = math.abs(m.x - h.x) + math.abs(m.y - h.y) * 0.5
		if m.state ~= "dead" and m.state ~= "spawn" and dist < far then
			best, far = m, dist
		end
	end
	if not best then
		inp.x = if #d.mobs == 0 or d.open then 1 else 0
		return inp
	end
	local dx = best.x - h.x
	inp.x = if math.abs(dx) > 22 then math.sign(dx) else math.sign(dx) * 0.01
	inp.attack = i % 9 == 0 and math.abs(dx) < 30
	inp.jump = best.y > 5
		and h.y < best.y + 1
		and math.abs(dx) < 17
		and (i % 60 == 0 or i % 60 == 20)
	return inp
end

local function dodge(plan, k)
	local inp = Dungeon.noInput()
	inp.x = plan.x
	if k == plan.at then
		inp.jump, inp.dash = plan.act == "jump", plan.act == "dash"
	elseif plan.act == "jump" and plan.twice and k == plan.at + 18 then
		inp.jump = true
	end
	return inp
end

local plans = {}
for at = 0, 40, 4 do
	for _, x in { 0, -1, 1 } do
		table.insert(plans, { act = "jump", at = at, x = x })
		table.insert(plans, { act = "jump", at = at, x = x, twice = true })
		if x ~= 0 then
			table.insert(plans, { act = "dash", at = at, x = x })
		end
	end
end
table.insert(plans, 1, { act = "", at = 0, x = 0 })
table.insert(plans, 1, { act = "", at = 0, x = 1 })
table.insert(plans, 1, { act = "", at = 0, x = -1 })

-- Quantos passos até apanhar seguindo este plano (HORIZON = não apanha).
local function safeFor(d, i, plan, from)
	local c = clone(d)
	c.platforms = d.platforms
	local before = c.hero.hurts
	for k = 0, HORIZON - 1 do
		Dungeon.step(c, if plan then dodge(plan, from + k) else fight(c, i + k), STEP)
		table.clear(c.events)
		if c.hero.hurts > before then
			return k
		end
	end
	return HORIZON
end

local args = require("@lune/process").args
local mission, N = tonumber(args[1] or "") or 1, tonumber(args[2] or "") or 2
local total = 0
for n = 1, N do
	local save = Progress.new()
	local champion = args[3] == "campeao"
	save.level = 1 + 3 * (mission - (if champion then 0 else 1))
	local d = Dungeon.new(mission, save, n * 7919, { champion = champion })
	local plan, k, i, hurts, t = nil, 0, 0, 0, 0
	while not d.won and not d.lost do
		i += 1
		if i % EVERY == 0 or d.hero.state == "hurt" then
			if plan and safeFor(d, i, nil, 0) == HORIZON then
				plan = nil
			end
			if safeFor(d, i, plan, k) < HORIZON then
				local best, most = nil, -1
				for _, try in plans do
					local safe = safeFor(d, i, try, 0)
					if safe > most then
						best, most = try, safe
					end
					if safe == HORIZON then
						break
					end
				end
				plan, k = best, 0
			end
		end
		Dungeon.step(d, if plan then dodge(plan, k) else fight(d, i), STEP)
		k += 1
		t += STEP
		if d.hero.hurts > hurts then
			hurts = d.hero.hurts
			local who = ""
			for _, m in d.mobs do
				who ..= string.format(
					" %s:%s/%s dx=%.0f y=%.0f",
					m.kind,
					m.state,
					m.move,
					m.x - d.hero.x,
					m.y
				)
			end
			print(
				string.format(
					"  apanhou aos %.1f s, trecho %d, x=%.0f:%s; %d projéteis",
					t,
					d.area,
					d.hero.x,
					who,
					#d.shots
				)
			)
		end
		table.clear(d.events)
		assert(t < 900, "travou")
	end
	total += hurts
	print(
		string.format(
			"missão %d partida %d: %s em %.1f min, apanhou %d vez(es)",
			mission,
			n,
			if d.won then "venceu" else "perdeu",
			t / 60,
			hurts
		)
	)
end
print(string.format("média: %.1f por partida", total / N))
