--!strict
-- Conversa com o DataStore. Guarda { data = ficha, lock = { id, at } } em uma
-- chave por jogador.
--
-- A trava (lock) diz qual visita é dona da ficha. Sem ela, sair e entrar rápido em
-- outro servidor duplicaria itens ou perderia progresso.

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local Rules = require("./Rules")

type Lock = { id: string, at: number }
type Envelope = { data: any, lock: Lock? }

local Store = {
	STALE = 150, -- trava sem renovar há tanto tempo (s) é de servidor que caiu
	ATTEMPTS = 4,
}

-- nil quando não há DataStore (Studio sem acesso às APIs, lugar não publicado).
function Store.open(): DataStore?
	-- no Studio usa outro nome, para teste nunca mexer no progresso de verdade
	local name = if RunService:IsStudio() then "PerfisTeste" else "Perfis"
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(name)
	end)
	if ok then
		return result
	end
	warn(`[Salvar] sem DataStore: {result}`)
	return nil
end

-- UpdateAsync com novas tentativas (espera 1, 2, 4 s). false: todas falharam.
local function update(store: DataStore, userId: number, change: (Envelope?) -> Envelope?): boolean
	local pause = 1
	-- No Studio a falha quase sempre é "acesso às APIs desligado": insistir só faria
	-- a pessoa esperar.
	local attempts = if RunService:IsStudio() then 1 else Store.ATTEMPTS
	for attempt = 1, attempts do
		local ok, problem = pcall(function()
			store:UpdateAsync(`u_{userId}`, function(old: any)
				local new: any = change(old)
				if new == nil then
					return nil -- desiste sem gravar
				end
				-- jogador de teste do Studio tem id negativo, que não existe de verdade
				return new, if userId > 0 then { userId } else nil
			end)
		end)
		if ok then
			return true
		end
		warn(`[Salvar] tentativa {attempt}/{attempts} falhou: {problem}`)
		if attempt < attempts then
			task.wait(pause)
			pause *= 2
		end
	end
	return false
end

-- Pega a ficha e a trava ao mesmo tempo. Resultado:
--   "ok" + ficha · "busy": outra visita ainda é dona · "error": o DataStore falhou ·
--   "bad": a ficha existe, mas não dá para ler (não gravar por cima!)
function Store.load(store: DataStore, userId: number, lockId: string): (string, Rules.Profile?)
	local result: string, profile: Rules.Profile? = "error", nil
	local done = update(store, userId, function(old)
		result, profile = "bad", nil
		local data: Rules.Profile
		if old == nil then
			data = Rules.newProfile()
		else
			if type(old) ~= "table" then
				return nil
			end
			local lock = old.lock
			if lock and lock.id ~= lockId and os.time() - lock.at < Store.STALE then
				result = "busy"
				return nil
			end
			local migrated, reason = Rules.migrate(old.data)
			if not migrated then
				warn(`[Salvar] ficha de {userId} não foi aberta: {reason}`)
				return nil
			end
			data = migrated
		end
		result, profile = "ok", data
		return { data = data, lock = { id = lockId, at = os.time() } }
	end)
	if not done then
		return "error", nil
	end
	return result, profile
end

-- Grava e renova a trava; com `release`, solta. Resultado: "ok" | "error" |
-- "lost" (a ficha já é de outra visita: nada foi gravado).
-- `profile` precisa ser uma cópia: o jogo continua mudando a original.
function Store.save(
	store: DataStore,
	userId: number,
	lockId: string,
	profile: Rules.Profile,
	release: boolean
): string
	local mine = false
	local done = update(store, userId, function(old)
		local lock = old and old.lock
		mine = lock ~= nil and lock.id == lockId
		if not mine then
			return nil
		end
		return {
			data = profile,
			lock = if release then nil else { id = lockId, at = os.time() },
		}
	end)
	return if not done then "error" elseif mine then "ok" else "lost"
end

return Store
