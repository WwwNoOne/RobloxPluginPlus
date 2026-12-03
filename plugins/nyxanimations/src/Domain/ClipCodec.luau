--!strict
-- Codificador/decodificador puro entre TimelineState.ClipSnapshot y la estructura
-- jerárquica Keyframe -> Pose de Roblox KeyframeSequence. Sin dependencias de Studio.

local TimelineState = require(script.Parent.TimelineState)

export type JointSpec = {
	id: string,
	part0Name: string,
	part1Name: string,
	parentId: string?,
}

export type EncodedPoseNode = {
	name: string,
	cframe: CFrame,
	weight: number,
	easingStyle: Enum.PoseEasingStyle,
	easingDirection: Enum.PoseEasingDirection,
	children: { EncodedPoseNode },
}

export type EncodedKeyframe = {
	time: number,
	rootPoses: { EncodedPoseNode },
}

export type EncodedClip = {
	clipName: string,
	duration: number,
	fps: number,
	loop: boolean,
	priority: Enum.AnimationPriority,
	keyframes: { EncodedKeyframe },
}

local TIME_EPSILON = 0.001

local ClipCodec = {}

local function collectUniqueTimes(keyframes: { [string]: { TimelineState.KeyframeData } }): { number }
	local raw: { number } = {}
	for _, list in keyframes do
		for _, kf in list do
			table.insert(raw, kf.time)
		end
	end
	table.sort(raw)

	local unique: { number } = {}
	for _, t in raw do
		local last = unique[#unique]
		if last == nil or math.abs(t - last) > TIME_EPSILON then
			table.insert(unique, t)
		end
	end
	return unique
end

local function findKeyframeAtTime(
	list: { TimelineState.KeyframeData }?,
	targetTime: number
): TimelineState.KeyframeData?
	if list == nil then
		return nil
	end
	for _, kf in list do
		if math.abs(kf.time - targetTime) <= TIME_EPSILON then
			return kf
		end
	end
	return nil
end

function ClipCodec.encode(joints: { JointSpec }, snapshot: TimelineState.ClipSnapshot): (EncodedClip?, string?)
	local times = collectUniqueTimes(snapshot.keyframes)
	if #times == 0 then
		return nil, "Añade al menos un keyframe antes de guardar o exportar."
	end

	local jointById: { [string]: JointSpec } = {}
	for _, joint in joints do
		jointById[joint.id] = joint
	end

	local encodedKeyframes: { EncodedKeyframe } = {}

	for _, t in times do
		local keyedByJointId: { [string]: TimelineState.KeyframeData } = {}
		local neededJointIds: { [string]: boolean } = {}
		local hasAnyPose = false

		for _, joint in joints do
			local kf = findKeyframeAtTime(snapshot.keyframes[joint.id], t)
			if kf ~= nil then
				keyedByJointId[joint.id] = kf
				hasAnyPose = true
				local cursorId: string? = joint.id
				local guard = 0
				while cursorId ~= nil and not neededJointIds[cursorId] and guard < 256 do
					neededJointIds[cursorId] = true
					local cursor = jointById[cursorId]
					cursorId = if cursor ~= nil then cursor.parentId else nil
					guard += 1
				end
			end
		end

		if not hasAnyPose then
			continue
		end

		local rootPoseByName: { [string]: EncodedPoseNode } = {}
		local rootPoses: { EncodedPoseNode } = {}
		local nodeByJointId: { [string]: EncodedPoseNode } = {}

		local function getOrCreateRootPose(part0Name: string): EncodedPoseNode
			local existing = rootPoseByName[part0Name]
			if existing ~= nil then
				return existing
			end
			local rootNode: EncodedPoseNode = {
				name = part0Name,
				cframe = CFrame.identity,
				weight = 0,
				easingStyle = Enum.PoseEasingStyle.Linear,
				easingDirection = Enum.PoseEasingDirection.Out,
				children = {},
			}
			rootPoseByName[part0Name] = rootNode
			table.insert(rootPoses, rootNode)
			return rootNode
		end

		-- Crear todos los nodos necesarios primero (permite orden arbitrario de joints).
		for _, joint in joints do
			if not neededJointIds[joint.id] then
				continue
			end
			local kf = keyedByJointId[joint.id]
			if kf ~= nil then
				nodeByJointId[joint.id] = {
					name = joint.part1Name,
					cframe = kf.transform,
					weight = 1,
					easingStyle = kf.easingStyle,
					easingDirection = kf.easingDirection,
					children = {},
				}
			else
				-- Nodo puente con Weight = 0 para no alterar la interpolación propia de ancestros.
				nodeByJointId[joint.id] = {
					name = joint.part1Name,
					cframe = CFrame.identity,
					weight = 0,
					easingStyle = Enum.PoseEasingStyle.Linear,
					easingDirection = Enum.PoseEasingDirection.Out,
					children = {},
				}
			end
		end

		-- Enlazar cada nodo con su padre (otro joint o la raíz Part0).
		for _, joint in joints do
			local node = nodeByJointId[joint.id]
			if node == nil then
				continue
			end
			local parentNode = if joint.parentId ~= nil then nodeByJointId[joint.parentId] else nil
			if parentNode ~= nil then
				table.insert(parentNode.children, node)
			else
				local rootNode = getOrCreateRootPose(joint.part0Name)
				table.insert(rootNode.children, node)
			end
		end

		table.insert(encodedKeyframes, {
			time = t,
			rootPoses = rootPoses,
		})
	end

	if #encodedKeyframes == 0 then
		return nil, "Ningún keyframe coincide con los joints activos del rig."
	end

	return {
		clipName = if snapshot.clipName ~= "" then snapshot.clipName else "Clip_01",
		duration = snapshot.duration,
		fps = snapshot.fps,
		loop = snapshot.loop,
		priority = snapshot.priority,
		keyframes = encodedKeyframes,
	},
		nil
end

function ClipCodec.decode(joints: { JointSpec }, encoded: EncodedClip): (TimelineState.ClipSnapshot, { string })
	local byPair: { [string]: string } = {}
	local byPart1: { [string]: { string } } = {}

	for _, joint in joints do
		local pairKey = joint.part0Name .. "\0" .. joint.part1Name
		if byPair[pairKey] == nil then
			byPair[pairKey] = joint.id
		end
		local list = byPart1[joint.part1Name]
		if list == nil then
			list = {}
			byPart1[joint.part1Name] = list
		end
		table.insert(list, joint.id)
	end

	local function resolveJointId(parentName: string?, partName: string): string?
		if parentName ~= nil then
			local exact = byPair[parentName .. "\0" .. partName]
			if exact ~= nil then
				return exact
			end
		end
		local candidates = byPart1[partName]
		if candidates ~= nil and #candidates == 1 then
			return candidates[1]
		end
		return nil
	end

	local keyframes: { [string]: { TimelineState.KeyframeData } } = {}
	local unmatchedSet: { [string]: boolean } = {}
	local nextSeq = 0
	local maxTime = 0

	local function visitPose(node: EncodedPoseNode, parentName: string?, timestamp: number)
		if node.weight > 0 then
			local jointId = resolveJointId(parentName, node.name)
			if jointId ~= nil then
				local list = keyframes[jointId]
				if list == nil then
					list = {}
					keyframes[jointId] = list
				end
				local existing = findKeyframeAtTime(list, timestamp)
				if existing ~= nil then
					existing.transform = node.cframe
					existing.easingStyle = node.easingStyle
					existing.easingDirection = node.easingDirection
				else
					nextSeq += 1
					table.insert(list, {
						id = string.format("kf_%d", nextSeq),
						jointId = jointId,
						time = timestamp,
						easingStyle = node.easingStyle,
						easingDirection = node.easingDirection,
						transform = node.cframe,
					})
				end
				if timestamp > maxTime then
					maxTime = timestamp
				end
			else
				unmatchedSet[node.name] = true
			end
		end

		for _, child in node.children do
			visitPose(child, node.name, timestamp)
		end
	end

	for _, kf in encoded.keyframes do
		local timestamp = math.max(0, kf.time)
		for _, rootPose in kf.rootPoses do
			visitPose(rootPose, nil, timestamp)
		end
	end

	for _, list in keyframes do
		table.sort(list, function(a: TimelineState.KeyframeData, b: TimelineState.KeyframeData): boolean
			return a.time < b.time
		end)
	end

	local warnings: { string } = {}
	local unmatchedNames: { string } = {}
	for name in unmatchedSet do
		table.insert(unmatchedNames, name)
	end
	table.sort(unmatchedNames)
	if #unmatchedNames > 0 then
		table.insert(
			warnings,
			string.format("Joints no encontrados en el rig actual: %s", table.concat(unmatchedNames, ", "))
		)
	end

	local resolvedFps = if encoded.fps == 24 or encoded.fps == 30 or encoded.fps == 60 then encoded.fps else 60
	local resolvedDuration = math.max(encoded.duration, maxTime, 0.1)
	if maxTime == 0 and encoded.duration <= 0 then
		resolvedDuration = 1.0
	end

	local snapshot: TimelineState.ClipSnapshot = {
		clipName = if encoded.clipName ~= "" then encoded.clipName else "Clip_01",
		duration = math.clamp(math.floor(resolvedDuration * 100 + 0.5) / 100, 0.1, 60),
		fps = resolvedFps,
		loop = encoded.loop,
		priority = encoded.priority,
		keyframes = keyframes,
	}

	return snapshot, warnings
end

return ClipCodec
