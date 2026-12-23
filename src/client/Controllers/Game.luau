--!strict
-- Junta tudo: avança a masmorra em passos fixos, desenha e cuida das telas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Audio = require("./Audio")
local Banner = require("./Banner")
local Camp = require("./Camp")
local CampBar = require("./CampBar")
local CameraRig = require("./CameraRig")
local Controls = require("./Controls")
local Doll = require("./Doll")
local Echo = require("./Echo")
local Entry = require("./Entry")
local Fx = require("./Fx")
local Gate = require("./Gate")
local Guide = require("./Guide")
local Hud = require("./Hud")
local Menu = require("./Menu")
local Night = require("./Night")
local Result = require("./Result")
local Reward = require("./Reward")
local SaveClient = require("./SaveClient")
local Ui = require("./Ui")
local Wardrobe = require("./Wardrobe")
local World = require("./World")

local Config = require(ReplicatedStorage.Shared.Config)
local Dungeon = require(ReplicatedStorage.Shared.Dungeon)
local Loot = require(ReplicatedStorage.Shared.Loot)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Outfits = require(ReplicatedStorage.Shared.Outfits)
local Progress = require(ReplicatedStorage.Shared.Progress)
local Rank = require(ReplicatedStorage.Shared.Rank)
local Stage = require(ReplicatedStorage.Shared.Stage)
local Titles = require(ReplicatedStorage.Shared.Titles)

local Game = {}

local RED = Color3.fromRGB(255, 90, 80)
local CYAN = Color3.fromRGB(120, 220, 255)
local TEAL = Color3.fromRGB(34, 132, 154)

local SHOTS: { [string]: { size: Vector3, color: Color3 } } = {
	arrow = { size = Vector3.new(1.5, 0.3, 0.3), color = Color3.fromRGB(230, 255, 255) },
	strong = { size = Vector3.new(2.2, 0.5, 0.5), color = Color3.fromRGB(255, 232, 150) },
	stone = { size = Vector3.new(1.1, 1.1, 1.1), color = Color3.fromRGB(255, 120, 90) },
	fruit = { size = Vector3.new(2, 2, 2), color = Color3.fromRGB(255, 70, 70) },
}

type Mode = "entry" | "camp" | "play" | "over"

local mode: Mode = "entry"
local modeT = 0
local panelShown = false
local holding = false -- faixa "pronto" na tela: a luta ainda não começou
local bannerShown, bannerDone = false, false -- faixa "Missão completa"
local dealt = 0 -- dano somado da partida
local mission = 1
local save = Progress.new()
local d: Dungeon.Dungeon
local hero: Doll.Doll
local mobs: { [number]: Doll.Doll } = {}
local extras: { [number]: Part } = {} -- projéteis e poções, por id
local roots: Part
local acc = 0
local clock = 0
local banked = 0 -- XP desta tentativa já guardado
local rank = Rank.new()
local run = Missions.newRun(1) -- contagem para os desafios
local bag = Loot.newBag()
local drops: { Loot.Item } = {}
local gained = 0 -- XP que o servidor confirmou nesta partida

-- Progresso: o servidor decide. Aqui o XP e a troca de armadura aparecem na hora e
-- depois são trocados pelo que o servidor confirmou.
local LOAD_LIMIT, CONFIRM_LIMIT = 40, 6 -- segundos de espera antes de seguir sem ele
local profile: SaveClient.Profile? = nil -- a última ficha que chegou
local applied: SaveClient.Profile? = nil
local unanswered = 0 -- trocas de armadura ainda sem resposta
local runsBefore = 0
local bestBefore: number? = nil -- recorde antes desta partida
local sentGear: { [string]: number } = {}
local sentLook: { [string]: number } = {}

-- Vida e força = nível + armadura equipada (o visual nunca conta).
local function heroHp(): number
	return Progress.maxHp(save) + Loot.stats(bag).hp
end

local function heroPower(): number
	return Progress.power(save) + Loot.stats(bag).power
