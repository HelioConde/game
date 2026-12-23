--!strict
-- Teclado e mouse, controle e toque viram os mesmos quatro comandos.

local UserInputService = game:GetService("UserInputService")

local Controls = {
	attack = false,
	dodge = false,
	special = false,
	stick = Vector2.zero, -- direcional do toque
	pad = Vector2.zero,
}

local KEYS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.J] = "attack",
	[Enum.KeyCode.ButtonX] = "attack",
	[Enum.KeyCode.Return] = "attack",
	[Enum.KeyCode.Space] = "dodge",
	[Enum.KeyCode.K] = "dodge",
	[Enum.KeyCode.ButtonA] = "dodge",
	[Enum.KeyCode.E] = "special",
	[Enum.KeyCode.L] = "special",
	[Enum.KeyCode.ButtonY] = "special",
}

function Controls.press(action: string)
	(Controls :: any)[action] = true
end

function Controls.clear()
	Controls.attack = false
	Controls.dodge = false
	Controls.special = false
end

function Controls.start()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		local action = KEYS[input.KeyCode]
		if action then
			Controls.press(action)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			Controls.press("attack")
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			Controls.press("special")
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			local v = Vector2.new(input.Position.X, input.Position.Y)
			Controls.pad = if v.Magnitude > 0.2 then v else Vector2.zero
		end
	end)
end

-- x = direita, y = cima
function Controls.move(): Vector2
	local x, y = 0, 0
	local function down(a: Enum.KeyCode, b: Enum.KeyCode): number
		return if UserInputService:IsKeyDown(a) or UserInputService:IsKeyDown(b) then 1 else 0
	end
	x = down(Enum.KeyCode.D, Enum.KeyCode.Right) - down(Enum.KeyCode.A, Enum.KeyCode.Left)
	y = down(Enum.KeyCode.W, Enum.KeyCode.Up) - down(Enum.KeyCode.S, Enum.KeyCode.Down)
	local v = Vector2.new(x, y) + Controls.stick + Controls.pad
	return if v.Magnitude > 1 then v.Unit else v
end

return Controls
