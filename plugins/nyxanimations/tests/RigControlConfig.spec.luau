-- Pruebas de Domain/RigControlConfig (presets R15/R6/Custom, formas wireframe, grupos, multi-joint y serialización).
-- Ejecutar desde plugins/nyxanimations: lune run tests/RigControlConfig.spec.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local base = if fs.isFile("src/Domain/RigControlConfig.luau")
	then ""
	else ".worktrees/nyxanimations/plugins/nyxanimations/"
local RigControlConfig = luau.load(fs.readFile(base .. "src/Domain/RigControlConfig.luau"), {
	debugName = "RigControlConfig",
	environment = {
		Vector3 = roblox.Vector3,
		typeof = roblox.typeof,
	},
})()

local failures = 0
local function assertTrue(name: string, cond: boolean)
	if not cond then
		failures += 1
		print("FALLA " .. name)
	else
		print("ok   " .. name)
	end
end

local r15Joints = {
	{
		id = "j1",
		name = "LowerTorso",
		part0Name = "HumanoidRootPart",
		part1Name = "LowerTorso",
		parentId = nil,
		hasChildren = true,
	},
	{
		id = "j2",
		name = "UpperTorso",
		part0Name = "LowerTorso",
		part1Name = "UpperTorso",
		parentId = "j1",
		hasChildren = true,
	},
	{ id = "j3", name = "Head", part0Name = "UpperTorso", part1Name = "Head", parentId = "j2", hasChildren = false },
	{
		id = "j4",
		name = "LeftLowerArm",
		part0Name = "LeftUpperArm",
		part1Name = "LeftLowerArm",
		parentId = "j2",
		hasChildren = true,
	},
	{
		id = "j5",
		name = "LeftHand",
		part0Name = "LeftLowerArm",
		part1Name = "LeftHand",
		parentId = "j4",
		hasChildren = false,
	},
	{
		id = "j6",
		name = "RightLowerArm",
		part0Name = "RightUpperArm",
		part1Name = "RightLowerArm",
		parentId = "j2",
		hasChildren = true,
	},
	{
		id = "j7",
		name = "RightHand",
		part0Name = "RightLowerArm",
		part1Name = "RightHand",
		parentId = "j6",
		hasChildren = false,
	},
	{
		id = "j8",
		name = "LeftLowerLeg",
		part0Name = "LeftUpperLeg",
		part1Name = "LeftLowerLeg",
		parentId = "j1",
		hasChildren = true,
	},
	{
		id = "j9",
		name = "LeftFoot",
		part0Name = "LeftLowerLeg",
		part1Name = "LeftFoot",
		parentId = "j8",
		hasChildren = false,
	},
	{
		id = "j10",
		name = "RightLowerLeg",
		part0Name = "RightUpperLeg",
		part1Name = "RightLowerLeg",
		parentId = "j1",
		hasChildren = true,
	},
	{
		id = "j11",
		name = "RightFoot",
		part0Name = "RightLowerLeg",
		part1Name = "RightFoot",
		parentId = "j10",
		hasChildren = false,
	},
}