end

local function clearScene()
	for id, doll in mobs do
		Doll.destroy(doll)
		mobs[id] = nil
	end
	for id, part in extras do
		part:Destroy()
		extras[id] = nil
	end
end

local function levelBar(): { level: number, progress: number }
	return { level = save.level, progress = save.xp / Progress.need(save) }
end
local startBar = levelBar()

local function begin()
	clearScene()
	d = Dungeon.new(mission, save, math.random(1, 1000000))
	local h = d.hero
	h.maxHp, h.power = heroHp(), heroPower()
	h.hp = h.maxHp
	h.mana = math.min(Config.BAR * Config.BARS, h.mana + Loot.stats(bag).mana)
	banked, gained = 0, 0
	drops = {}
	dealt = 0
	rank = Rank.new()
	run = Missions.newRun(mission)
	startBar = levelBar()
	panelShown = false
	acc = 0
	CameraRig.reset(d.hero.x)
	Controls.clear()
end

-- Manda ao servidor só o que mudou na roupa.
local function syncGear()
	for slot, uid in bag.equipped do
		if sentGear[slot] ~= uid then
			sentGear[slot] = uid
			unanswered += 1
			SaveClient.equip(uid)
		end
	end
	for slot, uid in bag.look do
		if sentLook[slot] ~= uid then
			sentLook[slot] = uid
			unanswered += 1
			SaveClient.setLook(slot, uid)
		end
	end
	for slot in table.clone(sentLook) do
		if bag.look[slot] == nil then
			sentLook[slot] = nil
			unanswered += 1
			SaveClient.setLook(slot, nil)
		end
	end
end

local function dress()
	Doll.dress(hero, Wardrobe.outfit(bag, "lia"))
end

-- Troca o progresso local pelo do servidor, nunca no meio da luta nem com a tela
-- de armadura aberta.
local function applyProfile()
	local p = profile
	if not p or p == applied or mode == "play" or unanswered > 0 then
		return
	end
	if Wardrobe.isOpen() or Reward.isOpen() then
		return
	end
	local first = applied == nil or applied.status ~= p.status
	applied = p
	save.level, save.xp = p.level, p.xp
	bag = p.bag
	sentGear, sentLook = table.clone(bag.equipped), table.clone(bag.look)
	if first and mode ~= "over" then
		mission = p.mission
	end
	dress()
end

local function confirmed(): boolean
	return profile ~= nil and profile.runs > runsBefore
end

local function setMode(new: Mode)
	mode = new
	modeT = 0
	panelShown = false
	bannerShown, bannerDone = false, false
	Controls.clear()
end

-- O XP entra na hora: perder também faz a personagem crescer.
local function bank()
	local fresh = d.xp - banked
	if fresh <= 0 then
		return
	end
	banked = d.xp
	if Progress.gain(save, fresh) > 0 then
		local h = d.hero
		local before = h.maxHp
		h.maxHp, h.power = heroHp(), heroPower()
		if h.state ~= "dead" then
			h.hp = math.min(h.maxHp, h.hp + (h.maxHp - before) + math.floor(h.maxHp * 0.3))
		end
		Fx.levelUp(Vector3.new(h.x, h.y, 0))
		Hud.callout(`NÍVEL {save.level}!`, CYAN)
	end
end

local function finish()
	runsBefore = if profile then profile.runs else 0
	local old = if profile then profile.records[tostring(mission)] else nil
	bestBefore = if old then old.time else nil
	run.time, run.maxCombo = d.time, d.hero.maxCombo
	SaveClient.runEnd({
		won = d.won,
		area = d.area,
		kills = d.kills,
		letter = Rank.letter(rank),
	}, run)
	setMode("over")
end

local echoed = 0 -- monstro cujo próximo golpe é uma repetição
local chorus = 0 -- quantas vozes já soaram: cada uma num tom

