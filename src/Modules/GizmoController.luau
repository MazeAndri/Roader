--!strict
-- GizmoController.luau (v1.1 — Custom Pro 3D Gizmo)
-- Perbaikan visual & kontrol sesuai feedback:
-- 1. Panah Geser (Move Arrows: Merah X, Hijau Y, Biru Z) JAUH LEBIH BESAR & PANJANG menjulur keluar melampaui cincin rotasi!
-- 2. Cincin Rotasi (Rotate Rings: Hijau Direction, Merah Grade, Biru Bank) tipis, rapi, & lebih kecil di dalam (tanpa bola besar bawaan ArcHandles).
-- 3. Bola Node di ujung jalan lebih ramping dan BISA LANGSUNG DIKLIK & DISERET BEBAS layaknya objek (meluncur di atas Baseplate/Terrain + auto-snap magnet!).
-- 4. Skala gizmo otomatis menyesuaikan jarak kamera (nyaman dilihat & diklik baik saat zoom dekat maupun jauh).

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local RoadMath = require(script.Parent.RoadMath)
local RoadNetwork = require(script.Parent.RoadNetwork)

export type GizmoCallbacks = {
	OnSelectEndpoint: (ep: RoadNetwork.EndpointRef?) -> (),
	OnEndpointChanged: (ep: RoadNetwork.EndpointRef) -> (),
	OnExtendRequested: (ep: RoadNetwork.EndpointRef, turnDeg: number) -> (),
}

export type GizmoController = {
	Refresh: (self: GizmoController, selected: RoadNetwork.EndpointRef?) -> (),
	HandleMouseDown: (self: GizmoController, ray: Ray, screenX: number, screenY: number) -> boolean,
	HandleMouseMove: (self: GizmoController, ray: Ray, screenX: number, screenY: number) -> (),
	HandleMouseUp: (self: GizmoController) -> (),
	IsInteracting: (self: GizmoController) -> boolean,
	Destroy: (self: GizmoController) -> (),
}

local GizmoController = {}
GizmoController.__index = GizmoController

type DragState = {
	Mode: string, -- "FreeNode" | "MoveAxis" | "RotateAxis"
	Endpoint: RoadNetwork.EndpointRef,
	StartPos: Vector3,
	StartAngles: { yaw: number, grade: number, bank: number },
	StartScreen: Vector2,
	HasMoved: boolean,
	RecordingId: string?,
	SnapToSurface: boolean?,
	LastUpdateClock: number?,
	-- Untuk MoveAxis:
	AxisDir: Vector3?,
	StartAxisT: number?,
	-- Untuk RotateAxis:
	RotateKind: string?, -- "Yaw" | "Grade" | "Bank"
	PlaneNormal: Vector3?,
	PlaneU: Vector3?,
	PlaneV: Vector3?,
	StartAngleRad: number?,
	UseScreenFallback: boolean?,
}

type ArrowHit = {
	AxisDir: Vector3,
	StartPt: Vector3,
	EndPt: Vector3,
	Radius: number,
}

type RingHit = {
	Kind: string,
	Normal: Vector3,
	U: Vector3,
	V: Vector3,
	Radius: number,
	Thickness: number,
}

type ConeHit = {
	Position: Vector3,
	Radius: number,
	TurnDeg: number,
}

local COLOR_X = Color3.fromRGB(239, 68, 68)     -- Merah (X / Grade)
local COLOR_Y = Color3.fromRGB(34, 197, 94)     -- Hijau (Y / Direction)
local COLOR_Z = Color3.fromRGB(59, 130, 246)    -- Biru (Z / Bank)
local COLOR_OPEN = Color3.fromRGB(56, 189, 248) -- Biru cerah (node terbuka)
local COLOR_CONN = Color3.fromRGB(52, 211, 153) -- Hijau zamrud (node tersambung)
local COLOR_SEL = Color3.fromRGB(249, 115, 22)  -- Oranye tegas (node aktif terpilih)

