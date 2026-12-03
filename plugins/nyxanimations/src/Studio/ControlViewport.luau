--!strict
-- Renderizado y selección de controladores de rig estilo Blender en el viewport 3D.
-- Alojado íntegramente en CoreGui (Archivable = false): nunca modifica Workspace ni se exporta.

local CoreGui = game:GetService("CoreGui")

local RigScanner = require(script.Parent.Parent.Domain.RigScanner)
local RigControlConfig = require(script.Parent.Parent.Domain.RigControlConfig)
local Theme = require(script.Parent.Parent.Theme)

export type ControlViewport = {
	render: (
		self: ControlViewport,
		rigInfo: RigScanner.RigInfo?,
		controlSet: RigControlConfig.RigControlSet?,
		selectedControlId: string?,
		visible: boolean
	) -> (),
	setSelectedControl: (self: ControlViewport, selectedControlId: string?) -> (),
	setVisible: (self: ControlViewport, visible: boolean) -> (),
	destroy: (self: ControlViewport) -> (),
}

type ControlVisual = {
	control: RigControlConfig.RigControl,
	wireframe: WireframeHandleAdornment,
	poleGuide: WireframeHandleAdornment?,
	hitProxy: HandleAdornment,
	connections: { RBXScriptConnection },
}

local LOCKED_COLOR = Color3.fromHex("#6B7280")
local SELECTED_TINT = Color3.fromHex("#E9D5FF")

local ControlViewport = {}

local function safeColorFromHex(hex: string): Color3
	local ok, color = pcall(function()
		return Color3.fromHex(hex)
	end)
	if ok and typeof(color) == "Color3" then
		return color
	end
	return Theme.Accent
end

local function computeControlLocalCFrame(control: RigControlConfig.RigControl): CFrame
	local ori = control.orientationDeg
	return CFrame.new(control.offset) * CFrame.fromEulerAnglesXYZ(math.rad(ori.X), math.rad(ori.Y), math.rad(ori.Z))
end

local function resolveAnchorPart(
	control: RigControlConfig.RigControl,
	jointById: { [string]: RigScanner.JointInfo }
): BasePart?
	local anchorJoint = jointById[control.anchorJointId]
	if anchorJoint == nil and #control.jointIds > 0 then
		anchorJoint = jointById[control.jointIds[1]]
	end
	if anchorJoint == nil then
		return nil
	end
	local part = if control.anchorToPart0 then anchorJoint.part0 else anchorJoint.part1
	if part.Parent == nil then
		return nil
	end
	return part
end

