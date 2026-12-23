--!strict
-- Medições do jogo no painel do Roblox (AnalyticsService): onde as pessoas param,
-- quanto jogam e o que escolhem. Nenhum dado pessoal: só dificuldade, sala, nota,
-- tempo e ids do próprio jogo.
--
-- Medir nunca atrapalha: cada envio é protegido, falha em silêncio (um aviso só) e
-- nada aqui espera resposta. No Studio não envia nada.
--
-- Limites do Roblox: 3 campos por evento, textos em `customFields`, uns 120 envios
-- por minuto mais 20 por pessoa no servidor.

local RunService = game:GetService("RunService")

local Metrics = {}

-- O funil da primeira vez. Cada passo só acontece depois do anterior, porque o
-- Roblox conta passo pulado como feito. O último passo dado fica na ficha
-- (`funnel`), então quem volta outro dia continua de onde parou.
Metrics.FUNNEL = {
	"entrou",
	"comecou_a_1a_partida",
	"chegou_na_sala_2",
	"chegou_no_chefe",
	"venceu_e_abriu_o_bau",
	"jogou_de_novo_depois_de_vencer",
}
Metrics.DONE = #Metrics.FUNNEL -- ficha de quem já jogava antes das medições

type Funnel = { funnel: number }

local warned = false

local function guard(act: (AnalyticsService) -> ())
	if RunService:IsStudio() then
		return
	end
	local ok, problem = pcall(function()
		act(game:GetService("AnalyticsService"))
	end)
	if not ok and not warned then
		warned = true
		warn(`[Medir] sem enviar medições: {problem}`)
	end
end

local function fields(a: string?, b: string?, c: string?): any
	local keys = Enum.AnalyticsCustomFieldKeys
	return {
		[keys.CustomField01.Name] = a,
		[keys.CustomField02.Name] = b,
		[keys.CustomField03.Name] = c,
	}
end

local function custom(
	player: Player,
	name: string,
	value: number,
	a: string?,
	b: string?,
	c: string?
)
	guard(function(service)
		service:LogCustomEvent(player, name, value, fields(a, b, c))
	end)
end

-- Poucos valores diferentes, para o painel não juntar tudo em "outros".
local function level(mission: number): string
	return if mission > 10 then "11 ou mais" else tostring(mission)
end

-- Anota os passos do funil até `step`, um de cada vez. `profile` tem que ser a
-- ficha de verdade: com a provisória, quem já joga pareceria novo.
function Metrics.reach(player: Player, profile: Funnel, step: number)
	while profile.funnel < math.min(step, Metrics.DONE) do
		local now = profile.funnel + 1
		profile.funnel = now
		guard(function(service)
			service:LogOnboardingFunnelStepEvent(player, now, Metrics.FUNNEL[now])
		end)
	end
end

function Metrics.runStart(player: Player, mission: number, first: boolean)
	custom(player, "partida_inicio", 1, level(mission), if first then "primeira" else "outra")
end

function Metrics.room(player: Player, mission: number, room: number, rooms: number)
	custom(
		player,
		if room == rooms then "chegou_no_chefe" else "sala_alcancada",
		room,
		level(mission),
		`sala {room}`
	)
end

function Metrics.runEnd(
	player: Player,
	mission: number,
	won: boolean,
	room: number,
	letter: string,
	seconds: number
)
	custom(
		player,
		"partida_fim",
		math.floor(seconds),
		level(mission),
		if won then "vitoria" else `derrota na sala {room}`,
		letter
	)
end

-- Fechou o jogo no meio da luta: é aqui que se vê onde alguém desistiu.
function Metrics.quit(player: Player, mission: number, room: number, seconds: number)
	custom(player, "saiu_no_meio", math.floor(seconds), level(mission), `sala {room}`)
end

-- Coisas que acontecem uma vez na vida; `minutes` é o tempo desde que entrou.
function Metrics.first(player: Player, what: string, minutes: number)
	custom(player, `primeira_vez_{what}`, math.floor(minutes * 10) / 10)
end

function Metrics.claimed(player: Player, id: string)
	custom(player, "premio_recebido", 1, id)
end

function Metrics.sessionEnd(player: Player, minutes: number, runs: number)
	custom(
		player,
		"visita",
		math.floor(minutes * 10) / 10,
		if runs == 0
			then "nenhuma partida"
			elseif runs < 3 then "1 ou 2 partidas"
			elseif runs < 6 then "3 a 5 partidas"
			else "6 ou mais partidas"
	)
end

return Metrics