-- Menghitung faktor skala gizmo berdasarkan jarak kamera agar tetap proporsional di semua tingkat zoom.
local function computeCamScale(worldPos: Vector3): number
	local cam = workspace.CurrentCamera
	if not cam then
		return 2.5
	end
	local dist = (cam.CFrame.Position - worldPos).Magnitude
	return math.clamp(dist * 0.082, 0.9, 7.0)
end

-- Jarak terdekat sinar mouse ke sebuah titik 3D.
local function rayToPointDist(ray: Ray, pt: Vector3): (number, number)
	local dir = ray.Direction.Unit
	local toPt = pt - ray.Origin
	local along = toPt:Dot(dir)
	if along < 0 then
		return math.huge, -1
	end
	local closest = ray.Origin + dir * along
	return (pt - closest).Magnitude, along
end

-- Jarak terdekat sinar mouse ke segmen garis 3D (A -> B), mengembalikan (jarak, jarakSepanjangSinar).
local function rayToSegmentDist(ray: Ray, a: Vector3, b: Vector3): (number, number)
	local d1 = ray.Direction.Unit
	local u = b - a
	local len = u.Magnitude
	if len < 1e-4 then
		return rayToPointDist(ray, a)
	end
	local d2 = u / len
	local r = ray.Origin - a
	local bDot = d1:Dot(d2)
	local c = d1:Dot(r)
	local f = d2:Dot(r)
	local denom = 1 - bDot * bDot

	local s, t
	if denom < 1e-5 then
		t = math.clamp(f, 0, len)
		s = math.max(0, bDot * t - c)
	else
		t = math.clamp((f - bDot * c) / denom, 0, len)
		s = math.max(0, bDot * t - c)
	end
	local pRay = ray.Origin + d1 * s
	local pSeg = a + d2 * t
	return (pRay - pSeg).Magnitude, s
end

-- Proyeksi sinar mouse ke garis sumbu tak terbatas (origin + t * axisDir), mengembalikan parameter t.
local function projectRayOntoAxis(ray: Ray, axisOrigin: Vector3, axisDir: Vector3): number?
	local d = ray.Direction.Unit
	local a = axisDir.Unit
	local w0 = axisOrigin - ray.Origin
	local b = a:Dot(d)
	local denom = 1 - b * b
	if denom < 1e-4 then
		return nil
	end
	local dotA = a:Dot(w0)
	local dotD = d:Dot(w0)
	return (b * dotD - dotA) / denom
end

-- Perpotongan sinar mouse dengan bidang datar (planeOrigin, planeNormal).
local function intersectRayPlane(ray: Ray, planeOrigin: Vector3, planeNormal: Vector3): Vector3?
	local d = ray.Direction.Unit
	local denom = d:Dot(planeNormal)
	if math.abs(denom) < 1e-4 then
		return nil
	end
	local t = (planeOrigin - ray.Origin):Dot(planeNormal) / denom
	if t < 0 then
		return nil
	end
	return ray.Origin + d * t
end

-- Mencari titik permukaan dunia di bawah kursor untuk Free-Drag bola node layaknya menggeser objek.
-- Jika node awalnya menempel permukaan (Baseplate/Terrain), ikuti kontur permukaan di bawah mouse;
-- jika node sedang di udara/elevasi tinggi (jembatan), luncurkan mulus pada bidang horizontal Y yang sama agar tidak anjlok!
local function computeFreeDragWorldPos(ray: Ray, startPos: Vector3, snapToSurface: boolean): Vector3?
	if snapToSurface then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local roadsFolder = workspace:FindFirstChild("Roader_Roads")
		params.FilterDescendantsInstances = if roadsFolder then { roadsFolder } else {}

		local hit = workspace:Raycast(ray.Origin, ray.Direction.Unit * 2000, params)
		if hit then
			return hit.Position + Vector3.new(0, 0.05, 0)
		end
	end
	return intersectRayPlane(ray, startPos, Vector3.yAxis)
end