local function handle(e: Dungeon.Event)
	local at = Vector3.new(e.x, e.y, 0)
	if e.kind == "hit" then
		dealt += e.amount
		local big = e.tag == "big"
		local doll = mobs[e.id]
		if doll then
			Doll.flash(doll)
			Fx.sound(doll.kind .. "_dor")
		end
		-- o golpe repetido avisa antes e chega como um golpe comum: aqui ganha a cor dele
		Hud.damage(at, e.amount, if echoed == e.id then "echo" else e.tag)
		echoed = 0
		CameraRig.shake(if big then 0.7 else 0.15)
	elseif e.kind == "impact" then
		Fx.hit(e.tag, at, e.amount)
	elseif e.kind == "armor" then
		-- parou de sentir as flechas: hora de esquivar
		Fx.spark(at, true, RED)
		Fx.sound("armadura")
	elseif e.kind == "note" then
		Echo.note(e.amount)
	elseif e.kind == "echo" then
		Echo.pulse(at, tonumber(e.tag) or 1)
		echoed = e.id
	elseif e.kind == "chorus" then
		chorus += 1
		Echo.chorus(at, e.amount, chorus)
		CameraRig.shake(0.5)
	elseif e.kind == "notice" then
		Hud.notice(e.id)
	elseif e.kind == "kill" then
		Fx.death(at, e.tag)
	elseif e.kind == "hurt" then
		Doll.flash(hero)
		Fx.spark(at, true, RED)
		Fx.sound("dor")
		Hud.damage(at, e.amount, "hurt")
		CameraRig.shake(1)
	elseif e.kind == "heal" then
		Fx.heal(at)
		Hud.damage(at, e.amount, "heal")
	elseif e.kind == "perfect" then
		Fx.sound("esquiva")
		Hud.callout("ESQUIVA PERFEITA!", CYAN)
	elseif e.kind == "warn" then
		Fx.sound("alert")
	elseif e.kind == "slam" then
		Fx.sound("pancada")
		Fx.wave(e.x, e.y, 10, 3, Color3.fromRGB(230, 190, 130))
		CameraRig.shake(1.2)
	elseif e.kind == "roots" then
		Fx.sound("raizes")
		local x0 = (d.area - 1) * Stage.WIDTH
		for i = 0, 15 do
			Fx.wave(x0 + 2.5 + i * 5, 0, 1.4, 4 + (i % 3), Color3.fromRGB(190, 120, 60))
		end
		CameraRig.shake(1.4)
	elseif e.kind == "roar" then
		Fx.sound("rugido")
		CameraRig.shake(2)
		Hud.callout("O CHEFE CHAMOU REFORÇO!", RED)
	elseif e.kind == "boss" then
		Hud.callout(string.upper(Stage.boss), RED)
		Audio.music("chefe")
		Fx.sound("rugido")
	elseif e.kind == "area" then
		SaveClient.room(e.amount)
		Hud.callout(Stage.rooms[e.amount].name)
	elseif e.kind == "open" then
		Fx.open(Vector3.new(d.hero.x, d.hero.y, 0), d.area * Stage.WIDTH)
		Hud.callout("CAMINHO LIVRE!")
	elseif e.kind == "charged" then
		Fx.sound("carregou")
		Fx.spark(at, false, CYAN)
	elseif e.kind == "skill" then
		Echo.pluck(at)
		CameraRig.shake(0.4 * e.amount)
	elseif e.kind == "swing" then
		Fx.shot(e.tag)
	elseif e.kind == "shoot" then
		Fx.sound("arremesso")
	elseif e.kind == "jump" then
		Fx.sound("pulo")
	elseif e.kind == "dash" then
		Fx.sound("corrida")
	elseif e.kind == "dead" then
		CameraRig.shake(1.5)
		if d.hero.lives > 0 then
			Hud.callout(
				if d.hero.lives == 1 then "ÚLTIMA VIDA!" else `RESTAM {d.hero.lives} VIDAS`,
				RED
			)
		end
	elseif e.kind == "revive" then
		Fx.heal(at)
	elseif e.kind == "won" then
		bank()
		finish()
		Audio.music(nil)
		Fx.sound("win")
	elseif e.kind == "lost" then
		bank()
		finish()
		Audio.music(nil)
		Fx.sound("derrota")
	end
