--!strict
-- Punto de entrada de NyxAnimations: botón en toolbar, ventana acoplable inferior y PluginActions.
-- Ciclo de vida: sincroniza botón y ventana, pausa reproducción al ocultar y limpia en Unloading.

local MainPanel = require(script.Ui.MainPanel)

local WIDGET_ID = "NyxAnimations_MainWidget"

local toolbar = plugin:CreateToolbar("NyxAnimations")
local toggleButton = toolbar:CreateButton(
	"NyxAnimations_Toggle",
	"Abrir o cerrar NyxAnimations",
	"", -- Sin icono todavía: Studio muestra el texto.
	"NyxAnimations"
)
toggleButton.ClickableWhenViewportHidden = true

local widgetInfo = DockWidgetPluginGuiInfo.new(
	Enum.InitialDockState.Bottom,
	false, -- cerrado al instalar
	false, -- respetar el estado guardado por Studio
	960,
	300,
	360,
	200
)
local widget = plugin:CreateDockWidgetPluginGuiAsync(WIDGET_ID, widgetInfo)
widget.Name = "NyxAnimations"
widget.Title = "NyxAnimations"

local panel = MainPanel.new(widget, plugin)
local connections: { RBXScriptConnection } = {}

local function syncWidgetState()
	local enabled = widget.Enabled
	toggleButton:SetActive(enabled)
	panel:setVisible(enabled)
end

table.insert(
	connections,
	toggleButton.Click:Connect(function()
		widget.Enabled = not widget.Enabled
	end)
)

-- Cubre también el cierre con la X de la ventana.
table.insert(connections, widget:GetPropertyChangedSignal("Enabled"):Connect(syncWidgetState))

-- Acciones configurables en File > Customize Shortcuts (Studio no permite fijar tecla por defecto vía API).
local function bindAction(id: string, title: string, description: string, callback: () -> ())
	local ok, action = pcall(function()
		return plugin:CreatePluginAction(id, title, description, "", true)
	end)
	if not ok or action == nil then
		return
	end
	table.insert(
		connections,
		action.Triggered:Connect(function()
			if widget.Enabled then
				callback()
			end
		end)
	)
end

bindAction("NyxAnimations_Undo", "NyxAnimations: Deshacer", "Deshacer el último cambio en el timeline", function()
	panel:undo()
end)
bindAction("NyxAnimations_Redo", "NyxAnimations: Rehacer", "Rehacer el último cambio deshecho", function()
	panel:redo()
end)
bindAction(
	"NyxAnimations_PlayPause",
	"NyxAnimations: Reproducir / Pausar",
	"Alternar reproducción del clip activo",
	function()
		panel:togglePlayPause()
	end
)
bindAction(
	"NyxAnimations_AddKeyframe",
	"NyxAnimations: Insertar Keyframe",
	"Capturar un keyframe del joint seleccionado en el playhead",
	function()
		panel:captureSelectedKeyframe()
	end
)
bindAction(
	"NyxAnimations_SaveClip",
	"NyxAnimations: Guardar Clip",
	"Guardar el clip activo como KeyframeSequence en AnimSaves",
	function()
		panel:saveClip()
	end
)

syncWidgetState()

plugin.Unloading:Connect(function()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	panel:destroy()
end)