-- Mengecek apakah node pada saat mulai drag sedang duduk di dekat permukaan tanah/baseplate (< 2 stud).
local function isNodeNearGround(pos: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local roadsFolder = workspace:FindFirstChild("Roader_Roads")
	params.FilterDescendantsInstances = if roadsFolder then { roadsFolder } else {}
	local hit = workspace:Raycast(pos + Vector3.new(0, 1.5, 0), Vector3.new(0, -3.5, 0), params)
	return hit ~= nil
end

function GizmoController.new(callbacks: GizmoCallbacks): GizmoController
	local self = setmetatable({}, GizmoController) :: any
	self._callbacks = callbacks
	self._selected = nil :: RoadNetwork.EndpointRef?
	self._endpoints = {} :: { RoadNetwork.EndpointRef }
	self._arrows = {} :: { ArrowHit }
	self._rings = {} :: { RingHit }
	self._cones = {} :: { ConeHit }
	self._drag = nil :: DragState?
	self._lastScale = -1
	self._connections = {} :: { RBXScriptConnection }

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

	local gizmoFolder = Instance.new("Folder")
	gizmoFolder.Name = "TransformGizmo"
	gizmoFolder.Parent = root
	self._gizmoFolder = gizmoFolder

	local conesFolder = Instance.new("Folder")
	conesFolder.Name = "ExtendCones"
	conesFolder.Parent = root
	self._conesFolder = conesFolder

	-- Perbarui skala gizmo halus saat kamera zoom mendekat/menjauh (hemat: rebuild hanya jika skala berubah > 8%)
	table.insert(self._connections, RunService.RenderStepped:Connect(function()
		local sel = self._selected :: RoadNetwork.EndpointRef?
		if not sel or self._drag ~= nil then
			return
		end
		local newScale = computeCamScale(sel.WorldPos)
		if self._lastScale <= 0 or math.abs(newScale - self._lastScale) / self._lastScale > 0.08 then
			self:_rebuildTransformGizmo(sel, newScale)
			self:_rebuildExtendCones(sel, newScale)
			self:_rebuildMarkersOnly()
		end
	end))

	-- Safety net: lepas drag bila tombol mouse dilepas di luar viewport
	table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 and self._drag ~= nil then
			self:HandleMouseUp()
		end
	end))

	return self
end

-- Membangun bola-bola node ujung jalan (ramping & responsif untuk langsung klik-seret!).
function GizmoController:_rebuildMarkersOnly()
	self._markersFolder:ClearAllChildren()
	self._endpoints = RoadNetwork.GetAllEndpoints()
	local sel = self._selected :: RoadNetwork.EndpointRef?

	for _, ep in ipairs(self._endpoints) do
		local isSelected = sel ~= nil and sel.Model == ep.Model and sel.Slot == ep.Slot
		local scale = computeCamScale(ep.WorldPos)
		local sph = Instance.new("SphereHandleAdornment")
		sph.Name = "NodeMarker"
		sph.Adornee = workspace.Terrain
		sph.CFrame = CFrame.new(ep.WorldPos + Vector3.new(0, 0.25, 0))
		-- Bola ramping proporsional (tidak menutupi panah maupun jalan!)
		sph.Radius = if isSelected then (0.28 * scale) else (0.26 * scale)
		sph.AlwaysOnTop = true
		sph.ZIndex = if isSelected then 10 else 6
		sph.Transparency = if isSelected then 0.08 else 0.22
		if isSelected then
			sph.Color3 = COLOR_SEL
		elseif ep.IsConnected then
			sph.Color3 = COLOR_CONN
		else
			sph.Color3 = COLOR_OPEN
		end
		sph.Parent = self._markersFolder
	end
end

