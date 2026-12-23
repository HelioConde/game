--!strict
-- Todos os números que mudam a sensação do jogo ficam aqui.
-- Tempos em segundos, distâncias em studs, velocidades em studs/s.

export type Arrow = {
	kind: string, -- "arrow" | "strong"
	speed: number,
	reach: number, -- até onde voa: nunca acerta quem está fora da tela
	angle: number, -- desvio em graus em relação à mira
	high: number, -- altura extra de onde sai
}

export type Attack = {
	startup: number,
	active: number,
	recover: number,
	damage: number, -- por flecha
	kx: number, -- empurrão
	ky: number, -- para cima (+) ou para baixo (-)
	stun: number,
	freeze: number, -- pausa ao acertar (uma por golpe, nunca no chefe): só finalizador e especial
	heavy: boolean?, -- golpe pesado: interrompe até quem é resistente
	cast: number?, -- especial: mundo parado enquanto ela faz a pose; o dano sai depois
	pose: string,
	next: string?,
	arrows: { Arrow }?, -- sem flechas = golpe de perto
	range: number, -- só golpes de perto: alcance para a frente
	lunge: number, -- avanço durante o golpe; negativo = recuo
	ticks: number?, -- sem uso; Doll.luau ainda lê
	inv: boolean?, -- especial: invencível enquanto dura
}

export type MobDef = {
	hp: number,
	speed: number,
	damage: number,
	range: number, -- distância em que começa o golpe
	windup: number, -- aviso antes do golpe
	lunge: number, -- velocidade da investida
	strike: number, -- duração da investida
	reach: number, -- encostou a menos disto, levou
	rest: number,
	width: number,
	height: number,
	keep: number, -- distância que tenta manter
	leap: number, -- altura que alcança pulando em quem está no ar
	poise: number, -- golpes seguidos até ganhar armadura
	light: boolean, -- dá para agarrar e arremessar
	tough: boolean, -- flecha leve não interrompe o golpe dele
	shoots: boolean,
	xp: number,
}

local attacks: { [string]: Attack } = {
	-- Combo no chão: três flechas rápidas, duas juntas e a forte que derruba
	g1 = {
		startup = 0.09,
		active = 0.05,
		recover = 0.16,
		damage = 6,
		kx = 5,
		ky = 0,
		stun = 0.2,
		freeze = 0,
		pose = "shoot",
		next = "g2",
		arrows = { { kind = "arrow", speed = 72, reach = 30, angle = 0, high = 0 } },
		range = 0,
		lunge = 0,
	},
	g2 = {
		startup = 0.09,
		active = 0.05,
		recover = 0.16,
		damage = 6,
		kx = 5,
		ky = 0,
		stun = 0.2,
		freeze = 0,
		pose = "shoot",
		next = "g3",
		arrows = { { kind = "arrow", speed = 72, reach = 30, angle = 0, high = 0 } },
		range = 0,
		lunge = 0,
	},
	g3 = {
		startup = 0.09,
		active = 0.05,
		recover = 0.16,
		damage = 6,
		kx = 5,
		ky = 0,
		stun = 0.2,
		freeze = 0,
		pose = "shoot",
		next = "g4",
		arrows = { { kind = "arrow", speed = 72, reach = 30, angle = 0, high = 0 } },
		range = 0,
		lunge = 0,
	},
	g4 = {
		startup = 0.11,
		active = 0.05,
		recover = 0.18,
		damage = 5,
		kx = 6,
		ky = 0,
		stun = 0.22,
		freeze = 0,
		pose = "shoot",
		next = "g5",
		arrows = {
			{ kind = "arrow", speed = 72, reach = 30, angle = 0, high = 0.5 },
			{ kind = "arrow", speed = 72, reach = 30, angle = 0, high = -0.5 },
		},
		range = 0,
		lunge = 0,
	},
	g5 = {
		startup = 0.24,
		active = 0.06,
		recover = 0.32,
		damage = 17,
		kx = 26,
		ky = 20,
		stun = 0.8,
		freeze = 0.09,
		pose = "strong",
		arrows = { { kind = "strong", speed = 84, reach = 32, angle = 0, high = 0 } },
		range = 0,
		lunge = -5,
		heavy = true,
	},
	-- Monstro colado: o tiro vira chute que afasta
	kick = {
		startup = 0.12,
		active = 0.08,
		recover = 0.22,
		damage = 6,
		kx = 26,
		ky = 13,
		stun = 0.45,
		freeze = 0,
		pose = "kick",
		next = "g1",
		range = 4,
		lunge = 4,
		heavy = true,
	},
	-- No ar: tiros para baixo que seguram Lia um pouco (três por pulo)
	a1 = {
		startup = 0.07,
		active = 0.05,
		recover = 0.14,
		damage = 6,
		kx = 5,
		ky = 0,
		stun = 0.22,
		freeze = 0,
		pose = "shootDown",
		next = "a2",
		arrows = { { kind = "arrow", speed = 72, reach = 28, angle = 0, high = 0 } },
		range = 0,
		lunge = 0,
	},
	a2 = {
		startup = 0.07,
		active = 0.05,
		recover = 0.14,
		damage = 6,
		kx = 5,
		ky = 0,
		stun = 0.22,
		freeze = 0,
		pose = "shootDown",
		next = "a3",
		arrows = { { kind = "arrow", speed = 72, reach = 28, angle = 0, high = 0 } },
		range = 0,
		lunge = 0,
	},
	a3 = {
		startup = 0.07,
		active = 0.05,
		recover = 0.22,
		damage = 10,
		kx = 14,
		ky = 0,
		stun = 0.4,
		freeze = 0,
		pose = "shootDown",
		arrows = { { kind = "strong", speed = 72, reach = 28, angle = 0, high = 0 } },
		range = 0,
		lunge = 0,
	},
	-- Corrida + ataque: chute deslizante que joga para cima
	d1 = {
		startup = 0.05,
		active = 0.18,
		recover = 0.24,
		damage = 10,
		kx = 12,
		ky = 34,
		stun = 0.9,
		freeze = 0,
		pose = "kick",
		range = 4.5,
		lunge = 44,
		heavy = true,
	},
	-- Agarrão: arremessa para trás quem é leve; `thrown` é em quem ele esbarra
	grab = {
		startup = 0.14,
		active = 0.06,
		recover = 0.2,
		damage = 12,
		kx = 42,
		ky = 20,
		stun = 0.9,
		freeze = 0,
		pose = "grab",
		range = 4,
		lunge = 0,
		heavy = true,
	},
	thrown = {
		startup = 0,
		active = 0,
		recover = 0,
		damage = 9,
		kx = 14,
		ky = 12,
		stun = 0.6,
		freeze = 0,
		pose = "grab",
		range = 0,
		lunge = 0,
		heavy = true,
	},
	-- Especiais do Eco: gastam 1, 2 ou 3 barras; os números estão em REFRAIN, WAVE e CHORUS
	s1 = {
		startup = 0.05,
		active = 0.05,
		recover = 0.25,
		damage = 0,
		kx = 0,
		ky = 0,
		stun = 0,
		freeze = 0,
		pose = "refrain",
		range = 0,
		lunge = 0,
		inv = true,
		cast = 0.35,
	},
	s2 = {
		startup = 0.08,
		active = 0.05,
		recover = 0.3,
		damage = 0,
		kx = 0,
		ky = 0,
		stun = 0,
		freeze = 0,
		pose = "wave",
		range = 0,
		lunge = 0,
		inv = true,
		cast = 0.45,
	},
	s3 = {
		startup = 0.1,
		active = 0.05,
		recover = 0.4,
		damage = 0,
		kx = 0,
		ky = 0,
		stun = 0,
		freeze = 0,
		pose = "chorus",
		range = 0,
		lunge = 0,
		inv = true,
		cast = 0.6,
	},
}

