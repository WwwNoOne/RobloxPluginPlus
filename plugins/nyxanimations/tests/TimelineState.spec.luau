-- Pruebas de Domain/TimelineState (keyframes, historial Undo/Redo, lotes y snapshots).
-- Ejecutar desde plugins/nyxanimations: lune run tests/TimelineState.spec.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local base = if fs.isFile("src/Domain/TimelineState.luau")
	then ""
	else ".worktrees/nyxanimations/plugins/nyxanimations/"
local HistoryStack = luau.load(fs.readFile(base .. "src/Domain/HistoryStack.luau"), { debugName = "HistoryStack" })()
local RigScanner = luau.load(fs.readFile(base .. "src/Domain/RigScanner.luau"), {
	debugName = "RigScanner",
	environment = { Enum = roblox.Enum },
})()

local fakeParent = {
	HistoryStack = HistoryStack,
	RigScanner = RigScanner,
}

local TimelineState = luau.load(fs.readFile(base .. "src/Domain/TimelineState.luau"), {
	debugName = "TimelineState",
	environment = {
		CFrame = roblox.CFrame,
		Enum = roblox.Enum,
		script = { Parent = fakeParent },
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

local function assertNear(name: string, actual: number, expected: number)
	if math.abs(actual - expected) > 1e-4 then
		failures += 1
		print(("FALLA %s: esperado %.5f, obtenido %.5f"):format(name, expected, actual))
	else
		print("ok   " .. name)
	end
end

local fakeRig = {
	model = {},
	name = "TestDummy",
	rigType = "R15",
	joints = {
		{
			id = "joint_torso",
			name = "LowerTorso",
			motor = {},
			part0 = {},
			part1 = {},
			parentId = nil,
			depth = 0,
			hasChildren = true,
		},
		{
			id = "joint_arm",
			name = "RightUpperArm",
			motor = {},
			part0 = {},
			part1 = {},
			parentId = "joint_torso",
			depth = 1,
			hasChildren = false,
		},
	},
}

local state = TimelineState.new()
state:setRig(fakeRig, nil)
assertTrue("inicio sin undo tras setRig", not state:canUndo())

-- 1. Añadir keyframe y deshacer/rehacer
local cf1 = roblox.CFrame.new(1, 2, 3)
local kf1 = state:addOrUpdateKeyframeAtPlayhead("joint_torso", cf1)
assertTrue("keyframe creado", kf1 ~= nil)
assertTrue("total keyframes = 1", state:getTotalKeyframeCount() == 1)
assertTrue("canUndo = true tras crear kf", state:canUndo())

assertTrue("undo quita keyframe", state:undo() == true)
assertTrue("total keyframes = 0 tras undo", state:getTotalKeyframeCount() == 0)
assertTrue("selectedKeyframeId limpiado tras undo", state.selectedKeyframeId == nil)

assertTrue("redo restaura keyframe", state:redo() == true)
assertTrue("total keyframes = 1 tras redo", state:getTotalKeyframeCount() == 1)

-- 2. Lote de arrastre (beginHistoryBatch / commitHistoryBatch): múltiples movimientos = 1 solo Undo
state:beginHistoryBatch()
state:moveKeyframe(kf1.id, 0.25, false)
state:moveKeyframe(kf1.id, 0.50, false)
state:moveKeyframe(kf1.id, 0.75, false)
state:commitHistoryBatch()

assertNear("tiempo final tras arrastre", state.keyframes["joint_torso"][1].time, 0.75)
assertTrue("un solo undo revierte todo el arrastre", state:undo() == true)
assertNear("tiempo restaurado a 0", state.keyframes["joint_torso"][1].time, 0)

-- 3. cancelHistoryBatch restaura el estado previo sin empujar al historial
state:beginHistoryBatch()
state:moveKeyframe(kf1.id, 0.50, false)
state:cancelHistoryBatch()
assertNear("cancelHistoryBatch revierte a 0", state.keyframes["joint_torso"][1].time, 0)

-- 4. Nombre de clip, prioridad y loadClipSnapshot
state:setClipName("  Walk_Cycle  ")
assertTrue("setClipName recorta espacios", state.clipName == "Walk_Cycle")
state:setPriority(roblox.Enum.AnimationPriority.Movement)
assertTrue("prioridad actualizada", state.priority == roblox.Enum.AnimationPriority.Movement)

local savedSnap = state:captureSnapshot()
state:setClipName("OtroClip")
state:loadClipSnapshot(savedSnap, true)
assertTrue("loadClipSnapshot restaura nombre", state.clipName == "Walk_Cycle")
assertTrue("loadClipSnapshot es deshacible", state:undo() == true)
assertTrue("undo de loadClipSnapshot vuelve a OtroClip", state.clipName == "OtroClip")

-- 5. setRig limpia historial
state:setRig(nil, nil)
assertTrue("setRig limpia historial", not state:canUndo() and not state:canRedo())

print(if failures == 0 then "\nTodas las pruebas de TimelineState pasan" else ("\n%d fallas"):format(failures))
process.exit(if failures == 0 then 0 else 1)
