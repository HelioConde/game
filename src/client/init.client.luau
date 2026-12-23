--!strict
if not game:IsLoaded() then
	game.Loaded:Wait()
end

-- Telas do próprio Roblox que cobririam as nossas: o chat abre em cima da ficha da
-- Lia, e a lista de jogadores, em cima do combo. As outras só servem para avatar.
local StarterGui = game:GetService("StarterGui")
for _, kind in
	{
		Enum.CoreGuiType.Chat,
		Enum.CoreGuiType.PlayerList,
		Enum.CoreGuiType.Backpack,
		Enum.CoreGuiType.Health,
		Enum.CoreGuiType.EmotesMenu,
	}
do
	StarterGui:SetCoreGuiEnabled(kind, false)
end

require(script.Controllers.Game).start()
