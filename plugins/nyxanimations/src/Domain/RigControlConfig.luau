--!strict
-- Modelo de datos, presets estilo Blender (R15/R6/Custom), geometría wireframe y serialización
-- de controladores visuales de Rig (Rig Studio). Dominio puro, testeable en Lune.

export type ControlShape = "circle" | "diamond" | "box" | "arrow" | "cross" | "sphere"
export type ControlRole = "root" | "pelvis" | "spine" | "head" | "hand" | "foot" | "pole" | "custom"

export type JointDescriptor = {
	id: string,
	name: string,
	part0Name: string,
	part1Name: string,
	parentId: string?,
	hasChildren: boolean,
}

export type RigControl = {
	id: string,
	name: string,
	role: ControlRole,
	group: string,
	shape: ControlShape,
	colorHex: string,
	size: number,
	offset: Vector3,
	orientationDeg: Vector3,
	jointIds: { string },
	anchorJointId: string,
	anchorToPart0: boolean,
	visible: boolean,
	locked: boolean,
}

export type RigControlSet = {
	rigType: string,
	controls: { RigControl },
	hiddenGroups: { [string]: boolean },
}

export type WirePath = {
	points: { Vector3 },
	loop: boolean,
}

export type SerializedControl = {
	id: string,
	name: string,
	role: ControlRole,
	group: string,
	shape: ControlShape,
	colorHex: string,
	size: number,
	offset: { number },
	orientationDeg: { number },
	jointPartNames: { string },
	anchorPartName: string,
	anchorToPart0: boolean,
	visible: boolean,
	locked: boolean,
}

export type SerializedControlSet = {
	version: number,
	rigType: string,
	controls: { SerializedControl },
	hiddenGroups: { [string]: boolean },
}

local RigControlConfig = {}

RigControlConfig.SHAPES = {
	{ id = "circle" :: ControlShape, label = "Círculo" },
	{ id = "diamond" :: ControlShape, label = "Rombo" },
	{ id = "box" :: ControlShape, label = "Caja" },
	{ id = "arrow" :: ControlShape, label = "Flecha" },
	{ id = "cross" :: ControlShape, label = "Cruz" },
	{ id = "sphere" :: ControlShape, label = "Esfera" },
}

RigControlConfig.COLOR_SWATCHES = {
	{ label = "Violeta", hex = "#A78BFA" },
	{ label = "Oro", hex = "#FBBF24" },
	{ label = "Azul", hex = "#60A5FA" },
	{ label = "Rojo", hex = "#F87171" },
	{ label = "Verde", hex = "#34D399" },
	{ label = "Blanco", hex = "#E8EAF0" },
}

local COLOR_ROOT = "#A78BFA"
local COLOR_CENTER = "#FBBF24"
local COLOR_LEFT = "#60A5FA"
local COLOR_RIGHT = "#F87171"
local COLOR_POLE = "#34D399"

local VALID_SHAPES: { [string]: boolean } = {
	circle = true,
	diamond = true,
	box = true,
	arrow = true,
	cross = true,
	sphere = true,
}

local function findJointByPart1(joints: { JointDescriptor }, part1Name: string): JointDescriptor?
	for _, joint in joints do
		if joint.part1Name == part1Name then
			return joint
		end
	end
	return nil
end

local function makeControl(
	id: string,
	name: string,
	role: ControlRole,
	group: string,
	shape: ControlShape,
	colorHex: string,
	size: number,
	offset: Vector3,
	orientationDeg: Vector3,
	jointIds: { string },
	anchorJointId: string,
	anchorToPart0: boolean?
): RigControl
	return {
		id = id,
		name = name,
		role = role,
		group = group,
		shape = shape,
		colorHex = colorHex,
		size = size,
		offset = offset,
		orientationDeg = orientationDeg,
		jointIds = jointIds,
		anchorJointId = anchorJointId,
		anchorToPart0 = anchorToPart0 == true,
		visible = true,
		locked = false,
	}
end

