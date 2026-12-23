--!strict
-- Todos os números que mudam a sensação do jogo ficam aqui.
-- Tempos em segundos, distâncias em studs, velocidades em studs/s.

export type Attack = {
	startup: number, -- tempo até o golpe acertar
	active: number, -- janela em que ele acerta
	recover: number, -- tempo parado depois
	damage: number,
	range: number,
	height: number?, -- alcance vertical (só no 2D)
	lunge: number, -- avanço durante o golpe
	stun: number,
	freeze: number, -- "congelada" no impacto: é o que dá peso
	push: number?, -- empurrão (3D)
	launch: number?, -- arremesso (3D)
	ku: number?, -- empurrão para o lado (2D)
	kv: number?, -- empurrão para cima ou para baixo (2D)
	rip: boolean?, -- arranca o inimigo da parede
	next: string?, -- próximo golpe do combo
	pose: string,
}

local attacks: { [string]: Attack } = {
	-- 3D
	a1 = {
		startup = 0.07,
		active = 0.07,
		recover = 0.2,
		damage = 4,
		range = 6.5,
		lunge = 30,
		stun = 0.42,
		freeze = 0.05,
		push = 12,
		next = "a2",
		pose = "punchR",
	},
	a2 = {
		startup = 0.07,
		active = 0.07,
		recover = 0.2,
		damage = 4,
		range = 6.5,
		lunge = 30,
		stun = 0.42,
		freeze = 0.05,
		push = 12,
		next = "a3",
		pose = "punchL",
	},
	a3 = {
		startup = 0.09,
		active = 0.07,
		recover = 0.24,
		damage = 5,
		range = 6.5,
		lunge = 30,
		stun = 0.55,
		freeze = 0.07,
		push = 10,
		next = "a4",
		pose = "kick",
	},
	a4 = {
		startup = 0.2,
		active = 0.09,
		recover = 0.34,
		damage = 8,
		range = 7.5,
		lunge = 34,
		stun = 0.6,
		freeze = 0.14,
		launch = 38,
		pose = "heavy",
	},
	s3 = {
		startup = 0.16,
		active = 0.2,
		recover = 0.36,
		damage = 12,
		range = 7.5,
		lunge = 85,
		stun = 0.6,
		freeze = 0.2,
		launch = 72,
		pose = "heavy",
	},
	-- 2D, no chão
	w1 = {
		startup = 0.06,
		active = 0.07,
		recover = 0.18,
		damage = 3,
		range = 6.5,
		height = 5,
		lunge = 26,
		stun = 0.42,
		freeze = 0.05,
		ku = 10,
		kv = 0,
		next = "w2",
		pose = "punchR",
	},
	w2 = {
		startup = 0.06,
		active = 0.07,
		recover = 0.18,
		damage = 3,
		range = 6.5,
		height = 5,
		lunge = 26,
		stun = 0.42,
		freeze = 0.05,
		ku = 10,
		kv = 0,
		next = "w3",
		pose = "punchL",
	},
	w3 = {
		startup = 0.09,
		active = 0.08,
		recover = 0.3,
		damage = 5,
		range = 7,
		height = 7,
		lunge = 22,
		stun = 1.1,
		freeze = 0.1,
		ku = 5,
		kv = 40,
		next = "j1",
		pose = "upper",
	},
	-- 2D, no ar
	j1 = {
		startup = 0.05,
		active = 0.09,
		recover = 0.16,
		damage = 3,
		range = 7,
		height = 7,
		lunge = 20,
		stun = 0.8,
		freeze = 0.05,
		ku = 7,
		kv = 17,
		next = "j2",
		pose = "punchR",
	},
	j2 = {
		startup = 0.06,
		active = 0.09,
		recover = 0.16,
		damage = 3,
		range = 7,
		height = 7,
		lunge = 20,
		stun = 0.8,
		freeze = 0.05,
		ku = 7,
		kv = 17,
		next = "j3",
		pose = "kick",
	},
	j3 = {
		startup = 0.12,
		active = 0.1,
		recover = 0.28,
		damage = 7,
		range = 7.5,
		height = 8,
		lunge = 20,
		stun = 1,
		freeze = 0.15,
		ku = 18,
		kv = -75,
		pose = "slam",
	},
	ws = {
		startup = 0.14,
		active = 0.14,
		recover = 0.3,
		damage = 16,
		range = 9,
		height = 9,
		lunge = 40,
		stun = 1,
		freeze = 0.24,
		rip = true,
		pose = "heavy",
	},
}

return {
	ATTACKS = attacks,

	STEP = 1 / 60,
	WALL_TIME = 7, -- duração da luta em 2D
	TO_WALL = 0.6,
	TO_ARENA = 0.45,
	SPLAT_DAMAGE = 5,

	RUN_3D = 21,
	RUN_2D = 24,
	GRAVITY_3D = 40,
	GRAVITY_2D = 95,
	GRAVITY_STUN = 62,
	JUMP = 44,
	SUPER_JUMP = 50, -- pulo automático quando o combo vai para o ar
	KO_LAUNCH = 75,

	DODGE_TIME = 0.32,
	DODGE_INV = 0.25,
	DODGE_SPEED = 48,
	DODGE_CD = 0.55,
	PERFECT_SLOW = 0.6,
	PERFECT_STUN = 0.9,
	SLOW_SCALE = 0.35,

	BUFFER = 0.22, -- por quanto tempo um botão apertado cedo ainda vale

	METER_MAX = 100,
	METER_COST = 50,
	METER_HIT = 7,
	METER_HURT = 4,
	METER_PERFECT = 20,

	PLAYER_HP = 100,
	HEAL_ON_WIN = 30,

	-- Cada item do combo dá um pouco menos de dano e de atordoamento,
	-- para não existir combo infinito.
	COMBO_DECAY = 0.06,
	COMBO_MIN = 0.3,
}