local mobs: { [string]: MobDef } = {
	geleca = {
		hp = 34,
		speed = 11,
		damage = 12,
		range = 10,
		windup = 0.5,
		lunge = 36,
		strike = 0.3,
		reach = 2.8,
		rest = 1.6,
		width = 3,
		height = 3,
		keep = 6,
		leap = 9,
		poise = 7,
		light = true,
		tough = false,
		shoots = false,
		xp = 5,
	},
	cogumelo = {
		hp = 60,
		speed = 13,
		damage = 18,
		range = 12,
		windup = 0.6,
		lunge = 42,
		strike = 0.34,
		reach = 3,
		rest = 1.6,
		width = 3,
		height = 4.5,
		keep = 7,
		leap = 0,
		poise = 7,
		light = false,
		tough = true,
		shoots = false,
		xp = 8,
	},
	guaxinim = {
		hp = 40,
		speed = 9,
		damage = 13,
		range = 26,
		windup = 0.7,
		lunge = 0,
		strike = 0.18,
		reach = 0,
		rest = 2,
		width = 2.5,
		height = 4.5,
		keep = 17,
		leap = 0,
		poise = 8,
		light = true,
		tough = false,
		shoots = true,
		xp = 8,
	},
	chefe = {
		hp = 1900,
		speed = 8,
		damage = 30,
		range = 11,
		windup = 0.8,
		lunge = 0,
		strike = 0.7,
		reach = 13,
		rest = 1,
		width = 7,
		height = 9,
		keep = 6,
		leap = 0,
		poise = 0,
		light = false,
		tough = true,
		shoots = true,
		xp = 70,
	},
}