end

local function nextMission(): number
	return math.min(mission + 1, if profile then profile.mission else mission)
end

local guided = false
local LESSONS = { "andar", "atirar", "pular", "esquivar", "carregar" }
local VETERAN = 3 -- deste nível em diante a pessoa já sabe jogar

local function play()
	Gate.close()
	Result.close()
	CampBar.close()
	World.show("masmorra")
	Audio.music("fase")
	CameraRig.focus()
	CameraRig.portrait(false)
	begin()
	setMode("play")
	Hud.setVisible(true)
	SaveClient.runStart(mission)
	holding = true
	Banner.ready(mission, function()
		holding = false
		Controls.clear()
		Hud.callout(Stage.rooms[1].name)
	end)
	if not guided then
		guided = true
		local done: { [string]: boolean } = {}
		for _, id in LESSONS do
			done[id] = save.level >= VETERAN
		end
		Guide.start(done)
	end
end

local afterWardrobe: () -> () = function() end

-- Coleção e Títulos, na tela Personagem.
local function refreshAlbum()
	local collection = SaveClient.collection()
	if not collection then
		return
	end
	Wardrobe.album({ collection = collection, titles = SaveClient.titles() }, {
		collect = function(set)
			unanswered += 1
			SaveClient.collect(set)
		end,
		title = function(id)
			unanswered += 1
			SaveClient.setTitle(id)
		end,
	})
end

-- `back`: para onde voltar ao fechar.
local function openWardrobe(back: () -> ())
	Gate.close()
	Result.close()
	CampBar.close()
	afterWardrobe = back
	refreshAlbum()
	Wardrobe.open(bag, "lia", save)
	local at, high, lift = Wardrobe.framing()
	CameraRig.portrait(true, at, high, lift)
end

local function row(c: Missions.Challenge, claimed: boolean): Ui.Mission
	local piece = if c.item then Outfits.PIECES[c.item] else nil
	return {
		text = c.text,
		progress = `{math.min(c.progress, c.goal)}/{c.goal}`,
		done = c.ready,
		claimed = claimed,
		reward = if piece then `+{c.xp} XP e {piece.name}` else `+{c.xp} XP`,
	}
end

local openGate: () -> ()
local openMenu: () -> ()

-- Acampamento: a Lia anda de um lado para o outro entre as partidas.
local WALK = 14
local campX, campDir, campMoving = Camp.START, 1, false
local campChallenges: { Missions.Challenge } = {}

local function titleName(): string?
	return if profile and profile.titles.shown then Titles.name(profile.titles.shown) else nil
end

local function showCampBar()
	campChallenges = if profile then SaveClient.missions(mission) else {}
	local rows: { Ui.Mission } = {}
	for _, c in campChallenges do
		table.insert(rows, row(c, false))
	end
	local function bag_()
		openWardrobe(showCampBar)
	end
	CampBar.open({
		name = Players.LocalPlayer.DisplayName,
		title = titleName(),
		level = save.level,
		place = Stage.name,
		missions = rows,
	}, {
		character = bag_,
		bag = bag_,
		menu = function()
			openMenu()
		end,
		play = function()
			CampBar.close()
			openGate()
		end,
		claim = function(index)
			local c = campChallenges[index]
			if c and c.ready then
				unanswered += 1
				SaveClient.claim(c.id)
			end
		end,
	})
end

local function openCamp()
	Entry.close()
	Gate.close()
	Result.close()
	clearScene()
	Hud.setVisible(false)
	Hud.freeze(nil)
	roots.Transparency = 1
	World.show("acampamento")
	Audio.music("acampamento")
	CameraRig.focus()
	CameraRig.portrait(false)
	CameraRig.reset(campX)
	setMode("camp")
	showCampBar()