local function buildR15Controls(joints: { JointDescriptor }): { RigControl }
	local controls: { RigControl } = {}

	local lowerTorso = findJointByPart1(joints, "LowerTorso")
	local upperTorso = findJointByPart1(joints, "UpperTorso")
	local head = findJointByPart1(joints, "Head")
	local leftHand = findJointByPart1(joints, "LeftHand")
	local rightHand = findJointByPart1(joints, "RightHand")
	local leftFoot = findJointByPart1(joints, "LeftFoot")
	local rightFoot = findJointByPart1(joints, "RightFoot")
	local leftLowerArm = findJointByPart1(joints, "LeftLowerArm")
	local rightLowerArm = findJointByPart1(joints, "RightLowerArm")
	local leftLowerLeg = findJointByPart1(joints, "LeftLowerLeg")
	local rightLowerLeg = findJointByPart1(joints, "RightLowerLeg")

	if lowerTorso ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_root",
				"Root",
				"root",
				"Core",
				"arrow",
				COLOR_ROOT,
				2.0,
				Vector3.new(0, -2.8, 0),
				Vector3.zero,
				{ lowerTorso.id },
				lowerTorso.id,
				true
			)
		)
		table.insert(
			controls,
			makeControl(
				"ctrl_pelvis",
				"Pelvis",
				"pelvis",
				"Core",
				"circle",
				COLOR_CENTER,
				1.35,
				Vector3.zero,
				Vector3.zero,
				{ lowerTorso.id },
				lowerTorso.id,
				false
			)
		)
	end

	if upperTorso ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_spine",
				"Spine",
				"spine",
				"Core",
				"circle",
				COLOR_CENTER,
				1.25,
				Vector3.new(0, 0.15, 0),
				Vector3.zero,
				{ upperTorso.id },
				upperTorso.id,
				false
			)
		)
	end

	if head ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_head",
				"Head",
				"head",
				"Core",
				"circle",
				COLOR_CENTER,
				0.95,
				Vector3.new(0, 0.2, 0),
				Vector3.zero,
				{ head.id },
				head.id,
				false
			)
		)
	end

	if leftHand ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_hand_l",
				"Hand_L",
				"hand",
				"Arms",
				"box",
				COLOR_LEFT,
				0.65,
				Vector3.zero,
				Vector3.zero,
				{ leftHand.id },
				leftHand.id,
				false
			)
		)
	end

	if rightHand ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_hand_r",
				"Hand_R",
				"hand",
				"Arms",
				"box",
				COLOR_RIGHT,
				0.65,
				Vector3.zero,
				Vector3.zero,
				{ rightHand.id },
				rightHand.id,
				false
			)
		)
	end

	if leftFoot ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_foot_l",
				"Foot_L",
				"foot",
				"Legs",
				"arrow",
				COLOR_LEFT,
				0.85,
				Vector3.new(0, -0.1, 0),
				Vector3.zero,
				{ leftFoot.id },
				leftFoot.id,
				false
			)
		)
	end

	if rightFoot ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_foot_r",
				"Foot_R",
				"foot",
				"Legs",
				"arrow",
				COLOR_RIGHT,
				0.85,
				Vector3.new(0, -0.1, 0),
				Vector3.zero,
				{ rightFoot.id },
				rightFoot.id,
				false
			)
		)
	end

	if leftLowerArm ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_pole_elbow_l",
				"Pole_Elbow_L",
				"pole",
				"Poles",
				"diamond",
				COLOR_POLE,
				0.42,
				Vector3.new(0, 0, 1.35),
				Vector3.zero,
				{ leftLowerArm.id },
				leftLowerArm.id,
				false
			)
		)
	end

	if rightLowerArm ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_pole_elbow_r",
				"Pole_Elbow_R",
				"pole",
				"Poles",
				"diamond",
				COLOR_POLE,
				0.42,
				Vector3.new(0, 0, 1.35),
				Vector3.zero,
				{ rightLowerArm.id },
				rightLowerArm.id,
				false
			)
		)
	end

	if leftLowerLeg ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_pole_knee_l",
				"Pole_Knee_L",
				"pole",
				"Poles",
				"diamond",
				COLOR_POLE,
				0.42,
				Vector3.new(0, 0, -1.35),
				Vector3.zero,
				{ leftLowerLeg.id },
				leftLowerLeg.id,
				false
			)
		)
	end

	if rightLowerLeg ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_pole_knee_r",
				"Pole_Knee_R",
				"pole",
				"Poles",
				"diamond",
				COLOR_POLE,
				0.42,
				Vector3.new(0, 0, -1.35),
				Vector3.zero,
				{ rightLowerLeg.id },
				rightLowerLeg.id,
				false
			)
		)
	end

	return controls
