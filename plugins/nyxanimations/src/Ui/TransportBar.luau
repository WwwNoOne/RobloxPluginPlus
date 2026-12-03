--!strict
-- Barra superior de transporte, gizmo, historial y acceso directo a Clip/Guardar.

local TimelineState = require(script.Parent.Parent.Domain.TimelineState)
local Theme = require(script.Parent.Parent.Theme)
local Components = require(script.Parent.Components)

export type WidthTier = "ultra" | "wide" | "medium" | "narrow"

export type TransportActions = {
	onChangeRig: () -> (),
	onUndo: () -> (),
	onRedo: () -> (),
	onOpenRigStudio: () -> (),
	onOpenClip: () -> (),
	onSaveClip: () -> (),
	isRigStudioActive: () -> boolean,
	isClipViewActive: () -> boolean,
}

export type TransportBar = {
	root: Frame,
	setWidthTier: (self: TransportBar, tier: WidthTier) -> (),
	refresh: (self: TransportBar) -> (),
	destroy: (self: TransportBar) -> (),
}

local TransportBar = {}

local function formatTimeDisplay(state: TimelineState.TimelineState): string
	if state.showFrames then
		local currentFrame = math.floor(state.playheadTime * state.fps + 0.5)
		local totalFrames = math.floor(state.duration * state.fps + 0.5)
		return string.format("f%d / %d", currentFrame, totalFrames)
	end
	return string.format("%.2fs / %.2fs", state.playheadTime, state.duration)
end

local function cycleGizmoMode(current: TimelineState.GizmoMode): TimelineState.GizmoMode
	if current == "rotate" then
		return "move"
	elseif current == "move" then
		return "off"
	end
	return "rotate"
end

local function gizmoLabel(mode: TimelineState.GizmoMode, compact: boolean): string
	if mode == "rotate" then
		return if compact then "↻" else "↻ Rotar"
	elseif mode == "move" then
		return if compact then "✥" else "✥ Mover"
	end
	return if compact then "Off" else "Gizmo Off"
end