end

local function openEntry()
	local loading = applied == nil and clock < LOAD_LIMIT
	Entry.open({
		loading = loading,
		level = if applied then save.level else nil,
		name = Players.LocalPlayer.DisplayName,
		title = titleName(),
		note = if applied == nil and not loading then "Jogando sem salvar" else nil,
	}, {
		start = openCamp,
	})
end

function openGate()
	local function rowsFor(difficulty: number): { Ui.Mission }
		local rows: { Ui.Mission } = {}
		if profile then
			for _, c in SaveClient.missions(difficulty) do
				table.insert(rows, row(c, false))
			end
		end
		return rows
	end
	Gate.open({
		unlocked = if profile then profile.mission else 1,
		selected = mission,
		records = (if profile then profile.records else {}) :: any,
		missions = rowsFor(mission),
		missionsFor = rowsFor,
		character = "lia",
	}, {
		play = function(difficulty)
			mission = difficulty
			play()
		end,
		gear = function()
			openWardrobe(openGate)
		end,
		back = function()
			Gate.close()
			showCampBar()
		end,
	})
end

-- Configurações desta visita. TODO: guardar no servidor.
local settings: Menu.Settings = { music = 0.6, effects = 0.8, zoom = 0.55, shake = 1 }

local function closeMenu()
	Menu.close()
	Controls.clear()
end

function openMenu()
	if Menu.isOpen() or mode == "over" or holding or Gate.isOpen() then
		return
	end
	Menu.open({ settings = settings }, {
		resume = closeMenu,
		camp = if mode == "play"
			then function()
				-- sair no meio conta como derrota: o XP ganho até aqui fica
				closeMenu()
				finish()
				openCamp()
			end
			else nil,
		change = function(new)
			settings = new
			CameraRig.settings(new.zoom, new.shake)
			Audio.setVolumes(new.music, new.effects)
		end,
	})
end

-- Os desafios mostrados no resultado ficam os mesmos até sair dele, mesmo que o
-- servidor já tenha trocado os recebidos por novos.
local shownChallenges: { Missions.Challenge } = {}
local claims: { [string]: boolean } = {} -- pedidos; true = servidor confirmou

local function challengeRows(): { Ui.Mission }
	local rows: { Ui.Mission } = {}
	for _, c in shownChallenges do
		table.insert(rows, row(c, claims[c.id] == true))
	end
	return rows
end

local function confirmClaims()
	local waiting: { [string]: boolean } = {}
	for _, c in SaveClient.missions(mission) do
		waiting[c.id] = c.ready
	end
	for id in claims do
		if not waiting[id] then
			claims[id] = true
		end
	end
	Result.setMissions(challengeRows())
end

local result: () -> ()
function result()
	local note: string? = nil
	if not confirmed() then
		note = "Sem resposta do servidor: esta partida pode não ser salva"
	elseif profile and profile.status ~= "salvo" then
		note = "Atenção: o progresso não está sendo salvo agora"
	end
	local bossLeft: number? = nil
	for _, m in d.mobs do
		if m.kind == "chefe" and not d.won then
			bossLeft = m.hp / m.maxHp * 100
		end
	end
	local record = confirmed()
		and profile ~= nil
		and profile.record.time
		and not profile.record.first
	local titles: { string } = {}
	if confirmed() and profile then
		for _, id in profile.newTitles do
			table.insert(titles, Titles.name(id) or id)
		end
	end
	local at, high, lift = Result.framing()
	CameraRig.portrait(true, at, high, lift)
	Result.open({
		won = d.won,
		letter = Rank.letter(rank),
		time = d.time,
		best = bestBefore,
		record = d.won and record,
		combo = d.hero.maxCombo,
		damage = dealt,
		hurts = d.hero.hurts,
		drops = drops :: any,
		titles = titles,
		character = "lia",
		xp = if confirmed() then gained else d.xp,
		from = startBar,
		to = levelBar(),
		missions = challengeRows(),
		main = if d.won then `Dificuldade {nextMission()}` else "De novo!",
		bossLeft = bossLeft,
		reached = if d.won then nil else Stage.rooms[d.area].name,
		note = note,
	}, {
		main = function()
			if d.won then
				mission = nextMission()
			end
			play()
		end,
		gear = function()
			openWardrobe(result)
		end,
		back = function()
			if d.won then
				mission = nextMission()
			end
			openCamp()
		end,
		claim = function(index)
			local c = shownChallenges[index]
			if c and claims[c.id] == nil then
				claims[c.id] = false
				unanswered += 1
				SaveClient.claim(c.id)
			end
		end,
	})
