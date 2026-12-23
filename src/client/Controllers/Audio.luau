--!strict
-- Todo som do jogo passa por aqui. Os efeitos moram num arquivo só (efeitos.ogg), e
-- SoundMap diz em que trecho está cada um. Enquanto SoundIds estiver vazio, tocam os
-- sons que já vêm com o Roblox, e não há música.
--
-- Tudo está na mesma escala de cinco notas, então qualquer nota do combo combina com
-- qualquer ponto da música. `step` escolhe a nota: 1 = ré, 2 = mi, 3 = fá#, 4 = lá,
-- 5 = si, 6 = ré de cima...

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local SoundIds = require("./SoundIds")
local SoundMap = require("./SoundMap")

local Audio = {}

-- Som do Roblox usado enquanto o nosso não foi enviado. Só arquivos que existem na
-- pasta content/sounds da versão 0.751. `notes` toca em várias velocidades.
type Spare = { file: string, volume: number, notes: { number }, gap: number? }
local BEEP, STEP, BOOM, WATER, HOP =
	"volume_slider.ogg",
	"action_jump_land.mp3",
	"impact_explosion_03.mp3",
	"impact_water.mp3",
	"action_jump.mp3"

local function spare(file: string, volume: number, notes: { number }, gap: number?): Spare
	return { file = file, volume = volume, notes = notes, gap = gap }
end

type Effect = {
	spare: Spare,
	volume: number?,
	voices: number?, -- quantos ao mesmo tempo; o normal é 2
	gap: number?, -- não repete antes disto (s): dez acertos juntos não viram barulho,
	-- e o prêmio anunciado por duas telas toca uma vez só
	tuned: boolean?, -- tem nota: nunca varia a altura ao acaso
}
local EFFECTS: { [string]: Effect } = {
	-- Lia
	tom = { spare = spare(BEEP, 0.45, { 1 }), voices = 6, tuned = true },
	corda = { spare = spare(HOP, 0.2, { 2.3 }), voices = 4, tuned = true },
	corda_forte = { spare = spare(BOOM, 0.3, { 2.6 }), tuned = true },
	flecha = { spare = spare(STEP, 0.6, { 1.9 }), voices = 3, gap = 0.04 },
	flecha_forte = { spare = spare(BOOM, 0.35, { 1.7 }), gap = 0.05 },
	eco = { spare = spare(BEEP, 0.4, { 1.5 }), voices = 6, tuned = true },
	onda_vai = { spare = spare(WATER, 0.3, { 1.3 }), tuned = true },
	onda_volta = { spare = spare(WATER, 0.3, { 1.7 }), tuned = true },
	coro = { spare = spare(BEEP, 0.45, { 0.75 }), voices = 6, tuned = true },
	esquiva = { spare = spare(BEEP, 0.5, { 1, 1.5 }, 0.07), tuned = true },
	carregou = { spare = spare(BEEP, 0.5, { 1, 1.5 }, 0.07), tuned = true },
	corrida = { spare = spare(HOP, 0.25, { 1.6 }) },
	pulo = { spare = spare(HOP, 0.3, { 1.2 }) },
	queda = { spare = spare(STEP, 0.3, { 1.3 }), gap = 0.1 },
	chute = { spare = spare(STEP, 0.9, { 1.1 }), gap = 0.05 },
	dor = { spare = spare(BOOM, 0.35, { 1.5 }) },
	-- monstros
	geleca_dor = { spare = spare(WATER, 0.2, { 2.2 }), gap = 0.08 },
	geleca_morte = { spare = spare(WATER, 0.4, { 1.6 }), gap = 0.05 },
	cogumelo_dor = { spare = spare(STEP, 0.4, { 1.4 }), gap = 0.08 },
	cogumelo_morte = { spare = spare(WATER, 0.4, { 1.2 }), gap = 0.05 },
	guaxinim_dor = { spare = spare(STEP, 0.4, { 1.7 }), gap = 0.08 },
	guaxinim_morte = { spare = spare(WATER, 0.4, { 1.9 }), gap = 0.05 },
	chefe_dor = { spare = spare(STEP, 0.5, { 0.8 }), gap = 0.12 },
	chefe_morte = { spare = spare(BOOM, 0.6, { 0.9 }) },
	arremesso = { spare = spare(HOP, 0.2, { 1.8 }) },
	aviso = { spare = spare(BEEP, 0.6, { 0.7, 0.7 }, 0.09), gap = 0.1 },
	armadura = { spare = spare(BEEP, 0.6, { 0.7 }), gap = 0.2 },
	pancada = { spare = spare(BOOM, 0.45, { 1.2 }) },
	rugido = { spare = spare(BOOM, 0.5, { 0.8 }) },
	raizes = { spare = spare(BOOM, 0.4, { 1.4 }) },
	-- telas e prêmios
	bau = { spare = spare(BEEP, 0.5, { 1, 1.26, 1.5 }, 0.09), tuned = true },
	raridade = { spare = spare(BEEP, 0.6, { 1, 1.26, 1.5, 2 }, 0.08), tuned = true },
	equipar = { spare = spare(BEEP, 0.5, { 1, 1.5 }, 0.07) },
	nivel = { spare = spare(BEEP, 0.6, { 1, 1.26, 1.5, 2 }, 0.08), gap = 0.8, tuned = true },
	vitoria = {
		spare = spare(BEEP, 0.6, { 1, 1, 1.26, 1.5, 1.26, 2 }, 0.13),
		gap = 0.8,
		tuned = true,
	},
	derrota = { spare = spare(BEEP, 0.5, { 1.5, 1.26, 1 }, 0.2), tuned = true },
	caminho = { spare = spare(BEEP, 0.5, { 1, 1.26, 1.5 }, 0.09), gap = 0.8, tuned = true },
	cura = { spare = spare(BEEP, 0.45, { 1.5, 1.9 }, 0.1), tuned = true },
	clique = { spare = spare(BEEP, 0.4, { 1.5 }), tuned = true },
	voltar = { spare = spare(BEEP, 0.4, { 1 }), tuned = true },
}

