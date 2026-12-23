--!strict
-- A luta roda no aparelho de cada pessoa, para o golpe responder na hora. O
-- servidor cuida do progresso salvo (Systems/Saves) e impede o avatar padrão de
-- aparecer. Quando houver grupo online, troca ou placar, Shared/Dungeon deve
-- rodar aqui: o aparelho manda só os botões e o servidor decide.

local Players = game:GetService("Players")

local Saves = require(script.Systems.Saves)

Players.CharacterAutoLoads = false

local function onPlayer(player: Player)
	local function remove(character: Model)
		task.defer(character.Destroy, character)
	end
	if player.Character then
		remove(player.Character)
	end
	player.CharacterAdded:Connect(remove)
end

Saves.start()
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
Players.PlayerAdded:Connect(onPlayer)
