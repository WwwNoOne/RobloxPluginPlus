--!strict
-- Detección y lectura segura de Rigs basados en Motor6D.
-- Solo lectura: no modifica el modelo ni las propiedades del juego.

export type JointInfo = {
	id: string,
	name: string,
	motor: Motor6D,
	part0: BasePart,
	part1: BasePart,
	parentId: string?,
	depth: number,
	hasChildren: boolean,
}

export type RigInfo = {
	model: Model,
	name: string,
	rigType: string,
	joints: { JointInfo },
}

local RigScanner = {}

local function getValidMotors(model: Model): { Motor6D }
	local motors: { Motor6D } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Motor6D") then
			local part0 = descendant.Part0
			local part1 = descendant.Part1
			if part0 ~= nil and part1 ~= nil then
				table.insert(motors, descendant)
			end
		end
	end
	return motors
end

local function findAncestorRig(instance: Instance): Model?
	local current: Instance? = instance
	while current ~= nil and current ~= workspace and current ~= game do
		if current:IsA("Model") then
			if #getValidMotors(current) > 0 then
				return current
			end
		end
		current = current.Parent
	end
	return nil
end

function RigScanner.findRigFromInstances(instances: { Instance }): (Model?, string?)
	if #instances == 0 then
		return nil, nil
	end

	for _, instance in instances do
		local rig = findAncestorRig(instance)
		if rig ~= nil then
			return rig, nil
		end
	end

	return nil, "La selección actual no contiene un Rig con Motor6D válidos."
end

function RigScanner.isRigAlive(model: Model?): boolean
	if model == nil then
		return false
	end
	return model.Parent ~= nil and model:IsDescendantOf(game)
end

local function detectRigType(model: Model): string
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		if humanoid.RigType == Enum.HumanoidRigType.R15 then
			return "R15"
		elseif humanoid.RigType == Enum.HumanoidRigType.R6 then
			return "R6"
		end
	end

	if model:FindFirstChildOfClass("AnimationController") ~= nil then
		return "Custom"
	end

	return "Rig"
end

function RigScanner.scanRig(model: Model): RigInfo
	local motors = getValidMotors(model)

	local motorIds: { [Motor6D]: string } = {}
	local usedIds: { [string]: number } = {}
	local motorByPart1: { [BasePart]: Motor6D } = {}

	for _, motor in motors do
		local baseId = motor:GetFullName()
		local count = usedIds[baseId] or 0
		count += 1
		usedIds[baseId] = count
		local id = if count == 1 then baseId else string.format("%s#%d", baseId, count)
		motorIds[motor] = id

		local part1 = motor.Part1
		if part1 ~= nil and motorByPart1[part1] == nil then
			motorByPart1[part1] = motor
		end
	end

	local childrenMap: { [Motor6D]: { Motor6D } } = {}
	local roots: { Motor6D } = {}

	for _, motor in motors do
		local part0 = motor.Part0
		local parentMotor = if part0 ~= nil then motorByPart1[part0] else nil
		if parentMotor ~= nil and parentMotor ~= motor then
			local list = childrenMap[parentMotor]
			if list == nil then
				list = {}
				childrenMap[parentMotor] = list
			end
			table.insert(list, motor)
		else
			table.insert(roots, motor)
		end
	end

	local function sortMotors(list: { Motor6D })
		table.sort(list, function(a: Motor6D, b: Motor6D): boolean
			local aName = if a.Part1 ~= nil then a.Part1.Name else a.Name
			local bName = if b.Part1 ~= nil then b.Part1.Name else b.Name
			if aName == bName then
				return a.Name < b.Name
			end
			return aName < bName
		end)
	end

	sortMotors(roots)
	for _, list in childrenMap do
		sortMotors(list)
	end

	local joints: { JointInfo } = {}
	local visited: { [Motor6D]: boolean } = {}

	local function visit(motor: Motor6D, parentId: string?, depth: number)
		if visited[motor] then
			return
		end
		visited[motor] = true

		local part0 = motor.Part0
		local part1 = motor.Part1
		if part0 == nil or part1 == nil then
			return
		end

		local id = motorIds[motor]
		local childList = childrenMap[motor]
		local hasChildren = childList ~= nil and #childList > 0

		table.insert(joints, {
			id = id,
			name = part1.Name,
			motor = motor,
			part0 = part0,
			part1 = part1,
			parentId = parentId,
			depth = depth,
			hasChildren = hasChildren,
		})

		if childList ~= nil then
			for _, child in childList do
				visit(child, id, depth + 1)
			end
		end
	end

	for _, root in roots do
		visit(root, nil, 0)
	end

	-- Respaldo por si existiera un ciclo aislado sin raíz clara.
	for _, motor in motors do
		if not visited[motor] then
			visit(motor, nil, 0)
		end
	end

	return {
		model = model,
		name = model.Name,
		rigType = detectRigType(model),
		joints = joints,
	}
end

return RigScanner