end

local function buildR6Controls(joints: { JointDescriptor }): { RigControl }
	local controls: { RigControl } = {}

	local torso = findJointByPart1(joints, "Torso")
	local head = findJointByPart1(joints, "Head")
	local leftArm = findJointByPart1(joints, "Left Arm")
	local rightArm = findJointByPart1(joints, "Right Arm")
	local leftLeg = findJointByPart1(joints, "Left Leg")
	local rightLeg = findJointByPart1(joints, "Right Leg")

	if torso ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_root",
				"Root",
				"root",
				"Core",
				"arrow",
				COLOR_ROOT,
				2.0,
				Vector3.new(0, -2.8, 0),
				Vector3.zero,
				{ torso.id },
				torso.id,
				true
			)
		)
		table.insert(
			controls,
			makeControl(
				"ctrl_pelvis",
				"Torso",
				"pelvis",
				"Core",
				"circle",
				COLOR_CENTER,
				1.4,
				Vector3.zero,
				Vector3.zero,
				{ torso.id },
				torso.id,
				false
			)
		)
	end

	if head ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_head",
				"Head",
				"head",
				"Core",
				"circle",
				COLOR_CENTER,
				0.95,
				Vector3.new(0, 0.2, 0),
				Vector3.zero,
				{ head.id },
				head.id,
				false
			)
		)
	end

	if leftArm ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_hand_l",
				"Arm_L",
				"hand",
				"Arms",
				"box",
				COLOR_LEFT,
				0.75,
				Vector3.new(0, -0.75, 0),
				Vector3.zero,
				{ leftArm.id },
				leftArm.id,
				false
			)
		)
	end

	if rightArm ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_hand_r",
				"Arm_R",
				"hand",
				"Arms",
				"box",
				COLOR_RIGHT,
				0.75,
				Vector3.new(0, -0.75, 0),
				Vector3.zero,
				{ rightArm.id },
				rightArm.id,
				false
			)
		)
	end

	if leftLeg ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_foot_l",
				"Leg_L",
				"foot",
				"Legs",
				"arrow",
				COLOR_LEFT,
				0.85,
				Vector3.new(0, -0.85, 0),
				Vector3.zero,
				{ leftLeg.id },
				leftLeg.id,
				false
			)
		)
	end

	if rightLeg ~= nil then
		table.insert(
			controls,
			makeControl(
				"ctrl_foot_r",
				"Leg_R",
				"foot",
				"Legs",
				"arrow",
				COLOR_RIGHT,
				0.85,
				Vector3.new(0, -0.85, 0),
				Vector3.zero,
				{ rightLeg.id },
				rightLeg.id,
				false
			)
		)
	end

	return controls
end

local function buildGenericControls(joints: { JointDescriptor }): { RigControl }
	local controls: { RigControl } = {}
	for idx, joint in joints do
		local isRoot = joint.parentId == nil
		local isLeaf = not joint.hasChildren
		local shape: ControlShape = if isRoot then "arrow" elseif isLeaf then "box" else "circle"
		local color = if isRoot then COLOR_ROOT elseif isLeaf then COLOR_LEFT else COLOR_CENTER
		local group = if isRoot then "Core" elseif isLeaf then "Custom" else "Core"
		local role: ControlRole = if isRoot then "root" else "custom"
		local size = if isRoot then 1.6 elseif isLeaf then 0.7 else 1.0

		table.insert(
			controls,
			makeControl(
				string.format("ctrl_%d", idx),
				joint.part1Name,
				role,
				group,
				shape,
				color,
				size,
				Vector3.zero,
				Vector3.zero,
				{ joint.id },
				joint.id,
				false
			)
		)
	end
	return controls
end

