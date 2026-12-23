--!strict
-- Junta tudo: roda a luta em passos fixos, desenha e controla a sequência.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arena = require("./Arena")
local CameraRig = require("./CameraRig")
local Controls = require("./Controls")
local Doll = require("./Doll")
local Fx = require("./Fx")
local Hud = require("./Hud")

local Bot = require(ReplicatedStorage.Shared.Bot)
local Config = require(ReplicatedStorage.Shared.Config)
local Fight = require(ReplicatedStorage.Shared.Fight)
local Progress = require(ReplicatedStorage.Shared.Progress)

local Game = {}

local ME_COLOR = Color3.fromRGB(255, 200, 50)
local ME_DARK = Color3.fromRGB(48, 60, 130)
local FOES = {
	{
		name = "Zé Grafite",
		color = Color3.fromRGB(230, 70, 90),
		dark = Color3.fromRGB(90, 24, 50),
	},
	{ name = "Dona Cola", color = Color3.fromRGB(110, 215, 95), dark = Color3.fromRGB(26, 84, 60) },
	{
		name = "Mano Spray",
		color = Color3.fromRGB(90, 210, 240),
		dark = Color3.fromRGB(24, 66, 110),
	},
	{
		name = "Rasga-Papel",
		color = Color3.fromRGB(240, 130, 210),
		dark = Color3.fromRGB(96, 30, 96),
	},
	{
		name = "Rei do Álbum",
		color = Color3.fromRGB(245, 245, 245),
		dark = Color3.fromRGB(160, 110, 20),
	},
}

type Mode = "title" | "fight" | "won" | "lost" | "clear"

local mode: Mode = "title"
local modeT = 0
local mission = 1
local room = 1
local hero = Progress.newHero()
local battle = Progress.battle(1, 1)
local gained = 0 -- XP ganho nesta missão
local fight: Fight.Fight
local bot: Bot.Bot
local dolls: { Doll.Doll } = {}
local acc = 0
local clock = 0
local alert = 0

