--!strict
-- Estado vacío de NyxAnimations: guía al usuario a seleccionar un Rig válido en Studio.

local RigScanner = require(script.Parent.Parent.Domain.RigScanner)
local Theme = require(script.Parent.Parent.Theme)
local Components = require(script.Parent.Components)

export type EmptyState = {
	root: Frame,
	setCandidate: (self: EmptyState, model: Model?, errorMessage: string?, notice: string?) -> (),
	destroy: (self: EmptyState) -> (),
}

local EmptyState = {}

function EmptyState.new(parent: Instance, onSelectRig: (model: Model) -> ()): EmptyState
	local root = Instance.new("Frame")
	root.Name = "EmptyState"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Theme.Background
	root.BorderSizePixel = 0
	Components.addPadding(root, 12, 16, 12, 16)

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = Theme.Panel
	card.BorderSizePixel = 0
	card.Parent = root

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(440, 260)
	sizeConstraint.Parent = card

	Components.addCorner(card, Theme.RadiusLarge)
	Components.addStroke(card, Theme.Border, 1)
	Components.addPadding(card, 16, 18, 16, 18)

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.Parent = card

	-- Cápsula violeta discreta de identidad visual.
	local accentPill = Instance.new("Frame")
	accentPill.Name = "AccentPill"
	accentPill.Size = UDim2.fromOffset(28, 4)
	accentPill.BackgroundColor3 = Theme.Accent
	accentPill.BorderSizePixel = 0
	accentPill.LayoutOrder = 1
	Components.addCorner(accentPill, UDim.new(1, 0))
	accentPill.Parent = card

	local title = Components.createLabel("Title", "NyxAnimations", 16, Theme.Text, 2)
	title.Size = UDim2.fromScale(1, 0)
	title.AutomaticSize = Enum.AutomaticSize.Y
	title.Parent = card

	local noticeLabel = Components.createLabel("Notice", "", 12, Theme.Error, 3)
	noticeLabel.Size = UDim2.fromScale(1, 0)
	noticeLabel.AutomaticSize = Enum.AutomaticSize.Y
	noticeLabel.TextWrapped = true
	noticeLabel.Visible = false
	noticeLabel.Parent = card

	local description = Components.createLabel(
		"Description",
		"Selecciona un Rig (R6, R15 o modelo con Motor6D) en el Explorer para empezar a animar.",
		13,
		Theme.TextMuted,
		4
	)
	description.Size = UDim2.fromScale(1, 0)
	description.AutomaticSize = Enum.AutomaticSize.Y
	description.TextWrapped = true
	description.Parent = card

	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.Size = UDim2.new(1, 0, 0, 30)
	footer.BackgroundTransparency = 1
	footer.LayoutOrder = 5
	footer.Parent = card

	local footerLayout = Instance.new("UIListLayout")
	footerLayout.FillDirection = Enum.FillDirection.Horizontal
	footerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	footerLayout.Padding = UDim.new(0, 8)
	footerLayout.Parent = footer

	local activeCandidate: Model? = nil

	local startButton = Components.createButton({
		name = "StartRigButton",
		text = "Selecciona un Rig en Explorer",
		height = 28,
		textSize = 12,
		pill = true,
		primary = true,
		disabled = true,
		layoutOrder = 1,
		onClick = function()
			if activeCandidate ~= nil and RigScanner.isRigAlive(activeCandidate) then
				onSelectRig(activeCandidate)
			end
		end,
	})
	startButton.button.Parent = footer

	root.Parent = parent

	local instance = {} :: EmptyState
	instance.root = root

	function instance.setCandidate(_self: EmptyState, model: Model?, errorMessage: string?, notice: string?)
		activeCandidate = model

		if notice ~= nil and notice ~= "" then
			noticeLabel.Text = notice
			noticeLabel.Visible = true
		else
			noticeLabel.Visible = false
		end

		if model ~= nil and RigScanner.isRigAlive(model) then
			local info = RigScanner.scanRig(model)
			description.TextColor3 = Theme.Text
			description.Text =
				string.format("Rig listo: %s (%s · %d joints detectados).", info.name, info.rigType, #info.joints)
			startButton.setText(string.format("Animar %s", info.name))
			startButton.setDisabled(false)
		elseif errorMessage ~= nil and errorMessage ~= "" then
			description.TextColor3 = Theme.Error
			description.Text = errorMessage
			startButton.setText("Selecciona un Rig válido")
			startButton.setDisabled(true)
		else
			description.TextColor3 = Theme.TextMuted
			description.Text = "Selecciona un Rig (R6, R15 o modelo con Motor6D) en el Explorer para empezar a animar."
			startButton.setText("Selecciona un Rig en Explorer")
			startButton.setDisabled(true)
		end
	end

	function instance.destroy(_self: EmptyState)
		startButton.destroy()
		root:Destroy()
	end

	return instance
end

return EmptyState