function RigControlConfig.generateDefault(rigType: string, joints: { JointDescriptor }): RigControlSet
	local controls: { RigControl } = {}
	if rigType == "R15" then
		controls = buildR15Controls(joints)
	elseif rigType == "R6" then
		controls = buildR6Controls(joints)
	end

	if #controls == 0 then
		controls = buildGenericControls(joints)
	end

	return {
		rigType = rigType,
		controls = controls,
		hiddenGroups = {},
	}
end

function RigControlConfig.getGroups(controlSet: RigControlSet): { string }
	local seen: { [string]: boolean } = {}
	local ordered: { string } = {}
	local preferred = { "Core", "Arms", "Legs", "Poles", "Custom" }

	for _, ctrl in controlSet.controls do
		seen[ctrl.group] = true
	end

	for _, name in preferred do
		if seen[name] then
			table.insert(ordered, name)
			seen[name] = nil
		end
	end

	local extras: { string } = {}
	for name in seen do
		table.insert(extras, name)
	end
	table.sort(extras)
	for _, name in extras do
		table.insert(ordered, name)
	end

	return ordered
end

function RigControlConfig.isControlVisible(controlSet: RigControlSet, control: RigControl): boolean
	if not control.visible then
		return false
	end
	if controlSet.hiddenGroups[control.group] then
		return false
	end
	return true
end

function RigControlConfig.findControlById(controlSet: RigControlSet, controlId: string?): RigControl?
	if controlId == nil then
		return nil
	end
	for _, ctrl in controlSet.controls do
		if ctrl.id == controlId then
			return ctrl
		end
	end
	return nil
end

function RigControlConfig.createCustomControl(
	controlSet: RigControlSet,
	joint: JointDescriptor,
	name: string?
): RigControl
	local seq = #controlSet.controls + 1
	local candidateId = string.format("ctrl_custom_%d", seq)
	while RigControlConfig.findControlById(controlSet, candidateId) ~= nil do
		seq += 1
		candidateId = string.format("ctrl_custom_%d", seq)
	end

	local ctrl = makeControl(
		candidateId,
		if name ~= nil and name ~= "" then name else "Ctrl_" .. joint.part1Name,
		"custom",
		"Custom",
		"circle",
		COLOR_ROOT,
		1.0,
		Vector3.zero,
		Vector3.zero,
		{ joint.id },
		joint.id,
		false
	)
	table.insert(controlSet.controls, ctrl)
	return ctrl
end

function RigControlConfig.removeControl(controlSet: RigControlSet, controlId: string): boolean
	for idx, ctrl in controlSet.controls do
		if ctrl.id == controlId then
			table.remove(controlSet.controls, idx)
			return true
		end
	end
	return false
end

function RigControlConfig.toggleJointBinding(control: RigControl, jointId: string): boolean
	for idx, existing in control.jointIds do
		if existing == jointId then
			-- Conservar al menos un joint vinculado en el controlador.
			if #control.jointIds <= 1 then
				return false
			end
			table.remove(control.jointIds, idx)
			if control.anchorJointId == jointId then
				control.anchorJointId = control.jointIds[1]
			end
			return true
		end
	end
	table.insert(control.jointIds, jointId)
	return true
end

local function circlePoints(radius: number, segments: number, plane: "XZ" | "XY" | "YZ"): { Vector3 }
	local pts: { Vector3 } = {}
	for i = 0, segments - 1 do
		local a = (i / segments) * math.pi * 2
		local c = math.cos(a) * radius
		local s = math.sin(a) * radius
		if plane == "XZ" then
			table.insert(pts, Vector3.new(c, 0, s))
		elseif plane == "XY" then
			table.insert(pts, Vector3.new(c, s, 0))
		else
			table.insert(pts, Vector3.new(0, c, s))
		end
	end
	return pts
end