-- Membangun custom Move Arrows (LEBIH BESAR & PANJANG) + Rotate Rings (LEBIH KECIL & TIPIS di dalam)!
function GizmoController:_rebuildTransformGizmo(sel: RoadNetwork.EndpointRef?, scale: number)
	self._gizmoFolder:ClearAllChildren()
	table.clear(self._arrows)
	table.clear(self._rings)
	self._lastScale = scale

	if not sel then
		return
	end

	local center = sel.WorldPos + Vector3.new(0, 0.25, 0)
	local nodeCF = RoadMath.MakeNodeCFrame(center, sel.Yaw, sel.Grade, sel.Bank)
	local rightV = nodeCF.RightVector
	local upV = nodeCF.UpVector
	local lookV = nodeCF.LookVector

	-- =========================================================================
	-- 1. CINCIN ROTASI (LEBIH KECIL & RAPI DI DALAM — Radius 1.15 * scale)
	-- =========================================================================
	local ringRadius = 1.15 * scale
	local ringThick = math.max(0.055 * scale, 0.06)
	local ringSegs = 24

	local ringSpecs = {
		{ kind = "Yaw",   normal = upV,    u = rightV, v = lookV,  color = COLOR_Y }, -- Hijau: Direction (Yaw)
		{ kind = "Grade", normal = rightV, u = lookV,  v = upV,    color = COLOR_X }, -- Merah: Grade (Pitch)
		{ kind = "Bank",  normal = lookV,  u = rightV, v = upV,    color = COLOR_Z }, -- Biru: Bank (Roll)
	}

	for _, rs in ipairs(ringSpecs) do
		local segLen = (2 * math.pi * ringRadius / ringSegs) * 1.12
		for i = 0, ringSegs - 1 do
			local a0 = (i / ringSegs) * math.pi * 2
			local a1 = ((i + 1) / ringSegs) * math.pi * 2
			local p0 = center + (rs.u * math.cos(a0) + rs.v * math.sin(a0)) * ringRadius
			local p1 = center + (rs.u * math.cos(a1) + rs.v * math.sin(a1)) * ringRadius
			local mid = (p0 + p1) * 0.5

			local cyl = Instance.new("CylinderHandleAdornment")
			cyl.Name = "Ring_" .. rs.kind
			cyl.Adornee = workspace.Terrain
			cyl.CFrame = CFrame.lookAt(mid, p1, rs.normal)
			cyl.Radius = ringThick
			cyl.Height = segLen
			cyl.Color3 = rs.color
			cyl.Transparency = 0.12
			cyl.AlwaysOnTop = true
			cyl.ZIndex = 7
			cyl.Parent = self._gizmoFolder
		end

		table.insert(self._rings, {
			Kind = rs.kind,
			Normal = rs.normal,
			U = rs.u,
			V = rs.v,
			Radius = ringRadius,
			Thickness = math.max(0.28 * scale, 0.45),
		})
	end

	-- =========================================================================
	-- 2. PANAH GESER (JAUH LEBIH BESAR & PANJANG KELUAR — 2.35 * scale!)
	--    Menjulur jauh keluar melewati cincin rotasi (1.15 * scale) seperti di foto contoh!
	-- =========================================================================
	local shaftLen = 2.05 * scale
	local coneHeight = 0.72 * scale
	local shaftRad = math.max(0.085 * scale, 0.09)
	local coneRad = math.max(0.24 * scale, 0.25)

	local arrowSpecs = {
		{ dir = rightV,  color = COLOR_X, name = "MovePosX" },
		{ dir = -rightV, color = COLOR_X, name = "MoveNegX" },
		{ dir = upV,     color = COLOR_Y, name = "MovePosY" },
		{ dir = -upV,    color = COLOR_Y, name = "MoveNegY" },
		{ dir = lookV,   color = COLOR_Z, name = "MovePosZ" },
		{ dir = -lookV,  color = COLOR_Z, name = "MoveNegZ" },
	}

	for _, as in ipairs(arrowSpecs) do
		local d = as.dir.Unit
		local startPt = center + d * (0.38 * scale)
		local shaftEnd = center + d * shaftLen
		local shaftMid = (startPt + shaftEnd) * 0.5
		local actualShaftLen = (shaftEnd - startPt).Magnitude

		local shaft = Instance.new("CylinderHandleAdornment")
		shaft.Name = as.name .. "_Shaft"
		shaft.Adornee = workspace.Terrain
		shaft.CFrame = CFrame.lookAt(shaftMid, shaftEnd)
		shaft.Radius = shaftRad
		shaft.Height = actualShaftLen
		shaft.Color3 = as.color
		shaft.Transparency = 0.05
		shaft.AlwaysOnTop = true
		shaft.ZIndex = 9
		shaft.Parent = self._gizmoFolder

		local tipPos = shaftEnd + d * coneHeight
		local cone = Instance.new("ConeHandleAdornment")
		cone.Name = as.name .. "_Tip"
		cone.Adornee = workspace.Terrain
		cone.CFrame = CFrame.lookAt(shaftEnd, tipPos)
		cone.Radius = coneRad
		cone.Height = coneHeight
		cone.Color3 = as.color
		cone.Transparency = 0.02
		cone.AlwaysOnTop = true
		cone.ZIndex = 9
		cone.Parent = self._gizmoFolder

		-- Hit area mulai DI LUAR radius cincin rotasi -> 3 zona konsentris terpisah rapi (Bola | Cincin | Panah Luar)!
		table.insert(self._arrows, {
			AxisDir = d,
			StartPt = center + d * (ringRadius + 0.28 * scale),
			EndPt = tipPos + d * (0.20 * scale),
			Radius = math.max(0.45 * scale, 0.58),
		})
	end
