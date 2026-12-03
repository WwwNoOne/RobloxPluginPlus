--!strict
-- Panel derecho contextual (Inspector): Keyframe seleccionado, Joint seleccionado o Clip
-- (con acceso directo en 1 clic a Clip para guardar, cargar y exportar KeyframeSequence).

local TimelineState = require(script.Parent.Parent.Domain.TimelineState)
local Theme = require(script.Parent.Parent.Theme)
local Components = require(script.Parent.Components)
local RigStudioSection = require(script.Parent.RigStudioSection)

export type InspectorMode = "selection" | "rig" | "clip"

export type SavedClipEntry = {
	name: string,
	sequence: KeyframeSequence,
}

export type InspectorActions = {
	readJointTransform: (jointId: string) -> CFrame,
	applyJointTransform: (jointId: string, transform: CFrame, commitAutoKey: boolean) -> (),
	captureJointKeyframe: (jointId: string) -> (),
	resetJoint: (jointId: string) -> (),
	resetAllRig: () -> (),
	deleteSelectedKeyframe: () -> (),
	saveClip: () -> (),
	exportClip: () -> (),
	listSavedClips: () -> { SavedClipEntry },
	loadSavedClip: (sequence: KeyframeSequence) -> (),
	rigStudio: RigStudioSection.RigStudioActions,
	onModeChanged: (() -> ())?,
}

export type InspectorPanel = {
	root: Frame,
	setMode: (self: InspectorPanel, mode: InspectorMode, skipRefresh: boolean?) -> (),
	getEffectiveMode: (self: InspectorPanel) -> InspectorMode,
	refresh: (self: InspectorPanel) -> (),
	destroy: (self: InspectorPanel) -> (),
}

local EASING_STYLES: { { label: string, value: Enum.PoseEasingStyle } } = {
	{ label = "Linear", value = Enum.PoseEasingStyle.Linear },
	{ label = "CubicV2", value = Enum.PoseEasingStyle.CubicV2 },
	{ label = "Cubic", value = Enum.PoseEasingStyle.Cubic },
	{ label = "Constant", value = Enum.PoseEasingStyle.Constant },
	{ label = "Elastic", value = Enum.PoseEasingStyle.Elastic },
	{ label = "Bounce", value = Enum.PoseEasingStyle.Bounce },
}

local EASING_DIRECTIONS: { { label: string, value: Enum.PoseEasingDirection } } = {
	{ label = "In", value = Enum.PoseEasingDirection.In },
	{ label = "Out", value = Enum.PoseEasingDirection.Out },
	{ label = "InOut", value = Enum.PoseEasingDirection.InOut },
}

local PRIORITIES: { { label: string, value: Enum.AnimationPriority } } = {
	{ label = "Core", value = Enum.AnimationPriority.Core },
	{ label = "Idle", value = Enum.AnimationPriority.Idle },
	{ label = "Move", value = Enum.AnimationPriority.Movement },
	{ label = "Action", value = Enum.AnimationPriority.Action },
	{ label = "Act2", value = Enum.AnimationPriority.Action2 },
	{ label = "Act3", value = Enum.AnimationPriority.Action3 },
	{ label = "Act4", value = Enum.AnimationPriority.Action4 },
}

local FPS_PRESETS: { number } = { 24, 30, 60 }

local InspectorPanel = {}