return {
	ATTACKS = attacks,
	MOBS = mobs,

	STEP = 1 / 60,
	GRAVITY = 105,
	GRAVITY_STUN = 62, -- monstro atingido cai mais devagar: dá tempo do combo aéreo
	RUN = 21,
	JUMP = 45,
	JUMP_2 = 38, -- o segundo pulo sobe um pouco menos
	CEILING = 21,

	DASH_TIME = 0.26,
	DASH_SPEED = 52,
	DASH_CD = 0.4,
	PERFECT_SLOW = 0.55,
	SLOW_SCALE = 0.35,
	BUFFER = 0.2, -- por quanto tempo um botão apertado cedo ainda vale

	BAR = 100, -- uma barra de mana
	BARS = 3,
	MANA_HIT = 5, -- por golpe comum que acerta; especial não devolve mana
	MANA_REGEN = 2,
	MANA_PERFECT = 40,

	HERO_HP = 100,
	HURT_STUN = 0.3,
	HURT_INV = 0.9,
	POTION_CHANCE = 0.16,
	POTION_HEAL = 15,

	SECOND_POWER = 1.16, -- dano na dificuldade 2: meio degrau, para não ser um paredão
	MAX_ATTACKERS = 2, -- quantos monstros investem ao mesmo tempo
	MAX_SHOOTERS = 1, -- e quantos atiram
	ARMOR_TIME = 1.5, -- depois de apanhar demais, avança sem cambalear
	CALM_TIME = 1.6, -- sem apanhar por este tempo, a conta zera

	CLIMB_DOWN = 6, -- atirador de plataforma desce se ela ficar este tempo embaixo sem acertar

	COMBO_TIME = 1.6,
	CHARGE_AFTER = 0.28, -- segurar o ataque por este tempo começa a carregar
	CHARGE_BAR = 0.4, -- tempo para carregar cada barra
	LIVES = 3,
	REVIVE_TIME = 1.5,
	SHOOT_WALK = 9, -- anda devagar enquanto atira: dá para recuar atirando
	AIR_SHOTS = 3, -- tiros até pousar; o pulo duplo não dá mais
	HOVER = 2.4, -- tempo no ar (a conta desce no chão) até os monstros irem buscar
	NOTICE = 30, -- a esta distância o monstro percebe a heroína
	SLIDE_BONUS = 1.8, -- chute deslizante saindo do meio do combo
	SLIDE_PAUSE = 0.12,
	AIR_AIM = -0.7, -- inclinação do tiro no ar quando não há alvo
	AIM = 0.46, -- mira automática leve: até uns 25 graus
	KICK_NEAR = 1.5, -- distância além do corpo do monstro em que o tiro vira chute
	-- DESLIGADO: os golpes da Lia estão sendo redesenhados (regra do dono)
	GRAB = false,
	GRAB_NEAR = 2.5, -- distância além do corpo do monstro para agarrar
	GRAB_TAP = 0.18, -- o ataque tem que vir até este tempo depois do toque para a frente
	ROOT_TIME = 1, -- preso pelas raízes do chefe

	-- Eco da Lia (protótipo). Tudo aqui é número para a árvore poder mudar depois.
	NOTES = {
		MAX = 5,
		TIME = 6, -- cada acerto renova
		TUNED = 3, -- notas da flecha seguinte a uma esquiva perfeita
		SIGHT = 26, -- até onde os especiais enxergam notas
	},
	-- Refrão: cada nota repete um dos últimos golpes que aquele monstro levou
	REFRAIN = { DELAY = 0.5, GAP = 0.12, POWER = 1.42, STUN = 0.25 },
	-- Vai e Volta: a onda vai até a parede e, na volta, recolhe as notas de todos à
	-- frente e entrega ao monstro mais perto da Lia
	WAVE = {
		OUT = 34,
		BACK = 24,
		SPEED = 72,
		TALL = 5, -- alcance do dano para cima e para baixo; as notas vêm de qualquer altura
		NOTES = 1, -- deixa em cada um na ida
		SPARE = 24, -- dano de cada nota que não cabe em quem recebe
		STUN = 0.4,
	},
	-- Coro: cada marcado solta uma onda; quem é pego por várias leva mais
	CHORUS = {
		RADIUS = 8,
		DAMAGE = 60,
		EXTRA = 0.5, -- a mais por onda de outro marcado
		MAX_EXTRA = 3,
		SOLO = 27, -- um marcado só: dano por nota
		STUN = 0.9,
		LIFT = 14,
		PAUSE = 0.15,
	},

	-- Modo campeão: os números que ele multiplica; os golpes novos estão em Dungeon
	CHAMPION = {
		UNLOCK = "A", -- nota mínima na mesma dificuldade
		HP = 1.7,
		-- aperta pelo ritmo e pelos golpes novos, não por dano: errar uma vez não mata
		POWER = 1.42, -- dano na dificuldade 1 (no lugar de Progress.mobPower)
		POWER_STEP = 0.21, -- a mais por dificuldade
		XP = 1.5,
		SPEED = 1.1,
		REST = 0.5,
		TRICK = 0.7, -- chance de o monstro usar o golpe novo
		BOSS_REST = 0.6,
		BOSS_CHAIN = 0.5, -- chance de emendar outro golpe sem descansar
		POTION = 0.1,
		BOSS_THINK = 0.6, -- segundos andando antes do próximo golpe de longe
		ATTACKERS = 3,
		SHOOTERS = 2,
		GAP = 0.3, -- tempo mínimo entre o aviso de um monstro e o do próximo
	},
}
