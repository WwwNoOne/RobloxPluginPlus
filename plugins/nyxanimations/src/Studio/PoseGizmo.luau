--!strict
-- Gizmos 3D en viewport (ArcHandles para rotación, Handles para traslación)
-- alojados en CoreGui para no contaminar Workspace ni el historial del juego.

local CoreGui = game:GetService("CoreGui")

local RigScanner = require(script.Parent.Parent.Domain.RigScanner)
local RigController = require(script.Parent.RigController)
local Theme = require(script.Parent.Parent.Theme)

export type GizmoMode = "rotate" | "move" | "off"

export type PoseGizmo = {
	setTarget: (self: PoseGizmo, joint: RigScanner.JointInfo?, mode: GizmoMode, visible: boolean) -> (),
	destroy: (self: PoseGizmo) -> (),
}

local PoseGizmo = {}

function PoseGizmo.new(
	rigController: RigController.RigController,
	onDragStart: () -> (),
	onPoseChanged: (jointId: string, committed: boolean) -> ()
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

	local activeJoint: RigScanner.JointInfo? = nil
	local dragStartTransform: CFrame? = nil
	local connections: { RBXScriptConnection } = {}

	table.insert(
		connections,
		arcHandles.MouseButton1Down:Connect(function()
			local joint = activeJoint
			if joint == nil then
				return
			end
			onDragStart()
			dragStartTransform = rigController:readLiveTransform(joint)
		end)
	)

	table.insert(
		connections,
		arcHandles.MouseDrag:Connect(function(axis: Enum.Axis, relativeAngle: number)
			local joint = activeJoint
			local startCf = dragStartTransform
			if joint == nil or startCf == nil then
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

			local nextTransform = startCf * CFrame.Angles(rx, ry, rz)
			rigController:applyJointTransform(joint.id, nextTransform)
			onPoseChanged(joint.id, false)
		end)
	)

	table.insert(
		connections,
		arcHandles.MouseButton1Up:Connect(function()
			local joint = activeJoint
			if dragStartTransform ~= nil and joint ~= nil then
				dragStartTransform = nil
				onPoseChanged(joint.id, true)
			else
				dragStartTransform = nil
			end
		end)
	)

	table.insert(
		connections,
		moveHandles.MouseButton1Down:Connect(function()
			local joint = activeJoint
			if joint == nil then
				return
			end
			onDragStart()
			dragStartTransform = rigController:readLiveTransform(joint)
		end)
	)

	table.insert(
		connections,
		moveHandles.MouseDrag:Connect(function(face: Enum.NormalId, distance: number)
			local joint = activeJoint
			local startCf = dragStartTransform
			if joint == nil or startCf == nil then
				return
			end

			local offset = Vector3.FromNormalId(face) * distance
			local nextTransform = startCf * CFrame.new(offset)
			rigController:applyJointTransform(joint.id, nextTransform)
			onPoseChanged(joint.id, false)
		end)
	)

	table.insert(
		connections,
		moveHandles.MouseButton1Up:Connect(function()
			local joint = activeJoint
			if dragStartTransform ~= nil and joint ~= nil then
				dragStartTransform = nil
				onPoseChanged(joint.id, true)
			else
				dragStartTransform = nil
			end
		end)
	)

	local gizmo = {} :: PoseGizmo

	function gizmo.setTarget(_self: PoseGizmo, joint: RigScanner.JointInfo?, mode: GizmoMode, visible: boolean)
		activeJoint = joint
		dragStartTransform = nil

		if not visible or joint == nil or mode == "off" or joint.part1.Parent == nil then
			arcHandles.Adornee = nil
			arcHandles.Visible = false
			moveHandles.Adornee = nil
			moveHandles.Visible = false
			return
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
		activeJoint = nil
		dragStartTransform = nil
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