end

-- Quantas peças faltam no conjunto mais perto de completar entre as que caíram.
local function closestSet(): (number, string)
	local best, name = math.huge, ""
	for _, item in drops do
		for set, ids in Outfits.SETS do
			local pieces: { any } = {}
			local has = false
			for slot, id in ids do
				table.insert(pieces, { id = id, slot = slot })
				has = has or id == item.piece
			end
			local missing = Loot.missing(bag, pieces)
			if has and missing < best then
				best, name = missing, set
			end
		end
	end
	return if best == math.huge then 0 else best, name
end

-- Fim de partida: baú (se venceu) e depois o resultado.
local function showEnd()
	if confirmed() and profile then
		gained, drops = profile.gained, profile.drops
	end
	shownChallenges = if profile then SaveClient.missions(mission) else {}
	table.clear(claims)
	if not d.won or #drops == 0 then
		result()
		return
	end
	local missing, set = closestSet()
	Reward.open(drops, {
		missing = missing,
		set = set,
		character = "lia",
		better = function(item)
			return Loot.better(bag, item)
		end,
		equip = function(item)
			Loot.equip(bag, item.uid)
			syncGear()
			dress()
		end,
	}, function()
		Controls.clear()
		result()
	end)
end

local lastInput = Dungeon.noInput()
local function simulate(dt: number)
	acc = math.min(acc + dt, 0.1)
	while acc >= Config.STEP do
		acc -= Config.STEP
		lastInput = if mode == "play" then Controls.read() else Dungeon.noInput()
		local frozen = d.freeze > 0 -- congelado não conta para a nota
		Dungeon.step(d, lastInput, Config.STEP)
		for _, e in d.events do
			Rank.event(rank, e.kind, e.tag, d.hero.combo)
			Missions.event(run, e.kind, e.tag)
			handle(e)
		end
		table.clear(d.events)
		if mode == "play" then
			Rank.update(rank, Config.STEP, not frozen and not d.open and Dungeon.living(d) > 0)
		end
		bank()
	end
end

local seen: { [number]: boolean } = {}

local function extra(id: number, size: Vector3, color: Color3): Part
	seen[id] = true
	local known: Part? = extras[id]
	if known then
		return known
	end
	local part = Fx.block(size, color)
	part.Parent = Workspace
	extras[id] = part
	return part
end

local ARROW_Y, LIFT_FADE = 2.6, 10 -- altura do tiro nas regras; distância até igualar
local firstX: { [number]: number } = {}
local muzzleLift = 0

local function liftOf(s: Dungeon.Shot): number
	local from = firstX[s.id] or s.x
	firstX[s.id] = from
	return if s.friendly then muzzleLift * math.max(0, 1 - math.abs(s.x - from) / LIFT_FADE) else 0
end

local function drawExtras()
	table.clear(seen)
	for _, s in d.shots do
		local look = SHOTS[s.kind] or SHOTS.arrow
		local part = extra(s.id, look.size, look.color)
		-- as regras soltam a flecha mais baixo que a mão do arco: aqui ela sai da mão e
		-- desce até a altura de verdade nos primeiros studs
		if s.kind == "wave" then
			continue -- quem desenha a onda é o Echo
		end
		local lift = liftOf(s)
		part.CFrame = CFrame.new(s.x, s.y + lift, 1.5) * CFrame.Angles(0, 0, math.atan2(s.vy, s.vx))
	end
	for _, p in d.potions do
		local part = extra(p.id, Vector3.new(1.4, 1.8, 1.2), Color3.fromRGB(255, 80, 120))
		part.CFrame = CFrame.new(p.x, p.y + 1.2 + math.sin(clock * 5) * 0.2, 1.5)
	end
	for id, part in extras do
		if not seen[id] then
			part:Destroy()
			extras[id] = nil
			firstX[id] = nil
		end
	end
