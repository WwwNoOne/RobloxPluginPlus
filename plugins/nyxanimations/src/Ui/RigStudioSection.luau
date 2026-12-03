--!strict
-- Sección Rig Studio para el Inspector: controladores visuales estilo Blender,
-- grupos, bloqueo/visibilidad, personalización de forma/color/tamaño/offset/orientación
-- y persistencia separada de los clips exportados.

local TimelineState = require(script.Parent.Parent.Domain.TimelineState)
local RigControlConfig = require(script.Parent.Parent.Domain.RigControlConfig)
local Theme = require(script.Parent.Parent.Theme)
local Components = require(script.Parent.Components)

export type RigStudioActions = {
	getControlSet: () -> RigControlConfig.RigControlSet?,
	getSelectedControlId: () -> string?,
	areControlsVisible: () -> boolean,
	setControlsVisible: (visible: boolean) -> (),
	selectControl: (controlId: string) -> (),
	toggleGroupVisible: (groupName: string) -> (),
	mutateControl: (controlId: string, mutator: (control: RigControlConfig.RigControl) -> ()) -> (),
	addCustomControl: () -> (),
	removeControl: (controlId: string) -> (),
	toggleSelectedJointBinding: (controlId: string, jointId: string) -> (),
	saveRigConfig: () -> (),
	loadRigConfig: () -> (),
	resetRigPreset: () -> (),
}

local RigStudioSection = {}

local function safeColor(hex: string): Color3
	local ok, c = pcall(function()
		return Color3.fromHex(hex)
	end)
	if ok and typeof(c) == "Color3" then
		return c
	end
	return Theme.Accent
end

