--!strict
-- Lienzo del Timeline (Dope Sheet): regla interactiva, playhead violeta,
-- pista resumen y keyframes en forma de rombo.

local TimelineState = require(script.Parent.Parent.Domain.TimelineState)
local Theme = require(script.Parent.Parent.Theme)
local Components = require(script.Parent.Components)

export type DragStarter = (onMove: (x: number) -> (), onEnd: () -> ()) -> ()

export type TimelineView = {
	root: Frame,
	scrollFrame: ScrollingFrame,
	refreshAll: (self: TimelineView) -> (),
	refreshKeyframes: (self: TimelineView) -> (),
	refreshPlayhead: (self: TimelineView) -> (),
	destroy: (self: TimelineView) -> (),
}

local HEADER_HEIGHT = 32
local SUMMARY_HEIGHT = 26
local BASE_PIXELS_PER_SECOND = 240
local LEFT_PADDING = 16
local RIGHT_PADDING = 48

local TimelineView = {}

function TimelineView.new(
	parent: Instance,
	state: TimelineState.TimelineState,
	startHorizontalDrag: DragStarter
): TimelineView
	local root = Instance.new("Frame")
	root.Name = "TimelineView"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Theme.Background
	root.BorderSizePixel = 0
	root.ClipsDescendants = true

	-- Regla superior fija (32 px)
	local rulerViewport = Instance.new("Frame")
	rulerViewport.Name = "RulerViewport"
	rulerViewport.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT)
	rulerViewport.BackgroundColor3 = Theme.Panel
	rulerViewport.BorderSizePixel = 0
	rulerViewport.ClipsDescendants = true
	rulerViewport.Active = true
	rulerViewport.Parent = root

	local rulerCanvas = Instance.new("Frame")
	rulerCanvas.Name = "RulerCanvas"
	rulerCanvas.Size = UDim2.fromScale(1, 1)
	rulerCanvas.BackgroundTransparency = 1
	rulerCanvas.Parent = rulerViewport

	local rulerDivider = Components.createHairline("RulerDivider", false)
	rulerDivider.Position = UDim2.fromOffset(0, HEADER_HEIGHT - 1)
	rulerDivider.Parent = root

	-- Fila resumen fija (26 px)
	local summaryViewport = Instance.new("Frame")
	summaryViewport.Name = "SummaryViewport"
	summaryViewport.Position = UDim2.fromOffset(0, HEADER_HEIGHT)
	summaryViewport.Size = UDim2.new(1, 0, 0, SUMMARY_HEIGHT)
	summaryViewport.BackgroundColor3 = Theme.Surface
	summaryViewport.BorderSizePixel = 0
	summaryViewport.ClipsDescendants = true
	summaryViewport.Active = true
	summaryViewport.Parent = root

	local summaryCanvas = Instance.new("Frame")
	summaryCanvas.Name = "SummaryCanvas"
	summaryCanvas.Size = UDim2.fromScale(1, 1)
	summaryCanvas.BackgroundTransparency = 1
	summaryCanvas.Parent = summaryViewport

	local summaryDivider = Components.createHairline("SummaryDivider", false)
	summaryDivider.Position = UDim2.fromOffset(0, HEADER_HEIGHT + SUMMARY_HEIGHT)
	summaryDivider.Parent = root

	-- Área desplazable XY de pistas
	local tracksTop = HEADER_HEIGHT + SUMMARY_HEIGHT + 1
	local scrollFrame = Instance.new("ScrollingFrame")
	scrollFrame.Name = "TracksScroll"
	scrollFrame.Position = UDim2.fromOffset(0, tracksTop)
	scrollFrame.Size = UDim2.new(1, 0, 1, -tracksTop)
	scrollFrame.BackgroundColor3 = Theme.Background
	scrollFrame.BorderSizePixel = 0
	scrollFrame.ScrollBarThickness = 5
	scrollFrame.ScrollBarImageColor3 = Theme.Border
	scrollFrame.ScrollingDirection = Enum.ScrollingDirection.XY
	scrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.None
	scrollFrame.CanvasSize = UDim2.fromOffset(0, 0)
	scrollFrame.Parent = root

	local tracksContent = Instance.new("Frame")
	tracksContent.Name = "TracksContent"
	tracksContent.Size = UDim2.fromOffset(0, 0)
	tracksContent.BackgroundTransparency = 1
	tracksContent.Parent = scrollFrame

	local gridLayer = Instance.new("Frame")
	gridLayer.Name = "GridLayer"
	gridLayer.Size = UDim2.fromScale(1, 1)
	gridLayer.BackgroundTransparency = 1
	gridLayer.ZIndex = 1
	gridLayer.Parent = tracksContent

	local outOfRangeShade = Instance.new("Frame")
	outOfRangeShade.Name = "OutOfRangeShade"
	outOfRangeShade.BackgroundColor3 = Color3.fromHex("#090A0D")
	outOfRangeShade.BackgroundTransparency = 0.35
	outOfRangeShade.BorderSizePixel = 0
	outOfRangeShade.ZIndex = 2
	outOfRangeShade.Parent = tracksContent

	local rowsLayer = Instance.new("Frame")
	rowsLayer.Name = "RowsLayer"
	rowsLayer.Size = UDim2.fromScale(1, 1)
	rowsLayer.BackgroundTransparency = 1
	rowsLayer.ZIndex = 3
	rowsLayer.Parent = tracksContent

	-- Playhead overlay (cabeza circular en la regla + línea vertical violeta)
	local playheadLayer = Instance.new("Frame")
	playheadLayer.Name = "PlayheadLayer"
	playheadLayer.Size = UDim2.fromScale(1, 1)
	playheadLayer.BackgroundTransparency = 1
	playheadLayer.ClipsDescendants = true
	playheadLayer.ZIndex = 10
	playheadLayer.Parent = root

	local playheadLine = Instance.new("Frame")
	playheadLine.Name = "PlayheadLine"
	playheadLine.AnchorPoint = Vector2.new(0.5, 0)
	playheadLine.Size = UDim2.new(0, 2, 1, -HEADER_HEIGHT + 10)
	playheadLine.Position = UDim2.fromOffset(LEFT_PADDING, HEADER_HEIGHT - 10)
	playheadLine.BackgroundColor3 = Theme.Accent
	playheadLine.BorderSizePixel = 0
	playheadLine.ZIndex = 11
	playheadLine.Parent = playheadLayer

	local playheadCap = Instance.new("Frame")
	playheadCap.Name = "PlayheadCap"
	playheadCap.AnchorPoint = Vector2.new(0.5, 0.5)
	playheadCap.Size = UDim2.fromOffset(10, 10)
	playheadCap.Position = UDim2.fromOffset(LEFT_PADDING, HEADER_HEIGHT - 8)
	playheadCap.BackgroundColor3 = Theme.Accent
	playheadCap.BorderSizePixel = 0
	playheadCap.ZIndex = 12
	Components.addCorner(playheadCap, UDim.new(1, 0))
	Components.addStroke(playheadCap, Theme.Background, 1.5)
	playheadCap.Parent = playheadLayer

	root.Parent = parent

	local persistentConnections: { RBXScriptConnection } = {}
	local dynamicConnections: { RBXScriptConnection } = {}

	local function getPixelsPerSecond(): number
		return BASE_PIXELS_PER_SECOND * state.zoom
	end

	local function timeToX(seconds: number): number
		return LEFT_PADDING + seconds * getPixelsPerSecond()
	end

	local function screenXToTime(screenX: number): number
		local localX = (screenX - rulerViewport.AbsolutePosition.X) + scrollFrame.CanvasPosition.X
		local pps = getPixelsPerSecond()
		if pps <= 0 then
			return 0
		end
		return (localX - LEFT_PADDING) / pps
	end

	local function getCanvasWidth(): number
		local minViewportWidth = math.max(rulerViewport.AbsoluteSize.X, 240)
		local needed = LEFT_PADDING + state.duration * getPixelsPerSecond() + RIGHT_PADDING
		return math.max(minViewportWidth, math.ceil(needed))
	end

	local function syncHorizontalScroll()
		local scrollX = scrollFrame.CanvasPosition.X
		rulerCanvas.Position = UDim2.fromOffset(-scrollX, 0)
		summaryCanvas.Position = UDim2.fromOffset(-scrollX, 0)
		local playheadScreenX = timeToX(state.playheadTime) - scrollX
		playheadLine.Position = UDim2.fromOffset(playheadScreenX, HEADER_HEIGHT - 8)
		playheadCap.Position = UDim2.fromOffset(playheadScreenX, HEADER_HEIGHT - 8)
		local visible = playheadScreenX >= -6 and playheadScreenX <= rulerViewport.AbsoluteSize.X + 6
		playheadLine.Visible = visible
		playheadCap.Visible = visible
	end

	local function clearChildren(container: Instance)
		for _, child in container:GetChildren() do
			child:Destroy()
		end
	end

	local function clearDynamicConnections()
		for _, conn in dynamicConnections do
			conn:Disconnect()
		end
		table.clear(dynamicConnections)
	end

	local function chooseFrameStep(pps: number, fps: number): (number, number)
		local pixelsPerFrame = pps / fps
		local candidates = { 1, 2, 5, 10, 15, 30, 60 }
		for _, major in candidates do
			if major * pixelsPerFrame >= 48 then
				local minor = if major >= 10 then math.max(1, math.floor(major / 5)) else 1
				return major, minor
			end
		end
		return 60, 15
	end

	local function rebuildRulerAndGrid(canvasWidth: number, canvasHeight: number)
		clearChildren(rulerCanvas)
		clearChildren(gridLayer)

		rulerCanvas.Size = UDim2.fromOffset(canvasWidth, HEADER_HEIGHT)
		summaryCanvas.Size = UDim2.fromOffset(canvasWidth, SUMMARY_HEIGHT)

		local pps = getPixelsPerSecond()
		local fps = state.fps
		local totalFrames = math.ceil(state.duration * fps)
		local majorStep, minorStep = chooseFrameStep(pps, fps)

		for frame = 0, totalFrames, minorStep do
			local t = frame / fps
			if t > state.duration + 0.0001 then
				break
			end
			local x = math.floor(timeToX(t) + 0.5)
			local isMajor = (frame % majorStep == 0) or frame == totalFrames

			local tick = Instance.new("Frame")
			tick.Name = "Tick_" .. tostring(frame)
			tick.Position = UDim2.fromOffset(x, if isMajor then HEADER_HEIGHT - 10 else HEADER_HEIGHT - 5)
			tick.Size = UDim2.fromOffset(1, if isMajor then 10 else 5)
			tick.BackgroundColor3 = Theme.Border
			tick.BackgroundTransparency = if isMajor then 0 else 0.4
			tick.BorderSizePixel = 0
			tick.Parent = rulerCanvas

			if isMajor then
				local labelText = if state.showFrames then string.format("%df", frame) else string.format("%.2fs", t)
				local label = Components.createLabel("Label_" .. tostring(frame), labelText, 10, Theme.TextMuted)
				label.Position = UDim2.fromOffset(x + 3, 4)
				label.Size = UDim2.fromOffset(44, 14)
				label.Parent = rulerCanvas

				local gridLine = Instance.new("Frame")
				gridLine.Name = "Grid_" .. tostring(frame)
				gridLine.Position = UDim2.fromOffset(x, 0)
				gridLine.Size = UDim2.fromOffset(1, math.max(canvasHeight, scrollFrame.AbsoluteSize.Y))
				gridLine.BackgroundColor3 = Theme.Border
				gridLine.BackgroundTransparency = 0.65
				gridLine.BorderSizePixel = 0
				gridLine.Parent = gridLayer
			end
		end

		local clipEndX = math.floor(timeToX(state.duration) + 0.5)
		outOfRangeShade.Position = UDim2.fromOffset(clipEndX, 0)
		outOfRangeShade.Size =
			UDim2.fromOffset(math.max(0, canvasWidth - clipEndX), math.max(canvasHeight, scrollFrame.AbsoluteSize.Y))
	end

	local function rebuildSummaryDiamonds()
		clearChildren(summaryCanvas)
		local times = state:getSummaryKeyframeTimes()
		for index, t in times do
			local x = math.floor(timeToX(t) + 0.5)
			local diamond =
				Components.createDiamond("SummaryKf_" .. tostring(index), 8, false, Theme.Accent, Theme.Accent)
			diamond.Position = UDim2.fromOffset(x, math.floor(SUMMARY_HEIGHT / 2))
			diamond.Parent = summaryCanvas

			table.insert(
				dynamicConnections,
				diamond.Activated:Connect(function()
					state:setPlaying(false)
					state:setPlayheadTime(t, false)
				end)
			)
		end
	end

	local function rebuildRows(canvasWidth: number): number
		clearChildren(rowsLayer)
		local visibleJoints = state:getVisibleJoints()

		for index, joint in visibleJoints do
			local y = (index - 1) * Theme.RowHeight
			local isSelectedJoint = state.selectedJointId == joint.id

			local row = Instance.new("Frame")
			row.Name = "Track_" .. joint.name
			row.Position = UDim2.fromOffset(0, y)
			row.Size = UDim2.fromOffset(canvasWidth, Theme.RowHeight)
			row.BackgroundColor3 = if isSelectedJoint then Theme.SurfaceActive else Theme.Background
			row.BackgroundTransparency = if isSelectedJoint then 0.55 else 1
			row.BorderSizePixel = 0
			row.Parent = rowsLayer

			local line = Components.createHairline("RowLine", false)
			line.Position = UDim2.new(0, 0, 1, -1)
			line.BackgroundTransparency = 0.72
			line.Parent = row

			local list = state.keyframes[joint.id]
			if list ~= nil then
				for _, kf in list do
					local isSelectedKf = state.selectedKeyframeId == kf.id
					local x = math.floor(timeToX(kf.time) + 0.5)
					local fillColor = if isSelectedKf then Theme.Accent else Theme.Text
					local strokeColor = if isSelectedKf then Color3.new(1, 1, 1) else Theme.Background

					local diamond = Components.createDiamond(kf.id, 9, true, fillColor, strokeColor)
					diamond.Position = UDim2.fromOffset(x, math.floor(Theme.RowHeight / 2))
					diamond.ZIndex = if isSelectedKf then 6 else 5
					diamond.Parent = row

					table.insert(
						dynamicConnections,
						diamond.InputBegan:Connect(function(input: InputObject)
							if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
								return
							end
							state:setPlaying(false)
							state:selectKeyframe(kf.id)
							state:beginHistoryBatch()
							local draggedId = kf.id
							startHorizontalDrag(function(mouseX: number)
								state:moveKeyframe(draggedId, screenXToTime(mouseX), state.snap)
							end, function()
								state:commitHistoryBatch()
							end)
						end)
					)
				end
			end
		end

		return #visibleJoints * Theme.RowHeight
	end

	local function bindScrubbing(target: Frame)
		table.insert(
			persistentConnections,
			target.InputBegan:Connect(function(input: InputObject)
				if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
					return
				end
				state:setPlaying(false)
				state:setPlayheadTime(screenXToTime(input.Position.X), state.snap)
				startHorizontalDrag(function(mouseX: number)
					state:setPlayheadTime(screenXToTime(mouseX), state.snap)
				end, function() end)
			end)
		)
	end

	bindScrubbing(rulerViewport)
	bindScrubbing(summaryViewport)

	table.insert(
		persistentConnections,
		scrollFrame:GetPropertyChangedSignal("CanvasPosition"):Connect(syncHorizontalScroll)
	)

	local view = {} :: TimelineView
	view.root = root
	view.scrollFrame = scrollFrame

	function view.refreshPlayhead(_self: TimelineView)
		syncHorizontalScroll()
	end

	function view.refreshKeyframes(_self: TimelineView)
		clearDynamicConnections()
		local canvasWidth = getCanvasWidth()
		local canvasHeight = rebuildRows(canvasWidth)
		tracksContent.Size = UDim2.fromOffset(canvasWidth, math.max(canvasHeight, scrollFrame.AbsoluteSize.Y))
		scrollFrame.CanvasSize = UDim2.fromOffset(canvasWidth, canvasHeight)
		rebuildSummaryDiamonds()
		syncHorizontalScroll()
	end

	function view.refreshAll(_self: TimelineView)
		clearDynamicConnections()
		local canvasWidth = getCanvasWidth()
		local canvasHeight = rebuildRows(canvasWidth)
		tracksContent.Size = UDim2.fromOffset(canvasWidth, math.max(canvasHeight, scrollFrame.AbsoluteSize.Y))
		scrollFrame.CanvasSize = UDim2.fromOffset(canvasWidth, canvasHeight)
		rebuildRulerAndGrid(canvasWidth, canvasHeight)
		rebuildSummaryDiamonds()
		syncHorizontalScroll()
	end

	table.insert(
		persistentConnections,
		rulerViewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			view:refreshAll()
		end)
	)

	function view.destroy(_self: TimelineView)
		clearDynamicConnections()
		for _, conn in persistentConnections do
			conn:Disconnect()
		end
		table.clear(persistentConnections)
		root:Destroy()
	end

	return view
end

return TimelineView