-- Nomes antigos, ainda usados por outras telas.
local ALIAS: { [string]: string } = {
	shoot = "corda",
	hit = "flecha",
	heavy = "flecha_forte",
	kick = "chute",
	splat = "geleca_morte",
	jump = "pulo",
	good = "equipar",
	alert = "aviso",
	heal = "cura",
	open = "caminho",
	level = "nivel",
	win = "vitoria",
}

local MUSIC = { "entrada", "acampamento", "fase", "chefe" }
local FADE = 1.2 -- segundos de troca entre músicas

-- Volume real com o controle no máximo. A música fica uns 6 dB abaixo dos efeitos
-- quando os dois estão no valor inicial do menu (0,6 e 0,8).
local FULL_MUSIC, FULL_EFFECTS = 0.75, 1
local volumes = { musica = 0.6 * FULL_MUSIC, efeitos = 0.8 * FULL_EFFECTS }
-- Em semitons: ré mi fá# lá si. A mesma afinação das músicas.
local SCALE = { 0, 2, 4, 7, 9 }

type Voice = { sound: Sound, base: number } -- base: volume antes do ajuste do jogador
local voices: { [string]: { Voice } } = {}
local cursor: { [string]: number } = {}
local playedAt: { [string]: number } = {}
local tracks: { [string]: Sound } = {}
local fading: { [string]: Tween } = {}
local current: string? = nil

local ids: { [string]: string } = SoundIds :: any
local regions: { [string]: { number } } = SoundMap.effects
local loops: { [string]: { number } } = SoundMap.loops

-- Aceita "123" ou "rbxassetid://123"; vazio = não há.
local function asset(id: string?): string?
	local digits = if id then string.match(id, "%d+") else nil
	return if digits then `rbxassetid://{digits}` else nil
end

local function newSound(name: string, id: string, volume: number): Sound
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = id
	s.Volume = volume
	s.Parent = SoundService
	return s
end

