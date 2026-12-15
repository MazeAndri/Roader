--!strict
-- GizmoController.luau
-- Mengelola indikator endpoint 3D di viewport, Move Handles, Rotate ArcHandles, dan Extend Cones.
-- Seluruh objek visual gizmo dibuat di CoreGui dengan Archivable = false agar tidak pernah mengotori Place.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CoreGui = game:GetService("CoreGui")

local RoadMath = require(script.Parent.RoadMath)
local RoadNetwork = require(script.Parent.RoadNetwork)

export type GizmoCallbacks = {
	OnSelectEndpoint: (ep: RoadNetwork.EndpointRef?) -> (),
	OnEndpointChanged: (ep: RoadNetwork.EndpointRef) -> (),
	OnExtendRequested: (ep: RoadNetwork.EndpointRef, turnDeg: number) -> (),
}

export type GizmoController = {
	Refresh: (self: GizmoController, selected: RoadNetwork.EndpointRef?) -> (),
	HandleMouseClick: (self: GizmoController, ray: Ray) -> boolean,
	IsInteracting: (self: GizmoController) -> boolean,
	Destroy: (self: GizmoController) -> (),
}

local GizmoController = {}
GizmoController.__index = GizmoController

type ConeHitItem = {
	Position: Vector3,
	Radius: number,
	TurnDeg: number,
}

-- Cek jarak terdekat sinar mouse (Ray) ke titik bola 3D.
local function rayDistanceToPoint(ray: Ray, pt: Vector3): (number, number)
	local toPt = pt - ray.Origin
	local along = toPt:Dot(ray.Direction.Unit)
	if along < 0 then
		return math.huge, -1
	end
	local closest = ray.Origin + ray.Direction.Unit * along
	return (pt - closest).Magnitude, along
end

function GizmoController.new(callbacks: GizmoCallbacks): GizmoController
	local self = setmetatable({}, GizmoController) :: any
	self._callbacks = callbacks
	self._selected = nil :: RoadNetwork.EndpointRef?
	self._endpoints = {} :: { RoadNetwork.EndpointRef }
	self._cones = {} :: { ConeHitItem }
	self._dragRecording = nil :: string?
	self._dragStartPos = Vector3.zero
	self._dragStartAngles = { yaw = 0, grade = 0, bank = 0 }
	self._isDraggingHandle = false
	self._lastAdornmentClickTime = 0

	-- Bersihkan sisa gizmo lama jika reload plugin
	local old = CoreGui:FindFirstChild("Roader_Gizmos")
	if old then
		old:Destroy()
	end

	local root = Instance.new("Folder")
	root.Name = "Roader_Gizmos"
	root.Archivable = false
	root.Parent = CoreGui
	self._root = root

	local markersFolder = Instance.new("Folder")
	markersFolder.Name = "Markers"
	markersFolder.Parent = root
	self._markersFolder = markersFolder

	local conesFolder = Instance.new("Folder")
	conesFolder.Name = "ExtendCones"
	conesFolder.Parent = root
	self._conesFolder = conesFolder

	-- Part proxy tak terlihat (diparent di dalam CoreGui) sebagai Adornee untuk Handles & ArcHandles
	local proxy = Instance.new("Part")
	proxy.Name = "RoaderGizmoProxy"
	proxy.Anchored = true
	proxy.CanCollide = false
	proxy.CanQuery = false
	proxy.CanTouch = false
	proxy.Transparency = 1
	proxy.Size = Vector3.new(2.5, 2.5, 2.5)
	proxy.Archivable = false
	proxy.Parent = root
	self._proxy = proxy

	-- Move Handles (3 sumbu X/Y/Z)
	local moveHandles = Instance.new("Handles")
	moveHandles.Name = "MoveHandles"
	moveHandles.Style = Enum.HandlesStyle.Movement
	moveHandles.Color3 = Color3.fromRGB(76, 158, 255)
	moveHandles.Visible = false
	moveHandles.Adornee = proxy
	moveHandles.Parent = root
	self._moveHandles = moveHandles

	-- Rotate ArcHandles (Direction / Grade / Bank)
	local rotHandles = Instance.new("ArcHandles")
	rotHandles.Name = "RotateHandles"
	rotHandles.Visible = false
	rotHandles.Adornee = proxy
	rotHandles.Parent = root
	self._rotHandles = rotHandles

	-- Event drag Move Handles
	moveHandles.MouseButton1Down:Connect(function(_face)
		self._isDraggingHandle = true
		local sel = self._selected :: RoadNetwork.EndpointRef?
		if not sel then
			return
		end
		self._dragStartPos = sel.WorldPos
		self._dragRecording = ChangeHistoryService:TryBeginRecording("Roader_MoveNode", "Roader: Move Endpoint")
	end)

	moveHandles.MouseDrag:Connect(function(face: Enum.NormalId, distance: number)
		local sel = self._selected :: RoadNetwork.EndpointRef?
		if not sel then
			return
		end
		local dir = proxy.CFrame:VectorToWorldSpace(Vector3.FromNormalId(face))
		local targetPos = self._dragStartPos + dir * distance
		local appliedPos = RoadNetwork.MoveEndpoint(sel, targetPos, true)
		sel.WorldPos = appliedPos
		self:_updateProxyTransform(sel)
		self:_rebuildMarkersOnly()
		self._callbacks.OnEndpointChanged(sel)
	end)

	moveHandles.MouseButton1Up:Connect(function(_face)
		task.defer(function()
			self._isDraggingHandle = false
		end)
		if self._dragRecording then
			ChangeHistoryService:FinishRecording(self._dragRecording, Enum.FinishRecordingOperation.Commit)
			self._dragRecording = nil
		end
		local sel = self._selected :: RoadNetwork.EndpointRef?
		if sel then
			self:Refresh(sel)
		end
	end)

	-- Event drag Rotate ArcHandles
	rotHandles.MouseButton1Down:Connect(function(_axis)
		self._isDraggingHandle = true
		local sel = self._selected :: RoadNetwork.EndpointRef?
		if not sel then
			return
		end
		self._dragStartAngles = { yaw = sel.Yaw, grade = sel.Grade, bank = sel.Bank }
		self._dragRecording = ChangeHistoryService:TryBeginRecording("Roader_RotateNode", "Roader: Rotate Endpoint")
	end)

	rotHandles.MouseDrag:Connect(function(axis: Enum.Axis, relativeAngle: number, _deltaRadius: number)
		local sel = self._selected :: RoadNetwork.EndpointRef?
		if not sel then
			return
		end
		local deltaDeg = math.deg(relativeAngle)
		local yaw = self._dragStartAngles.yaw
		local grade = self._dragStartAngles.grade
		local bank = self._dragStartAngles.bank

		if axis == Enum.Axis.Y then
			yaw = RoadMath.NormalizeDeg(yaw + deltaDeg)
		elseif axis == Enum.Axis.X then
			grade = math.clamp(grade + deltaDeg, -45, 45)
		elseif axis == Enum.Axis.Z then
			bank = math.clamp(bank + deltaDeg, -40, 40)
		end

		RoadNetwork.SetEndpointAngles(sel, yaw, grade, bank)
		sel.Yaw = RoadMath.Round(yaw, 1)
		sel.Grade = RoadMath.Round(grade, 1)
		sel.Bank = RoadMath.Round(bank, 1)
		self:_updateProxyTransform(sel)
		self._callbacks.OnEndpointChanged(sel)
	end)

	rotHandles.MouseButton1Up:Connect(function(_axis)
		task.defer(function()
			self._isDraggingHandle = false
		end)
		if self._dragRecording then
			ChangeHistoryService:FinishRecording(self._dragRecording, Enum.FinishRecordingOperation.Commit)
			self._dragRecording = nil
		end
		local sel = self._selected :: RoadNetwork.EndpointRef?
		if sel then
			self:Refresh(sel)
		end
	end)

	return self
