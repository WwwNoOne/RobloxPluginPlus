-- Pruebas de Domain/HistoryStack fuera de Studio.
-- Ejecutar desde plugins/nyxanimations: lune run tests/HistoryStack.spec.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local base = if fs.isFile("src/Domain/HistoryStack.luau") then "" else ".worktrees/nyxanimations/plugins/nyxanimations/"
local source = fs.readFile(base .. "src/Domain/HistoryStack.luau")
local HistoryStack = luau.load(source, { debugName = "HistoryStack" })()

local failures = 0
local function assertEq(name: string, actual: any, expected: any)
	if actual ~= expected then
		failures += 1
		print(("FALLA %s: esperado %s, obtenido %s"):format(name, tostring(expected), tostring(actual)))
	else
		print("ok   " .. name)
	end
end

local stack = HistoryStack.new(3)
assertEq("inicio sin undo", stack:canUndo(), false)
assertEq("inicio sin redo", stack:canRedo(), false)
assertEq("undo vacío devuelve nil", stack:undo("A"), nil)
assertEq("redo vacío devuelve nil", stack:redo("A"), nil)

stack:push("S0")
stack:push("S1")
assertEq("undo count = 2", stack:getUndoCount(), 2)
assertEq("canUndo = true", stack:canUndo(), true)

local prev = stack:undo("S2")
assertEq("primer undo devuelve S1", prev, "S1")
assertEq("canRedo = true tras undo", stack:canRedo(), true)

local prev2 = stack:undo("S1")
assertEq("segundo undo devuelve S0", prev2, "S0")
assertEq("sin más undo", stack:canUndo(), false)

local redone = stack:redo("S0")
assertEq("redo devuelve S1", redone, "S1")

-- Un nuevo push debe limpiar la rama de redo.
stack:push("S1_mod")
assertEq("push limpia redo", stack:canRedo(), false)

-- Límite de 3 entradas: al empujar 4, descarta la más antigua.
stack:clear()
stack:push("A")
stack:push("B")
stack:push("C")
stack:push("D")
assertEq("límite respetado", stack:getUndoCount(), 3)
assertEq("pop 1 = D", stack:undo("E"), "D")
assertEq("pop 2 = C", stack:undo("D"), "C")
assertEq("pop 3 = B", stack:undo("C"), "B")
assertEq("A fue descartada", stack:undo("B"), nil)

print(if failures == 0 then "\nTodas las pruebas de HistoryStack pasan" else ("\n%d fallas"):format(failures))
process.exit(if failures == 0 then 0 else 1)