end

local avoid: { number } = {}

local function draw(dt: number)
	local h = d.hero
	local def = if h.atk then Config.ATTACKS[h.atk] else nil
	Doll.update(hero, {
		x = h.x,
		y = h.y,
		dir = h.dir,
		state = h.state,
		t = h.t,
		dur = if def then def.startup + def.active + def.recover else 0.3,
		atk = h.atk,
		move = "",
		air = h.air,
		moving = h.moving,
		hp = h.hp / h.maxHp,
		charge = if h.state == "charge" then h.charge else 0,
		blink = h.inv > 0 and h.state == "idle",
		aim = h.aim,
		mood = if mode == "over" and d.won then "vitoria" else nil,
	}, dt)

	table.clear(seen)
	local danger = false
	for _, m in d.mobs do
		seen[m.id] = true
		local doll = mobs[m.id]
		if not doll then
			doll = Doll.new(m.kind)
			mobs[m.id] = doll
		end
		danger = danger or m.state == "windup" and m.move == "roots"
		Doll.update(doll, {
			x = m.x,
			y = m.y,
			dir = m.dir,
			state = m.state,
			t = m.t,
			dur = m.dur,
			atk = nil,
			move = m.move,
			air = m.air,
			moving = m.moving,
			hp = m.hp / m.maxHp,
			charge = 0,
			blink = false,
		}, dt)
	end
	for id, doll in mobs do
		if not seen[id] then
			Doll.destroy(doll)
			mobs[id] = nil
		end
	end
	drawExtras()
	Echo.update(d, dt, liftOf)

	-- aviso das raízes: o chão inteiro pisca antes
	roots.Transparency = if danger then 0.35 + 0.35 * math.sin(clock * 24) else 1
	roots.CFrame = CFrame.new((d.area - 0.5) * Stage.WIDTH, 0.3, 2.5)

	-- a câmera só mostra a fase atual; a próxima aparece quando o caminho abre
	local left = (d.area - 1) * Stage.WIDTH
	local right = if d.open then Dungeon.LENGTH else d.area * Stage.WIDTH
	local camX = CameraRig.update(h.x, h.y, left, right, dt)
	-- a camada da frente do cenário some perto de quem importa na luta
	table.clear(avoid)
	table.insert(avoid, h.x)
	for _, m in d.mobs do
		table.insert(avoid, m.x)
	end
	for _, s in d.shots do
		if not s.friendly then
			table.insert(avoid, s.x)
		end
	end
	World.update(camX, dt, avoid)
	Hud.update(d, save, dt)
	Hud.rank(Rank.letter(rank), Rank.progress(rank))
	-- especial: o mundo para e a tela fica na cor da Lia
	Hud.freeze(if mode == "play" and d.freezeKind == "skill" then TEAL else nil)
end

-- Entrada e acampamento: só a Lia e o cenário, sem masmorra.
local function drawIdle(x: number, dir: number, moving: boolean, dt: number)
	Doll.update(hero, {
		x = x,
		y = 0,
		dir = dir,
		state = "idle",
		t = 0,
		dur = 0.3,
		atk = nil,
		move = "",
		air = false,
		moving = moving,
		hp = 1,
		charge = 0,
		blink = false,
		aim = 0,
		mood = "calmo",
	}, dt)
	World.update(CameraRig.update(x, 0, 0, Camp.LENGTH, dt), dt)
end