end

-- Membangun Extend Cones di depan endpoint terbuka (lurus / belok kiri / belok kanan).
function GizmoController:_rebuildExtendCones(sel: RoadNetwork.EndpointRef?, scale: number)
	self._conesFolder:ClearAllChildren()
	table.clear(self._cones)
	if not sel or sel.IsConnected then
		return
	end

	local outYaw = sel.Yaw
	local outGrade = sel.Grade
	local outBank = sel.Bank
	if sel.Slot == "Start" then
		outYaw = RoadMath.NormalizeDeg(sel.Yaw + 180)
		outGrade = -sel.Grade
		outBank = -sel.Bank
	end

	local outCF = RoadMath.MakeNodeCFrame(sel.WorldPos, outYaw, outGrade, outBank)
	local fwdDist = math.max(3.8 * scale, 10)
	local sideDist = math.max(2.9 * scale, 7.5)
	local diagFwd = math.max(3.0 * scale, 8)
	local cRad = math.max(0.45 * scale, 1.3)
	local cH = math.max(1.25 * scale, 3.4)

	local coneSpecs = {
		{ turnDeg = 0,   offset = Vector3.new(0, 0.4, -fwdDist),         yawLocal = 0,   color = Color3.fromRGB(241, 245, 249), name = "ExtendStraight" },
		{ turnDeg = 35,  offset = Vector3.new(-sideDist, 0.4, -diagFwd), yawLocal = 35,  color = Color3.fromRGB(250, 204, 21),  name = "ExtendLeft" },
		{ turnDeg = -35, offset = Vector3.new(sideDist, 0.4, -diagFwd),  yawLocal = -35, color = Color3.fromRGB(250, 204, 21),  name = "ExtendRight" },
	}

	for _, spec in ipairs(coneSpecs) do
		local coneCF = outCF * CFrame.new(spec.offset) * CFrame.Angles(0, math.rad(spec.yawLocal), 0)
		local cone = Instance.new("ConeHandleAdornment")
		cone.Name = spec.name
		cone.Adornee = workspace.Terrain
		cone.CFrame = coneCF
		cone.Radius = cRad
		cone.Height = cH
		cone.Color3 = spec.color
		cone.Transparency = 0.12
		cone.AlwaysOnTop = true
		cone.ZIndex = 9
		cone.Parent = self._conesFolder

		table.insert(self._cones, {
			Position = coneCF.Position + coneCF.LookVector * (cH * 0.4),
			Radius = math.max(cRad * 1.9, 2.5),
			TurnDeg = spec.turnDeg,
		})
	end
