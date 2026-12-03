--!strict
-- Estado observable de la sesión de animación (dominio puro, sin mutar Studio ni UI).
-- Incluye historial Undo/Redo por snapshots y lotes de edición continua (arrastre).

local RigScanner = require(script.Parent.RigScanner)
local HistoryStack = require(script.Parent.HistoryStack)

export type GizmoMode = "rotate" | "move" | "off"

export type KeyframeData = {
	id: string,
	jointId: string,
	time: number,
	easingStyle: Enum.PoseEasingStyle,
	easingDirection: Enum.PoseEasingDirection,
	transform: CFrame,
}

export type ClipSnapshot = {
	clipName: string,
	duration: number,
	fps: number,
	loop: boolean,
	priority: Enum.AnimationPriority,
	keyframes: { [string]: { KeyframeData } },
}

export type ChangeTopic = "rig" | "playhead" | "playback" | "selection" | "keyframes" | "settings" | "ui" | "history"
export type Listener = (topic: ChangeTopic) -> ()

export type TimelineState = {
	rigInfo: RigScanner.RigInfo?,
	clipName: string,
	duration: number,
	fps: number,
	priority: Enum.AnimationPriority,
	playheadTime: number,
	isPlaying: boolean,
	loop: boolean,
	snap: boolean,
	autoKey: boolean,
	gizmoMode: GizmoMode,
	showFrames: boolean,
	zoom: number,
	inspectorOpen: boolean,
	searchQuery: string,
	collapsedJoints: { [string]: boolean },
	selectedJointId: string?,
	selectedKeyframeId: string?,
	keyframes: { [string]: { KeyframeData } },
	statusMessage: string?,

	subscribe: (self: TimelineState, listener: Listener) -> () -> (),
	setRig: (self: TimelineState, rigInfo: RigScanner.RigInfo?, notice: string?) -> (),
	setStatusMessage: (self: TimelineState, message: string?) -> (),
	setClipName: (self: TimelineState, name: string) -> (),
	setPriority: (self: TimelineState, priority: Enum.AnimationPriority) -> (),
	setPlayheadTime: (self: TimelineState, seconds: number, applySnap: boolean?) -> (),
	stepToPreviousKeyframe: (self: TimelineState) -> (),
	stepToNextKeyframe: (self: TimelineState) -> (),
	setPlaying: (self: TimelineState, playing: boolean) -> (),
	setLoop: (self: TimelineState, loop: boolean) -> (),
	setSnap: (self: TimelineState, snap: boolean) -> (),
	setAutoKey: (self: TimelineState, autoKey: boolean) -> (),
	setGizmoMode: (self: TimelineState, mode: GizmoMode) -> (),
	setShowFrames: (self: TimelineState, showFrames: boolean) -> (),
	setDuration: (self: TimelineState, seconds: number) -> (),
	setFps: (self: TimelineState, fps: number) -> (),
	setZoom: (self: TimelineState, zoom: number) -> (),
	setInspectorOpen: (self: TimelineState, open: boolean) -> (),
	setSearchQuery: (self: TimelineState, query: string) -> (),
	toggleJointCollapsed: (self: TimelineState, jointId: string) -> (),
	selectJoint: (self: TimelineState, jointId: string?) -> (),
	selectKeyframe: (self: TimelineState, keyframeId: string?) -> (),
	addOrUpdateKeyframeAtPlayhead: (self: TimelineState, jointId: string, transform: CFrame) -> KeyframeData?,
	moveKeyframe: (self: TimelineState, keyframeId: string, newTime: number, applySnap: boolean?) -> (),
	updateSelectedKeyframeEasing: (
		self: TimelineState,
		style: Enum.PoseEasingStyle?,
		direction: Enum.PoseEasingDirection?
	) -> (),
	deleteSelectedKeyframe: (self: TimelineState) -> (string?, boolean),
	getSelectedKeyframe: (self: TimelineState) -> KeyframeData?,
	getJointById: (self: TimelineState, jointId: string) -> RigScanner.JointInfo?,
	getVisibleJoints: (self: TimelineState) -> { RigScanner.JointInfo },
	getSummaryKeyframeTimes: (self: TimelineState) -> { number },
	getTotalKeyframeCount: (self: TimelineState) -> number,
	snapTime: (self: TimelineState, seconds: number) -> number,

	captureSnapshot: (self: TimelineState) -> ClipSnapshot,
	loadClipSnapshot: (self: TimelineState, snapshot: ClipSnapshot, recordHistory: boolean?) -> (),
	beginHistoryBatch: (self: TimelineState) -> (),
	commitHistoryBatch: (self: TimelineState) -> (),
	cancelHistoryBatch: (self: TimelineState) -> (),
	undo: (self: TimelineState) -> boolean,
	redo: (self: TimelineState) -> boolean,
	canUndo: (self: TimelineState) -> boolean,
	canRedo: (self: TimelineState) -> boolean,
	destroy: (self: TimelineState) -> (),
}

