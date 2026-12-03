--!strict
-- Primitivas UI reutilizables del sistema visual Obsidian para NyxAnimations.

local Theme = require(script.Parent.Parent.Theme)

export type ButtonOptions = {
	name: string,
	text: string,
	width: number?,
	height: number?,
	textSize: number?,
	pill: boolean?,
	circle: boolean?,
	primary: boolean?,
	active: boolean?,
	disabled: boolean?,
	layoutOrder: number?,
	maxWidth: number?,
	onClick: (() -> ())?,
}

export type IconKind = "clip" | "save" | "rig"

export type IconButtonOptions = {
	name: string,
	icon: IconKind,
	text: string?,
	height: number?,
	textSize: number?,
	pill: boolean?,
	primary: boolean?,
	active: boolean?,
	disabled: boolean?,
	layoutOrder: number?,
	onClick: (() -> ())?,
}

export type IconButtonHandle = {
	button: TextButton,
	setActive: (active: boolean) -> (),
	setPrimary: (primary: boolean) -> (),
	setDisabled: (disabled: boolean) -> (),
	setText: (text: string?) -> (),
	destroy: () -> (),
}

export type ButtonHandle = {
	button: TextButton,
	setActive: (active: boolean) -> (),
	setDisabled: (disabled: boolean) -> (),
	setText: (text: string) -> (),
	destroy: () -> (),
}

export type InputOptions = {
	name: string,
	text: string?,
	placeholder: string?,
	width: number?,
	height: number?,
	textSize: number?,
	layoutOrder: number?,
	onTextChanged: ((text: string) -> ())?,
	onFocusLost: ((text: string, enterPressed: boolean) -> ())?,
}

export type InputHandle = {
	container: Frame,
	box: TextBox,
	setText: (text: string) -> (),
	destroy: () -> (),
}

local Components = {}

function Components.addCorner(parent: Instance, radius: number | UDim): UICorner
	local corner = Instance.new("UICorner")
	if typeof(radius) == "UDim" then
		corner.CornerRadius = radius
	else
		corner.CornerRadius = UDim.new(0, radius)
	end
	corner.Parent = parent
	return corner
end

