--!strict
-- Orquestador principal de la interfaz de NyxAnimations:
-- layout responsivo, evaluación real de poses en vivo, gizmos 3D, Undo/Redo,
-- guardado/carga/exportación KeyframeSequence, Selection y limpieza.

local RunService = game:GetService("RunService")
local Selection = game:GetService("Selection")

local RigScanner = require(script.Parent.Parent.Domain.RigScanner)
local TimelineState = require(script.Parent.Parent.Domain.TimelineState)
local RigControlConfig = require(script.Parent.Parent.Domain.RigControlConfig)
local RigController = require(script.Parent.Parent.Studio.RigController)
local PoseGizmo = require(script.Parent.Parent.Studio.PoseGizmo)
local ControlViewport = require(script.Parent.Parent.Studio.ControlViewport)
local RigConfigStore = require(script.Parent.Parent.Studio.RigConfigStore)
local ClipSerializer = require(script.Parent.Parent.Studio.ClipSerializer)
local Theme = require(script.Parent.Parent.Theme)
local Components = require(script.Parent.Components)
local EmptyState = require(script.Parent.EmptyState)
local TransportBar = require(script.Parent.TransportBar)
local TrackTree = require(script.Parent.TrackTree)
local TimelineView = require(script.Parent.TimelineView)
local InspectorPanel = require(script.Parent.InspectorPanel)

export type MainPanel = {
	root: Frame,
	setVisible: (self: MainPanel, visible: boolean) -> (),
	undo: (self: MainPanel) -> (),
	redo: (self: MainPanel) -> (),
	togglePlayPause: (self: MainPanel) -> (),
	captureSelectedKeyframe: (self: MainPanel) -> (),
	saveClip: (self: MainPanel) -> (),
	destroy: (self: MainPanel) -> (),
}

type NarrowTab = "tracks" | "timeline" | "inspector"

local ULTRA_WIDE_BREAKPOINT = 940
local WIDE_BREAKPOINT = 760
local MEDIUM_BREAKPOINT = 520
local TRANSPORT_HEIGHT = 40
local TABS_HEIGHT = 30
local STATUS_HEIGHT = 26
local TREE_WIDTH_WIDE = 216
local TREE_WIDTH_MEDIUM = 176
local INSPECTOR_WIDTH = 224

local MainPanel = {}