function InspectorPanel.new(
	parent: Instance,
	state: TimelineState.TimelineState,
	actions: InspectorActions
): InspectorPanel
	local root = Instance.new("Frame")
	root.Name = "InspectorPanel"
	root.Size = UDim2.new(0, 224, 1, 0)
	root.BackgroundColor3 = Theme.Panel
	root.BorderSizePixel = 0
	root.ClipsDescendants = true

	local leftBorder = Components.createHairline("LeftBorder", true)
	leftBorder.Parent = root

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Position = UDim2.fromOffset(1, 0)
	header.Size = UDim2.new(1, -1, 0, 32)
	header.BackgroundColor3 = Theme.Panel
	header.BorderSizePixel = 0
	header.Parent = root
	Components.addPadding(header, 0, 8, 0, 10)

	local headerLeft = Instance.new("Frame")
	headerLeft.Name = "HeaderLeft"
	headerLeft.Size = UDim2.new(1, -64, 1, 0)
	headerLeft.BackgroundTransparency = 1
	headerLeft.Parent = header

	local headerLeftLayout = Instance.new("UIListLayout")
	headerLeftLayout.FillDirection = Enum.FillDirection.Horizontal
	headerLeftLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	headerLeftLayout.Padding = UDim.new(0, 6)
	headerLeftLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headerLeftLayout.Parent = headerLeft

	local headerClipIcon, _setHeaderClipColor = Components.createIcon("clip", Theme.Accent, 14)
	headerClipIcon.LayoutOrder = 1
	headerClipIcon.Visible = false
	headerClipIcon.Parent = headerLeft

	local headerRigIcon, _setHeaderRigColor = Components.createIcon("rig", Theme.Accent, 14)
	headerRigIcon.LayoutOrder = 1
	headerRigIcon.Visible = false
	headerRigIcon.Parent = headerLeft

	local headerTitle = Components.createLabel("HeaderTitle", "INSPECTOR", 11, Theme.TextMuted, 2)
	headerTitle.Size = UDim2.new(1, -20, 1, 0)
	headerTitle.Parent = headerLeft

	local currentMode: InspectorMode = "selection"
	local panel = {} :: InspectorPanel
	panel.root = root

	local headerButtons = Instance.new("Frame")
	headerButtons.Name = "HeaderButtons"
	headerButtons.AnchorPoint = Vector2.new(1, 0.5)
	headerButtons.Position = UDim2.fromScale(1, 0.5)
	headerButtons.Size = UDim2.fromScale(0, 1)
	headerButtons.AutomaticSize = Enum.AutomaticSize.X
	headerButtons.BackgroundTransparency = 1
	headerButtons.Parent = header

	local headerBtnLayout = Instance.new("UIListLayout")
	headerBtnLayout.FillDirection = Enum.FillDirection.Horizontal
	headerBtnLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	headerBtnLayout.Padding = UDim.new(0, 4)
	headerBtnLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headerBtnLayout.Parent = headerButtons

	local rigModeBtn = Components.createIconButton({
		name = "RigModeToggle",
		icon = "rig",
		height = 20,
		pill = true,
		layoutOrder = 1,
		onClick = function()
			currentMode = if currentMode == "rig" then "selection" else "rig"
			panel:refresh()
			if actions.onModeChanged ~= nil then
				actions.onModeChanged()
			end
		end,
	})
	rigModeBtn.button.Parent = headerButtons

	local clipModeBtn = Components.createIconButton({
		name = "ClipModeToggle",
		icon = "clip",
		height = 20,
		pill = true,
		layoutOrder = 2,
		onClick = function()
			currentMode = if currentMode == "clip" then "selection" else "clip"
			panel:refresh()
			if actions.onModeChanged ~= nil then
				actions.onModeChanged()
			end
		end,
	})
	clipModeBtn.button.Parent = headerButtons

	local headerDivider = Components.createHairline("HeaderDivider", false)
	headerDivider.Position = UDim2.fromOffset(1, 31)
	headerDivider.Size = UDim2.new(1, -1, 0, 1)
	headerDivider.Parent = root

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Body"
	scroll.Position = UDim2.fromOffset(1, 32)
	scroll.Size = UDim2.new(1, -1, 1, -32)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Border
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.Parent = root
	Components.addPadding(scroll, 10, 10, 12, 10)

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 8)
	bodyLayout.Parent = scroll

	root.Parent = parent

	local cleanupCallbacks: { () -> () } = {}

	local function clearBody()
		for _, fn in cleanupCallbacks do
			fn()
		end
		table.clear(cleanupCallbacks)
		for _, child in scroll:GetChildren() do
			if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
				child:Destroy()
			end
		end
	end

	local function addSectionTitle(text: string, order: number)
		local label = Components.createLabel("Section_" .. text, text, 11, Theme.TextMuted, order)
		label.Size = UDim2.new(1, 0, 0, 14)
		label.Parent = scroll
	end

	local function addVector3Editor(
		title: string,
		xVal: number,
		yVal: number,
		zVal: number,
		formatStr: string,
		order: number,
		onCommit: (nx: number, ny: number, nz: number) -> ()
	)
		local group = Instance.new("Frame")
		group.Name = "Vec3_" .. title
		group.Size = UDim2.new(1, 0, 0, 44)
		group.BackgroundTransparency = 1
		group.LayoutOrder = order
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

		local current = { xVal, yVal, zVal }
		local axes = { "X", "Y", "Z" }

		for axisIdx, axisName in axes do
			local inputHandle: Components.InputHandle
			inputHandle = Components.createTextInput({
				name = "Axis_" .. axisName,
				text = string.format(formatStr, current[axisIdx]),
				placeholder = axisName,
				height = 24,
				textSize = 11,
				layoutOrder = axisIdx,
				onFocusLost = function(text: string)
					local parsed = tonumber(text)
					if parsed ~= nil then
						current[axisIdx] = parsed
						onCommit(current[1], current[2], current[3])
					else
						inputHandle.setText(string.format(formatStr, current[axisIdx]))
					end
				end,
			})
			inputHandle.container.Size = UDim2.new(1 / 3, -3, 1, 0)
			inputHandle.container.Parent = row
			table.insert(cleanupCallbacks, inputHandle.destroy)
		end
	end

	local function renderKeyframeInspector(kf: TimelineState.KeyframeData)
		local joint = state:getJointById(kf.jointId)
		local frameNumber = math.floor(kf.time * state.fps + 0.5)
		headerTitle.Text = string.format("KEYFRAME · f%d", frameNumber)

		local jointLabel = Components.createLabel(
			"JointName",
			"Joint: " .. (if joint ~= nil then joint.name else kf.jointId),
			13,
			Theme.Text,
			1
		)
		jointLabel.Size = UDim2.new(1, 0, 0, 18)
		jointLabel.Parent = scroll

		addSectionTitle("Easing Style", 2)

		local styleGrid = Instance.new("Frame")
		styleGrid.Name = "StyleGrid"
		styleGrid.Size = UDim2.new(1, 0, 0, 82)
		styleGrid.BackgroundTransparency = 1
		styleGrid.LayoutOrder = 3
		styleGrid.Parent = scroll

		local gridLayout = Instance.new("UIGridLayout")
		gridLayout.CellSize = UDim2.new(0.5, -3, 0, 24)
		gridLayout.CellPadding = UDim2.fromOffset(4, 4)
		gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
		gridLayout.Parent = styleGrid

		for idx, entry in EASING_STYLES do
			local btn = Components.createButton({
				name = "Style_" .. entry.label,
				text = entry.label,
				height = 24,
				textSize = 11,
				active = kf.easingStyle == entry.value,
				layoutOrder = idx,
				onClick = function()
					state:updateSelectedKeyframeEasing(entry.value, nil)
				end,
			})
			btn.button.Size = UDim2.fromScale(1, 1)
			btn.button.Parent = styleGrid
			table.insert(cleanupCallbacks, btn.destroy)
		end

		addSectionTitle("Easing Direction", 4)

		local dirRow = Instance.new("Frame")
		dirRow.Name = "DirectionRow"
		dirRow.Size = UDim2.new(1, 0, 0, 26)
		dirRow.BackgroundTransparency = 1
		dirRow.LayoutOrder = 5
		dirRow.Parent = scroll

		local dirLayout = Instance.new("UIListLayout")
		dirLayout.FillDirection = Enum.FillDirection.Horizontal
		dirLayout.Padding = UDim.new(0, 4)
		dirLayout.Parent = dirRow

		for idx, entry in EASING_DIRECTIONS do
			local btn = Components.createButton({
				name = "Dir_" .. entry.label,
				text = entry.label,
				height = 24,
				textSize = 11,
				pill = true,
				active = kf.easingDirection == entry.value,
				layoutOrder = idx,
				onClick = function()
					state:updateSelectedKeyframeEasing(nil, entry.value)
				end,
			})
			btn.button.Size = UDim2.new(1 / #EASING_DIRECTIONS, -3, 1, 0)
			btn.button.Parent = dirRow
			table.insert(cleanupCallbacks, btn.destroy)
		end

		local jumpBtn = Components.createButton({
			name = "JumpToKeyframe",
			text = "Ir a este frame",
			height = 24,
			textSize = 11,
			layoutOrder = 6,
			onClick = function()
				state:setPlaying(false)
				state:setPlayheadTime(kf.time, false)
			end,
		})
		jumpBtn.button.Size = UDim2.new(1, 0, 0, 24)
		jumpBtn.button.Parent = scroll
		table.insert(cleanupCallbacks, jumpBtn.destroy)

		local deleteBtn = Components.createButton({
			name = "DeleteKeyframe",
			text = "Eliminar Keyframe",
			height = 26,
			textSize = 12,
			layoutOrder = 7,
			onClick = function()
				actions.deleteSelectedKeyframe()
			end,
		})
		deleteBtn.button.Size = UDim2.new(1, 0, 0, 26)
		deleteBtn.button.TextColor3 = Theme.Error
		deleteBtn.button.Parent = scroll
		table.insert(cleanupCallbacks, deleteBtn.destroy)
	end

	local function renderJointInspector(jointId: string)
		local joint = state:getJointById(jointId)
		if joint == nil then
			return
		end
		headerTitle.Text = "JOINT"

		local title = Components.createLabel("JointTitle", joint.name, 14, Theme.Text, 1)
		title.Size = UDim2.new(1, 0, 0, 20)
		title.Parent = scroll

		local motorSub = Components.createLabel("MotorName", "Motor6D: " .. joint.motor.Name, 11, Theme.TextMuted, 2)
		motorSub.Size = UDim2.new(1, 0, 0, 16)
		motorSub.Parent = scroll

		local transform = actions.readJointTransform(joint.id)
		local pos = transform.Position
		local rx, ry, rz = transform:ToEulerAnglesXYZ()

		addVector3Editor(
			"Rotación (°) X / Y / Z",
			math.deg(rx),
			math.deg(ry),
			math.deg(rz),
			"%.1f",
			3,
			function(nx: number, ny: number, nz: number)
				local livePos = actions.readJointTransform(joint.id).Position
				local nextCf = CFrame.new(livePos) * CFrame.fromEulerAnglesXYZ(math.rad(nx), math.rad(ny), math.rad(nz))
				actions.applyJointTransform(joint.id, nextCf, true)
			end
		)

		addVector3Editor(
			"Posición X / Y / Z",
			pos.X,
			pos.Y,
			pos.Z,
			"%.2f",
			4,
			function(nx: number, ny: number, nz: number)
				local live = actions.readJointTransform(joint.id)
				local crx, cry, crz = live:ToEulerAnglesXYZ()
				local nextCf = CFrame.new(nx, ny, nz) * CFrame.fromEulerAnglesXYZ(crx, cry, crz)
				actions.applyJointTransform(joint.id, nextCf, true)
			end
		)

		local addKeyBtn = Components.createButton({
			name = "CaptureKey",
			text = "+◆ Keyframe en playhead",
			height = 28,
			textSize = 12,
			pill = true,
			primary = true,
			layoutOrder = 5,
			onClick = function()
				actions.captureJointKeyframe(joint.id)
			end,
		})
		addKeyBtn.button.Size = UDim2.new(1, 0, 0, 28)
		addKeyBtn.button.Parent = scroll
		table.insert(cleanupCallbacks, addKeyBtn.destroy)

		local resetJointBtn = Components.createButton({
			name = "ResetJoint",
			text = "Resetear Pose del Joint",
			height = 26,
			textSize = 12,
			layoutOrder = 6,
			onClick = function()
				actions.resetJoint(joint.id)
				panel:refresh()
			end,
		})
		resetJointBtn.button.Size = UDim2.new(1, 0, 0, 26)
		resetJointBtn.button.Parent = scroll
		table.insert(cleanupCallbacks, resetJointBtn.destroy)
	end

	local function renderClipInspector()
		headerTitle.Text = "CLIP"

		addSectionTitle("Nombre del Clip", 1)

		local nameInput: Components.InputHandle
		nameInput = Components.createTextInput({
			name = "ClipNameInput",
			text = state.clipName,
			placeholder = "Clip_01",
			height = 26,
			textSize = 12,
			layoutOrder = 2,
			onFocusLost = function(text: string)
				state:setClipName(text)
				nameInput.setText(state.clipName)
			end,
		})
		nameInput.container.Parent = scroll
		table.insert(cleanupCallbacks, nameInput.destroy)

		local hasKeyframes = state:getTotalKeyframeCount() > 0

		local saveBtn = Components.createIconButton({
			name = "SaveClipButton",
			icon = "save",
			text = "Guardar en AnimSaves",
			height = 28,
			textSize = 12,
			pill = true,
			primary = hasKeyframes,
			layoutOrder = 3,
			onClick = function()
				actions.saveClip()
			end,
		})
		saveBtn.button.AutomaticSize = Enum.AutomaticSize.None
		saveBtn.button.Size = UDim2.new(1, 0, 0, 28)
		saveBtn.button.Parent = scroll
		table.insert(cleanupCallbacks, saveBtn.destroy)

		local exportBtn = Components.createButton({
			name = "ExportRobloxButton",
			text = "Exportar a Roblox",
			height = 26,
			textSize = 12,
			pill = true,
			layoutOrder = 4,
			onClick = function()
				actions.exportClip()
			end,
		})
		exportBtn.button.Size = UDim2.new(1, 0, 0, 26)
		exportBtn.button.Parent = scroll
		table.insert(cleanupCallbacks, exportBtn.destroy)

		if not hasKeyframes then
			local hint = Components.createLabel(
				"SaveHint",
				"Crea al menos 1 keyframe (+◆) para guardar o exportar.",
				10,
				Theme.TextMuted,
				4
			)
			hint.Size = UDim2.fromScale(1, 0)
			hint.AutomaticSize = Enum.AutomaticSize.Y
			hint.TextWrapped = true
			hint.Parent = scroll
		end

		addSectionTitle("Duración (segundos)", 5)

		local durationInput: Components.InputHandle
		durationInput = Components.createTextInput({
			name = "DurationInput",
			text = string.format("%.2f", state.duration),
			placeholder = "1.00",
			height = 26,
			textSize = 12,
			layoutOrder = 6,
			onFocusLost = function(text: string)
				local parsed = tonumber(text)
				if parsed ~= nil then
					state:setDuration(parsed)
				end
				durationInput.setText(string.format("%.2f", state.duration))
			end,
		})
		durationInput.container.Parent = scroll
		table.insert(cleanupCallbacks, durationInput.destroy)

		addSectionTitle("Velocidad (FPS)", 7)

		local fpsRow = Instance.new("Frame")
		fpsRow.Name = "FpsRow"
		fpsRow.Size = UDim2.new(1, 0, 0, 26)
		fpsRow.BackgroundTransparency = 1
		fpsRow.LayoutOrder = 8
		fpsRow.Parent = scroll

		local fpsLayout = Instance.new("UIListLayout")
		fpsLayout.FillDirection = Enum.FillDirection.Horizontal
		fpsLayout.Padding = UDim.new(0, 4)
		fpsLayout.Parent = fpsRow

		for idx, fpsValue in FPS_PRESETS do
			local btn = Components.createButton({
				name = "Fps_" .. tostring(fpsValue),
				text = tostring(fpsValue),
				height = 24,
				textSize = 11,
				pill = true,
				active = state.fps == fpsValue,
				layoutOrder = idx,
				onClick = function()
					state:setFps(fpsValue)
				end,
			})
			btn.button.Size = UDim2.new(1 / #FPS_PRESETS, -3, 1, 0)
			btn.button.Parent = fpsRow
			table.insert(cleanupCallbacks, btn.destroy)
		end

		addSectionTitle("Prioridad", 9)

		local priorityGrid = Instance.new("Frame")
		priorityGrid.Name = "PriorityGrid"
		priorityGrid.Size = UDim2.new(1, 0, 0, 82)
		priorityGrid.BackgroundTransparency = 1
		priorityGrid.LayoutOrder = 10
		priorityGrid.Parent = scroll

		local priorityLayout = Instance.new("UIGridLayout")
		priorityLayout.CellSize = UDim2.new(1 / 3, -3, 0, 24)
		priorityLayout.CellPadding = UDim2.fromOffset(4, 4)
		priorityLayout.SortOrder = Enum.SortOrder.LayoutOrder
		priorityLayout.Parent = priorityGrid

		for idx, entry in PRIORITIES do
			local btn = Components.createButton({
				name = "Priority_" .. entry.label,
				text = entry.label,
				height = 24,
				textSize = 10,
				active = state.priority == entry.value,
				layoutOrder = idx,
				onClick = function()
					state:setPriority(entry.value)
				end,
			})
			btn.button.Size = UDim2.fromScale(1, 1)
			btn.button.Parent = priorityGrid
			table.insert(cleanupCallbacks, btn.destroy)
		end

		addSectionTitle("Guardados en AnimSaves", 11)

		local savedClips = actions.listSavedClips()
		if #savedClips == 0 then
			local emptyLabel =
				Components.createLabel("NoSavedClips", "Sin clips guardados todavía.", 11, Theme.TextMuted, 12)
			emptyLabel.Size = UDim2.new(1, 0, 0, 18)
			emptyLabel.Parent = scroll
		else
			local listContainer = Instance.new("Frame")
			listContainer.Name = "SavedClipsList"
			listContainer.Size = UDim2.fromScale(1, 0)
			listContainer.AutomaticSize = Enum.AutomaticSize.Y
			listContainer.BackgroundTransparency = 1
			listContainer.LayoutOrder = 12
			listContainer.Parent = scroll

			local listLayout = Instance.new("UIListLayout")
			listLayout.SortOrder = Enum.SortOrder.LayoutOrder
			listLayout.Padding = UDim.new(0, 4)
			listLayout.Parent = listContainer

			for idx, entry in savedClips do
				local loadBtn = Components.createButton({
					name = "LoadClip_" .. entry.name,
					text = "↗ " .. entry.name,
					height = 24,
					textSize = 11,
					active = entry.name == state.clipName,
					layoutOrder = idx,
					onClick = function()
						actions.loadSavedClip(entry.sequence)
					end,
				})
				loadBtn.button.Size = UDim2.new(1, 0, 0, 24)
				loadBtn.button.TextXAlignment = Enum.TextXAlignment.Left
				Components.addPadding(loadBtn.button, 0, 8, 0, 8)
				loadBtn.button.Parent = listContainer
				table.insert(cleanupCallbacks, loadBtn.destroy)
			end
		end

		local resetRigBtn = Components.createButton({
			name = "ResetRigPose",
			text = "Resetear pose del Rig",
			height = 26,
			textSize = 12,
			layoutOrder = 13,
			onClick = function()
				actions.resetAllRig()
			end,
		})
		resetRigBtn.button.Size = UDim2.new(1, 0, 0, 26)
		resetRigBtn.button.Parent = scroll
		table.insert(cleanupCallbacks, resetRigBtn.destroy)
	end

	function panel.setMode(self: InspectorPanel, mode: InspectorMode, skipRefresh: boolean?)
		if currentMode == mode then
			return
		end
		currentMode = mode
		if not skipRefresh then
			self:refresh()
		end
	end

	function panel.getEffectiveMode(_self: InspectorPanel): InspectorMode
		if currentMode == "rig" then
			return "rig"
		end
		if currentMode == "clip" then
			return "clip"
		end
		local hasSelection = state:getSelectedKeyframe() ~= nil or state.selectedJointId ~= nil
		return if hasSelection then "selection" else "clip"
	end

	function panel.refresh(self: InspectorPanel)
		clearBody()
		local effective = self:getEffectiveMode()

		headerRigIcon.Visible = effective == "rig"
		headerClipIcon.Visible = effective == "clip"
		rigModeBtn.setActive(effective == "rig")
		clipModeBtn.setActive(effective == "clip")

		if effective == "rig" then
			headerTitle.Text = "RIG STUDIO"
			RigStudioSection.render(scroll, state, actions.rigStudio, function(fn: () -> ())
				table.insert(cleanupCallbacks, fn)
			end)
		elseif effective == "clip" then
			renderClipInspector()
		else
			local selectedKf = state:getSelectedKeyframe()
			if selectedKf ~= nil then
				renderKeyframeInspector(selectedKf)
			elseif state.selectedJointId ~= nil then
				renderJointInspector(state.selectedJointId)
			end
		end
	end

	function panel.destroy(_self: InspectorPanel)
		clearBody()
		rigModeBtn.destroy()
		clipModeBtn.destroy()
		root:Destroy()
	end

	return panel
end

return InspectorPanel