end

function GizmoController:Refresh(selected: RoadNetwork.EndpointRef?)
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
	if matched then
		local scale = computeCamScale(matched.WorldPos)
		self:_rebuildTransformGizmo(matched, scale)
		self:_rebuildExtendCones(matched, scale)
	else
		self._gizmoFolder:ClearAllChildren()
		self._conesFolder:ClearAllChildren()
		table.clear(self._arrows)
		table.clear(self._rings)
		table.clear(self._cones)
	end
end

function GizmoController:IsInteracting(): boolean
	return self._drag ~= nil
end

-- Urutan prioritas hit-test saat mouse kiri ditekan:
-- 1. Extend Cones (klik -> langsung sambung jalan baru)
-- 2. Bola Pusat Node terpilih / node mana pun (klik cepat = select, klik-tahan-geser = FREE DRAG layaknya objek!)
-- 3. Panah Geser Move Arrows (lebih besar di luar -> drag presisi 1 sumbu)
-- 4. Cincin Rotasi Rotate Rings (lebih kecil di dalam -> drag putar Direction/Grade/Bank)
-- 5. Area kosong -> Deselect
function GizmoController:HandleMouseDown(ray: Ray, screenX: number, screenY: number): boolean
	local sel = self._selected :: RoadNetwork.EndpointRef?

	-- 1. Cek Extend Cones dulu
	if sel and #self._cones > 0 then
		local bestCone: ConeHit? = nil
		local bestAlong = math.huge
		for _, cone in ipairs(self._cones) do
			local dist, along = rayToPointDist(ray, cone.Position)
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

	-- 2. Cek klik / mulai Free-Drag langsung pada Bola Pusat Node terpilih!
	if sel then
		local sc = computeCamScale(sel.WorldPos)
		local center = sel.WorldPos + Vector3.new(0, 0.25, 0)
		local cDist = rayToPointDist(ray, center)
		if cDist <= math.max(0.52 * sc, 0.9) then
			self._drag = {
				Mode = "FreeNode",
				Endpoint = sel,
				StartPos = sel.WorldPos,
				StartAngles = { yaw = sel.Yaw, grade = sel.Grade, bank = sel.Bank },
				StartScreen = Vector2.new(screenX, screenY),
				HasMoved = false,
				RecordingId = nil,
				SnapToSurface = isNodeNearGround(sel.WorldPos),
				LastUpdateClock = 0,
			}
			return true
		end

		-- 3. Cek Panah Geser (Move Arrows — prioritas tinggi di sisi luar!)
		local bestArrow: ArrowHit? = nil
		local bestArrowAlong = math.huge
		for _, arr in ipairs(self._arrows) do
			local d, along = rayToSegmentDist(ray, arr.StartPt, arr.EndPt)
			if d <= arr.Radius and along < bestArrowAlong then
				bestArrowAlong = along
				bestArrow = arr
			end
		end
		if bestArrow then
			local startT = projectRayOntoAxis(ray, sel.WorldPos, bestArrow.AxisDir) or 0
			self._drag = {
				Mode = "MoveAxis",
				Endpoint = sel,
				StartPos = sel.WorldPos,
				StartAngles = { yaw = sel.Yaw, grade = sel.Grade, bank = sel.Bank },
				StartScreen = Vector2.new(screenX, screenY),
				HasMoved = false,
				RecordingId = ChangeHistoryService:TryBeginRecording("Roader_MoveAxis", "Roader: Move Endpoint Axis"),
				AxisDir = bestArrow.AxisDir,
				StartAxisT = startT,
			}
			return true
		end

		-- 4. Cek Cincin Rotasi (Rotate Rings — di bagian dalam!)
		local bestRing: RingHit? = nil
		local bestRingDist = math.huge
		local bestRingHitPt: Vector3? = nil
		for _, rg in ipairs(self._rings) do
			local hitPt = intersectRayPlane(ray, center, rg.Normal)
			if hitPt then
				local radialDist = math.abs((hitPt - center).Magnitude - rg.Radius)
				if radialDist <= rg.Thickness and radialDist < bestRingDist then
					bestRingDist = radialDist
					bestRing = rg
					bestRingHitPt = hitPt
				end
			end
		end
		if bestRing and bestRingHitPt then
			local rel = bestRingHitPt - center
			local startAng = math.atan2(rel:Dot(bestRing.V), rel:Dot(bestRing.U))
			local viewAlign = math.abs(ray.Direction.Unit:Dot(bestRing.Normal))
			self._drag = {
				Mode = "RotateAxis",
				Endpoint = sel,
				StartPos = sel.WorldPos,
				StartAngles = { yaw = sel.Yaw, grade = sel.Grade, bank = sel.Bank },
				StartScreen = Vector2.new(screenX, screenY),
				HasMoved = false,
				RecordingId = ChangeHistoryService:TryBeginRecording("Roader_RotateRing", "Roader: Rotate Endpoint"),
				RotateKind = bestRing.Kind,
				PlaneNormal = bestRing.Normal,
				PlaneU = bestRing.U,
				PlaneV = bestRing.V,
				StartAngleRad = startAng,
				UseScreenFallback = (viewAlign < 0.2),
			}
			return true
		end
	end

	-- 5. Cek klik / langsung Free-Drag pada Bola Node mana pun di jaringan (termasuk bola biru/hijau lain!)
	local bestEp: RoadNetwork.EndpointRef? = nil
	local bestAlong = math.huge
	for _, ep in ipairs(self._endpoints) do
		local sc = computeCamScale(ep.WorldPos)
		local dist, along = rayToPointDist(ray, ep.WorldPos + Vector3.new(0, 0.25, 0))
		local hitRadius = math.max(0.55 * sc, 1.2)
		if dist <= hitRadius and along < bestAlong then
			bestAlong = along
			bestEp = ep
		end
	end

	if bestEp then
		-- Pilih node ini DAN langsung siapkan FreeNode drag agar bisa sekali klik-geser layaknya objek!
		self._callbacks.OnSelectEndpoint(bestEp)
		local activeSel = self._selected or bestEp
		self._drag = {
			Mode = "FreeNode",
			Endpoint = activeSel,
			StartPos = activeSel.WorldPos,
			StartAngles = { yaw = activeSel.Yaw, grade = activeSel.Grade, bank = activeSel.Bank },
			StartScreen = Vector2.new(screenX, screenY),
			HasMoved = false,
			RecordingId = nil,
			SnapToSurface = isNodeNearGround(activeSel.WorldPos),
			LastUpdateClock = 0,
		}
		return true
	end

	-- 6. Klik ruang kosong -> Deselect
	if sel then
		self._callbacks.OnSelectEndpoint(nil)
	end
	return false