function MainPanel.new(parent: Instance, pluginObj: Plugin?): MainPanel
	local state = TimelineState.new()
	local rigController = RigController.new()

	local root = Instance.new("Frame")
	root.Name = "NyxAnimationsPanel"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Theme.Background
	root.BorderSizePixel = 0
	root.ClipsDescendants = true

	-- Capa de captura de arrastre para scrubbing y arrastre de keyframes dentro de DockWidgetPluginGui
	local dragOverlay = Instance.new("Frame")
	dragOverlay.Name = "DragOverlay"
	dragOverlay.Size = UDim2.fromScale(1, 1)
	dragOverlay.BackgroundTransparency = 1
	dragOverlay.Active = true
	dragOverlay.Visible = false
	dragOverlay.ZIndex = 100
	dragOverlay.Parent = root

	local activeDragMove: ((x: number) -> ())? = nil
	local activeDragEnd: (() -> ())? = nil

	local function endDrag()
		dragOverlay.Visible = false
		local onEnd = activeDragEnd
		activeDragMove = nil
		activeDragEnd = nil
		if onEnd ~= nil then
			onEnd()
		end
	end

	local function startHorizontalDrag(onMove: (x: number) -> (), onEnd: () -> ())
		activeDragMove = onMove
		activeDragEnd = onEnd
		dragOverlay.Visible = true
	end

	-- Contenedor del editor (visible cuando hay un rig activo)
	local workspaceRoot = Instance.new("Frame")
	workspaceRoot.Name = "WorkspaceRoot"
	workspaceRoot.Size = UDim2.fromScale(1, 1)
	workspaceRoot.BackgroundColor3 = Theme.Background
	workspaceRoot.BorderSizePixel = 0
	workspaceRoot.Visible = false
	workspaceRoot.Parent = root

	local connections: { RBXScriptConnection } = {}
	local rigConnections: { RBXScriptConnection } = {}
	local playbackConnection: RBXScriptConnection? = nil
	local activeTab: NarrowTab = "timeline"
	local isWidgetVisible = false
	local isFocusingFromTree = false
	local statusNoticeIsError = false
	local rigControlSet: RigControlConfig.RigControlSet? = nil
	local selectedControlId: string? = nil
	local rigControlsVisible = true

	local emptyState: EmptyState.EmptyState
	local inspectorPanel: InspectorPanel.InspectorPanel
	local transportBar: TransportBar.TransportBar
	local updateResponsiveLayout: () -> ()

	local function clearRigWatchers()
		for _, conn in rigConnections do
			conn:Disconnect()
		end
		table.clear(rigConnections)
	end

	local function stopPlaybackLoop()
		if playbackConnection ~= nil then
			playbackConnection:Disconnect()
			playbackConnection = nil
		end
	end

	local function setNotice(message: string?, isError: boolean?)
		statusNoticeIsError = isError == true
		state:setStatusMessage(message)
	end

	local function evaluateRigPose(resetUnkeyed: boolean?)
		if state.rigInfo == nil or not isWidgetVisible then
			return
		end
		rigController:applyEvaluatedPose(state.keyframes :: any, state.playheadTime, resetUnkeyed)
	end

	local function captureJointKeyframe(jointId: string)
		local joint = state:getJointById(jointId)
		if joint == nil then
			return
		end
		state:setPlaying(false)
		local liveTransform = rigController:readLiveTransform(joint)
		rigController:applyJointTransform(jointId, liveTransform)
		state:addOrUpdateKeyframeAtPlayhead(jointId, liveTransform)
		setNotice(nil, false)
	end

	local function performUndo()
		if state.rigInfo == nil then
			return
		end
		if state:undo() then
			evaluateRigPose(true)
			setNotice("Acción deshecha.", false)
		end
	end

	local function performRedo()
		if state.rigInfo == nil then
			return
		end
		if state:redo() then
			evaluateRigPose(true)
			setNotice("Acción rehecha.", false)
		end
	end

	local function performSaveClip(): KeyframeSequence?
		local rigInfo = state.rigInfo
		if rigInfo == nil then
			return nil
		end
		state:setPlaying(false)
		local sequence, errMsg = ClipSerializer.saveToRig(rigInfo, state:captureSnapshot())
		if sequence == nil then
			setNotice(errMsg or "No se pudo guardar el clip.", true)
			return nil
		end
		setNotice(string.format("Guardado '%s' en AnimSaves.", sequence.Name), false)
		inspectorPanel:refresh()
		return sequence
	end

	local function performExportClip()
		local sequence = performSaveClip()
		if sequence == nil then
			return
		end
		local ok, errMsg = ClipSerializer.exportToRoblox(pluginObj, sequence)
		if not ok then
			setNotice(errMsg or "Error al abrir la ventana de exportación.", true)
			return
		end
		setNotice(string.format("'%s' listo para publicar en Roblox.", sequence.Name), false)
	end

	local function performLoadClip(sequence: KeyframeSequence)
		local rigInfo = state.rigInfo
		if rigInfo == nil then
			return
		end
		state:setPlaying(false)
		local snapshot, notice = ClipSerializer.loadFromSequence(sequence, rigInfo)
		if snapshot == nil then
			setNotice(notice or "No se pudo cargar el clip.", true)
			return
		end
		state:loadClipSnapshot(snapshot, true)
		evaluateRigPose(true)
		if notice ~= nil then
			setNotice(string.format("Cargado '%s'. %s", snapshot.clipName, notice), false)
		else
			setNotice(string.format("Clip '%s' cargado desde AnimSaves.", snapshot.clipName), false)
		end
	end

	local controlViewport: ControlViewport.ControlViewport

	local function syncControlViewport()
		if controlViewport == nil then
			return
		end
		local shouldShow = isWidgetVisible and rigControlsVisible and not state.isPlaying and state.rigInfo ~= nil
		controlViewport:render(state.rigInfo, rigControlSet, selectedControlId, shouldShow)
	end

	local poseGizmo = PoseGizmo.new(rigController, function()
		state:setPlaying(false)
	end, function(jointIds: { string }, committed: boolean)
		if committed and state.autoKey then
			if #jointIds > 1 then
				state:beginHistoryBatch()
				for _, jid in jointIds do
					captureJointKeyframe(jid)
				end
				state:commitHistoryBatch()
			elseif #jointIds == 1 then
				captureJointKeyframe(jointIds[1])
			end
		elseif inspectorPanel ~= nil then
			inspectorPanel:refresh()
		end
	end)

	local function syncGizmoTarget()
		if not isWidgetVisible or state.isPlaying or state.rigInfo == nil then
			poseGizmo:setTarget(nil, state.gizmoMode, false)
			return
		end

		local selectedJoint = if state.selectedJointId ~= nil then state:getJointById(state.selectedJointId) else nil
		if selectedJoint == nil then
			poseGizmo:setTarget(nil, state.gizmoMode, false)
			return
		end

		local selectedCtrl = if rigControlSet ~= nil
			then RigControlConfig.findControlById(rigControlSet, selectedControlId)
			else nil
		local ctrlOwnsJoint = selectedCtrl ~= nil and selectedCtrl.jointIds[1] == selectedJoint.id

		if ctrlOwnsJoint and selectedCtrl ~= nil and selectedCtrl.locked then
			poseGizmo:setTarget(nil, state.gizmoMode, false)
			return
		end

		local extraJoints: { RigScanner.JointInfo }? = nil
		if ctrlOwnsJoint and selectedCtrl ~= nil and #selectedCtrl.jointIds > 1 then
			local extras: { RigScanner.JointInfo } = {}
			for i = 2, #selectedCtrl.jointIds do
				local extra = state:getJointById(selectedCtrl.jointIds[i])
				if extra ~= nil then
					table.insert(extras, extra)
				end
			end
			if #extras > 0 then
				extraJoints = extras
			end
		end

		poseGizmo:setTarget(selectedJoint, state.gizmoMode, true, extraJoints)
	end

	local function selectRigControl(controlId: string)
		if rigControlSet == nil then
			return
		end
		local ctrl = RigControlConfig.findControlById(rigControlSet, controlId)
		if ctrl == nil then
			return
		end
		if ctrl.locked then
			selectedControlId = controlId
			controlViewport:setSelectedControl(controlId)
			syncGizmoTarget()
			setNotice(string.format("Control '%s' está bloqueado.", ctrl.name), false)
			if inspectorPanel ~= nil and inspectorPanel:getEffectiveMode() == "rig" then
				inspectorPanel:refresh()
			end
			return
		end

		selectedControlId = controlId
		controlViewport:setSelectedControl(controlId)
		setNotice(string.format("Control '%s' seleccionado.", ctrl.name), false)
		if #ctrl.jointIds > 0 then
			state:selectJoint(ctrl.jointIds[1])
		else
			syncGizmoTarget()
			if inspectorPanel ~= nil then
				inspectorPanel:refresh()
			end
		end
	end

	controlViewport = ControlViewport.new(function(controlId: string)
		selectRigControl(controlId)
	end)

	local function syncSelectionCandidate()
		if state.rigInfo ~= nil then
			return
		end
		local candidate, errMsg = RigScanner.findRigFromInstances(Selection:Get())
		emptyState:setCandidate(candidate, errMsg, state.statusMessage)
	end

	local function bindRig(model: Model)
		clearRigWatchers()
		stopPlaybackLoop()
		poseGizmo:setTarget(nil, state.gizmoMode, false)
		statusNoticeIsError = false

		if not RigScanner.isRigAlive(model) then
			rigController:bind(nil)
			state:setRig(nil, "El rig seleccionado ya no existe en la escena.")
			syncSelectionCandidate()
			return
		end

		local rigInfo = RigScanner.scanRig(model)
		if #rigInfo.joints == 0 then
			rigController:bind(nil)
			state:setRig(nil, "El modelo seleccionado no contiene Motor6D activos.")
			syncSelectionCandidate()
			return
		end

		rigController:bind(rigInfo)
		local savedControls = RigConfigStore.load(pluginObj, rigInfo)
		rigControlSet = if savedControls ~= nil then savedControls else RigConfigStore.createDefaultForRig(rigInfo)
		selectedControlId = nil
		state:setRig(rigInfo, nil)

		local function handleRigRemoved()
			if not RigScanner.isRigAlive(model) then
				clearRigWatchers()
				stopPlaybackLoop()
				poseGizmo:setTarget(nil, state.gizmoMode, false)
				rigControlSet = nil
				selectedControlId = nil
				controlViewport:setVisible(false)
				rigController:bind(nil)
				state:setRig(nil, "El rig activo fue eliminado o desconectado de la escena.")
				syncSelectionCandidate()
			end
		end

		table.insert(rigConnections, model.AncestryChanged:Connect(handleRigRemoved))
		table.insert(rigConnections, model.Destroying:Connect(handleRigRemoved))
	end

	emptyState = EmptyState.new(root, function(model: Model)
		bindRig(model)
	end)

	transportBar = TransportBar.new(workspaceRoot, state, {
		onChangeRig = function()
			clearRigWatchers()
			stopPlaybackLoop()
			poseGizmo:setTarget(nil, state.gizmoMode, false)
			rigControlSet = nil
			selectedControlId = nil
			controlViewport:setVisible(false)
			rigController:bind(nil)
			statusNoticeIsError = false
			state:setRig(nil, nil)
			syncSelectionCandidate()
		end,
		onUndo = performUndo,
		onRedo = performRedo,
		onOpenRigStudio = function()
			local isNarrow = root.AbsoluteSize.X < MEDIUM_BREAKPOINT
			if isNarrow then
				activeTab = "inspector"
				inspectorPanel:setMode("rig")
				updateResponsiveLayout()
			else
				if not state.inspectorOpen then
					inspectorPanel:setMode("rig", true)
					state:setInspectorOpen(true)
					inspectorPanel:refresh()
				else
					local nextMode: InspectorPanel.InspectorMode = if inspectorPanel:getEffectiveMode() == "rig"
						then "selection"
						else "rig"
					inspectorPanel:setMode(nextMode)
				end
			end
			transportBar:refresh()
		end,
		onOpenClip = function()
			local isNarrow = root.AbsoluteSize.X < MEDIUM_BREAKPOINT
			if isNarrow then
				activeTab = "inspector"
				inspectorPanel:setMode("clip")
				updateResponsiveLayout()
			else
				if not state.inspectorOpen then
					inspectorPanel:setMode("clip", true)
					state:setInspectorOpen(true)
					inspectorPanel:refresh()
				else
					local nextMode: InspectorPanel.InspectorMode = if inspectorPanel:getEffectiveMode() == "clip"
						then "selection"
						else "clip"
					inspectorPanel:setMode(nextMode)
				end
			end
			transportBar:refresh()
		end,
		onSaveClip = function()
			performSaveClip()
		end,
		isRigStudioActive = function(): boolean
			if inspectorPanel == nil then
				return false
			end
			local isNarrow = root.AbsoluteSize.X < MEDIUM_BREAKPOINT
			local inspectorVisible = if isNarrow then activeTab == "inspector" else state.inspectorOpen
			return inspectorVisible and inspectorPanel:getEffectiveMode() == "rig"
		end,
		isClipViewActive = function(): boolean
			if inspectorPanel == nil then
				return false
			end
			local isNarrow = root.AbsoluteSize.X < MEDIUM_BREAKPOINT
			local inspectorVisible = if isNarrow then activeTab == "inspector" else state.inspectorOpen
			return inspectorVisible and inspectorPanel:getEffectiveMode() == "clip"
		end,
	})

	-- Barra de pestañas para modo estrecho (< 520 px)
	local compactTabBar = Instance.new("Frame")
	compactTabBar.Name = "CompactTabBar"
	compactTabBar.Position = UDim2.fromOffset(0, TRANSPORT_HEIGHT)
	compactTabBar.Size = UDim2.new(1, 0, 0, TABS_HEIGHT)
	compactTabBar.BackgroundColor3 = Theme.Panel
	compactTabBar.BorderSizePixel = 0
	compactTabBar.Visible = false
	compactTabBar.Parent = workspaceRoot
	Components.addPadding(compactTabBar, 3, 8, 3, 8)

	local tabRow = Instance.new("Frame")
	tabRow.Name = "Tabs"
	tabRow.Size = UDim2.fromScale(1, 1)
	tabRow.BackgroundTransparency = 1
	tabRow.Parent = compactTabBar

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.Parent = tabRow

	local tabDivider = Components.createHairline("TabDivider", false)
	tabDivider.Position = UDim2.new(0, 0, 1, -1)
	tabDivider.Parent = compactTabBar

	local tracksTabBtn = Components.createButton({
		name = "TabTracks",
		text = "Pistas",
		height = 22,
		textSize = 11,
		pill = true,
		layoutOrder = 1,
		onClick = function()
			activeTab = "tracks"
			updateResponsiveLayout()
		end,
	})
	tracksTabBtn.button.Parent = tabRow

	local timelineTabBtn = Components.createButton({
		name = "TabTimeline",
		text = "Timeline",
		height = 22,
		textSize = 11,
		pill = true,
		layoutOrder = 2,
		onClick = function()
			activeTab = "timeline"
			updateResponsiveLayout()
		end,
	})
	timelineTabBtn.button.Parent = tabRow

	local inspectorTabBtn = Components.createButton({
		name = "TabInspector",
		text = "Inspector",
		height = 22,
		textSize = 11,
		pill = true,
		layoutOrder = 3,
		onClick = function()
			activeTab = "inspector"
			updateResponsiveLayout()
		end,
	})
	inspectorTabBtn.button.Parent = tabRow

	-- Cuerpo central (Árbol + Timeline + Inspector)
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(0, TRANSPORT_HEIGHT)
	body.Size = UDim2.new(1, 0, 1, -(TRANSPORT_HEIGHT + STATUS_HEIGHT))
	body.BackgroundColor3 = Theme.Background
	body.BorderSizePixel = 0
	body.ClipsDescendants = true
	body.Parent = workspaceRoot

	local trackTree = TrackTree.new(body, state, function(joint: RigScanner.JointInfo)
		if joint.part1.Parent ~= nil then
			isFocusingFromTree = true
			Selection:Set({ joint.part1 })
			isFocusingFromTree = false
		end
	end, captureJointKeyframe)

	local timelineView = TimelineView.new(body, state, startHorizontalDrag)

	inspectorPanel = InspectorPanel.new(body, state, {
		readJointTransform = function(jointId: string): CFrame
			local joint = state:getJointById(jointId)
			if joint == nil then
				return CFrame.identity
			end
			return rigController:readLiveTransform(joint)
		end,
		applyJointTransform = function(jointId: string, transform: CFrame, commitAutoKey: boolean)
			state:setPlaying(false)
			rigController:applyJointTransform(jointId, transform)
			if commitAutoKey and state.autoKey then
				state:addOrUpdateKeyframeAtPlayhead(jointId, transform)
			end
		end,
		captureJointKeyframe = captureJointKeyframe,
		resetJoint = function(jointId: string)
			state:setPlaying(false)
			rigController:resetJoint(jointId)
			if state.autoKey and state.keyframes[jointId] ~= nil then
				state:addOrUpdateKeyframeAtPlayhead(jointId, CFrame.identity)
			end
		end,
		resetAllRig = function()
			state:setPlaying(false)
			rigController:restoreRestPose()
		end,
		deleteSelectedKeyframe = function()
			local affectedJointId, nowEmpty = state:deleteSelectedKeyframe()
			if affectedJointId ~= nil and nowEmpty then
				rigController:resetJoint(affectedJointId)
			end
		end,
		saveClip = function()
			performSaveClip()
		end,
		exportClip = function()
			performExportClip()
		end,
		listSavedClips = function(): { InspectorPanel.SavedClipEntry }
			local rigInfo = state.rigInfo
			if rigInfo == nil then
				return {}
			end
			local clips = ClipSerializer.listSavedClips(rigInfo.model)
			local entries: { InspectorPanel.SavedClipEntry } = {}
			for _, seq in clips do
				table.insert(entries, {
					name = seq.Name,
					sequence = seq,
				})
			end
			return entries
		end,
		loadSavedClip = performLoadClip,
		rigStudio = {
			getControlSet = function(): RigControlConfig.RigControlSet?
				return rigControlSet
			end,
			getSelectedControlId = function(): string?
				return selectedControlId
			end,
			areControlsVisible = function(): boolean
				return rigControlsVisible
			end,
			setControlsVisible = function(visible: boolean)
				rigControlsVisible = visible
				syncControlViewport()
				inspectorPanel:refresh()
			end,
			selectControl = selectRigControl,
			toggleGroupVisible = function(groupName: string)
				if rigControlSet == nil then
					return
				end
				rigControlSet.hiddenGroups[groupName] = not rigControlSet.hiddenGroups[groupName]
				syncControlViewport()
				inspectorPanel:refresh()
			end,
			mutateControl = function(controlId: string, mutator: (control: RigControlConfig.RigControl) -> ())
				if rigControlSet == nil then
					return
				end
				local ctrl = RigControlConfig.findControlById(rigControlSet, controlId)
				if ctrl == nil then
					return
				end
				mutator(ctrl)
				syncControlViewport()
				syncGizmoTarget()
				inspectorPanel:refresh()
			end,
			addCustomControl = function()
				local rigInfo = state.rigInfo
				if rigInfo == nil or rigControlSet == nil or #rigInfo.joints == 0 then
					return
				end
				local targetJoint = if state.selectedJointId ~= nil
					then state:getJointById(state.selectedJointId)
					else nil
				if targetJoint == nil then
					targetJoint = rigInfo.joints[1]
				end
				if targetJoint == nil then
					return
				end
				local created = RigControlConfig.createCustomControl(rigControlSet, {
					id = targetJoint.id,
					name = targetJoint.name,
					part0Name = targetJoint.part0.Name,
					part1Name = targetJoint.part1.Name,
					parentId = targetJoint.parentId,
					hasChildren = targetJoint.hasChildren,
				}, nil)
				selectedControlId = created.id
				syncControlViewport()
				syncGizmoTarget()
				setNotice(string.format("Control '%s' añadido.", created.name), false)
				inspectorPanel:refresh()
			end,
			removeControl = function(controlId: string)
				if rigControlSet == nil then
					return
				end
				if RigControlConfig.removeControl(rigControlSet, controlId) then
					if selectedControlId == controlId then
						selectedControlId = nil
					end
					syncControlViewport()
					syncGizmoTarget()
					setNotice("Controlador eliminado.", false)
					inspectorPanel:refresh()
				end
			end,
			toggleSelectedJointBinding = function(controlId: string, jointId: string)
				if rigControlSet == nil then
					return
				end
				local ctrl = RigControlConfig.findControlById(rigControlSet, controlId)
				if ctrl == nil then
					return
				end
				if RigControlConfig.toggleJointBinding(ctrl, jointId) then
					syncControlViewport()
					syncGizmoTarget()
					inspectorPanel:refresh()
				end
			end,
			saveRigConfig = function()
				local rigInfo = state.rigInfo
				if rigInfo == nil or rigControlSet == nil then
					return
				end
				local ok, err = RigConfigStore.save(pluginObj, rigInfo, rigControlSet)
				if not ok then
					setNotice(err or "No se pudo guardar la configuración.", true)
					return
				end
				setNotice(string.format("Configuración de rig '%s' guardada.", rigInfo.name), false)
			end,
			loadRigConfig = function()
				local rigInfo = state.rigInfo
				if rigInfo == nil then
					return
				end
				local loaded, notice = RigConfigStore.load(pluginObj, rigInfo)
				if loaded == nil then
					setNotice(notice or "No hay configuración guardada.", true)
					return
				end
				rigControlSet = loaded
				selectedControlId = nil
				syncControlViewport()
				syncGizmoTarget()
				setNotice(notice or "Configuración de controladores cargada.", false)
				inspectorPanel:refresh()
			end,
			resetRigPreset = function()
				local rigInfo = state.rigInfo
				if rigInfo == nil then
					return
				end
				rigControlSet = RigConfigStore.createDefaultForRig(rigInfo)
				selectedControlId = nil
				syncControlViewport()
				syncGizmoTarget()
				setNotice(string.format("Preset %s restaurado.", rigInfo.rigType), false)
				inspectorPanel:refresh()
			end,
		},
		onModeChanged = function()
			transportBar:refresh()
		end,
	})

	-- Barra de estado inferior (26 px)
	local statusBar = Instance.new("Frame")
	statusBar.Name = "StatusBar"
	statusBar.AnchorPoint = Vector2.new(0, 1)
	statusBar.Position = UDim2.fromScale(0, 1)
	statusBar.Size = UDim2.new(1, 0, 0, STATUS_HEIGHT)
	statusBar.BackgroundColor3 = Theme.Panel
	statusBar.BorderSizePixel = 0
	statusBar.Parent = workspaceRoot

	local statusTopLine = Components.createHairline("TopLine", false)
	statusTopLine.Parent = statusBar

	local statusContent = Instance.new("Frame")
	statusContent.Name = "Content"
	statusContent.Position = UDim2.fromOffset(0, 1)
	statusContent.Size = UDim2.new(1, 0, 1, -1)
	statusContent.BackgroundTransparency = 1
	statusContent.Parent = statusBar
	Components.addPadding(statusContent, 0, 10, 0, 10)

	local statusSummary = Components.createLabel("Summary", "0 joints · 0 keyframes · 60 FPS", 11, Theme.TextMuted)
	statusSummary.Size = UDim2.new(1, -104, 1, 0)
	statusSummary.Parent = statusContent

	local zoomGroup = Instance.new("Frame")
	zoomGroup.Name = "ZoomGroup"
	zoomGroup.AnchorPoint = Vector2.new(1, 0.5)
	zoomGroup.Position = UDim2.fromScale(1, 0.5)
	zoomGroup.Size = UDim2.fromScale(0, 1)
	zoomGroup.AutomaticSize = Enum.AutomaticSize.X
	zoomGroup.BackgroundTransparency = 1
	zoomGroup.Parent = statusContent

	local zoomLayout = Instance.new("UIListLayout")
	zoomLayout.FillDirection = Enum.FillDirection.Horizontal
	zoomLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	zoomLayout.Padding = UDim.new(0, 4)
	zoomLayout.SortOrder = Enum.SortOrder.LayoutOrder
	zoomLayout.Parent = zoomGroup

	local zoomOutBtn = Components.createButton({
		name = "ZoomOut",
		text = "-",
		width = 20,
		height = 18,
		textSize = 12,
		layoutOrder = 1,
		onClick = function()
			state:setZoom(state.zoom - 0.25)
		end,
	})
	zoomOutBtn.button.Parent = zoomGroup

	local zoomResetBtn = Components.createButton({
		name = "ZoomReset",
		text = "100%",
		width = 42,
		height = 18,
		textSize = 10,
		pill = true,
		layoutOrder = 2,
		onClick = function()
			state:setZoom(1.0)
		end,
	})
	zoomResetBtn.button.Parent = zoomGroup

	local zoomInBtn = Components.createButton({
		name = "ZoomIn",
		text = "+",
		width = 20,
		height = 18,
		textSize = 12,
		layoutOrder = 3,
		onClick = function()
			state:setZoom(state.zoom + 0.25)
		end,
	})
	zoomInBtn.button.Parent = zoomGroup

	local function refreshStatusBar()
		local rigInfo = state.rigInfo
		local jointCount = if rigInfo ~= nil then #rigInfo.joints else 0
		local kfCount = state:getTotalKeyframeCount()
		local baseStats = string.format("%d joints · %d keyframes · %d FPS", jointCount, kfCount, state.fps)

		if state.statusMessage ~= nil and state.statusMessage ~= "" then
			statusSummary.Text = string.format("%s  ·  %s", state.statusMessage, baseStats)
			statusSummary.TextColor3 = if statusNoticeIsError then Theme.Error else Theme.Accent
		else
			statusSummary.Text = baseStats
			statusSummary.TextColor3 = Theme.TextMuted
		end

		zoomResetBtn.setText(string.format("%d%%", math.floor(state.zoom * 100 + 0.5)))
	end

	updateResponsiveLayout = function()
		local width = root.AbsoluteSize.X
		local isWide = width >= WIDE_BREAKPOINT
		local isMedium = width >= MEDIUM_BREAKPOINT and width < WIDE_BREAKPOINT
		local isNarrow = width < MEDIUM_BREAKPOINT

		local tier: TransportBar.WidthTier = if width >= ULTRA_WIDE_BREAKPOINT
			then "ultra"
			elseif isWide then "wide"
			elseif isMedium then "medium"
			else "narrow"
		transportBar:setWidthTier(tier)
		transportBar:refresh()
		compactTabBar.Visible = isNarrow

		local bodyTop = if isNarrow then TRANSPORT_HEIGHT + TABS_HEIGHT else TRANSPORT_HEIGHT
		body.Position = UDim2.fromOffset(0, bodyTop)
		body.Size = UDim2.new(1, 0, 1, -(bodyTop + STATUS_HEIGHT))

		if isWide then
			local inspectorWidth = if state.inspectorOpen then INSPECTOR_WIDTH else 0
			trackTree.root.Visible = true
			trackTree.root.Position = UDim2.fromOffset(0, 0)
			trackTree.root.Size = UDim2.new(0, TREE_WIDTH_WIDE, 1, 0)
			trackTree.root.ZIndex = 1

			timelineView.root.Visible = true
			timelineView.root.Position = UDim2.fromOffset(TREE_WIDTH_WIDE, 0)
			timelineView.root.Size = UDim2.new(1, -(TREE_WIDTH_WIDE + inspectorWidth), 1, 0)
			timelineView.root.ZIndex = 1

			inspectorPanel.root.Visible = state.inspectorOpen
			inspectorPanel.root.Position = UDim2.new(1, -INSPECTOR_WIDTH, 0, 0)
			inspectorPanel.root.Size = UDim2.new(0, INSPECTOR_WIDTH, 1, 0)
			inspectorPanel.root.ZIndex = 2
		elseif isMedium then
			trackTree.root.Visible = true
			trackTree.root.Position = UDim2.fromOffset(0, 0)
			trackTree.root.Size = UDim2.new(0, TREE_WIDTH_MEDIUM, 1, 0)
			trackTree.root.ZIndex = 1

			timelineView.root.Visible = true
			timelineView.root.Position = UDim2.fromOffset(TREE_WIDTH_MEDIUM, 0)
			timelineView.root.Size = UDim2.new(1, -TREE_WIDTH_MEDIUM, 1, 0)
			timelineView.root.ZIndex = 1

			inspectorPanel.root.Visible = state.inspectorOpen
			inspectorPanel.root.Position = UDim2.new(1, -INSPECTOR_WIDTH, 0, 0)
			inspectorPanel.root.Size = UDim2.new(0, INSPECTOR_WIDTH, 1, 0)
			inspectorPanel.root.ZIndex = 20
		else
			tracksTabBtn.setActive(activeTab == "tracks")
			timelineTabBtn.setActive(activeTab == "timeline")
			inspectorTabBtn.setActive(activeTab == "inspector")

			trackTree.root.Visible = activeTab == "tracks"
			trackTree.root.Position = UDim2.fromOffset(0, 0)
			trackTree.root.Size = UDim2.fromScale(1, 1)
			trackTree.root.ZIndex = 1

			timelineView.root.Visible = activeTab == "timeline"
			timelineView.root.Position = UDim2.fromOffset(0, 0)
			timelineView.root.Size = UDim2.fromScale(1, 1)
			timelineView.root.ZIndex = 1

			inspectorPanel.root.Visible = activeTab == "inspector"
			inspectorPanel.root.Position = UDim2.fromOffset(0, 0)
			inspectorPanel.root.Size = UDim2.fromScale(1, 1)
			inspectorPanel.root.ZIndex = 1
		end
	end

	-- Sincronización vertical entre árbol de pistas y timeline
	local syncingVerticalScroll = false
	table.insert(
		connections,
		trackTree.scrollFrame:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			if syncingVerticalScroll then
				return
			end
			syncingVerticalScroll = true
			timelineView.scrollFrame.CanvasPosition =
				Vector2.new(timelineView.scrollFrame.CanvasPosition.X, trackTree.scrollFrame.CanvasPosition.Y)
			syncingVerticalScroll = false
		end)
	)
	table.insert(
		connections,
		timelineView.scrollFrame:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			if syncingVerticalScroll then
				return
			end
			syncingVerticalScroll = true
			trackTree.scrollFrame.CanvasPosition = Vector2.new(0, timelineView.scrollFrame.CanvasPosition.Y)
			syncingVerticalScroll = false
		end)
	)

	-- Eventos del overlay de arrastre
	table.insert(
		connections,
		dragOverlay.InputChanged:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseMovement and activeDragMove ~= nil then
				activeDragMove(input.Position.X)
			end
		end)
	)
	table.insert(
		connections,
		dragOverlay.InputEnded:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseButton1 and activeDragMove ~= nil then
				endDrag()
			end
		end)
	)

	-- Reproducción bajo demanda (solo conectada a Heartbeat cuando state.isPlaying == true)
	local function syncPlaybackLoop()
		if state.isPlaying and isWidgetVisible and state.rigInfo ~= nil then
			if playbackConnection == nil then
				playbackConnection = RunService.Heartbeat:Connect(function(dt: number)
					if not state.isPlaying or not isWidgetVisible then
						stopPlaybackLoop()
						return
					end
					local nextTime = state.playheadTime + dt
					if nextTime >= state.duration then
						if state.loop then
							nextTime = nextTime % state.duration
							state:setPlayheadTime(nextTime, false)
						else
							state:setPlayheadTime(state.duration, false)
							state:setPlaying(false)
						end
					else
						state:setPlayheadTime(nextTime, false)
					end
				end)
			end
		else
			stopPlaybackLoop()
		end
	end

	local unsubscribe = state:subscribe(function(topic: TimelineState.ChangeTopic)
		if topic == "rig" then
			local hasRig = state.rigInfo ~= nil
			emptyState.root.Visible = not hasRig
			workspaceRoot.Visible = hasRig
			if hasRig then
				inspectorPanel:setMode("selection", true)
				transportBar:refresh()
				trackTree:refresh()
				timelineView:refreshAll()
				inspectorPanel:refresh()
				refreshStatusBar()
				updateResponsiveLayout()
			else
				syncSelectionCandidate()
			end
			syncPlaybackLoop()
			syncGizmoTarget()
			syncControlViewport()
		elseif topic == "playhead" then
			transportBar:refresh()
			timelineView:refreshPlayhead()
			evaluateRigPose(false)
			if not state.isPlaying then
				inspectorPanel:refresh()
			end
		elseif topic == "playback" then
			transportBar:refresh()
			syncPlaybackLoop()
			syncGizmoTarget()
			syncControlViewport()
			if not state.isPlaying then
				inspectorPanel:refresh()
			end
		elseif topic == "selection" then
			trackTree:refreshSelection()
			timelineView:refreshKeyframes()
			if inspectorPanel:getEffectiveMode() ~= "rig" then
				inspectorPanel:setMode("selection", true)
			end
			inspectorPanel:refresh()
			transportBar:refresh()
			syncGizmoTarget()
			controlViewport:setSelectedControl(selectedControlId)
		elseif topic == "keyframes" then
			timelineView:refreshKeyframes()
			inspectorPanel:refresh()
			transportBar:refresh()
			refreshStatusBar()
			evaluateRigPose(false)
		elseif topic == "settings" then
			transportBar:refresh()
			timelineView:refreshAll()
			inspectorPanel:refresh()
			refreshStatusBar()
			evaluateRigPose(false)
		elseif topic == "history" then
			transportBar:refresh()
		elseif topic == "ui" then
			transportBar:refresh()
			trackTree:refresh()
			timelineView:refreshAll()
			refreshStatusBar()
			updateResponsiveLayout()
			syncGizmoTarget()
		end
	end)

	-- Escuchar cambios de selección en Studio
	table.insert(
		connections,
		Selection.SelectionChanged:Connect(function()
			if not isWidgetVisible then
				return
			end
			if state.rigInfo == nil then
				syncSelectionCandidate()
				return
			end
			if isFocusingFromTree then
				return
			end
			local selected = Selection:Get()
			if #selected == 1 then
				local chosen = selected[1]
				for _, joint in state.rigInfo.joints do
					if joint.part1 == chosen or joint.motor == chosen then
						state:selectJoint(joint.id)
						return
					end
				end
			end
		end)
	)

	table.insert(
		connections,
		root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if state.rigInfo ~= nil then
				updateResponsiveLayout()
			end
		end)
	)

	root.Parent = parent

	local panel = {} :: MainPanel
	panel.root = root

	function panel.setVisible(_self: MainPanel, visible: boolean)
		isWidgetVisible = visible
		if not visible then
			endDrag()
			state:setPlaying(false)
			stopPlaybackLoop()
			poseGizmo:setTarget(nil, state.gizmoMode, false)
			controlViewport:setVisible(false)
			rigController:restoreRestPose()
		else
			syncSelectionCandidate()
			if state.rigInfo ~= nil then
				updateResponsiveLayout()
				timelineView:refreshAll()
				evaluateRigPose(false)
				syncGizmoTarget()
				syncControlViewport()
			end
		end
	end

	function panel.undo(_self: MainPanel)
		performUndo()
	end

	function panel.redo(_self: MainPanel)
		performRedo()
	end

	function panel.togglePlayPause(_self: MainPanel)
		if state.rigInfo == nil then
			return
		end
		if not state.isPlaying and state.playheadTime >= state.duration - 0.001 then
			state:setPlayheadTime(0, false)
		end
		state:setPlaying(not state.isPlaying)
	end

	function panel.captureSelectedKeyframe(_self: MainPanel)
		if state.rigInfo == nil or state.selectedJointId == nil then
			return
		end
		captureJointKeyframe(state.selectedJointId)
	end

	function panel.saveClip(_self: MainPanel)
		performSaveClip()
	end

	function panel.destroy(_self: MainPanel)
		endDrag()
		stopPlaybackLoop()
		clearRigWatchers()
		unsubscribe()
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)

		controlViewport:destroy()
		poseGizmo:destroy()
		rigController:destroy()

		tracksTabBtn.destroy()
		timelineTabBtn.destroy()
		inspectorTabBtn.destroy()
		zoomOutBtn.destroy()
		zoomResetBtn.destroy()
		zoomInBtn.destroy()

		emptyState:destroy()
		transportBar:destroy()
		trackTree:destroy()
		timelineView:destroy()
		inspectorPanel:destroy()
		state:destroy()
		root:Destroy()
	end

	syncSelectionCandidate()
	return panel
end

return MainPanel