local TIME_EPSILON = 0.001
local MIN_DURATION = 0.1
local MAX_DURATION = 60
local MIN_ZOOM = 0.5
local MAX_ZOOM = 3.0
local MAX_HISTORY_ENTRIES = 100

local TimelineState = {}

local function cloneKeyframes(source: { [string]: { KeyframeData } }): { [string]: { KeyframeData } }
	local copy: { [string]: { KeyframeData } } = {}
	for jointId, list in source do
		local listCopy: { KeyframeData } = {}
		for _, kf in list do
			table.insert(listCopy, {
				id = kf.id,
				jointId = kf.jointId,
				time = kf.time,
				easingStyle = kf.easingStyle,
				easingDirection = kf.easingDirection,
				transform = kf.transform,
			})
		end
		copy[jointId] = listCopy
	end
	return copy
end

local function trimString(value: string): string
	return (string.gsub(value, "^%s*(.-)%s*$", "%1"))
end

function TimelineState.new(): TimelineState
	local listeners: { [number]: Listener } = {}
	local nextListenerId = 0
	local nextKeyframeSeq = 0
	local history = HistoryStack.new(MAX_HISTORY_ENTRIES) :: HistoryStack.HistoryStack<ClipSnapshot>
	local batchSnapshot: ClipSnapshot? = nil
	local batchDirty = false

	local state = {
		rigInfo = nil,
		clipName = "Clip_01",
		duration = 1.0,
		fps = 60,
		priority = Enum.AnimationPriority.Action,
		playheadTime = 0,
		isPlaying = false,
		loop = true,
		snap = true,
		autoKey = true,
		gizmoMode = "rotate" :: GizmoMode,
		showFrames = true,
		zoom = 1.0,
		inspectorOpen = true,
		searchQuery = "",
		collapsedJoints = {},
		selectedJointId = nil,
		selectedKeyframeId = nil,
		keyframes = {},
		statusMessage = nil,
	} :: any

	local function notify(topic: ChangeTopic)
		for _, listener in listeners do
			listener(topic)
		end
	end

	local function buildSnapshot(): ClipSnapshot
		return {
			clipName = state.clipName,
			duration = state.duration,
			fps = state.fps,
			loop = state.loop,
			priority = state.priority,
			keyframes = cloneKeyframes(state.keyframes),
		}
	end

	local function pushUndoBeforeMutation()
		if batchSnapshot ~= nil then
			batchDirty = true
			return
		end
		history:push(buildSnapshot())
		notify("history")
	end

	local function syncKeyframeSequenceCounter(keyframes: { [string]: { KeyframeData } })
		for _, list in keyframes do
			for _, kf in list do
				local numeric = tonumber(string.match(kf.id, "^kf_(%d+)$"))
				if numeric ~= nil and numeric > nextKeyframeSeq then
					nextKeyframeSeq = numeric
				end
			end
		end
	end

	local function keyframeExists(keyframes: { [string]: { KeyframeData } }, targetId: string?): boolean
		if targetId == nil then
			return false
		end
		for _, list in keyframes do
			for _, kf in list do
				if kf.id == targetId then
					return true
				end
			end
		end
		return false
	end

	local function applySnapshot(snapshot: ClipSnapshot)
		state.isPlaying = false
		state.clipName = snapshot.clipName
		state.duration = math.clamp(snapshot.duration, MIN_DURATION, MAX_DURATION)
		state.fps = if snapshot.fps == 24 or snapshot.fps == 30 or snapshot.fps == 60 then snapshot.fps else 60
		state.loop = snapshot.loop
		state.priority = snapshot.priority
		state.keyframes = cloneKeyframes(snapshot.keyframes)
		syncKeyframeSequenceCounter(state.keyframes)

		if state.playheadTime > state.duration then
			state.playheadTime = state.duration
		end
		if not keyframeExists(state.keyframes, state.selectedKeyframeId) then
			state.selectedKeyframeId = nil
		end
	end

	function state.subscribe(_self: TimelineState, listener: Listener): () -> ()
		nextListenerId += 1
		local id = nextListenerId
		listeners[id] = listener
		return function()
			listeners[id] = nil
		end
	end

	function state.captureSnapshot(_self: TimelineState): ClipSnapshot
		return buildSnapshot()
	end

	function state.loadClipSnapshot(self: TimelineState, snapshot: ClipSnapshot, recordHistory: boolean?)
		if recordHistory ~= false then
			pushUndoBeforeMutation()
		end
		batchSnapshot = nil
		batchDirty = false
		applySnapshot(snapshot)
		self.playheadTime = 0
		notify("settings")
		notify("keyframes")
		notify("selection")
		notify("playhead")
		notify("history")
	end

	function state.beginHistoryBatch(_self: TimelineState)
		if batchSnapshot == nil then
			batchSnapshot = buildSnapshot()
			batchDirty = false
		end
	end

	function state.commitHistoryBatch(_self: TimelineState)
		local captured = batchSnapshot
		local wasDirty = batchDirty
		batchSnapshot = nil
		batchDirty = false
		if captured ~= nil and wasDirty then
			history:push(captured)
			notify("history")
		end
	end

	function state.cancelHistoryBatch(_self: TimelineState)
		local captured = batchSnapshot
		local wasDirty = batchDirty
		batchSnapshot = nil
		batchDirty = false
		if captured ~= nil and wasDirty then
			applySnapshot(captured)
			notify("settings")
			notify("keyframes")
			notify("selection")
			notify("history")
		end
	end

	function state.undo(_self: TimelineState): boolean
		batchSnapshot = nil
		batchDirty = false
		local previous = history:undo(buildSnapshot())
		if previous == nil then
			return false
		end
		applySnapshot(previous)
		notify("playback")
		notify("settings")
		notify("keyframes")
		notify("selection")
		notify("history")
		return true
	end

	function state.redo(_self: TimelineState): boolean
		batchSnapshot = nil
		batchDirty = false
		local nextSnapshot = history:redo(buildSnapshot())
		if nextSnapshot == nil then
			return false
		end
		applySnapshot(nextSnapshot)
		notify("playback")
		notify("settings")
		notify("keyframes")
		notify("selection")
		notify("history")
		return true
	end

	function state.canUndo(_self: TimelineState): boolean
		return history:canUndo()
	end

	function state.canRedo(_self: TimelineState): boolean
		return history:canRedo()
	end

	function state.snapTime(self: TimelineState, seconds: number): number
		local clamped = math.clamp(seconds, 0, self.duration)
		if not self.snap or self.fps <= 0 then
			return clamped
		end
		local frame = math.floor(clamped * self.fps + 0.5)
		return math.clamp(frame / self.fps, 0, self.duration)
	end

	function state.setRig(self: TimelineState, rigInfo: RigScanner.RigInfo?, notice: string?)
		if self.isPlaying then
			self.isPlaying = false
		end

		batchSnapshot = nil
		batchDirty = false
		history:clear()

		self.rigInfo = rigInfo
		self.clipName = "Clip_01"
		self.duration = 1.0
		self.fps = 60
		self.priority = Enum.AnimationPriority.Action
		self.playheadTime = 0
		self.selectedJointId = nil
		self.selectedKeyframeId = nil
		self.searchQuery = ""
		table.clear(self.collapsedJoints)
		table.clear(self.keyframes)
		self.statusMessage = notice

		notify("rig")
		notify("history")
	end

	function state.setStatusMessage(self: TimelineState, message: string?)
		if self.statusMessage == message then
			return
		end
		self.statusMessage = message
		notify("ui")
	end

	function state.setClipName(self: TimelineState, name: string)
		local cleaned = trimString(name)
		if cleaned == "" or cleaned == self.clipName then
			return
		end
		pushUndoBeforeMutation()
		self.clipName = cleaned
		notify("settings")
	end

	function state.setPriority(self: TimelineState, priority: Enum.AnimationPriority)
		if self.priority == priority then
			return
		end
		pushUndoBeforeMutation()
		self.priority = priority
		notify("settings")
	end

	function state.setPlayheadTime(self: TimelineState, seconds: number, applySnap: boolean?)
		local nextTime = if applySnap then self:snapTime(seconds) else math.clamp(seconds, 0, self.duration)
		if math.abs(nextTime - self.playheadTime) < 0.00001 then
			return
		end
		self.playheadTime = nextTime
		notify("playhead")
	end

	function state.getSummaryKeyframeTimes(self: TimelineState): { number }
		local rawTimes: { number } = {}
		for _, list in self.keyframes do
			for _, kf in list do
				table.insert(rawTimes, kf.time)
			end
		end
		table.sort(rawTimes)

		local unique: { number } = {}
		for _, t in rawTimes do
			local last = unique[#unique]
			if last == nil or math.abs(t - last) > TIME_EPSILON then
				table.insert(unique, t)
			end
		end
		return unique
	end

	function state.stepToPreviousKeyframe(self: TimelineState)
		local times = self:getSummaryKeyframeTimes()
		local target: number? = nil
		for _, t in times do
			if t < self.playheadTime - TIME_EPSILON then
				target = t
			else
				break
			end
		end
		if target ~= nil then
			self:setPlayheadTime(target, false)
		else
			self:setPlayheadTime(0, false)
		end
	end

	function state.stepToNextKeyframe(self: TimelineState)
		local times = self:getSummaryKeyframeTimes()
		for _, t in times do
			if t > self.playheadTime + TIME_EPSILON then
				self:setPlayheadTime(t, false)
				return
			end
		end
		self:setPlayheadTime(self.duration, false)
	end

	function state.setPlaying(self: TimelineState, playing: boolean)
		if self.rigInfo == nil then
			playing = false
		end
		if self.isPlaying == playing then
			return
		end
		self.isPlaying = playing
		notify("playback")
	end

	function state.setLoop(self: TimelineState, loop: boolean)
		if self.loop == loop then
			return
		end
		pushUndoBeforeMutation()
		self.loop = loop
		notify("settings")
	end

	function state.setSnap(self: TimelineState, snap: boolean)
		if self.snap == snap then
			return
		end
		self.snap = snap
		notify("settings")
	end

	function state.setAutoKey(self: TimelineState, autoKey: boolean)
		if self.autoKey == autoKey then
			return
		end
		self.autoKey = autoKey
		notify("settings")
	end

	function state.setGizmoMode(self: TimelineState, mode: GizmoMode)
		if self.gizmoMode == mode then
			return
		end
		self.gizmoMode = mode
		notify("ui")
	end

	function state.setShowFrames(self: TimelineState, showFrames: boolean)
		if self.showFrames == showFrames then
			return
		end
		self.showFrames = showFrames
		notify("settings")
	end

	function state.setDuration(self: TimelineState, seconds: number)
		local clamped = math.clamp(seconds, MIN_DURATION, MAX_DURATION)
		clamped = math.floor(clamped * 100 + 0.5) / 100
		if math.abs(clamped - self.duration) < 0.001 then
			return
		end
		pushUndoBeforeMutation()
		self.duration = clamped
		if self.playheadTime > clamped then
			self.playheadTime = clamped
		end
		notify("settings")
	end

	function state.setFps(self: TimelineState, fps: number)
		if fps ~= 24 and fps ~= 30 and fps ~= 60 then
			return
		end
		if self.fps == fps then
			return
		end
		pushUndoBeforeMutation()
		self.fps = fps
		notify("settings")
	end

	function state.setZoom(self: TimelineState, zoom: number)
		local clamped = math.clamp(zoom, MIN_ZOOM, MAX_ZOOM)
		clamped = math.floor(clamped * 100 + 0.5) / 100
		if math.abs(clamped - self.zoom) < 0.001 then
			return
		end
		self.zoom = clamped
		notify("ui")
	end

	function state.setInspectorOpen(self: TimelineState, open: boolean)
		if self.inspectorOpen == open then
			return
		end
		self.inspectorOpen = open
		notify("ui")
	end

	function state.setSearchQuery(self: TimelineState, query: string)
		if self.searchQuery == query then
			return
		end
		self.searchQuery = query
		notify("ui")
	end

	function state.toggleJointCollapsed(self: TimelineState, jointId: string)
		self.collapsedJoints[jointId] = not self.collapsedJoints[jointId]
		notify("ui")
	end

	function state.selectJoint(self: TimelineState, jointId: string?)
		if self.selectedJointId == jointId and self.selectedKeyframeId == nil then
			return
		end
		self.selectedJointId = jointId
		self.selectedKeyframeId = nil
		notify("selection")
	end

	function state.getSelectedKeyframe(self: TimelineState): KeyframeData?
		local targetId = self.selectedKeyframeId
		if targetId == nil then
			return nil
		end
		for _, list in self.keyframes do
			for _, kf in list do
				if kf.id == targetId then
					return kf
				end
			end
		end
		return nil
	end

	function state.selectKeyframe(self: TimelineState, keyframeId: string?)
		if keyframeId == nil then
			if self.selectedKeyframeId == nil then
				return
			end
			self.selectedKeyframeId = nil
			notify("selection")
			return
		end

		for jointId, list in self.keyframes do
			for _, kf in list do
				if kf.id == keyframeId then
					self.selectedKeyframeId = keyframeId
					self.selectedJointId = jointId
					notify("selection")
					return
				end
			end
		end
	end

	function state.getJointById(self: TimelineState, jointId: string): RigScanner.JointInfo?
		local rigInfo = self.rigInfo
		if rigInfo == nil then
			return nil
		end
		for _, joint in rigInfo.joints do
			if joint.id == jointId then
				return joint
			end
		end
		return nil
	end

	function state.addOrUpdateKeyframeAtPlayhead(self: TimelineState, jointId: string, transform: CFrame): KeyframeData?
		local joint = self:getJointById(jointId)
		if joint == nil then
			return nil
		end

		local targetTime = self:snapTime(self.playheadTime)

		pushUndoBeforeMutation()

		local list = self.keyframes[jointId]
		if list == nil then
			list = {}
			self.keyframes[jointId] = list
		end

		for _, existing in list do
			if math.abs(existing.time - targetTime) <= TIME_EPSILON then
				existing.transform = transform
				self.selectedJointId = jointId
				self.selectedKeyframeId = existing.id
				notify("keyframes")
				notify("selection")
				return existing
			end
		end

		nextKeyframeSeq += 1
		local created: KeyframeData = {
			id = string.format("kf_%d", nextKeyframeSeq),
			jointId = jointId,
			time = targetTime,
			easingStyle = Enum.PoseEasingStyle.CubicV2,
			easingDirection = Enum.PoseEasingDirection.Out,
			transform = transform,
		}
		table.insert(list, created)
		table.sort(list, function(a: KeyframeData, b: KeyframeData): boolean
			return a.time < b.time
		end)

		self.selectedJointId = jointId
		self.selectedKeyframeId = created.id
		notify("keyframes")
		notify("selection")
		return created
	end

	function state.moveKeyframe(self: TimelineState, keyframeId: string, newTime: number, applySnap: boolean?)
		local targetTime = if applySnap then self:snapTime(newTime) else math.clamp(newTime, 0, self.duration)
		for _, list in self.keyframes do
			for _, kf in list do
				if kf.id == keyframeId then
					if math.abs(kf.time - targetTime) < 0.0001 then
						return
					end
					-- Evitar solapar exactamente otro keyframe del mismo joint
					for _, other in list do
						if other.id ~= keyframeId and math.abs(other.time - targetTime) <= TIME_EPSILON then
							return
						end
					end
					pushUndoBeforeMutation()
					kf.time = targetTime
					table.sort(list, function(a: KeyframeData, b: KeyframeData): boolean
						return a.time < b.time
					end)
					notify("keyframes")
					return
				end
			end
		end
	end

	function state.updateSelectedKeyframeEasing(
		self: TimelineState,
		style: Enum.PoseEasingStyle?,
		direction: Enum.PoseEasingDirection?
	)
		local kf = self:getSelectedKeyframe()
		if kf == nil then
			return
		end
		local willChange = (style ~= nil and kf.easingStyle ~= style)
			or (direction ~= nil and kf.easingDirection ~= direction)
		if not willChange then
			return
		end
		pushUndoBeforeMutation()
		if style ~= nil then
			kf.easingStyle = style
		end
		if direction ~= nil then
			kf.easingDirection = direction
		end
		notify("keyframes")
	end

	function state.deleteSelectedKeyframe(self: TimelineState): (string?, boolean)
		local targetId = self.selectedKeyframeId
		if targetId == nil then
			return nil, false
		end
		for jointId, list in self.keyframes do
			for index, kf in list do
				if kf.id == targetId then
					pushUndoBeforeMutation()
					table.remove(list, index)
					local isEmpty = #list == 0
					if isEmpty then
						self.keyframes[jointId] = nil
					end
					self.selectedKeyframeId = nil
					notify("keyframes")
					notify("selection")
					return jointId, isEmpty
				end
			end
		end
		return nil, false
	end

	function state.getVisibleJoints(self: TimelineState): { RigScanner.JointInfo }
		local rigInfo = self.rigInfo
		if rigInfo == nil then
			return {}
		end

		local trimmedQuery = string.lower(trimString(self.searchQuery))
		if trimmedQuery ~= "" then
			local matches: { RigScanner.JointInfo } = {}
			for _, joint in rigInfo.joints do
				if string.find(string.lower(joint.name), trimmedQuery, 1, true) ~= nil then
					table.insert(matches, joint)
				end
			end
			return matches
		end

		local visible: { RigScanner.JointInfo } = {}
		local hiddenDepth: number? = nil

		for _, joint in rigInfo.joints do
			if hiddenDepth ~= nil then
				if joint.depth > hiddenDepth then
					continue
				else
					hiddenDepth = nil
				end
			end

			table.insert(visible, joint)
			if joint.hasChildren and self.collapsedJoints[joint.id] then
				hiddenDepth = joint.depth
			end
		end

		return visible
	end

	function state.getTotalKeyframeCount(self: TimelineState): number
		local total = 0
		for _, list in self.keyframes do
			total += #list
		end
		return total
	end

	function state.destroy(self: TimelineState)
		self.isPlaying = false
		batchSnapshot = nil
		batchDirty = false
		history:clear()
		table.clear(listeners)
	end

	return state :: TimelineState
end

return TimelineState
