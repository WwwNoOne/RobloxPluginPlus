--!strict
-- Integración con Roblox Studio para guardar, cargar y exportar KeyframeSequence.
-- Usa ChangeHistoryService para que guardar sea reversible con Ctrl+Z en Studio,
-- y plugin:SaveSelectedToRoblox() para publicar sin dependencias de NyxAnimations.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Selection = game:GetService("Selection")

local RigScanner = require(script.Parent.Parent.Domain.RigScanner)
local TimelineState = require(script.Parent.Parent.Domain.TimelineState)
local ClipCodec = require(script.Parent.Parent.Domain.ClipCodec)

local ANIM_SAVES_NAME = "AnimSaves"
local ATTR_FPS = "NyxFps"
local ATTR_DURATION = "NyxDuration"

local ClipSerializer = {}

local function toJointSpecs(rigInfo: RigScanner.RigInfo): { ClipCodec.JointSpec }
	local specs: { ClipCodec.JointSpec } = {}
	for _, joint in rigInfo.joints do
		table.insert(specs, {
			id = joint.id,
			part0Name = joint.part0.Name,
			part1Name = joint.part1.Name,
			parentId = joint.parentId,
		})
	end
	return specs
end

local function buildPoseInstance(node: ClipCodec.EncodedPoseNode): Pose
	local pose = Instance.new("Pose")
	pose.Name = node.name
	pose.CFrame = node.cframe
	pose.Weight = node.weight
	pose.EasingStyle = node.easingStyle
	pose.EasingDirection = node.easingDirection

	for _, childNode in node.children do
		local childPose = buildPoseInstance(childNode)
		childPose.Parent = pose
	end

	return pose
end

local function readPoseNode(pose: Pose): ClipCodec.EncodedPoseNode
	local children: { ClipCodec.EncodedPoseNode } = {}
	for _, child in pose:GetChildren() do
		if child:IsA("Pose") then
			table.insert(children, readPoseNode(child))
		end
	end

	return {
		name = pose.Name,
		cframe = pose.CFrame,
		weight = pose.Weight,
		easingStyle = pose.EasingStyle,
		easingDirection = pose.EasingDirection,
		children = children,
	}
end

function ClipSerializer.buildSequence(
	rigInfo: RigScanner.RigInfo,
	snapshot: TimelineState.ClipSnapshot
): (KeyframeSequence?, string?)
	local encoded, errMsg = ClipCodec.encode(toJointSpecs(rigInfo), snapshot)
	if encoded == nil then
		return nil, errMsg
	end

	local sequence = Instance.new("KeyframeSequence")
	sequence.Name = encoded.clipName
	sequence.Loop = encoded.loop
	sequence.Priority = encoded.priority
	sequence:SetAttribute(ATTR_FPS, encoded.fps)
	sequence:SetAttribute(ATTR_DURATION, encoded.duration)

	for _, kfData in encoded.keyframes do
		local keyframe = Instance.new("Keyframe")
		keyframe.Name = "Keyframe"
		keyframe.Time = kfData.time
		for _, rootNode in kfData.rootPoses do
			local rootPose = buildPoseInstance(rootNode)
			rootPose.Parent = keyframe
		end
		keyframe.Parent = sequence
	end

	return sequence, nil
end

function ClipSerializer.listSavedClips(rigModel: Model): { KeyframeSequence }
	if not RigScanner.isRigAlive(rigModel) then
		return {}
	end
	local container = rigModel:FindFirstChild(ANIM_SAVES_NAME)
	if container == nil then
		return {}
	end

	local clips: { KeyframeSequence } = {}
	for _, child in container:GetChildren() do
		if child:IsA("KeyframeSequence") then
			table.insert(clips, child)
		end
	end
	table.sort(clips, function(a: KeyframeSequence, b: KeyframeSequence): boolean
		return string.lower(a.Name) < string.lower(b.Name)
	end)
	return clips
end

function ClipSerializer.saveToRig(
	rigInfo: RigScanner.RigInfo,
	snapshot: TimelineState.ClipSnapshot
): (KeyframeSequence?, string?)
	local rigModel = rigInfo.model
	if not RigScanner.isRigAlive(rigModel) then
		return nil, "El rig activo ya no existe en la escena."
	end

	local sequence, buildErr = ClipSerializer.buildSequence(rigInfo, snapshot)
	if sequence == nil then
		return nil, buildErr
	end

	local recording =
		ChangeHistoryService:TryBeginRecording("NyxAnimations_SaveClip", "Guardar animación " .. sequence.Name)

	local ok, saveErr = pcall(function()
		local container = rigModel:FindFirstChild(ANIM_SAVES_NAME)
		if container == nil then
			local model = Instance.new("Model")
			model.Name = ANIM_SAVES_NAME
			model.Parent = rigModel
			container = model
		end

		if container ~= nil then
			local existing = container:FindFirstChild(sequence.Name)
			if existing ~= nil and existing:IsA("KeyframeSequence") then
				existing:Destroy()
			end
			sequence.Parent = container
		end
	end)

	if not ok then
		sequence:Destroy()
		if recording ~= nil then
			ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
		end
		return nil, "No se pudo guardar en AnimSaves: " .. tostring(saveErr)
	end

	if recording ~= nil then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end

	return sequence, nil
end

function ClipSerializer.loadFromSequence(
	sequence: KeyframeSequence,
	rigInfo: RigScanner.RigInfo
): (TimelineState.ClipSnapshot?, string?)
	if sequence.Parent == nil then
		return nil, "El KeyframeSequence seleccionado ya no existe."
	end

	local encodedKeyframes: { ClipCodec.EncodedKeyframe } = {}
	for _, child in sequence:GetChildren() do
		if child:IsA("Keyframe") then
			local rootPoses: { ClipCodec.EncodedPoseNode } = {}
			for _, poseChild in child:GetChildren() do
				if poseChild:IsA("Pose") then
					table.insert(rootPoses, readPoseNode(poseChild))
				end
			end
			table.insert(encodedKeyframes, {
				time = child.Time,
				rootPoses = rootPoses,
			})
		end
	end

	if #encodedKeyframes == 0 then
		return nil, "El KeyframeSequence no contiene keyframes."
	end

	local attrFps = sequence:GetAttribute(ATTR_FPS)
	local attrDuration = sequence:GetAttribute(ATTR_DURATION)

	local encoded: ClipCodec.EncodedClip = {
		clipName = sequence.Name,
		duration = if typeof(attrDuration) == "number" then attrDuration else 0,
		fps = if typeof(attrFps) == "number" then attrFps else 60,
		loop = sequence.Loop,
		priority = sequence.Priority,
		keyframes = encodedKeyframes,
	}

	local snapshot, warnings = ClipCodec.decode(toJointSpecs(rigInfo), encoded)
	local notice = if #warnings > 0 then table.concat(warnings, " ") else nil
	return snapshot, notice
end

function ClipSerializer.exportToRoblox(pluginObj: Plugin?, sequence: KeyframeSequence): (boolean, string?)
	if pluginObj == nil then
		return false, "Referencia de plugin no disponible para publicar en Roblox."
	end
	if sequence.Parent == nil then
		return false, "Guarda el clip antes de exportarlo."
	end

	-- SaveSelectedToRoblox depende de la selección activa mientras el diálogo está abierto.
	Selection:Set({ sequence })
	local ok, errMsg = pcall(function()
		pluginObj:SaveSelectedToRoblox()
	end)
	if not ok then
		return false, "No se pudo abrir la ventana de publicación: " .. tostring(errMsg)
	end
	return true, nil
end

return ClipSerializer