local function speedOf(step: number): number
	local i = math.max(1, math.floor(step)) - 1
	return 2 ^ (SCALE[i % #SCALE + 1] / 12 + i // #SCALE)
end

local function play(s: Sound, from: number, speed: number)
	s.PlaybackSpeed = speed
	s.TimePosition = from
	s:Play()
end

-- Voz `at` do efeito. Cria só quando precisa.
local function voiceAt(
	name: string,
	at: number,
	id: string,
	base: number,
	region: { number }?
): Sound
	local list = voices[name] or {}
	voices[name] = list
	local v = list[at]
	if not v then
		local s = newSound(name, id, base * volumes.efeitos)
		if region then
			s.PlaybackRegionsEnabled = true
			s.PlaybackRegion = NumberRange.new(region[1], region[2])
		end
		v = { sound = s, base = base }
		list[at] = v
	end
	return v.sound
end

-- Vozes em rodízio: a nova usa a que tocou há mais tempo.
local function turn(name: string, count: number): number
	cursor[name] = (cursor[name] or 0) % count + 1
	return cursor[name]
end

local function playSpare(name: string, def: Effect, speed: number)
	local one = def.spare
	local count = math.max(#one.notes, def.voices or 1)
	for i, note in one.notes do
		local id = `rbxasset://sounds/{one.file}`
		local sound = voiceAt(name, turn(name, count), id, one.volume / 0.8)
		if i == 1 then
			play(sound, 0, note * speed)
		else
			task.delay((i - 1) * (one.gap or 0.1), play, sound, 0, note * speed)
		end
	end
end

-- Toca um efeito. `step` é a nota da escala (só para os que têm nota).
function Audio.play(name: string, step: number?)
	name = ALIAS[name] or name
	local def = EFFECTS[name]
	if not def then
		return
	end
	local now = os.clock()
	if def.gap and now - (playedAt[name] or -1) < def.gap then
		return
	end
	playedAt[name] = now
	-- som sem nota varia um pouco, para a repetição não cansar
	local speed = if def.tuned then speedOf(step or 1) else 0.94 + math.random() * 0.12

	local own, all = asset(SoundIds.avulsos[name]), asset(ids.efeitos)
	local base = def.volume or 1
	if own then
		play(voiceAt(name, turn(name, def.voices or 2), own, base), 0, speed)
	elseif all then
		local region = regions[name]
		local s = voiceAt(name, turn(name, def.voices or 2), all, base, region)
		play(s, region[1], speed)
	else
		playSpare(name, def, speed)
	end
end

local function fade(name: string, s: Sound, volume: number)
	local old = fading[name]
	if old then
		old:Cancel()
	end
	local tween = TweenService:Create(s, TweenInfo.new(FADE), { Volume = volume })
	fading[name] = tween
	tween:Play()
end

-- Troca a música com passagem suave: "entrada", "acampamento", "fase", "chefe" ou nil
-- para silêncio. Pode chamar todo quadro: só age quando muda.
function Audio.music(name: string?)
	if name == current then
		return
	end
	local before = current
	current = name
	local old = if before then tracks[before] else nil
	if before and old then
		fade(before, old, 0)
		task.delay(FADE, function()
			if current ~= before then
				old:Stop()
			end
		end)
	end
	local new = if name then tracks[name] else nil
	if name and new then
		new.Volume = 0
		play(new, loops[name][1], 1)
		fade(name, new, volumes.musica)
	end
end

-- Os dois volumes da tela de configuração, de 0 a 1. Pode chamar a cada movimento do
-- controle: vale na hora, inclusive para o que já está tocando.
function Audio.setVolumes(music: number, effects: number)
	volumes.musica = math.clamp(music, 0, 1) * FULL_MUSIC
	volumes.efeitos = math.clamp(effects, 0, 1) * FULL_EFFECTS
	local s = if current then tracks[current] else nil
	if current and s then
		local old = fading[current]
		if old then
			old:Cancel()
		end
		s.Volume = volumes.musica
	end
	for _, list in voices do
		for _, v in list do
			v.sound.Volume = v.base * volumes.efeitos
		end
	end
end

function Audio.start()
	for _, name in MUSIC do
		local id = asset(ids[name])
		if id then
			local s = newSound(`musica_{name}`, id, 0)
			local loop = loops[name]
			s.Looped = true
			-- a repetição pega só o miolo: a emenda fica exata
			s.PlaybackRegionsEnabled = true
			s.PlaybackRegion = NumberRange.new(loop[1], loop[2] + loop[1])
			s.LoopRegion = NumberRange.new(loop[1], loop[2])
			tracks[name] = s
		end
	end
	local all = asset(ids.efeitos)
	if all then
		voiceAt("tom", 1, all, 1, regions.tom) -- já vai carregando o arquivo
	end
end

Audio.EFFECTS = EFFECTS

return Audio