function ControlViewport.new(onControlClicked: (controlId: string) -> ()): ControlViewport
	local folder = Instance.new("Folder")
	folder.Name = "NyxAnimations_RigControls"
	folder.Archivable = false
	folder.Parent = CoreGui

	local visualsById: { [string]: ControlVisual } = {}
	local activeRig: RigScanner.RigInfo? = nil
	local activeSet: RigControlConfig.RigControlSet? = nil
	local selectedId: string? = nil
	local hoveredId: string? = nil
	local isVisible = false

	local function clearVisuals()
		for _, vis in visualsById do
			for _, conn in vis.connections do
				conn:Disconnect()
			end
			table.clear(vis.connections)
			vis.wireframe.Adornee = nil
			vis.wireframe:Destroy()
			if vis.poleGuide ~= nil then
				vis.poleGuide.Adornee = nil
				vis.poleGuide:Destroy()
			end
			vis.hitProxy.Adornee = nil
			vis.hitProxy:Destroy()
		end
		table.clear(visualsById)
	end

	local function drawVisualStyle(vis: ControlVisual)
		local control = vis.control
		local isSelected = selectedId == control.id
		local isHovered = hoveredId == control.id
		local baseColor = safeColorFromHex(control.colorHex)

		local displayColor: Color3
		if control.locked then
			displayColor = LOCKED_COLOR
		elseif isSelected then
			-- Si el color base ya es violeta, iluminarlo para que la selección siempre destaque.
			if string.upper(control.colorHex) == "#A78BFA" then
				displayColor = SELECTED_TINT
			else
				displayColor = Theme.Accent
			end
		elseif isHovered then
			displayColor = baseColor:Lerp(Color3.new(1, 1, 1), 0.35)
		else
			displayColor = baseColor
		end

		-- Nota oficial de WireframeHandleAdornment: Color3/Thickness/Transparency se aplican al generar líneas;
		-- debemos llamar a Clear() antes de redibujar.
		local wf = vis.wireframe
		wf:Clear()
		wf.Color3 = displayColor
		wf.Transparency = if control.locked then 0.52 elseif isSelected then 0 else 0.08
		wf.Thickness = if isSelected then 3 elseif isHovered then 2.4 else 1.7
		wf.ZIndex = if isSelected then 5 elseif isHovered then 4 else 3

		local paths = RigControlConfig.getShapePaths(control.shape, control.size)
		for _, path in paths do
			wf:AddPath(path.points, path.loop)
		end

		if vis.poleGuide ~= nil then
			local guide = vis.poleGuide
			guide:Clear()
			guide.Color3 = displayColor
			guide.Transparency = if control.locked then 0.78 else 0.58
			guide.Thickness = 1
			guide:AddLine(Vector3.zero, control.offset)
		end

		vis.hitProxy.Color3 = displayColor
		vis.hitProxy.Transparency = if control.locked
			then 0.98
			elseif isSelected then 0.85
			elseif isHovered then 0.80
			else 0.96
	end

	local function createHitProxy(
		control: RigControlConfig.RigControl,
		anchorPart: BasePart,
		localCf: CFrame
	): HandleAdornment
		if control.shape == "box" then
			local box = Instance.new("BoxHandleAdornment")
			box.Name = "Hit_" .. control.id
			box.Archivable = false
			box.Adornee = anchorPart
			box.CFrame = localCf
			local s = math.max(control.size, 0.32)
			box.Size = Vector3.new(s, s, s)
			box.AlwaysOnTop = true
			box.ZIndex = 1
			box.Parent = folder
			return box
		elseif control.shape == "arrow" then
			local box = Instance.new("BoxHandleAdornment")
			box.Name = "Hit_" .. control.id
			box.Archivable = false
			box.Adornee = anchorPart
			box.CFrame = localCf
			local s = math.max(control.size, 0.4)
			box.Size = Vector3.new(s * 0.9, math.max(s * 0.28, 0.24), s * 1.1)
			box.AlwaysOnTop = true
			box.ZIndex = 1
			box.Parent = folder
			return box
		else
			local sphere = Instance.new("SphereHandleAdornment")
			sphere.Name = "Hit_" .. control.id
			sphere.Archivable = false
			sphere.Adornee = anchorPart
			sphere.CFrame = localCf
			sphere.Radius = math.max(control.size * 0.48, 0.28)
			sphere.AlwaysOnTop = true
			sphere.ZIndex = 1
			sphere.Parent = folder
			return sphere
		end
	end

	local function rebuildAll()
		clearVisuals()
		if not isVisible or activeRig == nil or activeSet == nil then
			return
		end

		local jointById: { [string]: RigScanner.JointInfo } = {}
		for _, joint in activeRig.joints do
			jointById[joint.id] = joint
		end

		for _, control in activeSet.controls do
			if not RigControlConfig.isControlVisible(activeSet, control) then
				continue
			end

			local anchorPart = resolveAnchorPart(control, jointById)
			if anchorPart == nil then
				continue
			end

			local localCf = computeControlLocalCFrame(control)

			local wf = Instance.new("WireframeHandleAdornment")
			wf.Name = "Wire_" .. control.id
			wf.Archivable = false
			wf.Adornee = anchorPart
			wf.CFrame = localCf
			wf.AlwaysOnTop = true
			wf.Parent = folder

			local poleGuide: WireframeHandleAdornment? = nil
			if control.role == "pole" and control.offset.Magnitude > 0.05 then
				local guide = Instance.new("WireframeHandleAdornment")
				guide.Name = "PoleGuide_" .. control.id
				guide.Archivable = false
				guide.Adornee = anchorPart
				guide.CFrame = CFrame.identity
				guide.AlwaysOnTop = true
				guide.ZIndex = 1
				guide.Parent = folder
				poleGuide = guide
			end

			local hitProxy = createHitProxy(control, anchorPart, localCf)
			local conns: { RBXScriptConnection } = {}
			local controlId = control.id

			local vis: ControlVisual = {
				control = control,
				wireframe = wf,
				poleGuide = poleGuide,
				hitProxy = hitProxy,
				connections = conns,
			}
			visualsById[controlId] = vis

			table.insert(
				conns,
				hitProxy.MouseEnter:Connect(function()
					hoveredId = controlId
					drawVisualStyle(vis)
				end)
			)
			table.insert(
				conns,
				hitProxy.MouseLeave:Connect(function()
					if hoveredId == controlId then
						hoveredId = nil
					end
					drawVisualStyle(vis)
				end)
			)
			table.insert(
				conns,
				hitProxy.MouseButton1Down:Connect(function()
					onControlClicked(controlId)
				end)
			)

			drawVisualStyle(vis)
		end
	end

	local viewport = {} :: ControlViewport

	function viewport.render(
		_self: ControlViewport,
		rigInfo: RigScanner.RigInfo?,
		controlSet: RigControlConfig.RigControlSet?,
		nextSelectedId: string?,
		visible: boolean
	)
		activeRig = rigInfo
		activeSet = controlSet
		selectedId = nextSelectedId
		isVisible = visible
		if not visible then
			hoveredId = nil
		end
		rebuildAll()
	end

	function viewport.setSelectedControl(_self: ControlViewport, nextSelectedId: string?)
		if selectedId == nextSelectedId then
			return
		end
		local prevId = selectedId
		selectedId = nextSelectedId
		if prevId ~= nil and visualsById[prevId] ~= nil then
			drawVisualStyle(visualsById[prevId])
		end
		if nextSelectedId ~= nil and visualsById[nextSelectedId] ~= nil then
			drawVisualStyle(visualsById[nextSelectedId])
		end
	end

	function viewport.setVisible(_self: ControlViewport, visible: boolean)
		if isVisible == visible then
			return
		end
		isVisible = visible
		if not visible then
			hoveredId = nil
		end
		rebuildAll()
	end

	function viewport.destroy(_self: ControlViewport)
		activeRig = nil
		activeSet = nil
		selectedId = nil
		hoveredId = nil
		isVisible = false
		clearVisuals()
		folder:Destroy()
	end

	return viewport
end

return ControlViewport
