--!strict
-- Controlador del Rig en Studio (Edit Mode):
-- guarda la pose de reposo (C0), lee poses reales movidas en el viewport,
-- aplica animaciones en vivo y restaura siempre el rig al cerrar o cambiar.

local RigScanner = require(script.Parent.Parent.Domain.RigScanner)
local PoseEvaluator = require(script.Parent.Parent.Domain.PoseEvaluator)

export type RigController = {
	bind: (self: RigController, rigInfo: RigScanner.RigInfo?) -> (),
	readLiveTransform: (self: RigController, joint: RigScanner.JointInfo) -> CFrame,
	applyJointTransform: (self: RigController, jointId: string, transform: CFrame) -> (),
	applyEvaluatedPose: (
		self: RigController,
		keyframesByJoint: { [string]: { PoseEvaluator.KeyframeSample } },
		time: number,
		resetUnkeyed: boolean?
	) -> (),
	resetJoint: (self: RigController, jointId: string) -> (),
	restoreRestPose: (self: RigController) -> (),
	destroy: (self: RigController) -> (),
}

local RigController = {}

function RigController.new(): RigController
	local activeRig: RigScanner.RigInfo? = nil
	local restC0ByJoint: { [string]: CFrame } = {}
	local restAnchoredCFrame: { [BasePart]: CFrame } = {}
	local currentTransformByJoint: { [string]: CFrame } = {}

	local function applyMotorTransform(joint: RigScanner.JointInfo, transform: CFrame)
		local restC0 = restC0ByJoint[joint.id]
		if restC0 == nil or joint.motor.Parent == nil then
			return
		end

		currentTransformByJoint[joint.id] = transform
		joint.motor.Transform = CFrame.identity
		joint.motor.C0 = restC0 * transform

		-- Si Part1 está anclada en Edit Mode, el solver de joints no la moverá sola;
		-- reflejamos la cinemática directa (FK) exacta.
		if joint.part1.Anchored and joint.part0.Parent ~= nil and joint.part1.Parent ~= nil then
			joint.part1.CFrame = joint.part0.CFrame * joint.motor.C0 * joint.motor.C1:Inverse()
		end
	end

	local function syncAnchoredDescendants()
		local rig = activeRig
		if rig == nil then
			return
		end
		for _, joint in rig.joints do
			if joint.part1.Anchored and joint.motor.Parent ~= nil and joint.part0.Parent ~= nil then
				joint.part1.CFrame = joint.part0.CFrame * joint.motor.C0 * joint.motor.C1:Inverse()
			end
		end
	end

	local controller = {} :: RigController

	function controller.restoreRestPose(_self: RigController)
		local rig = activeRig
		if rig == nil then
			return
		end

		for _, joint in rig.joints do
			local restC0 = restC0ByJoint[joint.id]
			if restC0 ~= nil and joint.motor.Parent ~= nil then
				joint.motor.Transform = CFrame.identity
				joint.motor.C0 = restC0
			end
			currentTransformByJoint[joint.id] = CFrame.identity
		end

		for part, cframe in restAnchoredCFrame do
			if part.Parent ~= nil and part.Anchored then
				part.CFrame = cframe
			end
		end
	end

	function controller.bind(self: RigController, rigInfo: RigScanner.RigInfo?)
		self:restoreRestPose()

		activeRig = rigInfo
		table.clear(restC0ByJoint)
		table.clear(restAnchoredCFrame)
		table.clear(currentTransformByJoint)

		if rigInfo == nil then
			return
		end

		for _, joint in rigInfo.joints do
			if joint.motor.Parent ~= nil then
				restC0ByJoint[joint.id] = joint.motor.C0
				currentTransformByJoint[joint.id] = CFrame.identity
			end
			if joint.part1.Anchored and restAnchoredCFrame[joint.part1] == nil then
				restAnchoredCFrame[joint.part1] = joint.part1.CFrame
			end
		end
	end

	function controller.readLiveTransform(_self: RigController, joint: RigScanner.JointInfo): CFrame
		local restC0 = restC0ByJoint[joint.id]
		if restC0 == nil or joint.motor.Parent == nil then
			return CFrame.identity
		end

		-- Calcula el Transform real comparando Part0 y Part1 en el viewport:
		-- funciona tanto si el usuario movió la pieza con herramientas nativas de Studio
		-- como si usó los gizmos 3D o controles numéricos de NyxAnimations.
		if joint.part0.Parent ~= nil and joint.part1.Parent ~= nil then
			local relativeToPart0 = joint.part0.CFrame:Inverse() * joint.part1.CFrame
			local liveTransform = restC0:Inverse() * relativeToPart0 * joint.motor.C1
			return liveTransform
		end

		return currentTransformByJoint[joint.id] or CFrame.identity
	end

	function controller.applyJointTransform(_self: RigController, jointId: string, transform: CFrame)
		local rig = activeRig
		if rig == nil then
			return
		end

		for _, joint in rig.joints do
			if joint.id == jointId then
				applyMotorTransform(joint, transform)
				syncAnchoredDescendants()
				return
			end
		end
	end

	function controller.applyEvaluatedPose(
		_self: RigController,
		keyframesByJoint: { [string]: { PoseEvaluator.KeyframeSample } },
		time: number,
		resetUnkeyed: boolean?
	)
		local rig = activeRig
		if rig == nil then
			return
		end

		-- Los joints vienen en orden topológico (padre antes que hijo) desde RigScanner.
		-- Con resetUnkeyed = true (p. ej. al deshacer o cargar un clip), los joints sin keyframes vuelven a reposo.
		for _, joint in rig.joints do
			local list = keyframesByJoint[joint.id]
			if list ~= nil and #list > 0 then
				local transform = PoseEvaluator.evaluateTrack(list, time)
				applyMotorTransform(joint, transform)
			elseif resetUnkeyed then
				applyMotorTransform(joint, CFrame.identity)
			end
		end
		syncAnchoredDescendants()
	end

	function controller.resetJoint(self: RigController, jointId: string)
		self:applyJointTransform(jointId, CFrame.identity)
	end

	function controller.destroy(self: RigController)
		self:restoreRestPose()
		activeRig = nil
		table.clear(restC0ByJoint)
		table.clear(restAnchoredCFrame)
		table.clear(currentTransformByJoint)
	end

	return controller
end

return RigController