end

function GizmoController:_updateProxyTransform(ep: RoadNetwork.EndpointRef)
	local cf = RoadMath.MakeNodeCFrame(ep.WorldPos, ep.Yaw, ep.Grade, ep.Bank)
	self._proxy.CFrame = cf
end

function GizmoController:_rebuildMarkersOnly()
	self._markersFolder:ClearAllChildren()
	self._endpoints = RoadNetwork.GetAllEndpoints()
	local sel = self._selected :: RoadNetwork.EndpointRef?

	for _, ep in ipairs(self._endpoints) do
		local isSelected = sel ~= nil and sel.Model == ep.Model and sel.Slot == ep.Slot
		local sph = Instance.new("SphereHandleAdornment")
		sph.Name = "NodeMarker"
		sph.Adornee = workspace.Terrain
		sph.CFrame = CFrame.new(ep.WorldPos + Vector3.new(0, 0.4, 0))
		sph.Radius = if isSelected then 1.9 else 1.45
		sph.AlwaysOnTop = true
		sph.ZIndex = if isSelected then 8 else 5
		sph.Transparency = if isSelected then 0.15 else 0.35
		if isSelected then
			sph.Color3 = Color3.fromRGB(250, 204, 21) -- Emas: aktif terpilih
		elseif ep.IsConnected then
			sph.Color3 = Color3.fromRGB(52, 211, 153) -- Hijau zamrud: tersambung
		else
			sph.Color3 = Color3.fromRGB(96, 165, 250) -- Biru cerah: ujung terbuka
		end
		sph.Parent = self._markersFolder
		-- Klik langsung pada bola node agar akurat & tidak bentrok dengan deselect
		local epCopy = ep
		sph.MouseButton1Down:Connect(function()
			self._lastAdornmentClickTime = os.clock()
			self._callbacks.OnSelectEndpoint(epCopy)
		end)
	end
end

