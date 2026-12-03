-- Pruebas de Domain/ClipCodec (codificación/decodificación de KeyframeSequence).
-- Ejecutar desde plugins/nyxanimations: lune run tests/ClipCodec.spec.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local base = if fs.isFile("src/Domain/ClipCodec.luau") then "" else ".worktrees/nyxanimations/plugins/nyxanimations/"
local ClipCodec = luau.load(fs.readFile(base .. "src/Domain/ClipCodec.luau"), {
	debugName = "ClipCodec",
	environment = {
		CFrame = roblox.CFrame,
		Enum = roblox.Enum,
		script = { Parent = { TimelineState = {} } },
		require = function(mod)
			return mod
		end,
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

local function cframesClose(a: any, b: any): boolean
	local posErr = (a.Position - b.Position).Magnitude
	local rx1, ry1, rz1 = a:ToEulerAnglesXYZ()
	local rx2, ry2, rz2 = b:ToEulerAnglesXYZ()
	local rotErr = math.abs(rx1 - rx2) + math.abs(ry1 - ry2) + math.abs(rz1 - rz2)
	return posErr < 1e-4 and rotErr < 1e-4
end

-- Jerarquía tipo R15: HumanoidRootPart -> LowerTorso -> UpperTorso -> RightUpperArm -> RightLowerArm
local r15Joints = {
	{ id = "j_root", part0Name = "HumanoidRootPart", part1Name = "LowerTorso", parentId = nil },
	{ id = "j_waist", part0Name = "LowerTorso", part1Name = "UpperTorso", parentId = "j_root" },
	{ id = "j_shoulder", part0Name = "UpperTorso", part1Name = "RightUpperArm", parentId = "j_waist" },
	{ id = "j_elbow", part0Name = "RightUpperArm", part1Name = "RightLowerArm", parentId = "j_shoulder" },
}

-- 1. Clip vacío devuelve error claro
local emptyEnc, emptyErr = ClipCodec.encode(r15Joints, {
	clipName = "Vacio",
	duration = 1.0,
	fps = 60,
	loop = true,
	priority = roblox.Enum.AnimationPriority.Action,
	keyframes = {},
})
assertTrue("clip vacío devuelve nil", emptyEnc == nil)
assertTrue("clip vacío devuelve mensaje de error", type(emptyErr) == "string" and #emptyErr > 0)

-- 2. Keyframes dispersos en diferentes tiempos deben crear nodos puente Weight = 0
local torsoCf = roblox.CFrame.new(0, 0.25, 0) * roblox.CFrame.Angles(0, math.rad(15), 0)
local elbowCf = roblox.CFrame.Angles(math.rad(-45), 0, 0)

local snapshot = {
	clipName = "Saludo",
	duration = 1.5,
	fps = 30,
	loop = false,
	priority = roblox.Enum.AnimationPriority.Action2,
	keyframes = {
		j_root = {
			{
				id = "kf_1",
				jointId = "j_root",
				time = 0.0,
				easingStyle = roblox.Enum.PoseEasingStyle.Linear,
				easingDirection = roblox.Enum.PoseEasingDirection.InOut,
				transform = torsoCf,
			},
		},
		j_elbow = {
			{
				id = "kf_2",
				jointId = "j_elbow",
				time = 0.5,
				easingStyle = roblox.Enum.PoseEasingStyle.Constant,
				easingDirection = roblox.Enum.PoseEasingDirection.Out,
				transform = elbowCf,
			},
		},
	},
}

local encoded, encErr = ClipCodec.encode(r15Joints, snapshot)
assertTrue("encode exitoso", encoded ~= nil and encErr == nil)
assertTrue("2 timestamps únicos", #encoded.keyframes == 2)

-- Verificar árbol en t = 0.5: HumanoidRootPart(0) -> LowerTorso(0) -> UpperTorso(0) -> RightUpperArm(0) -> RightLowerArm(1)
local kfAtHalf = encoded.keyframes[2]
assertTrue("segundo keyframe en t = 0.5", math.abs(kfAtHalf.time - 0.5) < 1e-4)
assertTrue(
	"un root pose HumanoidRootPart",
	#kfAtHalf.rootPoses == 1 and kfAtHalf.rootPoses[1].name == "HumanoidRootPart"
)
assertTrue("root HumanoidRootPart tiene Weight = 0", kfAtHalf.rootPoses[1].weight == 0)

local nLower = kfAtHalf.rootPoses[1].children[1]
local nUpper = nLower.children[1]
local nShoulder = nUpper.children[1]
local nElbow = nShoulder.children[1]

assertTrue("puente LowerTorso tiene Weight = 0", nLower.name == "LowerTorso" and nLower.weight == 0)
assertTrue("puente UpperTorso tiene Weight = 0", nUpper.name == "UpperTorso" and nUpper.weight == 0)
assertTrue("puente RightUpperArm tiene Weight = 0", nShoulder.name == "RightUpperArm" and nShoulder.weight == 0)
assertTrue("hoja RightLowerArm tiene Weight = 1", nElbow.name == "RightLowerArm" and nElbow.weight == 1)
assertTrue("hoja conserva Constant easing", nElbow.easingStyle == roblox.Enum.PoseEasingStyle.Constant)
assertTrue("hoja conserva CFrame exacto", cframesClose(nElbow.cframe, elbowCf))

-- 3. Round-trip encode -> decode preserva metadatos y poses exactas sin advertencias
local decoded, warnings = ClipCodec.decode(r15Joints, encoded)
assertTrue("decode sin advertencias en rig idéntico", #warnings == 0)
assertTrue("clipName preservado", decoded.clipName == "Saludo")
assertTrue("duration preservada", math.abs(decoded.duration - 1.5) < 1e-4)
assertTrue("fps preservado", decoded.fps == 30)
assertTrue("loop preservado", decoded.loop == false)
assertTrue("priority preservada", decoded.priority == roblox.Enum.AnimationPriority.Action2)
assertTrue(
	"solo 2 joints con keyframes (nodos puente Weight=0 ignorados)",
	decoded.keyframes["j_waist"] == nil and decoded.keyframes["j_shoulder"] == nil
)
assertTrue("j_root CFrame preservado", cframesClose(decoded.keyframes["j_root"][1].transform, torsoCf))
assertTrue("j_elbow CFrame preservado", cframesClose(decoded.keyframes["j_elbow"][1].transform, elbowCf))
assertTrue(
	"j_elbow easing preservado",
	decoded.keyframes["j_elbow"][1].easingStyle == roblox.Enum.PoseEasingStyle.Constant
)

-- 4. Decodificar en rig parcial (sin brazo derecho) devuelve advertencia clara sin fallar
local partialJoints = {
	{ id = "j_root", part0Name = "HumanoidRootPart", part1Name = "LowerTorso", parentId = nil },
}
local partialDecoded, partialWarnings = ClipCodec.decode(partialJoints, encoded)
assertTrue("rig parcial conserva j_root", partialDecoded.keyframes["j_root"] ~= nil)
assertTrue(
	"rig parcial reporta advertencia por RightLowerArm",
	#partialWarnings == 1 and string.find(partialWarnings[1], "RightLowerArm", 1, true) ~= nil
)

print(if failures == 0 then "\nTodas las pruebas de ClipCodec pasan" else ("\n%d fallas"):format(failures))
process.exit(if failures == 0 then 0 else 1)
