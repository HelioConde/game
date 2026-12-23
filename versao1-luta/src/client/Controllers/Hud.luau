--!strict
-- Tela mínima: vidas, barra, aviso grande, dica e resultado.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Controls = require("./Controls")

local Hud = {}

local WHITE = Color3.new(1, 1, 1)
local INK = Color3.fromRGB(28, 24, 40)
local YELLOW = Color3.fromRGB(255, 214, 64)
local TITLE = Enum.Font.FredokaOne

type Bar = { fill: Frame, trail: Frame, name: TextLabel, shown: number }

local gui: ScreenGui
local bars: { Bar } = {}
local meterFill: Frame
local meterText: TextLabel
local timer: TextLabel
local callout: TextLabel
local calloutTween: Tween?
local hint: TextLabel
local combo: TextLabel
local panel: Frame
local panelTitle: TextLabel
local panelBody: TextLabel
local panelButton: TextLabel
local dodgeLabel: TextLabel?
local xpFill: Frame
local xpText: TextLabel
local stage = ""

local function frame(parent: Instance, pos: UDim2, size: UDim2, color: Color3): Frame
	local f = Instance.new("Frame")
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function round(parent: Instance, scale: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(scale, 0)
	c.Parent = parent
end

local function label(
	parent: Instance,
	pos: UDim2,
	size: UDim2,
	text: string,
	color: Color3
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = TITLE
	l.Text = text
	l.TextScaled = true
	l.TextColor3 = color
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = 2
	stroke.Parent = l
	l.Parent = parent
	return l
end

local function bar(right: boolean): Bar
	local x = if right then 0.58 else 0.03
	local back = frame(gui, UDim2.fromScale(x, 0.09), UDim2.fromScale(0.39, 0.045), INK)
	round(back, 0.4)
	local trail = frame(back, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), WHITE)
	round(trail, 0.4)
	local fill = frame(
		back,
		UDim2.fromScale(0, 0),
		UDim2.fromScale(1, 1),
		if right then Color3.fromRGB(255, 92, 92) else Color3.fromRGB(80, 220, 120)
	)
	round(fill, 0.4)
	if right then
		for _, f in { trail, fill } do
			f.AnchorPoint = Vector2.new(1, 0)
			f.Position = UDim2.fromScale(1, 0)
		end
	end
	local name = label(gui, UDim2.fromScale(x, 0.035), UDim2.fromScale(0.39, 0.05), "", WHITE)
	name.TextXAlignment = if right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
	return { fill = fill, trail = trail, name = name, shown = 1 }
end

local function touchControls()
	local base = frame(gui, UDim2.fromScale(0.04, 0.55), UDim2.fromScale(0.36, 0.36), WHITE)
	base.BackgroundTransparency = 0.82
	base.Active = true
	base.SizeConstraint = Enum.SizeConstraint.RelativeYY
	round(base, 0.5)
	local knob = frame(base, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.4, 0.4), WHITE)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.BackgroundTransparency = 0.4
	round(knob, 0.5)

	local held: InputObject? = nil
	local function track(input: InputObject)
		local radius = base.AbsoluteSize.X / 2
		local center = base.AbsolutePosition + base.AbsoluteSize / 2
		local v = (Vector2.new(input.Position.X, input.Position.Y) - center) / math.max(1, radius)
		if v.Magnitude > 1 then
			v = v.Unit
		end
		Controls.stick = if v.Magnitude > 0.2 then Vector2.new(v.X, -v.Y) else Vector2.zero
		knob.Position = UDim2.fromScale(0.5 + v.X * 0.4, 0.5 + v.Y * 0.4)
	end
	base.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch then
			held = input
			track(input)
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input == held then
			track(input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input == held then
			held = nil
			Controls.stick = Vector2.zero
			knob.Position = UDim2.fromScale(0.5, 0.5)
		end
	end)

	local function button(
		x: number,
		y: number,
		size: number,
		text: string,
		action: string,
		color: Color3
	): TextLabel
		local b = frame(gui, UDim2.fromScale(x, y), UDim2.fromScale(size, size), color)
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.SizeConstraint = Enum.SizeConstraint.RelativeYY
		b.BackgroundTransparency = 0.25
		b.Active = true
		round(b, 0.5)
		local l = label(b, UDim2.fromScale(0.1, 0.34), UDim2.fromScale(0.8, 0.32), text, WHITE)
		b.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch then
				Controls.press(action)
				b.BackgroundTransparency = 0
				task.delay(0.1, function()
					b.BackgroundTransparency = 0.25
				end)
			end
		end)
		return l
	end
	button(0.88, 0.76, 0.27, "BATER", "attack", Color3.fromRGB(240, 80, 80))
	dodgeLabel = button(0.73, 0.86, 0.2, "ESQUIVA", "dodge", Color3.fromRGB(70, 140, 240))
	button(0.8, 0.53, 0.19, "ESPECIAL", "special", Color3.fromRGB(235, 170, 30))
end

