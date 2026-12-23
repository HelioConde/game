--!strict
-- Nesta versão cada pessoa luta contra um bot no próprio aparelho, para o golpe
-- responder na hora. O servidor só garante que o avatar padrão não apareça.
-- Nada de valor é salvo. Quando houver PvP ou moedas, é aqui que Shared/Fight
-- deve rodar: o cliente manda só os botões e o servidor decide.

local Players = game:GetService("Players")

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

for _, player in Players:GetPlayers() do
	onPlayer(player)
end
Players.PlayerAdded:Connect(onPlayer)