function TransportBar.new(parent: Instance, state: TimelineState.TimelineState, actions: TransportActions): TransportBar
	local root = Instance.new("Frame")
	root.Name = "TransportBar"
	root.Size = UDim2.new(1, 0, 0, 40)
	root.BackgroundColor3 = Theme.Panel
	root.BorderSizePixel = 0

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.new(1, 0, 1, -1)
	content.BackgroundTransparency = 1
	content.Parent = root
	Components.addPadding(content, 0, 10, 0, 10)

	local bottomBorder = Components.createHairline("BottomBorder", false)
	bottomBorder.Position = UDim2.new(0, 0, 1, -1)
	bottomBorder.Parent = root

	-- Grupo izquierdo: Rig activo + selector de gizmo + Undo/Redo
	local leftGroup = Instance.new("Frame")
	leftGroup.Name = "LeftGroup"
	leftGroup.Size = UDim2.fromScale(0.36, 1)
	leftGroup.BackgroundTransparency = 1
	leftGroup.ClipsDescendants = true
	leftGroup.Parent = content

	local leftLayout = Instance.new("UIListLayout")
	leftLayout.FillDirection = Enum.FillDirection.Horizontal
	leftLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	leftLayout.Padding = UDim.new(0, 5)
	leftLayout.SortOrder = Enum.SortOrder.LayoutOrder
	leftLayout.Parent = leftGroup

	local rigButton = Components.createButton({
		name = "RigSelector",
		text = "● Sin rig",
		height = 24,
		textSize = 11,
		pill = true,
		maxWidth = 112,
		layoutOrder = 1,
		onClick = actions.onChangeRig,
	})
	rigButton.button.Parent = leftGroup

	local gizmoBtn = Components.createButton({
		name = "GizmoMode",
		text = "↻ Rotar",
		height = 24,
		textSize = 11,
		pill = true,
		active = state.gizmoMode ~= "off",
		layoutOrder = 2,
		onClick = function()
			state:setGizmoMode(cycleGizmoMode(state.gizmoMode))
		end,
	})
	gizmoBtn.button.Parent = leftGroup

	local undoBtn = Components.createButton({
		name = "UndoButton",
		text = "↶",
		width = 24,
		height = 24,
		textSize = 13,
		disabled = not state:canUndo(),
		layoutOrder = 3,
		onClick = actions.onUndo,
	})
	undoBtn.button.Parent = leftGroup

	local redoBtn = Components.createButton({
		name = "RedoButton",
		text = "↷",
		width = 24,
		height = 24,
		textSize = 13,
		disabled = not state:canRedo(),
		layoutOrder = 4,
		onClick = actions.onRedo,
	})
	redoBtn.button.Parent = leftGroup

	-- Grupo central: Transporte y código de tiempo
	local centerGroup = Instance.new("Frame")
	centerGroup.Name = "CenterGroup"
	centerGroup.AnchorPoint = Vector2.new(0.5, 0.5)
	centerGroup.Position = UDim2.fromScale(0.5, 0.5)
	centerGroup.Size = UDim2.fromScale(0, 1)
	centerGroup.AutomaticSize = Enum.AutomaticSize.X
	centerGroup.BackgroundTransparency = 1
	centerGroup.Parent = content

	local centerLayout = Instance.new("UIListLayout")
	centerLayout.FillDirection = Enum.FillDirection.Horizontal
	centerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	centerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	centerLayout.Padding = UDim.new(0, 4)
	centerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	centerLayout.Parent = centerGroup

	local startBtn = Components.createButton({
		name = "JumpStart",
		text = "|<",
		width = 24,
		height = 24,
		textSize = 11,
		layoutOrder = 1,
		onClick = function()
			state:setPlaying(false)
			state:setPlayheadTime(0, false)
		end,
	})
	startBtn.button.Parent = centerGroup

	local prevBtn = Components.createButton({
		name = "PrevKeyframe",
		text = "<◆",
		width = 26,
		height = 24,
		textSize = 11,
		layoutOrder = 2,
		onClick = function()
			state:setPlaying(false)
			state:stepToPreviousKeyframe()
		end,
	})
	prevBtn.button.Parent = centerGroup

	local playBtn = Components.createButton({
		name = "PlayPause",
		text = "▶",
		height = 28,
		textSize = 12,
		circle = true,
		layoutOrder = 3,
		onClick = function()
			if not state.isPlaying and state.playheadTime >= state.duration - 0.001 then
				state:setPlayheadTime(0, false)
			end
			state:setPlaying(not state.isPlaying)
		end,
	})
	playBtn.button.Parent = centerGroup

	local nextBtn = Components.createButton({
		name = "NextKeyframe",
		text = "◆>",
		width = 26,
		height = 24,
		textSize = 11,
		layoutOrder = 4,
		onClick = function()
			state:setPlaying(false)
			state:stepToNextKeyframe()
		end,
	})
	nextBtn.button.Parent = centerGroup

	local endBtn = Components.createButton({
		name = "JumpEnd",
		text = ">|",
		width = 24,
		height = 24,
		textSize = 11,
		layoutOrder = 5,
		onClick = function()
			state:setPlaying(false)
			state:setPlayheadTime(state.duration, false)
		end,
	})
	endBtn.button.Parent = centerGroup

	local timeBtn = Components.createButton({
		name = "Timecode",
		text = "f0 / 60",
		height = 24,
		textSize = 11,
		pill = true,
		layoutOrder = 6,
		onClick = function()
			state:setShowFrames(not state.showFrames)
		end,
	})
	timeBtn.button.Parent = centerGroup

	-- Grupo derecho: Toggles de flujo + Clip + Guardar + Inspector (siempre visibles)
	local rightGroup = Instance.new("Frame")
	rightGroup.Name = "RightGroup"
	rightGroup.AnchorPoint = Vector2.new(1, 0)
	rightGroup.Position = UDim2.fromScale(1, 0)
	rightGroup.Size = UDim2.fromScale(0, 1)
	rightGroup.AutomaticSize = Enum.AutomaticSize.X
	rightGroup.BackgroundTransparency = 1
	rightGroup.Parent = content

	local rightLayout = Instance.new("UIListLayout")
	rightLayout.FillDirection = Enum.FillDirection.Horizontal
	rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rightLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rightLayout.Padding = UDim.new(0, 5)
	rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightLayout.Parent = rightGroup

	local autoKeyBtn = Components.createButton({
		name = "AutoKeyToggle",
		text = "◆ Auto",
		height = 24,
		textSize = 11,
		pill = true,
		active = state.autoKey,
		layoutOrder = 1,
		onClick = function()
			state:setAutoKey(not state.autoKey)
		end,
	})
	autoKeyBtn.button.Parent = rightGroup

	local loopBtn = Components.createButton({
		name = "LoopToggle",
		text = "↻ Loop",
		height = 24,
		textSize = 11,
		pill = true,
		active = state.loop,
		layoutOrder = 2,
		onClick = function()
			state:setLoop(not state.loop)
		end,
	})
	loopBtn.button.Parent = rightGroup

	local snapBtn = Components.createButton({
		name = "SnapToggle",
		text = "⊞ 60fps",
		height = 24,
		textSize = 11,
		pill = true,
		active = state.snap,
		layoutOrder = 3,
		onClick = function()
			state:setSnap(not state.snap)
		end,
	})
	snapBtn.button.Parent = rightGroup

	local rigStudioBtn = Components.createIconButton({
		name = "RigStudioButton",
		icon = "rig",
		text = "Rig",
		height = 24,
		textSize = 11,
		pill = true,
		layoutOrder = 4,
		onClick = actions.onOpenRigStudio,
	})
	rigStudioBtn.button.Parent = rightGroup

	local clipBtn = Components.createIconButton({
		name = "ClipButton",
		icon = "clip",
		text = "Clip",
		height = 24,
		textSize = 11,
		pill = true,
		layoutOrder = 5,
		onClick = actions.onOpenClip,
	})
	clipBtn.button.Parent = rightGroup

	local saveBtn = Components.createIconButton({
		name = "SaveButton",
		icon = "save",
		text = "Guardar",
		height = 24,
		textSize = 11,
		pill = true,
		primary = false,
		layoutOrder = 6,
		onClick = actions.onSaveClip,
	})
	saveBtn.button.Parent = rightGroup

	local inspectorBtn = Components.createButton({
		name = "InspectorToggle",
		text = "◫",
		width = 26,
		height = 24,
		textSize = 12,
		active = state.inspectorOpen,
		layoutOrder = 7,
		onClick = function()
			state:setInspectorOpen(not state.inspectorOpen)
		end,
	})
	inspectorBtn.button.Parent = rightGroup

	root.Parent = parent

	local widthTier: WidthTier = "ultra"
	local buttonHandles: { Components.ButtonHandle } = {
		rigButton,
		gizmoBtn,
		undoBtn,
		redoBtn,
		startBtn,
		prevBtn,
		playBtn,
		nextBtn,
		endBtn,
		timeBtn,
		autoKeyBtn,
		loopBtn,
		snapBtn,
		inspectorBtn,
	}

	local bar = {} :: TransportBar
	bar.root = root

	function bar.refresh(_self: TransportBar)
		local isUltra = widthTier == "ultra"
		local isWideOrUltra = widthTier == "ultra" or widthTier == "wide"
		local isNarrow = widthTier == "narrow"

		local rigInfo = state.rigInfo
		if rigInfo ~= nil then
			if isWideOrUltra then
				rigButton.setText(string.format("● %s (%s)", rigInfo.name, rigInfo.rigType))
			else
				rigButton.setText(string.format("● %s", rigInfo.name))
			end
		else
			rigButton.setText("● Sin rig")
		end

		gizmoBtn.setText(gizmoLabel(state.gizmoMode, not isWideOrUltra))
		gizmoBtn.setActive(state.gizmoMode ~= "off")

		undoBtn.setDisabled(not state:canUndo())
		redoBtn.setDisabled(not state:canRedo())

		playBtn.setText(if state.isPlaying then "⏸" else "▶")
		playBtn.setActive(state.isPlaying)
		timeBtn.setText(formatTimeDisplay(state))

		autoKeyBtn.setText(if isUltra then "◆ Auto" else "◆")
		autoKeyBtn.setActive(state.autoKey)

		loopBtn.setText(if isUltra then "↻ Loop" else "↻")
		loopBtn.setActive(state.loop)
		loopBtn.button.Visible = not isNarrow

		snapBtn.setText(if isUltra then string.format("⊞ %dfps", state.fps) else "⊞")
		snapBtn.setActive(state.snap)
		snapBtn.button.Visible = isUltra

		rigStudioBtn.setText(if isWideOrUltra then "Rig" else nil)
		rigStudioBtn.setActive(actions.isRigStudioActive())

		clipBtn.setText(if isWideOrUltra then "Clip" else nil)
		clipBtn.setActive(actions.isClipViewActive())

		local hasKeyframes = state:getTotalKeyframeCount() > 0
		saveBtn.setText(if isWideOrUltra then "Guardar" else nil)
		saveBtn.setPrimary(hasKeyframes)

		inspectorBtn.button.Visible = not isNarrow
		inspectorBtn.setActive(state.inspectorOpen)

		leftGroup.Visible = not isNarrow
		startBtn.button.Visible = isWideOrUltra
		endBtn.button.Visible = isWideOrUltra

		if isNarrow then
			centerGroup.AnchorPoint = Vector2.new(0, 0.5)
			centerGroup.Position = UDim2.fromScale(0, 0.5)
		else
			centerGroup.AnchorPoint = Vector2.new(0.5, 0.5)
			centerGroup.Position = UDim2.fromScale(0.5, 0.5)
		end
	end

	function bar.setWidthTier(self: TransportBar, tier: WidthTier)
		if widthTier == tier then
			return
		end
		widthTier = tier
		self:refresh()
	end

	function bar.destroy(_self: TransportBar)
		for _, handle in buttonHandles do
			handle.destroy()
		end
		table.clear(buttonHandles)
		rigStudioBtn.destroy()
		clipBtn.destroy()
		saveBtn.destroy()
		root:Destroy()
	end

	bar:refresh()
	return bar
end

return TransportBar