function RigControlConfig.getShapePaths(shape: ControlShape, size: number): { WirePath }
	local r = math.clamp(size, 0.1, 10) * 0.5

	if shape == "circle" then
		local tick = r * 0.22
		return {
			{ points = circlePoints(r, 24, "XZ"), loop = true },
			-- Pequeña muesca frontal (-Z) para reconocer orientación estilo Blender
			{ points = { Vector3.new(0, 0, -r), Vector3.new(0, 0, -(r + tick)) }, loop = false },
		}
	elseif shape == "diamond" then
		-- Octaedro 3D estilo Pole Target de Blender
		local top = Vector3.new(0, r, 0)
		local bottom = Vector3.new(0, -r, 0)
		local p1 = Vector3.new(r, 0, 0)
		local p2 = Vector3.new(0, 0, r)
		local p3 = Vector3.new(-r, 0, 0)
		local p4 = Vector3.new(0, 0, -r)
		return {
			{ points = { p1, p2, p3, p4 }, loop = true },
			{ points = { top, p1, bottom, p3 }, loop = true },
			{ points = { top, p2, bottom, p4 }, loop = true },
		}
	elseif shape == "box" then
		local b1 = Vector3.new(-r, -r, -r)
		local b2 = Vector3.new(r, -r, -r)
		local b3 = Vector3.new(r, -r, r)
		local b4 = Vector3.new(-r, -r, r)
		local t1 = Vector3.new(-r, r, -r)
		local t2 = Vector3.new(r, r, -r)
		local t3 = Vector3.new(r, r, r)
		local t4 = Vector3.new(-r, r, r)
		return {
			{ points = { b1, b2, b3, b4 }, loop = true },
			{ points = { t1, t2, t3, t4 }, loop = true },
			{ points = { b1, t1 }, loop = false },
			{ points = { b2, t2 }, loop = false },
			{ points = { b3, t3 }, loop = false },
			{ points = { b4, t4 }, loop = false },
		}
	elseif shape == "arrow" then
		-- Flecha direccional apuntando a -Z (frente en Roblox) con base estable
		return {
			{
				points = {
					Vector3.new(0, 0, -r * 1.25),
					Vector3.new(r * 0.85, 0, -r * 0.2),
					Vector3.new(r * 0.35, 0, -r * 0.2),
					Vector3.new(r * 0.35, 0, r * 0.95),
					Vector3.new(-r * 0.35, 0, r * 0.95),
					Vector3.new(-r * 0.35, 0, -r * 0.2),
					Vector3.new(-r * 0.85, 0, -r * 0.2),
				},
				loop = true,
			},
		}
	elseif shape == "cross" then
		return {
			{ points = { Vector3.new(-r, 0, 0), Vector3.new(r, 0, 0) }, loop = false },
			{ points = { Vector3.new(0, -r, 0), Vector3.new(0, r, 0) }, loop = false },
			{ points = { Vector3.new(0, 0, -r), Vector3.new(0, 0, r) }, loop = false },
		}
	elseif shape == "sphere" then
		return {
			{ points = circlePoints(r, 18, "XZ"), loop = true },
			{ points = circlePoints(r, 18, "XY"), loop = true },
			{ points = circlePoints(r, 18, "YZ"), loop = true },
		}
	end

	return {
		{ points = circlePoints(r, 20, "XZ"), loop = true },
	}
end

function RigControlConfig.serialize(controlSet: RigControlSet, joints: { JointDescriptor }): SerializedControlSet
	local partNameById: { [string]: string } = {}
	for _, j in joints do
		partNameById[j.id] = j.part1Name
	end

	local outControls: { SerializedControl } = {}
	for _, ctrl in controlSet.controls do
		local partNames: { string } = {}
		for _, jid in ctrl.jointIds do
			local pName = partNameById[jid]
			if pName ~= nil then
				table.insert(partNames, pName)
			end
		end
		local anchorName = partNameById[ctrl.anchorJointId] or partNames[1] or ""
		if #partNames > 0 and anchorName ~= "" then
			table.insert(outControls, {
				id = ctrl.id,
				name = ctrl.name,
				role = ctrl.role,
				group = ctrl.group,
				shape = ctrl.shape,
				colorHex = ctrl.colorHex,
				size = ctrl.size,
				offset = { ctrl.offset.X, ctrl.offset.Y, ctrl.offset.Z },
				orientationDeg = { ctrl.orientationDeg.X, ctrl.orientationDeg.Y, ctrl.orientationDeg.Z },
				jointPartNames = partNames,
				anchorPartName = anchorName,
				anchorToPart0 = ctrl.anchorToPart0,
				visible = ctrl.visible,
				locked = ctrl.locked,
			})
		end
	end

	local hiddenCopy: { [string]: boolean } = {}
	for grp, hidden in controlSet.hiddenGroups do
		if hidden then
			hiddenCopy[grp] = true
		end
	end

	return {
		version = 1,
		rigType = controlSet.rigType,
		controls = outControls,
		hiddenGroups = hiddenCopy,
	}
