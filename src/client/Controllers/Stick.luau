--!strict
-- Direcional do toque: nasce onde o polegar encosta, na metade esquerda da tela.
-- Parado é só uma sombra, para não esconder a cena. Serve na luta e no acampamento.

local UserInputService = game:GetService("UserInputService")

local Controls = require("./Controls")
local Ui = require("./Ui")

export type Stick = { halo: Frame, drop: () -> () }

local Stick = {}

-- só um polegar por vez, mesmo que duas telas tenham direcional
local thumb: InputObject? = nil
local track: (InputObject) -> () = function() end
local drop: () -> () = function() end
local connected = false

local function connect()
	if connected then
		return
	end
	connected = true
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input == thumb then
			track(input)
		end
	end)
	-- no serviço, e não no quadro: vale mesmo se o dedo escorregar para fora
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input == thumb then
			drop()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		drop()
	end)
end

-- unit: a altura que mede os botões de toque.
function Stick.build(all: Ui.Box, unit: number): Stick
	connect()
	local zone = Ui.box(all, 0, all.h * 0.42, all.w * 0.42, all.h * 0.58)
	zone.frame.Active = true
	local size = 0.3 * unit
	local rest = UDim2.fromScale(0.34, 0.72)
	local base = Ui.box(zone, 0, 0, size, size, Ui.WHITE)
	base.frame.AnchorPoint = Ui.MID
	base.frame.Position = rest
	Ui.round(base.frame, 0.5)
	local knob = Ui.box(base, 0, 0, size * 0.42, size * 0.42, Ui.WHITE)
	knob.frame.AnchorPoint = Ui.MID
	knob.frame.Position = UDim2.fromScale(0.5, 0.5)
	Ui.round(knob.frame, 0.5)
	local halo = Ui.box(base, 0, 0, size, size, Ui.WHITE).frame
	Ui.round(halo, 0.5)
	halo.Visible = false

	local function fade(touched: boolean)
		base.frame.BackgroundTransparency = if touched then 0.75 else 0.9
		knob.frame.BackgroundTransparency = if touched then 0.3 else 0.75
	end
	fade(false)

	local center = Vector2.zero
	local held = false
	local function follow(input: InputObject)
		local at = Vector2.new(input.Position.X, input.Position.Y)
		local v = (at - center) / math.max(1, base.frame.AbsoluteSize.X / 2)
		if v.Magnitude > 1 then
			v = v.Unit
		end
		knob.frame.Position = UDim2.fromScale(0.5 + v.X * 0.4, 0.5 + v.Y * 0.4)
		Controls.stick(v.X, v.Y > 0.6)
	end
	local function letGo()
		if not held then
			return
		end
		held = false
		thumb = nil
		fade(false)
		base.frame.Position = rest
		knob.frame.Position = UDim2.fromScale(0.5, 0.5)
		Controls.stick(0, false)
	end
	zone.frame.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch and not thumb then
			thumb, track, drop, held = input, follow, letGo, true
			fade(true)
			center = Vector2.new(input.Position.X, input.Position.Y)
			local at = center - zone.frame.AbsolutePosition
			base.frame.Position = UDim2.fromOffset(at.X, at.Y)
			follow(input)
		end
	end)
	return { halo = halo, drop = letGo }
end

return Stick