-- 1. Preset R15 completo (Root, Pelvis, Spine, Head, Hands, Feet y 4 Pole Targets = 12 controles)
local r15Set = RigControlConfig.generateDefault("R15", r15Joints)
assertTrue("R15 genera 12 controladores", #r15Set.controls == 12)
assertTrue(
	"R15 incluye Root anclado a Part0",
	RigControlConfig.findControlById(r15Set, "ctrl_root").anchorToPart0 == true
)
assertTrue(
	"R15 incluye Pole_Elbow_L rombo",
	RigControlConfig.findControlById(r15Set, "ctrl_pole_elbow_l").shape == "diamond"
)
assertTrue(
	"R15 incluye Pole_Knee_R rombo",
	RigControlConfig.findControlById(r15Set, "ctrl_pole_knee_r").shape == "diamond"
)

-- 2. Grupos y visibilidad
local groups = RigControlConfig.getGroups(r15Set)
assertTrue("R15 genera 4 grupos ordenados", #groups == 4 and groups[1] == "Core" and groups[4] == "Poles")
local poleCtrl = RigControlConfig.findControlById(r15Set, "ctrl_pole_elbow_l")
assertTrue("pole visible inicialmente", RigControlConfig.isControlVisible(r15Set, poleCtrl) == true)
r15Set.hiddenGroups["Poles"] = true
assertTrue("ocultar grupo Poles oculta el pole target", RigControlConfig.isControlVisible(r15Set, poleCtrl) == false)

-- 3. Controlador personalizado multi-joint y eliminación
local custom = RigControlConfig.createCustomControl(r15Set, r15Joints[1], "ColumnaCompleta")
assertTrue("control personalizado añadido", custom.name == "ColumnaCompleta" and #r15Set.controls == 13)
assertTrue(
	"vincular segundo joint",
	RigControlConfig.toggleJointBinding(custom, "j2") == true and #custom.jointIds == 2
)
assertTrue("quitar segundo joint", RigControlConfig.toggleJointBinding(custom, "j2") == true and #custom.jointIds == 1)
assertTrue(
	"no permite quitar el último joint",
	RigControlConfig.toggleJointBinding(custom, "j1") == false and #custom.jointIds == 1
)

-- 4. Geometría wireframe para las 6 formas
for _, shapeEntry in RigControlConfig.SHAPES do
	local paths = RigControlConfig.getShapePaths(shapeEntry.id, 1.5)
	assertTrue("geometría válida para " .. shapeEntry.id, #paths >= 1 and #paths[1].points >= 2)
end

-- 5. Serialización y deserialización preservando customización (forma, color, offset, orientación, bloqueo y multi-joint)
custom.shape = "sphere"
custom.colorHex = "#34D399"
custom.size = 2.25
custom.offset = roblox.Vector3.new(0.5, 1.0, -0.25)
custom.orientationDeg = roblox.Vector3.new(15, 45, 90)
custom.locked = true
RigControlConfig.toggleJointBinding(custom, "j2")

local serialized = RigControlConfig.serialize(r15Set, r15Joints)
local restored, notice = RigControlConfig.deserialize(serialized, r15Joints, "R15")
assertTrue("deserialize exitoso sin advertencias", restored ~= nil and notice == nil)
assertTrue("deserialize conserva 13 controles", #restored.controls == 13)
assertTrue("deserialize conserva grupo Poles oculto", restored.hiddenGroups["Poles"] == true)

local restoredCustom = RigControlConfig.findControlById(restored, custom.id)
assertTrue("custom restaurado", restoredCustom ~= nil)
assertTrue("custom conserva forma sphere", restoredCustom.shape == "sphere")
assertTrue("custom conserva color", restoredCustom.colorHex == "#34D399")
assertTrue("custom conserva bloqueo", restoredCustom.locked == true)
assertTrue("custom conserva 2 joints", #restoredCustom.jointIds == 2)
assertTrue("custom conserva offset", (restoredCustom.offset - custom.offset).Magnitude < 1e-4)
assertTrue("custom conserva orientación", (restoredCustom.orientationDeg - custom.orientationDeg).Magnitude < 1e-4)

-- 6. Preset R6 y Custom genérico
local r6Joints = {
	{
		id = "r6_t",
		name = "Torso",
		part0Name = "HumanoidRootPart",
		part1Name = "Torso",
		parentId = nil,
		hasChildren = true,
	},
	{ id = "r6_h", name = "Head", part0Name = "Torso", part1Name = "Head", parentId = "r6_t", hasChildren = false },
	{
		id = "r6_la",
		name = "Left Arm",
		part0Name = "Torso",
		part1Name = "Left Arm",
		parentId = "r6_t",
		hasChildren = false,
	},
}
local r6Set = RigControlConfig.generateDefault("R6", r6Joints)
assertTrue("R6 genera controles (Root, Torso, Head, Arm_L)", #r6Set.controls == 4)

local customJoints = {
	{ id = "c1", name = "Body", part0Name = "Root", part1Name = "Body", parentId = nil, hasChildren = true },
	{ id = "c2", name = "Tail", part0Name = "Body", part1Name = "Tail", parentId = "c1", hasChildren = false },
}
local customSet = RigControlConfig.generateDefault("Custom", customJoints)
assertTrue("Custom genera controles genéricos para cada joint", #customSet.controls == 2)

print(if failures == 0 then "\nTodas las pruebas de RigControlConfig pasan" else ("\n%d fallas"):format(failures))
process.exit(if failures == 0 then 0 else 1)