function Hud.start()
	gui = Instance.new("ScreenGui")
	gui.Name = "Colado"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false

	bars = { bar(false), bar(true) }
	local meter = frame(gui, UDim2.fromScale(0.03, 0.145), UDim2.fromScale(0.25, 0.022), INK)
	round(meter, 0.5)
	meterFill = frame(meter, UDim2.fromScale(0, 0), UDim2.fromScale(0, 1), YELLOW)
	round(meterFill, 0.5)
	meterText = label(gui, UDim2.fromScale(0.03, 0.172), UDim2.fromScale(0.3, 0.035), "", YELLOW)
	meterText.TextXAlignment = Enum.TextXAlignment.Left

	local xp = frame(gui, UDim2.fromScale(0.3, 0.145), UDim2.fromScale(0.12, 0.022), INK)
	round(xp, 0.5)
	xpFill = frame(xp, UDim2.fromScale(0, 0), UDim2.fromScale(0, 1), Color3.fromRGB(110, 190, 255))
	round(xpFill, 0.5)
	xpText = label(gui, UDim2.fromScale(0.3, 0.172), UDim2.fromScale(0.12, 0.035), "", WHITE)

	timer = label(gui, UDim2.fromScale(0.44, 0.04), UDim2.fromScale(0.12, 0.13), "", WHITE)
	callout = label(gui, UDim2.fromScale(0.5, 0.3), UDim2.fromScale(0.7, 0.16), "", YELLOW)
	callout.AnchorPoint = Vector2.new(0.5, 0.5)
	callout.Visible = false
	combo = label(gui, UDim2.fromScale(0.03, 0.24), UDim2.fromScale(0.25, 0.08), "", WHITE)
	combo.TextXAlignment = Enum.TextXAlignment.Left
	hint = label(gui, UDim2.fromScale(0.15, 0.93), UDim2.fromScale(0.7, 0.045), "", WHITE)

	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		touchControls()
		hint.Position = UDim2.fromScale(0.2, 0.2)
		hint.Size = UDim2.fromScale(0.6, 0.05)
	end

	panel = frame(gui, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.62, 0.56), INK)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.BackgroundTransparency = 0.12
	panel.Active = true
	round(panel, 0.06)
	panelTitle = label(panel, UDim2.fromScale(0.05, 0.07), UDim2.fromScale(0.9, 0.24), "", YELLOW)
	panelBody = label(panel, UDim2.fromScale(0.06, 0.35), UDim2.fromScale(0.88, 0.32), "", WHITE)
	local back = frame(
		panel,
		UDim2.fromScale(0.2, 0.74),
		UDim2.fromScale(0.6, 0.19),
		Color3.fromRGB(240, 80, 80)
	)
	round(back, 0.4)
	panelButton = label(back, UDim2.fromScale(0.05, 0.18), UDim2.fromScale(0.9, 0.64), "", WHITE)
	panel.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			Controls.press("attack")
		end
	end)
	panel.Visible = false

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function Hud.panel(title: string, body: string, button: string)
	panelTitle.Text = title
	panelBody.Text = body
	panelButton.Text = button
	panel.Visible = true
	callout.Visible = false
end

function Hud.hidePanel()
	panel.Visible = false
end

function Hud.names(me: string, foe: string)
	bars[1].name.Text = me
	bars[2].name.Text = foe
	bars[1].shown = 0
	bars[2].shown = 0
end

function Hud.stage(text: string)
	stage = text
end

function Hud.hero(level: number, xp: number)
	xpFill.Size = UDim2.fromScale(math.clamp(xp, 0, 1), 1)
	xpText.Text = `NÍVEL {level}`
end

function Hud.callout(text: string, color: Color3?)
	if calloutTween then
		calloutTween:Cancel()
	end
	callout.Text = text
	callout.TextColor3 = color or YELLOW
	callout.Visible = true
	callout.Size = UDim2.fromScale(1, 0.26)
	local info = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local tween = TweenService:Create(callout, info, { Size = UDim2.fromScale(0.7, 0.16) })
	calloutTween = tween
	tween:Play()
	task.delay(0.9, function()
		if calloutTween == tween then
			callout.Visible = false
		end
	end)
end

function Hud.hint(text: string)
	hint.Text = text
end

function Hud.damage(at: Vector3, amount: number, big: boolean)
	local point, visible = Workspace.CurrentCamera:WorldToViewportPoint(at)
	if not visible then
		return
	end
	local size = if big then 0.09 else 0.055
	local pos = UDim2.fromOffset(point.X + math.random(-24, 24), point.Y - 20)
	local l = label(
		gui,
		pos,
		UDim2.fromScale(size * 1.6, size),
		tostring(amount),
		if big then YELLOW else WHITE
	)
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	local info = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService
		:Create(l, info, { Position = pos + UDim2.fromScale(0, -0.12), TextTransparency = 0.6 })
		:Play()
	task.delay(0.55, l.Destroy, l)
end

function Hud.update(hp: { number }, meter: number, wallTime: number?, hits: number, dt: number)
	for i, b in bars do
		b.fill.Size = UDim2.fromScale(math.clamp(hp[i], 0, 1), 1)
		-- o rastro branco mostra quanto o último combo tirou
		b.shown = if b.shown < hp[i]
			then hp[i]
			else b.shown + (hp[i] - b.shown) * (1 - math.exp(-3 * dt))
		b.trail.Size = UDim2.fromScale(math.clamp(b.shown, 0, 1), 1)
	end
	meterFill.Size = UDim2.fromScale(math.clamp(meter, 0, 1), 1)
	meterText.Text = if meter >= 0.5 then "ESPECIAL PRONTO" else ""
	timer.Text = if wallTime then tostring(math.max(0, math.ceil(wallTime))) else stage
	timer.TextColor3 = if wallTime then YELLOW else WHITE
	combo.Text = if hits >= 2 then `{hits} GOLPES` else ""
	if dodgeLabel then
		dodgeLabel.Text = if wallTime then "PULO" else "ESQUIVA"
	end
end

return Hud