end

-- Memperbarui posisi/rotasi jalan secara real-time selama drag aktif.
function GizmoController:HandleMouseMove(ray: Ray, screenX: number, screenY: number)
	local drag = self._drag
	if not drag then
		return
	end
	local ep = drag.Endpoint
	if ep.Model.Parent == nil then
		self:HandleMouseUp()
		return
	end

	local now = os.clock()
	if drag.LastUpdateClock and (now - drag.LastUpdateClock) < 0.014 then
		return
	end
	drag.LastUpdateClock = now

	local screenDelta = Vector2.new(screenX, screenY) - drag.StartScreen

	if drag.Mode == "FreeNode" then
		-- Tunggu gerak minimal 4px agar klik biasa untuk memilih tidak menggeser jalan tanpa sengaja
		if not drag.HasMoved then
			if screenDelta.Magnitude < 4 then
				return
			end
			drag.HasMoved = true
			drag.RecordingId = ChangeHistoryService:TryBeginRecording("Roader_FreeDragNode", "Roader: Drag Endpoint")
		end

		local targetPos = computeFreeDragWorldPos(ray, drag.StartPos, drag.SnapToSurface == true)
		if targetPos then
			local applied = RoadNetwork.MoveEndpoint(ep, targetPos, true)
			ep.WorldPos = applied
			local sc = computeCamScale(applied)
			self:_rebuildMarkersOnly()
			self:_rebuildTransformGizmo(ep, sc)
			self:_rebuildExtendCones(ep, sc)
			self._callbacks.OnEndpointChanged(ep)
		end

	elseif drag.Mode == "MoveAxis" and drag.AxisDir and drag.StartAxisT ~= nil then
		local currT = projectRayOntoAxis(ray, drag.StartPos, drag.AxisDir)
		if currT then
			drag.HasMoved = true
			local targetPos = drag.StartPos + drag.AxisDir * (currT - drag.StartAxisT)
			local applied = RoadNetwork.MoveEndpoint(ep, targetPos, true)
			ep.WorldPos = applied
			local sc = computeCamScale(applied)
			self:_rebuildMarkersOnly()
			self:_rebuildTransformGizmo(ep, sc)
			self:_rebuildExtendCones(ep, sc)
			self._callbacks.OnEndpointChanged(ep)
		end

	elseif drag.Mode == "RotateAxis" and drag.RotateKind and drag.PlaneNormal and drag.PlaneU and drag.PlaneV then
		drag.HasMoved = true
		local deltaDeg = 0
		if drag.UseScreenFallback then
			deltaDeg = screenDelta.X * 0.45
		else
			local center = drag.StartPos + Vector3.new(0, 0.25, 0)
			local hitPt = intersectRayPlane(ray, center, drag.PlaneNormal)
			if hitPt then
				local rel = hitPt - center
				local currAng = math.atan2(rel:Dot(drag.PlaneV), rel:Dot(drag.PlaneU))
				local diff = currAng - (drag.StartAngleRad or 0)
				-- Wrap ke (-pi, pi] agar tidak loncat saat lewat batas 180 derajat
				diff = (diff + math.pi) % (2 * math.pi) - math.pi
				deltaDeg = math.deg(diff)
			end
		end

		local yaw = drag.StartAngles.yaw
		local grade = drag.StartAngles.grade
		local bank = drag.StartAngles.bank
		if drag.RotateKind == "Yaw" then
			yaw = RoadMath.NormalizeDeg(yaw - deltaDeg)
		elseif drag.RotateKind == "Grade" then
			grade = math.clamp(grade + deltaDeg, -45, 45)
		elseif drag.RotateKind == "Bank" then
			bank = math.clamp(bank + deltaDeg, -40, 40)
		end

		RoadNetwork.SetEndpointAngles(ep, yaw, grade, bank)
		ep.Yaw = RoadMath.Round(yaw, 1)
		ep.Grade = RoadMath.Round(grade, 1)
		ep.Bank = RoadMath.Round(bank, 1)
		local sc = computeCamScale(ep.WorldPos)
		self:_rebuildTransformGizmo(ep, sc)
		self:_rebuildExtendCones(ep, sc)
		self._callbacks.OnEndpointChanged(ep)
	end
end

function GizmoController:HandleMouseUp()
	local drag = self._drag
	if not drag then
		return
	end
	self._drag = nil

	if drag.RecordingId then
		local op = if drag.HasMoved
			then Enum.FinishRecordingOperation.Commit
			else Enum.FinishRecordingOperation.Cancel
		ChangeHistoryService:FinishRecording(drag.RecordingId, op)
	end

	if self._selected then
		self:Refresh(self._selected)
	end
end

function GizmoController:Destroy()
	if self._drag and self._drag.RecordingId then
		ChangeHistoryService:FinishRecording(self._drag.RecordingId, Enum.FinishRecordingOperation.Cancel)
	end
	self._drag = nil
	for _, conn in ipairs(self._connections) do
		conn:Disconnect()
	end
	table.clear(self._connections)
	if self._root then
		self._root:Destroy()
	end
end

return GizmoController