function GizmoController:_rebuildExtendCones(sel: RoadNetwork.EndpointRef?)
	self._conesFolder:ClearAllChildren()
	table.clear(self._cones)
	if not sel or sel.IsConnected then
		return
	end

	-- Tentukan arah keluar dari ujung terbuka
	local outYaw = sel.Yaw
	local outGrade = sel.Grade
	local outBank = sel.Bank
	if sel.Slot == "Start" then
		outYaw = RoadMath.NormalizeDeg(sel.Yaw + 180)
		outGrade = -sel.Grade
		outBank = -sel.Bank
	end

	local outCF = RoadMath.MakeNodeCFrame(sel.WorldPos, outYaw, outGrade, outBank)
	local coneSpecs = {
		{ turnDeg = 0, offset = Vector3.new(0, 0.6, -12), yawLocal = 0, color = Color3.fromRGB(241, 245, 249), name = "ExtendStraight" },
		{ turnDeg = 35, offset = Vector3.new(-8.5, 0.6, -9.5), yawLocal = 35, color = Color3.fromRGB(250, 204, 21), name = "ExtendLeft" },
		{ turnDeg = -35, offset = Vector3.new(8.5, 0.6, -9.5), yawLocal = -35, color = Color3.fromRGB(250, 204, 21), name = "ExtendRight" },
	}

	for _, spec in ipairs(coneSpecs) do
		local coneCF = outCF * CFrame.new(spec.offset) * CFrame.Angles(0, math.rad(spec.yawLocal), 0)
		local cone = Instance.new("ConeHandleAdornment")
		cone.Name = spec.name
		cone.Adornee = workspace.Terrain
		cone.CFrame = coneCF
		cone.Radius = 1.85
		cone.Height = 4.6
		cone.Color3 = spec.color
		cone.Transparency = 0.15
		cone.AlwaysOnTop = true
		cone.ZIndex = 9
		cone.Parent = self._conesFolder
		local selCopy = sel
		local turnVal = spec.turnDeg
		cone.MouseButton1Down:Connect(function()
			self._lastAdornmentClickTime = os.clock()
			self._callbacks.OnExtendRequested(selCopy, turnVal)
		end)

		table.insert(self._cones, {
			Position = coneCF.Position,
			Radius = 3.2,
			TurnDeg = spec.turnDeg,
		})
	end
end

function GizmoController:Refresh(selected: RoadNetwork.EndpointRef?)
	-- Segarkan referensi endpoint terpilih dari data terbaru di jaringan
	self._endpoints = RoadNetwork.GetAllEndpoints()
	local matched: RoadNetwork.EndpointRef? = nil
	if selected and selected.Model.Parent ~= nil then
		for _, ep in ipairs(self._endpoints) do
			if ep.Model == selected.Model and ep.Slot == selected.Slot then
				matched = ep
				break
			end
		end
	end

	self._selected = matched
	self:_rebuildMarkersOnly()
	self:_rebuildExtendCones(matched)

	if matched then
		self:_updateProxyTransform(matched)
		self._moveHandles.Visible = true
		self._rotHandles.Visible = true
	else
		self._moveHandles.Visible = false
		self._rotHandles.Visible = false
	end
end

function GizmoController:IsInteracting(): boolean
	return self._isDraggingHandle or (os.clock() - self._lastAdornmentClickTime) < 0.15
end

-- Menangani klik kiri mouse di 3D viewport: cek klik Extend Cone dulu, lalu cek klik Endpoint Sphere.
function GizmoController:HandleMouseClick(ray: Ray): boolean
	if self:IsInteracting() then
		return true
	end
	-- 1. Cek klik pada Extend Cones (jika ada endpoint terbuka terpilih)
	local sel = self._selected :: RoadNetwork.EndpointRef?
	if sel and #self._cones > 0 then
		local bestCone: ConeHitItem? = nil
		local bestAlong = math.huge
		for _, cone in ipairs(self._cones) do
			local dist, along = rayDistanceToPoint(ray, cone.Position)
			if dist <= cone.Radius and along < bestAlong then
				bestAlong = along
				bestCone = cone
			end
		end
		if bestCone then
			self._callbacks.OnExtendRequested(sel, bestCone.TurnDeg)
			return true
		end
	end

	-- 2. Cek klik pada Endpoint Sphere mana pun di jaringan
	local bestEp: RoadNetwork.EndpointRef? = nil
	local bestAlong = math.huge
	for _, ep in ipairs(self._endpoints) do
		local dist, along = rayDistanceToPoint(ray, ep.WorldPos + Vector3.new(0, 0.4, 0))
		local hitRadius = math.clamp(along * 0.045, 2.2, 6.0)
		if dist <= hitRadius and along < bestAlong then
			bestAlong = along
			bestEp = ep
		end
	end

	if bestEp then
		self._callbacks.OnSelectEndpoint(bestEp)
		return true
	end

	-- Klik area kosong -> deselect
	if sel then
		self._callbacks.OnSelectEndpoint(nil)
	end
	return false
end

function GizmoController:Destroy()
	if self._dragRecording then
		ChangeHistoryService:FinishRecording(self._dragRecording, Enum.FinishRecordingOperation.Cancel)
		self._dragRecording = nil
	end
	if self._root then
		self._root:Destroy()
	end
end

return GizmoController