local function foeInfo()
	if battle.boss then
		return FOES[#FOES]
	end
	return FOES[(mission + room - 2) % (#FOES - 1) + 1]
end

local function newFight(hp: number, meter: number)
	battle = Progress.battle(mission, room)
	fight = Fight.new(hp, Progress.maxHp(hero), battle.hp)
	local me, foe = fight.fighters[1], fight.fighters[2]
	me.meter, me.power = meter, Progress.power(hero)
	foe.power, foe.speed, foe.telegraph = battle.power, battle.speed, battle.telegraph
	bot = Bot.new(battle.skill, math.random(1, 1000000))
	for _, d in dolls do
		Doll.destroy(d)
	end
	local info = foeInfo()
	dolls = {
		Doll.new(ME_COLOR, ME_DARK, 1),
		Doll.new(info.color, info.dark, if battle.boss then 1.35 else 1),
	}
	CameraRig.reset()
	Hud.names("VOCÊ", if battle.boss then `CHEFE: {info.name}` else info.name)
	Hud.stage(`{mission}-{room}`)
	Hud.hero(hero.level, hero.xp / Progress.need(hero))
end

local function setMode(new: Mode)
	mode = new
	modeT = 0
	Controls.clear()
end

local function startMission()
	room = 1
	gained = 0
	Arena.clearStickers()
	newFight(Progress.maxHp(hero), 0)
	Hud.hidePanel()
	Hud.callout(`MISSÃO {mission}`)
	setMode("fight")
end

local function tutorial(): string
	if mode ~= "fight" or mission > 1 or room > 2 then
		return ""
	end
	if fight.phase == "arena" then
		if fight.fighters[1].meter >= Config.METER_COST then
			return "Especial pronto: E, botão direito ou ESPECIAL"
		end
		return "Bata 4 vezes: o último golpe joga o inimigo na direção que você segurar"
	end
	return "Continue batendo: o 3º golpe joga para cima e o combo segue no ar"
end

local function pose(f: Fight.Fighter): Doll.Pose
	local p = Doll.pose()
	local wall = fight.phase == "wall"
	if f.state == "attack" and f.atk then
		local def = Config.ATTACKS[f.atk]
		local t = f.t - Fight.windup(f)
		local out = t >= def.startup * 0.6
		if def.pose == "punchR" then
			p.armR, p.armL, p.lean = if out then 1.6 else -1.3, 0.5, if out then -0.25 else 0.1
		elseif def.pose == "punchL" then
			p.armL, p.armR, p.lean = if out then 1.6 else -1.3, 0.5, if out then -0.25 else 0.1
		elseif def.pose == "kick" then
			p.legR, p.lean, p.armR, p.armL =
				if out then 1.7 else -0.7, if out then 0.35 else -0.1, -0.6, -0.6
		elseif def.pose == "upper" then
			p.armR, p.lean, p.hip =
				if out then 2.9 else -0.9, if out then 0.2 else -0.4, if out then 0.3 else -0.6
		elseif def.pose == "slam" then
			p.armR, p.armL, p.lean =
				if out then 0.9 else 3, if out then 0.9 else 3, if out then -0.7 else 0.3
		else
			p.armR, p.armL = if out then 1.6 else -1.8, if out then 1.6 else -1.8
			p.lean, p.legR, p.legL = if out then -0.4 else 0.35, 0.5, -0.6
		end
	elseif f.state == "dodge" then
		p.lean, p.hip, p.armR, p.armL, p.legR, p.legL = -0.9, -0.8, -1.4, -1.4, 0.9, -0.9
	elseif f.state == "stuck" or f.state == "ko" then
		p.spread, p.tilt = 1, 0.35
	elseif f.state == "stun" then
		p.lean, p.armR, p.armL, p.legR, p.legL = 0.5, 0.9, 1.3, 0.5, -0.2
		if f.air then
			p.lean = 1.1
		end
	elseif f.state == "launched" then
		p.lean, p.armR, p.armL, p.legR, p.legL = 1.2, 1.7, 1.5, 0.9, 0.5
	elseif f.state == "down" then
		p.lean, p.hip = 1.5, -1.6
	elseif wall and f.air then
		p.armR, p.armL, p.legR, p.legL = 2.2, -0.5, 0.8, -0.5
	elseif f.moving then
		local s = math.sin(clock * 17)
		p.armR, p.armL, p.legR, p.legL = s, -s, -s, s
		p.lean, p.hip = -0.2, math.abs(math.cos(clock * 17)) * 0.25
	else
		local s = math.sin(clock * 5 + f.id)
		p.armR, p.armL, p.hip, p.legR, p.legL =
			0.9 + s * 0.08, 0.6 - s * 0.08, -0.08 + s * 0.05, 0.15, -0.15
	end
	return p
end

-- Deixa o derrotado colado na parede como figurinha.
local function leaveSticker(id: number)
	local d = dolls[id]
	d.model.Name = "Figurinha"
	d.model:SetAttribute("Sticker", true)
	d.highlight.FillTransparency = 1
	-- apagada e colada mais fundo, para não atrapalhar as próximas lutas
	d.highlight.OutlineTransparency = 0.6
	local inward = Arena.wallCFrame(fight.wall, 0, 0, 0).ZVector * -0.22
	for _, limb in d.limbs do
		limb.part.Transparency = 0.6
		limb.part.CFrame += inward
	end
	d.model.Parent = Arena.folder(fight.wall)
	dolls[id] = nil
end

local function handle(e: Fight.Event)
	local at = Vector3.new(e.x, e.y, e.z)
	local mine = e.id == 1
	if e.kind == "hit" then
		local def = Config.ATTACKS[e.atk :: string]
		local big = def.freeze >= 0.1
		dolls[e.id].flash = 0.07
		Fx.spark(
			at,
			big,
			if mine then Color3.fromRGB(255, 90, 90) else Color3.fromRGB(255, 240, 120)
		)
		Fx.sound(if big then "heavy" else "hit")
		Hud.damage(at, e.amount, big)
		CameraRig.shake(if big then 1.3 else 0.35)
	elseif e.kind == "splat" then
		Fx.sound("splat")
		Fx.spark(at, true, Color3.new(1, 1, 1))
		CameraRig.shake(1.8)
		if mine then
			Hud.callout("TE COLARAM!", Color3.fromRGB(255, 110, 110))
		else
			Hud.callout("COLOU!")
		end
	elseif e.kind == "rip" then
		Fx.sound("splat")
		Hud.callout("RASGOU!")
	elseif e.kind == "peel" then
		Fx.sound("jump")
		Hud.callout("DESCOLOU!", Color3.new(1, 1, 1))
	elseif e.kind == "burst" then
		Fx.sound("heavy")
		Fx.spark(at, true, Color3.fromRGB(120, 220, 255))
		CameraRig.shake(1.2)
		Hud.callout("REVIRAVOLTA!", Color3.fromRGB(120, 220, 255))
	elseif e.kind == "perfect" then
		Fx.sound("perfect")
		if mine then
			Hud.callout("ESQUIVA PERFEITA!", Color3.fromRGB(120, 220, 255))
		end
	elseif e.kind == "telegraph" then
		alert = 0.3
		Fx.sound("alert")
	elseif e.kind == "bounce" or e.kind == "land" then
		CameraRig.shake(0.5)
	elseif e.kind == "jump" or e.kind == "dodge" then
		Fx.sound("jump")
	elseif e.kind == "swing" or e.kind == "special" then
		Fx.sound("swing")
	elseif e.kind == "ko" then
		Fx.sound("splat")
		Fx.spark(at, true, Color3.new(1, 1, 1))
		CameraRig.shake(2.2)
		if mine then
			setMode("lost")
			Hud.callout("VIROU FIGURINHA!", Color3.fromRGB(255, 110, 110))
		else
			gained += battle.xp
			local ups = Progress.gain(hero, battle.xp)
			Hud.hero(hero.level, hero.xp / Progress.need(hero))
			setMode("won")
			Fx.sound("win")
			Hud.callout(if ups > 0 then `NÍVEL {hero.level}!` else "COLADO!")
		end
	end
end

local function showLoss()
	Hud.panel(
		"VOCÊ VIROU FIGURINHA",
		`Faltavam {fight.fighters[2].hp} de vida para colar {foeInfo().name}\n+{gained} XP · você continua no nível {hero.level}`,
		"DE NOVO!"
	)
end

local function showClear()
	Hud.panel(
		`MISSÃO {mission} COMPLETA`,
		`+{gained} XP · Nível {hero.level}\nVida {Progress.maxHp(hero)} · Força {math.floor(
			Progress.power(hero) * 100
		)}%`,
		`MISSÃO {mission + 1}`
	)
end

local function simulate(dt: number)
	acc = math.min(acc + dt, 0.1)
	while acc >= Config.STEP do
		acc -= Config.STEP
		local me, foe = fight.fighters[1], fight.fighters[2]
		local input = Fight.noInput()
		if mode == "fight" then
			local move = Controls.move()
			input.mx, input.mz = CameraRig.toWorld(move.X, move.Y)
			input.side = move.X
			input.attack, input.dodge, input.special =
				Controls.attack, Controls.dodge, Controls.special
			Controls.clear()
		end
		-- no congelamento do impacto o bot também espera
		local botInput = if fight.freeze > 0
			then Fight.noInput()
			else Bot.think(bot, fight, foe, me, Config.STEP)
		Fight.step(fight, { input, botInput }, Config.STEP)
		for _, e in fight.events do
			handle(e)
		end
		table.clear(fight.events)
	end
end

local function draw(dt: number)
	local wall: number? = nil
	if fight.phase == "toWall" or fight.phase == "wall" or fight.phase == "over" then
		wall = fight.wall
	end
	local at: { Vector3 } = {}
	for i, f in fight.fighters do
		local x, y, z = Fight.drawPos(fight, f)
		at[i] = Vector3.new(x, y, z)
		local d = dolls[i]
		if d then
			local onWall = fight.phase == "wall"
				or fight.phase == "toWall" and (f.state == "stuck" or fight.phaseT > Config.TO_WALL * 0.6)
				or fight.phase == "over"
			local front = f.state == "stuck" or f.state == "ko"
			local dir = Vector3.new(f.dx, 0, f.dz)
			if front then
				dir = Arena.wallCFrame(fight.wall, 0, 0, 0).ZVector
			end
			if fight.phase == "over" and not front then
				-- quem venceu fica de pé, em 3D
				onWall = false
			end
			if front then
				d.flat = 1
			end
			Doll.draw(d, at[i], dir, pose(f), if onWall then 1 else 0, front, dt)
			if i == 2 and alert > 0 then
				d.highlight.FillColor = Color3.fromRGB(255, 60, 60)
				d.highlight.FillTransparency = 0.45
			else
				d.highlight.FillColor = Color3.new(1, 1, 1)
			end
		end
	end
	alert = math.max(0, alert - dt)
	Arena.update(CameraRig.update(at[1], at[2], wall, dt))

	local me, foe = fight.fighters[1], fight.fighters[2]
	Hud.update(
		{ me.hp / me.maxHp, foe.hp / foe.maxHp },
		me.meter / Config.METER_MAX,
		if fight.phase == "wall" then fight.wallTime else nil,
		foe.combo,
		dt
	)
	Hud.hint(tutorial())
end

local function frame(dt: number)
	clock += dt
	local before = modeT
	modeT += dt

	if mode == "title" then
		if Controls.attack or Controls.dodge then
			startMission()
		end
	elseif mode == "won" then
		if modeT >= 1.7 then
			if battle.boss then
				showClear()
				setMode("clear")
			else
				local me = fight.fighters[1]
				leaveSticker(2)
				room += 1
				newFight(math.min(Progress.maxHp(hero), me.hp + Config.HEAL_ON_WIN), me.meter)
				Hud.callout(if battle.boss then "CHEFE!" else `SALA {room}`)
				setMode("fight")
			end
		end
	elseif mode == "lost" or mode == "clear" then
		if mode == "lost" and before < 1.1 and modeT >= 1.1 then
			showLoss()
		end
		-- ignora o botão que você ainda estava apertando no fim da luta
		if modeT < (if mode == "lost" then 1.4 else 0.4) then
			Controls.clear()
		elseif Controls.attack then
			if mode == "clear" then
				mission += 1
			end
			startMission()
		end
	end

	if mode ~= "title" then
		simulate(dt)
	end
	draw(dt)
end

function Game.start()
	Fx.start()
	Arena.build()
	Hud.start()
	Controls.start()
	newFight(Config.PLAYER_HP, 0)
	Hud.panel(
		"COLADO",
		"Jogue o inimigo na parede e a luta vira 2D!\nWASD anda · Clique bate · Espaço esquiva e pula · E especial",
		"LUTAR"
	)
	RunService:BindToRenderStep("Colado", Enum.RenderPriority.Camera.Value + 1, frame)
end

return Game
