--!strict
-- Pila de historial inmutable (Undo / Redo) en memoria para sesiones de NyxAnimations.
-- Dominio puro: sin dependencias de Studio, testeable con Lune.

export type HistoryStack<T> = {
	push: (self: HistoryStack<T>, snapshot: T) -> (),
	undo: (self: HistoryStack<T>, current: T) -> T?,
	redo: (self: HistoryStack<T>, current: T) -> T?,
	canUndo: (self: HistoryStack<T>) -> boolean,
	canRedo: (self: HistoryStack<T>) -> boolean,
	getUndoCount: (self: HistoryStack<T>) -> number,
	getRedoCount: (self: HistoryStack<T>) -> number,
	clear: (self: HistoryStack<T>) -> (),
}

local DEFAULT_MAX_ENTRIES = 100

local HistoryStack = {}

function HistoryStack.new<T>(maxEntries: number?): HistoryStack<T>
	local limit = math.max(1, math.floor(maxEntries or DEFAULT_MAX_ENTRIES))
	local undoStack: { T } = {}
	local redoStack: { T } = {}

	local stack = {} :: HistoryStack<T>

	function stack.push(_self: HistoryStack<T>, snapshot: T)
		table.insert(undoStack, snapshot)
		while #undoStack > limit do
			table.remove(undoStack, 1)
		end
		table.clear(redoStack)
	end

	function stack.undo(_self: HistoryStack<T>, current: T): T?
		local count = #undoStack
		if count == 0 then
			return nil
		end
		local previous = undoStack[count]
		undoStack[count] = nil
		table.insert(redoStack, current)
		return previous
	end

	function stack.redo(_self: HistoryStack<T>, current: T): T?
		local count = #redoStack
		if count == 0 then
			return nil
		end
		local nextSnapshot = redoStack[count]
		redoStack[count] = nil
		table.insert(undoStack, current)
		while #undoStack > limit do
			table.remove(undoStack, 1)
		end
		return nextSnapshot
	end

	function stack.canUndo(_self: HistoryStack<T>): boolean
		return #undoStack > 0
	end

	function stack.canRedo(_self: HistoryStack<T>): boolean
		return #redoStack > 0
	end

	function stack.getUndoCount(_self: HistoryStack<T>): number
		return #undoStack
	end

	function stack.getRedoCount(_self: HistoryStack<T>): number
		return #redoStack
	end

	function stack.clear(_self: HistoryStack<T>)
		table.clear(undoStack)
		table.clear(redoStack)
	end

	return stack
end

return HistoryStack