end

function RigControlConfig.deserialize(
	data: any,
	joints: { JointDescriptor },
	fallbackRigType: string
): (RigControlSet?, string?)
	if typeof(data) ~= "table" or typeof(data.controls) ~= "table" then
		return nil, "Formato de configuración de controladores inválido."
	end

	local jointIdByPart1: { [string]: string } = {}
	for _, j in joints do
		if jointIdByPart1[j.part1Name] == nil then
			jointIdByPart1[j.part1Name] = j.id
		end
	end

	local controls: { RigControl } = {}
	local skipped = 0

	for _, raw in data.controls do
		if typeof(raw) ~= "table" or typeof(raw.jointPartNames) ~= "table" then
			skipped += 1
			continue
		end

		local resolvedJointIds: { string } = {}
		for _, pName in raw.jointPartNames do
			if typeof(pName) == "string" then
				local jid = jointIdByPart1[pName]
				if jid ~= nil then
					table.insert(resolvedJointIds, jid)
				end
			end
		end

		if #resolvedJointIds == 0 then
			skipped += 1
			continue
		end

		local anchorId = if typeof(raw.anchorPartName) == "string"
			then jointIdByPart1[raw.anchorPartName] or resolvedJointIds[1]
			else resolvedJointIds[1]

		local shapeStr = if typeof(raw.shape) == "string" and VALID_SHAPES[raw.shape] then raw.shape else "circle"
		local off = if typeof(raw.offset) == "table"
			then Vector3.new(tonumber(raw.offset[1]) or 0, tonumber(raw.offset[2]) or 0, tonumber(raw.offset[3]) or 0)
			else Vector3.zero
		local ori = if typeof(raw.orientationDeg) == "table"
			then Vector3.new(
				tonumber(raw.orientationDeg[1]) or 0,
				tonumber(raw.orientationDeg[2]) or 0,
				tonumber(raw.orientationDeg[3]) or 0
			)
			else Vector3.zero

		table.insert(controls, {
			id = if typeof(raw.id) == "string" and raw.id ~= ""
				then raw.id
				else string.format("ctrl_%d", #controls + 1),
			name = if typeof(raw.name) == "string" and raw.name ~= "" then raw.name else "Control",
			role = if typeof(raw.role) == "string" then raw.role else "custom",
			group = if typeof(raw.group) == "string" and raw.group ~= "" then raw.group else "Custom",
			shape = shapeStr :: ControlShape,
			colorHex = if typeof(raw.colorHex) == "string" and string.sub(raw.colorHex, 1, 1) == "#"
				then raw.colorHex
				else COLOR_CENTER,
			size = math.clamp(tonumber(raw.size) or 1.0, 0.1, 10),
			offset = off,
			orientationDeg = ori,
			jointIds = resolvedJointIds,
			anchorJointId = anchorId,
			anchorToPart0 = raw.anchorToPart0 == true,
			visible = raw.visible ~= false,
			locked = raw.locked == true,
		})
	end

	if #controls == 0 then
		return nil, "Ningún controlador guardado coincide con los joints de este rig."
	end

	local hiddenGroups: { [string]: boolean } = {}
	if typeof(data.hiddenGroups) == "table" then
		for grp, hidden in data.hiddenGroups do
			if typeof(grp) == "string" and hidden == true then
				hiddenGroups[grp] = true
			end
		end
	end

	local notice = if skipped > 0
		then string.format("%d controladores omitidos por no existir en este rig.", skipped)
		else nil

	return {
		rigType = if typeof(data.rigType) == "string" then data.rigType else fallbackRigType,
		controls = controls,
		hiddenGroups = hiddenGroups,
	},
		notice
end

return RigControlConfig
