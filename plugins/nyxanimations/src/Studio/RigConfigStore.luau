--!strict
-- Persistencia de configuraciones de controladores de Rig vía plugin:SetSetting / GetSetting.
-- Separado de Workspace y de los clips exportados en AnimSaves.

local RigScanner = require(script.Parent.Parent.Domain.RigScanner)
local RigControlConfig = require(script.Parent.Parent.Domain.RigControlConfig)

local SETTING_PREFIX = "NyxAnimations_RigControls_v1_"

local RigConfigStore = {}

local function toDescriptors(rigInfo: RigScanner.RigInfo): { RigControlConfig.JointDescriptor }
	local list: { RigControlConfig.JointDescriptor } = {}
	for _, j in rigInfo.joints do
		table.insert(list, {
			id = j.id,
			name = j.name,
			part0Name = j.part0.Name,
			part1Name = j.part1.Name,
			parentId = j.parentId,
			hasChildren = j.hasChildren,
		})
	end
	return list
end

local function makeKey(rigInfo: RigScanner.RigInfo): string
	return SETTING_PREFIX .. rigInfo.rigType .. "_" .. rigInfo.name
end

local function makeRigTypeKey(rigInfo: RigScanner.RigInfo): string
	return SETTING_PREFIX .. "Type_" .. rigInfo.rigType
end

function RigConfigStore.createDefaultForRig(rigInfo: RigScanner.RigInfo): RigControlConfig.RigControlSet
	return RigControlConfig.generateDefault(rigInfo.rigType, toDescriptors(rigInfo))
end

function RigConfigStore.save(
	pluginObj: Plugin?,
	rigInfo: RigScanner.RigInfo,
	controlSet: RigControlConfig.RigControlSet
): (boolean, string?)
	if pluginObj == nil then
		return false, "Referencia de plugin no disponible para guardar configuración."
	end

	local payload = RigControlConfig.serialize(controlSet, toDescriptors(rigInfo))
	local ok, err = pcall(function()
		pluginObj:SetSetting(makeKey(rigInfo), payload)
		-- Guardar también por tipo de rig (R15/R6/Custom) para reutilizar en otros modelos compatibles.
		pluginObj:SetSetting(makeRigTypeKey(rigInfo), payload)
	end)
	if not ok then
		return false, "No se pudo guardar la configuración del rig: " .. tostring(err)
	end
	return true, nil
end

function RigConfigStore.load(
	pluginObj: Plugin?,
	rigInfo: RigScanner.RigInfo
): (RigControlConfig.RigControlSet?, string?)
	if pluginObj == nil then
		return nil, "Referencia de plugin no disponible para cargar configuración."
	end

	local descriptors = toDescriptors(rigInfo)
	local ok, raw = pcall(function()
		local exact = pluginObj:GetSetting(makeKey(rigInfo))
		if exact ~= nil then
			return exact
		end
		return pluginObj:GetSetting(makeRigTypeKey(rigInfo))
	end)

	if not ok or raw == nil then
		return nil, "No hay ninguna configuración de controladores guardada para este rig."
	end

	return RigControlConfig.deserialize(raw, descriptors, rigInfo.rigType)
end

return RigConfigStore
