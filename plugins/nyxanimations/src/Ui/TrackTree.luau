--!strict
-- Panel izquierdo de jerarquía de pistas (Motor6D) de NyxAnimations.

local RigScanner = require(script.Parent.Parent.Domain.RigScanner)
local TimelineState = require(script.Parent.Parent.Domain.TimelineState)
local Theme = require(script.Parent.Parent.Theme)
local Components = require(script.Parent.Components)

export type TrackTree = {
	root: Frame,
	scrollFrame: ScrollingFrame,
	refresh: (self: TrackTree) -> (),
	refreshSelection: (self: TrackTree) -> (),
	destroy: (self: TrackTree) -> (),
}

local HEADER_HEIGHT = 32
local SUMMARY_HEIGHT = 26

local TrackTree = {}

function TrackTree.new(
	parent: Instance,
	state: TimelineState.TimelineState,
	onFocusJoint: (joint: RigScanner.JointInfo) -> (),
	onCaptureKeyframe: (jointId: string) -> ()
): TrackTree
	local root = Instance.new("Frame")
	root.Name = "TrackTree"
	root.Size = UDim2.new(0, 210, 1, 0)
	root.BackgroundColor3 = Theme.Panel
	root.BorderSizePixel = 0
	root.ClipsDescendants = true

	-- Cabecera con buscador (alineada a la regla de 32 px del Timeline)
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -1, 0, HEADER_HEIGHT)
	header.BackgroundColor3 = Theme.Panel
	header.BorderSizePixel = 0
	header.Parent = root
	Components.addPadding(header, 4, 6, 4, 8)

	local searchInput = Components.createTextInput({
		name = "SearchJoints",
		placeholder = "Buscar joint...",
		height = 24,
		textSize = 12,
		onTextChanged = function(text: string)
			state:setSearchQuery(text)
		end,
	})
	searchInput.container.Parent = header

	local headerDivider = Components.createHairline("HeaderDivider", false)
	headerDivider.Position = UDim2.fromOffset(0, HEADER_HEIGHT - 1)
	headerDivider.Size = UDim2.new(1, -1, 0, 1)
	headerDivider.Parent = root

	-- Fila resumen del Rig (alineada a la fila resumen de 26 px del Timeline)
	local summaryRow = Instance.new("Frame")
	summaryRow.Name = "SummaryRow"
	summaryRow.Position = UDim2.fromOffset(0, HEADER_HEIGHT)
	summaryRow.Size = UDim2.new(1, -1, 0, SUMMARY_HEIGHT)
	summaryRow.BackgroundColor3 = Theme.Surface
	summaryRow.BorderSizePixel = 0
	summaryRow.Parent = root
	Components.addPadding(summaryRow, 0, 8, 0, 10)

	local summaryLabel = Components.createLabel("SummaryLabel", "Rig", 12, Theme.Text)
	summaryLabel.Size = UDim2.fromScale(1, 1)
	summaryLabel.Parent = summaryRow

	local summaryDivider = Components.createHairline("SummaryDivider", false)
	summaryDivider.Position = UDim2.fromOffset(0, HEADER_HEIGHT + SUMMARY_HEIGHT)
	summaryDivider.Size = UDim2.new(1, -1, 0, 1)
	summaryDivider.Parent = root

	-- Lista desplazable de joints
	local listTop = HEADER_HEIGHT + SUMMARY_HEIGHT + 1
	local scrollFrame = Instance.new("ScrollingFrame")
	scrollFrame.Name = "JointList"
	scrollFrame.Position = UDim2.fromOffset(0, listTop)
	scrollFrame.Size = UDim2.new(1, -1, 1, -listTop)
	scrollFrame.BackgroundColor3 = Theme.Panel
	scrollFrame.BorderSizePixel = 0
	scrollFrame.ScrollBarThickness = 4
	scrollFrame.ScrollBarImageColor3 = Theme.Border
	scrollFrame.ScrollingDirection = Enum.ScrollingDirection.Y
	scrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.None
	scrollFrame.CanvasSize = UDim2.fromOffset(0, 0)
	scrollFrame.Parent = root

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 0)
	listLayout.Parent = scrollFrame

	local rightBorder = Components.createHairline("RightBorder", true)
	rightBorder.Position = UDim2.new(1, -1, 0, 0)
	rightBorder.Parent = root

	root.Parent = parent

	type RowRef = {
		jointId: string,
		frame: Frame,
		indicator: Frame,
		nameLabel: TextLabel,
		connections: { RBXScriptConnection },
		keyButton: Components.ButtonHandle,
	}

	local rowRefs: { RowRef } = {}

	local function clearRows()
		for _, ref in rowRefs do
			for _, conn in ref.connections do
				conn:Disconnect()
			end
			ref.keyButton.destroy()
			ref.frame:Destroy()
		end
		table.clear(rowRefs)
	end

	local tree = {} :: TrackTree
	tree.root = root
	tree.scrollFrame = scrollFrame

	function tree.refreshSelection(_self: TrackTree)
		local selectedId = state.selectedJointId
		for _, ref in rowRefs do
			local isSelected = ref.jointId == selectedId
			ref.frame.BackgroundColor3 = if isSelected then Theme.SurfaceActive else Theme.Panel
			ref.indicator.Visible = isSelected
			ref.nameLabel.TextColor3 = if isSelected then Theme.Text else Theme.TextMuted
		end
	end

	function tree.refresh(self: TrackTree)
		clearRows()

		local rigInfo = state.rigInfo
		if rigInfo == nil then
			summaryLabel.Text = "Sin rig"
			scrollFrame.CanvasSize = UDim2.fromOffset(0, 0)
			return
		end

		summaryLabel.Text = string.format("▾ %s · %d joints", rigInfo.name, #rigInfo.joints)
		local visibleJoints = state:getVisibleJoints()
		local isSearching = string.gsub(state.searchQuery, "%s+", "") ~= ""

		for index, joint in visibleJoints do
			local row = Instance.new("Frame")
			row.Name = "Row_" .. joint.name
			row.Size = UDim2.new(1, 0, 0, Theme.RowHeight)
			row.BackgroundColor3 = Theme.Panel
			row.BorderSizePixel = 0
			row.LayoutOrder = index
			row.Parent = scrollFrame

			local indicator = Instance.new("Frame")
			indicator.Name = "SelectedIndicator"
			indicator.Size = UDim2.new(0, 3, 1, 0)
			indicator.BackgroundColor3 = Theme.Accent
			indicator.BorderSizePixel = 0
			indicator.Visible = false
			indicator.Parent = row

			local rowBottomLine = Components.createHairline("RowLine", false)
			rowBottomLine.Position = UDim2.new(0, 0, 1, -1)
			rowBottomLine.BackgroundTransparency = 0.6
			rowBottomLine.Parent = row

			local indent = if isSearching then 10 else 10 + math.min(joint.depth, 6) * 12

			local rowConnections: { RBXScriptConnection } = {}

			if joint.hasChildren and not isSearching then
				local chevron = Instance.new("TextButton")
				chevron.Name = "Collapse"
				chevron.Position = UDim2.fromOffset(indent, 4)
				chevron.Size = UDim2.fromOffset(18, 20)
				chevron.BackgroundTransparency = 1
				chevron.BorderSizePixel = 0
				chevron.Font = Theme.Font
				chevron.TextSize = 11
				chevron.TextColor3 = Theme.TextMuted
				chevron.Text = if state.collapsedJoints[joint.id] then "▸" else "▾"
				chevron.Parent = row

				table.insert(
					rowConnections,
					chevron.Activated:Connect(function()
						state:toggleJointCollapsed(joint.id)
					end)
				)
			else
				local dot = Components.createLabel("Dot", "•", 12, Theme.TextMuted)
				dot.Position = UDim2.fromOffset(indent + 4, 0)
				dot.Size = UDim2.fromOffset(12, Theme.RowHeight)
				dot.TextXAlignment = Enum.TextXAlignment.Center
				dot.Parent = row
			end

			local selectArea = Instance.new("TextButton")
			selectArea.Name = "SelectArea"
			selectArea.Position = UDim2.fromOffset(indent + 18, 0)
			selectArea.Size = UDim2.new(1, -(indent + 52), 1, 0)
			selectArea.BackgroundTransparency = 1
			selectArea.BorderSizePixel = 0
			selectArea.Text = ""
			selectArea.AutoButtonColor = false
			selectArea.Parent = row

			local nameLabel = Components.createLabel("Name", joint.name, 12, Theme.TextMuted)
			nameLabel.Size = UDim2.fromScale(1, 1)
			nameLabel.Parent = selectArea

			local keyButton = Components.createButton({
				name = "AddKeyframe",
				text = "+◆",
				width = 28,
				height = 20,
				textSize = 10,
				pill = true,
				onClick = function()
					onCaptureKeyframe(joint.id)
				end,
			})
			keyButton.button.AnchorPoint = Vector2.new(1, 0.5)
			keyButton.button.Position = UDim2.new(1, -6, 0.5, 0)
			keyButton.button.Parent = row

			table.insert(
				rowConnections,
				selectArea.Activated:Connect(function()
					state:selectJoint(joint.id)
					onFocusJoint(joint)
				end)
			)

			table.insert(
				rowConnections,
				selectArea.MouseEnter:Connect(function()
					if state.selectedJointId ~= joint.id then
						row.BackgroundColor3 = Theme.SurfaceHover
					end
				end)
			)

			table.insert(
				rowConnections,
				selectArea.MouseLeave:Connect(function()
					if state.selectedJointId ~= joint.id then
						row.BackgroundColor3 = Theme.Panel
					end
				end)
			)

			table.insert(rowRefs, {
				jointId = joint.id,
				frame = row,
				indicator = indicator,
				nameLabel = nameLabel,
				connections = rowConnections,
				keyButton = keyButton,
			})
		end

		scrollFrame.CanvasSize = UDim2.fromOffset(0, #visibleJoints * Theme.RowHeight)
		self:refreshSelection()
	end

	function tree.destroy(_self: TrackTree)
		clearRows()
		searchInput.destroy()
		root:Destroy()
	end

	return tree
end

return TrackTree