function RigStudioSection.render(
	scroll: ScrollingFrame,
	state: TimelineState.TimelineState,
	actions: RigStudioActions,
	registerCleanup: (() -> ()) -> ()
)
	local controlSet = actions.getControlSet()
	if controlSet == nil then
		local empty = Components.createLabel("NoRigSet", "Sin configuración de controladores.", 12, Theme.TextMuted, 1)
		empty.Size = UDim2.new(1, 0, 0, 20)
		empty.Parent = scroll
		return
	end

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local function addSectionTitle(text: string)
		local label = Components.createLabel("Section_" .. text, text, 11, Theme.TextMuted, nextOrder())
		label.Size = UDim2.new(1, 0, 0, 14)
		label.Parent = scroll
	end

	local function addVec3Row(
		title: string,
		vec: Vector3,
		formatStr: string,
		onCommit: (nx: number, ny: number, nz: number) -> ()
	)
		local group = Instance.new("Frame")
		group.Name = "RigVec3_" .. title
		group.Size = UDim2.new(1, 0, 0, 44)
		group.BackgroundTransparency = 1
		group.LayoutOrder = nextOrder()
		group.Parent = scroll

		local titleLabel = Components.createLabel("Title", title, 11, Theme.TextMuted)
		titleLabel.Size = UDim2.new(1, 0, 0, 14)
		titleLabel.Parent = group

		local row = Instance.new("Frame")
		row.Name = "Axes"
		row.Position = UDim2.fromOffset(0, 18)
		row.Size = UDim2.new(1, 0, 0, 24)
		row.BackgroundTransparency = 1
		row.Parent = group

		local rowLayout = Instance.new("UIListLayout")
		rowLayout.FillDirection = Enum.FillDirection.Horizontal
		rowLayout.Padding = UDim.new(0, 4)
		rowLayout.Parent = row

		local current = { vec.X, vec.Y, vec.Z }
		local axes = { "X", "Y", "Z" }
		for idx, axisName in axes do
			local inputHandle: Components.InputHandle
			inputHandle = Components.createTextInput({
				name = "Axis_" .. axisName,
				text = string.format(formatStr, current[idx]),
				placeholder = axisName,
				height = 24,
				textSize = 11,
				layoutOrder = idx,
				onFocusLost = function(text: string)
					local parsed = tonumber(text)
					if parsed ~= nil then
						current[idx] = parsed
						onCommit(current[1], current[2], current[3])
					else
						inputHandle.setText(string.format(formatStr, current[idx]))
					end
				end,
			})
			inputHandle.container.Size = UDim2.new(1 / 3, -3, 1, 0)
			inputHandle.container.Parent = row
			registerCleanup(inputHandle.destroy)
		end
	end

	-- 1. Toggle maestro de visibilidad en viewport
	local visibleNow = actions.areControlsVisible()
	local masterToggle = Components.createIconButton({
		name = "ToggleRigControls",
		icon = "rig",
		text = if visibleNow then "Controladores: ON" else "Controladores: OFF",
		height = 28,
		textSize = 12,
		pill = true,
		primary = visibleNow,
		layoutOrder = nextOrder(),
		onClick = function()
			actions.setControlsVisible(not visibleNow)
		end,
	})
	masterToggle.button.AutomaticSize = Enum.AutomaticSize.None
	masterToggle.button.Size = UDim2.new(1, 0, 0, 28)
	masterToggle.button.Parent = scroll
	registerCleanup(masterToggle.destroy)

	-- 2. Grupos de controladores
	local groups = RigControlConfig.getGroups(controlSet)
	if #groups > 0 then
		addSectionTitle("Grupos visibles")
		local groupGrid = Instance.new("Frame")
		groupGrid.Name = "GroupGrid"
		groupGrid.Size = UDim2.fromScale(1, 0)
		groupGrid.AutomaticSize = Enum.AutomaticSize.Y
		groupGrid.BackgroundTransparency = 1
		groupGrid.LayoutOrder = nextOrder()
		groupGrid.Parent = scroll

		local gridLayout = Instance.new("UIGridLayout")
		gridLayout.CellSize = UDim2.new(1 / 3, -3, 0, 22)
		gridLayout.CellPadding = UDim2.fromOffset(4, 4)
		gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
		gridLayout.Parent = groupGrid

		for idx, grpName in groups do
			local isShown = not controlSet.hiddenGroups[grpName]
			local grpBtn = Components.createButton({
				name = "Grp_" .. grpName,
				text = grpName,
				height = 22,
				textSize = 10,
				pill = true,
				active = isShown,
				layoutOrder = idx,
				onClick = function()
					actions.toggleGroupVisible(grpName)
				end,
			})
			grpBtn.button.Size = UDim2.fromScale(1, 1)
			grpBtn.button.Parent = groupGrid
			registerCleanup(grpBtn.destroy)
		end
	end

	-- 3. Lista compacta de controladores
	addSectionTitle(string.format("Controladores (%d)", #controlSet.controls))

	local selectedControlId = actions.getSelectedControlId()
	local listFrame = Instance.new("Frame")
	listFrame.Name = "ControlsList"
	listFrame.Size = UDim2.fromScale(1, 0)
	listFrame.AutomaticSize = Enum.AutomaticSize.Y
	listFrame.BackgroundTransparency = 1
	listFrame.LayoutOrder = nextOrder()
	listFrame.Parent = scroll

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 3)
	listLayout.Parent = listFrame

	for idx, ctrl in controlSet.controls do
		local isSelected = ctrl.id == selectedControlId
		local rowBtn = Instance.new("TextButton")
		rowBtn.Name = "CtrlRow_" .. ctrl.id
		rowBtn.Size = UDim2.new(1, 0, 0, 24)
		rowBtn.BackgroundColor3 = if isSelected then Theme.SurfaceActive else Theme.Surface
		rowBtn.BorderSizePixel = 0
		rowBtn.Text = ""
		rowBtn.AutoButtonColor = false
		rowBtn.LayoutOrder = idx
		rowBtn.Parent = listFrame
		Components.addCorner(rowBtn, Theme.RadiusSmall)
		Components.addStroke(rowBtn, if isSelected then Theme.Accent else Theme.Border, 1)
		Components.addPadding(rowBtn, 0, 6, 0, 7)

		local swatch = Instance.new("Frame")
		swatch.Name = "Dot"
		swatch.AnchorPoint = Vector2.new(0, 0.5)
		swatch.Position = UDim2.fromScale(0, 0.5)
		swatch.Size = UDim2.fromOffset(8, 8)
		swatch.BackgroundColor3 = safeColor(ctrl.colorHex)
		swatch.BackgroundTransparency = if ctrl.visible and not controlSet.hiddenGroups[ctrl.group] then 0 else 0.65
		swatch.BorderSizePixel = 0
		Components.addCorner(swatch, UDim.new(1, 0))
		swatch.Parent = rowBtn

		local suffix = ""
		if ctrl.locked then
			suffix ..= " [Bloq]"
		end
		if not ctrl.visible then
			suffix ..= " [Oculto]"
		end
		if #ctrl.jointIds > 1 then
			suffix ..= string.format(" (%d)", #ctrl.jointIds)
		end

		local nameLbl =
			Components.createLabel("Name", ctrl.name .. suffix, 11, if isSelected then Theme.Text else Theme.TextMuted)
		nameLbl.Position = UDim2.fromOffset(14, 0)
		nameLbl.Size = UDim2.new(1, -14, 1, 0)
		nameLbl.Parent = rowBtn

		local ctrlId = ctrl.id
		local conn = rowBtn.Activated:Connect(function()
			actions.selectControl(ctrlId)
		end)
		registerCleanup(function()
			conn:Disconnect()
			rowBtn:Destroy()
		end)
	end

	-- 4. Editor del controlador seleccionado
	local selectedCtrl = RigControlConfig.findControlById(controlSet, selectedControlId)
	if selectedCtrl ~= nil then
		local cid = selectedCtrl.id
		addSectionTitle("Editar: " .. selectedCtrl.name)

		local nameInput: Components.InputHandle
		nameInput = Components.createTextInput({
			name = "CtrlNameInput",
			text = selectedCtrl.name,
			placeholder = "Nombre",
			height = 24,
			textSize = 11,
			layoutOrder = nextOrder(),
			onFocusLost = function(text: string)
				local trimmed = (string.gsub(text, "^%s*(.-)%s*$", "%1"))
				if trimmed ~= "" and trimmed ~= selectedCtrl.name then
					actions.mutateControl(cid, function(c)
						c.name = trimmed
					end)
				else
					nameInput.setText(selectedCtrl.name)
				end
			end,
		})
		nameInput.container.Parent = scroll
		registerCleanup(nameInput.destroy)

		-- Toggles Visible / Bloqueado
		local stateRow = Instance.new("Frame")
		stateRow.Name = "StateRow"
		stateRow.Size = UDim2.new(1, 0, 0, 24)
		stateRow.BackgroundTransparency = 1
		stateRow.LayoutOrder = nextOrder()
		stateRow.Parent = scroll

		local stateLayout = Instance.new("UIListLayout")
		stateLayout.FillDirection = Enum.FillDirection.Horizontal
		stateLayout.Padding = UDim.new(0, 4)
		stateLayout.Parent = stateRow

		local visBtn = Components.createButton({
			name = "CtrlVisibleToggle",
			text = if selectedCtrl.visible then "Visible" else "Oculto",
			height = 24,
			textSize = 11,
			pill = true,
			active = selectedCtrl.visible,
			layoutOrder = 1,
			onClick = function()
				actions.mutateControl(cid, function(c)
					c.visible = not c.visible
				end)
			end,
		})
		visBtn.button.Size = UDim2.new(0.5, -2, 1, 0)
		visBtn.button.Parent = stateRow
		registerCleanup(visBtn.destroy)

		local lockBtn = Components.createButton({
			name = "CtrlLockToggle",
			text = if selectedCtrl.locked then "Bloqueado" else "Libre",
			height = 24,
			textSize = 11,
			pill = true,
			active = selectedCtrl.locked,
			layoutOrder = 2,
			onClick = function()
				actions.mutateControl(cid, function(c)
					c.locked = not c.locked
				end)
			end,
		})
		lockBtn.button.Size = UDim2.new(0.5, -2, 1, 0)
		lockBtn.button.Parent = stateRow
		registerCleanup(lockBtn.destroy)

		-- Forma
		addSectionTitle("Forma")
		local shapeGrid = Instance.new("Frame")
		shapeGrid.Name = "ShapeGrid"
		shapeGrid.Size = UDim2.new(1, 0, 0, 52)
		shapeGrid.BackgroundTransparency = 1
		shapeGrid.LayoutOrder = nextOrder()
		shapeGrid.Parent = scroll

		local shapeLayout = Instance.new("UIGridLayout")
		shapeLayout.CellSize = UDim2.new(1 / 3, -3, 0, 22)
		shapeLayout.CellPadding = UDim2.fromOffset(4, 4)
		shapeLayout.SortOrder = Enum.SortOrder.LayoutOrder
		shapeLayout.Parent = shapeGrid

		for idx, entry in RigControlConfig.SHAPES do
			local btn = Components.createButton({
				name = "Shape_" .. entry.id,
				text = entry.label,
				height = 22,
				textSize = 10,
				active = selectedCtrl.shape == entry.id,
				layoutOrder = idx,
				onClick = function()
					actions.mutateControl(cid, function(c)
						c.shape = entry.id
					end)
				end,
			})
			btn.button.Size = UDim2.fromScale(1, 1)
			btn.button.Parent = shapeGrid
			registerCleanup(btn.destroy)
		end

		-- Color (círculos de muestra)
		addSectionTitle("Color")
		local swatchRow = Instance.new("Frame")
		swatchRow.Name = "ColorRow"
		swatchRow.Size = UDim2.new(1, 0, 0, 24)
		swatchRow.BackgroundTransparency = 1
		swatchRow.LayoutOrder = nextOrder()
		swatchRow.Parent = scroll

		local swatchLayout = Instance.new("UIListLayout")
		swatchLayout.FillDirection = Enum.FillDirection.Horizontal
		swatchLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		swatchLayout.Padding = UDim.new(0, 7)
		swatchLayout.Parent = swatchRow

		for idx, swatchInfo in RigControlConfig.COLOR_SWATCHES do
			local activeColor = string.upper(selectedCtrl.colorHex) == string.upper(swatchInfo.hex)
			local dot = Instance.new("TextButton")
			dot.Name = "Color_" .. swatchInfo.label
			dot.Size = UDim2.fromOffset(20, 20)
			dot.Text = ""
			dot.AutoButtonColor = false
			dot.BackgroundColor3 = safeColor(swatchInfo.hex)
			dot.BorderSizePixel = 0
			dot.LayoutOrder = idx
			Components.addCorner(dot, UDim.new(1, 0))
			Components.addStroke(
				dot,
				if activeColor then Color3.new(1, 1, 1) else Theme.Border,
				if activeColor then 2 else 1
			)
			dot.Parent = swatchRow

			local hex = swatchInfo.hex
			local conn = dot.Activated:Connect(function()
				actions.mutateControl(cid, function(c)
					c.colorHex = hex
				end)
			end)
			registerCleanup(function()
				conn:Disconnect()
				dot:Destroy()
			end)
		end

		-- Tamaño
		addSectionTitle("Tamaño (studs)")
		local sizeInput: Components.InputHandle
		sizeInput = Components.createTextInput({
			name = "CtrlSizeInput",
			text = string.format("%.2f", selectedCtrl.size),
			placeholder = "1.00",
			height = 24,
			textSize = 11,
			layoutOrder = nextOrder(),
			onFocusLost = function(text: string)
				local parsed = tonumber(text)
				if parsed ~= nil then
					local clamped = math.clamp(parsed, 0.1, 10)
					actions.mutateControl(cid, function(c)
						c.size = clamped
					end)
				else
					sizeInput.setText(string.format("%.2f", selectedCtrl.size))
				end
			end,
		})
		sizeInput.container.Parent = scroll
		registerCleanup(sizeInput.destroy)

		-- Offset y Orientación
		addVec3Row("Desplazamiento X / Y / Z", selectedCtrl.offset, "%.2f", function(nx, ny, nz)
			actions.mutateControl(cid, function(c)
				c.offset = Vector3.new(nx, ny, nz)
			end)
		end)

		addVec3Row("Orientación (°) X / Y / Z", selectedCtrl.orientationDeg, "%.0f", function(nx, ny, nz)
			actions.mutateControl(cid, function(c)
				c.orientationDeg = Vector3.new(nx, ny, nz)
			end)
		end)

		-- Articulaciones vinculadas (soporte multi-joint)
		addSectionTitle(string.format("Joints vinculados (%d)", #selectedCtrl.jointIds))
		local boundNames: { string } = {}
		local boundSet: { [string]: boolean } = {}
		for _, jid in selectedCtrl.jointIds do
			boundSet[jid] = true
			local j = state:getJointById(jid)
			table.insert(boundNames, if j ~= nil then j.name else jid)
		end

		local boundLabel =
			Components.createLabel("BoundJoints", table.concat(boundNames, ", "), 11, Theme.Text, nextOrder())
		boundLabel.Size = UDim2.fromScale(1, 0)
		boundLabel.AutomaticSize = Enum.AutomaticSize.Y
		boundLabel.TextWrapped = true
		boundLabel.Parent = scroll

		if state.selectedJointId ~= nil then
			local selJoint = state:getJointById(state.selectedJointId)
			if selJoint ~= nil then
				local isBound = boundSet[selJoint.id] == true
				local canUnbind = isBound and #selectedCtrl.jointIds > 1
				if not isBound or canUnbind then
					local bindBtn = Components.createButton({
						name = "ToggleJointBind",
						text = if isBound then "- Quitar " .. selJoint.name else "+ Vincular " .. selJoint.name,
						height = 24,
						textSize = 11,
						layoutOrder = nextOrder(),
						onClick = function()
							actions.toggleSelectedJointBinding(cid, selJoint.id)
						end,
					})
					bindBtn.button.Size = UDim2.new(1, 0, 0, 24)
					bindBtn.button.Parent = scroll
					registerCleanup(bindBtn.destroy)
				end
			end
		end

		local delCtrlBtn = Components.createButton({
			name = "DeleteControl",
			text = "Eliminar controlador",
			height = 24,
			textSize = 11,
			layoutOrder = nextOrder(),
			onClick = function()
				actions.removeControl(cid)
			end,
		})
		delCtrlBtn.button.Size = UDim2.new(1, 0, 0, 24)
		delCtrlBtn.button.TextColor3 = Theme.Error
		delCtrlBtn.button.Parent = scroll
		registerCleanup(delCtrlBtn.destroy)
	end

	-- 5. Acciones de configuración de Rig
	addSectionTitle("Configuración del Rig")

	local addCtrlBtn = Components.createButton({
		name = "AddCustomControl",
		text = "+ Controlador personalizado",
		height = 26,
		textSize = 11,
		pill = true,
		layoutOrder = nextOrder(),
		onClick = actions.addCustomControl,
	})
	addCtrlBtn.button.Size = UDim2.new(1, 0, 0, 26)
	addCtrlBtn.button.Parent = scroll
	registerCleanup(addCtrlBtn.destroy)

	local configRow = Instance.new("Frame")
	configRow.Name = "ConfigRow"
	configRow.Size = UDim2.new(1, 0, 0, 24)
	configRow.BackgroundTransparency = 1
	configRow.LayoutOrder = nextOrder()
	configRow.Parent = scroll

	local configLayout = Instance.new("UIListLayout")
	configLayout.FillDirection = Enum.FillDirection.Horizontal
	configLayout.Padding = UDim.new(0, 4)
	configLayout.Parent = configRow

	local saveCfgBtn = Components.createButton({
		name = "SaveRigConfig",
		text = "Guardar",
		height = 24,
		textSize = 10,
		pill = true,
		layoutOrder = 1,
		onClick = actions.saveRigConfig,
	})
	saveCfgBtn.button.Size = UDim2.new(1 / 3, -3, 1, 0)
	saveCfgBtn.button.Parent = configRow
	registerCleanup(saveCfgBtn.destroy)

	local loadCfgBtn = Components.createButton({
		name = "LoadRigConfig",
		text = "Cargar",
		height = 24,
		textSize = 10,
		pill = true,
		layoutOrder = 2,
		onClick = actions.loadRigConfig,
	})
	loadCfgBtn.button.Size = UDim2.new(1 / 3, -3, 1, 0)
	loadCfgBtn.button.Parent = configRow
	registerCleanup(loadCfgBtn.destroy)

	local resetCfgBtn = Components.createButton({
		name = "ResetRigConfig",
		text = "Preset",
		height = 24,
		textSize = 10,
		pill = true,
		layoutOrder = 3,
		onClick = actions.resetRigPreset,
	})
	resetCfgBtn.button.Size = UDim2.new(1 / 3, -3, 1, 0)
	resetCfgBtn.button.Parent = configRow
	registerCleanup(resetCfgBtn.destroy)
end

return RigStudioSection