local function campFrame(dt: number)
	local inp = Controls.read()
	local free = CampBar.isOpen() and not Menu.isOpen()
	campMoving = free and math.abs(inp.x) > 0.2
	if campMoving then
		campDir = if inp.x < 0 then -1 else 1
		campX = math.clamp(campX + inp.x * WALK * dt, Camp.LEFT, Camp.RIGHT)
	end
	drawIdle(campX, campDir, campMoving, dt)
	if free then
		CampBar.update(campX, dt)
	end
end

local wardrobeWasOpen = false

-- Desenha a cena de agora, sem fazer o tempo do jogo andar.
local function still(dt: number)
	Controls.clear()
	if mode == "camp" then
		drawIdle(campX, campDir, false, dt)
	else
		draw(dt)
	end
end

local function frame(dt: number)
	clock += dt
	if Wardrobe.isOpen() then
		wardrobeWasOpen = true
		still(dt)
		return
	end
	if wardrobeWasOpen then
		wardrobeWasOpen = false
		CameraRig.portrait(false)
		Controls.clear()
		afterWardrobe()
	end
	if Reward.isOpen() or Menu.isOpen() then
		still(dt)
		return
	end
	local known = applied
	applyProfile()
	if applied ~= known then
		if Gate.isOpen() then
			openGate()
		elseif Result.isOpen() then
			confirmClaims()
		elseif CampBar.isOpen() then
			showCampBar()
		elseif Entry.isOpen() then
			openEntry()
		end
	end
	if mode == "entry" then
		if applied == nil and clock >= LOAD_LIMIT and clock - dt < LOAD_LIMIT then
			openEntry() -- o servidor não respondeu: deixa entrar mesmo assim
		end
		Controls.clear()
		drawIdle(Night.X, 1, false, dt)
		Entry.update(dt)
		return
	elseif mode == "camp" then
		campFrame(dt)
		return
	end
	modeT += dt
	if holding then
		Controls.clear()
		draw(dt)
		return
	end
	simulate(dt)
	if mode == "play" then
		Guide.update(d, lastInput, dt)
	elseif mode == "over" then
		if d.won and not bannerShown and modeT > 0.8 then
			bannerShown = true
			Banner.complete(function()
				bannerDone = true
			end)
		end
		local ready = bannerDone or not d.won and modeT > 1.3
		if not panelShown and ready and (confirmed() or modeT > CONFIRM_LIMIT) then
			panelShown = true
			modeT = 1.3
			showEnd()
		end
		Controls.clear() -- daqui para a frente quem lê os botões são as telas
	end
	draw(dt)
end

function Game.start()
	Fx.start()
	Echo.start()
	World.build()
	Hud.start()
	Controls.start()
	hero = Doll.new("heroi")
	Wardrobe.start(function(outfit)
		Doll.dress(hero, outfit)
		syncGear()
	end)
	SaveClient.start(function(new)
		profile = new
		unanswered = math.max(0, unanswered - 1)
		if Wardrobe.isOpen() then
			refreshAlbum()
		end
	end)
	roots = Fx.block(Vector3.new(Stage.WIDTH - 2, 0.6, 1), RED)
	roots.Transparency = 1
	roots.Parent = Workspace
	begin()
	dress()
	muzzleLift = Outfits.body(Outfits.new("lia")).muzzle - ARROW_Y
	Gate.prepare()
	Result.prepare()
	Banner.prepare()
	Hud.onMenu(openMenu)
	Hud.setVisible(false)
	World.show("entrada")
	Audio.music("entrada")
	World.mirror(hero.model)
	CameraRig.focus(Night.X, Night.Y, Night.HEIGHT, true)
	openEntry()
	UserInputService.InputChanged:Connect(function(input, used)
		if not used and input.UserInputType == Enum.UserInputType.MouseWheel then
			CameraRig.scroll(input.Position.Z)
		end
	end)
	RunService:BindToRenderStep("Aventura", Enum.RenderPriority.Camera.Value + 1, frame)
end

return Game
