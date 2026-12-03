--!strict
-- Gizmos 3D en viewport (ArcHandles para rotación, Handles para traslación)
-- alojados en CoreGui para no contaminar Workspace ni el historial del juego.
-- Soporta manipulación de un joint individual o de varios joints vinculados a un controlador.

local CoreGui = game:GetService("CoreGui")

local RigScanner = require(script.Parent.Parent.Domain.RigScanner)
local RigController = require(script.Parent.RigController)
local Theme = require(script.Parent.Parent.Theme)

export type GizmoMode = "rotate" | "move" | "off"

export type PoseGizmo = {
	setTarget: (
		self: PoseGizmo,
		joint: RigScanner.JointInfo?,
		mode: GizmoMode,
		visible: boolean,
		extraJoints: { RigScanner.JointInfo }?
	) -> (),
	destroy: (self: PoseGizmo) -> (),
}

local PoseGizmo = {}

function PoseGizmo.new(
	rigController: RigController.RigController,
	onDragStart: () -> (),
	onPoseChanged: (jointIds: { string }, committed: boolean) -> ()
): PoseGizmo
	local folder = Instance.new("Folder")
	folder.Name = "NyxAnimations_Gizmos"
	folder.Archivable = false
	folder.Parent = CoreGui

	local arcHandles = Instance.new("ArcHandles")
	arcHandles.Name = "RotateGizmo"
	arcHandles.Archivable = false
	arcHandles.Axes = Axes.new(Enum.Axis.X, Enum.Axis.Y, Enum.Axis.Z)
	arcHandles.Color3 = Theme.Accent
	arcHandles.Visible = false
	arcHandles.Parent = folder

	local moveHandles = Instance.new("Handles")
	moveHandles.Name = "MoveGizmo"
	moveHandles.Archivable = false
	moveHandles.Style = Enum.HandlesStyle.Movement
	moveHandles.Faces = Faces.new(
		Enum.NormalId.Right,
		Enum.NormalId.Left,
		Enum.NormalId.Top,
		Enum.NormalId.Bottom,
		Enum.NormalId.Front,
		Enum.NormalId.Back
	)
	moveHandles.Color3 = Theme.Accent
	moveHandles.Visible = false
	moveHandles.Parent = folder

	local activeJoints: { RigScanner.JointInfo } = {}
	local dragStartByJointId: { [string]: CFrame } = {}
	local isDragging = false
	local connections: { RBXScriptConnection } = {}

	local function getActiveJointIds(): { string }
		local ids: { string } = {}
		for _, j in activeJoints do
			table.insert(ids, j.id)
		end
		return ids
	end

	local function beginDrag()
		if #activeJoints == 0 then
			return
		end
		onDragStart()
		table.clear(dragStartByJointId)
		for _, joint in activeJoints do
			dragStartByJointId[joint.id] = rigController:readLiveTransform(joint)
		end
		isDragging = true
	end

	local function finishDrag()
		if isDragging and #activeJoints > 0 then
			isDragging = false
			table.clear(dragStartByJointId)
			onPoseChanged(getActiveJointIds(), true)
		else
			isDragging = false
			table.clear(dragStartByJointId)
		end
	end

	table.insert(
		connections,
		arcHandles.MouseButton1Down:Connect(function()
			beginDrag()
		end)
	)

	table.insert(
		connections,
		arcHandles.MouseDrag:Connect(function(axis: Enum.Axis, relativeAngle: number)
			if not isDragging or #activeJoints == 0 then
				return
			end

			local rx, ry, rz = 0, 0, 0
			if axis == Enum.Axis.X then
				rx = relativeAngle
			elseif axis == Enum.Axis.Y then
				ry = relativeAngle
			elseif axis == Enum.Axis.Z then
				rz = relativeAngle
			end

			-- Distribuir suavemente si un controlador mueve varias articulaciones a la vez.
			local share = 1 / #activeJoints
			local delta = CFrame.Angles(rx * share, ry * share, rz * share)

			for _, joint in activeJoints do
				local startCf = dragStartByJointId[joint.id]
				if startCf ~= nil then
					rigController:applyJointTransform(joint.id, startCf * delta)
				end
			end
			onPoseChanged(getActiveJointIds(), false)
		end)
	)

	table.insert(
		connections,
		arcHandles.MouseButton1Up:Connect(function()
			finishDrag()
		end)
	)

	table.insert(
		connections,
		moveHandles.MouseButton1Down:Connect(function()
			beginDrag()
		end)
	)

	table.insert(
		connections,
		moveHandles.MouseDrag:Connect(function(face: Enum.NormalId, distance: number)
			if not isDragging or #activeJoints == 0 then
				return
			end

			local offset = Vector3.FromNormalId(face) * distance
			local delta = CFrame.new(offset)

			for _, joint in activeJoints do
				local startCf = dragStartByJointId[joint.id]
				if startCf ~= nil then
					rigController:applyJointTransform(joint.id, startCf * delta)
				end
			end
			onPoseChanged(getActiveJointIds(), false)
		end)
	)

	table.insert(
		connections,
		moveHandles.MouseButton1Up:Connect(function()
			finishDrag()
		end)
	)

	local gizmo = {} :: PoseGizmo

	function gizmo.setTarget(
		_self: PoseGizmo,
		joint: RigScanner.JointInfo?,
		mode: GizmoMode,
		visible: boolean,
		extraJoints: { RigScanner.JointInfo }?
	)
		table.clear(activeJoints)
		table.clear(dragStartByJointId)
		isDragging = false

		if not visible or joint == nil or mode == "off" or joint.part1.Parent == nil then
			arcHandles.Adornee = nil
			arcHandles.Visible = false
			moveHandles.Adornee = nil
			moveHandles.Visible = false
			return
		end

		table.insert(activeJoints, joint)
		if extraJoints ~= nil then
			for _, extra in extraJoints do
				if extra.id ~= joint.id and extra.part1.Parent ~= nil then
					table.insert(activeJoints, extra)
				end
			end
		end

		if mode == "rotate" then
			arcHandles.Adornee = joint.part1
			arcHandles.Visible = true
			moveHandles.Adornee = nil
			moveHandles.Visible = false
		else
			moveHandles.Adornee = joint.part1
			moveHandles.Visible = true
			arcHandles.Adornee = nil
			arcHandles.Visible = false
		end
	end

	function gizmo.destroy(_self: PoseGizmo)
		table.clear(activeJoints)
		table.clear(dragStartByJointId)
		isDragging = false
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)
		arcHandles.Adornee = nil
		moveHandles.Adornee = nil
		folder:Destroy()
	end

	return gizmo
end

return PoseGizmo