function Components.addStroke(parent: Instance, color: Color3?, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Theme.Border
	stroke.Thickness = thickness or 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

function Components.addPadding(parent: Instance, top: number, right: number, bottom: number, left: number): UIPadding
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingRight = UDim.new(0, right)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.PaddingLeft = UDim.new(0, left)
	padding.Parent = parent
	return padding
end

function Components.createHairline(name: string, vertical: boolean, layoutOrder: number?): Frame
	local line = Instance.new("Frame")
	line.Name = name
	line.BackgroundColor3 = Theme.Border
	line.BorderSizePixel = 0
	if vertical then
		line.Size = UDim2.new(0, 1, 1, 0)
	else
		line.Size = UDim2.new(1, 0, 0, 1)
	end
	if layoutOrder ~= nil then
		line.LayoutOrder = layoutOrder
	end
	return line
end

function Components.createLabel(
	name: string,
	text: string,
	textSize: number,
	color: Color3,
	layoutOrder: number?
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.TextSize = textSize
	label.TextColor3 = color
	label.Font = Theme.Font
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.TextTruncate = Enum.TextTruncate.AtEnd
	if layoutOrder ~= nil then
		label.LayoutOrder = layoutOrder
	end
	return label
end

function Components.createButton(opts: ButtonOptions): ButtonHandle
	local height = opts.height or 26
	local button = Instance.new("TextButton")
	button.Name = opts.name
	button.Text = opts.text
	button.TextSize = opts.textSize or 12
	button.Font = Theme.Font
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	if opts.layoutOrder ~= nil then
		button.LayoutOrder = opts.layoutOrder
	end

	if opts.circle then
		button.Size = UDim2.fromOffset(height, height)
		Components.addCorner(button, UDim.new(1, 0))
	elseif opts.width ~= nil then
		button.Size = UDim2.fromOffset(opts.width, height)
		Components.addCorner(button, if opts.pill then UDim.new(1, 0) else Theme.RadiusMedium)
	else
		button.AutomaticSize = Enum.AutomaticSize.X
		button.Size = UDim2.fromOffset(0, height)
		Components.addPadding(button, 0, 10, 0, 10)
		Components.addCorner(button, if opts.pill then UDim.new(1, 0) else Theme.RadiusMedium)
	end

	if opts.maxWidth ~= nil then
		button.TextTruncate = Enum.TextTruncate.AtEnd
		local constraint = Instance.new("UISizeConstraint")
		constraint.MaxSize = Vector2.new(opts.maxWidth, height)
		constraint.Parent = button
	end

	local stroke = Components.addStroke(button, Theme.Border, 1)

	local isPrimary = opts.primary == true
	local isActive = opts.active == true
	local isDisabled = opts.disabled == true
	local isHovered = false
	local isPressed = false

	local function refreshVisuals()
		if isDisabled then
			button.BackgroundColor3 = Theme.Panel
			button.TextColor3 = Theme.TextMuted
			button.BackgroundTransparency = 0.25
			button.TextTransparency = 0.45
			stroke.Color = Theme.Border
			stroke.Transparency = 0.5
			return
		end

		button.BackgroundTransparency = 0
		button.TextTransparency = 0
		stroke.Transparency = 0

		if isPrimary or isActive then
			button.TextColor3 = Theme.AccentText
			if isPressed then
				button.BackgroundColor3 = Theme.AccentMuted
				stroke.Color = Theme.AccentMuted
			elseif isHovered then
				button.BackgroundColor3 = Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.12)
				stroke.Color = Theme.Accent
			else
				button.BackgroundColor3 = Theme.Accent
				stroke.Color = Theme.Accent
			end
		else
			button.TextColor3 = Theme.Text
			if isPressed then
				button.BackgroundColor3 = Theme.SurfaceActive
				stroke.Color = Theme.Accent
			elseif isHovered then
				button.BackgroundColor3 = Theme.SurfaceHover
				stroke.Color = Theme.Border:Lerp(Theme.TextMuted, 0.25)
			else
				button.BackgroundColor3 = Theme.Surface
				stroke.Color = Theme.Border
			end
		end
	end

	local connections: { RBXScriptConnection } = {}

	table.insert(
		connections,
		button.MouseEnter:Connect(function()
			isHovered = true
			refreshVisuals()
		end)
	)
	table.insert(
		connections,
		button.MouseLeave:Connect(function()
			isHovered = false
			isPressed = false
			refreshVisuals()
		end)
	)
	table.insert(
		connections,
		button.MouseButton1Down:Connect(function()
			if not isDisabled then
				isPressed = true
				refreshVisuals()
			end
		end)
	)
	table.insert(
		connections,
		button.MouseButton1Up:Connect(function()
			isPressed = false
			refreshVisuals()
		end)
	)
	table.insert(
		connections,
		button.Activated:Connect(function()
			if not isDisabled and opts.onClick ~= nil then
				opts.onClick()
			end
		end)
	)

	refreshVisuals()

	return {
		button = button,
		setActive = function(active: boolean)
			isActive = active
			refreshVisuals()
		end,
		setDisabled = function(disabled: boolean)
			isDisabled = disabled
			if disabled then
				isHovered = false
				isPressed = false
			end
			refreshVisuals()
		end,
		setText = function(text: string)
			button.Text = text
		end,
		destroy = function()
			for _, conn in connections do
				conn:Disconnect()
			end
			table.clear(connections)
			button:Destroy()
		end,
	}
end

function Components.createTextInput(opts: InputOptions): InputHandle
	local height = opts.height or 26
	local container = Instance.new("Frame")
	container.Name = opts.name
	container.BackgroundColor3 = Theme.Background
	container.BorderSizePixel = 0
	if opts.width ~= nil then
		container.Size = UDim2.fromOffset(opts.width, height)
	else
		container.Size = UDim2.new(1, 0, 0, height)
	end
	if opts.layoutOrder ~= nil then
		container.LayoutOrder = opts.layoutOrder
	end

	Components.addCorner(container, Theme.RadiusMedium)
	local stroke = Components.addStroke(container, Theme.Border, 1)
	Components.addPadding(container, 0, 8, 0, 8)

	local box = Instance.new("TextBox")
	box.Name = "Input"
	box.Size = UDim2.fromScale(1, 1)
	box.BackgroundTransparency = 1
	box.BorderSizePixel = 0
	box.Text = opts.text or ""
	box.PlaceholderText = opts.placeholder or ""
	box.PlaceholderColor3 = Theme.TextMuted
	box.TextColor3 = Theme.Text
	box.TextSize = opts.textSize or 12
	box.Font = Theme.Font
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.ClearTextOnFocus = false
	box.ClipsDescendants = true
	box.Parent = container

	local connections: { RBXScriptConnection } = {}

	table.insert(
		connections,
		box.Focused:Connect(function()
			stroke.Color = Theme.Accent
		end)
	)
	table.insert(
		connections,
		box.FocusLost:Connect(function(enterPressed: boolean)
			stroke.Color = Theme.Border
			if opts.onFocusLost ~= nil then
				opts.onFocusLost(box.Text, enterPressed)
			end
		end)
	)
	if opts.onTextChanged ~= nil then
		local onTextChanged = opts.onTextChanged
		table.insert(
			connections,
			box:GetPropertyChangedSignal("Text"):Connect(function()
				onTextChanged(box.Text)
			end)
		)
	end

	return {
		container = container,
		box = box,
		setText = function(text: string)
			if box.Text ~= text then
				box.Text = text
			end
		end,
		destroy = function()
			for _, conn in connections do
				conn:Disconnect()
			end
			table.clear(connections)
			container:Destroy()
		end,
	}
end

function Components.createIcon(kind: IconKind, color: Color3, size: number?): (Frame, (Color3) -> ())
	local px = size or 14
	local container = Instance.new("Frame")
	container.Name = "Icon_" .. kind
	container.Size = UDim2.fromOffset(px, px)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0

	local fills: { Frame } = {}
	local strokes: { UIStroke } = {}

	local function addRect(
		name: string,
		x: number,
		y: number,
		w: number,
		h: number,
		filled: boolean,
		cornerRadius: number?
	)
		local f = Instance.new("Frame")
		f.Name = name
		f.Position = UDim2.fromOffset(x, y)
		f.Size = UDim2.fromOffset(w, h)
		f.BorderSizePixel = 0
		if filled then
			f.BackgroundColor3 = color
			f.BackgroundTransparency = 0
			table.insert(fills, f)
		else
			f.BackgroundTransparency = 1
			local st = Components.addStroke(f, color, 1.4)
			table.insert(strokes, st)
		end
		if cornerRadius ~= nil and cornerRadius > 0 then
			Components.addCorner(f, cornerRadius)
		end
		f.Parent = container
	end

	if kind == "clip" then
		-- Claqueta / tira de clip minimalista (14x14): marco + barra superior + 2 muescas + punto central
		addRect("Body", 1, 2, 12, 10, false, 2)
		addRect("TopBar", 1, 5, 12, 1, true, 0)
		addRect("Tick1", 4, 2, 1, 3, true, 0)
		addRect("Tick2", 9, 2, 1, 3, true, 0)
		addRect("Dot", 6, 8, 2, 2, true, 1)
	elseif kind == "rig" then
		-- Anillo de controlador estilo Blender (14x14): aro circular + nodo central + 4 marcas cardinales
		addRect("Ring", 2, 2, 10, 10, false, 5)
		addRect("Center", 5, 5, 4, 4, true, 2)
		addRect("TopTick", 6, 0, 2, 2, true, 0)
		addRect("BotTick", 6, 12, 2, 2, true, 0)
	else
		-- Disquete / guardar minimalista (14x14): cuerpo + ranura superior + etiqueta inferior
		addRect("Outer", 1, 1, 12, 12, false, 2)
		addRect("TopSlot", 4, 1, 6, 4, false, 1)
		addRect("SlotPin", 8, 2, 1, 2, true, 0)
		addRect("Label", 4, 8, 6, 4, true, 1)
	end

	local function setColor(nextColor: Color3)
		for _, f in fills do
			f.BackgroundColor3 = nextColor
		end
		for _, st in strokes do
			st.Color = nextColor
		end
	end

	return container, setColor
end

function Components.createIconButton(opts: IconButtonOptions): IconButtonHandle
	local height = opts.height or 24
	local button = Instance.new("TextButton")
	button.Name = opts.name
	button.Text = ""
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.AutomaticSize = Enum.AutomaticSize.X
	button.Size = UDim2.fromOffset(0, height)
	if opts.layoutOrder ~= nil then
		button.LayoutOrder = opts.layoutOrder
	end

	Components.addCorner(button, if opts.pill then UDim.new(1, 0) else Theme.RadiusMedium)
	local stroke = Components.addStroke(button, Theme.Border, 1)
	local padding = Components.addPadding(button, 0, 8, 0, 8)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = button

	local iconFrame, setIconColor = Components.createIcon(opts.icon, Theme.Text, 14)
	iconFrame.LayoutOrder = 1
	iconFrame.Parent = button

	local label = Components.createLabel("Label", opts.text or "", opts.textSize or 11, Theme.Text, 2)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, height)
	label.Visible = opts.text ~= nil and opts.text ~= ""
	label.Parent = button

	local isPrimary = opts.primary == true
	local isActive = opts.active == true
	local isDisabled = opts.disabled == true
	local isHovered = false
	local isPressed = false

	local function syncPadding()
		if label.Visible then
			padding.PaddingLeft = UDim.new(0, 8)
			padding.PaddingRight = UDim.new(0, 9)
		else
			padding.PaddingLeft = UDim.new(0, 6)
			padding.PaddingRight = UDim.new(0, 6)
		end
	end

	local function refreshVisuals()
		syncPadding()
		if isDisabled then
			button.BackgroundColor3 = Theme.Panel
			button.BackgroundTransparency = 0.25
			label.TextColor3 = Theme.TextMuted
			label.TextTransparency = 0.45
			setIconColor(Theme.TextMuted)
			stroke.Color = Theme.Border
			stroke.Transparency = 0.5
			return
		end

		button.BackgroundTransparency = 0
		label.TextTransparency = 0
		stroke.Transparency = 0

		if isPrimary or isActive then
			label.TextColor3 = Theme.AccentText
			setIconColor(Theme.AccentText)
			if isPressed then
				button.BackgroundColor3 = Theme.AccentMuted
				stroke.Color = Theme.AccentMuted
			elseif isHovered then
				button.BackgroundColor3 = Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.12)
				stroke.Color = Theme.Accent
			else
				button.BackgroundColor3 = Theme.Accent
				stroke.Color = Theme.Accent
			end
		else
			label.TextColor3 = Theme.Text
			setIconColor(Theme.Text)
			if isPressed then
				button.BackgroundColor3 = Theme.SurfaceActive
				stroke.Color = Theme.Accent
			elseif isHovered then
				button.BackgroundColor3 = Theme.SurfaceHover
				stroke.Color = Theme.Border:Lerp(Theme.TextMuted, 0.25)
			else
				button.BackgroundColor3 = Theme.Surface
				stroke.Color = Theme.Border
			end
		end
	end

	local connections: { RBXScriptConnection } = {}
	table.insert(
		connections,
		button.MouseEnter:Connect(function()
			isHovered = true
			refreshVisuals()
		end)
	)
	table.insert(
		connections,
		button.MouseLeave:Connect(function()
			isHovered = false
			isPressed = false
			refreshVisuals()
		end)
	)
	table.insert(
		connections,
		button.MouseButton1Down:Connect(function()
			if not isDisabled then
				isPressed = true
				refreshVisuals()
			end
		end)
	)
	table.insert(
		connections,
		button.MouseButton1Up:Connect(function()
			isPressed = false
			refreshVisuals()
		end)
	)
	table.insert(
		connections,
		button.Activated:Connect(function()
			if not isDisabled and opts.onClick ~= nil then
				opts.onClick()
			end
		end)
	)

	refreshVisuals()

	return {
		button = button,
		setActive = function(active: boolean)
			isActive = active
			refreshVisuals()
		end,
		setPrimary = function(primary: boolean)
			isPrimary = primary
			refreshVisuals()
		end,
		setDisabled = function(disabled: boolean)
			isDisabled = disabled
			if disabled then
				isHovered = false
				isPressed = false
			end
			refreshVisuals()
		end,
		setText = function(text: string?)
			local hasText = text ~= nil and text ~= ""
			label.Text = text or ""
			label.Visible = hasText
			refreshVisuals()
		end,
		destroy = function()
			for _, conn in connections do
				conn:Disconnect()
			end
			table.clear(connections)
			button:Destroy()
		end,
	}
end

function Components.createDiamond(
	name: string,
	size: number,
	filled: boolean,
	color: Color3,
	borderColor: Color3?
): TextButton
	local diamond = Instance.new("TextButton")
	diamond.Name = name
	diamond.Text = ""
	diamond.AutoButtonColor = false
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Size = UDim2.fromOffset(size, size)
	diamond.Rotation = 45
	diamond.BorderSizePixel = 0
	diamond.BackgroundColor3 = if filled then color else Theme.Background
	Components.addCorner(diamond, 1)
	Components.addStroke(diamond, borderColor or color, 1.5)
	return diamond
end

return Components
